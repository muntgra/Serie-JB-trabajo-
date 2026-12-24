// =====================================================================================
//  EL MARCO DE SERIE JB: una ventana, una pantalla general y las cuatro secciones
// =====================================================================================
//  CÓMO ESTÁ ARMADO
//    MaterialApp (tema de la pantalla general)
//      └ builder → _Marco
//            (sin pestañas: en PC y celular se pasa de una a otra con la fila «Serie JB» del
//             menú ☰ de cada sección, lib/serie/cambiar.dart; en la PC también Ctrl + 1…5)
//            └ IndexedStack: [pantalla general, Trabajo, Gastos, Presupuestos, Calendario]
//    (dic 2026: entró la quinta, Calendario JB: lib/calendario/app.dart. Sus avisos grandes los
//     pone el marco arriba de todo, y su «Lo hice» ofrece anotar la jornada en Trabajo.)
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
//    · El QR de la sincronización (link seriejb://conectar …) lleva a la pantalla general.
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

import '../calendario/app.dart';
import '../calendario/datos/agenda.dart' as ca;
import '../calendario/datos/modelo.dart' as cm;
import '../calendario/datos/recordatorios.dart' as cr;
import '../calendario/datos/red.dart' as rc;
import '../calendario/datos/sistema.dart' as cs;
import '../calendario/datos/puente.dart' as cp;
import '../calendario/ui/alerta.dart' as cal;
import '../calendario/ui/gestion.dart' as cg show abrirHechos;
import '../gastos/ui/ficha.dart' as gf show verMovimiento;
import '../gastos/app.dart';
import '../gastos/datos/gastos.dart';
import '../gastos/datos/red.dart' as rg;
import '../gastos/ui/estilo.dart' as eg show elegir;
import '../presupuestos/app.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/red.dart' as rp;
import '../presupuestos/ui/inicio.dart' as pi show InicioState;
import '../presupuestos/ui/navegacion.dart' as np;
import '../trabajo/app.dart';
import '../trabajo/datos/red.dart' as rt;
import '../trabajo/datos/registro.dart';
import '../trabajo/ui/desplazamiento.dart';
import '../trabajo/ui/estilo.dart' as et show elegir;
import '../trabajo/ui/inicio.dart' as it;
import 'avisos_serie.dart';
import 'cambiar.dart';
import 'detalle_aviso.dart';
import 'calendario_serie.dart';
import 'vinculos.dart';
import 'frecuentes_calendario.dart';
import 'frecuentes_serie.dart';
import 'inicio_serie.dart';
import 'intro_serie.dart';
import 'respaldo_auto.dart';
import 'respaldo_serie.dart';
import 'rutas.dart';
import 'movimiento.dart';
import 'secciones.dart';
import 'segundo_plano.dart';
import 'sincro_serie.dart';
import 'timbre.dart';
import 'ventanas_frecuentes.dart';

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
    this.agenda,
    this.sincroCalendario,
    this.recordatorios,
    this.sistema,
    this.ahoraCalendario,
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
  /// CALENDARIO JB (dic 2026): sus datos, su sincronizador, los avisos (recordatorios) y, en el
  /// celular, lo del sistema (siempre activa, Google Calendar / Gemini, el widget). Si no se pasa
  /// la agenda (pruebas viejas), la sección arranca vacía.
  final ca.Agenda? agenda;
  final rc.Sincronizador? sincroCalendario;
  final cr.Recordatorios? recordatorios;
  final cs.Sistema? sistema;
  /// Pruebas: la «hora de ahora» del Calendario.
  final DateTime? ahoraCalendario;
  /// La intro animada de Serie JB al abrir la pantalla general (las pruebas la apagan).
  final bool introGeneral;
  /// Arrancó con Windows, sin ventana («--escondida»): sin intro; la ventana se arma al mostrarla.
  final bool escondida;
  /// Dónde va el respaldo automático (null: la carpeta de siempre; las pruebas usan una temporal).
  final String? carpetaRespaldoAuto;

  @override
  State<SerieApp> createState() => SerieAppState();
}

class SerieAppState extends State<SerieApp> with WindowListener, WidgetsBindingObserver, TickerProviderStateMixin {
  late final SerieNav nav = serie = SerieNav(widget.inicial);
  /// Los datos del Calendario (los de main.dart, o vacíos en pruebas viejas).
  late final ca.Agenda _agenda = widget.agenda ?? ca.Agenda();
  /// Los avisos GRANDES del Calendario («¡Ahora! Cambiar tablero»): arriba de todo, en cualquier
  /// sección (lib/calendario/ui/alerta.dart).
  final _avisosCal = ValueNotifier<List<cr.Aviso>>([]);
  final _navGeneral = GlobalKey<NavigatorState>();
  final _navs = {for (final s in Seccion.values) s: GlobalKey<NavigatorState>()};
  final _scopes = {for (final s in Seccion.values) s: FocusScopeNode(debugLabel: 'serie-${s.clave}')};
  final _inicioTrabajo = GlobalKey<it.InicioState>();
  final _inicioPresupuestos = GlobalKey<pi.InicioState>();
  /// Secciones ya armadas (se arman la primera vez que se muestran).
  final _armadas = <Seccion>{};
  /// EL CAMBIO DE SECCIÓN ANIMADO (lib/serie/movimiento.dart): [_saliendo] es la que se va; las
  /// dos se dibujan mientras [_paso] corre (0 → 1) y después solo queda la nueva.
  late final AnimationController _paso = AnimationController(vsync: this, duration: Ritmo.seccion, value: 1);
  Seccion? _saliendo;
  /// Si el tema de cada sección quedó oscuro (para el cartel de avisos y la barra de Windows).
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
    // (los avisos se crean PRIMERO: escuchan a las secciones para tirar su lista guardada, y eso
    // tiene que pasar antes que los «avisos al guardar» de abajo, que la vuelven a pedir)
    _avisos.hashCode;
    // una sola ventana de Contactos y Lugares para todas las secciones (lib/serie/ventanas_frecuentes.dart)
    VentanasFrecuentes.configurar(editor: widget.editor, registro: widget.registro, verTrabajos: _verTrabajos, verPresupuestos: _verPresupuestos);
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
    respaldoSerie = RespaldoSerie(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, agenda: _agenda, prefs: widget.prefs, contextoDe: _contextoDe);
    // aviso al guardar: lo que ya estaba no avisa
    _firmas.addAll(_firmasDeJornadas());
    widget.registro.addListener(_cambioJornadas);
    // aviso al cambiar en Gastos un ingreso / gasto vinculado con una jornada: lo que ya estaba no avisa
    _clavesCambioGastos.addAll(_cambiosEnGastos());
    widget.gastos.addListener(_cambioGastos);
    // aviso al marcar un presupuesto «Aceptado»: los que ya estaban no avisan
    _estados.addAll(_estadosDePresupuestos());
    widget.editor.addListener(_cambioPresupuestos);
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
    _frecuentesCal.iniciar();
    // ── el Calendario dentro de Serie JB ──
    // · la hora de un aviso: la tarjeta grande arriba de todo (y en la PC la ventana se muestra)
    widget.recordatorios?.alAvisar = _avisoCalendario;
    // · un toque en el widget del celular (un día o el +): va al Calendario (Sistema.pedido lo lee
    //   su pantalla)
    widget.sistema?.pedido.addListener(_pedidoWidget);
    if (widget.sistema?.pedido.value != null) nav.irA(Seccion.calendario);
    // · «¿Qué pasó? → Lo hice» con un trabajo: ofrecer anotarlo en el Registro de Trabajo
    cp.alHechoEnSerie = _hechoEnCalendario;
    // los vínculos entre secciones (el bloque «Relacionado»: lib/serie/vinculos.dart)
    vinculosSerie = VinculosSerie(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, agenda: _agenda, ir: _irAVinculo);
    // Launcher JB: si se abrió para ir directo a algo, ir ahí (lib/serie/resumen_launcher.dart)
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          _irDesdeLauncher(await canalSerie.invokeMethod<String>('vinculo'));
        } catch (_) {}
      });
    }
    // el número de avisos de la fila «Serie JB» del menú ☰ (lib/serie/cambiar.dart)
    _cambiosMarcas = Listenable.merge([widget.registro, widget.gastos, widget.editor, _agenda, _avisos])..addListener(_marcas);
    // si el aviso del cartel quedó contestado (en el otro aparato, al sincronizar), el cartel se va
    _avisos.addListener(_avisoVigente);
    _marcasYa();
    // el respaldo automático de todo, en la carpeta «Respaldo automático» (lib/serie/respaldo_auto.dart)
    respaldoAutoSerie = _respaldoAuto..iniciar();
    if (Platform.isAndroid) {
      _marcarEnUso(true);
      // (la ventana de sincronización muestra «Conectada aunque no la abras» con sus tres pasos)
      if (widget.sistema != null) _sincro.fondo = FondoCelular(agenda: _agenda, sistema: widget.sistema!);
      _sincro.addListener(_revisarSegundoPlano);
      _revisarSegundoPlano();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _bordesDelSistema());
  }

  @override
  void dispose() {
    VentanasFrecuentes.olvidar();
    _paso.dispose();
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
    widget.gastos.removeListener(_cambioGastos);
    widget.editor.removeListener(_cambioPresupuestos);
    _tToast?.cancel();
    _avisos.dispose();
    _enUso?.cancel();
    _tRescate?.cancel();
    _sincro.removeListener(_revisarSegundoPlano);
    _sincro.dispose();
    _frecuentes.dispose();
    _frecuentesCal.dispose();
    widget.sistema?.pedido.removeListener(_pedidoWidget);
    if (identical(cp.alHechoEnSerie, _hechoEnCalendario)) cp.alHechoEnSerie = null;
    if (vinculosSerie?.registro == widget.registro) vinculosSerie = null;
    _avisosCal.dispose();
    _cambiosMarcas?.removeListener(_marcas);
    _tMarcas?.cancel();
    _respaldoAuto.dispose();
    if (identical(respaldoAutoSerie, _respaldoAuto)) respaldoAutoSerie = null;
    if (Platform.isWindows) _canalBandeja.setMethodCallHandler(null);
    HardwareKeyboard.instance.removeHandler(_teclasNav);
    for (final f in _scopes.values) {
      f.dispose();
    }
    super.dispose();
  }

  Listenable? _cambiosMarcas;

  Timer? _tMarcas;

  /// Avisos pendientes por sección → [marcasSerie] (solo avisa si cambió el número). Espera un
  /// momento a que se termine de escribir (no recalcula a cada letra).
  void _marcas() {
    _tMarcas?.cancel();
    _tMarcas = Timer(const Duration(milliseconds: 400), _marcasYa);
  }

  void _marcasYa() {
    if (!mounted) return;
    final l = _avisos.lista();
    final m = {
      Seccion.trabajo: l.where((a) => a.tipo == TipoAviso.trabajo).length,
      Seccion.gastos: l.where((a) => a.tipo == TipoAviso.gastos || a.tipo == TipoAviso.gasto || a.tipo == TipoAviso.cambio).length,
      Seccion.presupuestos: l.where((a) => a.tipo == TipoAviso.presupuesto).length,
      // (Calendario: los trabajos que ya pasaron y esperan «¿Qué pasó?»)
      Seccion.calendario: _agenda.paraRevisar(ahora: widget.ahoraCalendario).length,
    };
    final antes = marcasSerie.value;
    if (m.length != antes.length || m.entries.any((e) => antes[e.key] != e.value)) marcasSerie.value = m;
  }

  // ── Pasar de una sección a otra ───────────────────────────────────────────────

  void _cambioSeccion() {
    if (!mounted) return;
    // historial para Atrás / Adelante del mouse (lo que no vino del propio historial)
    if (nav.actual != _anterior) {
      // (la animación: la anterior se desvanece mientras la nueva aparece)
      final dur = ritmo(context, Ritmo.seccion);
      if (dur > Duration.zero && _armadas.contains(_anterior)) {
        _saliendo = _anterior;
        _paso.duration = dur;
        _paso.forward(from: 0).whenCompleteOrCancel(() {
          if (mounted && _paso.value == 1) setState(() => _saliendo = null);
        });
      } else {
        _saliendo = null;
        _paso.value = 1;
      }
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
        for (final j in widget.registro.jornadas.values) '${j['id']}': '${j['income']}|${j['expense']}|${j['date']}|${j['status']}|${j['noCharge']}|${j['profile']}',
      };

  /// El cartel de abajo: un aviso para contestar en el momento, o la confirmación de lo hecho.
  Aviso? _toastAviso;
  bool _toastPresupuesto = false;
  String? _toastHecho;
  VoidCallback? _toastDeshacer;
  /// El nombre del botón del cartel de confirmación («Deshacer», o «Anotar en Trabajo»).
  String _toastAccion = 'Deshacer';
  Timer? _tToast;

  void _cambioJornadas() {
    final ahora = _firmasDeJornadas();
    final cambiadas = [for (final e in ahora.entries) if (_firmas[e.key] != e.value) e.key];
    _firmas
      ..clear()
      ..addAll(ahora);
    // (lo que LLEGA del otro aparato no pregunta acá: la pregunta la contesta quien anotó la
    // jornada; si queda sin contestar, sigue en «Para revisar», que se actualiza sola. Antes la PC
    // mostraba el cartel aunque en el celular ya se hubiera anotado el ingreso)
    if (widget.registro.desdeSincro) return;
    // (muchas jornadas de golpe = un respaldo importado o la primera sincronización: no se
    // pregunta nada en el momento; lo que haga falta queda en «Para revisar»)
    if (cambiadas.isEmpty || cambiadas.length > 3) return;
    final hoy = DateTime.now();
    final recientes = _avisos.lista(hoy: hoy).where((a) {
      if (!cambiadas.contains(a.id)) return false;
      // (el cobro o el gasto de una jornada vieja que corregiste: avisa igual, cualquiera sea la fecha)
      if (a.tipo == TipoAviso.cambio) return !a.cambio!.enGastos;
      final d = DateTime.tryParse(a.fecha);
      return d != null && hoy.difference(d).inDays <= 7;
    }).toList();
    // (lo que se pregunta primero: un cambio de un vínculo, después el cobro, después el gasto)
    final g = recientes.where((a) => a.tipo == TipoAviso.cambio).firstOrNull ??
        recientes.where((a) => a.tipo == TipoAviso.gastos).firstOrNull ??
        recientes.where((a) => a.tipo == TipoAviso.gasto).firstOrNull;
    if (g == null) return;
    final sinPresupuesto = recientes.any((a) => a.tipo == TipoAviso.presupuesto && a.id == g.id);
    // (un momento después: la ventana de la jornada ya se cerró y, si la jornada llegó del otro
    // aparato, ya llegó también su ingreso de Gastos —las secciones se sincronizan una detrás de
    // otra—: así no aparece un cartel que se va solo al segundo)
    Timer(const Duration(milliseconds: 2500), () {
      // (si mientras tanto quedó contestado —en el otro aparato o por importar—, no se muestra)
      if (!mounted || !_avisos.lista().any((x) => x.clave == g.clave)) return;
      setState(() {
        _toastAviso = g;
        _toastPresupuesto = sinPresupuesto;
        _toastHecho = null;
      });
      _tToast?.cancel();
      _tToast = Timer(const Duration(seconds: 40), _cerrarToast);
    });
  }

  /// Aviso al cambiar en GASTOS un ingreso o gasto vinculado con una jornada (corregiste $60.000 por
  /// $6.000): el cartel ofrece llevar el cambio a la jornada. Lo que llega del otro aparato no
  /// pregunta acá (se pregunta en el aparato donde se cambió; si no, queda en «Para revisar»).
  final _clavesCambioGastos = <String>{};
  Set<String> _cambiosEnGastos() => {for (final a in _avisos.cambios()) if (a.cambio!.enGastos) a.clave};

  void _cambioGastos() {
    final desdeSincro = widget.gastos.desdeSincro;
    final ahora = _cambiosEnGastos();
    final nuevos = ahora.difference(_clavesCambioGastos);
    _clavesCambioGastos
      ..clear()
      ..addAll(ahora);
    if (desdeSincro || nuevos.isEmpty || nuevos.length > 3) return;
    // (un momento después: la ventana del movimiento ya se cerró)
    Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final a = _avisos.lista().where((x) => nuevos.contains(x.clave)).firstOrNull;
      if (a == null) return;
      setState(() {
        _toastAviso = a;
        _toastPresupuesto = false;
        _toastHecho = null;
      });
      _tToast?.cancel();
      _tToast = Timer(const Duration(seconds: 40), _cerrarToast);
    });
  }

  /// Lo que hace el botón principal de un aviso, según su tipo.
  Future<void> _accionAviso(Aviso a) => switch (a.tipo) {
        TipoAviso.trabajo => _anotarEnTrabajo(a),
        TipoAviso.gasto => _anotarGasto(a),
        TipoAviso.cambio => _aplicarCambio(a),
        _ => _anotarEnGastos(a),
      };

  /// El botón secundario del cartel («Todavía no me pagaron» / «Después» / «Ya está» / «Dejar como está»).
  void _secundarioAviso(Aviso a) {
    switch (a.tipo) {
      case TipoAviso.trabajo:
        _toastListo('Queda en «Para revisar» (pantalla general).');
      case TipoAviso.gasto:
        _avisos.descartar(a);
        _toastListo('Listo: no vuelve a avisar por ese gasto.', deshacer: () {
          _avisos.volverAAvisar([a.clave]);
          _cerrarToast();
        });
      case TipoAviso.cambio:
        _avisos.dejarComoEsta(a);
        _toastListo('Quedan como están (distintos a propósito).');
      default:
        _avisos.esperarCobro(a);
        _toastListo('Queda en «Esperando cobro» (pantalla general).');
    }
  }

  /// «Anotar en Gastos» de un gasto de la jornada: si el entorno no tiene categoría elegida, pregunta cuál.
  Future<void> _anotarGasto(Aviso a) async {
    var cat = _avisos.categoriaGastoDe(a.perfil);
    if (cat == null) {
      final c = _ctxVentanas;
      if (c == null || widget.gastos.cats.isEmpty) return;
      cat = await showDialog<String>(
        context: c,
        // (en el navegador de la sección a la vista: el de la app entera queda escondido adentro de la
        //  pantalla general cuando se está en una sección, y la pregunta no se veía)
        useRootNavigator: false,
        builder: (d) => SimpleDialog(
          title: Text('¿En qué categoría de Gastos van los gastos de «${a.perfil}»?'),
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text('Se acuerda para la próxima (se puede cambiar en cada gasto).', style: TextStyle(fontSize: 13, color: Theme.of(d).hintColor))),
            for (final s in widget.gastos.cats) SimpleDialogOption(onPressed: () => Navigator.pop(d, '${s['id']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${s['name']}'))),
          ],
        ),
      );
      if (cat == null || !mounted) return;
    }
    final id = _avisos.anotarGasto(a, categoria: cat);
    _toastListo('Gasto anotado en Gastos: ${_plataSerie(a.falta)} · ${_avisos.nombreCategoria(cat)}', deshacer: () {
      widget.gastos.borrarMovimiento(id);
      _cerrarToast();
    });
  }

  /// «Actualizar la jornada» / «Actualizar en Gastos» (aviso de cambio), con «Deshacer».
  Future<void> _aplicarCambio(Aviso a) async {
    final c = a.cambio!;
    final deshacer = _avisos.aplicarCambio(a);
    if (deshacer == null) {
      _cerrarToast();
      return;
    }
    _clavesCambioGastos
      ..clear()
      ..addAll(_cambiosEnGastos());
    final que = c.ingreso ? 'el cobro' : 'los gastos';
    _toastListo(c.enGastos ? 'Jornada actualizada: $que ahora es ${_plataSerie(c.propuesto)}' : 'Gastos actualizado: ${_plataSerie(c.propuesto)}', deshacer: () {
      deshacer();
      _clavesCambioGastos
        ..clear()
        ..addAll(_cambiosEnGastos());
      _cerrarToast();
    });
  }

  /// «id → estado» de cada presupuesto, para darse cuenta de cuál pasó a «Aceptado» / «Terminado»
  /// (a mano o desde el celular).
  final _estados = <String, String>{};
  Map<String, String> _estadosDePresupuestos() => {for (final x in widget.editor.lista) x.id: x.estado};

  void _cambioPresupuestos() {
    final ahora = _estadosDePresupuestos();
    final nuevos = [
      for (final e in ahora.entries)
        if (_estados[e.key] != e.value && (e.value == 'aceptado' || e.value == 'terminado') && _estados[e.key] != 'aceptado' && _estados[e.key] != 'terminado') e.key,
    ];
    _estados
      ..clear()
      ..addAll(ahora);
    if (widget.editor.desdeSincro) return; // (llegó del otro aparato: se pregunta allá)
    if (nuevos.isEmpty || nuevos.length > 3) return;
    final a = _avisos.aceptadosSinJornada().where((x) => nuevos.contains(x.id) && !_avisos.descartados.contains(x.clave)).firstOrNull;
    if (a == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _toastAviso = a;
        _toastPresupuesto = false;
        _toastHecho = null;
      });
      _tToast?.cancel();
      _tToast = Timer(const Duration(seconds: 40), _cerrarToast);
    });
  }

  /// «Anotar en Trabajo» (presupuesto aceptado): va a Trabajo y abre «Nueva Jornada» ya llena con
  /// el presupuesto (no la guarda: se revisa el horario y la forma de pago y se guarda a mano; al
  /// guardarla, el aviso de Gastos ofrece anotar el ingreso).
  Future<void> _anotarEnTrabajo(Aviso a) async {
    _cerrarToast();
    final c = await _contextoDe(Seccion.trabajo);
    if (c == null || !mounted) return;
    for (var i = 0; i < 3 && _inicioTrabajo.currentState == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final t = _inicioTrabajo.currentState;
    if (t == null || !mounted) return;
    if (t.formularioSucio) {
      _toastListo('Tenés una jornada sin guardar en Trabajo: guardala o descartala y volvé a tocar «Anotar en Trabajo».');
      return;
    }
    t.abrirFormulario(deIA: a.jornada);
  }

  void _avisoVigente() {
    final a = _toastAviso;
    if (a == null) return;
    if (!_avisos.lista().any((x) => x.clave == a.clave)) _cerrarToast();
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

  void _toastListo(String texto, {VoidCallback? deshacer, String accion = 'Deshacer'}) {
    _tToast?.cancel();
    setState(() {
      _toastAviso = null;
      _toastHecho = texto;
      _toastDeshacer = deshacer;
      _toastAccion = accion;
    });
    // (una pregunta —«¿Lo anotás en Trabajo?»— da más tiempo que una confirmación)
    _tToast = Timer(Duration(seconds: accion == 'Deshacer' ? 7 : 25), _cerrarToast);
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
        useRootNavigator: false,
        builder: (d) => SimpleDialog(
          title: Text('¿De qué fuente es el cobro de «${a.perfil}»?'),
          children: [
            for (final s in widget.gastos.srcs) SimpleDialogOption(onPressed: () => Navigator.pop(d, '${s['id']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${s['name']}'))),
          ],
        ),
      );
      if (fuente == null || !mounted) return;
    }
    if (!mounted) return;
    final cuando = await _cuandoCobraste(a);
    if (cuando == null || !mounted) return;
    final id = _avisos.anotarEnGastos(a, fuente: fuente, fecha: cuando.$1, hora: cuando.$2);
    final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(cuando.$1);
    final dia = cuando.$1 == isoDiaSerie(DateTime.now()) ? 'hoy' : (d == null ? cuando.$1 : '${d[3]}/${d[2]}');
    _toastListo('Anotado en Gastos: ${_plataSerie(a.falta)} · ${_avisos.nombreFuente(fuente)} · $dia${cuando.$2.isEmpty ? '' : ' ${cuando.$2}'}', deshacer: () {
      widget.gastos.borrarMovimiento(id);
      _cerrarToast();
    });
  }

  /// «Anotar en Gastos» → ¿CUÁNDO te pagaron? (dic 2026: Javier terminó un trabajo, le pagaron dos
  /// horas después y el ingreso quedó en el día y la hora de la jornada, difícil de encontrar).
  /// Devuelve (fecha ISO, hora «HH:MM» o '') o null si se cerró sin elegir.
  Future<(String, String)?> _cuandoCobraste(Aviso a) async {
    final c = _ctxVentanas;
    if (c == null) return null;
    String dos(int n) => n.toString().padLeft(2, '0');
    final ahora = DateTime.now();
    final hoy = isoDiaSerie(ahora);
    final horaAhora = '${dos(ahora.hour)}:${dos(ahora.minute)}';
    final fin = '${a.jornada['endTime'] ?? ''}';
    final finOk = RegExp(r'^\d{1,2}:\d{2}$').hasMatch(fin);
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(a.fecha);
    final diaJornada = m == null ? a.fecha : '${m[3]}/${m[2]}/${m[1]}';
    Widget opcion(BuildContext d, String titulo, String detalle, String valor) => SimpleDialogOption(
          onPressed: () => Navigator.pop(d, valor),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(detalle, style: TextStyle(fontSize: 13, color: Theme.of(d).colorScheme.onSurfaceVariant)),
            ]),
          ),
        );
    final r = await showDialog<String>(
      context: c,
      useRootNavigator: false,
      builder: (d) => SimpleDialog(
        title: Text('¿Cuándo te llegó el cobro de ${_plataSerie(a.falta)}?'),
        children: [
          opcion(d, 'Ahora', 'Hoy a las $horaAhora (lo más común: lo anotás cuando te llega)', 'ahora'),
          opcion(d, 'Cuando terminó el trabajo', 'El día de la jornada, $diaJornada${finOk ? ' a las $fin' : ''}', 'jornada'),
          opcion(d, 'Otra fecha y hora…', 'Elegís el día y la hora', 'otra'),
        ],
      ),
    );
    if (r == null || !mounted) return null;
    if (r == 'ahora') return (hoy, horaAhora);
    if (r == 'jornada') return (a.fecha, finOk ? fin : '');
    final c2 = _ctxVentanas;
    if (c2 == null) return null;
    final f = await showDatePicker(context: c2, useRootNavigator: false, initialDate: ahora, firstDate: DateTime(2000), lastDate: DateTime(2100, 12, 31), locale: const Locale('es', 'AR'));
    if (f == null || !mounted) return null;
    final c3 = _ctxVentanas;
    if (c3 == null) return null;
    final h = await showTimePicker(
      context: c3,
      useRootNavigator: false,
      initialTime: TimeOfDay.fromDateTime(ahora),
      builder: (x, ch) => MediaQuery(data: MediaQuery.of(x).copyWith(alwaysUse24HourFormat: true), child: ch!),
    );
    if (!mounted) return null;
    return (isoDiaSerie(f), h == null ? '' : '${dos(h.hour)}:${dos(h.minute)}');
  }

  /// Contactos / Lugares de la pantalla general → «Ver sus trabajos»: va a Registro de Trabajo con
  /// el historial de ese contacto o las jornadas de esa dirección.
  Future<void> _verTrabajos(String texto, bool contacto) async {
    final c = await _contextoDe(Seccion.trabajo);
    if (c == null || !mounted) return;
    for (var i = 0; i < 3 && _inicioTrabajo.currentState == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    _inicioTrabajo.currentState?.verTrabajosDe(texto, contacto: contacto);
  }

  /// … → «Ver sus presupuestos»: va a Presupuestos con ese contacto o esa dirección buscados.
  Future<void> _verPresupuestos(String texto) async {
    final c = await _contextoDe(Seccion.presupuestos);
    if (c == null || !mounted) return;
    for (var i = 0; i < 3 && _inicioPresupuestos.currentState == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    _inicioPresupuestos.currentState?.verPresupuestos(texto);
  }

  /// El bloque «Relacionado» (lib/serie/vinculos.dart): va a la sección de la otra punta y la
  /// abre (la jornada en su formulario, el presupuesto en el editor, el movimiento en su ventana,
  /// los hechos del Calendario).
  Future<void> _irAVinculo(Vinculo v) async {
    final s = switch (v.tipo) {
      TipoVinculo.jornada => Seccion.trabajo,
      TipoVinculo.movimiento => Seccion.gastos,
      TipoVinculo.presupuesto => Seccion.presupuestos,
      TipoVinculo.hecho => Seccion.calendario,
    };
    final c = await _contextoDe(s);
    if (c == null || !mounted) return;
    for (var i = 0; i < 4; i++) {
      final listo = switch (s) {
        Seccion.trabajo => _inicioTrabajo.currentState != null,
        Seccion.presupuestos => _inicioPresupuestos.currentState != null,
        _ => _navs[s]!.currentState?.overlay != null,
      };
      if (listo) break;
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    switch (v.tipo) {
      case TipoVinculo.jornada:
        final t = _inicioTrabajo.currentState;
        if (t == null) return;
        if (t.formularioSucio && t.formId != v.id) {
          _toastListo('Tenés una jornada sin guardar en Trabajo: guardala o descartala y volvé a tocar el vínculo.');
          return;
        }
        t.abrirFormulario(id: v.id);
      case TipoVinculo.presupuesto:
        if (_inicioPresupuestos.currentState?.abrirPorId(v.id) == false) _toastListo('Ese presupuesto ya no está (se borró).');
      case TipoVinculo.movimiento:
        final ctx = _navs[Seccion.gastos]!.currentState?.overlay?.context;
        // (la FICHA para ver, con «Editar»: lib/gastos/ui/ficha.dart)
        if (ctx != null) await gf.verMovimiento(ctx, widget.gastos, v.id);
      case TipoVinculo.hecho:
        final ctx = _navs[Seccion.calendario]!.currentState?.overlay?.context;
        if (ctx != null) await cg.abrirHechos(ctx, _agenda);
    }
  }

  void _hacerPresupuesto(Aviso a) {
    _avisos.hacerPresupuesto(a);
    _cerrarToast();
    nav.irA(Seccion.presupuestos);
  }

  // ── Sincronización única y contactos / lugares compartidos ─────────────────────
  late final SincroSerie _sincro = SincroSerie(trabajo: widget.sincroTrabajo, gastos: widget.sincroGastos, presupuestos: widget.sincroPresupuestos, calendario: widget.sincroCalendario);
  late final FrecuentesSerie _frecuentes = FrecuentesSerie(registro: widget.registro, editor: widget.editor);
  late final FrecuentesCalendario _frecuentesCal = FrecuentesCalendario(editor: widget.editor, agenda: _agenda);
  late final RespaldoAuto _respaldoAuto = RespaldoAuto(registro: widget.registro, gastos: widget.gastos, editor: widget.editor, agenda: _agenda, carpeta: widget.carpetaRespaldoAuto);

  // ── El Calendario dentro de Serie JB ─────────────────────────────────────────────

  /// Llegó la hora de algo de la agenda: la tarjeta grande (arriba de todo, en cualquier sección).
  /// En la PC además la ventana se muestra aunque estuviera junto al reloj (la alarma y el titileo
  /// de la barra los pone el runner: canal «seriejb/bandeja», «alarma»).
  void _avisoCalendario(cr.Aviso a) {
    _avisosCal.value = [a, for (final x in _avisosCal.value) if (x.clave != a.clave) x];
    if (Platform.isWindows) _mostrar();
  }

  /// El widget del celular pidió abrir un día (o agendar): al Calendario.
  void _pedidoWidget() {
    if (widget.sistema?.pedido.value != null) nav.irA(Seccion.calendario);
  }

  /// «¿Qué pasó? → Lo hice» con un TRABAJO del Calendario: ofrece anotarlo en el Registro de
  /// Trabajo (abre «Nueva Jornada» ya llena; se revisa y se guarda a mano, y de ahí sigue el aviso
  /// de siempre de Gastos).
  void _hechoEnCalendario(cm.Evento e, int cobro, bool cobrado, String nota) {
    if (!mounted || e.tipo != cm.TipoEvento.trabajo) return;
    // (el hecho que acaba de quedar en el Calendario: la jornada lo recuerda —lib/serie/vinculos.dart—)
    final h = _agenda.hechos.firstOrNull;
    final j = jornadaDesdeEvento(e, cobro: cobro, cobrado: cobrado, nota: nota, entorno: _avisos.entornoPropio, hecho: h != null && h.titulo == e.titulo ? h.id : null);
    _toastListo('«${e.titulo}» quedó en Hechos. ¿Lo anotás en el Registro de Trabajo?', deshacer: () {
      _cerrarToast();
      _anotarJornada(j);
    }, accion: 'Anotar en Trabajo');
  }

  /// Va a Trabajo y abre «Nueva Jornada» con [j] (sin guardarla).
  Future<void> _anotarJornada(Map<String, dynamic> j) async {
    final c = await _contextoDe(Seccion.trabajo);
    if (c == null || !mounted) return;
    for (var i = 0; i < 3 && _inicioTrabajo.currentState == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final t = _inicioTrabajo.currentState;
    if (t == null || !mounted) return;
    if (t.formularioSucio) {
      _toastListo('Tenés una jornada sin guardar en Trabajo: guardala o descartala y volvé a probar.');
      return;
    }
    t.abrirFormulario(deIA: j);
  }

  /// El QR único de la PC abrió la app (o llegó con la app abierta): conecta las tres.
  Future<void> _conectarConLink(Uri u) async {
    nav.irA(Seccion.inicio);
    // SEGURIDAD (dic 2026): un link que llega de AFUERA (no del lector de QR de la app) puede venir
    // de cualquier lado —un mensaje, una página—: antes de emparejar, se pregunta.
    for (var i = 0; i < 4 && _ctxVentanas == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final c = _ctxVentanas;
    if (c == null || !mounted) return;
    final si = await showDialog<bool>(
      context: c,
      useRootNavigator: false,
      builder: (d) => AlertDialog(
        title: const Text('¿Conectar con la PC?'),
        content: Text('Se abrió un link para sincronizar este celular con «${SincroSerie.nombreDeLink(u)}». Conectá solo si es TU PC y acabás de escanear su QR: la PC conectada recibe todos los datos de Serie JB.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Conectar')),
        ],
      ),
    );
    if (si != true || !mounted) return;
    final error = await _sincro.conectarConLink(u);
    if (!mounted) return;
    _toastListo(error == null ? 'Conectado con la PC: todas las secciones se sincronizan solas.' : 'No se pudo conectar: $error');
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
    } else if (c.method == 'ir') {
      _irDesdeLauncher(c.arguments?.toString());
    }
    return null;
  }

  /// LAUNCHER JB pidió ir directo a algo («jornada:<id>», «presupuesto:<id>», «movimiento:<id>»;
  /// ver lib/serie/resumen_launcher.dart). Si ya no existe, queda en la sección y listo.
  void _irDesdeLauncher(String? v) {
    if (v == null) return;
    final i = v.indexOf(':');
    if (i <= 0) return;
    final tipo = switch (v.substring(0, i)) {
      'jornada' => TipoVinculo.jornada,
      'presupuesto' => TipoVinculo.presupuesto,
      'movimiento' => TipoVinculo.movimiento,
      _ => null,
    };
    if (tipo == null) return;
    final id = v.substring(i + 1);
    if (tipo == TipoVinculo.jornada && !widget.registro.jornadas.containsKey(id)) return;
    if (tipo == TipoVinculo.presupuesto && !widget.editor.lista.any((p) => p.id == id)) return;
    if (tipo == TipoVinculo.movimiento && !widget.gastos.entries.any((e) => '${e['id']}' == id)) return;
    _irAVinculo(Vinculo(tipo, id, '', ''));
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

  // PC: Ctrl + 1 / 2 / 3 / 4 / 5 → Inicio / Trabajo / Gastos / Presupuestos / Calendario (lo mismo que la fila
  // «Serie JB» del menú ☰, sin abrirlo). Ninguna sección usa Ctrl + número para otra cosa.
  static final _teclasSeccion = {
    LogicalKeyboardKey.digit1: Seccion.inicio,
    LogicalKeyboardKey.digit2: Seccion.trabajo,
    LogicalKeyboardKey.digit3: Seccion.gastos,
    LogicalKeyboardKey.digit4: Seccion.presupuestos,
    LogicalKeyboardKey.digit5: Seccion.calendario,
    LogicalKeyboardKey.numpad1: Seccion.inicio,
    LogicalKeyboardKey.numpad2: Seccion.trabajo,
    LogicalKeyboardKey.numpad3: Seccion.gastos,
    LogicalKeyboardKey.numpad4: Seccion.presupuestos,
    LogicalKeyboardKey.numpad5: Seccion.calendario,
  };

  static final _teclasFisicas = {
    PhysicalKeyboardKey.digit1: Seccion.inicio,
    PhysicalKeyboardKey.digit2: Seccion.trabajo,
    PhysicalKeyboardKey.digit3: Seccion.gastos,
    PhysicalKeyboardKey.digit4: Seccion.presupuestos,
    PhysicalKeyboardKey.digit5: Seccion.calendario,
  };

  bool _teclasNav(KeyEvent e) {
    if (e is! KeyDownEvent || _intro) return false;
    final hk = HardwareKeyboard.instance;
    if (hk.isControlPressed && !hk.isAltPressed && !hk.isShiftPressed) {
      // (por la tecla escrita o por su lugar en el teclado: en algunos teclados el «2» no es «2»)
      final s = _teclasSeccion[e.logicalKey] ?? _teclasFisicas[e.physicalKey];
      if (s != null) {
        if (s != nav.actual) nav.irA(s);
        return true;
      }
    }
    if (!hk.isAltPressed) return false;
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
      _agenda.guardarAhora().then((_) {}, onError: (_) {}),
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
      if (widget.sincroCalendario != null) widget.sincroCalendario!.primerPlano,
    ];
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _guardarTodo();
      // CELULAR CON «SIEMPRE ACTIVA»: la app sigue viva en el fondo (la notificación fija), así que
      // la «llamada en espera» con la PC NO se corta: la PC ve al celular conectado aunque esté
      // bloqueado en el bolsillo (Javier: «estoy harto de ver "Esperando al celular"»).
      final vivo = _fondoVivo;
      _sincro.seguirEnFondo(vivo);
      for (final f in sincros) {
        f(false);
      }
      if (Platform.isAndroid) {
        // (viva en el fondo: sigue marcando «en uso» para que la tarea de Android no abra otra copia
        //  de los datos a la vez; si Android la mata, la marca vence y la tarea toma la posta)
        _marcarEnUso(vivo, fondo: vivo);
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
        _agenda.recargarSiCambioAfuera();
        // (el Calendario: lo agendado con Gemini / Google Calendar entra al volver)
        widget.sistema?.traerGoogle();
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

  /// Marca «la app está abierta» (cada 30 s) en las cuatro secciones: la tarea de segundo plano no
  /// toca nada mientras tanto (no se pisan).
  /// ¿La app sigue viva en el fondo? (Android, «Siempre activa» prendida —la notificación fija— y la
  /// sincronización conectada). Ver lib/serie/segundo_plano.dart.
  bool get _fondoVivo => Platform.isAndroid && widget.sistema != null && _agenda.siempreActiva && _sincro.activa && _sincro.conectada;

  void _marcarEnUso(bool si, {bool fondo = false}) {
    _enUso?.cancel();
    _tRescate?.cancel();
    void marcar() {
      widget.registro.almacen?.marcarEnUso();
      widget.gastos.almacen?.marcarEnUso();
      widget.editor.almacen?.marcarEnUso();
      _agenda.almacen?.marcarEnUso();
    }

    if (si) {
      marcar();
      _enUso = Timer.periodic(const Duration(seconds: 30), (_) => marcar());
      // con la app abierta: si alguna sección no encuentra la PC, recorrer la red buscándola
      // (en el fondo, cada 5 minutos: recorrer la red gasta batería y la PC puede estar apagada)
      _tRescate = Timer.periodic(Duration(seconds: fondo ? 300 : 45), (_) => _rescatarSiHaceFalta());
    } else {
      widget.registro.almacen?.soltarEnUso();
      widget.gastos.almacen?.soltarEnUso();
      widget.editor.almacen?.soltarEnUso();
      _agenda.almacen?.soltarEnUso();
    }
  }

  Future<void> _rescatarSiHaceFalta() async {
    if (!_sincro.noEncuentraLaPc) return;
    if (await _sincro.rescatar()) {
      widget.sincroTrabajo?.sincronizar(auto: true);
      widget.sincroGastos?.sincronizar(auto: true);
      widget.sincroPresupuestos?.sincronizar(auto: true);
      widget.sincroCalendario?.sincronizar(auto: true);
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
      Seccion.presupuestos => SeccionPresupuestos(editor: widget.editor, sincro: widget.sincroPresupuestos, nav: _navs[s]!, inicio: _inicioPresupuestos, intro: intro, alTema: (o) => _temaDeSeccion(s, o)),
      Seccion.calendario => SeccionCalendario(agenda: _agenda, sincro: widget.sincroCalendario, recordatorios: widget.recordatorios, sistema: widget.sistema, nav: _navs[s]!, intro: intro, ahora: widget.ahoraCalendario, alTema: (o) => _temaDeSeccion(s, o)),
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
          agenda: _agenda,
          avisos: _avisos,
          modoTema: _modoTema,
          alCambiarTema: _cambiarTema,
          sincro: _sincro,
          alAnotar: (c, a) => _accionAviso(a),
          alPresupuesto: (c, a) async => _hacerPresupuesto(a),
          alVerTrabajos: _verTrabajos,
          alVerPresupuestos: _verPresupuestos,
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
                Expanded(
                  // Lo que no está a la vista queda vivo pero escondido: sin dibujarse, sin recibir
                  // toques ni teclado, y con sus animaciones quietas (TickerMode apagado: por eso
                  // sus atajos de teclado saben que no les toca; ver _atajos en cada inicio.dart).
                  // Al cambiar, la que se va sigue a la vista ~0,5 s desvaneciéndose (sin recibir
                  // toques) y la nueva aparece subiendo apenas; la nueva se dibuja ENCIMA.
                  child: Stack(fit: StackFit.expand, children: [
                    for (final s in [...Seccion.values.where((x) => x != nav.actual), nav.actual])
                      Visibility(
                        key: ValueKey(s),
                        visible: s == nav.actual || s == _saliendo,
                        maintainState: true,
                        child: IgnorePointer(
                          ignoring: s != nav.actual,
                          child: _PasoSeccion(
                            paso: _paso,
                            entra: s == nav.actual,
                            child: FocusScope(
                              node: _scopes[s]!,
                              child: s == Seccion.inicio ? general! : _seccion(s),
                            ),
                          ),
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
                      avisos: _avisos,
                      alDesplegar: (abierto) {
                        // desplegado no se cierra solo; plegado vuelve a contar 40 segundos
                        _tToast?.cancel();
                        if (!abierto && _toastAviso != null) _tToast = Timer(const Duration(seconds: 40), _cerrarToast);
                      },
                      fuente: _toastAviso == null
                          ? null
                          : (_toastAviso!.tipo == TipoAviso.gasto ? _avisos.nombreCategoria(_avisos.categoriaGastoDe(_toastAviso!.perfil)) : _avisos.nombreFuente(_avisos.fuenteDe(_toastAviso!.perfil))),
                      sinPresupuesto: _toastPresupuesto,
                      hecho: _toastHecho,
                      alAnotar: () => _accionAviso(_toastAviso!),
                      alEsperar: () => _secundarioAviso(_toastAviso!),
                      alPresupuesto: () => _hacerPresupuesto(_toastAviso!),
                      alDeshacer: _toastDeshacer,
                      accion: _toastAccion,
                      alCerrar: _cerrarToast,
                    ),
                  ),
                ),
              ),
            ),
          // los avisos GRANDES del Calendario (la hora de un trabajo), en cualquier sección; al tocar
          // «Listo» se calla la alarma de la PC
          cal.Alertas(avisos: _avisosCal),
          // la intro de Serie JB, encima de todo mientras dura (se adelanta tocando)
          if (_intro) Positioned.fill(child: IntroSerie(oscuro: _oscuroGeneral, alTerminar: () => setState(() => _intro = false))),
        ]),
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
/// COMPACTO (qué pasó, cuánto y el botón principal); «Ver más» lo DESPLIEGA con todo el detalle
/// (lib/serie/detalle_aviso.dart) y todos los botones. Desplegado no se cierra solo.
class _CartelAviso extends StatefulWidget {
  const _CartelAviso({required this.oscuro, required this.aviso, required this.avisos, required this.fuente, required this.sinPresupuesto, required this.hecho, required this.alAnotar, required this.alEsperar, required this.alPresupuesto, required this.alDeshacer, required this.alCerrar, required this.alDesplegar, this.accion = 'Deshacer'});
  final bool oscuro;
  final Aviso? aviso;
  final AvisosSerie avisos;
  final String? fuente;
  final bool sinPresupuesto;
  final String? hecho;
  final VoidCallback alAnotar, alEsperar, alPresupuesto, alCerrar;
  final VoidCallback? alDeshacer;
  /// El nombre del botón de la confirmación («Deshacer» o «Anotar en Trabajo»).
  final String accion;
  final ValueChanged<bool> alDesplegar;
  @override
  State<_CartelAviso> createState() => _CartelAvisoState();
}

class _CartelAvisoState extends State<_CartelAviso> {
  bool _abierto = false;

  @override
  void didUpdateWidget(_CartelAviso viejo) {
    super.didUpdateWidget(viejo);
    // (otro aviso o la confirmación: vuelve a compacto)
    if (viejo.aviso?.clave != widget.aviso?.clave && _abierto) {
      _abierto = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.alDesplegar(false));
    }
  }

  void _alternar() {
    setState(() => _abierto = !_abierto);
    widget.alDesplegar(_abierto);
  }

  @override
  Widget build(BuildContext context) {
    final oscuro = widget.oscuro;
    final fondo = oscuro ? const Color(0xFF1C1C1F) : const Color(0xFFFFFFFF);
    final fondoDetalle = oscuro ? const Color(0xFF131315) : const Color(0xFFF4F4F5);
    final borde = oscuro ? const Color(0x24FFFFFF) : const Color(0x1A000000);
    final fuerte = oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final azul = oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final verde = oscuro ? const Color(0xFF34D399) : const Color(0xFF047857);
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
    final a = widget.aviso;
    Widget cuerpo;
    if (a == null) {
      cuerpo = Row(children: [
        const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF10B981)),
        const SizedBox(width: 10),
        Flexible(child: Text(widget.hecho ?? '', style: ts(13.5, w: FontWeight.w600, c: fuerte))),
        if (widget.alDeshacer != null) ...[const SizedBox(width: 12), boton(widget.accion, widget.alDeshacer!, principal: widget.accion != 'Deshacer')],
        const SizedBox(width: 4),
        IconButton(onPressed: widget.alCerrar, icon: Icon(Icons.close_rounded, size: 18, color: tenue)),
      ]);
    } else {
      final deTrabajo = a.tipo == TipoAviso.trabajo;
      final c = a.cambio;
      final titulo = c != null
          ? '${c.ingreso ? 'El cobro' : 'El gasto'} cambió en ${c.enGastos ? 'Gastos' : 'Trabajo'}'
          : switch (a.tipo) {
              TipoAviso.trabajo => 'Presupuesto aceptado sin jornada',
              TipoAviso.gasto => 'Gasto de la jornada sin anotar',
              _ => 'Cobro sin anotar en Gastos',
            };
      // (lo mínimo: de qué se trata, en una línea)
      final linea = deTrabajo
          ? [if (a.titulo.isNotEmpty) '«${a.titulo}»', fechaCorta(a.fecha)].join(' · ')
          : c != null
              ? '${fechaCorta(a.fecha)} · ${a.perfil} · ${c.enGastos ? '¿la jornada también?' : '¿en Gastos también?'}'
              : '${fechaCorta(a.fecha)} · ${a.perfil}${(widget.fuente ?? '').isNotEmpty ? ' → ${widget.fuente}' : ''}';
      final botones = c != null
          ? [boton(c.enGastos ? 'Actualizar la jornada' : 'Actualizar en Gastos', widget.alAnotar, principal: true), boton('Dejar como está', widget.alEsperar)]
          : switch (a.tipo) {
              TipoAviso.trabajo => [boton('Anotar en Trabajo', widget.alAnotar, principal: true), boton('Después', widget.alEsperar)],
              TipoAviso.gasto => [boton('Anotar en Gastos', widget.alAnotar, principal: true), boton('Ya está', widget.alEsperar)],
              _ => [
                  boton('Anotar en Gastos', widget.alAnotar, principal: true),
                  boton('Todavía no me pagaron', widget.alEsperar),
                  if (widget.sinPresupuesto) boton('Hacer el presupuesto', widget.alPresupuesto),
                ],
            };
      final rojo = oscuro ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      final monto = c != null ? '${_plataSerie(c.antes)} → ${_plataSerie(c.propuesto)}' : (a.tipo == TipoAviso.gasto ? '-${_plataSerie(a.falta)}' : _plataSerie(a.falta));
      final colorMonto = c != null ? azul : (a.tipo == TipoAviso.gasto ? rojo : verde);
      final alto = MediaQuery.sizeOf(context).height;
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _alternar,
          child: Row(children: [
            Image.asset(imagenDe(deTrabajo || (c != null && c.enGastos) ? Seccion.trabajo : Seccion.gastos), width: 30, height: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: FontWeight.w800, c: fuerte)),
                Text(linea, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: tenue)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(monto, style: ts(14.5, w: FontWeight.w800, c: colorMonto)),
            IconButton(onPressed: widget.alCerrar, icon: Icon(Icons.close_rounded, size: 18, color: tenue), visualDensity: VisualDensity.compact),
          ]),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_abierto
              ? const SizedBox(width: double.infinity)
              : ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: alto * 0.55),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 10),
                    child: DetalleAviso(
                      contenido: detalleDeAviso(a, widget.avisos),
                      angosto: esCelular,
                      colores: ColoresDetalle(fuerte: fuerte, tenue: tenue, borde: borde, fondo: fondoDetalle),
                      // ir directo a la jornada / al movimiento / al presupuesto (ver destinosDeAviso)
                      irA: [
                        if (vinculosSerie != null)
                          for (final (t, v) in destinosDeAviso(a, widget.avisos)) (t, () => vinculosSerie!.ir(v)),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ...(_abierto ? botones : botones.take(1)),
          TextButton.icon(
            onPressed: _alternar,
            style: TextButton.styleFrom(foregroundColor: azul, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
            icon: AnimatedRotation(turns: _abierto ? 0.5 : 0, duration: const Duration(milliseconds: 220), child: const Icon(Icons.expand_more_rounded, size: 18)),
            label: Text(_abierto ? 'Ver menos' : 'Ver más', style: ts(12.5, w: FontWeight.w700, c: azul)),
          ),
        ]),
      ]);
    }
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: BoxConstraints(maxWidth: _abierto ? 560 : 460),
        padding: EdgeInsets.fromLTRB(16, a == null ? 8 : 12, a == null ? 6 : 8, a == null ? 8 : 12),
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

/// Cómo entra / sale una sección (ver _paso): la nueva aparece (opacidad) subiendo 14 px y
/// creciendo de 98,5 % a 100 %; la que se va se desvanece en la primera mitad. Con el paso en 1
/// (lo normal) no hace nada. La nueva tiene fondo propio, así que tapa a la otra al terminar.
class _PasoSeccion extends StatefulWidget {
  const _PasoSeccion({required this.paso, required this.entra, required this.child});
  final Animation<double> paso;
  final bool entra;
  final Widget child;
  @override
  State<_PasoSeccion> createState() => _PasoSeccionState();
}

class _PasoSeccionState extends State<_PasoSeccion> {
  late CurvedAnimation _curva = _armar();
  late Animation<double> _opacidad = widget.entra ? _curva : ReverseAnimation(_curva);

  CurvedAnimation _armar() => CurvedAnimation(parent: widget.paso, curve: widget.entra ? Ritmo.entra : const Interval(0, .55, curve: Ritmo.sale));

  @override
  void didUpdateWidget(_PasoSeccion viejo) {
    super.didUpdateWidget(viejo);
    if (viejo.entra != widget.entra || viejo.paso != widget.paso) {
      _curva.dispose();
      _curva = _armar();
      _opacidad = widget.entra ? _curva : ReverseAnimation(_curva);
    }
  }

  @override
  void dispose() {
    _curva.dispose();
    super.dispose();
  }

  // (la forma del árbol es SIEMPRE la misma —fundido, corrimiento y escala, en reposo sin
  // efecto—: cambiarla haría que la sección perdiera lo que tiene abierto)
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacidad,
        child: AnimatedBuilder(
          animation: _curva,
          child: widget.child,
          builder: (c, ch) {
            final t = widget.entra ? _curva.value : 1.0;
            return Transform.translate(
              offset: Offset(0, 14 * (1 - t)),
              child: Transform.scale(scale: .985 + .015 * t, child: ch),
            );
          },
        ),
      );
}
