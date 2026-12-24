// =====================================================================================
//  HECHOS · PAPELERA · CONTACTOS · LUGARES
// =====================================================================================
//  · HECHOS: los trabajos terminados de los últimos 30 días, con lo cobrado (y lo que quedaron
//    debiendo, que se puede marcar como cobrado). Después de 30 días se van solos.
//  · PAPELERA: lo borrado, 30 días, para recuperarlo.
//  · CONTACTOS y LUGARES: se arman solos con cada trabajo (y se pueden traer de Serie JB). Son
//    LAS MISMAS ventanas de Serie JB (copiadas en lib/jb/), con el mismo formato de datos.
// =====================================================================================

import 'package:flutter/material.dart';

import '../../serie/vinculos.dart' show vinculosSerie;

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import '../jb/frecuentes_ui.dart' as jb;
import 'estilo.dart';
import 'lista.dart';
import '../../serie/ventanas_frecuentes.dart';

/// Escucha la agenda y se redibuja (para las ventanas).
class _Oyente extends StatefulWidget {
  const _Oyente({required this.agenda, required this.builder});
  final Agenda agenda;
  final WidgetBuilder builder;
  @override
  State<_Oyente> createState() => _OyenteState();
}

class _OyenteState extends State<_Oyente> {
  @override
  void initState() {
    super.initState();
    widget.agenda.addListener(_c);
  }

  @override
  void dispose() {
    widget.agenda.removeListener(_c);
    super.dispose();
  }

  void _c() => mounted ? setState(() {}) : null;
  @override
  Widget build(BuildContext context) => widget.builder(context);
}

// =====================================================================================
//  HECHOS
// =====================================================================================

Future<void> abrirHechos(BuildContext context, Agenda agenda) => abrirVentana(context, ancho: 600, builder: (_) => _Oyente(agenda: agenda, builder: (ctx) => _hechos(ctx, agenda)));

Widget _hechos(BuildContext context, Agenda agenda) {
  final p = Pal.de(context);
  final l = [...agenda.hechos]..sort((a, b) => b.fecha.compareTo(a.fecha));
  final cobrado = l.where((h) => h.cobrado).fold<int>(0, (s, h) => s + h.cobro);
  final debiendo = l.where((h) => !h.cobrado).fold<int>(0, (s, h) => s + h.cobro);
  return Ventana(
    titulo: 'Hechos',
    subtitulo: 'Los trabajos terminados de los últimos 30 días',
    icono: Icons.task_alt_rounded,
    color: const Color(0xFF059669),
    cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (l.isNotEmpty)
        Row(children: [
          Expanded(child: _Total('Cobrado', plata(cobrado), const Color(0xFF059669))),
          const SizedBox(width: 10),
          Expanded(child: _Total('Te deben', plata(debiendo), debiendo > 0 ? const Color(0xFFD97706) : p.apagado)),
        ]),
      if (l.isNotEmpty) const SizedBox(height: 14),
      if (l.isEmpty) const Vacio('Todavía no hay trabajos hechos', icono: Icons.task_alt_rounded),
      for (final h in l)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(h.cobrado ? Icons.check_circle_rounded : Icons.hourglass_bottom_rounded, size: 20, color: h.cobrado ? const Color(0xFF059669) : const Color(0xFFD97706)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(h.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, w: FontWeight.w700, c: p.fuerte))),
                  // (anotado en Trabajo: ⋮ → «Ver la jornada en Trabajo»)
                  if (vinculosSerie?.deHecho(h.id).isNotEmpty ?? false) ...[const SizedBox(width: 6), Tooltip(message: 'Anotado en Trabajo (⋮ → Ver la jornada)', child: Icon(Icons.link_rounded, size: 16, color: p.tenue))],
                ]),
                Text([if (diaDe(h.fecha) != null) cuandoEs(diaDe(h.fecha)!), if (h.lugar.isNotEmpty) h.lugar, if (h.contacto.isNotEmpty) h.contacto, if (h.nota.isNotEmpty) h.nota].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(h.cobro > 0 ? plata(h.cobro) : '—', style: ts(15, w: FontWeight.w800, c: p.fuerte)),
              Text(h.cobrado ? 'cobrado' : 'te deben', style: ts(11.5, w: FontWeight.w600, c: h.cobrado ? const Color(0xFF059669) : const Color(0xFFD97706))),
            ]),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: p.tenue),
              tooltip: 'Opciones',
              onSelected: (v) {
                if (v == 'cobrado') agenda.cambiarHecho(h, cobrado: !h.cobrado);
                if (v == 'quitar') agenda.quitarHecho(h);
                // (Serie JB: la jornada que se anotó en Trabajo con este hecho —lib/serie/vinculos.dart—)
                if (v == 'jornada') {
                  final j = vinculosSerie?.deHecho(h.id).firstOrNull;
                  if (j != null) vinculosSerie!.ir(j);
                }
              },
              itemBuilder: (_) => [
                if (vinculosSerie?.deHecho(h.id).isNotEmpty ?? false) const PopupMenuItem(value: 'jornada', child: Text('Ver la jornada en Trabajo')),
                PopupMenuItem(value: 'cobrado', child: Text(h.cobrado ? 'Marcar «te deben»' : 'Marcar cobrado')),
                const PopupMenuItem(value: 'quitar', child: Text('Quitar de la lista')),
              ],
            ),
          ]),
        ),
    ]),
  );
}

class _Total extends StatelessWidget {
  const _Total(this.t, this.v, this.c);
  final String t, v;
  final Color c;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withValues(alpha: p.oscuro ? 0.14 : 0.07), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: 0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.toUpperCase(), style: ts(11, w: FontWeight.w700, c: c, ls: 0.5)),
        const SizedBox(height: 4),
        Text(v, style: ts(22, w: FontWeight.w800, c: p.fuerte, ls: -0.4)),
      ]),
    );
  }
}

// =====================================================================================
//  PAPELERA
// =====================================================================================

Future<void> abrirPapelera(BuildContext context, Agenda agenda) => abrirVentana(context, ancho: 580, builder: (_) => _Oyente(agenda: agenda, builder: (ctx) => _papelera(ctx, agenda)));

Widget _papelera(BuildContext context, Agenda agenda) {
  final p = Pal.de(context);
  final l = agenda.papelera();
  return Ventana(
    titulo: 'Papelera',
    subtitulo: 'Lo borrado queda 30 días y después se va solo',
    icono: Icons.delete_outline_rounded,
    color: p.tenue,
    cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (l.isEmpty) const Vacio('La papelera está vacía', icono: Icons.delete_outline_rounded),
      for (final (clave, cuando, e) in l)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(iconoTipo(e.tipo), size: 18, color: colorTipo(e.tipo)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w700, c: p.fuerte)),
                Text('Era para el ${fechaCorta(e.dia)} · borrado ${cuandoEs(DateTime.fromMillisecondsSinceEpoch(cuando)).toLowerCase()}', style: ts(12, c: p.tenue)),
              ]),
            ),
            Boton('Recuperar', tipo: 'texto', icono: Icons.restore_rounded, onTap: () {
              if (agenda.restaurar(clave)) aviso(context, '«${e.titulo}» volvió al calendario');
            }),
            IconButton(tooltip: 'Borrar para siempre', icon: Icon(Icons.close_rounded, color: p.apagado, size: 20), onPressed: () => agenda.borrarDefinitivo(clave)),
          ]),
        ),
    ]),
    pie: l.isEmpty
        ? null
        : Row(children: [
            const Spacer(),
            Boton('Vaciar papelera', tipo: 'peligro', icono: Icons.delete_forever_rounded, onTap: () async {
              if (await confirmar(context, '¿Vaciar la papelera?', 'Lo que está acá se borra para siempre (en este aparato y en el otro, si están sincronizados).', si: 'Vaciar', peligro: true)) agenda.vaciarPapelera();
            }),
          ]),
  );
}

// =====================================================================================
//  CONTACTOS Y LUGARES — las MISMAS ventanas de Serie JB (lib/jb/frecuentes_ui.dart)
// =====================================================================================

// (dic 2026: en Serie JB, la ventana ÚNICA de toda la serie —lib/serie/ventanas_frecuentes.dart—;
// la copia del Calendario queda solo para cuando no está configurada, en las pruebas)
Future<void> abrirContactos(BuildContext context, Agenda agenda) async {
  if (!VentanasFrecuentes.contactos(context)) await jb.abrirContactos(context, agenda);
}

Future<void> abrirLugares(BuildContext context, Agenda agenda) async {
  if (!VentanasFrecuentes.lugares(context)) await jb.abrirLugares(context, agenda);
}
