// =====================================================================================
//  ANIMACIÓN DE INICIO DE CALENDARIO JB (3,6 s; un toque, un clic o una tecla la adelantan)
// =====================================================================================
//  Del mismo estilo que la de Serie JB (fondo casi negro con brillo azul, todo dibujado), con la
//  temática del calendario:
//    1. EL MES (0–1,1 s): se trazan las líneas de un mes grande y sus días aparecen en diagonal;
//       caen «chips» de colores (trabajo azul, cumpleaños rosa, recordatorio ámbar, feriado verde)
//       y el día de HOY se enciende en azul con un pulso.
//    2. SE JUNTA (1,1–2,0 s): el mes se achica y cada día vuela a su lugar en la hoja azul del
//       logo, que crece detrás; los demás días se desvanecen.
//    3. EL LOGO (1,7–2,5 s): entran las dos hojas grises de atrás girando, caen los anillos con un
//       rebote y se dibuja el tilde sobre el día marcado; un brillo cruza la hoja.
//    4. EL NOMBRE (2,3–3,1 s): «Calendario JB» aparece de izquierda a derecha con un brillo, y
//       abajo «Agenda · Trabajos · Feriados · Cumpleaños».
//    5. SALIDA (3,15–3,6 s): se desvanece con un leve acercamiento.
//  El logo se dibuja con las MISMAS medidas que assets/logo/logo.svg (hoja de 1024): al terminar
//  queda idéntico al ícono.
//  RENDIMIENTO: un solo Ticker y un CustomPainter (nada de imágenes); cada paso avanza como mucho
//  1/30 s, así no salta si la PC está ocupada al abrir.
//  (Va sobre un Material transparente: si no, Flutter subraya los textos en amarillo.)
// =====================================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'estilo.dart';

const duracionIntro = 3.6;

class IntroCalendario extends StatefulWidget {
  const IntroCalendario({super.key, required this.alTerminar, this.hoy, this.detenerEn});
  final VoidCallback alTerminar;
  final DateTime? hoy;
  /// Para las capturas: dibujar quieta en ese momento (0 a 1).
  final double? detenerEn;
  @override
  State<IntroCalendario> createState() => _IntroCalendarioState();
}

class _IntroCalendarioState extends State<IntroCalendario> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _cuadro = ValueNotifier<int>(0);
  final _foco = FocusNode(debugLabel: 'intro');
  double _t = 0;
  double? _adelanto;
  Duration _antes = Duration.zero;
  bool _termino = false;

  @override
  void initState() {
    super.initState();
    if (widget.detenerEn != null) {
      _t = widget.detenerEn!;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ticker.start();
    });
  }

  void _tick(Duration ahora) {
    final dt = ((ahora - _antes).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _antes = ahora;
    if (_adelanto != null) {
      _adelanto = (_adelanto! + dt / 0.3).clamp(0.0, 1.0);
      _cuadro.value++;
      if (_adelanto! >= 1) _fin();
      return;
    }
    _t = (_t + dt / duracionIntro).clamp(0.0, 1.0);
    _cuadro.value++;
    if (_t >= 1) _fin();
  }

  void _fin() {
    if (_termino) return;
    _termino = true;
    _ticker.stop();
    widget.alTerminar();
  }

  void _adelantar() {
    if (_adelanto == null && !_termino && widget.detenerEn == null) _adelanto = 0;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cuadro.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hoy = widget.hoy ?? DateTime.now();
    return Focus(
      focusNode: _foco,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent) _adelantar();
        return KeyEventResult.handled;
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _adelantar(),
        child: Material(
          type: MaterialType.transparency,
          child: MediaQuery.withNoTextScaling(
            child: RepaintBoundary(
              child: ValueListenableBuilder<int>(
                valueListenable: _cuadro,
                builder: (context, _, _) {
                  final salida = _adelanto ?? _tramo(_t, 0.875, 1, Curves.easeInCubic);
                  return Opacity(
                    opacity: 1 - salida,
                    child: Transform.scale(
                      scale: 1 + 0.06 * salida,
                      child: LayoutBuilder(builder: (context, c) {
                        final w = c.maxWidth, h = c.maxHeight;
                        final logo = math.min(w * 0.5, h * 0.34).clamp(120.0, 260.0);
                        final centroLogo = Offset(w / 2, h * 0.42);
                        final titulo = _tramo(_t, 0.64, 0.86);
                        final sub = _tramo(_t, 0.74, 0.9);
                        return Stack(fit: StackFit.expand, children: [
                          CustomPaint(painter: _Pintor(t: _t, hoy: hoy, logo: logo, centro: centroLogo)),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: centroLogo.dy + logo * 0.5 + 26,
                            child: Column(children: [
                              ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (r) => LinearGradient(
                                  colors: const [Colors.white, Color(0xFF93C5FD), Colors.white],
                                  stops: [0, (titulo * 1.3 - 0.15).clamp(0.0, 1.0), 1],
                                ).createShader(r),
                                child: ClipRect(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: titulo,
                                    child: Text('Calendario JB', style: ts(math.min(42, w * 0.09), w: FontWeight.w800, c: Colors.white, ls: -1.2)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Opacity(
                                opacity: sub,
                                child: Transform.translate(
                                  offset: Offset(0, 10 * (1 - sub)),
                                  child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 6, children: [
                                    for (final (c, t) in const [
                                      (Color(0xFF3B82F6), 'Agenda'),
                                      (Color(0xFF60A5FA), 'Trabajos'),
                                      (Color(0xFF14B8A6), 'Feriados'),
                                      (Color(0xFFEC4899), 'Cumpleaños'),
                                    ])
                                      Row(mainAxisSize: MainAxisSize.min, children: [
                                        Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                                        const SizedBox(width: 7),
                                        Text(t, style: ts(14, w: FontWeight.w600, c: const Color(0xFFA1A1AA), ls: 0.3)),
                                      ]),
                                  ]),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Opacity(opacity: _tramo(_t, 0.8, 0.92), child: Text('JAVIER BOCCANERA', style: ts(11, w: FontWeight.w700, c: const Color(0xFF52525B), ls: 2.5))),
                            ]),
                          ),
                        ]);
                      }),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La parte de [t] entre [a] y [b] (0 a 1), con una curva.
double _tramo(double t, double a, double b, [Curve curva = Curves.easeOutCubic]) => curva.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

double _lerp(double a, double b, double t) => a + (b - a) * t;

// Medidas del logo (las de assets/logo/logo.svg, hoja de 1024).
const _celdasLogo = [
  Offset(262, 508), Offset(364, 508), Offset(466, 508), Offset(568, 508), //
  Offset(262, 610), Offset(364, 610), Offset(466, 610), Offset(568, 610), //
  Offset(262, 712), Offset(364, 712), Offset(466, 712),
];
const _marcada = 6; // (466, 610): el día con el tilde
// Qué día del mes grande va a cada casilla del logo (fila × 7 + columna). El 10 es «hoy».
const _origen = [1, 2, 3, 4, 8, 9, 10, 11, 15, 16, 17];
// Días del mes grande con un chip de color.
const _chips = {3: Color(0xFF3B82F6), 6: Color(0xFFEC4899), 12: Color(0xFFF59E0B), 17: Color(0xFF3B82F6), 20: Color(0xFF14B8A6), 23: Color(0xFF8B5CF6), 26: Color(0xFF3B82F6), 31: Color(0xFFEC4899)};

class _Pintor extends CustomPainter {
  _Pintor({required this.t, required this.hoy, required this.logo, required this.centro});
  final double t;
  final DateTime hoy;
  final double logo;
  final Offset centro;

  @override
  void paint(Canvas canvas, Size tam) {
    final w = tam.width, h = tam.height;
    // ── fondo: casi negro con un brillo azul arriba a la izquierda (como el ícono) ──
    final fondo = _tramo(t, 0, 0.08);
    canvas.drawRect(Offset.zero & tam, Paint()..color = const Color(0xFF0A0B0E));
    canvas.drawRect(
      Offset.zero & tam,
      Paint()
        ..shader = RadialGradient(center: const Alignment(-0.45, -0.55), radius: 1.1, colors: [const Color(0xFF1E2B47).withValues(alpha: fondo), const Color(0xFF121419).withValues(alpha: fondo * 0.8), const Color(0x000A0B0E)], stops: const [0, 0.5, 1]).createShader(Offset.zero & tam),
    );
    // brillo detrás del logo
    final brillo = _tramo(t, 0.3, 0.6) * (1 - _tramo(t, 0.85, 1));
    canvas.drawCircle(centro, logo * 1.1, Paint()..shader = RadialGradient(colors: [const Color(0xFF2563EB).withValues(alpha: 0.28 * brillo), const Color(0x002563EB)]).createShader(Rect.fromCircle(center: centro, radius: logo * 1.1)));

    // ── geometría del logo ──
    final s = logo / 1024;
    Offset pos(double x, double y) => Offset(centro.dx + (x - 512) * s, centro.dy + (y - 512) * s);

    // ── 1. el mes grande ──
    final g = math.min(w * 0.085, h * 0.1).clamp(34.0, 92.0);
    final sep = g * 0.14;
    final anchoMes = 7 * g + 6 * sep, altoMes = 5 * g + 4 * sep;
    final origenMes = Offset(w / 2 - anchoMes / 2, centro.dy - altoMes / 2);
    final lineas = _tramo(t, 0.02, 0.2);
    final mesVisible = 1 - _tramo(t, 0.42, 0.56);
    if (mesVisible > 0) {
      // líneas del mes (se trazan)
      final pl = Paint()
        ..color = Colors.white.withValues(alpha: 0.07 * mesVisible)
        ..strokeWidth = 1;
      for (var f = 0; f <= 5; f++) {
        final y = origenMes.dy + f * (g + sep) - sep / 2;
        canvas.drawLine(Offset(origenMes.dx - sep / 2, y), Offset(origenMes.dx - sep / 2 + (anchoMes + sep) * lineas, y), pl);
      }
      for (var c = 0; c <= 7; c++) {
        final x = origenMes.dx + c * (g + sep) - sep / 2;
        canvas.drawLine(Offset(x, origenMes.dy - sep / 2), Offset(x, origenMes.dy - sep / 2 + (altoMes + sep) * lineas), pl);
      }
    }
    // ── 2. las hojas grises entran girando; la azul crece detrás mientras llegan los días ──
    final gris1 = _tramo(t, 0.47, 0.66);
    final gris2 = _tramo(t, 0.5, 0.69);
    if (gris1 > 0) _hoja(canvas, pos, s, const Rect.fromLTWH(330, 186, 500, 520), 70, 11 * gris1 + 30 * (1 - gris1), Offset(260 * (1 - gris1), -60 * (1 - gris1)), const [Color(0xFF52525B), Color(0xFF3F3F46)], gris1);
    if (gris2 > 0) _hoja(canvas, pos, s, const Rect.fromLTWH(268, 236, 520, 540), 72, 5 * gris2 + 22 * (1 - gris2), Offset(200 * (1 - gris2), -30 * (1 - gris2)), const [Color(0xFFA1A1AA), Color(0xFF71717A)], gris2);
    final hoja = _tramo(t, 0.36, 0.56, Curves.easeOutBack);
    if (hoja > 0) {
      const r = Rect.fromLTWH(194, 300, 540, 540);
      final c = pos(r.center.dx, r.center.dy);
      final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: r.width * s * hoja, height: r.height * s * hoja), Radius.circular(74 * s * hoja));
      canvas.drawRRect(
          rr.shift(Offset(0, 22 * s)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.5 * hoja.clamp(0.0, 1.0))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26 * s));
      canvas.drawRRect(rr, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment(0.35, 1), colors: [Color(0xFF60A5FA), Color(0xFF1D4ED8)]).createShader(rr.outerRect));
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(Rect.fromLTWH(rr.left, rr.top, rr.width, 150 * s * hoja), Paint()..color = const Color(0xFF1E40AF).withValues(alpha: 0.55));
      // brillo que cruza la hoja
      final cruza = _tramo(t, 0.6, 0.78);
      if (cruza > 0 && cruza < 1) {
        final x = rr.left - rr.width * 0.5 + rr.width * 2 * cruza;
        canvas.drawRect(rr.outerRect, Paint()..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0)], stops: const [0, 0.5, 1]).createShader(Rect.fromLTWH(x - rr.width * 0.25, rr.top, rr.width * 0.5, rr.height)));
      }
      canvas.restore();
    }

    // ── los días: del mes grande a la hoja ──
    for (var i = 0; i < 35; i++) {
      final f = i ~/ 7, c = i % 7;
      // aparecen en diagonal
      final aparece = Curves.easeOutBack.transform(((t - 0.04 - (f + c) * 0.012) / 0.1).clamp(0.0, 1.0));
      if (aparece <= 0) continue;
      final grande = Rect.fromLTWH(origenMes.dx + c * (g + sep), origenMes.dy + f * (g + sep), g, g);
      final k = _origen.indexOf(i);
      final esHoy = k == _marcada;
      Rect r;
      double alfa, radio;
      if (k >= 0) {
        final destino = pos(_celdasLogo[k].dx, _celdasLogo[k].dy);
        final d = Rect.fromLTWH(destino.dx, destino.dy, 76 * s, 76 * s);
        // (cada uno sale un poquito después: vuelan en cascada)
        final j = _tramo(t, 0.3 + k * 0.012, 0.52 + k * 0.012, Curves.easeInOutCubic);
        r = Rect.lerp(grande, d, j)!;
        alfa = 1;
        radio = _lerp(g * 0.22, 18 * s, j);
      } else {
        r = grande;
        alfa = 1 - _tramo(t, 0.3, 0.44);
        radio = g * 0.22;
        if (alfa <= 0) continue;
      }
      final rc = Rect.fromCenter(center: r.center, width: r.width * aparece, height: r.height * aparece);
      final rr = RRect.fromRectAndRadius(rc, Radius.circular(radio));
      final enHoja = k >= 0 ? _tramo(t, 0.42 + k * 0.012, 0.54 + k * 0.012) : 0.0;
      var base = Color.lerp(Colors.white.withValues(alpha: 0.07), const Color(0xFFDBEAFE).withValues(alpha: 0.32), enHoja)!;
      if (esHoy) {
        final enc = _tramo(t, 0.16, 0.26);
        base = Color.lerp(Color.lerp(base, const Color(0xFF2563EB), enc)!, const Color(0xFFE4E4E7), enHoja)!;
        // pulso de «hoy»
        final pulso = _tramo(t, 0.2, 0.36);
        if (pulso > 0 && pulso < 1) {
          canvas.drawRRect(
              rr.inflate(g * 0.5 * pulso),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2
                ..color = const Color(0xFF60A5FA).withValues(alpha: (1 - pulso) * 0.8));
        }
        if (enc > 0 && enHoja < 1) {
          canvas.drawRRect(
              rr,
              Paint()
                ..color = const Color(0xFF3B82F6).withValues(alpha: 0.5 * enc * (1 - enHoja))
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
        }
      }
      canvas.drawRRect(rr, Paint()..color = base.withValues(alpha: base.a * alfa));
      // número del día (solo en el mes grande)
      final numero = (1 - _tramo(t, 0.28, 0.36)) * alfa;
      if (numero > 0.02 && rc.width > 20) {
        final tp = TextPainter(
          text: TextSpan(text: '${i < 31 ? i + 1 : i - 30}', style: ts(rc.width * 0.22, w: esHoy ? FontWeight.w800 : FontWeight.w600, c: Colors.white.withValues(alpha: (esHoy ? 1 : 0.55) * numero))),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, rc.topLeft + Offset(rc.width * 0.14, rc.height * 0.1));
      }
      // chip de color
      final chip = _chips[i];
      if (chip != null) {
        final ch = _tramo(t, 0.1 + i * 0.004, 0.2 + i * 0.004, Curves.easeOutBack) * (1 - _tramo(t, 0.3, 0.4));
        if (ch > 0) {
          final cr = Rect.fromLTWH(rc.left + rc.width * 0.12, rc.bottom - rc.height * 0.32 - (1 - ch) * 12, rc.width * 0.76 * ch, rc.height * 0.16);
          canvas.drawRRect(RRect.fromRectAndRadius(cr, Radius.circular(cr.height / 2)), Paint()..color = chip.withValues(alpha: ch.clamp(0.0, 1.0)));
        }
      }
    }

    // ── 3. tilde y anillos ──
    final tilde = _tramo(t, 0.56, 0.66);
    if (tilde > 0) {
      final a = pos(484, 648), b = pos(499, 663), c = pos(526, 633);
      final camino = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy);
      final m = camino.computeMetrics().first;
      canvas.drawPath(
          m.extractPath(0, m.length * tilde),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 13 * s
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFF1D4ED8));
    }
    for (final (x, demora) in const [(300.0, 0.0), (570.0, 0.03)]) {
      final cae = _tramo(t, 0.52 + demora, 0.66 + demora, Curves.bounceOut);
      if (cae <= 0) continue;
      final p0 = pos(x, 236);
      final r = Rect.fromLTWH(p0.dx, p0.dy - (1 - cae) * logo * 0.5, 58 * s, 150 * s);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(29 * s)), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE4E4E7), Color(0xFF9CA3AF)]).createShader(r));
    }
  }

  void _hoja(Canvas canvas, Offset Function(double, double) pos, double s, Rect r, double radio, double grados, Offset corrimiento, List<Color> colores, double alfa) {
    final c = pos(r.center.dx + corrimiento.dx, r.center.dy + corrimiento.dy);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(grados * math.pi / 180);
    final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r.width * s, height: r.height * s), Radius.circular(radio * s));
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final x in colores) x.withValues(alpha: alfa)]).createShader(rr.outerRect));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pintor o) => o.t != t || o.logo != logo || o.centro != centro;
}
