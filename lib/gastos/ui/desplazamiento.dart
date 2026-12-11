// =====================================================================================
//  DESPLAZAMIENTO CÓMODO (PC y celular) — rueda suave, rueda del medio y botones ↑ / ↓
// =====================================================================================
//  (El mismo del Registro de Reseñas JB y del de Trabajo, que lo tomaron de Música JB.) Se aplica SOLO, a todas las listas verticales de la app, desde
//  el comportamiento de desplazamiento general [ComportamientoDesplazamiento] (puesto en el
//  MaterialApp de main.dart): ninguna pantalla queda afuera y no hay que tocar cada una.
//
//   · RUEDA SUAVE (PC): cada «clic» de la ruedita del mouse ya no salta de golpe: la lista se
//     desliza hasta el lugar en ~0,2 s, y si se gira varias veces seguidas los saltos se suman
//     (como en el navegador). Va en la POSICIÓN de cada lista ([_PosicionSuave]): así la usa la
//     propia lista y no hay dos manejos de la rueda peleándose. Por eso las listas largas usan
//     [ControlSuave] como controlador (la pantalla principal y las ventanas largas).
//     (El panel táctil de una notebook no pasa por acá: ya es suave.)
//   · RUEDA DEL MEDIO (PC), como en el navegador: un clic con la rueda deja un ANCLA (círculo con
//     flechas) y el cursor cambia; mover el mouse hacia arriba o abajo desplaza la lista, más
//     rápido cuanto más lejos del ancla. Cualquier clic lo termina. También funciona manteniendo
//     la rueda apretada, arrastrando y soltando.
//   · CELULAR: barra de desplazamiento que se agarra con el dedo y se lleva a cualquier punto.
//   · BARRA DE LA DERECHA (PC): pegada al borde de la ventana (sin margen), así se agarra aunque el
//     mouse esté al ras del borde derecho; al pasar el mouse se ensancha (ver scrollbarTheme en
//     main.dart).
// =====================================================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'estilo.dart';

bool get _escritorio => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

// ── Rueda suave ──────────────────────────────────────────────────────────────────────

/// ScrollController cuya rueda del mouse se desliza en vez de saltar (ver arriba).
class ControlSuave extends ScrollController {
  ControlSuave({super.initialScrollOffset, super.keepScrollOffset, super.debugLabel});

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _PosicionSuave(physics: physics, context: context, initialPixels: initialScrollOffset, keepScrollOffset: keepScrollOffset, oldPosition: oldPosition, debugLabel: debugLabel);
}

class _PosicionSuave extends ScrollPositionWithSingleContext {
  _PosicionSuave({required super.physics, required super.context, super.initialPixels, super.keepScrollOffset, super.oldPosition, super.debugLabel});

  /// A dónde va la animación de la rueda que está en curso (null = ninguna).
  double? _meta;

  @override
  void pointerScroll(double delta) {
    if (!_escritorio || delta == 0.0 || !hasContentDimensions) return super.pointerScroll(delta);
    // si sigue la animación de la rueda anterior, el salto se suma desde donde iba a terminar
    final desde = (_meta != null && activity is DrivenScrollActivity) ? _meta! : pixels;
    final meta = (desde + delta).clamp(minScrollExtent, maxScrollExtent).toDouble();
    if ((meta - pixels).abs() < 0.5) return;
    _meta = meta;
    // más distancia (ruedas que mandan saltos grandes o varios seguidos) = un poquito más de tiempo
    final ms = (160 + math.min(140.0, (meta - pixels).abs() / 6)).round();
    animateTo(meta, duration: Duration(milliseconds: ms), curve: Curves.easeOutCubic).whenComplete(() {
      if (_meta == meta) _meta = null;
    });
  }

  @override
  void jumpTo(double value) {
    _meta = null;
    super.jumpTo(value);
  }
}

// ── Comportamiento general (para todas las listas) ──────────────────────────────────

class ComportamientoDesplazamiento extends MaterialScrollBehavior {
  const ComportamientoDesplazamiento();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    final vertical = axisDirectionToAxis(details.direction) == Axis.vertical;
    if (_escritorio || !vertical || details.controller == null) return super.buildScrollbar(context, child, details);
    // celular: barra que se puede agarrar con el dedo (el área táctil es más grande que la barra)
    return Scrollbar(controller: details.controller, interactive: true, thickness: 5, radius: const Radius.circular(8), child: child);
  }

  // La rueda del medio se engancha acá y no en la barra: las pantallas que dibujan su propia barra
  // apagan la automática, y así igual la reciben.
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    final adentro = super.buildOverscrollIndicator(context, child, details);
    final c = details.controller;
    if (!_escritorio || c == null || axisDirectionToAxis(details.direction) != Axis.vertical) return adentro;
    return RuedaDelMedio(controller: c, invertida: axisDirectionIsReversed(details.direction), child: adentro);
  }
}

// ── Rueda del medio ──────────────────────────────────────────────────────────────────

class RuedaDelMedio extends StatefulWidget {
  const RuedaDelMedio({super.key, required this.controller, required this.child, this.invertida = false});
  final ScrollController controller;
  final Widget child;
  final bool invertida;
  @override
  State<RuedaDelMedio> createState() => _RuedaDelMedioState();
}

class _RuedaDelMedioState extends State<RuedaDelMedio> with SingleTickerProviderStateMixin {
  /// Clic que ya tomó la lista más de adentro (con listas una dentro de otra, solo responde la de
  /// más adentro).
  static PointerDownEvent? _tomado;
  late final Ticker _ticker = createTicker(_tic);
  Offset? _ancla;
  Offset _mouse = Offset.zero;
  bool _apretada = false; // la rueda sigue apretada desde que empezó
  bool _arrastro = false; // se movió con la rueda apretada → al soltar termina
  Duration _ultimo = Duration.zero;

  ScrollPosition? get _pos => widget.controller.positions.length == 1 ? widget.controller.position : null;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _abajo(PointerDownEvent e) {
    if (_ancla != null) {
      _parar(); // cualquier clic mientras está activo lo termina
      return;
    }
    if (e.kind != PointerDeviceKind.mouse || e.buttons & kMiddleMouseButton == 0) return;
    if (identical(_tomado, e)) return;
    final pos = _pos;
    if (pos == null || !pos.hasContentDimensions || pos.maxScrollExtent <= 0) return;
    _tomado = e;
    setState(() {
      _ancla = e.localPosition;
      _mouse = e.localPosition;
      _apretada = true;
      _arrastro = false;
    });
    _ultimo = Duration.zero;
    _ticker.start();
  }

  void _mover(Offset p) {
    if (_ancla == null) return;
    _mouse = p;
    if (_apretada && (p - _ancla!).distance > 14) _arrastro = true;
  }

  void _arriba(PointerUpEvent e) {
    if (_ancla == null) return;
    _apretada = false;
    if (_arrastro) _parar(); // mantuvo la rueda y arrastró: al soltar termina (un clic sigue)
  }

  void _parar() {
    _ticker.stop();
    if (mounted) setState(() => _ancla = null);
  }

  void _tic(Duration t) {
    final dt = (_ultimo == Duration.zero ? 16 : (t - _ultimo).inMicroseconds / 1000.0) / 1000.0;
    _ultimo = t;
    final pos = _pos;
    final a = _ancla;
    if (pos == null || a == null) return _parar();
    final d = _mouse.dy - a.dy;
    const muerto = 12.0;
    if (d.abs() <= muerto) return;
    // más lejos del ancla = más rápido (crece un poco más que en línea recta)
    final mas = d.abs() - muerto;
    final velocidad = (mas * 7 + mas * mas * 0.06) * d.sign * (widget.invertida ? -1 : 1);
    final sig = (pos.pixels + velocidad * dt).clamp(pos.minScrollExtent, pos.maxScrollExtent).toDouble();
    if (sig != pos.pixels) pos.jumpTo(sig);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final a = _ancla;
    return Stack(children: [
      Listener(
        onPointerDown: _abajo,
        onPointerUp: _arriba,
        onPointerMove: (e) => _mover(e.localPosition),
        onPointerHover: (e) => _mover(e.localPosition),
        // mientras está activo, el clic que lo termina no llega a la lista (no abre un juego)
        child: MouseRegion(
          cursor: a != null ? SystemMouseCursors.allScroll : MouseCursor.defer,
          child: AbsorbPointer(absorbing: a != null, child: widget.child),
        ),
      ),
      // el ancla (círculo con flechas, como en el navegador)
      if (a != null)
        Positioned(
          left: a.dx - 17,
          top: a.dy - 17,
          child: IgnorePointer(
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: p.tarjeta.withValues(alpha: 0.94),
                shape: BoxShape.circle,
                border: Border.all(color: p.borde),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8)],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.keyboard_arrow_up_rounded, size: 15, color: p.fuerte),
                Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: p.fuerte),
              ]),
            ),
          ),
        ),
    ]);
  }
}
