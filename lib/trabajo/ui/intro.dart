// =====================================================================================
//  INTRO ANIMADA AL ABRIR LA APP (serie «JB», como la de Música JB)
// =====================================================================================
//  Se dibuja ENCIMA de la app mientras arranca (los datos ya están cargados por detrás).
//  Dos versiones:
//
//   · CELULAR — «Jornada»: nace un resplandor azul, un reloj se dibuja en círculo y su aro se
//     llena con los colores de los entornos (como las jornadas de un día); en el centro caen
//     las tres capas del logo una sobre otra; abajo aparece «Registro de Trabajo JB».
//   · PC — «Agenda»: de fondo, un calendario se va llenando de jornadas en ola (puntitos con
//     los colores de los entornos); en el centro el logo se arma capa por capa con su brillo y
//     el título entra deslizándose, con un destello que lo atraviesa.
//
//  Dura lo mismo que la de Música JB (PC 3,2 s / celular 2,9 s), pero más fluida: todo
//  pintado en un solo lienzo, curvas suaves y sin saltos si el equipo está ocupado al abrir.
//  Tocar la pantalla, hacer clic o apretar cualquier tecla la ADELANTA: se desvanece al
//  instante (0,3 s) y queda la app.
//  Solo se ve al abrir la app (no al volver desde el ícono del reloj ni al arrancar escondida
//  con Windows).
// =====================================================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'estilo.dart';

const _azul = Color(0xFF3B82F6);
const _verde = Color(0xFF10B981);
const _naranja = Color(0xFFF59E0B);
const _capaMedia = Color(0xFF9CA3AF);
const _capaAbajo = Color(0xFF4B5563);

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
  late final double _total = _pc ? 3.2 : 2.9; // segundos (igual que Música JB)
  // Reloj propio: cada cuadro avanza como mucho 1/30 s. Si el equipo se traba al abrir, la intro
  // espera en vez de saltar cuadros (así se ve entera y suave).
  late final Ticker _ticker = createTicker(_tick);
  double _t = 0;
  final _cuadro = ValueNotifier<int>(0); // (avisa que hay que redibujar)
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
          // La intro se dibuja a medida de la pantalla: no sigue el tamaño de letra del sistema.
          child: MediaQuery.withNoTextScaling(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _cuadro,
                builder: (context, _) {
                  final t = _t;
                  // salida: acercamiento suave + fundido en el último 14 % (o rápido si se adelantó)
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
Color _tenue(Pal p) => p.oscuro ? const Color(0xFF71717A) : const Color(0xFF71717A);

// ── LOGO: las tres capas, cayendo una sobre otra ─────────────────────────────

/// Dibuja el logo (mismo trazo que LogoCapas, en un cuadro de 24 unidades) con cada capa
/// entrando desde arriba: [k] 0..1 por capa (abajo, medio, arriba).
void _logo(Canvas c, Offset centro, double lado, List<double> k) {
  final u = lado / 24;
  Offset q(double x, double y) => centro + Offset((x - 12) * u, (y - 12) * u);
  final grosor = 2 * u;
  void capa(List<Offset> pts, Color color, double kk, {bool relleno = false, bool cerrar = false}) {
    if (kk <= 0) return;
    final caida = (1 - kk) * -6 * u; // baja desde un poco más arriba
    final path = Path()..moveTo(pts[0].dx, pts[0].dy + caida);
    for (final pt in pts.skip(1)) {
      path.lineTo(pt.dx, pt.dy + caida);
    }
    if (cerrar) path.close();
    final alfa = kk.clamp(0.0, 1.0);
    if (relleno) c.drawPath(path, Paint()..color = color.withValues(alpha: 0.2 * alfa));
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = grosor
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: alfa),
    );
  }

  capa([q(2, 17), q(12, 22), q(22, 17)], _capaAbajo, k[0]);
  capa([q(2, 12), q(12, 17), q(22, 12)], _capaMedia, k[1]);
  capa([q(12, 2), q(2, 7), q(12, 12), q(22, 7)], _azul, k[2], relleno: true, cerrar: true);
}

List<double> _capas(double t, double desde, double paso, double dura) =>
    [for (var i = 0; i < 3; i++) Curves.easeOutBack.transform(_seg(t, desde + i * paso, desde + i * paso + dura)).clamp(0.0, 1.15)];

/// «Registro de Trabajo JB»
Widget _titulo(Pal p, double tam, {double ls = -0.5}) => Text.rich(
      TextSpan(children: [
        TextSpan(text: 'Registro de Trabajo '),
        TextSpan(text: 'JB', style: TextStyle(color: p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))),
      ]),
      maxLines: 1,
      style: TextStyle(fontFamily: fuente, fontSize: tam, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: ls, color: _texto(p)),
    );

// ── CELULAR: «JORNADA» ──────────────────────────────────────────────────────

class _IntroCelular extends StatelessWidget {
  const _IntroCelular({required this.t, required this.p});
  final double t;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final lado = math.min(size.width * 0.5, 220.0);
    final titulo = (size.width * 0.075).clamp(22.0, 30.0);
    return ColoredBox(
      color: _fondo(p),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorReloj(t: t, lado: lado, oscuro: p.oscuro))),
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
                      color: Color.lerp(_tenue(p), _azul, 0.35))),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _PintorReloj extends CustomPainter {
  _PintorReloj({required this.t, required this.lado, required this.oscuro});
  final double t, lado;
  final bool oscuro;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height * 0.4);
    final radio = lado * 0.62;
    // 1. resplandor azul que crece
    final brillo = Curves.easeOutCubic.transform(_seg(t, 0, 0.5));
    final rg = size.shortestSide * (0.3 + 0.45 * brillo);
    canvas.drawCircle(
      centro,
      rg,
      Paint()..shader = RadialGradient(colors: [_azul.withValues(alpha: (oscuro ? 0.32 : 0.18) * brillo), _azul.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: centro, radius: rg)),
    );
    // 2. el aro del reloj (fondo) y sus 12 marcas, que aparecen una tras otra
    final aro = Curves.easeInOutCubic.transform(_seg(t, 0.04, 0.34));
    final base = oscuro ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    canvas.drawArc(Rect.fromCircle(center: centro, radius: radio), -math.pi / 2, 2 * math.pi * aro, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = lado * 0.045
          ..strokeCap = StrokeCap.round
          ..color = base);
    for (var i = 0; i < 12; i++) {
      final k = _seg(t, 0.08 + i * 0.018, 0.16 + i * 0.018);
      if (k <= 0) continue;
      final a = -math.pi / 2 + i * math.pi / 6;
      final largo = (i % 3 == 0 ? 0.11 : 0.06) * lado;
      final r1 = radio + lado * 0.09, r2 = r1 + largo * k;
      canvas.drawLine(centro + Offset(math.cos(a), math.sin(a)) * r1, centro + Offset(math.cos(a), math.sin(a)) * r2,
          Paint()
            ..strokeWidth = (i % 3 == 0 ? 3.0 : 2.0)
            ..strokeCap = StrokeCap.round
            ..color = (oscuro ? const Color(0xFF52525B) : const Color(0xFFA1A1AA)).withValues(alpha: k));
    }
    // 3. las «jornadas del día»: tramos del aro con los colores de los entornos
    const tramos = [(0.02, 0.27, _azul), (0.33, 0.55, _verde), (0.61, 0.9, _naranja)];
    for (var i = 0; i < tramos.length; i++) {
      final (a0, a1, color) = tramos[i];
      final k = Curves.easeOutCubic.transform(_seg(t, 0.22 + i * 0.08, 0.42 + i * 0.08));
      if (k <= 0) continue;
      canvas.drawArc(Rect.fromCircle(center: centro, radius: radio), -math.pi / 2 + a0 * 2 * math.pi, (a1 - a0) * 2 * math.pi * k, false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = lado * 0.045
            ..strokeCap = StrokeCap.round
            ..color = color);
    }
    // 4. el logo en el centro, capa por capa
    _logo(canvas, centro, lado * 0.62, _capas(t, 0.16, 0.08, 0.2));
  }

  @override
  bool shouldRepaint(_PintorReloj o) => o.t != t || o.oscuro != oscuro;
}

// ── PC: «AGENDA» ─────────────────────────────────────────────────────────────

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
        Positioned.fill(child: CustomPaint(painter: _PintorAgenda(t: t, oscuro: p.oscuro, fondo: _fondo(p)))),
        Center(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            // el cuadro del logo (como el de la cabecera), con su brillo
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
                  child: CustomPaint(painter: _PintorLogo(capas: _capas(t, 0.22, 0.07, 0.18))),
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
                        Text('DE JAVIER BOCCANERA  •  SIN ANUNCIOS  •  SIN INTERNET',
                            style: TextStyle(fontFamily: fuente, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 3, color: Color.lerp(_tenue(p), _azul, 0.4))),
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

class _PintorLogo extends CustomPainter {
  _PintorLogo({required this.capas});
  final List<double> capas;
  @override
  void paint(Canvas canvas, Size size) => _logo(canvas, size.center(Offset.zero), size.shortestSide * 0.56, capas);
  @override
  bool shouldRepaint(_PintorLogo o) => true;
}

/// De fondo: un calendario que se va llenando de jornadas en ola (de izquierda a derecha).
class _PintorAgenda extends CustomPainter {
  _PintorAgenda({required this.t, required this.oscuro, required this.fondo});
  final double t;
  final bool oscuro;
  final Color fondo;

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 14, filas = 6;
    final celda = math.min(size.width / (cols + 1), size.height / (filas + 1.5));
    final ancho = celda * cols, alto = celda * filas;
    final origen = Offset((size.width - ancho) / 2, (size.height - alto) / 2);
    final apaga = _seg(t, 0.78, 0.96);
    final borde = oscuro ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    const colores = [_azul, _verde, _naranja];
    for (var f = 0; f < filas; f++) {
      for (var c = 0; c < cols; c++) {
        // la ola entra en diagonal
        final frente = _seg(t, 0.02 + (c + f * 0.6) * 0.018, 0.2 + (c + f * 0.6) * 0.018);
        if (frente <= 0) continue;
        final k = Curves.easeOutCubic.transform(frente) * (1 - apaga);
        final r = Rect.fromLTWH(origen.dx + c * celda, origen.dy + f * celda, celda, celda).deflate(celda * 0.08);
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(celda * 0.18)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = borde.withValues(alpha: k));
        // algunos días tienen jornada: un puntito con el color del entorno (patrón fijo)
        final h = (c * 7 + f * 13) % 10;
        if (h < 6) {
          final color = colores[(c + f * 2) % 3];
          final kk = Curves.easeOutBack.transform(_seg(frente, 0.35, 1)).clamp(0.0, 1.2) * (1 - apaga);
          canvas.drawCircle(r.center, celda * 0.11 * kk, Paint()..color = color.withValues(alpha: 0.85 * (1 - apaga)));
        }
      }
    }
    // viñeta: el centro (logo y título) resalta
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = RadialGradient(radius: 0.75, colors: [fondo.withValues(alpha: 0.92), fondo.withValues(alpha: 0.55), fondo.withValues(alpha: 0.95)], stops: const [0, 0.55, 1]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_PintorAgenda o) => o.t != t || o.oscuro != oscuro;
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
