// =====================================================================================
//  LA PANTALLA PRINCIPAL
// =====================================================================================
//  PC (ventana ancha), como las otras apps JB:
//    ┌ ☰  [logo] Calendario JB · JAVIER BOCCANERA • DICIEMBRE 2026 • Todo guardado  ☀/🌙  + Nuevo ┐
//    ├ hoy resumido ─┬──────── el mes grande ────────┬─ el día elegido ─┤
//    │ lo que viene  │ Diciembre 2026     ‹ Hoy ›    │ Viernes 18       │
//    │               │ (¿Qué pasó? si hay)           │ lo de ese día    │
//    │               │ grilla con chips de colores   │ + agregar        │
//    └───────────────┴───────────────────────────────┴──────────────────┘
//    ☰ (o el logo, o ARRASTRAR desde el borde izquierdo) abre el panel «Gestión y Datos»
//    (lib/ui/panel.dart): contactos, lugares, hechos, papelera, sincronización, respaldo,
//    ajustes y apariencia. Con menos de 1250 px de ancho la columna de la izquierda se esconde.
//    Atajos: Ctrl+N nuevo · Re Pág / Av Pág mes anterior / siguiente · Inicio = hoy.
//    Doble clic en un día = nuevo evento ese día.
//  CELULAR: ☰ arriba (el mismo panel), pestañas abajo (Calendario · Agenda del mes: todo lo del
//  mes en lista, con filtro; la misma que la columna izquierda de la PC, lib/ui/lista_mes.dart)
//  y el botón «+».
//    Calendario: el mes compacto (deslizar para cambiar de mes) y abajo lo del día elegido.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import '../datos/recordatorios.dart';
import '../datos/red.dart';
import '../datos/sistema.dart';
import 'estilo.dart';
import 'buscar.dart';
import 'evento.dart';
import 'lista.dart';
import 'lista_mes.dart';
import 'mes.dart';
import 'panel.dart';
import 'revisar.dart';

class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.agenda, this.sincro, this.recordatorios, this.sistema, this.ahora});
  final Sistema? sistema;
  final Agenda agenda;
  final Sincronizador? sincro;
  final Recordatorios? recordatorios;
  final DateTime? ahora;
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  late DateTime _mes, _elegido;
  int _pestania = 0;
  /// El panel «Gestión y Datos» abierto, y cuánto se arrastró (para abrirlo / cerrarlo deslizando).
  bool _panel = false;
  double _arrastre = 0;
  Timer? _tMinuto;
  /// +1 / -1: hacia dónde se movió el mes (para la animación).
  int _sentido = 1;

  Agenda get a => widget.agenda;
  DateTime get _ahora => widget.ahora ?? DateTime.now();
  DateTime get _hoy => DateTime(_ahora.year, _ahora.month, _ahora.day);

  @override
  void initState() {
    super.initState();
    _elegido = _hoy;
    _mes = DateTime(_hoy.year, _hoy.month);
    widget.sincro?.addListener(_c);
    // cada minuto: lo personal que ya pasó se borra solo y se actualiza «¿Qué pasó?»
    _tMinuto = Timer.periodic(const Duration(minutes: 1), (_) {
      a.limpiarPasados();
      _c();
    });
    // tocaron el widget del celular: ir a ese día (y agendar, si fue el +)
    widget.sistema?.pedido.addListener(_pedidoWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _pedidoWidget());
    // (si el archivo de datos estaba dañado y se abrió una copia, se avisa una vez)
    final av = a.avisoInicio;
    if (av != null) {
      a.avisoInicio = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showDialog<void>(context: context, builder: (c) => AlertDialog(title: const Text('Ojo con los datos'), content: Text(av), actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))]));
      });
    }
  }

  @override
  void dispose() {
    widget.sincro?.removeListener(_c);
    widget.sistema?.pedido.removeListener(_pedidoWidget);
    _tMinuto?.cancel();
    super.dispose();
  }

  void _pedidoWidget() {
    final s = widget.sistema;
    final p = s?.pedido.value;
    if (p == null || !mounted) return;
    s!.pedido.value = null;
    // (cerrar lo que hubiera abierto encima: ventanas, formularios)
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (p.dia != null) _elegir(p.dia!);
    if (_pestania != 0 || _panel) {
      setState(() {
        _pestania = 0;
        _panel = false;
      });
    }
    if (p.nuevo) _nuevo(p.dia);
  }

  void _c() => mounted ? setState(() {}) : null;

  void _moverMes(int n) => setState(() {
        _sentido = n.sign;
        _mes = DateTime(_mes.year, _mes.month + n);
        // (el día elegido acompaña: mismo número de día o el último del mes)
        final ultimo = DateTime(_mes.year, _mes.month + 1, 0).day;
        _elegido = DateTime(_mes.year, _mes.month, _elegido.day.clamp(1, ultimo));
      });

  void _irAHoy() => setState(() {
        _sentido = _hoy.isBefore(_mes) ? -1 : 1;
        _elegido = _hoy;
        _mes = DateTime(_hoy.year, _hoy.month);
      });

  void _elegir(DateTime d) => setState(() {
        _elegido = d;
        if (d.month != _mes.month || d.year != _mes.year) {
          _sentido = d.isBefore(_mes) ? -1 : 1;
          _mes = DateTime(d.year, d.month);
        }
      });

  Future<void> _nuevo([DateTime? dia, TipoEvento? tipo]) async {
    final e = await editarEvento(context, a, dia: dia ?? (_elegido.isBefore(_hoy) ? _hoy : _elegido), tipo: tipo);
    if (e != null) _elegir(e.dia);
  }

  void _ver(Ocurrencia o) => verEvento(context, a, o, ahora: widget.ahora);

  void _abrirPanel() => setState(() => _panel = true);
  void _cerrarPanel() {
    if (_panel) setState(() => _panel = false);
  }

  /// Buscar en todo (lib/ui/buscar.dart). El tema ya no está acá: vive en Gestión y Datos →
  /// Apariencia (Javier lo pidió así).
  void _buscar() => abrirBusqueda(context, a, ahora: widget.ahora);

  /// La caja «Buscar en todo» del encabezado de la PC (al tocarla abre la búsqueda, Ctrl+K).
  Widget _cajaBuscar(Pal p) => Tooltip(
        message: 'Buscar en todo (Ctrl+K)',
        child: Tocable(
          onTap: _buscar,
          radio: 12,
          color: p.hundido,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: SizedBox(
            width: 230,
            child: Row(children: [
              Icon(Icons.search_rounded, size: 19, color: p.tenue),
              const SizedBox(width: 10),
              Expanded(child: Text('Buscar en todo…', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, c: p.tenue))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(border: Border.all(color: p.bordeFuerte), borderRadius: BorderRadius.circular(6)),
                child: Text('Ctrl K', style: ts(10.5, w: FontWeight.w700, c: p.apagado)),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final celular = forzarCelular ?? MediaQuery.sizeOf(context).width < 760;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): _nuevo,
          // (Ctrl+K como en Serie JB y las otras apps JB; Ctrl+F también, por costumbre)
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): _buscar,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _buscar,
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _moverMes(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _moverMes(1),
          const SingleActivator(LogicalKeyboardKey.home): _irAHoy,
          const SingleActivator(LogicalKeyboardKey.escape): _cerrarPanel,
        },
        child: Focus(
          autofocus: true,
          child: Stack(children: [
            celular ? _celular(context) : _pc(context),
            // ARRASTRAR DESDE EL BORDE IZQUIERDO (mouse o dedo) abre «Gestión y Datos»: una franja
            // invisible pegada al borde, solo con el panel cerrado.
            if (!_panel)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: celular ? 20 : 14,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (_) => _arrastre = 0,
                    onHorizontalDragUpdate: (d) {
                      _arrastre += d.delta.dx;
                      if (_arrastre > 40 && !_panel) _abrirPanel();
                    },
                  ),
                ),
              ),
            // el panel; arrastrándolo hacia la izquierda se cierra
            GestureDetector(
              behavior: HitTestBehavior.deferToChild,
              onHorizontalDragStart: _panel ? (_) => _arrastre = 0 : null,
              onHorizontalDragUpdate: _panel
                  ? (d) {
                      _arrastre += d.delta.dx;
                      if (_arrastre < -60 && _panel) _cerrarPanel();
                    }
                  : null,
              child: PanelLateral(abierto: _panel, agenda: a, sincro: widget.sincro, sistema: widget.sistema, recordatorios: widget.recordatorios, ahora: widget.ahora, alCerrar: _cerrarPanel),
            ),
          ]),
        ),
      ),
    );
  }

  // =====================================================================================
  //  PC
  // =====================================================================================

  Widget _pc(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final conLateral = ancho >= 1250;
    final revisar = a.paraRevisar(ahora: _ahora);
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _encabezado(p),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (conLateral) SizedBox(width: 290, child: _lateral(p)),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(conLateral ? 8 : 24, 18, 20, 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    CabeceraMes(mes: _mes, onAnterior: () => _moverMes(-1), onSiguiente: () => _moverMes(1), onHoy: _irAHoy),
                    if (revisar.isNotEmpty) ...[const SizedBox(height: 14), _bannerRevisar(p, revisar.length)],
                    const SizedBox(height: 16),
                    Expanded(child: _animarMes(GrillaMes(agenda: a, mes: _mes, elegido: _elegido, hoy: _hoy, ahora: _ahora, onElegir: _elegir, onDobleClic: (d) => _nuevo(d)))),
                    const SizedBox(height: 10),
                    _leyenda(p),
                  ]),
                ),
              ),
              Container(
                width: ancho >= 1500 ? 380 : 340,
                decoration: BoxDecoration(color: p.tarjeta, border: Border(left: BorderSide(color: p.borde))),
                child: _panelDia(p),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  /// El encabezado de las apps JB: ☰, el logo en su cuadro oscuro, el nombre con el mes y el
  /// guardado, y a la derecha el tema y «Nuevo».
  Widget _encabezado(Pal p) {
    final guardado = a.sucio ? 'Guardando…' : 'Todo se guarda solo';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      decoration: BoxDecoration(color: (p.oscuro ? const Color(0xFF09090A) : const Color(0xFFF6F6F7)).withValues(alpha: 0.95), border: Border(bottom: BorderSide(color: p.borde))),
      child: Row(children: [
        Tooltip(message: 'Menú (Gestión y Datos)', child: Tocable(onTap: _abrirPanel, radio: 10, borde: false, padding: const EdgeInsets.all(8), child: Icon(Icons.menu_rounded, size: 26, color: p.fuerte))),
        const SizedBox(width: 10),
        Expanded(
          child: Tocable(
            onTap: _abrirPanel,
            radio: 14,
            borde: false,
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 3))]),
                child: const Logo(size: 44),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  TituloApp(tam: 20, p: p),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'JAVIER BOCCANERA  •  ', style: ts(11, w: FontWeight.w500, c: p.suave, ls: 0.4)),
                      TextSpan(text: '${meses[_hoy.month - 1]} ${_hoy.year}'.toUpperCase(), style: ts(11, w: FontWeight.w700, c: p.azul, ls: 0.8)),
                      TextSpan(text: '  •  $guardado', style: ts(11, w: FontWeight.w600, c: a.sucio ? const Color(0xFFF59E0B) : p.suave)),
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
        _cajaBuscar(p),
        const SizedBox(width: 10),
        Boton('Nuevo', icono: Icons.add_rounded, onTap: _nuevo),
      ]),
    );
  }

  Widget _animarMes(Widget hijo) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Ritmo.entra,
        switchOutCurve: Ritmo.sale,
        transitionBuilder: (child, an) {
          final entra = child.key == ValueKey('${_mes.year}-${_mes.month}');
          final dx = (entra ? 0.04 : -0.04) * _sentido;
          return FadeTransition(opacity: an, child: SlideTransition(position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(an), child: child));
        },
        layoutBuilder: (cur, prev) => Stack(children: [...prev, ?cur]),
        child: KeyedSubtree(key: ValueKey('${_mes.year}-${_mes.month}'), child: hijo),
      );

  Widget _lateral(Pal p) {
    final hoy = a.delDia(_hoy);
    final eventosHoy = hoy.where((o) => o.evento != null).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ── hoy ──
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)]),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mayus(dias[_hoy.weekday - 1]), style: ts(13, w: FontWeight.w600, c: Colors.white70)),
              Text('${_hoy.day}', style: ts(40, w: FontWeight.w800, c: Colors.white, h: 1.05, ls: -1)),
              Text(mayus(meses[_hoy.month - 1]), style: ts(13, w: FontWeight.w600, c: Colors.white70)),
            ]),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(eventosHoy == 0 ? 'Día libre' : (eventosHoy == 1 ? '1 cosa hoy' : '$eventosHoy cosas hoy'), style: ts(15, w: FontWeight.w800, c: Colors.white)),
                for (final o in hoy.take(3))
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${o.evento != null && !o.evento!.todoElDia ? '${o.evento!.horaInicio} ' : ''}${o.titulo}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: Colors.white.withValues(alpha: 0.88))),
                  ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        // ── la agenda del mes (la misma que la pestaña del celular: lib/ui/lista_mes.dart) ──
        Expanded(
          child: ListaMes(agenda: a, mes: _mes, ahora: _ahora, onTap: _ver, compacta: true, onMes: (m) => _moverMes((m.year - _mes.year) * 12 + m.month - _mes.month)),
        ),
      ]),
    );
  }

  Widget _bannerRevisar(Pal p, int n) => Tocable(
        onTap: () => abrirRevisar(context, a, ahora: widget.ahora),
        color: p.ambarFondo,
        radio: 14,
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: p.ambar.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(Icons.help_rounded, size: 19, color: p.ambar),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n == 1 ? '¿Qué pasó con un trabajo?' : '¿Qué pasó con $n trabajos?', style: ts(14, w: FontWeight.w800, c: p.fuerte)),
              Text('Ya pasó la hora. Contame cómo salió (¿cobraste?) y lo saco del calendario.', maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.suave)),
            ]),
          ),
          Text('Contestar', style: ts(13.5, w: FontWeight.w800, c: p.ambar)),
          Icon(Icons.chevron_right_rounded, color: p.ambar),
        ]),
      );

  Widget _leyenda(Pal p) => Wrap(spacing: 16, runSpacing: 6, children: [
        for (final t in TipoEvento.values) _punto(p, colorTipo(t), t.nombre),
        _punto(p, const Color(0xFFEF4444), 'Feriado'),
        if (a.verEspeciales) _punto(p, const Color(0xFF14B8A6), 'Fecha especial'),
      ]);

  Widget _punto(Pal p, Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: ts(12, c: p.tenue)),
      ]);

  Widget _panelDia(Pal p) {
    final cosas = a.delDia(_elegido);
    final esHoy = mismoDia(_elegido, _hoy);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 10),
        child: AnimatedSwitcher(
          duration: Ritmo.toque,
          child: Column(key: ValueKey(_elegido), crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(esHoy ? 'HOY' : cuandoEs(_elegido, _ahora).toUpperCase(), style: ts(11.5, w: FontWeight.w800, c: p.azul, ls: 1)),
            const SizedBox(height: 2),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${_elegido.day}', style: ts(46, w: FontWeight.w800, c: p.fuerte, h: 1, ls: -1.5)),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(mayus(dias[_elegido.weekday - 1]), style: ts(16, w: FontWeight.w700, c: p.fuerte)),
                    Text('${meses[_elegido.month - 1]} ${_elegido.year}', style: ts(13, c: p.tenue)),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 16), children: [
          if (cosas.isEmpty) Vacio(_elegido.isBefore(_hoy) ? 'Nada anotado' : 'Día libre — doble clic en el calendario para agendar'),
          for (final o in cosas) FilaOcurrencia(o: o, ahora: _ahora, onTap: o.evento == null ? null : () => _ver(o)),
        ]),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('AGREGAR A ESTE DÍA', style: ts(11, w: FontWeight.w800, c: p.tenue, ls: 0.8)),
          const SizedBox(height: 8),
          Row(children: [
            for (final t in _rapidos) ...[
              Expanded(child: _agregarTipo(p, t)),
              if (t != _rapidos.last) const SizedBox(width: 6),
            ],
          ]),
        ]),
      ),
    ]);
  }

  static const _rapidos = [TipoEvento.trabajo, TipoEvento.personal, TipoEvento.recordatorio, TipoEvento.cumple];

  Widget _agregarTipo(Pal p, TipoEvento t) {
    final c = colorTipo(t);
    return Tooltip(
      message: t.nombre,
      child: Tocable(
        onTap: () => _nuevo(_elegido, t),
        radio: 12,
        color: c.withValues(alpha: p.oscuro ? 0.16 : 0.08),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Icon(iconoTipo(t), size: 19, color: c),
          const SizedBox(height: 3),
          Text(t == TipoEvento.recordatorio ? 'Recordar' : t.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: FontWeight.w700, c: c)),
        ]),
      ),
    );
  }

  // =====================================================================================
  //  CELULAR
  // =====================================================================================

  Widget _celular(BuildContext context) {
    final p = Pal.de(context);
    final revisar = a.paraRevisar(ahora: _ahora);
    final cuerpo = _pestania == 0
        ? _calendarioCelular(p, revisar.length)
        : ListaMes(
            agenda: a,
            mes: _mes,
            ahora: _ahora,
            onTap: _ver,
            onMes: (m) => _moverMes((m.year - _mes.year) * 12 + m.month - _mes.month),
            arriba: revisar.isEmpty ? null : Padding(padding: const EdgeInsets.only(bottom: 12), child: _bannerRevisar(p, revisar.length)),
          );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.fondo,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        leading: IconButton(tooltip: 'Menú', onPressed: _abrirPanel, icon: Icon(Icons.menu_rounded, color: p.fuerte)),
        title: Row(children: [
          const Logo(size: 30),
          const SizedBox(width: 10),
          Flexible(child: TituloApp(tam: 20, p: p)),
        ]),
        actions: [
          IconButton(tooltip: 'Buscar en todo', onPressed: _buscar, icon: Icon(Icons.search_rounded, color: p.fuerte)),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(top: false, child: AnimatedSwitcher(duration: Ritmo.toque, child: KeyedSubtree(key: ValueKey(_pestania), child: cuerpo))),
      floatingActionButton: FloatingActionButton(
        onPressed: _nuevo,
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        tooltip: 'Nuevo',
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _pestania,
        onDestinationSelected: (i) => setState(() => _pestania = i),
        backgroundColor: p.tarjeta,
        indicatorColor: p.azulFondo,
        height: 66,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month_rounded), label: 'Calendario'),
          NavigationDestination(
            icon: Badge(isLabelVisible: revisar.isNotEmpty, label: Text('${revisar.length}'), child: const Icon(Icons.view_agenda_outlined)),
            selectedIcon: const Icon(Icons.view_agenda_rounded),
            label: 'Agenda del mes',
          ),
        ],
      ),
    );
  }

  Widget _calendarioCelular(Pal p, int nRevisar) {
    final cosas = a.delDia(_elegido);
    final semanas = diasDeGrilla(_mes.year, _mes.month, domingo: a.semanaDomingo)[35].month != _mes.month ? 5 : 6;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 100), children: [
      if (nRevisar > 0) ...[_bannerRevisar(p, nRevisar), const SizedBox(height: 12)],
      Container(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
        decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.borde), boxShadow: [BoxShadow(color: p.sombra, blurRadius: 14, offset: const Offset(0, 4))]),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 10),
            child: CabeceraMes(mes: _mes, grande: false, onAnterior: () => _moverMes(-1), onSiguiente: () => _moverMes(1), onHoy: _irAHoy),
          ),
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 200) _moverMes(v < 0 ? 1 : -1);
            },
            child: SizedBox(height: 22.0 + semanas * 46, child: _animarMes(GrillaMes(agenda: a, mes: _mes, elegido: _elegido, hoy: _hoy, onElegir: _elegir, compacta: true))),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(mismoDia(_elegido, _hoy) ? 'Hoy' : cuandoEs(_elegido, _ahora), style: ts(18, w: FontWeight.w800, c: p.fuerte, ls: -0.3)),
          const SizedBox(width: 8),
          Expanded(child: Text(fechaLarga(_elegido), style: ts(13, c: p.tenue))),
        ]),
      ),
      if (cosas.isEmpty) Vacio(_elegido.isBefore(_hoy) ? 'Nada anotado' : 'Día libre — tocá + para agendar'),
      for (final o in cosas) FilaOcurrencia(o: o, ahora: _ahora, onTap: o.evento == null ? null : () => _ver(o)),
    ]);
  }
}
