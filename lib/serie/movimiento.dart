// =====================================================================================
//  RITMO DE LAS ANIMACIONES DE SERIE JB (dic 2026, Javier: «que no sea instantáneo… un poco más
//  lento… ese toque premium»)
//
//  Un solo lugar con los tiempos y las curvas, para que todo se mueva con el MISMO pulso:
//    · cambiar de sección (pantalla general ↔ Trabajo ↔ Gastos ↔ Presupuestos), desde las
//      tarjetas, el ☰, Ctrl+número o los botones del mouse: lo que se va se desvanece y lo nuevo
//      aparece subiendo apenas, ~0,5 s (marco.dart);
//    · desplegar / achicar una tarjeta o un formulario (alto que crece suave + contenido que
//      aparece): ~0,5 s;
//    · abrir una ventana: ~0,4 s (zoom chico + un poquito hacia arriba; al cerrar, más rápido);
//    · pasar el mouse / apretar: rápido (~0,15 s), porque es respuesta a la mano, no un cambio.
//  Las curvas «salen rápido y frenan suave» (easeOutCubic) al entrar y al revés al irse: se
//  sienten pesadas y caras sin hacer esperar.
//
//  Si el sistema pide REDUCIR LAS ANIMACIONES (accesibilidad de Windows / Android), [ritmo]
//  devuelve cero y todo cambia al instante.
// =====================================================================================
import 'package:flutter/widgets.dart';

abstract final class Ritmo {
  /// Cambio de sección.
  static const seccion = Duration(milliseconds: 520);
  /// Desplegar / achicar (tarjetas ampliadas, formularios que se abren, paneles que crecen).
  static const desplegar = Duration(milliseconds: 480);
  /// Lo que se desvanece / aparece dentro de un despliegue.
  static const fundido = Duration(milliseconds: 400);
  /// Abrir una ventana.
  static const ventana = Duration(milliseconds: 380);
  /// Cerrar una ventana (más ágil que abrirla).
  static const ventanaCerrar = Duration(milliseconds: 240);
  /// Mouse encima / apretar.
  static const toque = Duration(milliseconds: 160);

  static const entra = Curves.easeOutCubic;
  static const sale = Curves.easeInCubic;
  static const crece = Curves.easeInOutCubic;
}

/// [d], o cero si el sistema pide reducir las animaciones.
Duration ritmo(BuildContext context, Duration d) => (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? Duration.zero : d;

/// Se achica apenas mientras se aprieta (mouse o dedo) y vuelve al soltar: la respuesta «física»
/// de las tarjetas de las secciones.
class AlApretar extends StatefulWidget {
  const AlApretar({super.key, required this.child, this.escala = 0.975});
  final Widget child;
  final double escala;
  @override
  State<AlApretar> createState() => _AlApretarState();
}

class _AlApretarState extends State<AlApretar> {
  bool _abajo = false;
  void _poner(bool v) {
    if (_abajo != v && mounted) setState(() => _abajo = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _poner(true),
        onPointerUp: (_) => _poner(false),
        onPointerCancel: (_) => _poner(false),
        child: AnimatedScale(
          scale: _abajo ? widget.escala : 1,
          duration: ritmo(context, Ritmo.toque),
          curve: _abajo ? Ritmo.entra : Curves.easeOutBack,
          child: widget.child,
        ),
      );
}

/// Algo que se DESPLIEGA y se PLIEGA (el detalle de un contacto, una opción avanzada): el alto
/// crece / se achica suave y el contenido aparece / se desvanece, en vez de saltar.
class Despliegue extends StatelessWidget {
  const Despliegue({super.key, required this.abierto, required this.child});
  final bool abierto;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: ritmo(context, Ritmo.fundido),
            switchInCurve: Ritmo.entra,
            switchOutCurve: Ritmo.sale,
            // (lo que se va no ocupa lugar: el alto lo manda lo que queda)
            layoutBuilder: (actual, anteriores) => Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
              for (final a in anteriores) Positioned(left: 0, right: 0, top: 0, child: IgnorePointer(child: a)),
              if (actual != null) actual,
            ]),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
            child: abierto ? KeyedSubtree(key: const ValueKey(true), child: child) : const SizedBox(key: ValueKey(false), width: double.infinity),
          ),
        ),
      );
}
