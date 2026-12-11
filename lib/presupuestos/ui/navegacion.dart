// =====================================================================================
//  BOTONES ATRÁS / ADELANTE (mouse con botones al costado, Alt + ← / →)
// =====================================================================================
//  (Igual que en Música JB y Reseñas JB.) [BotonesMouse] envuelve toda la app (lo pone el builder
//  del MaterialApp en main.dart) y escucha los botones laterales del mouse, que Flutter informa
//  como kBackMouseButton / kForwardMouseButton. Algunos mouse (o sus programas) los mandan en
//  cambio como «comandos» de Windows (WM_APPCOMMAND): los atiende windows/runner/flutter_window.cpp
//  y llegan por el canal «seriejb/nav». Una misma pulsación puede llegar por los dos caminos:
//  [navegar] descarta la repetida.
//
//  Qué hace ATRÁS, en este orden (lo primero que aplique) — lo resuelve Inicio (inicio.dart):
//   1. si hay una ventana abierta encima (contactos, sincronización, un aviso), la cierra (como Esc);
//   2. si está abierto el menú ☰, lo cierra;
//   3. si hay un presupuesto abierto, vuelve a la lista;
//   4. en la lista, si hay una búsqueda o un filtro puesto, lo limpia.
//  ADELANTE vuelve a abrir el presupuesto del que se salió con Atrás (solo sin nada abierto encima).
//  (El atrás del celular es el del sistema: lo atiende el PopScope de inicio.dart.)
// =====================================================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Quién atiende Atrás / Adelante (lo registra la pantalla principal). true = adelante.
bool Function(bool adelante)? alNavegar;

/// Serie JB: si Presupuestos es la sección a la vista (lo pone lib/serie/marco.dart).
bool Function()? navegacionActiva;

DateTime? _ultima;
bool? _ultimaDir;

/// Atrás / Adelante, venga por donde venga (botón del mouse, comando de Windows o teclado).
/// Devuelve si Presupuestos hizo algo con eso.
bool navegar(bool adelante) {
  final ahora = DateTime.now();
  if (_ultima != null && _ultimaDir == adelante && ahora.difference(_ultima!).inMilliseconds < 350) return true;
  _ultima = ahora;
  _ultimaDir = adelante;
  return alNavegar?.call(adelante) ?? false;
}

/// Serie JB: los botones del mouse los atiende el marco para TODA la app (lib/serie/marco.dart),
/// que le pasa a Presupuestos los suyos con [navegar]. Entonces BotonesMouse no escucha nada.
bool navegacionEnSerie = false;

const _canal = MethodChannel('seriejb/nav');
bool _canalListo = false;

class BotonesMouse extends StatefulWidget {
  const BotonesMouse({super.key, required this.child});
  final Widget child;
  @override
  State<BotonesMouse> createState() => _BotonesMouseState();
}

class _BotonesMouseState extends State<BotonesMouse> {
  @override
  void initState() {
    super.initState();
    if (navegacionEnSerie) return;
    if (!_canalListo) {
      _canalListo = true;
      try {
        _canal.setMethodCallHandler((c) async {
          // (Serie JB: el comando de Windows llega aunque la sección no esté a la vista)
          if (c.method == 'nav' && (navegacionActiva?.call() ?? true)) navegar(c.arguments == 'adelante');
          return null;
        });
      } catch (_) {}
    }
  }

  void _abajo(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.mouse) return;
    if (e.buttons & kBackMouseButton != 0) navegar(false);
    if (e.buttons & kForwardMouseButton != 0) navegar(true);
  }

  @override
  Widget build(BuildContext context) => navegacionEnSerie ? widget.child : Listener(behavior: HitTestBehavior.translucent, onPointerDown: _abajo, child: widget.child);
}
