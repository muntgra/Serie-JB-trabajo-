// =====================================================================================
//  FILAS DE LA AGENDA — un evento, un feriado o una fecha especial, y la lista de un día
// =====================================================================================
//  Cada fila: la barrita del color del tipo, la hora (o «Todo el día»), el título y abajo el
//  lugar y el contacto. Los feriados y las fechas especiales son filas chiquitas sin hora.
//  Tocar un evento lo abre (lib/ui/evento.dart).
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/feriados.dart';
import '../datos/modelo.dart';
import 'estilo.dart';

class FilaOcurrencia extends StatelessWidget {
  const FilaOcurrencia({super.key, required this.o, this.onTap, this.conDia = false, this.ahora});
  final Ocurrencia o;
  final VoidCallback? onTap;
  /// Mostrar «Hoy / Mañana / vie 18 dic» (en las listas de varios días).
  final bool conDia;
  final DateTime? ahora;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final f = o.fija;
    if (f != null) {
      final c = colorFecha(f.clase);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: c.withValues(alpha: p.oscuro ? 0.14 : 0.08), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(f.clase == ClaseFecha.especial ? Icons.favorite_rounded : Icons.flag_rounded, size: 16, color: c),
            const SizedBox(width: 10),
            if (conDia) ...[Text(cuandoEs(o.dia, ahora), style: ts(12.5, w: FontWeight.w700, c: c)), const SizedBox(width: 8)],
            Expanded(child: Text(f.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(13.5, w: FontWeight.w600, c: p.medio))),
            Text(switch (f.clase) { ClaseFecha.feriado => 'Feriado', ClaseFecha.noLaborable => 'No laborable', ClaseFecha.especial => '' }, style: ts(11, w: FontWeight.w700, c: c)),
          ]),
        ),
      );
    }
    final e = o.evento!;
    // YA PASÓ: en gris con un ✓ (queda unos días y después se borra solo)
    final paso = Agenda.yaPaso(o, ahora ?? DateTime.now());
    final c = paso ? p.apagado : colorTipo(e.tipo);
    final sub = [
      if (e.lugarTexto.isNotEmpty) e.lugarTexto,
      if (e.contacto.isNotEmpty) e.contacto,
      if (e.tipo == TipoEvento.trabajo && e.importe > 0) plata(e.importe),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Tocable(
        onTap: onTap,
        color: paso ? p.hundido : p.tarjeta,
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 12),
            SizedBox(
              width: conDia ? 74 : 58,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (conDia) Text(cuandoEs(o.dia, ahora), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11.5, w: FontWeight.w700, c: p.azul)),
                Text(e.todoElDia ? 'Todo el día' : e.horaInicio, style: ts(e.todoElDia ? 11.5 : 14, w: FontWeight.w700, c: paso ? p.tenue : p.fuerte)),
                if (!e.todoElDia && e.horaFin.isNotEmpty) Text(e.horaFin, style: ts(12, c: p.tenue)),
              ]),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(children: [
                  Icon(paso ? Icons.check_circle_rounded : iconoTipo(e.tipo), size: 15, color: paso ? p.verde : c),
                  const SizedBox(width: 6),
                  Expanded(child: Text(o.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: FontWeight.w700, c: paso ? p.tenue : p.fuerte))),
                  if (paso)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: p.verde.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                      child: Text('Ya pasó', style: ts(11, w: FontWeight.w700, c: p.verde)),
                    ),
                  if (e.repetir != Repetir.nunca && e.tipo != TipoEvento.cumple && e.tipo != TipoEvento.fecha) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.repeat_rounded, size: 14, color: p.apagado)),
                ]),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Un aviso discreto cuando no hay nada (sin bloques grandes).
class Vacio extends StatelessWidget {
  const Vacio(this.texto, {super.key, this.icono = Icons.event_available_rounded});
  final String texto;
  final IconData icono;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icono, size: 18, color: p.apagado),
        const SizedBox(width: 8),
        Flexible(child: Text(texto, textAlign: TextAlign.center, style: ts(13, c: p.tenue))),
      ]),
    );
  }
}

