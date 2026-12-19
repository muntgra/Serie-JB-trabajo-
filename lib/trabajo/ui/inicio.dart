// =====================================================================================
//  PANTALLA PRINCIPAL — encabezado, filtros, estadísticas, agenda y paneles laterales
// =====================================================================================
//  Igual que el registro original:
//   · Encabezado: menú (abre «Gestión y Entornos»), logo con el color del entorno, nombre,
//     «Registro de Trabajo • ENTORNO • Guardado …», «Buscar en todo… Ctrl K»,
//     y «Nueva Jornada» (el tema se elige en ☰ Gestión y Entornos → Apariencia).
//   · Filtros: meses («Todo el Año», Ene…Dic), año (con «➕ Agregar año...») y búsqueda rápida.
//   · Estadísticas: Total Generado (cobros − gastos), Horas Totales, Jornadas, Promedio.
//   · Cartel violeta cuando se ve el historial de un contacto o las jornadas a cobrar.
//   · Agenda por días (ui/tarjeta.dart).
//   · Panel izquierdo (ui/panel_gestion.dart) y panel derecho con la jornada (ui/formulario.dart).
//  Atajos: Ctrl+N nueva jornada, Ctrl+K buscar en todo, Ctrl+S guardar ahora, Ctrl+P imprimir / PDF, Esc cerrar.
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../datos/red.dart';
import '../datos/registro.dart';
import '../datos/reporte.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'desplazamiento.dart';
import 'estilo.dart';
import 'formulario.dart';
import 'iconos.dart';
import 'panel_gestion.dart';
import 'sincro_ui.dart';
import 'tarjeta.dart';
import 'ventanas.dart';
import '../../serie/secciones.dart' show serie, tomarLinkPendiente;
import '../../serie/movimiento.dart';

/// Nombre del encabezado. (Solo las capturas de la página de GitHub ponen otro, para no mostrarlo.)
String nombreEncabezado = 'Javier Boccanera';

class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.registro, this.sincro});
  final Registro registro;
  /// Sincronización por Wi-Fi (función de prueba). null en las pruebas de pantalla.
  final Sincronizador? sincro;

  @override
  State<Inicio> createState() => InicioState();
}

class InicioState extends State<Inicio> {
  Registro get r => widget.registro;
  bool _izq = false, _der = false;
  // El panel ☰ solo existe mientras está abierto (o cerrándose): cerrado no se dibuja ni se
  // recalcula con cada cambio.
  bool _izqVivo = false, _derVivo = false; // (lo mismo con el formulario)
  /// Cuánto se arrastró de costado (abrir / cerrar «Gestión y Entornos» arrastrando).
  double _arrastre = 0;
  String? _formId;
  Map<String, dynamic>? _formIA;
  int _formN = 0, _formTotal = 0;
  int _formVersion = 0;
  final _formKey = GlobalKey<FormularioJornadaState>();
  final _abiertas = <String>{};
  final _busqueda = TextEditingController();
  final _scroll = ControlSuave();
  final scrollMeses = ScrollController(); // barra de meses (se desplaza de costado si no entra)
  final claveMesActivo = GlobalKey(); // el mes elegido: se trae a la vista si la barra está desplazada
  String? _mesVisto;

  /// Si la barra de meses no entra entera, deja a la vista el mes elegido (al abrir y al cambiar).
  void _mostrarMesActivo() {
    if (_mesVisto == r.mesActual) return;
    _mesVisto = r.mesActual;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = claveMesActivo.currentContext;
      if (c != null && scrollMeses.hasClients && scrollMeses.position.maxScrollExtent > 0) {
        Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }
  Timer? _tBusqueda;
  final _foco = FocusNode(debugLabel: 'inicio');
  /// Jornadas que trajo el código de la IA y faltan cargar (se abren de a una al guardar).
  List<Map<String, dynamic>> _colaIA = [];
  int _colaTotal = 0;

  @override
  void initState() {
    super.initState();
    r.addListener(_cambio);
    widget.sincro?.addListener(_avisoSincro);
    // si una sincronización borraría mucho de golpe, se pregunta acá
    widget.sincro?.preguntar = (res) => mounted ? confirmarBorradosGrandes(context, res) : Future.value(false);
    if (Platform.isAndroid && widget.sincro != null) _escucharLinks();
    HardwareKeyboard.instance.addHandler(_atajos);
    _busqueda.text = r.busqueda;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (r.avisoInicio != null && mounted) dialogo(context, 'Se recuperaron tus datos', r.avisoInicio!);
    });
  }

  @override
  void dispose() {
    r.removeListener(_cambio);
    widget.sincro?.removeListener(_avisoSincro);
    widget.sincro?.preguntar = null;
    _links?.cancel();
    HardwareKeyboard.instance.removeHandler(_atajos);
    _tBusqueda?.cancel();
    _busqueda.dispose();
    _scroll.dispose();
    scrollMeses.dispose();
    _foco.dispose();
    super.dispose();
  }

  String? _errorAvisado;
  void _cambio() {
    if (!mounted) return;
    setState(() {});
    // si no se puede guardar en el disco, se avisa UNA vez (el encabezado lo sigue mostrando en
    // rojo y la app reintenta sola cada 10 s)
    final e = r.errorGuardado;
    if (e != null && _errorAvisado == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) dialogo(context, 'No se pudo guardar', 'La app no pudo escribir tus datos en el disco (por ejemplo, porque está lleno). No cierres la app: lo vuelve a intentar sola cada 10 segundos, y tus cambios siguen acá. Si el aviso sigue, liberá espacio o hacé un «Exportar Respaldo» desde ☰.\n\nDetalle: $e');
      });
    }
    _errorAvisado = e;
  }

  /// Celular: el QR de la PC abre la app con un link (seriejbtrabajo://conectar?...).
  StreamSubscription<Uri>? _links;
  void _escucharLinks() {
    final al = AppLinks();
    void abrir(Uri? u) {
      // (Serie JB: la conexión es UNA, desde la pantalla general: lib/serie/sincro_serie.dart)
      if (u == null || serie != null || Sincronizador.leerLink(u) == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) conectarDesdeLink(context, widget.sincro!, u);
      });
    }

    al.getInitialLink().then(abrir).catchError((_) {});
    _links = al.uriLinkStream.listen(abrir, onError: (_) {});
    // (Serie JB: un link que llegó antes de que esta sección se armara)
    final pendiente = tomarLinkPendiente(esquemaLink);
    if (pendiente != null) abrir(pendiente);
  }

  /// Cartelito cuando la sincronización trajo algo («Llegó del celular: 2 jornadas nuevas»).
  int _avisoVisto = 0;
  void _avisoSincro() {
    final s = widget.sincro;
    if (s == null || !mounted || s.numeroAviso == _avisoVisto) return;
    _avisoVisto = s.numeroAviso;
    final t = s.aviso ?? '';
    if (t.isNotEmpty) aviso(context, t.length > 110 ? '${t.substring(0, 110)}…' : t);
  }

  // ── Paneles ──

  void abrirGestion() => setState(() => _izq = _izqVivo = true);

  void abrirFormulario({String? id, Map<String, dynamic>? deIA, int n = 0, int total = 0}) {
    if (deIA == null) {
      _colaIA = [];
      _colaTotal = 0;
    }
    setState(() {
      _izq = false;
      _der = _derVivo = true;
      _formId = id;
      _formIA = deIA;
      _formN = n;
      _formTotal = total;
      _formVersion++;
    });
  }

  void cerrarPaneles() => setState(() {
        _izq = false;
        _der = false;
      });

  /// La jornada abierta en el formulario (null: ninguna, o una nueva).
  String? get formId => _der ? _formId : null;

  /// ¿Hay una jornada abierta con cambios sin guardar?
  bool get formularioSucio => _der && (_formKey.currentState?.sucio ?? false);

  /// (requestCloseDrawers) cerrar con la X o tocando afuera: si hay cambios, pregunta.
  Future<void> pedirCerrar() async {
    if (!formularioSucio) {
      cerrarPaneles();
      return;
    }
    final v = await elegir<String>(context, 'Cambios sin guardar', 'Modificaste esta jornada y todavía no la guardaste.', [('Seguir editando', 'stay', false), ('Descartar', 'discard', false), ('Guardar', 'save', true)]);
    if (v == 'save') {
      _formKey.currentState?.guardar();
    } else if (v == 'discard') {
      if (_colaIA.isNotEmpty && mounted) aviso(context, 'Quedaron ${_colaIA.length} ${_colaIA.length == 1 ? 'jornada' : 'jornadas'} del código sin cargar: pegalo de nuevo cuando quieras', 'warn');
      _colaIA = [];
      cerrarPaneles();
    }
  }

  /// Después de guardar una jornada: si vino del código de la IA y quedan otras, se abre la siguiente.
  void _alGuardarJornada() {
    cerrarPaneles();
    if (_colaIA.isEmpty) {
      _colaTotal = 0;
      return;
    }
    final next = _colaIA.removeAt(0);
    final n = _colaTotal - _colaIA.length;
    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      final cola = _colaIA, total = _colaTotal;
      abrirFormulario(deIA: next, n: n, total: total);
      _colaIA = cola;
      _colaTotal = total;
      aviso(context, 'Jornada $n de $_colaTotal: revisala y apretá Guardar Jornada');
    });
  }

  /// La ventana «Pegar de la IA» completó el formulario con la primera jornada del código.
  void _iaAplicado(List<Map<String, dynamic>> jornadas) {
    final idActual = _formKey.currentState?.idEditando;
    _colaIA = jornadas.sublist(1);
    _colaTotal = jornadas.length;
    final cola = _colaIA, total = _colaTotal;
    abrirFormulario(id: idActual, deIA: jornadas.first, n: 1, total: total);
    _colaIA = cola;
    _colaTotal = total;
  }

  // ── Acciones ──

  Future<void> guardarYa() async {
    if (formularioSucio) {
      final ok = _formKey.currentState?.guardar() ?? false;
      if (!ok) {
        aviso(context, 'Hay un formulario incompleto: revisalo antes de guardar', 'warn');
        return;
      }
    }
    final ok = await r.guardarAhora();
    if (mounted) aviso(context, ok ? 'Guardado' : 'No se pudo guardar', ok ? '' : 'error');
  }

  void _buscar(String v) {
    _tBusqueda?.cancel();
    _tBusqueda = Timer(const Duration(milliseconds: 180), () => r.cambiarBusqueda(v));
  }

  void alternarTarjeta(String id) => setState(() => _abiertas.contains(id) ? _abiertas.remove(id) : _abiertas.add(id));

  Future<void> _pdfDelDia(String id) async {
    final j = r.jornadas[id];
    if (j == null) return;
    await imprimirReporte(context, r, [j], OpcionesReporte(entorno: j['profile'].toString(), anio: j['date'].toString().substring(0, 4), mes: j['date'].toString().substring(5, 7), unaJornada: true));
  }

  /// Atajos de teclado (Ctrl+N nueva jornada, Ctrl+K buscar, Ctrl+S guardar, Ctrl+P imprimir). Van por el teclado global y no
  /// por el foco: así andan siempre, aunque no se haya tocado nada todavía o el foco haya quedado en otro
  /// lado. Solo actúan con la pantalla principal al frente (si hay una ventanita abierta, no hacen nada).
  bool _atajos(KeyEvent e) {
    if (e is! KeyDownEvent || !HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    // (Serie JB: con otra sección a la vista, los atajos son de esa otra)
    if (!TickerMode.of(context)) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.keyK) {
      abrirBusqueda(context, r, alAbrir: (id) => abrirFormulario(id: id));
    } else if (k == LogicalKeyboardKey.keyS) {
      guardarYa();
    } else if (k == LogicalKeyboardKey.keyP) {
      abrirImprimir(context, r);
    } else if (k == LogicalKeyboardKey.keyN) {
      if (!_der) abrirFormulario(); // con el formulario ya abierto no pisa lo que se está cargando
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    // Botón «Atrás» de Android: con un panel abierto lo cierra (preguntando si hay cambios sin
    // guardar) en vez de salir de la app.
    return PopScope(
      canPop: !_izq && !_der,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) pedirCerrar();
      },
      child: Focus(
        focusNode: _foco,
        autofocus: true,
        child: Scaffold(
          backgroundColor: p.fondo,
          // El teclado del celular NO achica toda la pantalla (eso redibujaba la lista entera en cada
          // cuadro de la animación del teclado): el formulario se corre solo él (ver formulario.dart).
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            // Como app de escritorio: el encabezado y la barra de filtros (meses, año, búsqueda) quedan
            // fijos arriba; solo se desplazan las estadísticas y los días.
            Builder(builder: (_) {
              _mostrarMesActivo();
              r.revisarFiltroPendientes();
              final vis = r.visibles();
              final filtro = r.filtroContacto != null || r.filtroPendientes;
              return Column(children: [
                _Cabecera(estado: this),
                _BarraFija(child: filtro ? _Banner(estado: this) : _Filtros(estado: this, jornadas: vis, modo: _ModoFiltros.barra)),
                Expanded(child: _contenido(p, vis, filtro)),
              ]);
            }),
            // fondo oscuro de los paneles
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !(_izq || _der),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: (_izq || _der) ? 1 : 0,
                  child: GestureDetector(
                    onTap: pedirCerrar,
                    child: vidrio(sigma: 2, child: Container(color: Z.n(0.6))),
                  ),
                ),
              ),
            ),
            // ARRASTRAR DESDE EL BORDE IZQUIERDO (mouse o dedo) abre «Gestión y Entornos»: una franja
            // invisible pegada al borde, solo con los paneles cerrados.
            if (!_izq && !_der)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 14,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (_) => _arrastre = 0,
                    onHorizontalDragUpdate: (d) {
                      _arrastre += d.delta.dx;
                      if (_arrastre > 40 && !_izq) abrirGestion();
                    },
                  ),
                ),
              ),
            AnimatedPositioned(
              duration: ritmo(context, const Duration(milliseconds: 380)),
              curve: Ritmo.crece,
              top: 0,
              bottom: 0,
              left: _izq ? 0 : -430,
              width: ancho < 440 ? ancho : 420,
              onEnd: () {
                if (!_izq && _izqVivo) setState(() => _izqVivo = false);
              },
              // y arrastrándolo hacia la izquierda se cierra
              child: _izqVivo
                  ? GestureDetector(
                      onHorizontalDragStart: (_) => _arrastre = 0,
                      onHorizontalDragUpdate: (d) {
                        _arrastre += d.delta.dx;
                        if (_arrastre < -60 && _izq) pedirCerrar();
                      },
                      child: PanelGestion(registro: r, inicio: this, sincro: widget.sincro),
                    )
                  : const SizedBox.shrink(),
            ),
            AnimatedPositioned(
              duration: ritmo(context, const Duration(milliseconds: 380)),
              curve: Ritmo.crece,
              top: 0,
              bottom: 0,
              right: _der ? 0 : -(ancho < 520 ? ancho : 500) - 10,
              width: ancho < 520 ? ancho : 500,
              onEnd: () {
                if (!_der && _derVivo) setState(() => _derVivo = false);
              },
              child: _der || _derVivo
                  ? FormularioJornada(
                      key: _formKey,
                      version: _formVersion,
                      registro: r,
                      idJornada: _formId,
                      deIA: _formIA,
                      iaN: _formN,
                      iaTotal: _formTotal,
                      alCerrar: pedirCerrar,
                      alGuardar: _alGuardarJornada,
                      alBorrar: cerrarPaneles,
                      alPegarIA: _iaAplicado,
                    )
                  : const SizedBox.shrink(),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _contenido(Pal p, List<Map<String, dynamic>> vis, bool filtro) {
    // días agrupados en orden
    final dias = <String, List<Map<String, dynamic>>>{};
    for (final j in vis) {
      (dias[j['date'].toString()] ??= []).add(j);
    }
    final variosMeses = dias.keys.map((d) => d.length >= 7 ? d.substring(0, 7) : d).toSet().length > 1;
    final claves = dias.keys.toList();
    final items = <Widget Function()>[];
    if (!filtro) items.add(() => _Filtros(estado: this, jornadas: vis, modo: _ModoFiltros.estadisticas));
    if (claves.isEmpty) {
      items.add(() => Padding(padding: const EdgeInsets.symmetric(vertical: 64), child: Center(child: Text('No hay registros en este periodo.', style: ts(16, w: w5, c: p.tenue)))));
    }
    var ultimoMes = '';
    for (final d in claves) {
      final mk = d.length >= 7 ? d.substring(0, 7) : d;
      final sep = variosMeses && mk != ultimoMes ? mesAnio(d) : null;
      ultimoMes = mk;
      items.add(() => GrupoDia(
            registro: r,
            fecha: d,
            jornadas: dias[d]!,
            separadorMes: sep,
            abiertas: _abiertas,
            alAlternar: alternarTarjeta,
            alEditar: (id) => abrirFormulario(id: id),
            alCobrar: (id) => abrirCobro(context, r, id),
            alPdf: _pdfDelDia,
          ));
    }
    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.only(top: 20, bottom: 32 + MediaQuery.paddingOf(context).bottom),
        itemCount: items.length,
        itemBuilder: (c, i) => _Columna(child: items[i]()),
      ),
    );
  }

  /// Serie JB (pantalla general → Contactos / Lugares → «Ver sus trabajos»): muestra las jornadas
  /// de un contacto (su historial) o de una dirección (la búsqueda, en todos los meses y años).
  void verTrabajosDe(String texto, {bool contacto = false}) {
    cerrarPaneles();
    if (contacto) {
      r.verHistorialContacto(texto);
    } else {
      r.filtroContacto = null;
      r.entornoActual = 'Todos';
      r.anioActual = 'Todos';
      r.mesActual = 'Todos';
      _busqueda.text = texto;
      r.cambiarBusqueda(texto);
    }
    irArriba();
  }

  void irArriba() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }
}

// ── Encabezado ────────────────────────────────────────────────────────────────────

class _Cabecera extends StatelessWidget {
  const _Cabecera({required this.estado});
  final InicioState estado;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = estado.r;
    final colorEntorno = r.colorEntornoActual();
    final ancho = MediaQuery.sizeOf(context).width;
    final guardado = r.errorGuardado != null ? 'No se pudo guardar: reintentando…' : r.sucio ? 'Guardando…' : (r.savedAt > 0 ? 'Guardado ${selloGuardado(r.savedAt)}' : 'Sin guardar todavía');
    return ClipRect(
      child: vidrio(
        sigma: 12,
        child: Container(
          // arriba suma la barra de estado del celular (en la PC es 0)
          padding: EdgeInsets.fromLTRB(ancho < 768 ? 12 : 20, (ancho < 768 ? 10 : 12) + MediaQuery.paddingOf(context).top, ancho < 768 ? 12 : 20, ancho < 768 ? 10 : 12),
          decoration: BoxDecoration(color: conDesenfoque ? (p.oscuro ? const Color(0xCC09090B) : const Color(0xCCFFFFFF)) : (p.oscuro ? const Color(0xFA09090B) : const Color(0xFAFFFFFF)), border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            BotonIcono(Ic.menu, onTap: estado.abrirGestion, size: 24, color: p.fuerte, radius: 8, fondoHover: p.hover, tooltip: 'Gestión y Entornos'),
            SizedBox(width: ancho < 768 ? 6 : 12),
            Expanded(
              child: Pulsable(
                onTap: estado.abrirGestion,
                builder: (c, h) => Row(children: [
                  AnimatedScale(
                    scale: h ? 1.05 : 1,
                    duration: const Duration(milliseconds: 300),
                    child: Container(
                      width: ancho < 768 ? 38 : 42,
                      height: ancho < 768 ? 38 : 42,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Z.z800, Z.negro]),
                        border: Border.all(color: const Color(0x803F3F46)),
                        boxShadow: [...sombraMd, if (h) BoxShadow(color: colorDe(colorEntorno).withValues(alpha: 0.35), blurRadius: 18)],
                      ),
                      child: Center(child: LogoCapas(size: 22, colorArriba: colorDe(colorEntorno))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(nombreEncabezado, overflow: TextOverflow.ellipsis, style: ts(ancho < 768 ? 16 : 18, w: w7, c: p.fuerte, h: 1.25, ls: -0.4)),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(children: [
                          if (ancho >= 640) ...[
                            TextSpan(text: 'Registro de Trabajo JB', style: ts(11, w: w5, c: p.suave)),
                            TextSpan(text: '  •  ', style: ts(11, c: p.suave.withValues(alpha: 0.5))),
                          ],
                          TextSpan(text: (r.entornoActual == 'Todos' ? 'Visión General' : r.entornoActual).toUpperCase(), style: ts(ancho < 768 ? 10 : 11, w: w7, c: tinta(colorEntorno, p.oscuro), ls: 0.55)),
                          if (ancho >= 768) ...[
                            TextSpan(text: '  •  ', style: ts(11, c: p.suave.withValues(alpha: 0.5))),
                            TextSpan(text: guardado, style: ts(11, w: w6, c: r.errorGuardado != null ? const Color(0xFFEF4444) : r.sucio ? (p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309)) : p.suave)),
                          ],
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            if (ancho > 768)
              CajaPulsable(
                onTap: () => abrirBusqueda(context, r, alAbrir: (id) => estado.abrirFormulario(id: id)),
                color: p.oscuro ? Z.b(0.05) : Z.z100,
                hoverColor: p.hoverFuerte,
                border: p.borde,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icono(Ic.lupa, size: 16, color: p.suave),
                  const SizedBox(width: 8),
                  Text('Buscar en todo...', style: ts(14, w: w5, c: p.suave)),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: p.oscuro ? Z.z800 : Z.z200, borderRadius: BorderRadius.circular(4)),
                    child: Text('Ctrl K', style: ts(10, w: w7, c: p.oscuro ? Z.z400 : Z.z600)),
                  ),
                ]),
              )
            else
              BotonIcono(Ic.lupa, onTap: () => abrirBusqueda(context, r, alAbrir: (id) => estado.abrirFormulario(id: id)), radius: 999, tooltip: 'Búsqueda Global'),
            // (el tema se elige SOLO en ☰ Gestión y Entornos → Apariencia, en la PC y en el celular)
            SizedBox(width: ancho < 768 ? 8 : 12),
            CajaPulsable(
              onTap: () => estado.abrirFormulario(),
              color: p.principal,
              hoverColor: p.oscuro ? Z.z200 : Z.z700,
              radius: 14,
              shadow: sombraLg,
              tooltip: 'Nueva jornada',
              padding: EdgeInsets.symmetric(horizontal: ancho < 640 ? 11 : 18, vertical: ancho < 640 ? 11 : 9),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icono(Ic.mas, size: 18, color: p.sobrePrincipal),
                if (ancho >= 640) ...[
                  const SizedBox(width: 8),
                  Text('Nueva Jornada', style: ts(15, w: w6, c: p.sobrePrincipal)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Filtros y estadísticas ─────────────────────────────────────────────────────────

enum _ModoFiltros { barra, estadisticas }

/// Celular: pantalla de menos de 768 px de ancho (el corte «md» del registro original). Ahí se usan
/// las medidas de celular del original (letras y márgenes más chicos, botones a lo ancho).
bool esMovil(BuildContext c) => MediaQuery.sizeOf(c).width < 768;

/// Ancho del contenido: más amplio que el del registro web (1152 px), pensado para la ventana de la app.
const double _anchoContenido = 1280;
const double _margenLateral = 32;

/// Centra el contenido con el ancho de la app (lo usan la barra fija y la lista).
class _Columna extends StatelessWidget {
  const _Columna({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _anchoContenido + _margenLateral * 2),
          child: Padding(padding: EdgeInsets.symmetric(horizontal: esMovil(context) ? 16 : _margenLateral), child: child),
        ),
      );
}

/// Franja fija debajo del encabezado con la barra de filtros (o el aviso de filtro activo).
class _BarraFija extends StatelessWidget {
  const _BarraFija({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: EdgeInsets.symmetric(vertical: esMovil(context) ? 10 : 14),
      decoration: BoxDecoration(color: p.fondo, border: Border(bottom: BorderSide(color: p.bordeSuave))),
      child: _Columna(child: child),
    );
  }
}

/// Filtros (meses, año, búsqueda rápida) o estadísticas del período, según [modo]: la barra va fija
/// arriba y las estadísticas encabezan la lista que se desplaza.
class _Filtros extends StatelessWidget {
  const _Filtros({required this.estado, required this.jornadas, required this.modo});
  final InicioState estado;
  final List<Map<String, dynamic>> jornadas;
  final _ModoFiltros modo;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = estado.r;
    Widget caja(Widget child, {EdgeInsets pad = const EdgeInsets.all(6)}) => Container(
          padding: pad,
          decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
          child: child,
        );
    Widget mes(String codigo, String texto) {
      final activo = r.mesActual == codigo;
      return CajaPulsable(
        key: activo ? estado.claveMesActivo : null,
        onTap: () => r.cambiarMes(codigo),
        color: activo ? (p.oscuro ? Z.b(0.2) : Z.z200) : Colors.transparent,
        hoverColor: activo ? null : p.hover,
        radius: 12,
        padding: EdgeInsets.symmetric(horizontal: esMovil(context) ? 12 : 16, vertical: 8),
        child: Text(texto, style: ts(14, w: activo ? w6 : w5, c: activo ? p.fuerte : p.suave)),
      );
    }

    // Si igual no entran, se desplazan de costado; la ruedita del mouse también los mueve.
    final meses = caja(Listener(
      onPointerSignal: (e) {
        final sc = estado.scrollMeses;
        // solo si hay algo para desplazar; si no, la ruedita sigue moviendo la página
        if (e is PointerScrollEvent && sc.hasClients && sc.position.maxScrollExtent > 0) {
          GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
            final d = (ev as PointerScrollEvent).scrollDelta;
            sc.jumpTo((sc.position.pixels + d.dy + d.dx).clamp(0.0, sc.position.maxScrollExtent));
          });
        }
      },
      child: SingleChildScrollView(
      controller: estado.scrollMeses,
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        mes('Todos', 'Todo el Año'),
        for (var i = 0; i < 12; i++) ...[const SizedBox(width: 4), mes((i + 1).toString().padLeft(2, '0'), mesesBoton[i])],
      ]),
    )));
    final anios = r.opcionesAnios();
    final anio = caja(
      SizedBox(
        width: esMovil(context) ? 88 : 118,
        child: Desplegable<String>(
          valor: r.anioActual,
          opciones: [('Todos', 'Todos los Años'), for (final y in anios) (y, y), ('add_new_year', '➕ Agregar año...')],
          onChanged: (v) {
            if (v == 'add_new_year') {
              final y = r.agregarAnio();
              dialogo(context, 'Año Creado', 'Se agregó el año $y.');
            } else {
              r.cambiarAnio(v);
            }
          },
          fondo: Colors.transparent,
          borde: Colors.transparent,
          flecha: false,
          padding: EdgeInsets.symmetric(horizontal: esMovil(context) ? 10 : 16, vertical: 9),
          estiloTexto: ts(14, w: w7, c: p.fuerte),
        ),
      ),
    );
    final buscar = Container(
      decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
      child: Row(children: [
        Padding(padding: const EdgeInsets.only(left: 12), child: Icono(Ic.lupa, size: 20, color: p.tenue)),
        Expanded(
          child: TextField(
            controller: estado._busqueda,
            onChanged: estado._buscar,
            style: ts(14, c: p.fuerte),
            cursorColor: p.fuerte,
            decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: 'Búsqueda rápida...', hintStyle: ts(14, c: p.tenue), contentPadding: const EdgeInsets.fromLTRB(10, 12, 16, 12)),
          ),
        ),
      ]),
    );

    num total = 0;
    double horas = 0;
    for (final j in jornadas) {
      total += Registro.ingreso(j) - Registro.gasto(j);
      if (tieneHorario(j['startTime']?.toString(), j['endTime']?.toString())) horas += horasEntre(j['startTime']?.toString(), j['endTime']?.toString());
    }
    final prom = jornadas.isEmpty ? 0 : (total / jornadas.length).round();
    final movil = esMovil(context);
    Widget stat(String t, String v) => Container(
          padding: movil ? const EdgeInsets.all(16) : const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(movil ? 12 : 13, w: w6, c: p.suave)),
            SizedBox(height: movil ? 4 : 6),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, maxLines: 1, style: ts(movil ? 20 : 26, w: w7, c: p.fuerte, h: 1.2))),
          ]),
        );
    if (modo == _ModoFiltros.barra) {
      return LayoutBuilder(builder: (c, cons) {
        // En una fila si entran los 13 botones de meses (≈860 px) + año + búsqueda; si la ventana es
        // más angosta, los meses van solos arriba para que se vean enteros.
        if (cons.maxWidth >= 1136) {
          return Row(children: [
            ConstrainedBox(constraints: BoxConstraints(maxWidth: cons.maxWidth - 16 - 118 - 12 - 110), child: meses),
            const SizedBox(width: 16),
            anio,
            const SizedBox(width: 12),
            Expanded(child: buscar),
          ]);
        }
        // Ventana mediana (laptop, o Windows con zoom): igual en una sola fila, para no comerse la
        // pantalla; los meses se desplazan de costado y siempre dejan a la vista el mes elegido.
        if (cons.maxWidth >= 700) {
          return Row(children: [
            Expanded(child: meses),
            const SizedBox(width: 12),
            anio,
            const SizedBox(width: 12),
            SizedBox(width: cons.maxWidth >= 950 ? 220 : 170, child: buscar),
          ]);
        }
        // Celular: en vez de la tira de meses, un selector de período: ‹ Mayo 2026 › (las flechas
        // pasan de mes; tocando el centro se abre una hoja con los años y los 12 meses). La
        // búsqueda rápida va al principio de la lista, arriba de las estadísticas.
        return _SelectorPeriodo(r: r);
      });
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: LayoutBuilder(builder: (c, cons) {
        final cols = cons.maxWidth >= 700 ? 4 : 2;
        final hijos = [
          stat('Total Generado', pesos(total)),
          stat('Horas Totales', '${fijo1(horas)} Hs'),
          // (en el celular, etiquetas cortas para que no se corten)
          stat(cols == 2 ? 'Jornadas' : 'Jornadas Completadas', '${jornadas.length}'),
          stat(cols == 2 ? 'Promedio' : 'Promedio por Jornada', pesos(prom)),
        ];
        final filas = <Widget>[];
        for (var i = 0; i < hijos.length; i += cols) {
          final gap = movil ? 12.0 : 16.0;
          if (i > 0) filas.add(SizedBox(height: gap));
          filas.add(Row(children: [
            for (var k = 0; k < cols; k++) ...[if (k > 0) SizedBox(width: gap), Expanded(child: hijos[i + k])],
          ]));
        }
        return Column(children: [
          if (cons.maxWidth < 700) ...[buscar, const SizedBox(height: 12)],
          ...filas,
        ]);
      }),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.estado});
  final InicioState estado;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = estado.r;
    final pend = r.filtroPendientes && r.filtroContacto == null;
    final nombre = pend ? 'Jornadas a cobrar (${r.cantidadPendientes})${r.entornoActual == 'Todos' ? '' : ' · ${r.entornoActual}'}' : (r.filtroContacto ?? '');
    final texto = p.oscuro ? const Color(0xFFE9D5FF) : const Color(0xFF6B21A8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: p.oscuro ? const Color(0x4D581C87) : const Color(0xFFF3E8FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF)),
        boxShadow: sombraSm,
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF), borderRadius: BorderRadius.circular(8)),
          child: Icono(Ic.reloj, size: 20, color: p.purpura),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((pend ? 'Viendo solo:' : 'Viendo Historial Completo de:').toUpperCase(), style: ts(12, w: w7, c: p.purpura, ls: 1.2)),
            const SizedBox(height: 2),
            Text(nombre, style: ts(18, w: w7, c: texto)),
          ]),
        ),
        CajaPulsable(
          onTap: r.quitarFiltro,
          color: p.oscuro ? const Color(0x80581C87) : Z.blanco,
          hoverColor: p.oscuro ? const Color(0x996B21A8) : const Color(0xFFFAF5FF),
          shadow: sombraSm,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icono(Ic.cruz, size: 16, color: texto),
            const SizedBox(width: 8),
            Text('Quitar Filtro', style: ts(14, w: w7, c: texto)),
          ]),
        ),
      ]),
    );
  }
}


/// SELECTOR DE PERÍODO DEL CELULAR: ‹ Mayo 2026 ›. Las flechas pasan de mes (o de año con «Todo el
/// año»); el centro abre una hoja de abajo con los años y una grilla de los 12 meses.
class _SelectorPeriodo extends StatelessWidget {
  const _SelectorPeriodo({required this.r});
  final Registro r;

  String _texto() {
    final y = r.anioActual == 'Todos' ? 'Todos los años' : r.anioActual;
    if (r.mesActual == 'Todos') return r.anioActual == 'Todos' ? 'Todos los años' : 'Todo $y';
    final m = mesesTitulo[int.parse(r.mesActual) - 1];
    return r.anioActual == 'Todos' ? '$m · todos los años' : '$m $y';
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget flecha(int paso) {
      final puede = r.puedeMover(paso);
      return CajaPulsable(
        onTap: puede ? () => r.moverPeriodo(paso) : null,
        enabled: puede,
        radius: 12,
        hoverColor: p.hover,
        padding: const EdgeInsets.all(10),
        child: Transform.rotate(angle: paso < 0 ? 1.5708 : -1.5708, child: Icono(Ic.abajo, size: 20, color: puede ? p.fuerte : p.tenue.withValues(alpha: 0.4))),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
      child: Row(children: [
        flecha(-1),
        Expanded(
          child: CajaPulsable(
            onTap: () => _abrirHoja(context),
            radius: 12,
            hoverColor: p.hover,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(_texto(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, w: w7, c: p.fuerte))),
              const SizedBox(width: 6),
              Icono(Ic.abajo, size: 16, color: p.tenue),
            ]),
          ),
        ),
        flecha(1),
      ]),
    );
  }

  void _abrirHoja(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (c) => _HojaPeriodo(r: r),
    );
  }
}

class _HojaPeriodo extends StatefulWidget {
  const _HojaPeriodo({required this.r});
  final Registro r;
  @override
  State<_HojaPeriodo> createState() => _HojaPeriodoState();
}

class _HojaPeriodoState extends State<_HojaPeriodo> {
  late String _anio = widget.r.anioActual;

  void _elegir(String mes) {
    widget.r.cambiarPeriodo(_anio, mes);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = widget.r;
    final anios = ['Todos', ...r.opcionesAnios()];
    Widget chip(String y) {
      final activo = _anio == y;
      return CajaPulsable(
        onTap: () => setState(() => _anio = y),
        color: activo ? (p.oscuro ? Z.blanco : Z.z900) : (p.oscuro ? Z.b(0.06) : Z.z100),
        radius: 999,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(y == 'Todos' ? 'Todos los años' : y, style: ts(14, w: w7, c: activo ? (p.oscuro ? Z.negro : Z.blanco) : p.medio)),
      );
    }

    Widget mes(String codigo, String texto) {
      final activo = r.mesActual == codigo && r.anioActual == _anio;
      return CajaPulsable(
        onTap: () => _elegir(codigo),
        color: activo ? (p.oscuro ? Z.blanco : Z.z900) : (p.oscuro ? Z.b(0.06) : Z.z100),
        radius: 14,
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(child: Text(texto, style: ts(15, w: activo ? w7 : w6, c: activo ? (p.oscuro ? Z.negro : Z.blanco) : p.fuerte))),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.tarjeta, borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: p.borde))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.tenue.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(99)))),
        const SizedBox(height: 16),
        Text('Año', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [for (final y in anios) ...[chip(y), const SizedBox(width: 8)]]),
        ),
        const SizedBox(height: 20),
        Text('Mes', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
        const SizedBox(height: 10),
        mes('Todos', _anio == 'Todos' ? 'Todos los meses' : 'Todo el año'),
        const SizedBox(height: 8),
        for (var f = 0; f < 3; f++) ...[
          Row(children: [
            for (var k = 0; k < 4; k++) ...[
              if (k > 0) const SizedBox(width: 8),
              Expanded(child: mes((f * 4 + k + 1).toString().padLeft(2, '0'), mesesBoton[f * 4 + k])),
            ],
          ]),
          if (f < 2) const SizedBox(height: 8),
        ],
      ]),
    );
  }
}
