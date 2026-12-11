// =====================================================================================
//  INTRO ANIMADA AL ABRIR LA APP (serie «JB», como el Registro de Trabajo y el de Gastos)
// =====================================================================================
//  Se dibuja ENCIMA de la app mientras arranca (el presupuesto ya está cargado por detrás).
//  Dos versiones, con la temática de la app (armar un presupuesto de trabajo):
//
//   · PC — «Presupuesto»: de fondo, los renglones de una planilla que se trazan de arriba abajo;
//     en el centro el cuadro del logo con su brillo, y adentro la hoja SE ARMA: sube, se dobla la
//     esquina, se escriben los renglones y aparece el total. El título entra deslizándose con un
//     destello, y abajo un TOTAL que cuenta hasta su monto, como al cargar los ítems.
//   · CELULAR — «Hoja»: nace un resplandor azul y sube una hoja de presupuesto en blanco; se
//     escriben el título, las bandas y los ítems (cada uno con su precio a la derecha), entra la
//     franja negra del TOTAL y el logo cae como un sello en la esquina. Abajo, «Presupuestos JB»
//     y «DE JAVIER BOCCANERA».
//
//  Dura lo mismo que las otras apps (PC 3,2 s / celular 2,9 s), con curvas suaves y un reloj
//  propio que no salta cuadros si el equipo está ocupado al abrir.
//  Tocar la pantalla, hacer clic o apretar cualquier tecla la ADELANTA: se desvanece al instante
//  (0,3 s) y queda la app.
// =====================================================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../datos/presupuesto.dart' show fmtMoney;
import 'estilo.dart';
import 'iconos.dart';

const _azul = Color(0xFF3B82F6);
const _tinta = Color(0xFF18181B);

/// Pone la intro encima de [child] hasta que termina (o se adelanta).
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child, this.saltear = false});
  final Widget child;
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
  const IntroVista({super.key, required this.alTerminar, this.celular, this.fijo});
  final VoidCallback alTerminar;
  /// Fuerza una versión (pruebas). Sin valor: según el aparato.
  final bool? celular;
  /// Pruebas (capturas cuadro por cuadro): dibuja quieta en ese momento (0..1).
  final double? fijo;
  @override
  State<IntroVista> createState() => _IntroVistaState();
}

class _IntroVistaState extends State<IntroVista> with SingleTickerProviderStateMixin {
  late final bool _pc = !(widget.celular ?? Platform.isAndroid);
  late final double _total = _pc ? 3.2 : 2.9; // segundos
  late final Ticker _ticker = createTicker(_tick);
  double _t = 0;
  final _cuadro = ValueNotifier<int>(0);
  final _foco = FocusNode();
  Duration _antes = Duration.zero;
  bool _termino = false;
  double? _adelanto;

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
    final p = Pal.de(context);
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
Color _texto(Pal p) => p.oscuro ? Colors.white : _tinta;
const _tenue = Color(0xFF71717A);

/// La hoja del logo armándose por partes, a partir de [desde] (fracción de la intro).
Widget _logoArmandose(double t, double lado, {required double desde, bool sombra = true}) => SizedBox(
      width: lado,
      height: lado,
      child: CustomPaint(
        painter: PintorLogo(
          hoja: _seg(t, desde, desde + 0.16),
          doblez: _seg(t, desde + 0.1, desde + 0.2),
          renglones: _seg(t, desde + 0.14, desde + 0.32),
          total: _seg(t, desde + 0.28, desde + 0.4),
          sombra: sombra,
        ),
      ),
    );

/// «Presupuestos JB»
Widget _titulo(Pal p, double tam, {double ls = -0.5}) => Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'Presupuestos '),
        TextSpan(text: 'JB', style: TextStyle(color: p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))),
      ]),
      maxLines: 1,
      style: TextStyle(fontFamily: fuente, fontSize: tam, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: ls, color: _texto(p)),
    );

// ── PC: «PRESUPUESTO» ───────────────────────────────────────────────────────

class _IntroPC extends StatelessWidget {
  const _IntroPC({required this.t, required this.p});
  final double t;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final lado = math.min(size.height * 0.22, 180.0);
    final logoIn = Curves.easeOutBack.transform(_seg(t, 0.12, 0.4));
    final tituloIn = Curves.easeOutCubic.transform(_seg(t, 0.34, 0.6));
    final totalIn = Curves.easeOutCubic.transform(_seg(t, 0.5, 0.64));
    final cuenta = Curves.easeOutCubic.transform(_seg(t, 0.52, 0.8));
    return ColoredBox(
      color: _fondo(p),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorPlanilla(t: t, oscuro: p.oscuro, fondo: _fondo(p)))),
        Center(
          // (en una ventana angosta todo se achica para entrar, sin cortarse)
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
            // el cuadro del logo (como el de la cabecera), con su brillo; adentro se arma la hoja
            Opacity(
              opacity: _seg(t, 0.1, 0.22),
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
                  child: Center(child: _logoArmandose(t, lado * 0.7, desde: 0.18)),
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
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      _Destello(progreso: _seg(t, 0.56, 0.86), oscuro: p.oscuro, child: _titulo(p, lado * 0.36, ls: -1.5)),
                      SizedBox(height: lado * 0.09),
                      Text('DE JAVIER BOCCANERA  •  PRESUPUESTOS DE TRABAJO  •  SIN ANUNCIOS',
                          style: TextStyle(fontFamily: fuente, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 3, color: Color.lerp(_tenue, _azul, 0.4))),
                      SizedBox(height: lado * 0.16),
                      // el TOTAL que cuenta hasta su monto (como al ir cargando los ítems)
                      Opacity(
                        opacity: totalIn,
                        child: Transform.translate(
                          offset: Offset(0, 8 * (1 - totalIn)),
                          child: Container(
                            color: p.oscuro ? Colors.white : _tinta,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                              Text('TOTAL', style: TextStyle(fontFamily: fuente, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: p.oscuro ? _tinta : Colors.white)),
                              const SizedBox(width: 28),
                              SizedBox(
                                width: 128,
                                child: Text(fmtMoney((248500 * cuenta / 100).round() * 100.0),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(fontFamily: fuente, fontSize: 18, fontWeight: FontWeight.w800, color: p.oscuro ? _tinta : Colors.white, fontFeatures: const [FontFeature.tabularFigures()])),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// De fondo: los renglones de una planilla (encabezado oscuro, filas y columnas) que se trazan
/// de arriba abajo, y una viñeta para que resalte el centro.
class _PintorPlanilla extends CustomPainter {
  _PintorPlanilla({required this.t, required this.oscuro, required this.fondo});
  final double t;
  final bool oscuro;
  final Color fondo;

  @override
  void paint(Canvas canvas, Size size) {
    final ancho = math.min(size.width * 0.86, 1400.0);
    final izq = (size.width - ancho) / 2;
    final arriba = size.height * 0.1, alto = size.height * 0.8;
    const filas = 14;
    final paso = alto / filas;
    final apaga = 1 - _seg(t, 0.78, 0.96);
    final linea = (oscuro ? const Color(0xFF27272A) : const Color(0xFFE4E4E7)).withValues(alpha: apaga);
    // encabezado de la tabla (franja), que se despliega de izquierda a derecha
    final enc = Curves.easeOutCubic.transform(_seg(t, 0, 0.22));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(izq, arriba, ancho * enc, paso * 0.7), const Radius.circular(4)),
        Paint()..color = (oscuro ? const Color(0xFF1C1C1F) : const Color(0xFFEDEDF0)).withValues(alpha: apaga));
    // filas: se trazan una tras otra, como renglones que se van escribiendo
    for (var i = 1; i <= filas; i++) {
      final k = Curves.easeOutCubic.transform(_seg(t, 0.03 + i * 0.022, 0.24 + i * 0.022));
      if (k <= 0) continue;
      final y = arriba + i * paso;
      canvas.drawLine(Offset(izq, y), Offset(izq + ancho * k, y), Paint()
        ..strokeWidth = 1
        ..color = linea);
      // «texto» de la fila (barritas tenues) y el precio a la derecha
      final tx = Curves.easeOutCubic.transform(_seg(t, 0.1 + i * 0.022, 0.34 + i * 0.022));
      if (tx > 0) {
        final c = (oscuro ? const Color(0xFF232327) : const Color(0xFFE9E9EC)).withValues(alpha: apaga);
        final w1 = ancho * (0.18 + 0.14 * ((i * 37) % 7) / 7);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(izq + ancho * 0.06, y - paso * 0.55, w1 * tx, paso * 0.16), const Radius.circular(3)), Paint()..color = c);
        final w2 = ancho * 0.07;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(izq + ancho * 0.97 - w2 * tx, y - paso * 0.55, w2 * tx, paso * 0.16), const Radius.circular(3)), Paint()..color = c);
      }
    }
    // columnas (ID | descripción | cantidad | precio | total)
    final col = Curves.easeOutCubic.transform(_seg(t, 0.06, 0.4));
    for (final f in [0.04, 0.62, 0.74, 0.86]) {
      final x = izq + ancho * f;
      canvas.drawLine(Offset(x, arriba), Offset(x, arriba + alto * col), Paint()
        ..strokeWidth = 1
        ..color = linea);
    }
    // viñeta: el centro (logo y título) resalta
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = RadialGradient(radius: 0.75, colors: [fondo.withValues(alpha: 0.94), fondo.withValues(alpha: 0.45), fondo.withValues(alpha: 0.92)], stops: const [0, 0.55, 1]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_PintorPlanilla o) => o.t != t || o.oscuro != oscuro;
}

// ── CELULAR: «HOJA» ─────────────────────────────────────────────────────────

class _IntroCelular extends StatelessWidget {
  const _IntroCelular({required this.t, required this.p});
  final double t;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final ancho = math.min(size.width * 0.62, 260.0);
    final alto = ancho * 1.32;
    final titulo = (size.width * 0.08).clamp(22.0, 32.0);
    final centro = Offset(size.width / 2, size.height * 0.4);
    final sube = Curves.easeOutCubic.transform(_seg(t, 0.04, 0.26));
    final sello = Curves.easeOutBack.transform(_seg(t, 0.56, 0.7));
    final lado = ancho * 0.36;
    return ColoredBox(
      color: _fondo(p),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _PintorResplandor(t: t, centro: centro, oscuro: p.oscuro))),
        // la hoja del presupuesto escribiéndose
        Positioned(
          left: centro.dx - ancho / 2,
          top: centro.dy - alto / 2 + 40 * (1 - sube),
          child: Opacity(
            opacity: _seg(t, 0.04, 0.16),
            child: SizedBox(width: ancho, height: alto, child: CustomPaint(painter: _PintorHojaEnBlanco(t: t, oscuro: p.oscuro))),
          ),
        ),
        // el logo cae como un SELLO en la esquina de la hoja
        if (sello > 0)
          Positioned(
            left: centro.dx + ancho / 2 - lado * 0.72,
            top: centro.dy - alto / 2 - lado * 0.3,
            child: Opacity(
              opacity: _seg(t, 0.56, 0.62),
              child: Transform.rotate(
                angle: -0.12 * (1 - sello) + 0.08,
                child: Transform.scale(
                  scale: 1.6 - 0.6 * sello,
                  child: Container(
                    width: lado,
                    height: lado,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(lado * 0.26),
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF27272A), Color(0xFF09090B)]),
                      border: Border.all(color: const Color(0x803F3F46)),
                      boxShadow: [BoxShadow(color: _azul.withValues(alpha: 0.45 * sello.clamp(0.0, 1.0)), blurRadius: 30), const BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 6))],
                    ),
                    child: Center(child: SizedBox(width: lado * 0.7, height: lado * 0.7, child: CustomPaint(painter: PintorLogo()))),
                  ),
                ),
              ),
            ),
          ),
        Align(
          alignment: const Alignment(0, 0.66),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Revelar(progreso: _seg(t, 0.5, 0.74), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: FittedBox(fit: BoxFit.scaleDown, child: _titulo(p, titulo)))),
            const SizedBox(height: 12),
            Opacity(
              opacity: _seg(t, 0.62, 0.8),
              child: Text('DE JAVIER BOCCANERA',
                  style: TextStyle(
                      fontFamily: fuente,
                      fontSize: (size.width * 0.03).clamp(10.0, 12.0),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6 + 1.4 * Curves.easeOutCubic.transform(_seg(t, 0.62, 0.9)),
                      color: Color.lerp(_tenue, _azul, 0.35))),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _PintorResplandor extends CustomPainter {
  _PintorResplandor({required this.t, required this.centro, required this.oscuro});
  final double t;
  final Offset centro;
  final bool oscuro;
  @override
  void paint(Canvas canvas, Size size) {
    final brillo = Curves.easeOutCubic.transform(_seg(t, 0, 0.5));
    final rg = size.shortestSide * (0.35 + 0.45 * brillo);
    canvas.drawCircle(
      centro,
      rg,
      Paint()..shader = RadialGradient(colors: [_azul.withValues(alpha: (oscuro ? 0.3 : 0.16) * brillo), _azul.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: centro, radius: rg)),
    );
  }

  @override
  bool shouldRepaint(_PintorResplandor o) => o.t != t || o.oscuro != oscuro;
}

/// Una hoja de presupuesto en miniatura (la misma forma de la vista previa) que se va escribiendo:
/// título y regla, las dos bandas (electricista | cliente) con sus renglones, el encabezado negro
/// de la tabla, los ítems con su precio y la franja negra del TOTAL.
class _PintorHojaEnBlanco extends CustomPainter {
  _PintorHojaEnBlanco({required this.t, required this.oscuro});
  final double t;
  final bool oscuro;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final papel = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(w * 0.03));
    canvas.drawRRect(papel.shift(const Offset(0, 10)), Paint()
      ..color = Color.fromRGBO(0, 0, 0, oscuro ? 0.5 : 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    canvas.drawRRect(papel, Paint()..color = Colors.white);
    final m = w * 0.09; // margen
    final cw = w - 2 * m;
    final tinta = Paint()..color = _tinta;
    final gris = Paint()..color = const Color(0xFFE4E4E7);
    final banda = Paint()..color = const Color(0xFFF4F4F5);
    final texto = Paint()..color = const Color(0xFFD4D4D8);
    double k(double a, double b) => Curves.easeOutCubic.transform(_seg(t, a, b));
    RRect barra(double x, double y, double ancho, double alto) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ancho, alto), Radius.circular(alto / 2));

    // título «PRESUPUESTO», fecha a la derecha y la regla gruesa
    var y = h * 0.07;
    final k1 = k(0.14, 0.26);
    canvas.drawRRect(barra(m, y, cw * 0.5 * k1, h * 0.035), tinta);
    canvas.drawRRect(barra(m + cw - cw * 0.18 * k1, y + h * 0.008, cw * 0.18 * k1, h * 0.022), Paint()..color = const Color(0xFF71717A));
    y += h * 0.06;
    canvas.drawRect(Rect.fromLTWH(m, y, cw * k(0.16, 0.3), h * 0.008), tinta);
    // las dos bandas (electricista | cliente) con tres renglones cada una
    y += h * 0.04;
    final mitad = (cw - w * 0.04) / 2;
    for (final (i, x) in [m, m + mitad + w * 0.04].indexed) {
      final kb = k(0.2 + i * 0.03, 0.32 + i * 0.03);
      canvas.drawRect(Rect.fromLTWH(x, y, mitad * kb, h * 0.03), banda);
      for (var r = 0; r < 3; r++) {
        final kr = k(0.24 + i * 0.03 + r * 0.025, 0.34 + i * 0.03 + r * 0.025);
        canvas.drawRRect(barra(x + w * 0.015, y + h * (0.05 + r * 0.035), mitad * (0.82 - r * 0.14) * kr, h * 0.014), texto);
      }
    }
    // tabla: encabezado negro y cuatro ítems (descripción + precio a la derecha)
    y += h * 0.2;
    final ke = k(0.3, 0.4);
    canvas.drawRect(Rect.fromLTWH(m, y, cw * ke, h * 0.045), tinta);
    y += h * 0.045;
    const largos = [0.42, 0.56, 0.36, 0.48];
    for (var i = 0; i < 4; i++) {
      final ki = k(0.34 + i * 0.04, 0.46 + i * 0.04);
      if (ki <= 0) continue;
      final fy = y + i * h * 0.06;
      if (i.isOdd) canvas.drawRect(Rect.fromLTWH(m, fy, cw, h * 0.06), Paint()..color = const Color(0xFFFAFAFA).withValues(alpha: ki));
      canvas.drawRRect(barra(m + w * 0.02, fy + h * 0.022, cw * largos[i] * ki, h * 0.016), Paint()..color = const Color(0xFFA1A1AA));
      final pw = cw * 0.16;
      canvas.drawRRect(barra(m + cw - w * 0.02 - pw * ki, fy + h * 0.022, pw * ki, h * 0.016), Paint()..color = const Color(0xFF52525B));
      canvas.drawRect(Rect.fromLTWH(m, fy + h * 0.06 - 1, cw * ki, 1), gris);
    }
    // franja negra del TOTAL (entra desde la derecha) con el monto en blanco
    y += 4 * h * 0.06 + h * 0.012;
    final kt = Curves.easeOutBack.transform(_seg(t, 0.5, 0.62));
    final tw = cw * 0.52;
    if (kt > 0) {
      final ancho = tw * kt.clamp(0.0, 1.05);
      canvas.drawRect(Rect.fromLTWH(m + cw - ancho, y, ancho, h * 0.07), tinta);
      final km = k(0.56, 0.66);
      canvas.drawRRect(barra(m + cw - tw + w * 0.03, y + h * 0.029, tw * 0.22 * km, h * 0.012), Paint()..color = const Color(0xFFA1A1AA));
      canvas.drawRRect(barra(m + cw - w * 0.03 - tw * 0.42 * km, y + h * 0.024, tw * 0.42 * km, h * 0.022), Paint()..color = Colors.white);
    }
    // aclaraciones al pie
    y += h * 0.11;
    for (var r = 0; r < 2; r++) {
      final kr = k(0.6 + r * 0.04, 0.72 + r * 0.04);
      canvas.drawCircle(Offset(m + w * 0.02, y + r * h * 0.035 + h * 0.008), h * 0.006 * kr, Paint()..color = const Color(0xFF71717A));
      canvas.drawRRect(barra(m + w * 0.05, y + r * h * 0.035, cw * (0.7 - r * 0.2) * kr, h * 0.014), texto);
    }
  }

  @override
  bool shouldRepaint(_PintorHojaEnBlanco o) => o.t != t || o.oscuro != oscuro;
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
