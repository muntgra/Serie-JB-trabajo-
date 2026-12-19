// =====================================================================================
//  «AGENDA DEL MES» — la misma en el celular (2.ª pestaña) y en la PC (columna de la izquierda)
// =====================================================================================
//  Todo lo del mes en forma de agenda, día por día: lo que ya pasó queda en gris con un ✓ (no se
//  esconde: es la «visión general» del mes) y lo de hoy en adelante normal. Arriba, FIJO:
//    · celular: el mes con ‹ › y «Hoy» (el mismo mes que la pestaña Calendario); en la PC el mes
//      lo cambia la grilla de al lado (es el mismo);
//    · UN botón de filtro («Todo ▾» → Trabajos, Citas y personal, Recordatorios, Cumpleaños y
//      fechas, Feriados, cada uno con cuántos hay) y al lado el resumen en una línea («4 trabajos
//      por hacer · $515.000 · 1 cumple · 2 ya pasaron»).
//  La lista arranca en HOY (lo anterior queda más arriba, en gris).
//  Reemplaza a «Lo que viene / próximos días» en los dos (Javier: «tendría que mostrarte todo lo
//  del mes», y que la PC y el celular digan lo mismo).
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import 'estilo.dart';
import 'lista.dart';
import 'mes.dart';

/// Los filtros de «El mes».
enum FiltroMes {
  todo('Todo', Icons.apps_rounded),
  trabajo('Trabajos', Icons.handyman_rounded),
  personal('Citas y personal', Icons.person_rounded),
  recordatorio('Recordatorios', Icons.notifications_rounded),
  fechas('Cumpleaños y fechas', Icons.cake_rounded),
  feriados('Feriados', Icons.flag_rounded);

  const FiltroMes(this.nombre, this.icono);
  final String nombre;
  final IconData icono;

  bool deja(Ocurrencia o) {
    final e = o.evento;
    return switch (this) {
      FiltroMes.todo => true,
      FiltroMes.feriados => e == null,
      FiltroMes.trabajo => e?.tipo == TipoEvento.trabajo,
      FiltroMes.personal => e?.tipo == TipoEvento.personal,
      FiltroMes.recordatorio => e?.tipo == TipoEvento.recordatorio,
      FiltroMes.fechas => e != null && (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha),
    };
  }
}

class ListaMes extends StatefulWidget {
  const ListaMes({super.key, required this.agenda, required this.mes, required this.onMes, required this.onTap, this.ahora, this.arriba, this.compacta = false});
  /// PC: la columna de la izquierda (sin cambiar de mes ni el resumen grande).
  final bool compacta;
  final Agenda agenda;
  final DateTime mes;
  final void Function(DateTime mes) onMes;
  final void Function(Ocurrencia o) onTap;
  final DateTime? ahora;
  /// Lo que va antes de todo (el cartel de «¿Qué pasó?»).
  final Widget? arriba;
  @override
  State<ListaMes> createState() => _ListaMesState();
}

class _ListaMesState extends State<ListaMes> {
  FiltroMes _filtro = FiltroMes.todo;
  final _deHoy = GlobalKey();
  bool _yaFue = false;

  DateTime get _ahora => widget.ahora ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _irAHoyDespues();
  }

  @override
  void didUpdateWidget(ListaMes vieja) {
    super.didUpdateWidget(vieja);
    if (vieja.mes != widget.mes) {
      _yaFue = false;
      _irAHoyDespues();
    }
  }

  /// En el mes de hoy, la lista arranca en hoy (lo que pasó queda arriba).
  void _irAHoyDespues() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_yaFue || !mounted) return;
      _yaFue = true;
      final c = _deHoy.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: 0.0, duration: Duration.zero);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final a = widget.agenda;
    final m = widget.mes;
    final h = _ahora;
    final hoy = DateTime(h.year, h.month, h.day);
    final ultimo = DateTime(m.year, m.month + 1, 0).day;
    // todo lo del mes, día por día
    final porDia = <DateTime, List<Ocurrencia>>{};
    for (var d = 1; d <= ultimo; d++) {
      final dia = DateTime(m.year, m.month, d);
      final l = a.delDia(dia);
      if (l.isNotEmpty) porDia[dia] = l;
    }
    final todas = porDia.values.expand((x) => x).toList();
    int cuantos(FiltroMes f) => todas.where(f.deja).length;
    // resumen
    final trabajos = todas.where((o) => o.evento?.tipo == TipoEvento.trabajo).toList();
    final porHacer = trabajos.where((o) => !Agenda.yaPaso(o, h)).toList();
    final pasaron = todas.where((o) => o.evento != null && Agenda.yaPaso(o, h)).length;
    final aCobrar = porHacer.fold<int>(0, (s, o) => s + o.evento!.importe);
    final cumples = todas.where((o) => o.evento?.tipo == TipoEvento.cumple).length;

    final hijos = <Widget>[];
    var marcoHoy = false;
    for (final e in porDia.entries) {
      final l = e.value.where(_filtro.deja).toList();
      if (l.isEmpty) continue;
      final dia = e.key;
      final esHoy = dia == hoy;
      final paso = dia.isBefore(hoy);
      // (la «ancla» de hoy: el primer día de hoy en adelante)
      final ancla = !marcoHoy && !paso;
      if (ancla) marcoHoy = true;
      hijos.add(Padding(
        key: ancla ? _deHoy : null,
        padding: EdgeInsets.only(top: hijos.isEmpty ? 4 : 14, bottom: 4, left: 2),
        child: Row(children: [
          if (paso) ...[Icon(Icons.check_circle_rounded, size: 15, color: p.apagado), const SizedBox(width: 6)],
          Text(mayus('${dias[dia.weekday - 1]} ${dia.day}'), style: ts(13.5, w: FontWeight.w800, c: paso ? p.apagado : (esHoy ? p.azul : p.fuerte))),
          if (esHoy) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: p.azul, borderRadius: BorderRadius.circular(8)),
              child: Text('HOY', style: ts(10.5, w: FontWeight.w800, c: Colors.white, ls: 0.6)),
            ),
          ] else if (dia == hoy.add(const Duration(days: 1))) ...[
            const SizedBox(width: 8),
            Text('Mañana', style: ts(12, w: FontWeight.w700, c: p.tenue)),
          ],
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: p.borde)),
        ]),
      ));
      for (final o in l) {
        hijos.add(Opacity(
          opacity: paso && o.evento == null ? 0.55 : 1,
          child: FilaOcurrencia(o: o, ahora: h, onTap: o.evento == null ? null : () => widget.onTap(o)),
        ));
      }
    }

    // ── el resumen, en una línea: «4 trabajos por hacer · $515.000 · 1 cumple» ──
    final resumen = [
      if (porHacer.isNotEmpty) '${porHacer.length} ${porHacer.length == 1 ? 'trabajo' : 'trabajos'} por hacer',
      if (aCobrar > 0) plata(aCobrar),
      if (cumples > 0) cumples == 1 ? '1 cumple' : '$cumples cumples',
      if (pasaron > 0) pasaron == 1 ? '1 ya pasó' : '$pasaron ya pasaron',
    ];

    // ── el filtro: UN botón «Todo ▾» que abre la lista de filtros (con cuántos hay de cada uno) ──
    final filtro = PopupMenuButton<FiltroMes>(
      tooltip: 'Qué mostrar',
      initialValue: _filtro,
      onSelected: (f) => setState(() => _filtro = f),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: p.tarjeta,
      itemBuilder: (_) => [
        for (final f in FiltroMes.values)
          PopupMenuItem(
            value: f,
            child: Row(children: [
              Icon(f.icono, size: 18, color: f == _filtro ? p.azul : p.tenue),
              const SizedBox(width: 12),
              Expanded(child: Text(f.nombre, style: ts(14, w: f == _filtro ? FontWeight.w800 : FontWeight.w600, c: f == _filtro ? p.azul : p.fuerte))),
              const SizedBox(width: 12),
              Text('${cuantos(f)}', style: ts(13, w: FontWeight.w700, c: p.apagado)),
            ]),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
        decoration: BoxDecoration(
          color: _filtro == FiltroMes.todo ? p.tarjeta : p.azulFondo,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: _filtro == FiltroMes.todo ? p.bordeFuerte : p.azul.withValues(alpha: 0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_filtro.icono, size: 16, color: _filtro == FiltroMes.todo ? p.tenue : p.azul),
          const SizedBox(width: 6),
          Text(_filtro.nombre, style: ts(13, w: FontWeight.w700, c: _filtro == FiltroMes.todo ? p.suave : p.azul)),
          const SizedBox(width: 2),
          Icon(Icons.expand_more_rounded, size: 18, color: p.tenue),
        ]),
      ),
    );
    final barra = Row(children: [
      filtro,
      const SizedBox(width: 10),
      Expanded(child: Text(resumen.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: ts(12, w: FontWeight.w600, c: p.tenue, h: 1.3))),
    ]);

    final lista = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (hijos.isEmpty)
        Vacio(_filtro == FiltroMes.todo ? 'Nada en ${meses[m.month - 1]}' : 'Ningún «${_filtro.nombre.toLowerCase()}» en ${meses[m.month - 1]}')
      else
        ...hijos,
    ]);

    // PC (la columna de la izquierda): el título, el filtro y la lista, sin cambiar de mes (eso lo
    // hace la grilla de al lado, que muestra el mismo mes)
    if (widget.compacta) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(children: [
            Expanded(child: Text('AGENDA DE ${meses[m.month - 1].toUpperCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: FontWeight.w800, c: p.tenue, ls: 0.8))),
            filtro,
          ]),
        ),
        if (resumen.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text(resumen.join(' · '), style: ts(11.5, w: FontWeight.w600, c: p.tenue, h: 1.3))),
        Container(height: 1, color: p.borde),
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.only(top: 4, bottom: 24), child: lista)),
      ]);
    }

    // CELULAR: arriba FIJO (el mes y la barra del filtro) y abajo la lista, que arranca en hoy.
    // (un SingleChildScrollView y no un ListView: un mes entra entero, y así «hoy» siempre existe
    //  para poder arrancar ahí)
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ?widget.arriba,
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: CabeceraMes(
              mes: m,
              grande: false,
              onAnterior: () => widget.onMes(DateTime(m.year, m.month - 1)),
              onSiguiente: () => widget.onMes(DateTime(m.year, m.month + 1)),
              onHoy: () => widget.onMes(DateTime(hoy.year, hoy.month)),
            ),
          ),
          const SizedBox(height: 8),
          barra,
        ]),
      ),
      Container(height: 1, color: p.borde),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
          child: lista,
        ),
      ),
    ]);
  }
}
