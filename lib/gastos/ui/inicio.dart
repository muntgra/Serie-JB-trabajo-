// =====================================================================================
//  PANTALLA PRINCIPAL — encabezado, meses, 4 tarjetas, donas y listas (secciones 4, 5 y 6 del HTML)
// =====================================================================================
//  De arriba hacia abajo (igual que el HTML original):
//    Encabezado ...... menú ☰, logo, nombre, período y «Guardado …»; buscador (PC). (El tema se elige en el panel ☰ → Apariencia.)
//    Período ......... «Todo el Año» + Ene..Dic (los meses sin movimientos, más tenues) y el año
//                      (la última opción, «+ Agregar 2027», prepara el año siguiente).
//    4 tarjetas ...... Ingresos, Gastos, Saldo y Gasto por día (mes) / por mes (año), con la
//                      comparación contra el mes anterior.
//    Tablero ......... dos columnas (PC): Gastos | Ingresos, cada una con su DONA arriba y su
//                      LISTA abajo. En el celular se ve una a la vez (pestañas) y hay un botón +.
//  AMPLIAR: tocar una tarjeta (o su botón ⤢) la agranda EN EL LUGAR a todo el ancho; la dona
//  ampliada suma ranking, barras del año y los movimientos más grandes; la lista ampliada suma
//  hora, categoría, totales y el orden por fecha o por monto. Esc la achica.
//  SINCRONIZACIÓN: Inicio recibe el Sincronizador (null en las pruebas de pantalla): muestra los
//  avisos («Llegó del celular: …»), pregunta antes de un borrado grande y, en el celular, abre el
//  link del QR de la PC (seriejbgastos://conectar…). La ventana está en sincro_ui.dart.
//  ATAJOS (PC): Ctrl+K buscar · Ctrl+P PDF · G nuevo gasto · I nuevo ingreso · ← → mes anterior /
//  siguiente · Esc cierra / achica / limpia la búsqueda.
// =====================================================================================

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:app_links/app_links.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/gastos.dart';
import '../datos/red.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'desplazamiento.dart';
import 'desc_vista.dart';
import 'crecer.dart';
import 'dona.dart';
import 'ficha.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'movimiento.dart';
import 'ia.dart';
import 'panel.dart';
import 'sincro_ui.dart';
import '../../serie/secciones.dart' show serie, tomarLinkPendiente;
import '../../serie/movimiento.dart';

/// Nombre de la app (serie «JB», como el Registro de Trabajo JB y Música JB).
const nombreApp = 'Registro de Gastos JB';
/// Lo que se ve grande en el encabezado (como en el Registro de Trabajo JB).
const nombreEncabezado = 'Javier Boccanera';

class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.gastos, this.sincro});
  final Gastos gastos;
  /// Sincronización PC ↔ celular. null en las pruebas de pantalla.
  final Sincronizador? sincro;

  @override
  State<Inicio> createState() => InicioState();
}

class InicioState extends State<Inicio> {
  Gastos get s => widget.gastos;
  final _busqueda = TextEditingController();
  final _focoBusqueda = FocusNode();
  final _scroll = ControlSuave();
  bool _panel = false;
  /// Cuánto se arrastró de costado (abrir / cerrar «Gestión y Datos» arrastrando, como en el
  /// Registro de Trabajo).
  double _arrastre = 0;
  Timer? _tHora;
  String? _errorAvisado;

  @override
  void initState() {
    super.initState();
    s.addListener(_cambio);
    widget.sincro?.addListener(_avisoSincro);
    // si una sincronización borraría mucho de golpe, se pregunta acá
    widget.sincro?.preguntar = (res) => mounted ? confirmarBorradosGrandes(context, res) : Future.value(false);
    if (Platform.isAndroid && widget.sincro != null) _escucharLinks();
    _busqueda.text = s.q;
    HardwareKeyboard.instance.addHandler(_atajos);
    // la «Hace 2 minutos» del encabezado y el tema automático se refrescan solos
    _tHora = Timer.periodic(const Duration(minutes: 1), (_) => _cambio());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (s.avisoInicio != null && mounted) dialogo(context, 'Se recuperaron tus datos', s.avisoInicio!);
    });
  }

  @override
  void dispose() {
    s.removeListener(_cambio);
    widget.sincro?.removeListener(_avisoSincro);
    widget.sincro?.preguntar = null;
    _links?.cancel();
    HardwareKeyboard.instance.removeHandler(_atajos);
    _tHora?.cancel();
    _busqueda.dispose();
    _focoBusqueda.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() {});
    // (mientras se escribe no se toca el texto: la búsqueda se aplica un instante después)
    if (_busqueda.text != s.q && !_focoBusqueda.hasFocus) _busqueda.text = s.q;
    // si no se puede guardar en el disco: se avisa UNA vez (el encabezado lo sigue mostrando en rojo)
    final e = s.errorGuardado;
    if (e != null && _errorAvisado == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) dialogo(context, 'No se pudo guardar', 'La app no pudo escribir tus datos en el disco (por ejemplo, porque está lleno). No cierres la app: lo vuelve a intentar sola cada 10 segundos y tus cambios siguen acá. Si el aviso sigue, liberá espacio o hacé un «Exportar respaldo» desde ☰.\n\nDetalle: $e');
      });
    }
    _errorAvisado = e;
  }

  /// Celular: el QR de la PC abre la app con un link (seriejbgastos://conectar?...).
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

  /// Cartelito cuando la sincronización trajo algo («Llegó del celular: 2 movimientos nuevos»).
  int _avisoVisto = 0;
  void _avisoSincro() {
    final x = widget.sincro;
    if (x == null || !mounted || x.numeroAviso == _avisoVisto) return;
    _avisoVisto = x.numeroAviso;
    final t = x.aviso ?? '';
    if (t.isNotEmpty) aviso(context, t.length > 110 ? '${t.substring(0, 110)}…' : t);
  }

  // ── Paneles y ventanas ──
  bool get panelAbierto => _panel;
  void abrirPanel() => setState(() => _panel = true);
  void cerrarPanel() => setState(() => _panel = false);
  bool get hayVentana => !(ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> nuevo(String k) => abrirMovimiento(context, s, kind: k);

  /// Atajos de teclado (como init() del HTML). Solo con la pantalla principal al frente.
  bool _atajos(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted || hayVentana) return false;
    // (Serie JB: con otra sección a la vista, los atajos son de esa otra)
    if (!TickerMode.of(context)) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final k = e.logicalKey;
    final escribiendo = FocusManager.instance.primaryFocus?.context?.widget is EditableText || _focoBusqueda.hasFocus;
    if (ctrl && k == LogicalKeyboardKey.keyK) {
      _focoBusqueda.requestFocus();
      return true;
    }
    if (ctrl && k == LogicalKeyboardKey.keyP) {
      abrirPdf(context, s);
      return true;
    }
    if (k == LogicalKeyboardKey.escape) {
      if (_panel) {
        cerrarPanel();
        return true;
      }
      if (s.exp != null) {
        s.ampliar(s.exp);
        return true;
      }
      if (s.q.isNotEmpty) {
        s.buscar('');
        _focoBusqueda.unfocus();
        return true;
      }
      return false;
    }
    if (ctrl || escribiendo || _panel || HardwareKeyboard.instance.isAltPressed) return false;
    if (k == LogicalKeyboardKey.keyG) {
      nuevo('g');
      return true;
    }
    if (k == LogicalKeyboardKey.keyI) {
      nuevo('i');
      return true;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      final n = s.month + (k == LogicalKeyboardKey.arrowRight ? 1 : -1);
      if (n >= 0 && n <= 12) s.verMes(n);
      return true;
    }
    return false;
  }

  /// CELULAR: todo en un CustomScrollView (ver «CELULAR» al final del archivo): período,
  /// buscador, la tarjeta del saldo y, según la barra de abajo, la lista única de movimientos
  /// (como sliver: se arma un día por vez) o el resumen.
  Widget _cuerpoCelular(BuildContext context) {
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Periodo(s: s, busqueda: _busqueda, foco: _focoBusqueda),
              const SizedBox(height: 16),
              // (no cambia al desplazar: se dibuja una vez y se reutiliza)
              RepaintBoundary(child: _BalanceCel(s: s)),
              if (s.vistaCel == 'resumen') ...[
                const SizedBox(height: 20),
                _Segmentos(opciones: const [('g', 'Gastos'), ('i', 'Ingresos')], valor: s.tab, alCambiar: s.verPestania, expandir: true, grande: true),
              ],
            ]),
          ),
        ),
        SliverPadding(
          // (abajo, lugar para el botón + sin tapar el último movimiento)
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          // (Gastos ↔ Ingresos del resumen: con un fundido, no de golpe)
          sliver: s.vistaCel == 'resumen' ? SliverToBoxAdapter(child: Transicion(clave: 'res-${s.tab}', child: RepaintBoundary(child: _Resumen(s: s, k: s.tab)))) : _MovimientosCel(s: s),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final cel = ancho < 640;
    return Scaffold(
      backgroundColor: p.oscuro ? const Color(0xFF09090A) : const Color(0xFFF6F6F7),
      // (el + se esconde con el panel ☰ abierto: si no, quedaba flotando encima del panel)
      bottomNavigationBar: cel ? _BarraCel(s: s) : null,
      floatingActionButton: cel && !_panel
          ? CajaPulsable(
              // celular: elegir gasto, ingreso o «Pegar de la IA»
              onTap: () => _menuAgregarCel(context, s),
              tooltip: 'Agregar',
              color: p.principal,
              radius: 999,
              shadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -4)],
              child: SizedBox(width: 56, height: 56, child: Center(child: Icono(IcG.plus, size: 26, color: p.sobrePrincipal))),
            )
          : null,
      body: Stack(children: [
        Column(children: [
          _Encabezado(s: s, abrirPanel: abrirPanel, busqueda: _busqueda, foco: _focoBusqueda),
          if (cel)
            Expanded(child: _cuerpoCelular(context))
          else
            Expanded(
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(32, 32, 32, 80 + MediaQuery.paddingOf(context).bottom),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1560),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _Periodo(s: s, busqueda: _busqueda, foco: _focoBusqueda),
                      const SizedBox(height: 28),
                      RepaintBoundary(child: _Estadisticas(s: s)),
                      ...[
                        const SizedBox(height: 48),
                        _Titulo(s.month > 0 ? '${meses[s.month - 1]} de ${s.year}' : 'Todo el año ${s.year}'),
                        const SizedBox(height: 32),
                        if (ancho < 1024) ...[
                          Center(child: _Segmentos(opciones: const [('g', 'Gastos'), ('i', 'Ingresos')], valor: s.tab, alCambiar: s.verPestania)),
                          const SizedBox(height: 16),
                        ],
                      ],
                      // (cada parte en su capa: al desplazar no se vuelven a pintar las donas ni las listas)
                      RepaintBoundary(child: _Tablero(s: s)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
        // ARRASTRAR DESDE EL BORDE IZQUIERDO (mantener el clic o el dedo y deslizar a la derecha)
        // abre «Gestión y Datos»: una franja invisible pegada al borde, solo con el panel cerrado.
        if (!_panel)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: cel ? 20 : 14,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _arrastre = 0,
                onHorizontalDragUpdate: (d) {
                  _arrastre += d.delta.dx;
                  if (_arrastre > 40 && !_panel) abrirPanel();
                },
              ),
            ),
          ),
        // panel lateral (☰ «Gestión y Datos»); arrastrándolo hacia la izquierda (en el panel o en el
        // fondo oscurecido) se cierra
        GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onHorizontalDragStart: _panel ? (_) => _arrastre = 0 : null,
          onHorizontalDragUpdate: _panel
              ? (d) {
                  _arrastre += d.delta.dx;
                  if (_arrastre < -60 && _panel) cerrarPanel();
                }
              : null,
          child: PanelLateral(abierto: _panel, gastos: s, sincro: widget.sincro, alCerrar: cerrarPanel),
        ),
      ]),
    );
  }
}

// ── Encabezado ──────────────────────────────────────────────────────────────────────

class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.s, required this.abrirPanel, required this.busqueda, required this.foco});
  final Gastos s;
  final VoidCallback abrirPanel;
  final TextEditingController busqueda;
  final FocusNode foco;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final periodo = s.month > 0 ? '${meses[s.month - 1]} ${s.year}' : 'Visión general ${s.year}';
    final guardado = s.errorGuardado != null ? 'No se pudo guardar: reintentando…' : (s.sucio ? 'Guardando…' : (s.savedAt > 0 ? 'Guardado ${fmtSaved(s.savedAt)}' : 'Todo se guarda solo'));
    final colorGuardado = s.errorGuardado != null ? const Color(0xFFEF4444) : (s.sucio ? const Color(0xFFF59E0B) : p.suave);
    return Container(
      padding: EdgeInsets.fromLTRB(ancho < 768 ? 16 : 24, (ancho < 768 ? 12 : 16) + MediaQuery.paddingOf(context).top, ancho < 768 ? 16 : 24, ancho < 768 ? 12 : 16),
      decoration: BoxDecoration(color: (p.oscuro ? const Color(0xFF09090A) : const Color(0xFFF6F6F7)).withValues(alpha: 0.95), border: Border(bottom: BorderSide(color: p.borde))),
      child: Row(children: [
        BotonIcono(Ic.menu, onTap: abrirPanel, size: 24, color: p.fuerte, padding: 8, radius: 8, tooltip: 'Menú'),
        SizedBox(width: ancho < 768 ? 8 : 12),
        Expanded(
          child: Pulsable(
            onTap: abrirPanel,
            builder: (c, h) => Row(children: [
              AnimatedScale(
                scale: h ? 1.05 : 1,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  width: ancho < 768 ? 40 : 48,
                  height: ancho < 768 ? 40 : 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF27272A), Colors.black], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x803F3F46)),
                    boxShadow: [...sombraMd, if (h) const BoxShadow(color: Color(0x663B82F6), blurRadius: 18)],
                  ),
                  child: Center(child: Logo(size: ancho < 768 ? 20 : 24)),
                ),
              ),
              SizedBox(width: ancho < 768 ? 8 : 12),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(nombreEncabezado, overflow: TextOverflow.ellipsis, style: ts(ancho < 768 ? 16 : 20, w: w7, c: p.fuerte, h: 1.25, ls: -0.4)),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      if (ancho >= 640) TextSpan(text: '$nombreApp  •  ', style: ts(ancho < 768 ? 10 : 11, w: w5, c: p.suave)),
                      TextSpan(text: periodo.toUpperCase(), style: ts(ancho < 768 ? 10 : 11, w: w7, c: p.azul, ls: 0.8)),
                      if (ancho >= 768) TextSpan(text: '  •  $guardado', style: ts(11, w: w6, c: colorGuardado)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
            ]),
          ),
        ),
        if (ancho >= 1024) ...[
          const SizedBox(width: 12),
          SizedBox(width: 270, child: _CajaBusqueda(controller: busqueda, foco: foco, s: s, atajo: true)),
        ],
      ]),
    );
  }
}

Timer? _demoraBusqueda;

class _CajaBusqueda extends StatelessWidget {
  const _CajaBusqueda({required this.controller, required this.foco, required this.s, this.atajo = false, this.alto = 44});
  final TextEditingController controller;
  final FocusNode foco;
  final Gastos s;
  final bool atajo;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde)),
      child: Row(children: [
        Icono(IcG.search, size: 18, color: p.suave),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: foco,
            // se busca un instante después de la última letra (no en cada letra: cada búsqueda
            // redibuja todo, y en el celular eso trababa el teclado)
            onChanged: (v) {
              _demoraBusqueda?.cancel();
              _demoraBusqueda = Timer(const Duration(milliseconds: 200), () => s.buscar(v));
            },
            style: ts(14, w: w5, c: p.fuerte),
            cursorColor: p.fuerte,
            decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: 'Buscar…', hintStyle: ts(14, w: w5, c: p.suave)),
          ),
        ),
        if (atajo) _Kbd('Ctrl K'),
      ]),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.t);
  final String t;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.borde)),
      child: Text(t, style: ts(10, w: w7, c: p.suave)),
    );
  }
}

// ── Período: meses y año ─────────────────────────────────────────────────────────────

class _Periodo extends StatelessWidget {
  const _Periodo({required this.s, required this.busqueda, required this.foco});
  final Gastos s;
  final TextEditingController busqueda;
  final FocusNode foco;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final conDatos = {for (final e in s.entries) if ((e['d'] as String).startsWith('${s.year}-')) int.parse((e['d'] as String).substring(5, 7))};
    final pc = ancho >= 1024;
    Widget boton(int m) {
      final on = s.month == m;
      final vacio = m > 0 && !conDatos.contains(m);
      final b = Pulsable(
        onTap: () => s.verMes(m),
        tooltip: m > 0 ? meses[m - 1] : null,
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: pc ? 4 : 13, vertical: 8),
          decoration: BoxDecoration(color: on ? const Color(0x38717179) : (h ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent), borderRadius: BorderRadius.circular(12)),
          child: Center(
            widthFactor: pc ? null : 1,
            child: Opacity(
              opacity: vacio && !on ? 0.86 : 1,
              child: Text(m == 0 ? 'Todo el Año' : meses[m - 1].substring(0, 3), maxLines: 1, style: ts(14, w: on ? w6 : (vacio ? w5 : w6), c: on || h ? p.fuerte : p.suave)),
            ),
          ),
        ),
      );
      return pc ? Expanded(flex: m == 0 ? 19 : 10, child: b) : b;
    }

    final barra = Container(
      height: 52,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
      child: pc ? Row(children: [for (var m = 0; m <= 12; m++) boton(m)]) : _TiraMeses(mes: s.month, boton: boton),
    );
    final ys = s.years();
    final anio = Desplegable<int>(
      valor: s.year,
      opciones: [for (final y in ys) (y, '$y'), if (ys.reduce(math.max) < 2100) (-1, '+ Agregar ${ys.reduce(math.max) + 1}')],
      onChanged: (v) => v == -1 ? s.agregarAnio() : s.verAnio(v),
      titulo: 'Año',
      estiloTexto: ts(15, w: w7, c: p.fuerte),
      padding: const EdgeInsets.symmetric(horizontal: 19),
      radio: 20,
      fondo: p.oscuro ? Z.b(0.05) : Z.n(0.04),
      borde: p.borde,
    );
    final caja = SizedBox(width: 130, height: 52, child: anio);
    if (pc) return Row(children: [Expanded(child: barra), const SizedBox(width: 16), caja]);
    if (ancho < 640) {
      // celular: ‹ Diciembre 2026 › (como el Registro de Trabajo) en vez de la tira de meses y el año
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _SelectorPeriodo(s: s),
        const SizedBox(height: 12),
        _CajaBusqueda(controller: busqueda, foco: foco, s: s, alto: 48),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: barra), const SizedBox(width: 12), caja]),
      const SizedBox(height: 16),
      _CajaBusqueda(controller: busqueda, foco: foco, s: s, alto: 48),
    ]);
  }
}

/// SELECTOR DE PERÍODO DEL CELULAR: ‹ Diciembre 2026 ›. Las flechas pasan de mes (o de año con
/// «Todo el año»); el centro abre una hoja de abajo con los años y una grilla de los 12 meses.
class _SelectorPeriodo extends StatelessWidget {
  const _SelectorPeriodo({required this.s});
  final Gastos s;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final texto = s.month == 0 ? 'Todo ${s.year}' : '${meses[s.month - 1]} ${s.year}';
    Widget flecha(int paso) {
      final puede = s.puedeMover(paso);
      return CajaPulsable(
        onTap: puede ? () => s.moverPeriodo(paso) : null,
        enabled: puede,
        radius: 14,
        hoverColor: p.hover,
        tooltip: paso < 0 ? 'Anterior' : 'Siguiente',
        padding: const EdgeInsets.all(12),
        child: Icono(paso < 0 ? IcG.left : IcG.right, size: 20, color: puede ? p.fuerte : p.tenue.withValues(alpha: 0.4)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
      child: Row(children: [
        flecha(-1),
        Expanded(
          child: CajaPulsable(
            onTap: () => _abrirHoja(context),
            radius: 14,
            hoverColor: p.hover,
            tooltip: 'Elegir mes y año',
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, w: w7, c: p.fuerte))),
              const SizedBox(width: 6),
              Icono(IcG.down, size: 16, color: p.tenue),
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
      builder: (c) => _HojaPeriodo(s: s),
    );
  }
}

/// Hoja de abajo del celular: años (chips) + «Todo el año» + grilla de los 12 meses. Los meses con
/// movimientos llevan un puntito.
class _HojaPeriodo extends StatefulWidget {
  const _HojaPeriodo({required this.s});
  final Gastos s;
  @override
  State<_HojaPeriodo> createState() => _HojaPeriodoState();
}

class _HojaPeriodoState extends State<_HojaPeriodo> {
  late int _anio = widget.s.year;

  void _elegir(int mes) {
    widget.s.verPeriodo(_anio, mes);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final s = widget.s;
    final ys = s.years();
    final conDatos = {for (final e in s.entries) if ((e['d'] as String).startsWith('$_anio-')) int.parse((e['d'] as String).substring(5, 7))};
    final activoFondo = p.oscuro ? Z.blanco : Z.z900, activoTexto = p.oscuro ? Z.negro : Z.blanco;
    final fondo = p.oscuro ? Z.b(0.06) : Z.z100;
    Widget chip(int y) {
      final on = _anio == y;
      return CajaPulsable(
        onTap: () => setState(() => _anio = y),
        color: on ? activoFondo : fondo,
        radius: 999,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text('$y', style: ts(14, w: w7, c: on ? activoTexto : p.fuerte)),
      );
    }

    Widget mes(int m) {
      final on = s.month == m && s.year == _anio;
      final hay = m > 0 && conDatos.contains(m);
      return CajaPulsable(
        onTap: () => _elegir(m),
        color: on ? activoFondo : fondo,
        radius: 14,
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(m == 0 ? 'Todo el año' : meses[m - 1].substring(0, 3), style: ts(15, w: on ? w7 : w6, c: on ? activoTexto : p.fuerte)),
          if (m > 0) ...[
            const SizedBox(height: 4),
            Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: hay ? (on ? activoTexto : p.azul) : Colors.transparent)),
          ],
        ]),
      );
    }

    final maxY = ys.reduce(math.max);
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF18181B) : Z.blanco, borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: p.borde))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.tenue.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(99)))),
        const SizedBox(height: 16),
        Text('AÑO', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final y in ys) ...[chip(y), const SizedBox(width: 8)],
            if (maxY < 2100)
              CajaPulsable(
                onTap: () {
                  s.agregarAnio();
                  Navigator.of(context).pop();
                },
                color: Colors.transparent,
                border: p.borde,
                radius: 999,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text('+ ${maxY + 1}', style: ts(14, w: w7, c: p.suave)),
              ),
          ]),
        ),
        const SizedBox(height: 20),
        Text('MES', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
        const SizedBox(height: 10),
        mes(0),
        const SizedBox(height: 8),
        for (var f = 0; f < 3; f++) ...[
          Row(children: [
            for (var k = 0; k < 4; k++) ...[
              if (k > 0) const SizedBox(width: 8),
              Expanded(child: mes(f * 4 + k + 1)),
            ],
          ]),
          if (f < 2) const SizedBox(height: 8),
        ],
      ]),
    );
  }
}

/// Meses del celular (no entran todos): tira que se desliza y que SIEMPRE muestra el mes elegido
/// (antes, con Diciembre elegido, la tira quedaba en «Todo el Año · Ene · Feb»).
class _TiraMeses extends StatefulWidget {
  const _TiraMeses({required this.mes, required this.boton});
  final int mes;
  final Widget Function(int) boton;
  @override
  State<_TiraMeses> createState() => _TiraMesesState();
}

class _TiraMesesState extends State<_TiraMeses> {
  final _claves = List.generate(13, (_) => GlobalKey());
  final _fila = GlobalKey();
  final _ctl = ScrollController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _mostrar(false);
  }

  @override
  void didUpdateWidget(_TiraMeses viejo) {
    super.didUpdateWidget(viejo);
    if (viejo.mes != widget.mes) _mostrar(true);
  }

  // (se mueve SOLO esta tira: Scrollable.ensureVisible también movería la pantalla entera)
  void _mostrar(bool animado) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final b = _claves[widget.mes].currentContext?.findRenderObject() as RenderBox?;
        final f = _fila.currentContext?.findRenderObject() as RenderBox?;
        if (!mounted || b == null || f == null || !_ctl.hasClients) return;
        final x = b.localToGlobal(Offset.zero, ancestor: f).dx;
        final destino = (x + b.size.width / 2 - _ctl.position.viewportDimension / 2).clamp(0.0, _ctl.position.maxScrollExtent);
        animado ? _ctl.animateTo(destino, duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : _ctl.jumpTo(destino);
      });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        controller: _ctl,
        scrollDirection: Axis.horizontal,
        child: Row(key: _fila, children: [for (var m = 0; m <= 12; m++) Padding(key: _claves[m], padding: const EdgeInsets.only(right: 4), child: widget.boton(m))]),
      );
}

/// Sombra de las tarjetas. En el celular, una sombra chica: las grandes y difusas (40 px) se
/// recalculan al desplazar y eran parte de lo que lo hacía ir lento.
List<BoxShadow> _sombraTarjeta(Pal p) => !conDesenfoque
    ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]
    : p.oscuro
        ? const [BoxShadow(color: Color(0xE6000000), blurRadius: 40, offset: Offset(0, 18), spreadRadius: -24)]
        : const [BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x2E000000), blurRadius: 32, offset: Offset(0, 12), spreadRadius: -18)];

// ── 4 tarjetas ───────────────────────────────────────────────────────────────────────

/// Número grande que nunca se sale de su caja (fitAll del HTML): achica la letra si no entra.
class Ajustado extends StatelessWidget {
  const Ajustado(this.texto, {super.key, required this.estilo, this.der = false});
  final String texto;
  final TextStyle estilo;
  final bool der;
  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, alignment: der ? Alignment.centerRight : Alignment.centerLeft, child: Text(texto, maxLines: 1, style: estilo));
}

class _Estadisticas extends StatelessWidget {
  const _Estadisticas({required this.s});
  final Gastos s;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final cur = s.inPeriod(s.year, s.month);
    final t = Gastos.totals(cur);
    Totales? prevT;
    var parcial = false;
    final now = DateTime.now();
    if (s.month > 0) {
      final py = s.month == 1 ? s.year - 1 : s.year, pm = s.month == 1 ? 12 : s.month - 1;
      var pl = s.inPeriod(py, pm);
      if (now.year == s.year && now.month == s.month) {
        parcial = true;
        pl = pl.where((e) => int.parse((e['d'] as String).substring(8, 10)) <= now.day).toList();
      }
      if (pl.isNotEmpty) prevT = Gastos.totals(pl);
    }
    final gl = cur.where((e) => e['k'] == 'g').toList();
    String avgLabel, avgSub;
    double avgVal;
    if (s.month > 0) {
      final dim = DateTime(s.year, s.month + 1, 0).day;
      final esCur = now.year == s.year && now.month == s.month;
      final div = esCur ? now.day : dim;
      avgLabel = 'Gasto por día';
      avgVal = t.g / div;
      avgSub = 'promedio de $div días${esCur ? ' (hasta hoy)' : ''}';
    } else {
      final ms = {for (final e in gl) (e['d'] as String).substring(5, 7)}.length;
      avgLabel = 'Gasto por mes';
      avgVal = ms > 0 ? t.g / ms : 0;
      avgSub = 'promedio de $ms ${ms == 1 ? 'mes' : 'meses'} con datos';
    }
    final rate = t.i > 0 ? (t.saldo / t.i * 100).round() : null;
    InlineSpan? delta(double c, double prev, bool buenoSiBaja) {
      if (prev == 0) return null;
      final pc = (c - prev) / prev * 100;
      if (!pc.isFinite) return null;
      final sube = pc >= 0, bueno = buenoSiBaja ? !sube : sube;
      final col = bueno ? p.verde : p.rojo400;
      return TextSpan(children: [
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icono(sube ? IcG.up : IcG.down, size: 14, color: col)),
        TextSpan(text: '${pctTxt(pc)}%', style: ts(12, w: w7, c: col)),
        TextSpan(text: parcial ? ' vs mismos días del mes anterior' : ' vs mes anterior'),
      ]);
    }

    final grande = ancho >= 640 ? 34.0 : 23.0;
    Widget tarjeta(String etiqueta, double valor, bool signo, Color color, InlineSpan sub, Color tinte) => Container(
          decoration: BoxDecoration(
            color: p.oscuro ? const Color(0xFF131315) : Z.blanco,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: p.borde),
            boxShadow: _sombraTarjeta(p),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            // resplandor de color arriba a la izquierda (.stat::before del HTML: 90 px de alto)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 90,
              child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment.topLeft, radius: 1.4, colors: [tinte, tinte.withValues(alpha: 0)], stops: const [0, 0.7]))),
            ),
            Padding(
              padding: EdgeInsets.all(ancho >= 640 ? 24 : 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(etiqueta, style: ts(14, w: w6, c: p.suave)),
                const SizedBox(height: 8),
                Ajustado(signo ? money(valor.roundToDouble(), true) : (valor.abs() < 1 ? money(valor) : moneyR(valor)), estilo: ts(grande, w: w8, c: color, h: 1.2, ls: -0.6)),
                const SizedBox(height: 8),
                Text.rich(sub, maxLines: ancho < 640 ? 3 : 2, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave)),
              ]),
            ),
          ]),
        );
    final cartas = [
      tarjeta('Ingresos', t.i, false, p.verde, (prevT != null ? delta(t.i, prevT.i, false) : null) ?? TextSpan(text: '${cur.length - gl.length} movimientos'), const Color(0x3310B981)),
      tarjeta('Gastos', t.g, false, p.rojo400, (prevT != null ? delta(t.g, prevT.g, true) : null) ?? TextSpan(text: '${gl.length} movimientos'), const Color(0x2EEF4444)),
      tarjeta('Saldo', t.saldo, true, t.saldo >= 0 ? p.fuerte : p.ambarTexto,
          TextSpan(text: rate == null ? 'sin ingresos en el período' : (t.saldo >= 0 ? 'te quedó el $rate% de lo que entró' : 'gastaste ${pctTxt(rate)}% más de lo que entró')),
          t.saldo >= 0 ? const Color(0x333B82F6) : const Color(0x38F59E0B)),
      tarjeta(avgLabel, avgVal, false, p.fuerte, TextSpan(text: avgSub), const Color(0x2E8B5CF6)),
    ];
    final gap = ancho >= 640 ? 20.0 : 12.0;
    if (ancho >= 1280) {
      return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < 4; i++) ...[if (i > 0) SizedBox(width: gap), Expanded(child: cartas[i])]]));
    }
    return Column(children: [
      IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: cartas[0]), SizedBox(width: gap), Expanded(child: cartas[1])])),
      SizedBox(height: gap),
      IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: cartas[2]), SizedBox(width: gap), Expanded(child: cartas[3])])),
    ]);
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Row(children: [
      Expanded(child: Container(height: 1, color: p.borde)),
      const SizedBox(width: 18),
      Text(texto.toUpperCase(), style: ts(12, w: w8, c: p.oscuro ? const Color(0xFFF87171) : const Color(0xFFB91C1C), ls: 2.4)),
      const SizedBox(width: 18),
      Expanded(child: Container(height: 1, color: p.borde)),
    ]);
  }
}

/// Selector de dos o más opciones (.seg del HTML): pestañas del celular y orden de la lista.
class _Segmentos extends StatelessWidget {
  const _Segmentos({required this.opciones, required this.valor, required this.alCambiar, this.expandir = false, this.grande = false});
  final List<(String, String)> opciones;
  final String valor;
  final ValueChanged<String> alCambiar;
  /// a todo el ancho (celular), cada opción mitad y mitad
  final bool expandir;
  /// más alto y con letra más grande (las pestañas Gastos / Ingresos del celular)
  final bool grande;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget opcion((String, String) o) {
      final on = o.$1 == valor;
      final w = Pulsable(
        onTap: () => alCambiar(o.$1),
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: grande ? 11 : 7),
          // (en oscuro la opción elegida se aclara: antes se oscurecía y casi no se distinguía)
          decoration: BoxDecoration(color: on ? (p.oscuro ? Z.b(0.13) : Z.blanco) : Colors.transparent, borderRadius: BorderRadius.circular(10), boxShadow: on ? const [BoxShadow(color: Color(0x2E000000), blurRadius: 4, offset: Offset(0, 1))] : null),
          child: Center(widthFactor: expandir ? null : 1, child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(grande ? 15 : 13, w: w7, c: on || h ? p.fuerte : p.suave))),
        ),
      );
      return expandir ? Expanded(child: w) : w;
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borde)),
      child: Row(mainAxisSize: expandir ? MainAxisSize.max : MainAxisSize.min, children: [for (final o in opciones) opcion(o)]),
    );
  }
}

// ── Tablero: donas y listas (con la tarjeta ampliada a todo el ancho) ─────────────────

class _Tablero extends StatefulWidget {
  const _Tablero({required this.s});
  final Gastos s;
  @override
  State<_Tablero> createState() => _TableroState();
}

/// AMPLIAR / ACHICAR (PC, dos columnas): la tarjeta CRECE de verdad desde su lugar (crecer.dart):
///   ampliar → el tablero toma su forma nueva (la ampliada a todo el ancho) pero la tarjeta se ve
///             primero del tamaño y en el lugar de antes y se agranda de a poco hacia el costado y
///             hacia abajo; lo de abajo se corre suave; la otra tarjeta aparece cuando ya creció.
///   achicar → al revés: la otra se desvanece, la ampliada se encoge hasta su lugar de chica y
///             recién ahí el tablero vuelve a dos columnas (la de al lado aparece suave).
/// Con «reducir animaciones» del sistema, cambia al instante. Ventana angosta (una columna): la
/// tarjeta ya ocupa todo el ancho, así que solo crece su alto, suave.
class _TableroState extends State<_Tablero> with TickerProviderStateMixin {
  Gastos get s => widget.s;
  /// La ampliada a la que se va o se fue (lo pedido).
  late String? _objetivo = s.exp;
  /// La forma que se DIBUJA ahora (durante el achicar sigue siendo la ampliada hasta terminar).
  late String? _forma = s.exp;
  /// La tarjeta que está creciendo o achicándose (null = ninguna).
  String? _anima;
  /// La que se acaba de achicar (al volver a dos columnas no parpadea: ya está en su lugar).
  String? _achicada;
  /// Cuánto creció [_anima]: 0 = chica, 1 = ampliada.
  late final AnimationController _c = AnimationController(vsync: this);
  /// Las demás tarjetas aparecen cuando la ampliada ya creció un poco (y se van primero al achicar).
  late final CurvedAnimation _otras = CurvedAnimation(parent: _c, curve: const Interval(0.35, 1, curve: Curves.easeOut));
  /// Al volver a dos columnas, las otras aparecen suave.
  late final AnimationController _vuelta = AnimationController(vsync: this, value: 1);
  /// El alto de cada tarjeta chica (de ahí arranca al crecer y ahí vuelve al achicar).
  final _altos = <String, double>{};

  static const _crecer = Duration(milliseconds: 680), _encoger = Duration(milliseconds: 560), _aparecer = Duration(milliseconds: 320);

  @override
  void didUpdateWidget(_Tablero o) {
    super.didUpdateWidget(o);
    _seguir();
  }

  @override
  void dispose() {
    _otras.dispose();
    _c.dispose();
    _vuelta.dispose();
    super.dispose();
  }

  void _seguir() {
    final pedido = s.exp;
    if (pedido == _objetivo) return;
    _objetivo = pedido;
    final sinAnimar = (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || MediaQuery.sizeOf(context).width < 1024;
    if (sinAnimar) {
      _forma = pedido;
      _anima = null;
      _achicada = null;
      _c.value = 1;
      _vuelta.value = 1;
      return;
    }
    if (pedido != null) {
      // AMPLIAR: desde chica (o desde donde iba, si se estaba achicando esa misma)
      final desde = _anima == pedido ? _c.value : 0.0;
      _forma = pedido;
      _anima = pedido;
      _achicada = null;
      _vuelta.value = 1;
      _c.value = desde;
      _c.animateTo(1, duration: _crecer * (1 - desde), curve: Ritmo.crece).then((_) {
        if (mounted && _anima == pedido) setState(() => _anima = null);
      });
    } else {
      // ACHICAR: la ampliada se encoge hasta su lugar y recién ahí vuelven las dos columnas
      final k = _forma;
      if (k == null) return;
      _anima = k;
      if (_c.value == 0) _c.value = 1;
      _c.animateTo(0, duration: _encoger * _c.value, curve: Ritmo.crece).then((_) {
        if (!mounted || _objetivo != null) return;
        setState(() {
          _forma = null;
          _anima = null;
          _achicada = k;
        });
        _vuelta.value = 0;
        _vuelta.animateTo(1, duration: _aparecer, curve: Ritmo.entra);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final gap = ancho >= 1280 ? 40.0 : 32.0;
    if (ancho < 1024) {
      // ventana angosta: una columna, la de la pestaña elegida (al cambiar, con un fundido); al
      // ampliar, la tarjeta ya está a todo el ancho: su alto crece suave
      Widget suave(Widget w) => ClipRect(child: AnimatedSize(duration: ritmo(context, Ritmo.desplegar), curve: Ritmo.crece, alignment: Alignment.topCenter, child: w));
      return Transicion(
        clave: 'tab-${s.tab}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          suave(_Resumen(s: s, k: s.tab)),
          SizedBox(height: gap),
          suave(_Lista(s: s, k: s.tab)),
        ]),
      );
    }
    // (sin IntrinsicHeight: la dona se dibuja con LayoutBuilder, que no lo admite)
    final forma = _forma ?? '';
    Widget tarjeta(String clave, Widget w) {
      if (clave == _anima) {
        return AnimatedBuilder(
          animation: _c,
          builder: (c, hijo) => Revelar(t: _c.value, derecha: clave.endsWith('-i'), separacion: gap, altoInicial: _altos[clave], borde: Pal.de(c).borde, child: hijo),
          child: w,
        );
      }
      if (_forma == null) {
        // dos columnas: se anota su alto (de ahí crece) y, si recién se achicó otra, aparece suave
        final medida = Medir(alMedir: (h) => _altos[clave] = h, child: w);
        return clave == _achicada ? medida : FadeTransition(opacity: _vuelta, child: medida);
      }
      return _anima != null ? FadeTransition(opacity: _otras, child: w) : w;
    }

    Widget par(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), SizedBox(width: gap), Expanded(child: b)]);
    final rg = tarjeta('sum-g', _Resumen(s: s, k: 'g', exp: forma)),
        ri = tarjeta('sum-i', _Resumen(s: s, k: 'i', exp: forma)),
        lg = tarjeta('list-g', _Lista(s: s, k: 'g', exp: forma)),
        li = tarjeta('list-i', _Lista(s: s, k: 'i', exp: forma));
    final filas = <Widget>[];
    if (forma.startsWith('sum')) {
      // la dona ampliada ocupa todo el ancho; su pareja abajo, también a lo ancho; las listas después
      filas.addAll([forma == 'sum-g' ? rg : ri, forma == 'sum-g' ? ri : rg, par(lg, li)]);
    } else if (forma.startsWith('list')) {
      filas.addAll([par(rg, ri), forma == 'list-g' ? lg : li, forma == 'list-g' ? li : lg]);
    } else {
      filas.addAll([par(rg, ri), par(lg, li)]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < filas.length; i++) ...[if (i > 0) SizedBox(height: gap), filas[i]]]);
  }
}

/// TRANSICIÓN SUAVE entre dos formas de la misma parte de la pantalla (ampliar / achicar una
/// tarjeta, Gastos ↔ Ingresos): lo de antes se desvanece mientras lo nuevo aparece creciendo un
/// poquito, y el ALTO se acomoda suave en vez de saltar. Cambia solo cuando cambia [clave] (un
/// dato nuevo dentro de la misma forma se dibuja directo, sin animación). Dura ~0,5 s y no cuesta
/// casi nada: durante ese ratito se dibujan las dos formas, después solo la nueva.
class Transicion extends StatelessWidget {
  const Transicion({super.key, required this.clave, required this.child});
  final String clave;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
        // (dic 2026: más pausado, «premium» —ver lib/serie/movimiento.dart—)
        duration: ritmo(context, Ritmo.desplegar),
        curve: Ritmo.crece,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: ritmo(context, Ritmo.fundido),
          switchInCurve: Ritmo.entra,
          switchOutCurve: Ritmo.sale,
          // lo que se va queda arriba, sin ocupar lugar: el alto lo manda lo nuevo
          layoutBuilder: (actual, anteriores) => Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
            for (final a in anteriores) Positioned(left: 0, right: 0, top: 0, child: IgnorePointer(child: a)),
            if (actual != null) actual,
          ]),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween<double>(begin: .97, end: 1).animate(a), alignment: Alignment.topCenter, child: c),
          ),
          child: KeyedSubtree(key: ValueKey(clave), child: child),
        ),
      );
}

/// Tarjeta blanca/oscura con borde y sombra (.card).
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child, this.padding = EdgeInsets.zero, this.onTap, this.ampliada = false});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final bool ampliada;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final caja = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: padding,
      decoration: BoxDecoration(
        color: p.oscuro ? const Color(0xFF131315) : Z.blanco,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.borde),
        boxShadow: _sombraTarjeta(p),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (onTap == null) return caja;
    return MouseRegion(cursor: ampliada ? SystemMouseCursors.zoomOut : SystemMouseCursors.zoomIn, child: GestureDetector(onTap: onTap, child: caja));
  }
}

class _BotonAmpliar extends StatelessWidget {
  const _BotonAmpliar({required this.ampliada, required this.onTap, required this.tip});
  final bool ampliada;
  final VoidCallback onTap;
  final String tip;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      tooltip: tip,
      builder: (c, h) => AnimatedScale(
        scale: h ? 1.06 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
          child: Center(child: Icono(ampliada ? IcG.min : IcG.max, size: 17, color: h ? p.fuerte : p.suave)),
        ),
      ),
    );
  }
}

class _Pildora extends StatelessWidget {
  const _Pildora({required this.texto, this.color, this.onTap});
  final String texto;
  final String? color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      builder: (c, h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(999), border: Border.all(color: p.borde)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (color != null) ...[Container(width: 10, height: 10, decoration: BoxDecoration(color: colorDe(color), shape: BoxShape.circle)), const SizedBox(width: 6)],
          Flexible(child: Text(texto, overflow: TextOverflow.ellipsis, style: ts(11.5, w: w7, c: h ? p.fuerte : p.suave))),
          const SizedBox(width: 6),
          Icono(IcG.x, size: 12, color: p.suave),
        ]),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.etiqueta, this.valor, {this.color, this.extra});
  final String etiqueta, valor;
  final Color? color;
  final InlineSpan? extra;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(etiqueta.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(10.5, w: w8, c: p.suave, ls: 1, h: 1.3)),
        const SizedBox(height: 3),
        extra != null ? Text.rich(extra!, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: w8, c: color ?? p.fuerte)) : Ajustado(valor, estilo: ts(18, w: w8, c: color ?? p.fuerte)),
      ]),
    );
  }
}

Widget _grilla(List<Widget> hijos, int columnas, double gap) {
  final filas = <Widget>[];
  for (var i = 0; i < hijos.length; i += columnas) {
    filas.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var j = 0; j < columnas; j++) ...[if (j > 0) SizedBox(width: gap), Expanded(child: i + j < hijos.length ? hijos[i + j] : const SizedBox())]
    ]));
  }
  return Column(children: [for (var i = 0; i < filas.length; i++) ...[if (i > 0) SizedBox(height: gap), filas[i]]]);
}

/// Variación corta para el detalle ampliado (en gastos subir es rojo; en ingresos, verde).
InlineSpan _dPct(BuildContext context, double cur, double prev, String k) {
  final p = Pal.de(context);
  if (prev == 0) return TextSpan(text: cur != 0 ? 'nuevo' : '—', style: TextStyle(color: p.suave));
  final pc = (cur - prev) / prev * 100;
  if (pc.abs() < .5) return TextSpan(text: '= 0%', style: TextStyle(color: p.suave));
  final sube = pc >= 0, bueno = k == 'g' ? !sube : sube;
  return TextSpan(text: '${sube ? '▲' : '▼'} ${pctTxt(pc)}%', style: TextStyle(color: bueno ? p.verde : p.rojo400));
}

// ── Resumen (dona) ───────────────────────────────────────────────────────────────────

class _Resumen extends StatelessWidget {
  const _Resumen({required this.s, required this.k, this.exp});
  final Gastos s;
  final String k;
  /// La tarjeta ampliada CON LA QUE SE ARMÓ esta forma del tablero (null = la actual). Durante la
  /// animación de ampliar, la forma vieja se sigue dibujando un ratito: tiene que acordarse de
  /// cómo era, no leer la nueva (si no, se dibujaba «ampliada» en media pantalla y se desbordaba).
  final String? exp;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final cur = s.inPeriod(s.year, s.month);
    final grupos = s.groupBy(cur, k);
    final total = Gastos.sum(cur.where((e) => e['k'] == k));
    final sel = k == 'g' ? s.catFilter : s.srcFilter;
    final selG = grupos.where((g) => g.id == sel).firstOrNull;
    // en el celular el resumen tiene su propia vista: se muestra siempre completo (sin ampliar)
    final cel = ancho < 640;
    final xp = cel || (exp ?? s.exp) == 'sum-$k';
    final titulo = k == 'g' ? 'Gastos por categoría' : 'Ingresos por fuente';
    final cabecera = Row(children: [
      Expanded(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: titulo.toUpperCase()),
            if (xp) TextSpan(text: ' · ${s.month > 0 ? '${meses[s.month - 1]} ${s.year}' : 'Todo ${s.year}'}'.toUpperCase(), style: TextStyle(color: p.fuerte)),
          ]),
          style: ts(11, w: w8, c: p.suave, ls: 1.1),
        ),
      ),
      if (!cel) ...[
        Text(xp ? 'tocá la dona o una fila para filtrar' : 'tocá la tarjeta para ampliar', style: ts(11, w: w6, c: p.suave)),
        const SizedBox(width: 12),
        _BotonAmpliar(ampliada: xp, onTap: () => s.ampliar('sum-$k'), tip: xp ? 'Achicar (Esc)' : 'Ampliar'),
      ],
    ]);
    final dona = Dona(grupos: grupos, total: total, etiqueta: k == 'g' ? 'Gastos' : 'Ingresos', k: k, sel: sel, onTocar: (id) => s.filtrar(k, id));
    final filtro = selG != null
        ? Padding(padding: const EdgeInsets.only(top: 16), child: Center(child: _Pildora(texto: 'Mostrando solo ${selG.name}', onTap: () => s.filtrar(k, selG.id))))
        : const SizedBox.shrink();
    Widget cuerpo;
    if (grupos.isEmpty) {
      cuerpo = Padding(padding: const EdgeInsets.symmetric(vertical: 64), child: Center(child: Text('Sin movimientos en este período.', style: ts(14, c: p.suave))));
    } else if (!xp) {
      cuerpo = Column(children: [Center(child: dona), filtro]);
    } else {
      final kpis = _kpisResumen(context, cur, total);
      final arriba = ancho >= 1024
          ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [SizedBox(width: 320, child: Column(children: [Center(child: dona), filtro])), const SizedBox(width: 40), Expanded(child: kpis)])
          : Column(children: [Center(child: dona), filtro, const SizedBox(height: 24), kpis]);
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [arriba, const SizedBox(height: 28), _detalle(context, cur, grupos, total, sel)]);
    }
    return Tarjeta(
      padding: EdgeInsets.fromLTRB(cel ? 18 : 24, 20, cel ? 18 : 24, 20),
      ampliada: xp,
      onTap: cel ? null : () => s.ampliar('sum-$k'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cabecera, const SizedBox(height: 16), cuerpo]),
    );
  }

  Widget _kpisResumen(BuildContext context, List<Mov> cur, double total) {
    final p = Pal.de(context);
    final n = cur.where((e) => e['k'] == k).length;
    final (pl, etiqueta) = s.prevPeriod();
    final pt = Gastos.sum(pl.where((e) => e['k'] == k));
    return _grilla([
      _Kpi('Total', money(total), color: k == 'g' ? p.rojo400 : p.verde),
      _Kpi('Movimientos', '$n'),
      _Kpi(MediaQuery.sizeOf(context).width < 640 ? 'Promedio' : 'Promedio por movimiento', money(n > 0 ? total / n : 0)),
      _Kpi(etiqueta, '', extra: TextSpan(children: [_dPct(context, total, pt, k), if (pt > 0) TextSpan(text: '  ${moneyShort(pt)}', style: ts(12, w: w6, c: p.suave))])),
    ], 2, 12);
  }

  Widget _detalle(BuildContext context, List<Mov> cur, List<Grupo> grupos, double total, String? sel) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final (pl, etiqueta) = s.prevPeriod();
    final prevG = {for (final g in s.groupBy(pl, k)) g.id: g.total};
    Widget sec(String t, Widget x) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(t.toUpperCase(), style: ts(10.5, w: w8, c: p.suave, ls: 1.1)), const SizedBox(height: 8), x]);
    final angosto = ancho < 640;
    Widget fila(Grupo g, {bool cabecera = false}) {
      final pc = total > 0 ? g.total / total * 100 : 0.0;
      final on = sel == g.id && !cabecera;
      final cuerpo = Row(children: [
        SizedBox(width: 12, child: cabecera ? null : Container(width: 10, height: 10, decoration: BoxDecoration(color: colorDe(g.color), shape: BoxShape.circle))),
        const SizedBox(width: 12),
        Expanded(flex: 11, child: Text(cabecera ? 'NOMBRE' : g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: cabecera ? ts(10, w: w8, c: p.suave, ls: 1) : ts(12, w: w7, c: p.fuerte, ls: 0.2))),
        if (!angosto) ...[
          const SizedBox(width: 12),
          Expanded(
            flex: 10,
            child: cabecera
                ? const SizedBox()
                : Container(
                    height: 8,
                    decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(99)),
                    child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: (math.max(pc, 1.5) / 100).clamp(0, 1), child: Container(decoration: BoxDecoration(color: colorDe(g.color), borderRadius: BorderRadius.circular(99)))),
                  ),
          ),
        ],
        const SizedBox(width: 12),
        SizedBox(width: angosto ? 96 : 108, child: Text(cabecera ? 'MONTO' : moneyC(g.total.roundToDouble(), 12), textAlign: TextAlign.right, style: cabecera ? ts(10, w: w8, c: p.suave, ls: 1) : ts(13, w: w8, c: p.fuerte))),
        const SizedBox(width: 12),
        SizedBox(width: 40, child: Text(cabecera ? '%' : '${pc.round()}%', textAlign: TextAlign.right, style: cabecera ? ts(10, w: w8, c: p.suave) : ts(12, w: w6, c: p.suave))),
        if (!angosto) ...[
          const SizedBox(width: 12),
          SizedBox(width: 64, child: Text(cabecera ? 'CANT.' : '${g.n} mov.', textAlign: TextAlign.right, style: cabecera ? ts(10, w: w8, c: p.suave, ls: 1) : ts(12, w: w6, c: p.suave))),
          const SizedBox(width: 12),
          SizedBox(
            width: 74,
            child: cabecera
                ? Tooltip(message: etiqueta, child: Text(s.month > 0 ? 'VS MES ANT.' : 'VS AÑO ANT.', textAlign: TextAlign.right, maxLines: 1, style: ts(9.5, w: w8, c: p.suave)))
                : Text.rich(_dPct(context, g.total, prevG[g.id] ?? 0, k), textAlign: TextAlign.right, maxLines: 1, style: ts(12, w: w6)),
          ),
        ],
      ]);
      if (cabecera) return Padding(padding: const EdgeInsets.fromLTRB(11, 0, 11, 5), child: cuerpo);
      return Pulsable(
        onTap: () => s.filtrar(k, g.id),
        tooltip: '${g.name}: tocá para filtrar',
        builder: (c, h) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(color: (h || on) ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent, borderRadius: BorderRadius.circular(12), border: on ? Border.all(color: colorDe(g.color).withValues(alpha: 0.55)) : null),
          child: cuerpo,
        ),
      );
    }

    final ranking = sec(k == 'g' ? 'Ranking por categoría' : 'Ranking por fuente', Column(children: [fila(Grupo('', '', '#000000'), cabecera: true), for (final g in grupos) fila(g)]));
    final nombreSel = sel != null ? ' · ${s.catOf(k, sel)['name']}' : '';
    final barras = sec('Evolución ${s.year}$nombreSel', _BarrasAnio(s: s, k: k, sel: sel));
    final tops = cur.where((e) => e['k'] == k && (sel == null || e['c'] == sel)).toList()..sort((a, b) => Gastos.monto(b).compareTo(Gastos.monto(a)));
    final grandes = sec(
      'Los más grandes$nombreSel',
      tops.isEmpty
          ? Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Sin movimientos.', style: ts(14, c: p.suave)))
          : Column(children: [
              for (final e in tops.take(5))
                Pulsable(
                  onTap: () => verMovimiento(context, s, e['id'] as String),
                  tooltip: 'Editar',
                  builder: (c, h) {
                    final cc = s.catOf(k, e['c']);
                    final f = parseISO(e['d'] as String)!;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: h ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                      child: IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Container(width: 5, decoration: BoxDecoration(color: colorDe(cc['color'] as String?), borderRadius: BorderRadius.circular(4))),
                          const SizedBox(width: 12),
                          SizedBox(width: angosto ? 46 : 64, child: Center(widthFactor: 1, child: Align(alignment: Alignment.centerLeft, child: Text('${f.day} ${meses[f.month - 1].substring(0, 3).toLowerCase()}', style: ts(12.5, w: w7, c: p.suave))))),
                          SizedBox(width: angosto ? 8 : 12),
                          Expanded(child: Align(alignment: Alignment.centerLeft, child: Text((e['t'] as String).isNotEmpty ? e['t'] as String : cc['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: w6, c: p.fuerte)))),
                          const SizedBox(width: 12),
                          ConstrainedBox(constraints: BoxConstraints(maxWidth: angosto ? 110 : 176), child: Align(alignment: Alignment.centerRight, child: Text(moneyC(Gastos.monto(e), angosto ? 12 : 16), style: ts(13.5, w: w8, c: p.fuerte)))),
                        ]),
                      ),
                    );
                  },
                ),
            ]),
    );
    if (ancho >= 1280) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 125, child: ranking),
        const SizedBox(width: 40),
        Expanded(flex: 100, child: Column(children: [barras, const SizedBox(height: 28), grandes])),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ranking, const SizedBox(height: 28), barras, const SizedBox(height: 28), grandes]);
  }
}

/// Barras del año (12 meses) apiladas por categoría/fuente; tocar un mes lo abre (yearBars).
class _BarrasAnio extends StatefulWidget {
  const _BarrasAnio({required this.s, required this.k, this.sel});
  final Gastos s;
  final String k;
  final String? sel;
  @override
  State<_BarrasAnio> createState() => _BarrasAnioState();
}

class _BarrasAnioState extends State<_BarrasAnio> {
  int? _hover;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final s = widget.s;
    final ys = s.inPeriod(s.year, 0).where((e) => e['k'] == widget.k).toList();
    final gs = s.groupBy(ys, widget.k);
    final por = List.generate(12, (_) => <String, double>{});
    for (final e in ys) {
      final m = int.parse((e['d'] as String).substring(5, 7)) - 1;
      por[m][e['c'] as String] = (por[m][e['c'] as String] ?? 0) + Gastos.monto(e);
    }
    return AspectRatio(
      aspectRatio: 720 / 200,
      child: LayoutBuilder(builder: (c, cons) {
        final cw = cons.maxWidth / 12;
        int? mes(Offset o) => (o.dx / cw).floor().clamp(0, 11);
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (e) => setState(() => _hover = mes(e.localPosition)),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => s.verMes(mes(e.localPosition)! + 1),
            child: CustomPaint(size: Size.infinite, painter: _PintorBarras(por, gs, widget.sel, s.month, _hover, p, s.year)),
          ),
        );
      }),
    );
  }
}

class _PintorBarras extends CustomPainter {
  _PintorBarras(this.por, this.gs, this.sel, this.mesVisto, this.hover, this.p, this.anio);
  final List<Map<String, double>> por;
  final List<Grupo> gs;
  final String? sel;
  final int mesVisto, anio;
  final int? hover;
  final Pal p;

  @override
  void paint(Canvas canvas, Size size) {
    final e = size.width / 720;
    final tot = [for (final m in por) m.values.fold(0.0, (a, b) => a + b)];
    final max = math.max(1.0, tot.reduce(math.max));
    const top = 22.0, base = 176.0;
    final cw = 720 / 12, bw = cw * .56;
    final fondo = p.oscuro ? Z.b(0.05) : Z.n(0.04);
    for (var i = 0; i < 12; i++) {
      if (mesVisto == i + 1 || hover == i) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH((i * cw + 2) * e, 2 * e, (cw - 4) * e, 196 * e), Radius.circular(10 * e)), Paint()..color = fondo);
      }
      var y = base;
      final x = i * cw + (cw - bw) / 2;
      final val = sel != null ? (por[i][sel] ?? 0) : tot[i];
      for (final g in gs) {
        final v = por[i][g.id] ?? 0;
        if (v == 0) continue;
        final h = v / max * (base - top);
        y -= h;
        canvas.drawRect(Rect.fromLTWH(x * e, y * e, bw * e, math.max(h, .8) * e), Paint()..color = colorDe(g.color).withValues(alpha: sel != null && sel != g.id ? .2 : 1));
      }
      void texto(String t, double cx, double cy, Color c, double fs) {
        final tp = TextPainter(text: TextSpan(text: t, style: ts(fs * e, w: w7, c: c)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(cx * e - tp.width / 2, cy * e - tp.height));
      }

      if (val > 0) texto(moneyShort(val).replaceFirst('\$', ''), x + bw / 2, y - 3, p.fuerte, 9.5);
      texto(meses[i].substring(0, 3), x + bw / 2, 197, mesVisto == i + 1 ? p.fuerte : p.suave, 10);
    }
  }

  @override
  bool shouldRepaint(_PintorBarras o) => true;
}

// ── Lista de gastos / ingresos ─────────────────────────────────────────────────────

class _Lista extends StatelessWidget {
  const _Lista({required this.s, required this.k, this.exp});
  final Gastos s;
  final String k;
  /// (igual que en _Resumen: la ampliada con la que se armó esta forma del tablero)
  final String? exp;

  static const maxFilas = 14, maxFilasXp = 22;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final flt = k == 'g' ? s.catFilter : s.srcFilter;
    final cel = ancho < 640;
    final xp = !cel && (exp ?? s.exp) == 'list-$k';
    // (el celular también puede ordenar por monto, desde la cabecera de la lista)
    final porMonto = (xp || cel) && s.sort[k] == 'a';
    final list = s.inPeriod(s.year, s.month).where((e) => e['k'] == k && s.matchesText(e) && (flt == null || e['c'] == flt)).toList();
    list.sort(porMonto
        ? (a, b) {
            final x = Gastos.monto(b).compareTo(Gastos.monto(a));
            return x != 0 ? x : (b['d'] as String).compareTo(a['d'] as String);
          }
        : (a, b) {
            var x = (b['d'] as String).compareTo(a['d'] as String);
            if (x != 0) return x;
            x = ((b['hr'] ?? '') as String).compareTo((a['hr'] ?? '') as String);
            if (x != 0) return x;
            return (b['id'] as String).compareTo(a['id'] as String);
          });
    final fc = flt != null ? s.catOf(k, flt) : null;
    final total = Gastos.sum(list);
    final acento = k == 'g' ? p.rojo400 : p.verde;
    final grande = list.fold(0.0, (m, e) => math.max(m, Gastos.monto(e)));

    // filas (con franjas de mes en «Todo el año» ordenado por fecha)
    final mTot = <int, (int, double)>{};
    if (s.month == 0 && !porMonto) {
      for (final e in list) {
        final m = int.parse((e['d'] as String).substring(5, 7));
        final o = mTot[m] ?? (0, 0.0);
        mTot[m] = (o.$1 + 1, o.$2 + Gastos.monto(e));
      }
    }
    final hijos = <Widget>[];
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      final m = int.parse((e['d'] as String).substring(5, 7));
      final nuevoMes = s.month == 0 && !porMonto && (i == 0 || int.parse((list[i - 1]['d'] as String).substring(5, 7)) != m);
      if (nuevoMes) hijos.add(_FranjaMes(mes: m, n: mTot[m]!.$1, total: mTot[m]!.$2));
      final primero = porMonto || nuevoMes || i == 0 || list[i - 1]['d'] != e['d'];
      hijos.add(_Fila(s: s, e: e, primero: primero, xp: xp, separador: !nuevoMes && i > 0 && primero));
    }

    final cabecera = Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      child: Row(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k == 'g' ? 'Gastos' : 'Ingresos', style: ts(20, w: w8, c: p.fuerte, ls: -0.4)),
          const SizedBox(height: 4),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            Text('${list.length} ${list.length == 1 ? 'movimiento' : 'movimientos'}${s.q.isNotEmpty ? ' · búsqueda' : ''}', style: ts(12, c: p.suave)),
            if (fc != null) _Pildora(texto: fc['name'] as String, color: fc['color'] as String?, onTap: () => s.filtrar(k, flt)),
          ]),
        ]),
        const SizedBox(width: 12),
        Expanded(child: xp ? const SizedBox() : Ajustado(money(total.roundToDouble()), der: true, estilo: ts(27, w: w8, c: acento, ls: -0.5))),
        SizedBox(width: cel ? 12 : 16),
        _BotonAmpliar(ampliada: xp, onTap: () => s.ampliar('list-$k'), tip: xp ? 'Achicar (Esc)' : 'Ampliar: hora, ${k == 'g' ? 'categoría' : 'fuente'} y más datos'),
        SizedBox(width: cel ? 12 : 16),
        CajaPulsable(
          onTap: () => abrirMovimiento(context, s, kind: k),
          color: p.principal,
          radius: 999,
          shadow: sombraLg,
          tooltip: k == 'g' ? 'Nuevo gasto (G)' : 'Nuevo ingreso (I)',
          child: SizedBox(width: 44, height: 44, child: Center(child: Icono(IcG.plus, size: 22, color: p.sobrePrincipal))),
        ),
      ]),
    );

    final barraXp = !xp
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _grilla([
                _Kpi('Total', money(total), color: acento),
                _Kpi('Movimientos', '${list.length}'),
                _Kpi('Promedio', money(list.isEmpty ? 0 : total / list.length)),
                _Kpi('Más grande', money(grande)),
              ], ancho >= 640 ? 4 : 2, 12),
              const SizedBox(height: 20),
              Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8, children: [
                _Segmentos(opciones: const [('d', 'Por fecha'), ('a', 'Por monto')], valor: s.sort[k]!, alCambiar: (v) => s.ordenar(k, v)),
                Text('Tocá un movimiento para verlo', style: ts(12, c: p.suave)),
              ]),
            ]),
          );

    Widget cuerpo;
    if (list.isEmpty) {
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Text(s.entries.isNotEmpty && (s.q.isNotEmpty || flt != null) ? 'Nada coincide con el filtro.' : 'Todavía no hay ${k == 'g' ? 'gastos' : 'ingresos'} en este período. Tocá + para agregar uno.', textAlign: TextAlign.center, style: ts(14, c: p.suave)),
      );
    } else {
      final encabezado = cel ? Divider(height: 1, thickness: 1, color: p.borde) : _EncabezadoTabla(k: k, xp: xp, porMonto: porMonto);
      final tope = (xp ? maxFilasXp : maxFilas) * 52.0;
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        encabezado,
        // (en el celular la lista entera, sin una caja con scroll adentro de la pantalla que scrollea)
        !cel && list.length > (xp ? maxFilasXp : maxFilas)
            ? ConstrainedBox(constraints: BoxConstraints(maxHeight: tope), child: _Desplazable(hijos: hijos))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
      ]);
    }
    return Tarjeta(
      ampliada: xp,
      onTap: cel ? null : () => s.ampliar('list-$k'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cabecera, barraXp, cuerpo, if (cel && list.isNotEmpty) const SizedBox(height: 6)]),
    );
  }
}

class _Desplazable extends StatefulWidget {
  const _Desplazable({required this.hijos});
  final List<Widget> hijos;
  @override
  State<_Desplazable> createState() => _DesplazableState();
}

class _DesplazableState extends State<_Desplazable> {
  final _c = ScrollController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _c,
        child: ListView(controller: _c, shrinkWrap: true, padding: EdgeInsets.zero, children: widget.hijos),
      );
}

/// Columnas de la lista: Día | (Hora) | Descripción | (Categoría) | Monto.
class _Cols {
  static Widget fila({required bool xp, required bool cel, required Widget fecha, Widget? hora, required Widget desc, Widget? cat, required Widget monto}) {
    if (cel) {
      return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [SizedBox(width: 48, child: fecha), const SizedBox(width: 10), Expanded(child: desc), const SizedBox(width: 10), monto]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      SizedBox(width: xp ? 64 : 56, child: fecha),
      const SizedBox(width: 14),
      if (xp) ...[SizedBox(width: 54, child: hora), const SizedBox(width: 14)],
      Expanded(child: desc),
      const SizedBox(width: 14),
      if (xp) ...[SizedBox(width: 170, child: cat), const SizedBox(width: 14)],
      SizedBox(width: xp ? 124 : 116, child: Align(alignment: Alignment.centerRight, child: monto)),
    ]);
  }
}

class _EncabezadoTabla extends StatelessWidget {
  const _EncabezadoTabla({required this.k, required this.xp, required this.porMonto});
  final String k;
  final bool xp, porMonto;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Text t(String x) => Text(x.toUpperCase(), maxLines: 1, style: ts(10.5, w: w8, c: p.suave, ls: 1));
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.borde))),
      child: _Cols.fila(xp: xp, cel: false, fecha: t(porMonto ? 'Fecha' : 'Día'), hora: t('Hora'), desc: t('Descripción'), cat: t(k == 'g' ? 'Categoría' : 'Fuente'), monto: t('Monto')),
    );
  }
}

class _FranjaMes extends StatelessWidget {
  const _FranjaMes({required this.mes, required this.n, required this.total});
  final int mes, n;
  final double total;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cel = MediaQuery.sizeOf(context).width < 640;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: cel ? 16 : 24, vertical: 8),
      decoration: BoxDecoration(color: Color.lerp(p.oscuro ? const Color(0xFF131315) : Z.blanco, p.fuerte, 0.06), border: Border.symmetric(horizontal: BorderSide(color: p.borde))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(meses[mes - 1].toUpperCase(), style: ts(11.5, w: w8, c: p.fuerte, ls: 1.4)),
        const SizedBox(width: 10),
        Text('$n ${n == 1 ? 'mov.' : 'movs.'}', style: ts(11.5, w: w6, c: p.suave)),
        const Spacer(),
        Text(moneyC(total.roundToDouble(), 18), style: ts(13, w: w8, c: p.suave)),
      ]),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.s, required this.e, required this.primero, required this.xp, required this.separador});
  final Gastos s;
  final Mov e;
  final bool primero, xp, separador;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cel = MediaQuery.sizeOf(context).width < 640;
    final k = e['k'] as String;
    final c = s.catOf(k, e['c']);
    final d = e['d'] as String;
    final f = parseISO(d)!;
    final fecha = d == hoy() ? 'Hoy' : (s.month > 0 ? '${dias[diaSemana(f)].substring(0, 3)} ${f.day}' : '${f.day} ${meses[f.month - 1].substring(0, 3).toLowerCase()}');
    final t = (e['t'] ?? '') as String;
    final hr = e['hr'] as String?;
    final catW = Row(children: [
      Container(width: 9.6, height: 9.6, decoration: BoxDecoration(color: colorDe(c['color'] as String?), shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Flexible(child: Text((c['name'] as String).toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w7, c: p.suave, ls: 0.2))),
    ]);
    final descW = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      t.isNotEmpty ? DescVista(e, estilo: ts(14.5, w: w6, c: p.fuerte, h: 1.3)) : Text('Sin descripción', style: ts(14.5, w: w6, c: p.suave, st: FontStyle.italic)),
      // celular: debajo, la categoría / fuente (y la hora si tiene)
      if (cel) Padding(padding: const EdgeInsets.only(top: 3), child: Row(children: [if (hr != null) ...[Text(hr, style: ts(11, w: w7, c: p.suave)), Text('  ·  ', style: ts(11, c: p.suave))], Flexible(child: catW)])),
    ]);
    final monto = Gastos.monto(e);
    final montoTxt = moneyC(monto, 14);
    Widget montoW = Text(montoTxt, textAlign: TextAlign.right, style: ts(15, w: w8, c: k == 'g' ? p.fuerte : p.verde, h: 1.25, ls: -0.3));
    if (!cel && montoTxt != money(monto)) montoW = Tooltip(message: money(monto), child: montoW);
    return Pulsable(
      onTap: () => verMovimiento(context, s, e['id'] as String),
      // (en el celular sin carteles de ayuda: no se usan y cada uno suma trabajo por fila)
      tooltip: cel ? null : '${c['name']}${hr != null ? ' · $hr' : ''}',
      builder: (cx, h) => Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: BoxDecoration(color: h ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent, border: Border(top: BorderSide(color: separador ? p.borde : Colors.transparent))),
        child: Stack(children: [
          // borde de color a la izquierda = color de la categoría / fuente
          Positioned(left: 0, top: 5, bottom: 5, child: Container(width: 5, decoration: BoxDecoration(color: colorDe(c['color'] as String?), borderRadius: const BorderRadius.horizontal(right: Radius.circular(5))))),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: cel ? 16 : 24, vertical: 9),
            child: _Cols.fila(
              xp: xp,
              cel: cel,
              fecha: cel
                  ? Text(primero ? fecha : '', style: ts(12.5, w: w7, c: p.suave))
                  : Tooltip(message: '${dias[diaSemana(f)]} ${f.day} de ${meses[f.month - 1].toLowerCase()} de ${f.year}', child: Text(primero ? fecha : '', style: ts(12.5, w: w7, c: p.suave))),
              hora: Text(hr ?? '—', style: ts(12.5, w: w7, c: p.suave.withValues(alpha: hr == null ? .45 : 1))),
              desc: descW,
              cat: catW,
              monto: montoW,
            ),
          ),
        ]),
      ),
    );
  }
}

// =====================================================================================
//  CELULAR (pantallas de menos de 640 px) — diseño propio, no la PC achicada
// =====================================================================================
//  Arriba: el período ‹ Diciembre 2026 › y el buscador. Después _BalanceCel: UNA tarjeta con el
//  saldo grande y, debajo, ingresos y gastos (tocándolos se filtra la lista) y el gasto por día.
//  Abajo, una barra con dos pestañas:
//   · Movimientos: UNA lista con gastos e ingresos juntos, agrupada por día como un resumen del
//     banco («Hoy», «Ayer», «Viernes 5 de diciembre», con el neto del día), filtrable con
//     Todos / Gastos / Ingresos y ordenable por fecha o monto. Se arma de a un día por vez a
//     medida que aparece (rápida aunque sea «Todo el año»).
//   · Resumen: Gastos / Ingresos y el resumen completo (dona, totales, ranking, evolución).
//  El botón + abre: Nuevo gasto, Nuevo ingreso o Pegar de la IA.
// =====================================================================================

/// La tarjeta de arriba del celular: saldo + ingresos y gastos + gasto por día.
class _BalanceCel extends StatelessWidget {
  const _BalanceCel({required this.s});
  final Gastos s;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cur = s.inPeriod(s.year, s.month);
    final t = Gastos.totals(cur);
    final now = DateTime.now();
    // comparación con el mes anterior (mismos días si es el mes en curso)
    Totales? prevT;
    if (s.month > 0) {
      final py = s.month == 1 ? s.year - 1 : s.year, pm = s.month == 1 ? 12 : s.month - 1;
      var pl = s.inPeriod(py, pm);
      if (now.year == s.year && now.month == s.month) pl = pl.where((e) => int.parse((e['d'] as String).substring(8, 10)) <= now.day).toList();
      if (pl.isNotEmpty) prevT = Gastos.totals(pl);
    }
    Widget? delta(double c, double? prev, bool buenoSiBaja) {
      if (prev == null || prev == 0) return null;
      final pc = (c - prev) / prev * 100;
      if (!pc.isFinite) return null;
      final sube = pc >= 0, bueno = buenoSiBaja ? !sube : sube;
      final col = bueno ? p.verde : p.rojo400;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icono(sube ? IcG.up : IcG.down, size: 12, color: col),
        Text('${pctTxt(pc)}%', style: ts(11, w: w7, c: col)),
      ]);
    }

    String promedio;
    if (s.month > 0) {
      final esCur = now.year == s.year && now.month == s.month;
      final div = esCur ? now.day : DateTime(s.year, s.month + 1, 0).day;
      promedio = 'Gasto por día  ${money((t.g / div).roundToDouble())}';
    } else {
      final ms = {for (final e in cur.where((e) => e['k'] == 'g')) (e['d'] as String).substring(5, 7)}.length;
      promedio = 'Gasto por mes  ${money(ms > 0 ? (t.g / ms).roundToDouble() : 0)}';
    }
    final rate = t.i > 0 ? (t.saldo / t.i * 100).round() : null;
    final periodo = s.month > 0 ? meses[s.month - 1].toLowerCase() : '${s.year}';

    Widget mitad(String k, String etiqueta, double valor, Color color, Widget? d) {
      final on = s.filtroCel == k;
      return Expanded(
        child: CajaPulsable(
          // tocar Ingresos / Gastos filtra la lista (y otra vez, la deja con todos)
          onTap: () {
            s.verFiltroCel(on ? 'todos' : k);
            if (s.vistaCel != 'lista') s.verVistaCel('lista');
          },
          color: on ? color.withValues(alpha: p.oscuro ? 0.14 : 0.08) : (p.oscuro ? Z.b(0.03) : Z.z50),
          border: on ? color.withValues(alpha: 0.5) : p.bordeSuave,
          radius: 16,
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          // en un celular chico (mitad de menos de 150 de ancho) va sin el círculo: así entran
          // la palabra, el % y el monto sin cortarse
          child: LayoutBuilder(builder: (_, c) => Row(children: [
            if (c.maxWidth >= 150) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.18 : 0.12), shape: BoxShape.circle),
                child: Center(child: Icono(k == 'i' ? IcG.down : IcG.up, size: 15, color: color)),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(etiqueta, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w6, c: p.suave))),
                  if (d != null) ...[const SizedBox(width: 6), d],
                ]),
                const SizedBox(height: 2),
                Ajustado(moneyR(valor), estilo: ts(16.5, w: w8, c: color, ls: -0.3)),
              ]),
            ),
          ])),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.borde), boxShadow: _sombraTarjeta(p)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Saldo de $periodo', style: ts(13, w: w6, c: p.suave))),
          if (rate != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: (t.saldo >= 0 ? p.verde : p.rojo400).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
              child: Text(t.saldo >= 0 ? 'te quedó el $rate%' : 'gastaste más de lo que entró', style: ts(11, w: w7, c: t.saldo >= 0 ? p.verde : p.rojo400)),
            ),
        ]),
        const SizedBox(height: 4),
        Ajustado(money(t.saldo.roundToDouble(), true), estilo: ts(32, w: w8, c: t.saldo >= 0 ? p.fuerte : p.rojo400, h: 1.2, ls: -0.8)),
        const SizedBox(height: 14),
        Row(children: [
          mitad('i', 'Ingresos', t.i, p.verde, delta(t.i, prevT?.i, false)),
          const SizedBox(width: 10),
          mitad('g', 'Gastos', t.g, p.rojo400, delta(t.g, prevT?.g, true)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Icono(IcG.calendar, size: 14, color: p.suave),
          const SizedBox(width: 6),
          Text(promedio, maxLines: 1, style: ts(12.5, w: w6, c: p.suave)),
          const SizedBox(width: 8),
          Expanded(
            child: prevT == null
                ? const SizedBox()
                : Text(now.year == s.year && now.month == s.month ? 'vs mismos días del mes anterior' : 'vs mes anterior', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(10.5, c: p.tenue)),
          ),
        ]),
      ]),
    );
  }
}

/// Lista única de movimientos del celular, como sliver (un día por elemento: se arma a medida
/// que aparece).
class _MovimientosCel extends StatelessWidget {
  const _MovimientosCel({required this.s});
  final Gastos s;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final f = s.filtroCel;
    final porMonto = s.ordenCel == 'a';
    bool pasa(Mov e) {
      final k = e['k'] as String;
      if (f != 'todos' && k != f) return false;
      if (!s.matchesText(e)) return false;
      // filtro de categoría / fuente (tocando la dona en «Resumen»)
      if (s.catFilter != null || s.srcFilter != null) {
        return (k == 'g' && s.catFilter != null && e['c'] == s.catFilter) || (k == 'i' && s.srcFilter != null && e['c'] == s.srcFilter);
      }
      return true;
    }

    final list = s.inPeriod(s.year, s.month).where(pasa).toList();
    list.sort(porMonto
        ? (a, b) => Gastos.monto(b).compareTo(Gastos.monto(a))
        : (a, b) {
            var x = (b['d'] as String).compareTo(a['d'] as String);
            if (x != 0) return x;
            x = ((b['hr'] ?? '') as String).compareTo((a['hr'] ?? '') as String);
            return x != 0 ? x : (b['id'] as String).compareTo(a['id'] as String);
          });
    // grupos: por día (fecha) o uno solo (por monto)
    final grupos = <List<Mov>>[];
    for (final e in list) {
      if (!porMonto && grupos.isNotEmpty && grupos.last.first['d'] == e['d']) {
        grupos.last.add(e);
      } else if (porMonto && grupos.isNotEmpty) {
        grupos.last.add(e);
      } else {
        grupos.add([e]);
      }
    }
    final filtros = [
      if (s.catFilter != null) ('g', s.catFilter!),
      if (s.srcFilter != null) ('i', s.srcFilter!),
    ];
    final ti = Gastos.sum(list.where((e) => e['k'] == 'i')), tg = Gastos.sum(list.where((e) => e['k'] == 'g'));

    final cabecera = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (_, c) => Row(children: [
        Expanded(child: _Segmentos(opciones: const [('todos', 'Todos'), ('g', 'Gastos'), ('i', 'Ingresos')], valor: f, alCambiar: s.verFiltroCel, expandir: true)),
        const SizedBox(width: 8),
        // ordenar: por fecha (agrupado por día) o por monto
        CajaPulsable(
          onTap: () => s.ordenarCel(porMonto ? 'd' : 'a'),
          color: p.oscuro ? Z.b(0.05) : Z.n(0.04),
          border: p.borde,
          radius: 14,
          tooltip: porMonto ? 'Ordenado por monto' : 'Ordenado por fecha',
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icono(porMonto ? Ic.moneda : IcG.calendar, size: 16, color: p.fuerte),
            // (menos de 360 de ancho: solo el ícono, para que «Gastos» e «Ingresos» entren enteros)
            if (c.maxWidth >= 360) ...[
              const SizedBox(width: 6),
              Text(porMonto ? 'Monto' : 'Fecha', style: ts(13, w: w7, c: p.fuerte)),
            ],
          ]),
        ),
      ])),
      if (filtros.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, id) in filtros)
            _Pildora(texto: s.catOf(k, id)['name'] as String, color: s.catOf(k, id)['color'] as String?, onTap: () => s.filtrar(k, id)),
        ]),
      ],
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          list.isEmpty
              ? ''
              : '${list.length} ${list.length == 1 ? 'movimiento' : 'movimientos'}'
                  '${f != 'g' && ti > 0 ? '  ·  +${moneyR(ti)}' : ''}${f != 'i' && tg > 0 ? '  ·  −${moneyR(tg)}' : ''}',
          style: ts(12, w: w6, c: p.suave),
        ),
      ),
      const SizedBox(height: 8),
    ]);

    return SliverMainAxisGroup(slivers: [
      SliverToBoxAdapter(child: cabecera),
      if (list.isEmpty)
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
            child: Column(children: [
              Text(s.q.isNotEmpty || filtros.isNotEmpty ? 'Nada coincide con la búsqueda o el filtro.' : 'Todavía no hay movimientos en este período.', textAlign: TextAlign.center, style: ts(14, w: w6, c: p.suave)),
              const SizedBox(height: 4),
              Text('Tocá + para agregar uno.', style: ts(13, c: p.tenue)),
            ]),
          ),
        )
      else
        SliverList.builder(
          itemCount: grupos.length,
          itemBuilder: (c, i) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _DiaCel(s: s, movs: grupos[i], porMonto: porMonto)),
        ),
    ]);
  }
}

/// Un día de la lista del celular (o, ordenado por monto, toda la lista): tarjeta con el día y su
/// neto arriba, y los movimientos.
class _DiaCel extends StatelessWidget {
  const _DiaCel({required this.s, required this.movs, required this.porMonto});
  final Gastos s;
  final List<Mov> movs;
  final bool porMonto;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget? cab;
    if (!porMonto) {
      final d = movs.first['d'] as String;
      final f = parseISO(d)!;
      final ayer = iso(DateTime.now().subtract(const Duration(days: 1)));
      final nombre = d == hoy() ? 'Hoy' : d == ayer ? 'Ayer' : '${dias[diaSemana(f)]} ${f.day} de ${meses[f.month - 1].toLowerCase()}';
      final neto = Gastos.sum(movs.where((e) => e['k'] == 'i')) - Gastos.sum(movs.where((e) => e['k'] == 'g'));
      cab = Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Row(children: [
          Expanded(child: Text(nombre, style: ts(13, w: w7, c: p.fuerte))),
          Text(money(neto.roundToDouble(), true), style: ts(12.5, w: w7, c: neto >= 0 ? p.verde : p.suave)),
        ]),
      );
    }
    return Container(
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (cab != null) cab,
        for (var i = 0; i < movs.length; i++) _FilaCel(s: s, e: movs[i], conFecha: porMonto, separador: i > 0 || cab != null),
      ]),
    );
  }
}

/// Una fila del celular: franja de color, descripción, categoría · hora y monto con signo.
class _FilaCel extends StatelessWidget {
  const _FilaCel({required this.s, required this.e, required this.conFecha, required this.separador});
  final Gastos s;
  final Mov e;
  final bool conFecha, separador;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final k = e['k'] as String;
    final c = s.catOf(k, e['c']);
    final color = colorDe(c['color'] as String?);
    final t = (e['t'] ?? '') as String;
    final hr = e['hr'] as String?;
    final f = parseISO(e['d'] as String)!;
    final sub = [
      if (conFecha) '${f.day} ${meses[f.month - 1].substring(0, 3).toLowerCase()}',
      if (hr != null) hr,
    ];
    return Pulsable(
      onTap: () => verMovimiento(context, s, e['id'] as String),
      builder: (cx, h) => Container(
        decoration: BoxDecoration(color: h ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent, border: Border(top: BorderSide(color: separador ? p.bordeSuave : Colors.transparent))),
        padding: const EdgeInsets.fromLTRB(12, 11, 16, 11),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          // ícono redondo con el color de la categoría y la flecha (entra / sale)
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.2 : 0.14), shape: BoxShape.circle),
            child: Center(child: Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              t.isNotEmpty ? DescVista(e, estilo: ts(14.5, w: w6, c: p.fuerte, h: 1.3), maxLineas: 2) : Text('Sin descripción', style: ts(14.5, w: w6, c: p.suave, st: FontStyle.italic)),
              const SizedBox(height: 3),
              Row(children: [
                Flexible(child: Text((c['name'] as String).toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(10.5, w: w7, c: p.suave, ls: 0.3))),
                if (sub.isNotEmpty) Text('  ·  ${sub.join(' · ')}', style: ts(11, w: w6, c: p.suave)),
              ]),
            ]),
          ),
          const SizedBox(width: 10),
          Text('${k == 'g' ? '−' : '+'}${moneyC(Gastos.monto(e), 13)}', style: ts(15, w: w8, c: k == 'g' ? p.fuerte : p.verde, ls: -0.3)),
        ]),
      ),
    );
  }
}

/// Barra de abajo del celular: Movimientos / Resumen.
class _BarraCel extends StatelessWidget {
  const _BarraCel({required this.s});
  final Gastos s;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget item(String v, List<String> icono, String texto) {
      final on = s.vistaCel == v;
      return Expanded(
        child: Pulsable(
          onTap: () => s.verVistaCel(v),
          builder: (c, h) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                decoration: BoxDecoration(color: on ? (p.oscuro ? Z.b(0.12) : Z.z200) : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                child: Icono(icono, size: 21, color: on ? p.fuerte : p.suave),
              ),
              const SizedBox(height: 3),
              Text(texto, style: ts(12, w: on ? w7 : w6, c: on ? p.fuerte : p.suave)),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF0C0C0E) : Z.blanco, border: Border(top: BorderSide(color: p.borde))),
      child: Row(children: [item('lista', IcG.lista, 'Movimientos'), item('resumen', IcG.tag, 'Resumen')]),
    );
  }
}

/// El + del celular: elegir qué agregar.
Future<void> _menuAgregarCel(BuildContext context, Gastos s) async {
  final p = Pal.de(context);
  final r = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (c) {
      Widget op(String v, List<String> icono, Color color, String titulo, String sub) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CajaPulsable(
              onTap: () => Navigator.of(c).pop(v),
              color: p.oscuro ? Z.b(0.04) : Z.z50,
              border: p.bordeSuave,
              radius: 16,
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.18 : 0.12), borderRadius: BorderRadius.circular(12)), child: Center(child: Icono(icono, size: 21, color: color))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo, style: ts(15, w: w7, c: p.fuerte)),
                    Text(sub, style: ts(12.5, c: p.suave)),
                  ]),
                ),
              ]),
            ),
          );
      return Container(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 14 + MediaQuery.paddingOf(c).bottom),
        decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF18181B) : Z.blanco, borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: p.borde))),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.tenue.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(99)))),
          const SizedBox(height: 16),
          op('g', IcG.up, p.rojo400, 'Nuevo gasto', 'Plata que salió'),
          op('i', IcG.down, p.verde, 'Nuevo ingreso', 'Plata que entró'),
          op('ia', Ic.chispas, p.violeta, 'Pegar de la IA', 'Cargar lo que le dictaste a la IA'),
        ]),
      );
    },
  );
  if (!context.mounted || r == null) return;
  if (r == 'ia') {
    await abrirPegarIA(context, s);
  } else {
    await abrirMovimiento(context, s, kind: r);
  }
}
