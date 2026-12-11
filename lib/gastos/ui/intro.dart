// =====================================================================================
//  INTRO ANIMADA AL ABRIR LA APP (serie «JB», como el Registro de Trabajo JB y Música JB)
// =====================================================================================
//  Se dibuja ENCIMA de la app mientras arranca (los datos ya están cargados por detrás).
//  Dos versiones, con la temática de la app (plata que entra y sale):
//
//   · CELULAR — «Billetera»: nace un resplandor azul, un aro se dibuja en círculo y se llena por
//     tramos con los colores de las categorías (como la dona de gastos); en el centro la
//     billetera aparece y los dos billetes BAJAN y entran en ella; abajo, «Registro de Gastos JB»
//     y «DE JAVIER BOCCANERA».
//   · PC — «Balance»: de fondo, barras de ingresos (verdes) y gastos (rojas) que crecen en ola,
//     mes a mes, como el resumen del año; en el centro el cuadro del logo con su brillo y los
//     billetes entrando; el título entra deslizándose con un destello que lo atraviesa.
//
//  Dura lo mismo que las otras apps (PC 3,2 s / celular 2,9 s), todo con curvas suaves y un
//  reloj propio que no salta cuadros si el equipo está ocupado al abrir.
//  Tocar la pantalla, hacer clic o apretar cualquier tecla la ADELANTA: se desvanece al instante
//  (0,3 s) y queda la app. Solo se ve al abrir la app (no al volver desde el ícono del reloj ni al
//  arrancar escondida con Windows).
// =====================================================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'estilo.dart';
import 'iconos.dart';

const _azul = Color(0xFF3B82F6);
const _verde = Color(0xFF10B981);
const _rojo = Color(0xFFEF4444);
// colores de las categorías iniciales (la «dona» del aro)
const _tramos = [Color(0xFFF97316), Color(0xFF0EA5E9), Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFF10B981)];

/// Pone la intro encima de [child] hasta que termina (o se adelanta).
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child, this.saltear = false});
  final Widget child;
  /// true = no mostrarla (por ejemplo, la PC arrancó escondida con Windows).
  final bool saltear;
  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  late bool _lista = widget.saltear;
  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (!_lista) Positioned.fill(child: IntroVista(alTerminar: () => setState(() => _lista = true))),
      ]);
}

class IntroVista extends StatefulWidget {
  const IntroVista({super.key, required this.alTerminar, this.celular});
  final VoidCallback alTerminar;
  /// Fuerza una versión (pruebas). Sin valor: según el aparato.
  final bool? celular;
  @override
  State<IntroVista> createState() => _IntroVistaState();
}

class _IntroVistaState extends State<IntroVista> with SingleTickerProviderStateMixin {
  late final bool _pc = !(widget.celular ?? Platform.isAndroid);
  late final double _total = _pc ? 3.2 : 2.9; // segundos
  // Reloj propio: cada cuadro avanza como mucho 1/30 s (si el equipo se traba, espera en vez de
  // saltar cuadros: se ve entera y suave).
  late final Ticker _ticker = createTicker(_tick);
  double _t = 0;
  final _cuadro = ValueNotifier<int>(0);
  final _foco = FocusNode();
  Duration _antes = Duration.zero;
  bool _termino = false;
  /// Adelantada: 0..1 del desvanecimiento rápido (null = no se adelantó).
  double? _adelanto;

  @override
  void initState() {
    super.initState();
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
    _t = (_t + dt / _total).clamp(0.0, 1.0);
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
    if (_adelanto == null && !_termino) _adelanto = 0;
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
    final p = Pal.de(context);
    return Focus(
      focusNode: _foco,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent) _adelantar();
        return KeyEventResult.handled;
      },
      // (Listener y no GestureDetector: reacciona apenas se toca, sin esperar a soltar)
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _adelantar(),
        child: Material(
          type: MaterialType.transparency,
          child: MediaQuery.withNoTextScaling(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _cuadro,
                builder: (context, _) {
                  final t = _t;
                  final salida = Curves.easeInCubic.transform(_seg(t, 0.86, 1));
                  final rapido = _adelanto == null ? 0.0 : Curves.easeOutCubic.transform(_adelanto!);
                  final opac = (1 - salida) * (1 - rapido);
                  return Opacity(
                    opacity: opac.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 1 + salida * 0.1 + rapido * 0.05,
                      child: _pc ? _IntroPC(t: t, p: p) : _IntroCelular(t: t, p: p),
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

/// Fracción 0..1 del tramo [a, b].
double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

Color _fondo(Pal p) => p.oscuro ? const Color(0xFF09090B) : const Color(0xFFFAFAFA);
Color _texto(Pal p) => p.oscuro ? Colors.white : const Color(0xFF18181B);
const _tenue = Color(0xFF71717A);

/// La billetera armándose: el cuerpo aparece (crece un poco) y los billetes BAJAN desde arriba y
/// entran en ella (quedan detrás del cuerpo, asomando como en el logo).
Widget _billeteraAnimada(double t, double lado, {required double desde}) {
  final cuerpo = Curves.easeOutBack.transform(_seg(t, desde, desde + 0.18));
  final billetes = Curves.easeOutCubic.transform(_seg(t, desde + 0.12, desde + 0.34));
  return SizedBox(
    width: lado,
    height: lado,
    child: Stack(clipBehavior: Clip.none, children: [
      Opacity(
        opacity: billetes,
        child: Transform.translate(offset: Offset(0, -lado * 0.42 * (1 - billetes)), child: SvgPicture.string(logoBilletes, width: lado, height: lado)),
      ),
      Opacity(
        opacity: _seg(t, desde, desde + 0.08),
        child: Transform.scale(scale: 0.75 + 0.25 * cuerpo, child: SvgPicture.string(logoCuerpo, width: lado, height: lado)),
      ),
    ]),
  );
}

/// «Registro de Gastos JB»
Widget _titulo(Pal p, double tam, {double ls = -0.5}) => Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'Registro de Gastos '),
        TextSpan(text: 'JB', style: TextStyle(color: p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))),
      ]),
      maxLines: 1,
      style: TextStyle(fontFamily: fuente, fontSize: tam, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: ls, color: _texto(p)),
    );

// ── CELULAR: «BILLETERA» ────────────────────────────────────────────────────

class _IntroCelular extends StatelessWidget {
  const _IntroCelular({required this.t, required this.p});
  final double t;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final lado = math.min(size.width * 0.5, 220.0);
    final titulo = (size.width * 0.075).clamp(22.0, 30.0);
    final centro = Offset(size.width / 2, size.height * 0.4);
    return ColoredBox(
      color: _fondo(p),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorAro(t: t, lado: lado, oscuro: p.oscuro))),
        Positioned(
          left: centro.dx - lado * 0.36,
          top: centro.dy - lado * 0.36,
          child: _billeteraAnimada(t, lado * 0.72, desde: 0.16),
        ),
        Align(
          alignment: const Alignment(0, 0.5),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Revelar(progreso: _seg(t, 0.46, 0.72), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: FittedBox(fit: BoxFit.scaleDown, child: _titulo(p, titulo)))),
            const SizedBox(height: 12),
            Opacity(
              opacity: _seg(t, 0.6, 0.78),
              child: Text('DE JAVIER BOCCANERA',
                  style: TextStyle(
                      fontFamily: fuente,
                      fontSize: (size.width * 0.03).clamp(10.0, 12.0),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6 + 1.4 * Curves.easeOutCubic.transform(_seg(t, 0.6, 0.88)),
                      color: Color.lerp(_tenue, _azul, 0.35))),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Resplandor + aro que se dibuja y se llena por tramos con los colores de las categorías.
class _PintorAro extends CustomPainter {
  _PintorAro({required this.t, required this.lado, required this.oscuro});
  final double t, lado;
  final bool oscuro;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height * 0.4);
    final radio = lado * 0.66;
    // 1. resplandor azul que crece
    final brillo = Curves.easeOutCubic.transform(_seg(t, 0, 0.5));
    final rg = size.shortestSide * (0.3 + 0.45 * brillo);
    canvas.drawCircle(
      centro,
      rg,
      Paint()..shader = RadialGradient(colors: [_azul.withValues(alpha: (oscuro ? 0.32 : 0.18) * brillo), _azul.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: centro, radius: rg)),
    );
    // 2. el aro (fondo), que se dibuja en círculo
    final aro = Curves.easeInOutCubic.transform(_seg(t, 0.04, 0.34));
    final grosor = lado * 0.06;
    canvas.drawArc(Rect.fromCircle(center: centro, radius: radio), -math.pi / 2, 2 * math.pi * aro, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grosor
          ..strokeCap = StrokeCap.round
          ..color = oscuro ? const Color(0xFF27272A) : const Color(0xFFE4E4E7));
    // 3. la «dona»: tramos con los colores de las categorías, uno tras otro (con un respiro entre
    //    tramos, como las porciones de la dona de la app)
    const partes = [0.3, 0.22, 0.18, 0.16, 0.14];
    var a0 = 0.0;
    for (var i = 0; i < partes.length; i++) {
      final k = Curves.easeOutCubic.transform(_seg(t, 0.2 + i * 0.06, 0.4 + i * 0.06));
      final largo = partes[i] - 0.025;
      if (k > 0) {
        canvas.drawArc(Rect.fromCircle(center: centro, radius: radio), -math.pi / 2 + a0 * 2 * math.pi, largo * 2 * math.pi * k, false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = grosor
              ..strokeCap = StrokeCap.round
              ..color = _tramos[i]);
      }
      a0 += partes[i];
    }
    // 4. monedas que caen hacia la billetera (tres, una tras otra)
    for (var i = 0; i < 3; i++) {
      final k = _seg(t, 0.38 + i * 0.07, 0.56 + i * 0.07);
      if (k <= 0 || k >= 1) continue;
      final y = centro.dy - lado * 0.95 + lado * 0.8 * Curves.easeInQuad.transform(k);
      final x = centro.dx + (i - 1) * lado * 0.16;
      final r = lado * 0.05;
      final alfa = (1 - _seg(k, 0.75, 1));
      canvas.drawCircle(Offset(x, y), r, Paint()..color = const Color(0xFFFBBF24).withValues(alpha: alfa));
      canvas.drawCircle(
          Offset(x, y),
          r * 0.6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.25
            ..color = const Color(0xFFB45309).withValues(alpha: 0.6 * alfa));
    }
  }

  @override
  bool shouldRepaint(_PintorAro o) => o.t != t || o.oscuro != oscuro;
}

// ── PC: «BALANCE» ───────────────────────────────────────────────────────────

class _IntroPC extends StatelessWidget {
  const _IntroPC({required this.t, required this.p});
  final double t;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final lado = math.min(size.height * 0.22, 180.0);
    final logoIn = Curves.easeOutBack.transform(_seg(t, 0.16, 0.44));
    final tituloIn = Curves.easeOutCubic.transform(_seg(t, 0.36, 0.62));
    return ColoredBox(
      color: _fondo(p),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorBarras(t: t, oscuro: p.oscuro, fondo: _fondo(p)))),
        Center(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            // el cuadro del logo (como el de la cabecera), con su brillo; adentro la billetera se arma
            Opacity(
              opacity: _seg(t, 0.14, 0.26),
              child: Transform.scale(
                scale: 0.7 + 0.3 * logoIn.clamp(0.0, 1.1),
                child: Container(
                  width: lado,
                  height: lado,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(lado * 0.26),
                    gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF27272A), Color(0xFF09090B)]),
                    border: Border.all(color: const Color(0x803F3F46)),
                    boxShadow: [BoxShadow(color: _azul.withValues(alpha: 0.5 * logoIn.clamp(0.0, 1.0)), blurRadius: 70, spreadRadius: 2)],
                  ),
                  child: Center(child: _billeteraAnimada(t, lado * 0.66, desde: 0.22)),
                ),
              ),
            ),
            SizedBox(width: 36 * tituloIn),
            ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: tituloIn,
                child: Opacity(
                  opacity: tituloIn,
                  child: Transform.translate(
                    offset: Offset(-40 * (1 - tituloIn), 0),
                    child: _Destello(
                      progreso: _seg(t, 0.56, 0.86),
                      oscuro: p.oscuro,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        _titulo(p, lado * 0.36, ls: -1.5),
                        SizedBox(height: lado * 0.09),
                        Text('DE JAVIER BOCCANERA  •  GASTOS E IMPORTES  •  SIN ANUNCIOS',
                            style: TextStyle(fontFamily: fuente, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 3, color: Color.lerp(_tenue, _azul, 0.4))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// De fondo: el balance del año. Por cada mes, una barra verde (ingresos) y una roja (gastos) que
/// crecen en ola de izquierda a derecha; alturas fijas (no son datos reales).
class _PintorBarras extends CustomPainter {
  _PintorBarras({required this.t, required this.oscuro, required this.fondo});
  final double t;
  final bool oscuro;
  final Color fondo;

  static const _ingresos = [0.62, 0.7, 0.58, 0.75, 0.66, 0.8, 0.72, 0.68, 0.85, 0.74, 0.78, 0.9];
  static const _gastos = [0.48, 0.55, 0.62, 0.44, 0.58, 0.5, 0.66, 0.52, 0.6, 0.57, 0.63, 0.7];

  @override
  void paint(Canvas canvas, Size size) {
    const meses = 12;
    final ancho = math.min(size.width * 0.86, 1400.0);
    final altoMax = size.height * 0.62;
    final base = size.height * 0.84;
    final paso = ancho / meses;
    final izq = (size.width - ancho) / 2;
    final barra = paso * 0.26;
    final apaga = _seg(t, 0.78, 0.96);
    // línea base
    final lineaK = Curves.easeOutCubic.transform(_seg(t, 0, 0.25));
    canvas.drawLine(Offset(izq, base), Offset(izq + ancho * lineaK, base),
        Paint()
          ..strokeWidth = 1.2
          ..color = (oscuro ? const Color(0xFF27272A) : const Color(0xFFE4E4E7)).withValues(alpha: 1 - apaga));
    for (var m = 0; m < meses; m++) {
      final frente = Curves.easeOutCubic.transform(_seg(t, 0.04 + m * 0.035, 0.3 + m * 0.035));
      if (frente <= 0) continue;
      final x = izq + m * paso + paso / 2;
      for (final (k, alto, color) in [(-1, _ingresos[m], _verde), (1, _gastos[m], _rojo)]) {
        final h = altoMax * alto * frente;
        final r = Rect.fromLTWH(x + (k < 0 ? -barra - 2 : 2), base - h, barra, h);
        canvas.drawRRect(RRect.fromRectAndCorners(r, topLeft: Radius.circular(barra * 0.35), topRight: Radius.circular(barra * 0.35)),
            Paint()..color = color.withValues(alpha: (oscuro ? 0.55 : 0.45) * (1 - apaga)));
      }
    }
    // viñeta: el centro (logo y título) resalta
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = RadialGradient(radius: 0.75, colors: [fondo.withValues(alpha: 0.9), fondo.withValues(alpha: 0.4), fondo.withValues(alpha: 0.9)], stops: const [0, 0.55, 1]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_PintorBarras o) => o.t != t || o.oscuro != oscuro;
}

// ── PIEZAS COMUNES ──────────────────────────────────────────────────────────

/// El texto aparece de izquierda a derecha con un borde suave, subiendo apenas.
class _Revelar extends StatelessWidget {
  const _Revelar({required this.progreso, required this.child});
  final double progreso;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final k = Curves.easeOutCubic.transform(progreso);
    if (k <= 0) return Opacity(opacity: 0, child: child);
    final borde = -0.25 + k * 1.5;
    return Transform.translate(
      offset: Offset(0, 10 * (1 - k)),
      child: k >= 1
          ? child
          : ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(colors: const [Colors.black, Colors.transparent], stops: [(borde - 0.25).clamp(0.0, 1.0), borde.clamp(0.0, 1.0)]).createShader(r),
              child: child,
            ),
    );
  }
}

/// Destello que atraviesa el título de izquierda a derecha.
class _Destello extends StatelessWidget {
  const _Destello({required this.progreso, required this.oscuro, required this.child});
  final double progreso;
  final bool oscuro;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (progreso <= 0 || progreso >= 1) return child;
    final c = -0.3 + progreso * 1.6;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (r) => LinearGradient(
        colors: [Colors.transparent, (oscuro ? Colors.white : _azul).withValues(alpha: 0.85), Colors.transparent],
        stops: [(c - 0.15).clamp(0.0, 1.0), c.clamp(0.0, 1.0), (c + 0.15).clamp(0.0, 1.0)],
      ).createShader(r),
      child: child,
    );
  }
}
