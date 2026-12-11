// =====================================================================================
//  INTRO ANIMADA DE SERIE JB (al abrir la app general, no un acceso directo de una sección)
// =====================================================================================
//  La idea es la de la app: TRES secciones que se juntan en UNA.
//    1. Nace un resplandor azul y se dibuja un anillo fino alrededor del centro.
//    2. Entran volando los íconos de las tres apps (Trabajo, Gastos, Presupuestos), cada uno desde
//       un lado, y se acomodan girando sobre el anillo.
//    3. Se juntan en el centro y, al tocarse, aparece el cuadro del logo con un rebote.
//    4. Adentro se traza la «S» de un solo trazo: primero el tramo azul, después el gris claro y
//       el gris oscuro (los tres tramos del logo = las tres secciones). Al cerrarse, un pulso.
//    5. Entra «Serie JB» con un destello y, palabra por palabra, «Trabajo · Gastos ·
//       Presupuestos»; abajo «DE JAVIER BOCCANERA».
//    6. Se desvanece (con un leve acercamiento) y queda la pantalla general.
//  Dura 4 segundos (las intros de cada sección duran unos 3): es la presentación de la serie.
//  Tocar la pantalla, hacer clic o apretar cualquier tecla la ADELANTA: se desvanece en 0,3 s.
//
//  RENDIMIENTO: un solo reloj (Ticker) que solo redibuja esta capa (RepaintBoundary + un
//  ValueNotifier); el fondo, el anillo, el logo y la S son UN CustomPainter; los íconos son
//  imágenes chicas ya cargadas. Nada se arma de nuevo en cada cuadro, y no salta cuadros si el
//  equipo está ocupado al abrir (cada paso avanza como máximo 1/30 s).
// =====================================================================================

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'cambiar.dart' show imagenDe;
import 'secciones.dart';

const _azul = Color(0xFF3B82F6);

/// Duración de la intro de Serie JB, en segundos.
const duracionIntroSerie = 4.0;

class IntroSerie extends StatefulWidget {
  const IntroSerie({super.key, required this.oscuro, required this.alTerminar, this.fijo});
  final bool oscuro;
  final VoidCallback alTerminar;
  /// Pruebas (capturas cuadro por cuadro): dibuja quieta en ese momento (0..1).
  final double? fijo;
  @override
  State<IntroSerie> createState() => _IntroSerieState();
}

class _IntroSerieState extends State<IntroSerie> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _cuadro = ValueNotifier<int>(0);
  final _foco = FocusNode(debugLabel: 'intro-serie');
  double _t = 0;
  Duration _antes = Duration.zero;
  double? _adelanto;
  bool _termino = false;

  @override
  void initState() {
    super.initState();
    if (widget.fijo != null) {
      _t = widget.fijo!;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ticker.start();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // (las imágenes de las tres secciones, listas antes de que entren volando)
    for (final s in [Seccion.trabajo, Seccion.gastos, Seccion.presupuestos]) {
      precacheImage(AssetImage(imagenDe(s)), context);
    }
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
    _t = (_t + dt / duracionIntroSerie).clamp(0.0, 1.0);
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
    if (_adelanto == null && !_termino && widget.fijo == null) _adelanto = 0;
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
        child: Semantics(
          label: 'Serie JB. Tocá para seguir.',
          child: MediaQuery.withNoTextScaling(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _cuadro,
                builder: (context, _) {
                  final t = _t;
                  final salida = Curves.easeInCubic.transform(_seg(t, 0.88, 1));
                  final rapido = _adelanto == null ? 0.0 : Curves.easeOutCubic.transform(_adelanto!);
                  return Opacity(
                    opacity: ((1 - salida) * (1 - rapido)).clamp(0.0, 1.0),
                    child: Transform.scale(scale: 1 + salida * 0.08 + rapido * 0.04, child: _Escena(t: t, oscuro: widget.oscuro)),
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

/// Fracción 0..1 del tramo [a, b] de la intro.
double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

class _Escena extends StatelessWidget {
  const _Escena({required this.t, required this.oscuro});
  final double t;
  final bool oscuro;

  @override
  Widget build(BuildContext context) {
    final fondo = oscuro ? const Color(0xFF09090B) : const Color(0xFFFAFAFA);
    final texto = oscuro ? Colors.white : const Color(0xFF18181B);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    return ColoredBox(
      color: fondo,
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final m = math.min(w, h);
        final celular = w < 600;
        // el logo un poco arriba del centro (abajo va el título)
        final centro = Offset(w / 2, h / 2 - m * (celular ? 0.10 : 0.08));
        final lado = m * (celular ? 0.30 : 0.22);
        final radio = m * (celular ? 0.36 : 0.27);

        // ── los tres íconos: entran desde afuera, se acomodan en el anillo y se juntan ──
        final entra = Curves.easeOutCubic.transform(_seg(t, 0.06, 0.34));
        final junta = Curves.easeInCubic.transform(_seg(t, 0.38, 0.52));
        final tamIcono = lado * 0.62;
        final iconos = <Widget>[];
        const angulos = [-150.0, -30.0, 90.0];
        final secciones = [Seccion.trabajo, Seccion.gastos, Seccion.presupuestos];
        for (var i = 0; i < 3; i++) {
          final retardo = i * 0.05;
          final e = Curves.easeOutCubic.transform(_seg(t, 0.06 + retardo, 0.30 + retardo));
          if (e <= 0 || junta >= 1) continue;
          final a = (angulos[i] + (1 - e) * 70) * math.pi / 180;
          final dist = ui.lerpDouble(m * 0.9, radio, e)! * (1 - junta);
          final p = centro + Offset(math.cos(a), math.sin(a)) * dist;
          final escala = (0.6 + 0.4 * e) * (1 - junta * 0.75);
          iconos.add(Positioned(
            left: p.dx - tamIcono / 2,
            top: p.dy - tamIcono / 2,
            child: Opacity(
              opacity: (e * (1 - Curves.easeIn.transform(_seg(t, 0.46, 0.52)))).clamp(0.0, 1.0),
              child: Transform.rotate(
                angle: (1 - e) * -0.9,
                child: Transform.scale(scale: escala, child: Image.asset(imagenDe(secciones[i]), width: tamIcono, height: tamIcono, filterQuality: FilterQuality.medium)),
              ),
            ),
          ));
        }

        // ── título y subtítulo ──
        final tit = Curves.easeOutCubic.transform(_seg(t, 0.62, 0.76));
        final brilloTit = _seg(t, 0.70, 0.88);
        final tamTit = m * (celular ? 0.105 : 0.075);
        final yTit = centro.dy + lado * 0.5 + m * 0.07;
        Widget palabra(String s, double desde) {
          final e = Curves.easeOutCubic.transform(_seg(t, desde, desde + 0.08));
          return Opacity(
            opacity: e,
            child: Transform.translate(offset: Offset(0, (1 - e) * 10), child: Text(s, style: TextStyle(fontFamily: 'Inter', fontSize: tamTit * 0.28, fontWeight: FontWeight.w700, letterSpacing: tamTit * 0.04, color: s == '·' ? _azul : tenue))),
          );
        }

        return Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _PintorEscena(t: t, centro: centro, lado: lado, radio: radio, m: m, oscuro: oscuro, entra: entra))),
          ...iconos,
          // «Serie JB», con un destello que lo cruza
          Positioned(
            left: 0,
            right: 0,
            top: yTit,
            child: Opacity(
              opacity: tit,
              child: Transform.translate(
                offset: Offset(0, (1 - tit) * tamTit * 0.5),
                child: ShaderMask(
                  blendMode: BlendMode.srcATop,
                  shaderCallback: (r) {
                    final x = -0.4 + brilloTit * 1.8;
                    return LinearGradient(
                      colors: [Colors.transparent, Colors.white.withValues(alpha: brilloTit > 0 && brilloTit < 1 ? 0.75 : 0), Colors.transparent],
                      stops: [(x - 0.12).clamp(0.0, 1.0), x.clamp(0.0, 1.0), (x + 0.12).clamp(0.0, 1.0)],
                    ).createShader(r);
                  },
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Serie '),
                      TextSpan(text: 'JB', style: TextStyle(color: oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))),
                    ]),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Inter', fontSize: tamTit, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -tamTit * 0.03, color: texto),
                  ),
                ),
              ),
            ),
          ),
          // «Trabajo · Gastos · Presupuestos», palabra por palabra
          Positioned(
            left: 0,
            right: 0,
            top: yTit + tamTit * 1.35,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              palabra('TRABAJO', 0.72),
              SizedBox(width: tamTit * 0.14),
              palabra('·', 0.75),
              SizedBox(width: tamTit * 0.14),
              palabra('GASTOS', 0.76),
              SizedBox(width: tamTit * 0.14),
              palabra('·', 0.79),
              SizedBox(width: tamTit * 0.14),
              palabra('PRESUPUESTOS', 0.80),
            ]),
          ),
          // firma, abajo
          Positioned(
            left: 0,
            right: 0,
            bottom: m * 0.06 + MediaQuery.paddingOf(context).bottom,
            child: Opacity(
              opacity: Curves.easeOut.transform(_seg(t, 0.78, 0.9)) * 0.8,
              child: Text('DE JAVIER BOCCANERA', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Inter', fontSize: math.max(10, m * 0.016), fontWeight: FontWeight.w600, letterSpacing: 2.4, color: tenue)),
            ),
          ),
        ]);
      }),
    );
  }
}

/// Fondo (resplandor), anillo, cuadro del logo, la «S» trazándose y el pulso final.
class _PintorEscena extends CustomPainter {
  _PintorEscena({required this.t, required this.centro, required this.lado, required this.radio, required this.m, required this.oscuro, required this.entra});
  final double t, lado, radio, m, entra;
  final Offset centro;
  final bool oscuro;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. resplandor azul que nace en el centro
    final brillo = Curves.easeOutCubic.transform(_seg(t, 0.0, 0.3));
    if (brillo > 0) {
      final r = m * (0.25 + 0.45 * brillo);
      canvas.drawCircle(
        centro,
        r,
        Paint()
          ..shader = ui.Gradient.radial(centro, r, [_azul.withValues(alpha: (oscuro ? 0.28 : 0.16) * brillo), _azul.withValues(alpha: 0)]),
      );
    }
    // 2. anillo fino que se dibuja alrededor (y se apaga cuando se juntan)
    final anillo = Curves.easeInOutCubic.transform(_seg(t, 0.04, 0.34));
    final apaga = 1 - _seg(t, 0.42, 0.56);
    if (anillo > 0 && apaga > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: centro, radius: radio),
        -math.pi / 2,
        2 * math.pi * anillo,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, m * 0.0025)
          ..strokeCap = StrokeCap.round
          ..color = _azul.withValues(alpha: (oscuro ? 0.45 : 0.35) * apaga),
      );
      // tres puntitos donde se acomodan los íconos
      for (final a in const [-150.0, -30.0, 90.0]) {
        final p = centro + Offset(math.cos(a * math.pi / 180), math.sin(a * math.pi / 180)) * radio;
        canvas.drawCircle(p, m * 0.004 * entra, Paint()..color = _azul.withValues(alpha: 0.6 * apaga));
      }
    }
    // 3. el cuadro del logo aparece con rebote cuando los íconos se tocan
    final aparece = _seg(t, 0.48, 0.64);
    if (aparece <= 0) return;
    final escala = Curves.easeOutBack.transform(aparece);
    canvas.save();
    canvas.translate(centro.dx, centro.dy);
    canvas.scale(escala);
    canvas.translate(-lado / 2, -lado / 2);
    PintorS(trazo: Curves.easeInOutCubic.transform(_seg(t, 0.54, 0.76))).paint(canvas, Size(lado, lado));
    canvas.restore();
    // 4. pulso al cerrarse la S
    final pulso = _seg(t, 0.74, 0.9);
    if (pulso > 0 && pulso < 1) {
      final r = lado * (0.55 + 0.6 * Curves.easeOutCubic.transform(pulso));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: centro, width: r * 2, height: r * 2), Radius.circular(r * 0.47)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, m * 0.004) * (1 - pulso)
          ..color = _azul.withValues(alpha: 0.6 * (1 - pulso)),
      );
    }
  }

  @override
  bool shouldRepaint(_PintorEscena o) => o.t != t || o.oscuro != oscuro || o.lado != lado || o.centro != centro;
}

/// EL LOGO DE SERIE JB, dibujado: el cuadro oscuro con su resplandor y la «S» de un solo trazo
/// pintada en tres franjas (azul arriba, gris claro en el medio, gris oscuro abajo) separadas por
/// dos cortes finos. Es el mismo dibujo que assets/serie/logo.png y los íconos de Windows y
/// Android (las medidas son las del SVG, en una grilla de 64). [trazo] (0..1) dibuja la S de a
/// poco, de la punta de arriba a la de abajo (la intro).
class PintorS extends CustomPainter {
  const PintorS({this.trazo = 1, this.conCuadro = true});
  final double trazo;
  final bool conCuadro;

  static const _r = 8.6, _w = 7.6, _ext = 8.5, _corte = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 64;
    canvas.save();
    canvas.scale(k);
    if (conCuadro) {
      final rr = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 64, 64), const Radius.circular(15));
      canvas.drawRRect(rr.shift(const Offset(0, 1.6)), Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawRRect(rr, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(64, 64), const [Color(0xFF27272A), Color(0xFF000000)]));
      canvas.drawRRect(rr, Paint()..shader = ui.Gradient.radial(const Offset(26.9, 28.8), 39.7, [_azul.withValues(alpha: 0.30), _azul.withValues(alpha: 0)]));
    }
    if (trazo > 0) {
      const cx = 32.0, yT = 32 - _r, yB = 32 + _r, top = yT - _r, bot = yB + _r;
      final s = Path()
        ..moveTo(cx + _ext, top)
        ..lineTo(cx, top)
        ..arcToPoint(const Offset(cx, 32), radius: const Radius.circular(_r), clockwise: false)
        ..arcToPoint(const Offset(cx, bot), radius: const Radius.circular(_r), clockwise: true)
        ..lineTo(cx - _ext, bot);
      var parte = s;
      if (trazo < 1) {
        parte = Path();
        final metricas = s.computeMetrics().toList();
        final total = metricas.fold<double>(0, (a, mm) => a + mm.length);
        var falta = total * trazo;
        for (final mm in metricas) {
          if (falta <= 0) break;
          parte.addPath(mm.extractPath(0, math.min(falta, mm.length)), Offset.zero);
          falta -= mm.length;
        }
      }
      Paint pincel(List<Color> cols, double y0, double y1) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), cols);
      const c = _corte / 2;
      void franja(Rect r, Paint p) {
        canvas.save();
        canvas.clipRect(r);
        canvas.drawPath(parte, p);
        canvas.restore();
      }

      franja(const Rect.fromLTRB(0, 0, 64, yT - c), pincel(const [Color(0xFF60A5FA), Color(0xFF2563EB)], top - _w / 2, yT));
      franja(const Rect.fromLTRB(0, yT + c, 64, yB - c), pincel(const [Color(0xFFF4F4F5), Color(0xFFA1A1AA)], yT, yB));
      franja(const Rect.fromLTRB(0, yB + c, 64, 64), pincel(const [Color(0xFF8B8B95), Color(0xFF52525B)], yB, bot + _w / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorS o) => o.trazo != trazo || o.conCuadro != conCuadro;
}
