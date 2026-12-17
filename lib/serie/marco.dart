// =====================================================================================
//  EL MARCO DE SERIE JB: una ventana, una pantalla general y las tres secciones
// =====================================================================================
//  CÓMO ESTÁ ARMADO
//    MaterialApp (tema de la pantalla general)
//      └ builder → _Marco
//            ├ pestañas de arriba (SOLO PC): Inicio (pantalla general) + las tres secciones
//            └ IndexedStack: [pantalla general, Trabajo, Gastos, Presupuestos]
//    Cada sección tiene SU tema y SU Navigator (lib/<sección>/app.dart), y queda AL LADO del
//    Navigator de la pantalla general (no adentro). Por eso las ventanitas y diálogos de una
//    sección se abren dentro de ella, igual que en su app suelta, y sus reglas («solo con la
//    pantalla principal al frente», «hay algo abierto») siguen andando sin tocarlas.
//    Una sección se arma la primera vez que se muestra y después queda viva (escondida) para no
//    perder lo que estaba a medias al pasar a otra.
//
//  LO QUE HACE EL MARCO PARA LAS TRES JUNTAS (antes lo hacía cada app en su main.dart)
//    · Ventana (PC): título, tamaño y lugar recordados; la X guarda TODO y cierra (sin segundo
//      plano, como Presupuestos JB desde la 1.0.12). Si en Trabajo hay una jornada a medio cargar
//      o en Gastos una ventana abierta, pregunta antes (como hacían esas apps).
//    · Una sola copia abierta: el acceso directo de una sección con la app ya abierta trae ESTA
//      ventana y la pasa a esa sección (windows/runner + canal «seriejb/abrir»; Android: el alias
//      de su ícono, MainActivity.kt).
//    · Celular: al pasar al fondo guarda las tres; «atrás» lo atiende la sección a la vista y, si
//      ya está en su pantalla principal, vuelve a la pantalla general (o cierra, si la app se abrió
//      directo en esa sección y no se pasó por la general).
//    · La barra de título de Windows y los íconos de arriba del celular siguen al tema de lo que
//      está a la vista.
//    · El QR de la sincronización (link seriejbtrabajo:// …) lleva a su sección.
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:window_manager/window_manager.dart';

import '../gastos/app.dart';
import '../gastos/datos/gastos.dart';
import '../gastos/datos/red.dart' as rg;
import '../gastos/ui/estilo.dart' as eg show elegir;
import '../presupuestos/app.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/red.dart' as rp;
import '../presupuestos/ui/navegacion.dart' as np;
import '../trabajo/app.dart';
import '../trabajo/datos/red.dart' as rt;
import '../trabajo/datos/registro.dart';
import '../trabajo/ui/desplazamiento.dart';
import '../trabajo/ui/estilo.dart' as et show elegir;
import '../trabajo/ui/inicio.dart' as it;
import 'avisos_serie.dart';
import 'cambiar.dart';
import 'frecuentes_serie.dart';
import 'inicio_serie.dart';
import 'intro_serie.dart';
import 'respaldo_auto.dart';
import 'respaldo_serie.dart';
import 'rutas.dart';
import 'secciones.dart';
import 'segundo_plano.dart';
import 'sincro_serie.dart';
import 'timbre.dart';

/// Canal con la parte nativa: «abrir» (una sección pedida desde afuera con la app abierta) e
/// «inicial» (Android: con qué ícono se abrió la app).
const canalSerie = MethodChannel('seriejb/abrir');

/// Lo de la pantalla general que se guarda (tema elegido y la ventana de la PC).
class PrefsSerie {
  PrefsSerie(this.carpeta);
  final String carpeta;
  File get _prefs => File('$carpeta${Platform.pathSeparator}preferencias.json');
  File get _ventana => File('$carpeta${Platform.pathSeparator}ventana.json');

  Map<String, dynamic> _leer(File f) {
    try {
      final d = jsonDecode(f.readAsStringSync().replaceFirst('﻿', ''));
      return d is Map ? Map<String, dynamic>.from(d) : {};
    } catch (_) {
      return {};
    }
  }

  void _escribir(File f, Map<String, dynamic> v) {
    try {
      Directory(carpeta).createSync(recursive: true);
      final tmp = File('${f.path}.tmp');
      tmp.writeAsStringSync(jsonEncode(v), flush: true);
      tmp.renameSync(f.path);
    } catch (_) {}
  }

  String get tema {
    final t = _leer(_prefs)['tema'];
    return t == 'light' || t == 'dark' ? t as String : 'auto';
  }

  set tema(String t) => _escribir(_prefs, {..._leer(_prefs), 'tema': t});

  /// Si ya se avisó (una sola vez) que la X deja Serie JB junto al reloj.
  bool get avisoBandeja => _leer(_prefs)['avisoBandeja'] == true;
  set avisoBandeja(bool v) => _escribir(_prefs, {..._leer(_prefs), 'avisoBandeja': v});

  /// Carpeta donde se guardó el último respaldo (PC: ruta; celular: la carpeta elegida, como
  /// dirección de Android). Ver lib/serie/respaldo_serie.dart.
  String? get carpetaRespaldo => _leer(_prefs)['carpetaRespaldo'] as String?;
  set carpetaRespaldo(String? v) => _escribir(_prefs, {..._leer(_prefs), 'carpetaRespaldo': v});

  /// Celular: el último respaldo guardado ({uri, nombre, mes}), para poder reemplazar el del mes.
  Map<String, dynamic>? get ultimoRespaldoAndroid {
    final v = _leer(_prefs)['ultimoRespaldo'];
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  set ultimoRespaldoAndroid(Map<String, dynamic>? v) => _escribir(_prefs, {..._leer(_prefs), 'ultimoRespaldo': v});

  /// Avisos entre secciones: descartados, esperando cobro y fuente de cada entorno
  /// (lib/serie/avisos_serie.dart).
  Map<String, dynamic> get avisos {
    final v = _leer(_prefs)['avisos'];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  set avisos(Map<String, dynamic> v) => _escribir(_prefs, {..._leer(_prefs), 'avisos': v});

  Map<String, dynamic>? leerVentana() {
    final v = _leer(_ventana);
    return v.isEmpty ? null : v;
  }

  void escribirVentana(Map<String, dynamic> v) => _escribir(_ventana, v);
}

/// Automático = según la hora (claro de 7 a 19, oscuro de noche), como en las apps JB.
bool temaOscuroSerie(String modo, [DateTime? ahora]) {
  if (modo == 'dark') return true;
  if (modo == 'light') return false;
  final h = (ahora ?? DateTime.now()).hour;
  return h < 7 || h >= 19;
}

class SerieApp extends StatefulWidget {
  const SerieApp({
    super.key,
    required this.registro,
    required this.gastos,
    required this.editor,
    required this.prefs,
    required this.inicial,
    this.sincroTrabajo,
    this.sincroGastos,
    this.sincroPresupuestos,
    this.introGeneral = true,
    this.escondida = false,
    this.carpetaRespaldoAuto,
  });
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  final PrefsSerie prefs;
  /// Dónde arranca (pantalla general o la sección de un acceso directo).
  final Seccion inicial;
  final rt.Sincronizador? sincroTrabajo;
  final rg.Sincronizador? sincroGastos;
  final rp.Sincronizador? sincroPresupuestos;
  /// La intro animada de Serie JB al abrir la pantalla general (las pruebas la apagan).
  final bool introGeneral;
  /// Arrancó con Windows, sin ventana («--escondida»): sin intro; la ventana se arma al mostrarla.
  final bool escondida;
  /// Dónde va el respaldo automático (null: la carpeta de siempre; las pruebas usan una temporal).
  final String? carpetaRespaldoAuto;

  @override
  State<SerieApp> createState() => SerieAppState();
}

class SerieAppState extends State<SerieApp> with WindowListener, WidgetsBindingObserver {
  late final SerieNav nav = serie = SerieNav(widget.inicial);
  final _navGeneral = GlobalKey<NavigatorState>();
  final _navs = {for (final s in Seccion.values) s: GlobalKey<NavigatorState>()};
  final _scopes = {for (final s in Seccion.values) s: FocusScopeNode(debugLabel: 'serie-${s.clave}')};
  final _inicioTrabajo = GlobalKey<it.InicioState>();
  /// Secciones ya armadas (se arman la primera vez que se muestran).
  final _armadas = <Seccion>{};
  /// Si el tema de cada sección quedó oscuro (para las pestañas de arriba y la de Windows).
  final _oscuro = <Seccion, bool>{};
  late String _modoTema = widget.prefs.tema;
  late bool _oscuroGeneral = temaOscuroSerie(_modoTema);
  late final ThemeData _claro = _temaGeneral(Brightness.light), _oscuroT = _temaGeneral(Brightness.dark);
  Timer? _tHora;
  ServerSocket? _timbre;
  StreamSubscription<Uri>? _links;
  bool _cerrando = false;
  /// La intro de Serie JB (solo al abrir la app general, no un acceso directo de una sección).
  late bool _intro = widget.introGeneral && !widget.escondida && widget.inicial == Seccion.inicio;
  /// false mientras la ventana nunca se mostró (arranque escondido): al mostrarla por primera vez
  /// sale maximizada si así quedó la última vez (el runner solo maximiza al mostrarla él).
  late bool _yaMostrada = !widget.escondida;

  @override
  void initState() {
    super.initState();
    _armadas.add(nav.actual);
    nav.addListener(_cambioSeccion);
    np.navegacionActiva = () => nav.actual == Seccion.presupuestos;
    // los botones Atrás / Adelante del mouse los atiende el marco para toda la app
    np.navegacionEnSerie = true;
    _canalNav.setMethodCallHandler((c) async {
      if (c.method == 'nav') botonMouse(c.arguments == 'adelante');
      return null;
    });
    HardwareKeyboard.instance.addHandler(_teclasNav);
    _anterior = nav.actual;
    // el respaldo único (lo usan la pantalla general y el menú de cada sección)
    respaldoSerie = RespaldoSerie(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, prefs: widget.prefs, contextoDe: _contextoDe);
    // aviso al guardar: lo que ya estaba no avisa
    _firmas.addAll(_firmasDeJornadas());
    widget.registro.addListener(_cambioJornadas);
    _tHora = Timer.periodic(const Duration(minutes: 1), (_) => _cambioHora());
    WidgetsBinding.instance.addObserver(this);
    canalSerie.setMethodCallHandler(_delNativo);
    if (Platform.isWindows) {
      windowManager.addListener(this);
      _canalBandeja.setMethodCallHandler(_deLaBandeja);
      _abrirTimbre();
    }
    _escucharLinks();
    final pendiente = linkPendiente;
    if (esLinkSerie(pendiente)) {
      linkPendiente = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _conectarConLink(pendiente!));
    }
    _frecuentes.iniciar();
    // el respaldo automático de todo, en la carpeta «Respaldo automático» (lib/serie/respaldo_auto.dart)
    respaldoAutoSerie = _respaldoAuto..iniciar();
    if (Platform.isAndroid) {
      _marcarEnUso(true);
      _sincro.addListener(_revisarSegundoPlano);
      _revisarSegundoPlano();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _bordesDelSistema());
  }

  @override
  void dispose() {
    nav.removeListener(_cambioSeccion);
    _tHora?.cancel();
    _timbre?.close();
    _links?.cancel();
    if (Platform.isWindows) windowManager.removeListener(this);
    WidgetsBinding.instance.removeObserver(this);
    canalSerie.setMethodCallHandler(null);
    _canalNav.setMethodCallHandler(null);
    respaldoSerie = null;
    widget.registro.removeListener(_cambioJornadas);
    _tToast?.cancel();
    _avisos.dispose();
    _enUso?.cancel();
    _tRescate?.cancel();
    _sincro.removeListener(_revisarSegundoPlano);
    _sincro.dispose();
    _frecuentes.dispose();
    _respaldoAuto.dispose();
    if (identical(respaldoAutoSerie, _respaldoAuto)) respaldoAutoSerie = null;
    if (Platform.isWindows) _canalBandeja.setMethodCallHandler(null);
    HardwareKeyboard.instance.removeHandler(_teclasNav);
    for (final f in _scopes.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ── Pasar de una sección a otra ───────────────────────────────────────────────

  void _cambioSeccion() {
    if (!mounted) return;
    // historial para Atrás / Adelante del mouse (lo que no vino del propio historial)
    if (nav.actual != _anterior) {
      if (!_porHistorial) {
        _historial.add(_anterior);
        if (_historial.length > 30) _historial.removeAt(0);
        _adelanteHist.clear();
      }
      _porHistorial = false;
      _anterior = nav.actual;
    }
    setState(() {
      _armadas.add(nav.actual);
      // (si mientras corre la intro se pide una sección —su acceso directo—, la intro se corta)
      if (nav.actual != Seccion.inicio) _intro = false;
    });
    // el foco del teclado va a lo que quedó a la vista (atajos como Ctrl+N de esa sección)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = _scopes[nav.actual]!;
      if (!scope.hasFocus) scope.requestFocus();
      _bordesDelSistema();
    });
  }

  // ── Avisos entre secciones (lib/serie/avisos_serie.dart) ─────────────────────────
  late final AvisosSerie _avisos = AvisosSerie(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, prefs: widget.prefs);

  /// Aviso al guardar: «id → firma» de cada jornada (cobro, fecha, estado), para darse cuenta de
  /// cuál se agregó o cambió (a mano, con la IA o desde el celular).
  final _firmas = <String, String>{};
  Map<String, String> _firmasDeJornadas() => {
        for (final j in widget.registro.jornadas.values) '${j['id']}': '${j['income']}|${j['date']}|${j['status']}|${j['noCharge']}|${j['profile']}',
      };

  /// El cartel de abajo: un aviso para contestar en el momento, o la confirmación de lo hecho.
  Aviso? _toastAviso;
  bool _toastPresupuesto = false;
  String? _toastHecho;
  VoidCallback? _toastDeshacer;
  Timer? _tToast;

  void _cambioJornadas() {
    final ahora = _firmasDeJornadas();
    final cambiadas = [for (final e in ahora.entries) if (_firmas[e.key] != e.value) e.key];
    _firmas
      ..clear()
      ..addAll(ahora);
    if (cambiadas.isEmpty) return;
    final hoy = DateTime.now();
    final recientes = _avisos.lista(hoy: hoy).where((a) {
      if (!cambiadas.contains(a.id)) return false;
      final d = DateTime.tryParse(a.fecha);
      return d != null && hoy.difference(d).inDays <= 7;
    }).toList();
    final g = recientes.where((a) => a.tipo == TipoAviso.gastos).firstOrNull;
    if (g == null) return;
    final sinPresupuesto = recientes.any((a) => a.tipo == TipoAviso.presupuesto && a.id == g.id);
    // (después del cuadro en que se guardó: la ventana de la jornada ya se cerró)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _toastAviso = g;
        _toastPresupuesto = sinPresupuesto;
        _toastHecho = null;
      });
      _tToast?.cancel();
      _tToast = Timer(const Duration(seconds: 40), _cerrarToast);
    });
  }

  void _cerrarToast() {
    _tToast?.cancel();
    if (mounted) {
      setState(() {
        _toastAviso = null;
        _toastHecho = null;
        _toastDeshacer = null;
      });
    }
  }

  void _toastListo(String texto, {VoidCallback? deshacer}) {
    _tToast?.cancel();
    setState(() {
      _toastAviso = null;
      _toastHecho = texto;
      _toastDeshacer = deshacer;
    });
    _tToast = Timer(const Duration(seconds: 7), _cerrarToast);
  }

  /// Contexto para las ventanas que abre un aviso (la sección a la vista, o la pantalla general).
  BuildContext? get _ctxVentanas => _navs[nav.actual]?.currentContext ?? _navGeneral.currentContext;

  /// «Anotar en Gastos»: si el entorno no tiene fuente de ingreso conocida, pregunta cuál.
  Future<void> _anotarEnGastos(Aviso a) async {
    var fuente = _avisos.fuenteDe(a.perfil);
    if (fuente == null) {
      final c = _ctxVentanas;
      if (c == null || widget.gastos.srcs.isEmpty) return;
      fuente = await showDialog<String>(
        context: c,
        builder: (d) => SimpleDialog(
          title: Text('¿De qué fuente es el cobro de «${a.perfil}»?'),
          children: [
            for (final s in widget.gastos.srcs) SimpleDialogOption(onPressed: () => Navigator.pop(d, '${s['id']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${s['name']}'))),
          ],
        ),
      );
      if (fuente == null || !mounted) return;
    }
    final id = _avisos.anotarEnGastos(a, fuente: fuente);
    _toastListo('Anotado en Gastos: ${_plataSerie(a.falta)} · ${_avisos.nombreFuente(fuente)}', deshacer: () {
      widget.gastos.borrarMovimiento(id);
      _cerrarToast();
    });
  }

  void _hacerPresupuesto(Aviso a) {
    _avisos.hacerPresupuesto(a);
    _cerrarToast();
    nav.irA(Seccion.presupuestos);
  }

  // ── Sincronización única y contactos / lugares compartidos ─────────────────────
  late final SincroSerie _sincro = SincroSerie(trabajo: widget.sincroTrabajo, gastos: widget.sincroGastos, presupuestos: widget.sincroPresupuestos);
  late final FrecuentesSerie _frecuentes = FrecuentesSerie(registro: widget.registro, editor: widget.editor);
  late final RespaldoAuto _respaldoAuto = RespaldoAuto(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, carpeta: widget.carpetaRespaldoAuto);

  /// El QR único de la PC abrió la app (o llegó con la app abierta): conecta las tres.
  Future<void> _conectarConLink(Uri u) async {
    nav.irA(Seccion.inicio);
    final error = await _sincro.conectarConLink(u);
    if (!mounted) return;
    _toastListo(error == null ? 'Conectado con la PC: las tres secciones se sincronizan solas.' : 'No se pudo conectar: $error');
  }

  /// Lleva a la sección [s] (armándola si hace falta) y devuelve el contexto de su navegador.
  Future<BuildContext?> _contextoDe(Seccion s) async {
    if (!mounted) return null;
    nav.irA(s);
    for (var i = 0; i < 3 && _navs[s]!.currentContext == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    return _navs[s]!.currentContext;
  }

  /// Pedidos de la parte nativa: la ventana ya abierta recibe el acceso directo de una sección.
  Future<Object?> _delNativo(MethodCall c) async {
    if (c.method == 'abrir') {
      final s = Seccion.deTexto(c.arguments?.toString()) ?? Seccion.inicio;
      nav.abrirDirecto(s);
      if (Platform.isWindows) await _mostrar();
    }
    return null;
  }

  Future<void> _abrirTimbre() async {
    _timbre = await atenderTimbre((pedido) async {
      if (pedido == 'salir') {
        _salir(sinPreguntar: true);
      } else {
        final s = pedido.startsWith('seccion:') ? Seccion.deTexto(pedido.substring(8)) : null;
        if (s != null) nav.abrirDirecto(s);
        await _mostrar();
      }
    });
  }

  Future<void> _mostrar() async {
    try {
      if (!_yaMostrada) {
        _yaMostrada = true;
        final v = widget.prefs.leerVentana();
        await windowManager.show();
        if (v == null || v['maximizada'] != false) await windowManager.maximize();
      }
      await windowManager.show();
      if (_maximizadaAlEsconder) {
        _maximizadaAlEsconder = false;
        await windowManager.maximize();
      }
      if (await windowManager.isMinimized()) await windowManager.restore();
      await windowManager.focus();
    } catch (_) {}
  }

  /// El QR de la PC abre el celular con un link de una sección: se va a esa sección. Si todavía no
  /// estaba armada, el link queda guardado para que lo tome al armarse (ver tomarLinkPendiente).
  void _escucharLinks() {
    if (!Platform.isAndroid) return;
    try {
      _links = AppLinks().uriLinkStream.listen((u) {
        if (esLinkSerie(u)) {
          _conectarConLink(u);
          return;
        }
        final s = seccionDeLink(u);
        if (s == null) return;
        if (!_armadas.contains(s)) linkPendiente = u;
        nav.irA(s);
      }, onError: (_) {});
    } catch (_) {}
  }

  // ── Botones Atrás / Adelante del mouse (y Alt + ← / →), en TODA la app ───────────
  //  Llegan como botón del mouse (Listener del armado), como comando de Windows (WM_APPCOMMAND,
  //  canal «seriejb/nav») o por teclado. Una misma pulsación puede llegar por dos caminos: se
  //  descarta la repetida. Qué hace ATRÁS, en orden (lo primero que aplique):
  //    1. en Presupuestos, lo suyo de siempre (cerrar ventana o menú, volver a la lista, limpiar
  //       la búsqueda: ui/navegacion.dart);
  //    2. si en la sección hay una ventana abierta encima (o un panel que se cierra con «atrás»,
  //       como los de Trabajo), la cierra;
  //    3. si no, vuelve a donde estabas antes (otra sección o la pantalla general; si no hay un
  //       «antes», a la pantalla general).
  //  ADELANTE: en Presupuestos reabre el presupuesto del que saliste; si no, vuelve a la sección
  //  de la que te fuiste con Atrás.

  final _historial = <Seccion>[];
  final _adelanteHist = <Seccion>[];
  late Seccion _anterior;
  bool _porHistorial = false;
  DateTime? _ultimoBoton;
  bool? _ultimoDir;
  static const _canalNav = MethodChannel('seriejb/nav');

  bool _teclasNav(KeyEvent e) {
    if (e is! KeyDownEvent || !HardwareKeyboard.instance.isAltPressed || _intro) return false;
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      botonMouse(false);
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      botonMouse(true);
      return true;
    }
    return false;
  }

  void _punteroAbajo(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.mouse) return;
    if (e.buttons & kBackMouseButton != 0) botonMouse(false);
    if (e.buttons & kForwardMouseButton != 0) botonMouse(true);
  }

  /// Atrás (false) o Adelante (true).
  Future<void> botonMouse(bool adelante) async {
    if (!mounted || _intro) return;
    final ahora = DateTime.now();
    if (_ultimoBoton != null && _ultimoDir == adelante && ahora.difference(_ultimoBoton!).inMilliseconds < 350) return;
    _ultimoBoton = ahora;
    _ultimoDir = adelante;
    final s = nav.actual;
    if (s == Seccion.presupuestos && np.navegar(adelante)) return;
    if (!adelante && s != Seccion.inicio) {
      final n = _navs[s]!.currentState;
      if (n != null && await n.maybePop()) return;
    }
    final de = adelante ? _adelanteHist : _historial;
    final a = adelante ? _historial : _adelanteHist;
    // (sin historial, Atrás en una sección lleva a la pantalla general)
    if (de.isEmpty && (adelante || s == Seccion.inicio)) return;
    final destino = de.isEmpty ? Seccion.inicio : de.removeLast();
    a.add(s);
    _porHistorial = true;
    nav.irA(destino);
  }

  // ── Atrás (celular) ───────────────────────────────────────────────────────────

  Future<void> _atras() async {
    final s = nav.actual;
    if (s == Seccion.inicio) {
      await SystemNavigator.pop();
      return;
    }
    final atendio = await (_navs[s]!.currentState?.maybePop() ?? Future.value(false));
    if (atendio) return;
    if (nav.directo) {
      await SystemNavigator.pop();
    } else {
      nav.irA(Seccion.inicio);
    }
  }

  // ── Tema de lo que está a la vista ───────────────────────────────────────────

  bool get _oscuroAlaVista => nav.actual == Seccion.inicio ? _oscuroGeneral : (_oscuro[nav.actual] ?? _oscuroGeneral);

  void _cambioHora() {
    final o = temaOscuroSerie(_modoTema);
    if (o != _oscuroGeneral && mounted) setState(() => _oscuroGeneral = o);
    _bordesDelSistema();
  }

  void _cambiarTema(String modo) {
    widget.prefs.tema = modo;
    setState(() {
      _modoTema = modo;
      _oscuroGeneral = temaOscuroSerie(modo);
    });
    _bordesDelSistema();
  }

  void _temaDeSeccion(Seccion s, bool oscuro) {
    if (_oscuro[s] == oscuro) return;
    if (mounted) setState(() => _oscuro[s] = oscuro);
    if (s == nav.actual) _bordesDelSistema();
  }

  /// Lo que dibuja el sistema sigue al tema de lo que está a la vista: en la PC la barra de título;
  /// en el celular los íconos de la barra de arriba (hora, batería) y de los botones de abajo.
  void _bordesDelSistema() {
    final oscuro = _oscuroAlaVista;
    try {
      if (Platform.isWindows) {
        windowManager.setBrightness(oscuro ? Brightness.dark : Brightness.light);
      } else if (Platform.isAndroid) {
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
          statusBarBrightness: oscuro ? Brightness.dark : Brightness.light,
          systemNavigationBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
        ));
      }
    } catch (_) {}
  }

  // ── Guardar y cerrar ──────────────────────────────────────────────────────────

  Future<void> _guardarTodo() async {
    _respaldoAuto.guardarYa();
    await Future.wait([
      widget.registro.guardarAhora().then((_) {}, onError: (_) {}),
      widget.gastos.guardarAhora().then((_) {}, onError: (_) {}),
      widget.editor.guardarAhora().then((_) {}, onError: (_) {}),
    ]);
  }

  /// En el celular la app no «se cierra»: Android la manda al fondo y puede terminarla en cualquier
  /// momento. Apenas pasa al fondo se guardan las tres secciones (igual que al cerrar en la PC).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final sincros = <void Function(bool)>[
      if (widget.sincroTrabajo != null) widget.sincroTrabajo!.primerPlano,
      if (widget.sincroGastos != null) widget.sincroGastos!.primerPlano,
      if (widget.sincroPresupuestos != null) widget.sincroPresupuestos!.primerPlano,
    ];
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _guardarTodo();
      for (final f in sincros) {
        f(false);
      }
      if (Platform.isAndroid) {
        _marcarEnUso(false);
        // una vuelta extra en un par de minutos, por si recién no encontraba la PC
        if (_sincro.activa && _sincro.conectada) pedirVueltaAlIrse();
      }
    } else if (state == AppLifecycleState.resumed) {
      _cambioHora();
      if (Platform.isAndroid) {
        _marcarEnUso(true);
        // si la sincronización con la app cerrada trajo algo, se vuelven a leer los archivos
        widget.registro.recargarSiCambioAfuera();
        widget.gastos.recargarSiCambioAfuera();
        widget.editor.recargarSiCambioAfuera();
      }
      // el celular sincroniza al volver a la app (si está activada)
      for (final f in sincros) {
        f(true);
      }
    }
  }

  // ── Segundo plano (celular): lib/serie/segundo_plano.dart ─────────────────────
  Timer? _enUso, _tRescate;
  bool? _segundoPlanoProgramado;

  /// Marca «la app está abierta» (cada 30 s) en las tres secciones: la tarea de segundo plano no
  /// toca nada mientras tanto (no se pisan).
  void _marcarEnUso(bool si) {
    _enUso?.cancel();
    _tRescate?.cancel();
    void marcar() {
      widget.registro.almacen?.marcarEnUso();
      widget.gastos.almacen?.marcarEnUso();
      widget.editor.almacen?.marcarEnUso();
    }

    if (si) {
      marcar();
      _enUso = Timer.periodic(const Duration(seconds: 30), (_) => marcar());
      // con la app abierta: si alguna sección no encuentra la PC, recorrer la red buscándola
      _tRescate = Timer.periodic(const Duration(seconds: 45), (_) => _rescatarSiHaceFalta());
    } else {
      widget.registro.almacen?.soltarEnUso();
      widget.gastos.almacen?.soltarEnUso();
      widget.editor.almacen?.soltarEnUso();
    }
  }

  Future<void> _rescatarSiHaceFalta() async {
    if (!_sincro.noEncuentraLaPc) return;
    if (await _sincro.rescatar()) {
      widget.sincroTrabajo?.sincronizar(auto: true);
      widget.sincroGastos?.sincronizar(auto: true);
      widget.sincroPresupuestos?.sincronizar(auto: true);
    }
  }

  /// Con la sincronización activada y conectada, Android la hace también con la app cerrada.
  void _revisarSegundoPlano() {
    if (!Platform.isAndroid || !_sincro.disponible) return;
    final prender = _sincro.activa && _sincro.conectada;
    if (prender == _segundoPlanoProgramado) return;
    _segundoPlanoProgramado = prender;
    programarSegundoPlano(prender);
  }

  // ── Segundo plano (PC) ────────────────────────────────────────────────────────
  //  Serie JB queda abierta junto al reloj (como Drive, Mega u OBS), así las sincronizaciones por
  //  Wi-Fi siguen atendiendo al celular y abrir un acceso directo es instantáneo:
  //    · arranca con Windows sin ventana («--escondida»: lo pone el instalador en «Inicio»);
  //    · la X ESCONDE la ventana (antes guarda todo); la primera vez avisa con un globito;
  //    · el ícono junto al reloj: clic → la muestra; clic derecho → «Abrir» / «Salir».
  //  El ícono y su menú los hace el runner (windows/runner/flutter_window.cpp, canal
  //  «seriejb/bandeja»). Cerrar del todo: «Salir» del menú, o «--salir» (lo usa el instalador).
  static const _canalBandeja = MethodChannel('seriejb/bandeja');
  /// Si estaba maximizada cuando la X la escondió (al mostrarla, Windows la devolvería chica).
  bool _maximizadaAlEsconder = false;

  Future<Object?> _deLaBandeja(MethodCall c) async {
    if (c.method == 'mostrar') await _mostrar();
    if (c.method == 'salir') await _salir();
    return null;
  }

  /// La X: esconde la ventana (Serie JB sigue junto al reloj).
  Future<void> esconder() async {
    if (_cerrando) return;
    await _guardarTodo();
    await _guardarVentana();
    try {
      _maximizadaAlEsconder = await windowManager.isMaximized();
      await windowManager.hide();
    } catch (_) {}
    if (!widget.prefs.avisoBandeja) {
      widget.prefs.avisoBandeja = true;
      try {
        await _canalBandeja.invokeMethod('aviso', {
          'titulo': 'Serie JB sigue abierta',
          'texto': 'Quedó acá, junto al reloj. Clic en el ícono para volver; clic derecho → «Salir» para cerrarla del todo.',
        });
      } catch (_) {}
    }
  }

  @override
  void onWindowClose() => esconder();

  Future<void> _guardarVentana() async {
    try {
      if (await windowManager.isVisible()) {
        final max = await windowManager.isMaximized();
        final b = await windowManager.getBounds();
        widget.prefs.escribirVentana({'x': b.left, 'y': b.top, 'width': b.width, 'height': b.height, 'maximizada': max});
      }
    } catch (_) {}
  }

  /// Cierre del todo («Salir» del ícono junto al reloj, o «--salir» del instalador antes de
  /// actualizar; la X solo esconde: ver esconder). Como en las apps sueltas: si
  /// en Trabajo hay una jornada a medio cargar, o en Gastos una ventana abierta con algo sin
  /// guardar, primero pregunta (lo demás ya está guardado).
  Future<void> _salir({bool sinPreguntar = false}) async {
    if (_cerrando) return;
    if (!sinPreguntar) {
      if (_armadas.contains(Seccion.trabajo) && (_inicioTrabajo.currentState?.formularioSucio ?? false)) {
        nav.irA(Seccion.trabajo);
        await _mostrar();
        final ctx = _navs[Seccion.trabajo]!.currentContext;
        if (ctx == null || !ctx.mounted) return;
        final v = await et.elegir<int>(ctx, 'Hay algo a medio cargar', 'Tenés una jornada abierta que todavía no guardaste. Si cerrás ahora, eso se pierde (todo lo demás ya está guardado).', [('Volver al registro', 0, true), ('Cerrar igual', 1, false)]);
        if (v != 1) return;
      }
      if (_armadas.contains(Seccion.gastos) && (_navs[Seccion.gastos]!.currentState?.canPop() ?? false)) {
        nav.irA(Seccion.gastos);
        await _mostrar();
        final ctx = _navs[Seccion.gastos]!.currentContext;
        if (ctx == null || !ctx.mounted) return;
        final v = await eg.elegir<int>(ctx, 'Hay algo a medio cargar', 'Tenés una ventana abierta con algo que todavía no guardaste. Si cerrás ahora, eso se pierde (todo lo demás ya está guardado).', [('Volver', 0, true), ('Cerrar igual', 1, false)]);
        if (v != 1) return;
      }
    }
    _cerrando = true;
    await _guardarTodo();
    if (Platform.isWindows) {
      await _guardarVentana();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    }
  }

  // ── Armado ────────────────────────────────────────────────────────────────────

  ThemeData _temaGeneral(Brightness b) {
    final oscuro = b == Brightness.dark;
    final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: 'Inter');
    return base.copyWith(
      scaffoldBackgroundColor: oscuro ? const Color(0xFF09090B) : const Color(0xFFF5F5F7),
      colorScheme: base.colorScheme.copyWith(primary: oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB), onPrimary: Colors.white, surface: oscuro ? const Color(0xFF18181B) : Colors.white),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: oscuro ? const Color(0xFF3F3F46) : const Color(0xFF27272A), borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white),
      ),
    );
  }

  Widget _seccion(Seccion s) {
    if (!_armadas.contains(s)) return const SizedBox.shrink();
    final intro = s == widget.inicial;
    return switch (s) {
      Seccion.inicio => const SizedBox.shrink(),
      Seccion.trabajo => SeccionTrabajo(registro: widget.registro, sincro: widget.sincroTrabajo, nav: _navs[s]!, inicio: _inicioTrabajo, intro: intro, alTema: (o) => _temaDeSeccion(s, o)),
      Seccion.gastos => SeccionGastos(gastos: widget.gastos, sincro: widget.sincroGastos, nav: _navs[s]!, intro: intro, alTema: (o) => _temaDeSeccion(s, o)),
      Seccion.presupuestos => SeccionPresupuestos(editor: widget.editor, sincro: widget.sincroPresupuestos, nav: _navs[s]!, intro: intro, alTema: (o) => _temaDeSeccion(s, o)),
    };
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navGeneral,
      title: nombreSerie,
      debugShowCheckedModeBanner: false,
      theme: _claro,
      darkTheme: _oscuroT,
      themeMode: _oscuroGeneral ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: const Duration(milliseconds: 200),
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR'), Locale('es'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      scrollBehavior: const ComportamientoDesplazamiento(),
      // «Atrás» del celular: llega siempre acá (el Navigator de la pantalla general) y se le pasa a
      // lo que está a la vista.
      home: PopScope(
        canPop: false,
        onPopInvokedWithResult: (hecho, _) {
          if (!hecho) _atras();
        },
        child: InicioSerie(
          registro: widget.registro,
          gastos: widget.gastos,
          editor: widget.editor,
          avisos: _avisos,
          modoTema: _modoTema,
          alCambiarTema: _cambiarTema,
          sincro: _sincro,
          alAnotar: (c, a) => _anotarEnGastos(a),
          alPresupuesto: (c, a) async => _hacerPresupuesto(a),
        ),
      ),
      // letra del sistema muy grande: se respeta hasta un 20 % más (más que eso desarma las pantallas)
      builder: (c, general) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _punteroAbajo,
          child: Stack(children: [
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: Column(children: [
                if (!esCelular)
                  ListenableBuilder(
                    listenable: Listenable.merge([widget.registro, widget.gastos, widget.editor, _avisos]),
                    builder: (_, _) {
                      final l = _avisos.lista();
                      return _Pestanas(
                        actual: nav.actual,
                        oscuro: _oscuroAlaVista,
                        alElegir: nav.irA,
                        marcas: {
                          Seccion.gastos: l.where((a) => a.tipo == TipoAviso.gastos).length,
                          Seccion.presupuestos: l.where((a) => a.tipo == TipoAviso.presupuesto).length,
                        },
                      );
                    },
                  ),
                Expanded(
                  // Lo que no está a la vista queda vivo pero escondido: sin dibujarse, sin recibir
                  // toques ni teclado, y con sus animaciones quietas (TickerMode apagado: por eso
                  // sus atajos de teclado saben que no les toca; ver _atajos en cada inicio.dart).
                  child: Stack(fit: StackFit.expand, children: [
                    for (final s in Seccion.values)
                      Visibility(
                        visible: s == nav.actual,
                        maintainState: true,
                        child: FocusScope(
                          node: _scopes[s]!,
                          child: s == Seccion.inicio ? general! : _seccion(s),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
          // el cartel de los avisos (abajo, encima de cualquier sección)
          if (_toastAviso != null || _toastHecho != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, esCelular ? 12 : 24, esCelular ? 12 : 24),
                  child: Align(
                    alignment: esCelular ? Alignment.bottomCenter : Alignment.bottomRight,
                    child: _CartelAviso(
                      oscuro: _oscuroAlaVista,
                      aviso: _toastAviso,
                      fuente: _toastAviso == null ? null : _avisos.nombreFuente(_avisos.fuenteDe(_toastAviso!.perfil)),
                      sinPresupuesto: _toastPresupuesto,
                      hecho: _toastHecho,
                      alAnotar: () => _anotarEnGastos(_toastAviso!),
                      alEsperar: () {
                        _avisos.esperarCobro(_toastAviso!);
                        _toastListo('Queda en «Esperando cobro» (pantalla general).');
                      },
                      alPresupuesto: () => _hacerPresupuesto(_toastAviso!),
                      alDeshacer: _toastDeshacer,
                      alCerrar: _cerrarToast,
                    ),
                  ),
                ),
              ),
            ),
          // la intro de Serie JB, encima de todo mientras dura (se adelanta tocando)
          if (_intro) Positioned.fill(child: IntroSerie(oscuro: _oscuroGeneral, alTerminar: () => setState(() => _intro = false))),
        ]),
        ),
      ),
    );
  }
}

/// Las PESTAÑAS de arriba (PC): Inicio, Trabajo, Gastos y Presupuestos, como las del navegador.
/// (Antes era una barra a la izquierda, pero tapaba el borde desde donde se arrastra para abrir
/// el panel ☰ de cada sección; arriba queda libre, como en las apps sueltas.) Siguen el tema de lo
/// que está a la vista; el número ámbar son los avisos pendientes de esa sección.
/// Medidas fijas (las usa la prueba de Windows, .github/scripts/prueba-pc.ps1, para tocarlas):
/// alto [altoPestanas]; cada pestaña [anchoPestana] de ancho, separadas 4 px, desde x = 8.
const altoPestanas = 46.0, anchoPestana = 150.0;

class _Pestanas extends StatelessWidget {
  const _Pestanas({required this.actual, required this.oscuro, required this.alElegir, this.marcas = const {}});
  final Seccion actual;
  final bool oscuro;
  final ValueChanged<Seccion> alElegir;
  final Map<Seccion, int> marcas;

  @override
  Widget build(BuildContext context) {
    final fondo = oscuro ? const Color(0xFF0C0C0E) : const Color(0xFFFFFFFF);
    final borde = oscuro ? const Color(0x14FFFFFF) : const Color(0x14000000);
    return Container(
      height: altoPestanas,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(color: fondo, border: Border(bottom: BorderSide(color: borde))),
      child: Row(children: [
        for (final s in Seccion.values) ...[
          if (s != Seccion.inicio) const SizedBox(width: 4),
          _Pestana(seccion: s, on: actual == s, oscuro: oscuro, alElegir: alElegir, marca: marcas[s] ?? 0),
        ],
        const Spacer(),
      ]),
    );
  }
}

class _Pestana extends StatefulWidget {
  const _Pestana({required this.seccion, required this.on, required this.oscuro, required this.alElegir, this.marca = 0});
  final Seccion seccion;
  final bool on, oscuro;
  final ValueChanged<Seccion> alElegir;
  final int marca;
  @override
  State<_Pestana> createState() => _PestanaState();
}

class _PestanaState extends State<_Pestana> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.seccion;
    final on = widget.on;
    final o = widget.oscuro;
    final azul = o ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final texto = on ? azul : (_h ? (o ? const Color(0xFFFAFAFA) : const Color(0xFF18181B)) : (o ? const Color(0xFFA1A1AA) : const Color(0xFF52525B)));
    final fondo = on ? (o ? const Color(0x263B82F6) : const Color(0xFFEFF6FF)) : (_h ? (o ? const Color(0x0FFFFFFF) : const Color(0x0A000000)) : Colors.transparent);
    // (sin cartel al pasar el mouse: las pestañas quedan afuera de los Navigator, donde no hay
    // dónde dibujar carteles; el nombre ya está escrito)
    return Semantics(
      button: true,
      selected: on,
      label: s == Seccion.inicio ? 'Pantalla general de Serie JB' : s.nombre,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.alElegir(s),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: anchoPestana,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              IconoSeccion(s, size: 22),
              const SizedBox(width: 8),
              Flexible(child: Text(s.corto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 13.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: texto))),
              if (widget.marca > 0) ...[
                const SizedBox(width: 7),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(9)),
                  child: Center(child: Text('${widget.marca}', style: const TextStyle(fontFamily: 'Inter', fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, height: 1))),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// «$50.000»
String _plataSerie(int n) {
  final t = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${n < 0 ? '-' : ''}\$$t';
}

/// El cartel de abajo: «Anotaste un cobro en Trabajo… ¿lo anoto en Gastos?», o la confirmación.
class _CartelAviso extends StatelessWidget {
  const _CartelAviso({required this.oscuro, required this.aviso, required this.fuente, required this.sinPresupuesto, required this.hecho, required this.alAnotar, required this.alEsperar, required this.alPresupuesto, required this.alDeshacer, required this.alCerrar});
  final bool oscuro;
  final Aviso? aviso;
  final String? fuente;
  final bool sinPresupuesto;
  final String? hecho;
  final VoidCallback alAnotar, alEsperar, alPresupuesto, alCerrar;
  final VoidCallback? alDeshacer;

  @override
  Widget build(BuildContext context) {
    final fondo = oscuro ? const Color(0xFF1C1C1F) : const Color(0xFFFFFFFF);
    final borde = oscuro ? const Color(0x24FFFFFF) : const Color(0x1A000000);
    final fuerte = oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final azul = oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    TextStyle ts(double t, {FontWeight w = FontWeight.w400, Color? c}) => TextStyle(fontFamily: 'Inter', fontSize: t, fontWeight: w, color: c, height: 1.35, decoration: TextDecoration.none);
    Widget boton(String t, VoidCallback f, {bool principal = false}) => Material(
          color: principal ? const Color(0xFF2563EB) : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: principal ? BorderSide.none : BorderSide(color: borde)),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: f,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Text(t, style: ts(12.5, w: FontWeight.w700, c: principal ? Colors.white : fuerte))),
          ),
        );
    final a = aviso;
    final cuerpo = a == null
        ? Row(children: [
            const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF10B981)),
            const SizedBox(width: 10),
            Flexible(child: Text(hecho ?? '', style: ts(13.5, w: FontWeight.w600, c: fuerte))),
            if (alDeshacer != null) ...[const SizedBox(width: 12), boton('Deshacer', alDeshacer!)],
            const SizedBox(width: 4),
            IconButton(onPressed: alCerrar, icon: Icon(Icons.close_rounded, size: 18, color: tenue)),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Image.asset(imagenDe(Seccion.gastos), width: 30, height: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Cobro sin anotar en Gastos', style: ts(14.5, w: FontWeight.w800, c: fuerte)),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'En Trabajo anotaste '),
                      TextSpan(text: _plataSerie(a.falta), style: TextStyle(fontWeight: FontWeight.w800, color: oscuro ? const Color(0xFF34D399) : const Color(0xFF047857))),
                      TextSpan(text: ' (${fechaCorta(a.fecha)} · ${a.perfil}). En Gastos no está${(fuente ?? '').isNotEmpty ? '. ¿Lo anoto como ingreso de $fuente?' : '. ¿Lo anoto?'}'),
                      if (sinPresupuesto) const TextSpan(text: '\nTampoco hay un presupuesto para este trabajo.'),
                    ]),
                    style: ts(13, c: tenue),
                  ),
                ]),
              ),
              IconButton(onPressed: alCerrar, icon: Icon(Icons.close_rounded, size: 18, color: tenue), visualDensity: VisualDensity.compact),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              boton('Anotar en Gastos', alAnotar, principal: true),
              boton('Todavía no me pagaron', alEsperar),
              if (sinPresupuesto) boton('Hacer el presupuesto', alPresupuesto),
            ]),
          ]);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        padding: EdgeInsets.fromLTRB(16, a == null ? 8 : 14, a == null ? 6 : 8, a == null ? 8 : 14),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: a == null ? borde : azul.withValues(alpha: 0.45)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: oscuro ? 0.5 : 0.16), blurRadius: 30, offset: const Offset(0, 10))],
        ),
        child: cuerpo,
      ),
    );
  }
}
