// =====================================================================================
//  BUSCAR EN TODO (la caja del encabezado · Ctrl+K, como en Serie JB; Ctrl+F también)
// =====================================================================================
//  Escribís «Betty» y aparece todo lo que tenga que ver: su cumpleaños, el trabajo que quedó en la
//  agenda, la cita, lo hecho, el contacto y sus direcciones, los lugares y hasta un feriado con ese
//  nombre. Busca sin importar mayúsculas ni tildes, en el título, el lugar, el contacto, el
//  teléfono y las notas. Cada grupo dice cuántos hay; tocar algo lo abre.
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/feriados.dart';
import '../datos/modelo.dart';
import 'estilo.dart';
import 'evento.dart';
import 'gestion.dart';
import 'lista.dart';

Future<void> abrirBusqueda(BuildContext context, Agenda agenda, {DateTime? ahora}) =>
    abrirVentana(context, ancho: 720, builder: (_) => _Buscar(agenda: agenda, ahora: ahora));

class _Buscar extends StatefulWidget {
  const _Buscar({required this.agenda, this.ahora});
  final Agenda agenda;
  final DateTime? ahora;
  @override
  State<_Buscar> createState() => _BuscarState();
}

class _BuscarState extends State<_Buscar> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Agenda get a => widget.agenda;
  DateTime get _ahora => widget.ahora ?? DateTime.now();

  /// La próxima vez que cae un evento (o su fecha, si ya pasó y no se repite).
  DateTime _cuando(Evento e) {
    final h = _ahora;
    final hoy = DateTime(h.year, h.month, h.day);
    if (e.repetir == Repetir.nunca) return e.dia;
    for (var i = 0; i < 400; i++) {
      final d = DateTime(hoy.year, hoy.month, hoy.day + i);
      if (e.caeEl(d)) return d;
    }
    return e.dia;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = normal(_q.text);
    bool hay(List<String> campos) => q.isNotEmpty && campos.any((c) => normal(c).contains(q));

    final eventos = q.isEmpty
        ? <Ocurrencia>[]
        : ([
            for (final e in a.eventos.values)
              if (hay([e.titulo, e.calle, e.altura, e.contacto, e.telefono, e.notas])) Ocurrencia.deEvento(_cuando(e), e),
          ]..sort((x, y) => x.dia.compareTo(y.dia)));
    final agenda = eventos.where((o) => !o.evento!.permanente).toList();
    final recordar = eventos.where((o) => o.evento!.permanente).toList();
    final hechos = [for (final h in a.hechos) if (hay([h.titulo, h.lugar, h.contacto, h.nota])) h];
    final contactos = [for (final c in a.contactos) if (hay([c.nombre, c.telefono, c.email, c.notas, for (final d in c.direcciones) d.texto])) c];
    final lugares = [for (final l in a.lugares) if (hay([l.texto, l.notas])) l];
    final anio = _ahora.year;
    final fechas = q.isEmpty
        ? <FechaFija>[]
        : {
            for (final f in [...feriadosDeFabrica, ...a.feriadosExtra, ...especialesDe(anio), ...especialesDe(anio + 1)])
              if (hay([f.nombre]) && (diaDe(f.fecha)?.isAfter(_ahora.subtract(const Duration(days: 1))) ?? false)) '${f.fecha}|${f.nombre}': f,
          }.values.toList()
      ..sort((x, y) => x.fecha.compareTo(y.fecha));
    final total = eventos.length + hechos.length + contactos.length + lugares.length + fechas.length;

    Widget grupo(String titulo, int n, IconData icono, List<Widget> hijos) => n == 0
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(icono, size: 16, color: p.tenue),
                const SizedBox(width: 8),
                Text(titulo.toUpperCase(), style: ts(11.5, w: FontWeight.w800, c: p.suave, ls: 0.8)),
                const SizedBox(width: 8),
                Text('$n', style: ts(12, w: FontWeight.w700, c: p.apagado)),
              ]),
              const SizedBox(height: 6),
              ...hijos,
            ]),
          );
    Widget fila(IconData icono, Color color, String titulo, String sub, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Tocable(
            onTap: onTap,
            color: p.tarjeta,
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(width: 34, height: 34, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)), child: Icon(icono, size: 18, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w700, c: p.fuerte)),
                  if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: p.apagado),
            ]),
          ),
        );
    void abrir(Ocurrencia o) {
      final nav = Navigator.of(context);
      nav.pop();
      verEvento(nav.context, a, o, ahora: widget.ahora);
    }

    void ir(Future<void> Function(BuildContext) f) {
      final nav = Navigator.of(context);
      nav.pop();
      f(nav.context);
    }

    return Ventana(
      titulo: 'Buscar en todo',
      subtitulo: 'Agenda, cumpleaños, hechos, contactos, lugares y feriados',
      icono: Icons.search_rounded,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _q,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          style: ts(16, w: FontWeight.w600, c: p.fuerte),
          decoration: InputDecoration(
            hintText: 'Un nombre, una calle, un teléfono…',
            prefixIcon: Icon(Icons.search_rounded, color: p.apagado),
            suffixIcon: _q.text.isEmpty ? null : IconButton(tooltip: 'Borrar', icon: Icon(Icons.close_rounded, color: p.apagado), onPressed: () => setState(_q.clear)),
          ),
        ),
        if (q.isEmpty)
          const Vacio('Escribí algo: por ejemplo un nombre, y aparece su cumpleaños, sus trabajos y su contacto', icono: Icons.search_rounded)
        else if (total == 0)
          Vacio('No hay nada con «${_q.text.trim()}»', icono: Icons.search_off_rounded)
        else ...[
          grupo('En la agenda', agenda.length, Icons.event_note_rounded, [for (final o in agenda) FilaOcurrencia(o: o, conDia: true, ahora: _ahora, onTap: () => abrir(o))]),
          grupo('Para recordar', recordar.length, Icons.star_rounded, [for (final o in recordar) FilaOcurrencia(o: o, conDia: true, ahora: _ahora, onTap: () => abrir(o))]),
          grupo('Contactos', contactos.length, Icons.contacts_rounded, [
            for (final c in contactos) fila(Icons.person_rounded, const Color(0xFF7C3AED), c.nombre, [c.telefono, if (c.direcciones.isNotEmpty) c.direcciones.first.texto].where((x) => x.isNotEmpty).join(' · '), () => ir((cx) => abrirContactos(cx, a))),
          ]),
          grupo('Lugares', lugares.length, Icons.place_rounded, [
            for (final l in lugares) fila(Icons.place_rounded, const Color(0xFF7C3AED), l.texto, l.notas, () => ir((cx) => abrirLugares(cx, a))),
          ]),
          grupo('Hechos', hechos.length, Icons.task_alt_rounded, [
            for (final h in hechos) fila(Icons.task_alt_rounded, const Color(0xFF059669), h.titulo, [if (diaDe(h.fecha) != null) cuandoEs(diaDe(h.fecha)!, _ahora), if (h.cobro > 0) plata(h.cobro), h.lugar].where((x) => x.isNotEmpty).join(' · '), () => ir((cx) => abrirHechos(cx, a))),
          ]),
          grupo('Feriados y fechas', fechas.length, Icons.flag_rounded, [
            for (final f in fechas) fila(Icons.flag_rounded, colorFecha(f.clase), f.nombre, mayus(fechaLarga(diaDe(f.fecha)!, conAnio: true)), () => Navigator.of(context).pop()),
          ]),
        ],
      ]),
    );
  }
}
