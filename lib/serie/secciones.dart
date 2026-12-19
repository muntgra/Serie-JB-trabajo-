// =====================================================================================
//  LAS SECCIONES DE SERIE JB Y CÓMO SE PASA DE UNA A OTRA
// =====================================================================================
//  Serie JB es UNA sola app con cinco «lugares»:
//    · inicio        la pantalla general (las cuatro secciones y su resumen del mes);
//    · trabajo       el Registro de Trabajo   (código de la app suelta en lib/trabajo/);
//    · gastos        el Registro de Gastos    (lib/gastos/);
//    · presupuestos  Presupuestos             (lib/presupuestos/);
//    · calendario    Calendario JB            (lib/calendario/; entró en dic 2026).
//
//  Se llega a una sección:
//    · desde la pantalla general;
//    · desde la fila «Serie JB» arriba del menú ☰ de cada sección (celular y PC; en la PC
//      también con Ctrl + 1 / 2 / 3 / 4 / 5 y los botones Atrás / Adelante del mouse);
//    · desde su acceso directo (PC: escritorio / menú Inicio; celular: su ícono). El acceso
//      directo abre la app con «--seccion=gastos» (PC) o por su alias (Android). Si Serie JB ya
//      estaba abierta, la ventana que ya estaba se pasa a esa sección (nunca dos copias abiertas).
//
//  [serie] es el único lugar que sabe cuál está a la vista: lo maneja lib/serie/marco.dart y lo
//  pueden pedir las secciones (por ejemplo, la fila de arriba del menú ☰).
// =====================================================================================

import 'dart:io';

import 'package:flutter/foundation.dart';

enum Seccion {
  inicio('inicio', 'Serie JB', 'Inicio'),
  trabajo('trabajo', 'Registro de Trabajo', 'Trabajo'),
  gastos('gastos', 'Registro de Gastos', 'Gastos'),
  presupuestos('presupuestos', 'Presupuestos', 'Presupuestos'),
  calendario('calendario', 'Calendario JB', 'Calendario');

  const Seccion(this.clave, this.nombre, this.corto);

  /// Cómo se escribe en «--seccion=…» y en el canal nativo.
  final String clave;
  /// Nombre completo (tarjetas, avisos).
  final String nombre;
  /// Nombre corto (fila «Serie JB» del menú).
  final String corto;

  /// La sección de «gastos», «--seccion=gastos», «seriejb://gastos»... null si no es ninguna.
  static Seccion? deTexto(String? t) {
    if (t == null) return null;
    var s = t.trim().toLowerCase();
    final i = s.indexOf('=');
    if (s.startsWith('--seccion') && i >= 0) s = s.substring(i + 1);
    for (final x in Seccion.values) {
      if (s == x.clave) return x;
    }
    return null;
  }

  /// La sección pedida en los argumentos de la línea de comandos (PC).
  static Seccion? deArgumentos(List<String> args) {
    for (final a in args) {
      if (a.startsWith('--seccion')) return deTexto(a);
    }
    return null;
  }
}

/// Cuál sección está a la vista y por dónde se llegó.
class SerieNav extends ChangeNotifier {
  SerieNav(this._actual) : _directo = _actual != Seccion.inicio;

  Seccion _actual;
  Seccion get actual => _actual;

  /// true mientras no se pasó por la pantalla general desde que se abrió la app directo en una
  /// sección (acceso directo): ahí el «atrás» del celular cierra la app, como en la app suelta.
  bool _directo;
  bool get directo => _directo;

  /// Pasar a otra sección (o a la pantalla general).
  void irA(Seccion s) {
    if (s == Seccion.inicio) _directo = false;
    if (s == _actual) return;
    _actual = s;
    notifyListeners();
  }

  /// El acceso directo de una sección (con la app ya abierta): es como abrirla directo.
  void abrirDirecto(Seccion s) {
    _directo = s != Seccion.inicio;
    if (s == _actual) {
      notifyListeners();
      return;
    }
    _actual = s;
    notifyListeners();
  }
}

/// La navegación de Serie JB (la crea lib/main.dart; null en pruebas de una sección sola).
SerieNav? serie;

/// Pruebas: forzar la versión de celular o de PC (en las pruebas el sistema es Linux).
bool? forzarCelular;

/// Celular (sin barra a la izquierda; fila «Serie JB» en el menú ☰) o PC.
bool get esCelular => forzarCelular ?? Platform.isAndroid;

// ── Links de la sincronización (celular) ──────────────────────────────────────
//  El QR de la PC abre el celular con un link «seriejbtrabajo://conectar?…» (o gastos /
//  presupuestos). Cada sección lo lee en su inicio.dart como siempre; el marco además salta a
//  esa sección. Si la sección todavía no estaba armada (nunca se abrió), el link queda acá y
//  la sección lo toma al armarse con [tomarLinkPendiente].

/// La sección dueña de un link de conexión (por su esquema), o null.
Seccion? seccionDeLink(Uri? u) => u?.scheme == 'seriejb'
    // el QR ÚNICO de la sincronización de Serie JB (lib/serie/sincro_serie.dart) va a la general
    ? Seccion.inicio
    : switch (u?.scheme) {
      'seriejbtrabajo' => Seccion.trabajo,
      'seriejbgastos' => Seccion.gastos,
      'seriejbpresupuestos' => Seccion.presupuestos,
      'seriejbcalendario' => Seccion.calendario,
      _ => null,
    };

/// Link que llegó para una sección que todavía no estaba armada.
Uri? linkPendiente;

/// Lo toma (una sola vez) la sección del esquema [esquema].
Uri? tomarLinkPendiente(String esquema) {
  final u = linkPendiente;
  if (u == null || u.scheme != esquema) return null;
  linkPendiente = null;
  return u;
}

/// Avisos pendientes por sección (el número ámbar de la fila «Serie JB» del menú ☰ y de las
/// tarjetas de la pantalla general). Lo mantiene al día el marco (marco.dart, _marcas).
final marcasSerie = ValueNotifier<Map<Seccion, int>>(const {});
