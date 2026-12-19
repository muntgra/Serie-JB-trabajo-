// =====================================================================================
//  SINCRONIZACIÓN — EL «JUNTADOR» (lógica pura, sin red ni pantallas)
// =====================================================================================
//  (El mismo de Registro de Gastos JB y Serie JB, probado, adaptado al calendario.)
//  Junta lo que tiene el celular con lo que tiene la PC ELEMENTO POR ELEMENTO (cada evento,
//  contacto, lugar, hecho y feriado agregado), nunca un archivo entero contra el otro. Recibe dos
//  estados con el formato de Agenda.estadoSincro():
//
//    { items:    { clave: { m: hora del último cambio, v: el elemento } },
//      borrados: { clave: { t: hora en que se borró, v: cómo era } },
//      historial: [ versiones reemplazadas ],
//      virgen:    true si es un aparato recién instalado }
//
//  Reglas: lo que está en los dos es lo mismo (no se duplica); queda la versión más nueva; lo
//  borrado no resucita (salvo que el otro lo haya cambiado después); si se cambió en los dos, la
//  otra versión va al historial; el resultado es idéntico calculado de cualquiera de los dos lados;
//  un aparato VIRGEN toma todo lo del otro.
//  Claves: e: evento, c: contacto, l: lugar, h: hecho, f: feriado agregado a mano.
// =====================================================================================

import 'dart:convert';

/// Lo que cambia en UN aparato al aplicar el resultado.
class CambiosLado {
  int movNuevos = 0, movActualizados = 0, movBorrados = 0;
  int otrosNuevos = 0, otrosActualizados = 0, otrosBorrados = 0;
  /// Lo que no se anuncia («hechos» que se van solos a los 30 días): cuenta para sincronizar,
  /// pero no se muestra ni cuenta como «borrar mucho de golpe».
  int serie = 0;
  bool get hayAlgo => movNuevos + movActualizados + movBorrados + otrosNuevos + otrosActualizados + otrosBorrados + serie > 0;
  /// ¿Hay algo para CONTAR en el aviso? (lo de «Para revisar» viaja callado)
  bool get paraMostrar => movNuevos + movActualizados + movBorrados + otrosNuevos + otrosActualizados + otrosBorrados > 0;

  /// «3 eventos nuevos, 1 cambiado, 2 cambios en contactos o lugares»
  String texto() {
    String n(int c, String uno, String varios) => '$c ${c == 1 ? uno : varios}';
    final p = <String>[
      if (movNuevos > 0) n(movNuevos, 'evento nuevo', 'eventos nuevos'),
      if (movActualizados > 0) n(movActualizados, 'evento cambiado', 'eventos cambiados'),
      if (movBorrados > 0) n(movBorrados, 'evento borrado', 'eventos borrados'),
      if (otrosNuevos + otrosActualizados + otrosBorrados > 0) n(otrosNuevos + otrosActualizados + otrosBorrados, 'cambio en contactos o lugares', 'cambios en contactos o lugares'),
    ];
    return p.isEmpty ? 'sin cambios' : p.join(', ');
  }

  Map<String, int> aMapa() => {
        'jn': movNuevos, 'ja': movActualizados, 'jb': movBorrados,
        'on': otrosNuevos, 'oa': otrosActualizados, 'ob': otrosBorrados, 'se': serie,
      };

  static CambiosLado deMapa(Map m) => CambiosLado()
    ..movNuevos = (m['jn'] as num? ?? 0).toInt()
    ..movActualizados = (m['ja'] as num? ?? 0).toInt()
    ..movBorrados = (m['jb'] as num? ?? 0).toInt()
    ..otrosNuevos = (m['on'] as num? ?? 0).toInt()
    ..otrosActualizados = (m['oa'] as num? ?? 0).toInt()
    ..otrosBorrados = (m['ob'] as num? ?? 0).toInt()
    ..serie = (m['se'] as num? ?? 0).toInt();
}

class ResultadoFusion {
  ResultadoFusion(this.estado, this.enA, this.enB, this.conflictos);

  /// El estado que quedan teniendo los dos.
  final Map<String, dynamic> estado;

  /// Qué cambia en cada aparato (A = el que calcula, normalmente el celular; B = el otro).
  final CambiosLado enA, enB;

  /// Claves que se cambiaron en los dos lados (la versión que perdió quedó en el historial).
  final List<String> conflictos;
}

/// Freno de mano: si una sincronización borraría más de esto en un aparato, se pregunta antes.
const borradosSinPreguntar = 5;

String _cmp(Object? v) => jsonEncode(v);

/// Junta [a] y [b]. [ultimaSincro] = hora de la última sincronización entre estos dos aparatos (0
/// si nunca): sirve para distinguir «lo cambió uno solo» de «lo cambiaron los dos».
ResultadoFusion fusionar(Map<String, dynamic> a, Map<String, dynamic> b, {int ultimaSincro = 0, int? ahora}) {
  // regla 6: el lado virgen no aporta nada (si los dos lo son, se juntan normalmente)
  final aVirgen = a['virgen'] == true && b['virgen'] != true, bVirgen = b['virgen'] == true && a['virgen'] != true;
  final ia = aVirgen ? <String, dynamic>{} : Map<String, dynamic>.from(a['items'] as Map? ?? const {});
  final ib = bVirgen ? <String, dynamic>{} : Map<String, dynamic>.from(b['items'] as Map? ?? const {});
  final ba = aVirgen ? <String, dynamic>{} : Map<String, dynamic>.from(a['borrados'] as Map? ?? const {});
  final bb = bVirgen ? <String, dynamic>{} : Map<String, dynamic>.from(b['borrados'] as Map? ?? const {});
  final t0 = ahora ?? DateTime.now().millisecondsSinceEpoch;

  final items = <String, dynamic>{};
  final borr = <String, dynamic>{};
  final enA = CambiosLado(), enB = CambiosLado();
  final conflictos = <String>[];
  final hist = <Map<String, dynamic>>[];

  int m(Object? x) => ((x as Map?)?['m'] as num? ?? 0).toInt();
  int t(Object? x) => ((x as Map?)?['t'] as num? ?? 0).toInt();

  void contar(CambiosLado lado, String k, String que) {
    if (k.startsWith('h:') || k.startsWith('g:')) {
      lado.serie++;
      return;
    }
    final j = k.startsWith('e:');
    switch (que) {
      case 'nuevo':
        j ? lado.movNuevos++ : lado.otrosNuevos++;
      case 'act':
        j ? lado.movActualizados++ : lado.otrosActualizados++;
      case 'borr':
        j ? lado.movBorrados++ : lado.otrosBorrados++;
    }
  }

  final claves = <String>{...ia.keys, ...ib.keys, ...ba.keys, ...bb.keys};
  for (final k in claves) {
    final xa = ia[k], xb = ib[k];
    // la mejor versión «viva» de las dos
    Object? vivo;
    if (xa != null && xb != null) {
      final ma = m(xa), mb = m(xb);
      final iguales = _cmp((xa as Map)['v']) == _cmp((xb as Map)['v']);
      if (iguales) {
        vivo = ma >= mb ? xa : xb;
      } else {
        // más nueva gana; empate: siempre el mismo criterio (así da igual de qué lado se calcule)
        final ganaA = ma != mb ? ma > mb : _cmp(xa['v']).compareTo(_cmp(xb['v'])) > 0;
        vivo = ganaA ? xa : xb;
        final perdedor = ganaA ? xb : xa;
        // ¿lo cambiaron los dos desde la última vez? → conflicto: la otra versión se guarda
        if (ma > ultimaSincro && mb > ultimaSincro) {
          conflictos.add(k);
          hist.add({'clave': k, 'v': perdedor['v'], 'm': m(perdedor), 'ganador': m(vivo), 'cuando': t0, 'de': ganaA ? 'b' : 'a'});
        }
      }
    } else {
      vivo = xa ?? xb;
    }
    // el borrado más nuevo de los dos
    final da = ba[k], db = bb[k];
    final borrado = da == null ? db : (db == null ? da : (t(da) >= t(db) ? da : db));

    final quedaVivo = vivo != null && (borrado == null || m(vivo) > t(borrado));
    if (quedaVivo) {
      items[k] = vivo;
      final v = _cmp((vivo as Map)['v']);
      // qué cambia en A y en B
      if (xa == null) {
        contar(enA, k, 'nuevo');
      } else if (_cmp((xa as Map)['v']) != v) {
        contar(enA, k, 'act');
      }
      if (xb == null) {
        contar(enB, k, 'nuevo');
      } else if (_cmp((xb as Map)['v']) != v) {
        contar(enB, k, 'act');
      }
    } else if (borrado != null) {
      // queda borrado en los dos; se conserva el contenido para la papelera
      final b0 = Map<String, dynamic>.from(borrado as Map);
      // borrado para siempre en cualquiera de los dos → para siempre en los dos (sin contenido)
      final purgado = (da as Map?)?['purgado'] == true || (db as Map?)?['purgado'] == true;
      if (purgado) {
        b0
          ..remove('v')
          ..['purgado'] = true;
      } else if (b0['v'] == null) {
        // (para la papelera: cómo era el movimiento)
        final ultimo = xa ?? xb;
        if (ultimo != null && k.startsWith('e:')) b0['v'] = (ultimo as Map)['v'];
      }
      borr[k] = b0;
      if (xa != null) contar(enA, k, 'borr');
      if (xb != null) contar(enB, k, 'borr');
    }
  }

  // historial: lo de los dos (sin repetir) + los conflictos de ahora; los últimos 60
  final visto = <String>{};
  final historial = <Map<String, dynamic>>[];
  for (final h in [...(a['historial'] as List? ?? const []), ...(b['historial'] as List? ?? const []), ...hist]) {
    if (h is! Map) continue;
    final id = '${h['clave']}|${h['m']}|${_cmp(h['v'])}';
    if (visto.add(id)) historial.add(Map<String, dynamic>.from(h));
  }
  historial.sort((x, y) => ((x['cuando'] as num? ?? 0)).compareTo((y['cuando'] as num? ?? 0)));
  final hcorto = historial.length > 60 ? historial.sublist(historial.length - 60) : historial;

  return ResultadoFusion({'items': items, 'borrados': borr, 'historial': hcorto}, enA, enB, conflictos);
}

/// Forma fija de un mapa (claves ordenadas) para comparar sin importar el orden.
String _canon(Object? m) => m is Map ? jsonEncode(Map.fromEntries(m.entries.toList()..sort((x, y) => '${x.key}'.compareTo('${y.key}')))) : jsonEncode(m);

/// ¿El resultado cambia la papelera o el historial de [estado] (aunque no cambie ninguna
/// movimiento)? Por ejemplo, «borrar definitivamente» en el otro aparato.
bool cambiaLoDemas(Map<String, dynamic> estado, Map<String, dynamic> resultado) =>
    _canon(estado['borrados'] ?? const {}) != _canon(resultado['borrados'] ?? const {}) ||
    jsonEncode(estado['historial'] ?? const []).length != jsonEncode(resultado['historial'] ?? const []).length;

