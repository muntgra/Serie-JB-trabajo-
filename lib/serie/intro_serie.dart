// =====================================================================================
//  INTRO ANIMADA DE SERIE JB (al abrir la app general, no un acceso directo de una sección)
// =====================================================================================
//  Temática: un tablero eléctrico que se energiza y junta las CUATRO apps en una (dic 2026: entró
//  el Calendario).
//    1. ENCENDIDO (0–0,5 s): aparece una grilla tenue y nace un resplandor azul en el centro. Desde
//       los bordes de la pantalla se tienden «cables» (trazos en ángulo recto, como canalizaciones)
//       hacia el centro, con sus nodos en las esquinas.
//    2. LLEGAN LAS CUATRO APPS (0,3–1,7 s): los íconos de Trabajo, Gastos, Presupuestos y
//       Calendario viajan por cuatro de esos cables (uno desde cada lado), cada uno precedido por un
//       pulso de corriente que deja una estela, y al llegar sueltan una chispa. Por los otros
//       cables corren pulsos más chicos.
//    3. SE JUNTAN (1,7–2,4 s): Trabajo, Gastos y Presupuestos se vuelven las tarjetas del logo
//       (gris oscuro, gris claro, azul) y el Calendario vuela al centro y se funde en la azul;
//       detrás aparece el cuadro con su brillo.
//    4. SE ENERGIZA (2,3–3,0 s): el rayo se traza sobre la tarjeta azul y se enciende con un
//       destello; saltan arcos eléctricos alrededor y una onda expansiva recorre la pantalla.
//    5. TÍTULO (2,7–3,7 s): «Serie JB» aparece de izquierda a derecha con un brillo que lo cruza;
//       después «Trabajo · Gastos · Presupuestos · Calendario» (cada uno con su ícono) y la firma.
//    6. SALIDA (3,7–4,2 s): se desvanece con un leve acercamiento y queda la pantalla general.
//  Dura 4,2 segundos (las de cada sección, unos 3). Un toque, un clic o cualquier tecla la
//  ADELANTA (se desvanece en 0,3 s).
//
//  RENDIMIENTO: un solo reloj (Ticker) redibuja solo esta capa (RepaintBoundary + ValueNotifier).
//  Los cables se calculan UNA vez por tamaño de pantalla (_Circuito) y en cada cuadro solo se
//  recorta cuánto se ve; chispas y arcos salen de números fijos (sin crear objetos al azar); los
//  íconos son imágenes chicas precargadas. Cada paso avanza como mucho 1/30 s: si el equipo está
//  ocupado al abrir, la intro no salta.
//  (La capa va sobre un Material transparente: sin él, Flutter subraya los textos en amarillo.)
// =====================================================================================

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'cambiar.dart' show imagenDe;
import 'secciones.dart';

const _azul = Color(0xFF3B82F6);
const _azulClaro = Color(0xFF93C5FD);

/// Duración de la intro de Serie JB, en segundos.
const duracionIntroSerie = 4.2;

const _secciones = [Seccion.trabajo, Seccion.gastos, Seccion.presupuestos, Seccion.calendario];

/// Cuándo sale cada app por su cable y cuánto tarda en llegar (fracción de la intro): las cuatro
/// llegan antes de 0,40, cuando se vuelven tarjetas.
double _salida(int i) => 0.08 + i * 0.05;
const _viaje = 0.17;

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
  _Circuito? _circuito;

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
    for (final s in _secciones) {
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
          child: Material(
            type: MaterialType.transparency,
            child: MediaQuery.withNoTextScaling(
              child: RepaintBoundary(
                child: LayoutBuilder(builder: (context, c) {
                  final tam = Size(c.maxWidth, c.maxHeight);
                  final circ = (_circuito?.tam == tam) ? _circuito! : (_circuito = _Circuito(tam));
                  return AnimatedBuilder(
                    animation: _cuadro,
                    builder: (context, _) {
                      final t = _t;
                      final salida = Curves.easeInCubic.transform(_seg(t, 0.885, 1));
                      final rapido = _adelanto == null ? 0.0 : Curves.easeOutCubic.transform(_adelanto!);
                      return Opacity(
                        opacity: ((1 - salida) * (1 - rapido)).clamp(0.0, 1.0),
                        child: Transform.scale(scale: 1 + salida * 0.07 + rapido * 0.04, child: _Escena(t: t, oscuro: widget.oscuro, c: circ)),
                      );
                    },
                  );
                }),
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

/// Número «al azar» pero fijo (el mismo en cada cuadro): para chispas y arcos.
double _ruido(int i) {
  final x = math.sin(i * 12.9898 + 78.233) * 43758.5453;
  return x - x.floorToDouble();
}

/// Lo que se calcula una sola vez por tamaño de pantalla: el centro, el tamaño del logo, los
/// cables (con sus medidas para recortarlos) y adónde llega cada app.
class _Circuito {
  _Circuito(this.tam) {
    final w = tam.width, h = tam.height;
    m = math.min(w, h);
    celular = w < 600;
    centro = Offset(w / 2, h / 2 - m * (celular ? 0.11 : 0.09));
    lado = m * (celular ? 0.34 : 0.25);
    final r = lado * 1.18;
    // adónde llega cada app (alrededor del logo): Trabajo arriba a la izquierda, Gastos arriba a la
    // derecha, Presupuestos abajo a la derecha y el Calendario abajo a la izquierda
    llegadas = [
      centro + Offset(-r * 0.92, -r * 0.6),
      centro + Offset(r * 0.82, -r * 0.62),
      centro + Offset(r * 0.82, r * 0.62),
      centro + Offset(-r * 0.92, r * 0.6),
    ];
    // los cuatro cables principales: desde un borde, en ángulo recto, hasta la llegada
    final p0 = llegadas[0], p1 = llegadas[1], p2 = llegadas[2], p3 = llegadas[3];
    principales = [
      _cable([Offset(-20, h * 0.16), Offset(w * 0.12, h * 0.16), Offset(w * 0.12, p0.dy), p0]),
      _cable([Offset(w * 0.86, -20), Offset(w * 0.86, h * 0.10), Offset(p1.dx, h * 0.10), p1]),
      _cable([Offset(w + 20, h * 0.86), Offset(w * 0.80, h * 0.86), Offset(w * 0.80, p2.dy), p2]),
      _cable([Offset(w * 0.18, h + 20), Offset(w * 0.18, h * 0.9), Offset(w * 0.08, h * 0.9), Offset(w * 0.08, p3.dy), p3]),
    ];
    // cables de adorno (más tenues), desde los bordes hacia un anillo alrededor del centro
    final rr = lado * 1.9;
    final dirs = [-160.0, -120.0, -75.0, -35.0, 15.0, 55.0, 100.0, 140.0, 190.0];
    for (var i = 0; i < dirs.length; i++) {
      final a = dirs[i] * math.pi / 180;
      final fin = centro + Offset(math.cos(a), math.sin(a)) * rr;
      final borde = Offset(math.cos(a) >= 0 ? w + 20 : -20, (fin.dy + math.sin(a) * h * 0.5).clamp(-20.0, h + 20.0));
      final codo = Offset(borde.dx * 0.5 + fin.dx * 0.5, borde.dy);
      adornos.add(_cable(i.isEven ? [borde, codo, Offset(codo.dx, fin.dy), fin] : [borde, Offset(fin.dx, borde.dy), fin]));
    }
  }

  final Size tam;
  late final double m, lado;
  late final bool celular;
  late final Offset centro;
  late final List<Offset> llegadas;
  late final List<_Cable> principales;
  final adornos = <_Cable>[];

  static _Cable _cable(List<Offset> puntos) {
    final p = Path()..moveTo(puntos.first.dx, puntos.first.dy);
    for (final q in puntos.skip(1)) {
      p.lineTo(q.dx, q.dy);
    }
    final metrica = p.computeMetrics().first;
    return _Cable(metrica, puntos);
  }

  /// Rectángulo de la tarjeta [i] del logo (0 atrás, 1 medio, 2 adelante), en la pantalla.
  Rect tarjeta(int i) {
    const t = [(24.0, 11.0), (19.0, 17.0), (14.0, 23.0)];
    final k = lado / 64;
    final o = centro - Offset(lado / 2, lado / 2);
    return Rect.fromLTWH(o.dx + t[i].$1 * k, o.dy + t[i].$2 * k, 26 * k, 30 * k);
  }
}

class _Cable {
  _Cable(this.metrica, this.puntos);
  final ui.PathMetric metrica;
  final List<Offset> puntos;
  double get largo => metrica.length;
  Offset punto(double f) => metrica.getTangentForOffset(largo * f.clamp(0.0, 1.0))!.position;
  Path hasta(double f) => metrica.extractPath(0, largo * f.clamp(0.0, 1.0));
}

class _Escena extends StatelessWidget {
  const _Escena({required this.t, required this.oscuro, required this.c});
  final double t;
  final bool oscuro;
  final _Circuito c;

  @override
  Widget build(BuildContext context) {
    final fondo = oscuro ? const Color(0xFF09090B) : const Color(0xFFFAFAFA);
    final texto = oscuro ? Colors.white : const Color(0xFF18181B);
    final tenue = oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
    final m = c.m;

    // ── los íconos de las cuatro apps, viajando por sus cables ──
    final tamIcono = c.lado * 0.5;
    final iconos = <Widget>[];
    for (var i = 0; i < _secciones.length; i++) {
      final desde = _salida(i);
      final e = Curves.easeInOutCubic.transform(_seg(t, desde, desde + _viaje));
      final seVa = _seg(t, 0.40, 0.47); // se vuelve tarjeta (el Calendario: vuela al centro)
      if (e <= 0 || seVa >= 1) continue;
      var p = c.principales[i].punto(e);
      if (i == 3) p = Offset.lerp(p, c.centro, Curves.easeInCubic.transform(seVa))!;
      final llego = _seg(t, desde + _viaje, desde + _viaje + 0.06);
      final escala = 0.75 + 0.25 * Curves.easeOutBack.transform(llego);
      iconos.add(Positioned(
        left: p.dx - tamIcono / 2,
        top: p.dy - tamIcono / 2,
        child: Opacity(
          opacity: (math.min(1.0, e * 4) * (1 - seVa)).clamp(0.0, 1.0),
          child: Transform.scale(scale: escala * (1 - seVa * 0.3), child: Image.asset(imagenDe(_secciones[i]), width: tamIcono, height: tamIcono, filterQuality: FilterQuality.medium)),
        ),
      ));
    }

    // ── título, subtítulo y firma ──
    final tamTit = m * (c.celular ? 0.11 : 0.078);
    final yTit = c.centro.dy + c.lado * 0.62 + m * 0.05;
    final revela = Curves.easeOutCubic.transform(_seg(t, 0.64, 0.78));
    final brillo = _seg(t, 0.72, 0.9);
    Widget chip(int i, double desde) {
      final e = Curves.easeOutCubic.transform(_seg(t, desde, desde + 0.07));
      return Opacity(
        opacity: e,
        child: Transform.translate(
          offset: Offset(0, (1 - e) * 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset(imagenDe(_secciones[i]), width: tamTit * 0.34, height: tamTit * 0.34, filterQuality: FilterQuality.medium),
            SizedBox(width: tamTit * 0.09),
            Text(['TRABAJO', 'GASTOS', 'PRESUPUESTOS', 'CALENDARIO'][i], style: TextStyle(fontFamily: 'Inter', fontSize: tamTit * 0.22, fontWeight: FontWeight.w700, letterSpacing: tamTit * 0.035, color: tenue, decoration: TextDecoration.none)),
          ]),
        ),
      );
    }

    Widget punto(double desde) => Opacity(
          opacity: _seg(t, desde, desde + 0.05),
          child: Padding(padding: EdgeInsets.symmetric(horizontal: tamTit * 0.16), child: Container(width: tamTit * 0.06, height: tamTit * 0.06, decoration: const BoxDecoration(color: _azul, shape: BoxShape.circle))),
        );

    return ColoredBox(
      color: fondo,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorFondo(t: t, c: c, oscuro: oscuro))),
        ...iconos,
        Positioned.fill(child: CustomPaint(painter: _PintorLogo(t: t, c: c, oscuro: oscuro))),
        // «Serie JB»: aparece de izquierda a derecha, con un brillo que lo cruza
        Positioned(
          left: 0,
          right: 0,
          top: yTit,
          child: Opacity(
            opacity: revela > 0 ? 1 : 0,
            child: Transform.translate(
              offset: Offset(0, (1 - revela) * tamTit * 0.25),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) {
                  final x = revela * 1.3 - 0.15;
                  return LinearGradient(colors: const [Colors.white, Colors.white, Colors.transparent], stops: [0, x.clamp(0.0, 1.0), (x + 0.15).clamp(0.0, 1.0)]).createShader(r);
                },
                child: ShaderMask(
                  blendMode: BlendMode.srcATop,
                  shaderCallback: (r) {
                    final x = -0.3 + brillo * 1.6;
                    final a = brillo > 0 && brillo < 1 ? 0.8 : 0.0;
                    return LinearGradient(
                      colors: [Colors.transparent, Colors.white.withValues(alpha: a), Colors.transparent],
                      stops: [(x - 0.1).clamp(0.0, 1.0), x.clamp(0.0, 1.0), (x + 0.1).clamp(0.0, 1.0)],
                    ).createShader(r);
                  },
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Serie '),
                      TextSpan(
                        text: 'JB',
                        style: TextStyle(
                          color: oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                          shadows: [Shadow(color: _azul.withValues(alpha: oscuro ? 0.6 * revela : 0.25 * revela), blurRadius: tamTit * 0.35)],
                        ),
                      ),
                    ]),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Inter', fontSize: tamTit, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -tamTit * 0.03, color: texto, decoration: TextDecoration.none),
                  ),
                ),
              ),
            ),
          ),
        ),
        // «Trabajo · Gastos · Presupuestos · Calendario», cada uno con su ícono
        Positioned(
          left: 8,
          right: 8,
          top: yTit + tamTit * 1.42,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            // (en el celular, en dos renglones: las cuatro en uno quedaban muy chicas)
            child: c.celular
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [chip(0, 0.70), punto(0.725), chip(1, 0.735)]),
                    SizedBox(height: tamTit * 0.18),
                    Row(mainAxisSize: MainAxisSize.min, children: [chip(2, 0.77), punto(0.795), chip(3, 0.805)]),
                  ])
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    chip(0, 0.70),
                    punto(0.725),
                    chip(1, 0.735),
                    punto(0.76),
                    chip(2, 0.77),
                    punto(0.795),
                    chip(3, 0.805),
                  ]),
          ),
        ),
        // firma
        Positioned(
          left: 0,
          right: 0,
          bottom: m * 0.06 + MediaQuery.paddingOf(context).bottom,
          child: Opacity(
            opacity: Curves.easeOut.transform(_seg(t, 0.8, 0.9)) * 0.85,
            child: Text('DE JAVIER BOCCANERA', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Inter', fontSize: math.max(10, m * 0.016), fontWeight: FontWeight.w600, letterSpacing: 2.6, color: tenue, decoration: TextDecoration.none)),
          ),
        ),
      ]),
    );
  }
}

/// Fondo: grilla, resplandor, cables tendiéndose, pulsos de corriente y chispas de llegada.
class _PintorFondo extends CustomPainter {
  _PintorFondo({required this.t, required this.c, required this.oscuro});
  final double t;
  final _Circuito c;
  final bool oscuro;

  @override
  void paint(Canvas canvas, Size size) {
    final m = c.m;
    // 1. grilla tenue
    final grilla = _seg(t, 0.0, 0.14) * (1 - _seg(t, 0.75, 0.95) * 0.6);
    if (grilla > 0) {
      final paso = m * 0.06;
      final pg = Paint()
        ..color = (oscuro ? Colors.white : Colors.black).withValues(alpha: (oscuro ? 0.035 : 0.04) * grilla)
        ..strokeWidth = 1;
      for (var x = (size.width / 2) % paso; x < size.width; x += paso) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), pg);
      }
      for (var y = (size.height / 2) % paso; y < size.height; y += paso) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), pg);
      }
    }
    // 2. resplandor en el centro (late un poco cuando se energiza)
    final nace = Curves.easeOutCubic.transform(_seg(t, 0.0, 0.3));
    final latido = math.sin(_seg(t, 0.55, 0.72) * math.pi);
    if (nace > 0) {
      final r = m * (0.3 + 0.35 * nace + 0.12 * latido);
      canvas.drawCircle(c.centro, r, Paint()..shader = ui.Gradient.radial(c.centro, r, [_azul.withValues(alpha: (oscuro ? 0.26 : 0.14) * nace + 0.12 * latido), _azul.withValues(alpha: 0)]));
    }
    // 3. cables de adorno: se tienden y después corre un pulso chico por cada uno
    final apaga = 1 - _seg(t, 0.62, 0.85) * 0.7;
    final pa = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, m * 0.0018)
      ..strokeJoin = StrokeJoin.round
      ..color = _azul.withValues(alpha: (oscuro ? 0.22 : 0.18) * apaga);
    for (var i = 0; i < c.adornos.length; i++) {
      final cab = c.adornos[i];
      final f = Curves.easeOutCubic.transform(_seg(t, 0.02 + i * 0.012, 0.30 + i * 0.012));
      if (f <= 0) continue;
      canvas.drawPath(cab.hasta(f), pa);
      if (f >= 1) canvas.drawCircle(cab.puntos.last, m * 0.004, Paint()..color = _azul.withValues(alpha: 0.45 * apaga));
      final fp = _seg(t, 0.28 + i * 0.03, 0.52 + i * 0.03);
      if (fp > 0 && fp < 1) _pulso(canvas, cab, fp, m * 0.0045, 0.12, 0.7 * apaga);
    }
    // 4. los cuatro cables principales, más marcados, con el pulso que trae cada app
    final pp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, m * 0.0028)
      ..strokeJoin = StrokeJoin.round
      ..color = _azul.withValues(alpha: (oscuro ? 0.5 : 0.4) * apaga);
    for (var i = 0; i < c.principales.length; i++) {
      final cab = c.principales[i];
      final desde = _salida(i);
      final f = Curves.easeOutCubic.transform(_seg(t, 0.02 + i * 0.025, desde + 0.10));
      if (f <= 0) continue;
      canvas.drawPath(cab.hasta(f), pp);
      for (final q in cab.puntos.skip(1).take(cab.puntos.length - 2)) {
        canvas.drawCircle(q, m * 0.005 * f, Paint()..color = _azul.withValues(alpha: 0.7 * apaga));
      }
      // el pulso va un poco delante del ícono
      final e = Curves.easeInOutCubic.transform(_seg(t, desde, desde + _viaje));
      if (e > 0 && e < 1) _pulso(canvas, cab, math.min(1, e + 0.04), m * 0.008, 0.22, 1);
      // chispa al llegar
      final ch = _seg(t, desde + _viaje, desde + _viaje + 0.1);
      if (ch > 0 && ch < 1) _chispas(canvas, c.llegadas[i], m * 0.09, ch, i * 17);
    }
  }

  /// Un pulso de corriente: un punto brillante con estela por el cable.
  void _pulso(Canvas canvas, _Cable cab, double f, double r, double estela, double alfa) {
    final ini = math.max(0.0, f - estela);
    final tramo = cab.metrica.extractPath(cab.largo * ini, cab.largo * f);
    canvas.drawPath(
      tramo,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 1.2
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(cab.punto(ini), cab.punto(f), [_azul.withValues(alpha: 0), _azulClaro.withValues(alpha: 0.9 * alfa)]),
    );
    final p = cab.punto(f);
    canvas.drawCircle(p, r * 3, Paint()..shader = ui.Gradient.radial(p, r * 3, [_azulClaro.withValues(alpha: 0.6 * alfa), _azul.withValues(alpha: 0)]));
    canvas.drawCircle(p, r * 0.9, Paint()..color = Colors.white.withValues(alpha: alfa));
  }

  /// Chispas que salen de [p]: rayitas que se alejan y se apagan.
  void _chispas(Canvas canvas, Offset p, double alcance, double f, int semilla) {
    final e = Curves.easeOutCubic.transform(f);
    final pc = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.2, alcance * 0.025);
    for (var k = 0; k < 14; k++) {
      final a = _ruido(semilla + k) * math.pi * 2;
      final largo = alcance * (0.5 + 0.5 * _ruido(semilla + k + 50));
      final d = Offset(math.cos(a), math.sin(a));
      final p1 = p + d * largo * e;
      final p0 = p + d * largo * math.max(0, e - 0.25);
      pc.color = Color.lerp(Colors.white, _azulClaro, _ruido(semilla + k + 9))!.withValues(alpha: (1 - f) * 0.95);
      canvas.drawLine(p0, p1, pc);
    }
    canvas.drawCircle(p, alcance * 0.35 * (1 - f), Paint()..shader = ui.Gradient.radial(p, alcance * 0.4, [Colors.white.withValues(alpha: 0.7 * (1 - f)), _azul.withValues(alpha: 0)]));
  }

  @override
  bool shouldRepaint(_PintorFondo o) => o.t != t || o.oscuro != oscuro || o.c != c;
}

/// El logo armándose: las tres tarjetas del logo (Trabajo, Gastos, Presupuestos; el Calendario
/// se funde en el centro) que llegan y se apilan, el cuadro detrás, el rayo que se
/// traza y se enciende, los arcos eléctricos y la onda expansiva.
class _PintorLogo extends CustomPainter {
  _PintorLogo({required this.t, required this.c, required this.oscuro});
  final double t;
  final _Circuito c;
  final bool oscuro;

  static const _gradTarjetas = [
    [Color(0xFF9CA3AF), Color(0xFF52525B)],
    [Color(0xFFF4F4F5), Color(0xFFA1A1AA)],
    [Color(0xFF60A5FA), Color(0xFF1D4ED8)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final aparecen = _seg(t, 0.40, 0.47);
    if (aparecen <= 0) return;
    final k = c.lado / 64;
    final o = c.centro - Offset(c.lado / 2, c.lado / 2);

    // 1. el cuadro oscuro del logo, detrás, con rebote
    final cuadro = _seg(t, 0.46, 0.58);
    if (cuadro > 0) {
      final s = Curves.easeOutBack.transform(cuadro);
      canvas.save();
      canvas.translate(c.centro.dx, c.centro.dy);
      canvas.scale(s);
      canvas.translate(-c.centro.dx, -c.centro.dy);
      final rr = RRect.fromRectAndRadius(o & Size(c.lado, c.lado), Radius.circular(15 * k));
      canvas.drawRRect(rr.shift(Offset(0, 2.2 * k)), Paint()
        ..color = Colors.black.withValues(alpha: oscuro ? 0.5 : 0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * k));
      canvas.drawRRect(rr, Paint()..shader = ui.Gradient.linear(o, o + Offset(c.lado, c.lado), const [Color(0xFF27272A), Color(0xFF000000)]));
      canvas.drawRRect(rr, Paint()..shader = ui.Gradient.radial(o + Offset(26.9 * k, 28.8 * k), 39.7 * k, [_azul.withValues(alpha: 0.30), _azul.withValues(alpha: 0)]));
      canvas.restore();
    }

    // 2. las tres tarjetas: salen de donde llegó cada app y se apilan (atrás la gris oscura)
    for (var i = 0; i < 3; i++) {
      final desde = 0.41 + i * 0.03;
      final e = Curves.easeInOutCubic.transform(_seg(t, desde, desde + 0.14));
      final destino = c.tarjeta(i);
      final tamIcono = c.lado * 0.5;
      final inicio = Rect.fromCenter(center: c.llegadas[i], width: tamIcono * 0.86, height: tamIcono * 0.86);
      final r = Rect.lerp(inicio, destino, e)!;
      final asienta = Curves.easeOutBack.transform(_seg(t, desde + 0.12, desde + 0.2));
      final rect = Rect.fromCenter(center: r.center, width: r.width * (0.96 + 0.04 * asienta), height: r.height * (0.96 + 0.04 * asienta));
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(6 * k + (1 - e) * 4 * k));
      final alfa = aparecen;
      canvas.drawRRect(rr.shift(Offset(0, 1.2 * k)), Paint()
        ..color = Colors.black.withValues(alpha: 0.28 * alfa)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.2 * k));
      canvas.drawRRect(
        rr,
        Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomLeft, [_gradTarjetas[i][0].withValues(alpha: alfa), _gradTarjetas[i][1].withValues(alpha: alfa)]),
      );
      if (i == 2) {
        canvas.drawRRect(rr, Paint()..shader = ui.Gradient.linear(rect.topCenter, rect.center, [Colors.white.withValues(alpha: 0.22 * alfa), Colors.white.withValues(alpha: 0)]));
      }
    }

    // 3. el rayo sobre la tarjeta azul: se traza el contorno y después se llena con un destello
    final traza = _seg(t, 0.56, 0.64);
    if (traza > 0) {
      final rayo = Path()
        ..moveTo(o.dx + 28.8 * k, o.dy + 29 * k)
        ..lineTo(o.dx + 21.8 * k, o.dy + 39 * k)
        ..lineTo(o.dx + 26.3 * k, o.dy + 39 * k)
        ..lineTo(o.dx + 24.8 * k, o.dy + 47 * k)
        ..lineTo(o.dx + 32.2 * k, o.dy + 36.6 * k)
        ..lineTo(o.dx + 27.8 * k, o.dy + 36.6 * k)
        ..close();
      final llena = _seg(t, 0.62, 0.66);
      if (llena < 1) {
        final metrica = rayo.computeMetrics().first;
        canvas.drawPath(
          metrica.extractPath(0, metrica.length * Curves.easeInOut.transform(traza)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4 * k
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white,
        );
      }
      if (llena > 0) {
        // brillo alrededor del rayo cuando se enciende
        final pico = math.sin(_seg(t, 0.62, 0.74) * math.pi);
        canvas.drawPath(rayo, Paint()
          ..color = _azulClaro.withValues(alpha: 0.9 * pico)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k));
        canvas.drawPath(rayo, Paint()..color = Colors.white.withValues(alpha: 0.96 * llena));
      }
    }

    // 4. arcos eléctricos que saltan alrededor del cuadro mientras se enciende
    final arcos = _seg(t, 0.6, 0.74);
    if (arcos > 0 && arcos < 1) {
      final cuadroAct = (t * duracionIntroSerie * 24).floor(); // cambian ~24 veces por segundo
      final pa = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, 1.1 * k)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      for (var a = 0; a < 4; a++) {
        final ang = (a * 90 + 45 + _ruido(cuadroAct + a) * 30) * math.pi / 180;
        final d = Offset(math.cos(ang), math.sin(ang));
        final ini = c.centro + d * c.lado * 0.62;
        final fin = c.centro + d * c.lado * (0.9 + 0.25 * _ruido(cuadroAct * 3 + a));
        final normal = Offset(-d.dy, d.dx);
        final p = Path()..moveTo(ini.dx, ini.dy);
        for (var s = 1; s <= 6; s++) {
          final q = Offset.lerp(ini, fin, s / 6)! + normal * (c.lado * 0.05 * (_ruido(cuadroAct * 7 + a * 11 + s) - 0.5));
          p.lineTo(q.dx, q.dy);
        }
        final alfa = (1 - arcos) * (0.5 + 0.5 * _ruido(cuadroAct + a * 5));
        canvas.drawPath(p, pa
          ..color = _azulClaro.withValues(alpha: alfa)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 * k));
        canvas.drawPath(p, pa
          ..color = Colors.white.withValues(alpha: alfa)
          ..maskFilter = null);
      }
    }

    // 5. destello general y onda expansiva al encenderse
    final flash = _seg(t, 0.62, 0.7);
    if (flash > 0 && flash < 1) {
      canvas.drawRect(Offset.zero & size, Paint()..color = (oscuro ? _azulClaro : _azul).withValues(alpha: 0.12 * math.sin(flash * math.pi)));
    }
    final onda = _seg(t, 0.63, 0.86);
    if (onda > 0 && onda < 1) {
      final e = Curves.easeOutCubic.transform(onda);
      final lado = c.lado * (1 + 1.6 * e);
      final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: c.centro, width: lado, height: lado), Radius.circular(lado * 0.23));
      canvas.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, c.m * 0.005) * (1 - e)
        ..color = _azul.withValues(alpha: 0.7 * (1 - e)));
    }
  }

  @override
  bool shouldRepaint(_PintorLogo o) => o.t != t || o.oscuro != oscuro || o.c != c;
}
