// =====================================================================================
//  AMPLIAR UNA TARJETA QUE CRECE DE VERDAD (dic 2026, pedido de Javier: «la acción de maximizar
//  se siente rara, no es fluida, es instantánea… tendría que ser más lenta a propósito, con una
//  animación de que se va expandiendo de a poco»)
// =====================================================================================
//  Lo usa el tablero de la PC (inicio.dart, _Tablero) al ampliar o achicar «Gastos por categoría»,
//  «Ingresos por fuente» o una de las listas:
//    · [Revelar] dibuja la tarjeta YA ampliada (a todo el ancho, con su contenido final, sin que
//      nada se reacomode ni se desborde mientras tanto) pero muestra solo un recorte redondeado
//      que arranca en el lugar y el tamaño que tenía la tarjeta chica (su mitad del tablero) y se
//      agranda de a poco hasta ocupar todo: se ve una tarjeta que crece hacia el costado y hacia
//      abajo. El alto que ocupa en la pantalla también crece de a poco, así lo de abajo se corre
//      suave en vez de saltar. Al achicar, el mismo camino al revés.
//    · [Medir] anota el alto de cada tarjeta chica, para saber de dónde arranca (y adónde vuelve).
//  Es liviano: no recalcula el contenido en cada cuadro, solo cambia el recorte y el alto.
// =====================================================================================

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Muestra [child] (la tarjeta ampliada, a todo el ancho) recortada: con [t] = 0, del tamaño y en el
/// lugar de la tarjeta chica (la mitad izquierda, o la derecha si [derecha]; alto [altoInicial]);
/// con [t] = 1, entera.
class Revelar extends SingleChildRenderObjectWidget {
  const Revelar({super.key, required this.t, required this.derecha, required this.separacion, this.altoInicial, this.radio = 28, this.borde, super.child});
  final double t;
  /// El color del borde de la tarjeta: se dibuja en el contorno mientras crece (si no, el lado que
  /// avanza se vería «cortado»).
  final Color? borde;
  final bool derecha;
  /// El espacio entre las dos columnas del tablero (para saber dónde empezaba la mitad derecha).
  final double separacion;
  final double? altoInicial;
  final double radio;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRevelar(t, derecha, separacion, altoInicial, radio, borde);

  @override
  void updateRenderObject(BuildContext context, _RenderRevelar r) {
    r
      ..t = t
      ..derecha = derecha
      ..separacion = separacion
      ..altoInicial = altoInicial
      ..radio = radio
      ..borde = borde;
  }
}

class _RenderRevelar extends RenderProxyBox {
  _RenderRevelar(this._t, this._derecha, this._separacion, this._altoInicial, this._radio, this._borde);

  Color? _borde;
  set borde(Color? v) {
    if (v == _borde) return;
    _borde = v;
    markNeedsPaint();
  }

  double _t;
  set t(double v) {
    if (v == _t) return;
    _t = v;
    markNeedsLayout();
  }

  bool _derecha;
  set derecha(bool v) {
    if (v == _derecha) return;
    _derecha = v;
    markNeedsPaint();
  }

  double _separacion;
  set separacion(double v) {
    if (v == _separacion) return;
    _separacion = v;
    markNeedsPaint();
  }

  double? _altoInicial;
  set altoInicial(double? v) {
    if (v == _altoInicial) return;
    _altoInicial = v;
    markNeedsLayout();
  }

  double _radio;
  set radio(double v) {
    if (v == _radio) return;
    _radio = v;
    markNeedsPaint();
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(constraints, parentUsesSize: true);
    final alto = c.size.height;
    // (si todavía no se midió la tarjeta chica, arranca desde la mitad de su alto final)
    final desde = _altoInicial ?? alto * 0.5;
    size = constraints.constrain(Size(c.size.width, _lerp(desde, alto, _t.clamp(0.0, 1.0))));
  }

  Rect get _recorte {
    final w = size.width;
    final mitad = ((w - _separacion) / 2).clamp(0.0, w);
    final x0 = _derecha ? w - mitad : 0.0;
    final t = _t.clamp(0.0, 1.0);
    return Rect.fromLTWH(_lerp(x0, 0, t), 0, _lerp(mitad, w, t), size.height);
  }

  final _capa = LayerHandle<ClipRRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    if (_t >= 1) {
      _capa.layer = null;
      context.paintChild(c, offset);
      return;
    }
    final r = _recorte;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(_radio));
    _capa.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      r,
      rr,
      (ctx, o) => ctx.paintChild(c, o),
      oldLayer: _capa.layer,
    );
    final b = _borde;
    if (b != null) {
      context.canvas.drawRRect(
        rr.shift(offset).deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = b,
      );
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // (mientras crece, solo se puede tocar lo que se ve)
    if (_t < 1 && !_recorte.contains(position)) return false;
    return super.hitTest(result, position: position);
  }

  @override
  void dispose() {
    _capa.layer = null;
    super.dispose();
  }
}

/// Avisa el alto de [child] cada vez que se acomoda (sin redibujar nada).
class Medir extends SingleChildRenderObjectWidget {
  const Medir({super.key, required this.alMedir, super.child});
  final ValueChanged<double> alMedir;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMedir(alMedir);

  @override
  void updateRenderObject(BuildContext context, _RenderMedir r) => r.alMedir = alMedir;
}

class _RenderMedir extends RenderProxyBox {
  _RenderMedir(this.alMedir);
  ValueChanged<double> alMedir;

  @override
  void performLayout() {
    super.performLayout();
    alMedir(size.height);
  }
}
