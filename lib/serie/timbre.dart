// =====================================================================================
//  TIMBRE (solo PC) — una sola copia abierta y el cierre ordenado que pide el instalador
// =====================================================================================
//  La copia abierta escucha en un puerto LOCAL (127.0.0.1: nadie de afuera de la PC llega). Si
//  se abre la app otra vez, la nueva le «toca el timbre» y le pide que se muestre («mostrar») y
//  termina; el instalador la abre con «--salir» para que la abierta guarde y se cierre.
//
//  (Copiado de Presupuestos JB.) En Serie JB el que de verdad evita la segunda copia es
//  windows/runner/main.cpp (antes de arrancar Flutter): si ya hay una abierta, le pasa la sección
//  pedida por WM_COPYDATA y termina. Este timbre queda para «--salir» (el instalador) y por si
//  el aviso de Windows no llegara: «mostrar» o «seccion:gastos» la trae al frente.
//
//  CON CONTRASEÑA DE LA APP: la que toca dice quién es («serie-jb:mostrar») y la que atiende tiene
//  que contestar «serie-jb:ok». Si contesta otra cosa (o nada), NO era esta app: la nueva copia
//  sigue abriéndose normal. Así, si otro programa usara el mismo puerto, nunca se confunden.
//
//  PUERTOS DE LAS APPS JB (todos distintos, porque pueden estar abiertas a la vez):
//    Registro de Trabajo 47321-47323 · Registro de Gastos 47333-47335 ·
//    Registro de Reseñas 47343-47345 · Presupuestos JB 47353-47355 ·
//    Serie JB 47360 (timbre), 47361-47362 / 47364-47365 / 47367-47368 (sincronización de cada sección).
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

const puertoTimbre = 47360;
const _quien = 'serie-jb';

/// Toca el timbre de la copia abierta con [pedido] ('mostrar', 'salir' o 'seccion:<clave>').
/// Devuelve true SOLO si contestó Serie JB (entonces esta copia tiene que terminar).
Future<bool> tocarTimbre(String pedido, {int puerto = puertoTimbre, Duration espera = const Duration(milliseconds: 900)}) async {
  Socket? s;
  try {
    s = await Socket.connect(InternetAddress.loopbackIPv4, puerto, timeout: espera);
    s.write('$_quien:$pedido\n');
    await s.flush();
    final respuesta = await utf8.decoder.bind(s).join().timeout(espera, onTimeout: () => '');
    return respuesta.trim() == '$_quien:ok';
  } catch (_) {
    return false;
  } finally {
    try {
      s?.destroy();
    } catch (_) {}
  }
}

/// Atiende el timbre. [alPedido] recibe 'mostrar', 'salir' o 'seccion:<clave>'. Devuelve el servidor (o null si el
/// puerto está ocupado por otro programa: la app funciona igual, solo sin «una sola copia»).
Future<ServerSocket?> atenderTimbre(void Function(String pedido) alPedido, {int puerto = puertoTimbre}) async {
  try {
    final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, puerto);
    srv.listen((c) {
      var buf = '';
      c.listen((datos) {
        buf += utf8.decode(datos, allowMalformed: true);
        if (!buf.contains('\n') && buf.length < 100) return;
        final linea = buf.split('\n').first.trim();
        buf = '';
        if (!linea.startsWith('$_quien:')) {
          c.destroy(); // no es esta app: no se contesta nada
          return;
        }
        c.write('$_quien:ok\n');
        c.flush().then((_) => c.close()).catchError((_) => c);
        final pedido = linea.substring(_quien.length + 1);
        if (pedido == 'salir' || pedido == 'mostrar' || pedido.startsWith('seccion:')) alPedido(pedido);
      }, onError: (_) {}, cancelOnError: true);
    }, onError: (_) {});
    return srv;
  } catch (_) {
    return null;
  }
}
