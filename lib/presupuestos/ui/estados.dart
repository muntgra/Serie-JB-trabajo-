// =====================================================================================
//  ESTADOS Y MENÚS — la pastilla de estado (Borrador, Enviado...) y los menús de acciones
// =====================================================================================
//  · colorEstado(): el color de cada estado, igual en la lista, el editor y el menú.
//      Borrador gris · Enviado ámbar (esperando respuesta) · En pausa violeta (lo mandé y quedó
//      en el limbo: no lo cuento como «esperando», pero tampoco dijo que no) · Aceptado azul ·
//      Terminado verde · Rechazado rojo.
//  · ChipEstado: la pastilla. Si tiene [alCambiar], tocarla abre la lista de estados.
//  · menuOpciones(): un menú de acciones. PC: aparece pegado a lo que se tocó (o donde se hizo
//    clic derecho). Celular: una hoja que sube desde abajo, con opciones grandes para el dedo.
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/presupuesto.dart';
import 'estilo.dart';
import 'iconos.dart';

/// Color de cada estado (el punto y el texto; el fondo es el mismo color, transparente).
Color colorEstado(String e, Pal p) => switch (e) {
      'enviado' => p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      'pausado' => p.oscuro ? const Color(0xFFA78BFA) : const Color(0xFF6D28D9),
      'aceptado' => p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
      'terminado' => p.oscuro ? const Color(0xFF34D399) : const Color(0xFF047857),
      'rechazado' => p.oscuro ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
      _ => p.oscuro ? Z.z400 : Z.z500,
    };

/// Qué quiere decir cada estado (en el menú, debajo del nombre).
const ayudaEstado = {
  'borrador': 'Todavía no se lo mandé',
  'enviado': 'Se lo mandé, espero respuesta',
  'pausado': 'Lo mandé y quedó en el limbo: ni sí ni no',
  'aceptado': 'Dijo que sí: hay que hacerlo',
  'terminado': 'Trabajo hecho',
  'rechazado': 'Dijo que no',
};

/// Una opción de un menú.
class OpcionMenu<T> {
  const OpcionMenu(this.valor, this.texto, {this.icono, this.ayuda, this.peligro = false, this.color, this.marcado = false, this.separador = false});
  final T valor;
  final String texto;
  final List<String>? icono;
  final String? ayuda;
  final bool peligro, marcado;
  /// Punto de color a la izquierda (estados).
  final Color? color;
  /// Línea fina ANTES de esta opción.
  final bool separador;
}

/// Abre un menú. [ancla]: el contexto de lo que se tocó (el menú sale debajo); [punto]: donde se
/// hizo clic derecho (tiene prioridad). En el celular siempre es una hoja desde abajo.
Future<T?> menuOpciones<T>(BuildContext ancla, List<OpcionMenu<T>> opciones, {String? titulo, Offset? punto}) async {
  final p = Pal.de(ancla);
  if (MediaQuery.sizeOf(ancla).width < 768) return _hoja<T>(ancla, opciones, titulo);
  final pantalla = (Overlay.of(ancla).context.findRenderObject() as RenderBox).size;
  Rect r;
  if (punto != null) {
    r = Rect.fromLTWH(punto.dx, punto.dy, 0, 0);
  } else {
    final box = ancla.findRenderObject() as RenderBox;
    final o = box.localToGlobal(Offset.zero);
    r = Rect.fromLTWH(o.dx, o.dy + box.size.height + 4, box.size.width, 0);
  }
  return showMenu<T>(
    context: ancla,
    position: RelativeRect.fromRect(r, Offset.zero & pantalla),
    constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
    color: p.oscuro ? Z.z900 : Z.blanco,
    surfaceTintColor: Colors.transparent,
    elevation: 14,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.borde)),
    items: [
      if (titulo != null) PopupMenuItem<T>(enabled: false, height: 30, child: Text(titulo.toUpperCase(), style: ts(10.5, w: w8, c: p.suave, ls: 1))),
      for (final o in opciones) ...[
        if (o.separador) const PopupMenuDivider(height: 9),
        PopupMenuItem<T>(value: o.valor, height: o.ayuda != null ? 50 : 40, child: _FilaOpcion(o)),
      ],
    ],
  );
}

class _FilaOpcion<T> extends StatelessWidget {
  const _FilaOpcion(this.o, {this.grande = false});
  final OpcionMenu<T> o;
  final bool grande;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = o.peligro ? p.rojo400 : p.fuerte;
    return Row(children: [
      if (o.color != null)
        Container(width: grande ? 12 : 10, height: grande ? 12 : 10, margin: EdgeInsets.only(right: grande ? 14 : 12), decoration: BoxDecoration(color: o.color, shape: BoxShape.circle))
      else if (o.icono != null)
        Padding(padding: EdgeInsets.only(right: grande ? 14 : 12), child: Icono(o.icono!, size: grande ? 20 : 17, color: o.peligro ? p.rojo400 : p.suave)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(o.texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(grande ? 16 : 14, w: o.marcado ? w7 : w6, c: c)),
          if (o.ayuda != null) Text(o.ayuda!, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(grande ? 12.5 : 11.5, c: p.suave)),
        ]),
      ),
      if (o.marcado) Padding(padding: const EdgeInsets.only(left: 8), child: Icono(IcG.check, size: grande ? 20 : 16, color: p.azul)),
    ]);
  }
}

Future<T?> _hoja<T>(BuildContext context, List<OpcionMenu<T>> opciones, String? titulo) {
  final p = Pal.de(context);
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: p.tarjeta,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (c) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 10),
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.oscuro ? Z.z700 : Z.z300, borderRadius: BorderRadius.circular(4)))),
        if (titulo != null) Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 4), child: Text(titulo.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: p.suave, ls: 0.6))),
        Flexible(
          child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + MediaQuery.paddingOf(c).bottom), children: [
            for (final o in opciones) ...[
              if (o.separador) Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), color: p.borde),
              CajaPulsable(
                onTap: () => Navigator.of(c).pop(o.valor),
                color: o.marcado ? p.hover : Colors.transparent,
                hoverColor: p.hover,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: _FilaOpcion<T>(o, grande: true),
              ),
            ],
          ]),
        ),
      ]),
    ),
  );
}

/// Opciones de estado para un menú (con el actual marcado).
List<OpcionMenu<String>> opcionesEstado(String actual, Pal p) => [
      for (final (k, n) in estados) OpcionMenu(k, n, ayuda: ayudaEstado[k], color: colorEstado(k, p), marcado: k == actual),
    ];

/// La pastilla de estado. Con [alCambiar], tocarla abre la lista de estados.
class ChipEstado extends StatelessWidget {
  const ChipEstado(this.estado, {super.key, this.alCambiar, this.chica = false});
  final String estado;
  final ValueChanged<String>? alCambiar;
  final bool chica;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = colorEstado(estado, p);
    Widget caja(bool h) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: chica ? 8 : 10, vertical: chica ? 3 : 5),
          decoration: BoxDecoration(
            color: c.withValues(alpha: h ? (p.oscuro ? 0.22 : 0.16) : (p.oscuro ? 0.13 : 0.09)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.withValues(alpha: h ? 0.55 : 0.30)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: chica ? 6 : 7, height: chica ? 6 : 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            SizedBox(width: chica ? 5 : 7),
            // (si el lugar es angosto, el nombre se corta con «…» en vez de desbordar)
            Flexible(child: Text(nombreEstado(estado), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(chica ? 10.5 : 12, w: w7, c: c))),
            if (alCambiar != null) ...[SizedBox(width: chica ? 2 : 4), Icono(Ic.abajo, size: chica ? 11 : 13, color: c)],
          ]),
        );
    if (alCambiar == null) return caja(false);
    return Builder(
      builder: (ancla) => Pulsable(
        tooltip: 'Cambiar el estado',
        onTap: () async {
          final e = await menuOpciones<String>(ancla, opcionesEstado(estado, p), titulo: 'Estado del presupuesto');
          if (e != null) alCambiar!(e);
        },
        builder: (c, h) => caja(h),
      ),
    );
  }
}
