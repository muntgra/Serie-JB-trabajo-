// =====================================================================================
//  «¿QUÉ PASÓ?» — los trabajos cuya hora ya pasó
// =====================================================================================
//  La agenda es para el momento: cuando un trabajo ya pasó, la app pregunta qué pasó y lo saca
//  del calendario. Tres respuestas:
//    · LO HICE → «¿Cobraste?»: con lo que se cobró (arranca con lo agendado) y si se cobró o
//      quedaron debiendo. Queda 30 días en «Hechos» y sale del calendario.
//    · PASÓ PARA OTRO DÍA → se elige el día nuevo y se mueve.
//    · SE CANCELÓ → se borra (30 días en la papelera, con «Deshacer»).
//  Sale como cartel arriba de todo (lib/ui/inicio.dart) y al borrar un trabajo que ya pasó.
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import '../datos/puente.dart';
import 'estilo.dart';
import 'evento.dart' show verEvento;

/// Todos los pendientes de revisar.
Future<void> abrirRevisar(BuildContext context, Agenda agenda, {DateTime? ahora}) {
  return abrirVentana(context, ancho: 620, builder: (ctx) => _Revisar(agenda: agenda, ahora: ahora));
}

/// Solo uno (al borrar un trabajo que ya pasó, o «¿Qué pasó?» desde su ficha).
Future<void> revisarUno(BuildContext context, Agenda agenda, Ocurrencia o) {
  return abrirVentana(context, ancho: 560, builder: (ctx) => _Revisar(agenda: agenda, solo: o));
}

class _Revisar extends StatefulWidget {
  const _Revisar({required this.agenda, this.solo, this.ahora});
  final Agenda agenda;
  final Ocurrencia? solo;
  final DateTime? ahora;
  @override
  State<_Revisar> createState() => _RevisarState();
}

class _RevisarState extends State<_Revisar> {
  @override
  void initState() {
    super.initState();
    widget.agenda.addListener(_cambio);
  }

  @override
  void dispose() {
    widget.agenda.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    setState(() {});
    // (contestado todo: se cierra sola)
    final quedan = widget.solo != null ? (widget.agenda.eventos.containsKey(widget.solo!.evento!.id) && widget.solo!.evento!.fecha == widget.agenda.eventos[widget.solo!.evento!.id]!.fecha ? 1 : 0) : widget.agenda.paraRevisar(ahora: widget.ahora).length;
    if (quedan == 0) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? Navigator.of(context).maybePop() : null);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final l = widget.solo != null ? [widget.solo!] : widget.agenda.paraRevisar(ahora: widget.ahora);
    return Ventana(
      titulo: '¿Qué pasó?',
      subtitulo: widget.solo != null ? 'Antes de sacarlo del calendario' : (l.length == 1 ? 'Un trabajo ya pasó' : '${l.length} trabajos ya pasaron'),
      icono: Icons.task_alt_rounded,
      color: p.ambar,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Contame cómo salió y lo saco del calendario (lo hecho queda 30 días en «Hechos»).', style: ts(13, c: p.tenue, h: 1.4)),
        const SizedBox(height: 14),
        for (final o in l) TarjetaRevisar(key: ValueKey(o.evento!.id), agenda: widget.agenda, o: o),
      ]),
    );
  }
}

class TarjetaRevisar extends StatefulWidget {
  const TarjetaRevisar({super.key, required this.agenda, required this.o});
  final Agenda agenda;
  final Ocurrencia o;
  @override
  State<TarjetaRevisar> createState() => _TarjetaRevisarState();
}

class _TarjetaRevisarState extends State<TarjetaRevisar> {
  bool _cobro = false;
  late final _importe = TextEditingController(text: widget.o.evento!.importe > 0 ? '${widget.o.evento!.importe}' : '');
  final _nota = TextEditingController();

  @override
  void dispose() {
    _importe.dispose();
    _nota.dispose();
    super.dispose();
  }

  Evento get e => widget.o.evento!;

  void _hecho(bool cobrado) {
    final n = int.tryParse(_importe.text) ?? 0;
    widget.agenda.marcarHecho(e, cobro: n, cobrado: cobrado, nota: _nota.text.trim());
    // (Serie JB: ofrece anotarlo en el Registro de Trabajo; lib/serie/marco.dart)
    alHechoEnSerie?.call(e, n, cobrado, _nota.text.trim());
    aviso(context, cobrado ? (n > 0 ? '¡Bien! ${plata(n)} anotados en «Hechos»' : '«${e.titulo}» pasó a «Hechos»') : 'Anotado: te quedaron debiendo${n > 0 ? ' ${plata(n)}' : ''}');
  }

  Future<void> _otroDia() async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100), helpText: '¿Para qué día pasó?');
    if (d == null) return;
    widget.agenda.reprogramar(e, d);
    if (mounted) aviso(context, '«${e.titulo}» pasó para el ${fechaLarga(d)}');
  }

  Future<void> _cancelado() async {
    final b = widget.agenda.borrarEvento(e.id);
    if (b != null && mounted) aviso(context, '«${b.titulo}» cancelado', deshacer: () => widget.agenda.deshacerBorrado(b));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final sub = [
      '${cuandoEs(widget.o.dia)}${e.todoElDia ? '' : ' · ${e.horaInicio}'}',
      if (e.lugarTexto.isNotEmpty) e.lugarTexto,
      if (e.contacto.isNotEmpty) e.contacto,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde)),
      child: AnimatedSize(
        duration: Ritmo.desplegar,
        curve: Ritmo.entra,
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.handyman_rounded, size: 18, color: colorTipo(TipoEvento.trabajo)),
            const SizedBox(width: 8),
            Expanded(child: Text(e.titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w800, c: p.fuerte))),
            // (dic 2026) ir directo al trabajo, con toda su ficha
            Boton('Ver', icono: Icons.open_in_new_rounded, tipo: 'texto', onTap: () => verEvento(context, widget.agenda, widget.o)),
          ]),
          const SizedBox(height: 3),
          Text(sub, style: ts(12.5, c: p.tenue)),
          const SizedBox(height: 12),
          if (!_cobro)
            Wrap(spacing: 8, runSpacing: 8, children: [
              Boton('Lo hice', icono: Icons.check_circle_rounded, color: const Color(0xFF059669), onTap: () => setState(() => _cobro = true)),
              Boton('Pasó para otro día', icono: Icons.event_repeat_rounded, tipo: 'secundario', onTap: _otroDia),
              Boton('Se canceló', icono: Icons.event_busy_rounded, tipo: 'secundario', onTap: _cancelado),
            ])
          else ...[
            etiqueta(p, '¿Cuánto cobraste?'),
            TextField(
              controller: _importe,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: soloNumeros,
              style: ts(16, w: FontWeight.w700, c: p.fuerte),
              decoration: InputDecoration(hintText: '0', prefixText: '\$ ', prefixStyle: ts(16, w: FontWeight.w700, c: p.tenue), fillColor: p.tarjeta),
            ),
            const SizedBox(height: 8),
            TextField(controller: _nota, decoration: InputDecoration(hintText: 'Nota (opcional): qué se hizo, qué faltó…', fillColor: p.tarjeta)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Boton('Cobré', icono: Icons.payments_rounded, color: const Color(0xFF059669), onTap: () => _hecho(true)),
              Boton('Me quedaron debiendo', icono: Icons.hourglass_bottom_rounded, color: const Color(0xFFD97706), onTap: () => _hecho(false)),
              Boton('Volver', tipo: 'texto', onTap: () => setState(() => _cobro = false)),
            ]),
          ],
        ]),
      ),
    );
  }
}
