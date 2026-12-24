// =====================================================================================
//  FICHA DE UN MOVIMIENTO — ver un gasto o un ingreso SIN editarlo (dic 2026, pedido de Javier:
//  «cuando aprieto un gasto, en vez de que me salga directamente la opción de editarlo, que me
//  abra una ventana con la información sin editar… y si quiero editarlo, que exista el botoncito»)
// =====================================================================================
//  Tocar una fila (PC y celular), uno de «Los más grandes» o el vínculo «Ver en Gastos» de una
//  jornada abre ESTA ficha: el monto grande, la categoría o fuente, la fecha en palabras, la hora,
//  la descripción ENTERA (con su formato y sus links) y lo relacionado (la jornada que lo generó).
//  Abajo: Eliminar · Duplicar · Cerrar · EDITAR. «Editar» abre la ventana de siempre
//  (movimiento.dart) y, al terminar (guardar o cancelar), vuelve a esta ficha ya actualizada.
//  MAXIMIZAR (⤢, también en el celular): la ventana crece de a poco hasta ocupar toda la pantalla
//  (y vuelve igual), con la letra de la descripción un poco más grande.
//  Atajos (PC): E editar · Esc cerrar.
// =====================================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/gastos.dart';
import '../datos/util.dart';
import 'desc_vista.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'movimiento.dart';
import '../../serie/movimiento.dart';
import '../../serie/vinculos.dart' show BloqueVinculos;

/// Abre la ficha del movimiento [id] (si ya no existe, no hace nada).
Future<void> verMovimiento(BuildContext context, Gastos s, String id) async {
  // (después de «Editar» se vuelve a la ficha, ya con los cambios; se corta si se borró)
  while (context.mounted && s.entries.any((e) => e['id'] == id)) {
    final res = await abrirVentana<String>(context, cerrarAfuera: true, builder: (c) => _Ficha(s: s, id: id));
    if (!context.mounted) return;
    final ed = s.entries.where((e) => e['id'] == id).firstOrNull;
    if (ed == null) return;
    switch (res) {
      case 'editar':
        await abrirMovimiento(context, s, id: id);
        continue;
      case 'borrar':
        borrarConDeshacer(context, s, ed);
        return;
      case 'duplicar':
        await duplicarMovimiento(context, s, ed);
        return;
      default:
        return;
    }
  }
}

class _Ficha extends StatefulWidget {
  const _Ficha({required this.s, required this.id});
  final Gastos s;
  final String id;
  @override
  State<_Ficha> createState() => _FichaState();
}

class _FichaState extends State<_Ficha> {
  bool _max = false;

  void _cerrar([String? r]) => Navigator.of(context).pop(r);

  @override
  Widget build(BuildContext context) {
    // (se actualiza sola si el movimiento cambia mientras está abierta: sincronización, deshacer…)
    return ListenableBuilder(listenable: widget.s, builder: (context, _) {
      final e = widget.s.entries.where((x) => x['id'] == widget.id).firstOrNull;
      if (e == null) return const SizedBox.shrink();
      return _armar(context, e);
    });
  }

  Widget _armar(BuildContext context, Mov e) {
    final p = Pal.de(context);
    final s = widget.s;
    final mq = MediaQuery.of(context);
    final cel = mq.size.width < 640;
    // lo que entra en la pantalla (abrirVentana deja 16 de margen y respeta el teclado y las barras)
    final anchoTotal = math.max(280.0, mq.size.width - 32 - mq.padding.horizontal);
    final altoTotal = math.max(320.0, mq.size.height - 32 - mq.padding.vertical - mq.viewInsets.bottom);
    final ancho = _max ? anchoTotal : math.min(600.0, anchoTotal);
    final k = e['k'] as String;
    final gasto = k == 'g';
    final c = s.catOf(k, e['c']);
    final colorCat = colorDe(c['color'] as String?);
    final acento = gasto ? (p.oscuro ? const Color(0xFFF87171) : const Color(0xFFDC2626)) : (p.oscuro ? const Color(0xFF34D399) : const Color(0xFF059669));
    final d = e['d'] as String;
    final f = parseISO(d);
    final hr = e['hr'] as String?;
    final t = (e['t'] ?? '') as String;
    final lbl = ts(11, w: w8, c: p.suave, ls: 1);
    final caja = BoxDecoration(color: p.oscuro ? Z.b(0.03) : Z.n(0.02), borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde));
    final hPad = cel ? 18.0 : 24.0;

    Widget dato(String titulo, String valor, String? debajo, List<String> icono) => Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: caja,
          child: Row(children: [
            Icono(icono, size: 18, color: p.suave),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: lbl),
                const SizedBox(height: 4),
                Text(valor, style: ts(15.5, w: w7, c: p.fuerte)),
                if (debajo != null) ...[const SizedBox(height: 2), Text(debajo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, w: w6, c: p.suave))],
              ]),
            ),
          ]),
        );

    final fechaW = dato('Fecha', f == null ? d : '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}', dayWords(d), IcG.calendar);
    final horaW = dato('Hora', hr ?? 'Sin hora', hr == null ? 'Se puede poner al editarlo' : null, IcG.clock);

    final cabecera = Container(
      padding: EdgeInsets.fromLTRB(hPad, 16, 12, 16),
      decoration: BoxDecoration(color: p.cabeceraVentana, border: Border(bottom: BorderSide(color: p.borde))),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: gasto ? const Color(0xFFEF4444) : const Color(0xFF10B981), shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(child: Text(gasto ? 'Detalle del gasto' : 'Detalle del ingreso', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, w: w8, c: p.fuerte, ls: -0.3))),
        BotonIcono(_max ? IcG.min : IcG.max, size: 18, tooltip: _max ? 'Restaurar' : 'Maximizar', onTap: () => setState(() => _max = !_max)),
        const SizedBox(width: 2),
        BotonIcono(IcG.x, tooltip: 'Cerrar (Esc)', onTap: _cerrar),
      ]),
    );

    final cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // el monto, grande, y la categoría / fuente
      Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${gasto ? '−' : '+'}${money(Gastos.monto(e))}', style: ts(_max && !cel ? 52 : 40, w: w8, c: acento, ls: -1.2, h: 1.15)),
        ),
      ),
      const SizedBox(height: 10),
      Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Color.alphaBlend(colorCat.withValues(alpha: 0.15), p.tarjeta), borderRadius: BorderRadius.circular(999), border: Border.all(color: colorCat.withValues(alpha: 0.55))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 9.6, height: 9.6, decoration: BoxDecoration(color: colorCat, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Flexible(child: Text('${gasto ? 'Categoría' : 'Fuente'}: ${(c['name'] as String).toUpperCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w8, c: p.fuerte, ls: 0.3))),
          ]),
        ),
      ),
      const SizedBox(height: 22),
      cel
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [fechaW, const SizedBox(height: 10), horaW])
          : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: 3, child: fechaW), const SizedBox(width: 12), Expanded(flex: 2, child: horaW)])),
      const SizedBox(height: 20),
      Text('DESCRIPCIÓN', style: lbl),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: caja,
        child: t.isNotEmpty
            // ENTERA, con su formato y sus links (en la lista se corta a 2–4 renglones)
            ? DescVista(e, estilo: ts(_max ? 17.5 : 16, w: w5, c: p.fuerte, h: 1.55), maxLineas: null)
            : Text('Sin descripción', style: ts(15, c: p.suave, st: FontStyle.italic)),
      ),
      // (Serie JB: la jornada de la que salió y su presupuesto —lib/serie/vinculos.dart—)
      BloqueVinculos(de: (v) => v.deMovimiento(e['id'] as String?), espacioArriba: 20),
    ]);

    final pie = Container(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 14),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))),
      child: Row(children: [
        CajaPulsable(
          onTap: () => _cerrar('borrar'),
          tooltip: 'Eliminar',
          radius: 16,
          border: const Color(0x59EF4444),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Icono(IcG.trash, size: 18, color: p.rojo400),
        ),
        const SizedBox(width: 8),
        CajaPulsable(
          onTap: () => _cerrar('duplicar'),
          tooltip: 'Duplicar: abre uno nuevo con los mismos datos',
          radius: 16,
          color: p.oscuro ? Z.b(0.05) : Z.n(0.04),
          border: p.borde,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Icono(IcG.copy, size: 18, color: p.fuerte),
        ),
        const SizedBox(width: 8),
        // (en el celular no entra «Cerrar»: está la ✕ de arriba y tocar afuera también cierra)
        if (!cel) ...[Expanded(flex: 10, child: BotonCaja('Cerrar', tipo: 'secundario', grande: true, onTap: _cerrar)), const SizedBox(width: 8)],
        Expanded(flex: 13, child: BotonCaja('Editar', icono: IcG.pencil, grande: true, tooltip: cel ? null : 'Editar (E)', onTap: () => _cerrar('editar'))),
      ]),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _cerrar,
        const SingleActivator(LogicalKeyboardKey.keyE): () => _cerrar('editar'),
      },
      child: Focus(
        autofocus: true,
        // MAXIMIZAR: el ancho y el alto crecen de a poco (Ritmo.desplegar, curva suave de ida y
        // vuelta) hasta ocupar toda la pantalla; el contenido se acomoda mientras tanto.
        child: AnimatedContainer(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          width: ancho,
          constraints: BoxConstraints(minHeight: _max ? altoTotal : 0, maxHeight: altoTotal),
          child: FondoVentana(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              cabecera,
              // (maximizada: el cuerpo llena el alto y el pie queda abajo de todo)
              Flexible(fit: _max ? FlexFit.tight : FlexFit.loose, child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 22), child: cuerpo)),
              pie,
            ]),
          ),
        ),
      ),
    );
  }
}
