// =====================================================================================
//  DONA («ruedita») — gastos por categoría / ingresos por fuente (donut() del HTML)
// =====================================================================================
//  Un círculo partido en sectores, uno por categoría (o fuente), proporcional al monto.
//  Pasar el mouse (o el dedo) por un sector muestra en el centro su nombre, monto y %; tocarlo
//  filtra la lista (el sector elegido queda más grueso y los demás tenues). Tocar de nuevo saca
//  el filtro. Medidas del HTML: lienzo 220, radio 80, trazo 28 (34 el resaltado).
// =====================================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../datos/gastos.dart';
import '../datos/util.dart';
import 'estilo.dart';

class Dona extends StatefulWidget {
  const Dona({super.key, required this.grupos, required this.total, required this.etiqueta, required this.k, this.sel, this.onTocar, this.tam = 290});
  final List<Grupo> grupos;
  final double total;
  final String etiqueta, k;
  final String? sel;
  final ValueChanged<String>? onTocar;
  final double tam;

  @override
  State<Dona> createState() => _DonaState();
}

String _cut16(String t) => t.length > 17 ? '${t.substring(0, 16)}…' : t;

class _DonaState extends State<Dona> {
  int? _hover;

  /// Qué sector hay en ese punto (o null).
  int? _sector(Offset pos, double lado) {
    final esc = lado / 220;
    final c = Offset(lado / 2, lado / 2);
    final d = pos - c;
    final r = d.distance / esc;
    if (r < 80 - 20 || r > 80 + 20 || widget.total <= 0) return null;
    var ang = math.atan2(d.dy, d.dx) + math.pi / 2; // 0 = arriba, sentido horario
    if (ang < 0) ang += 2 * math.pi;
    var acum = 0.0;
    for (var i = 0; i < widget.grupos.length; i++) {
      acum += widget.grupos[i].total / widget.total * 2 * math.pi;
      if (ang <= acum) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final g = widget.grupos;
    final elegido = _hover != null ? g[_hover!] : g.where((x) => x.id == widget.sel).firstOrNull;
    final (d1, d2, d3) = elegido != null
        ? (_cut16(elegido.name), moneyC(elegido.total.roundToDouble(), 12), '${widget.total > 0 ? (elegido.total / widget.total * 100).round() : 0}% · ${elegido.n} mov.')
        : (widget.etiqueta.toUpperCase(), moneyC(widget.total.roundToDouble(), 12), '${g.length} ${widget.k == 'g' ? 'categorías' : 'fuentes'}');
    final fs2 = math.max(10.0, math.min(23.0, 118 / (d2.length * .6)));
    return LayoutBuilder(builder: (c, cons) {
      final lado = math.min(widget.tam, cons.maxWidth);
      final esc = lado / 220;
      return SizedBox(
        width: lado,
        height: lado,
        child: MouseRegion(
          cursor: _hover != null ? SystemMouseCursors.click : MouseCursor.defer,
          onHover: (e) {
            final s = _sector(e.localPosition, lado);
            if (s != _hover) setState(() => _hover = s);
          },
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) {
              final s = _sector(e.localPosition, lado);
              if (s != null) widget.onTocar?.call(g[s].id);
            },
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: CustomPaint(painter: _Pintor(g, widget.total, p.oscuro ? Z.b(0.05) : Z.n(0.04), _hover, widget.sel))),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text(d1, style: ts(9 * esc, w: w8, c: p.suave, ls: 0.63 * esc)),
                SizedBox(height: 4 * esc),
                Text(d2, style: ts(fs2 * esc, w: w8, c: p.fuerte)),
                SizedBox(height: 4 * esc),
                Text(d3, style: ts(9.5 * esc, w: w6, c: p.suave)),
              ]),
            ]),
          ),
        ),
      );
    });
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.g, this.total, this.fondo, this.hover, this.sel);
  final List<Grupo> g;
  final double total;
  final Color fondo;
  final int? hover;
  final String? sel;

  @override
  void paint(Canvas canvas, Size size) {
    final esc = size.width / 220;
    final c = Offset(size.width / 2, size.height / 2);
    final r = 80 * esc;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 28 * esc
      ..color = fondo);
    if (total <= 0) return;
    final circ = 2 * math.pi * r;
    final gap = g.length > 1 ? 2.5 * esc : 0.0;
    var off = 0.0;
    final rect = Rect.fromCircle(center: c, radius: r);
    final haySel = hover != null || sel != null;
    for (var i = 0; i < g.length; i++) {
      final len = g[i].total / total * circ;
      final dash = math.max(len - gap, 2.4 * esc);
      final resaltado = hover == i || (hover == null && sel == g[i].id);
      final color = colorDe(g[i].color);
      canvas.drawArc(
        rect,
        -math.pi / 2 + off / r,
        dash / r,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (resaltado ? 34 : 28) * esc
          ..color = (haySel && !resaltado) ? color.withValues(alpha: 0.38) : color,
      );
      off += len;
    }
  }

  @override
  bool shouldRepaint(_Pintor o) => true;
}
