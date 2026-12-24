// =====================================================================================
//  RESPALDO .json — validar antes de tocar nada (parseBackup) y unir categorías (mergeList)
// =====================================================================================
//  Formato: el del HTML original («boccanera_gastos_v1»), así un respaldo del HTML entra en la
//  app y uno de la app se puede abrir en el HTML. NO cambiar el formato ni el «type».
//
//  Nunca se confía en el archivo: todo se vuelve a validar y a limpiar.
//   · Rechaza lo que no es de esta app (type distinto) o no trae movimientos.
//   · Movimientos: id con forma segura (letras, números, . _ -), tipo g/i, fecha real 2000–2100,
//     categoría de hasta 64 caracteres (si no, vacía → la primera),
//     monto > 0 y < 10^300, texto recortado, formato (h) pasado por limpiarDesc. Lo que no cumple
//     se descarta y se cuenta (descartados).
//   · Categorías/fuentes: id seguro, nombre no vacío, color #rrggbb (si no, gris). Id repetido: se ignora.
//   · customYears: enteros 2000–2100. themeMode: solo auto/light/dark.
// =====================================================================================

import 'dart:math' as math;

import 'descripcion.dart';
import 'util.dart';

const tipoRespaldo = 'boccanera_gastos_v1';
const maxRespaldoBytes = 30 * 1024 * 1024, _maxMovs = 200000, _maxT = 2000;
final _idSeguro = RegExp(r'^(?!(__proto__|constructor|prototype)$)[\w.\-]{1,64}$');

class Respaldo {
  Respaldo({required this.cats, required this.srcs, required this.entries, required this.customYears, required this.descartados, this.themeMode, Map<String, Map<String, dynamic>>? serie}) : serie = serie ?? {};
  final List<Map<String, dynamic>> cats, srcs, entries;
  final List<int> customYears;
  final int descartados;
  final String? themeMode;
  /// SERIE JB: lo contestado en «Para revisar» (descartados, «todavía no me pagaron», la fuente de
  /// cada entorno, la categoría de los gastos de la jornada…). Auditoría dic 2026: antes el respaldo
  /// lo llevaba pero al importarlo se perdía, y en un aparato nuevo volvían a aparecer avisos que
  /// ya habías contestado.
  final Map<String, Map<String, dynamic>> serie;
}

/// Las respuestas de «Para revisar» de un archivo, solo lo que tiene forma válida (claves de hasta
/// 300 letras, valores cortos: números, textos o sí/no). Lo usan la carga y el respaldo.
Map<String, Map<String, dynamic>> serieValida(Object? v) {
  final out = <String, Map<String, dynamic>>{};
  if (v is! Map) return out;
  for (final e in v.entries) {
    if (out.length >= 5000) break;
    final k = '${e.key}';
    final x = e.value;
    if (k.isEmpty || k.length > 300 || x is! Map) continue;
    out[k] = <String, dynamic>{
      for (final c in x.entries)
        if ('${c.key}'.length <= 20 && (c.value is num || (c.value is String && (c.value as String).length <= 200) || c.value is bool)) '${c.key}': c.value,
    };
  }
  return out;
}

/// Resultado de leer un archivo: un respaldo válido, o por qué no.
class LecturaRespaldo {
  LecturaRespaldo.ok(this.respaldo) : otroTipo = false;
  LecturaRespaldo.otroTipo() : respaldo = null, otroTipo = true;
  LecturaRespaldo.invalido() : respaldo = null, otroTipo = false;
  final Respaldo? respaldo;
  final bool otroTipo;
}

List<Map<String, dynamic>> _okC(dynamic a) {
  final ids = <String>{};
  final out = <Map<String, dynamic>>[];
  if (a is! List) return out;
  for (final c in a) {
    if (c is! Map) continue;
    final id = '${c['id']}';
    final nombre = (c['name'] ?? '').toString().trim();
    if (!_idSeguro.hasMatch(id) || nombre.isEmpty || ids.contains(id)) continue;
    ids.add(id);
    out.add({'id': id, 'name': nombre.length > 60 ? nombre.substring(0, 60) : nombre, 'color': esColorHex(c['color']) ? c['color'] : '#94a3b8'});
  }
  return out;
}

/// Un movimiento validado y limpio, o null si no sirve.
Map<String, dynamic>? movimientoValido(dynamic e) {
  if (e is! Map) return null;
  final id = '${e['id']}';
  if (!_idSeguro.hasMatch(id)) return null;
  if (e['k'] != 'g' && e['k'] != 'i') return null;
  final d = e['d'];
  if (d is! String || parseISO(d) == null) return null;
  final y = int.parse(d.substring(0, 4));
  if (y < 2000 || y > 2100) return null;
  final a = e['a'];
  if (a is! num && a is! String) return null;
  final n = numeroDe(a);
  if (n == null || !n.isFinite || n <= 0 || n >= maxMonto) return null;
  final t = (e['t'] ?? '').toString();
  final o = <String, dynamic>{'id': id, 'k': e['k'], 'd': d, 'a': limpiarNum((n * 100).round() / 100), 't': t.length > _maxT ? t.substring(0, _maxT) : t};
  final h = e['h'];
  if (h is String && h.length < 50000) {
    final lh = limpiarDesc(h);
    if (lh.isNotEmpty && tieneFormato(lh)) o['h'] = lh;
  }
  // categoría / fuente: con tope de largo (un id gigante no entra: queda vacío y la app le pone
  // la primera). No se exige la forma «segura» de los ids: una categoría vieja del HTML con un id
  // distinto perdería sus movimientos; si el id no existe, la app igual le pone la primera.
  final c = (e['c'] ?? '').toString();
  o['c'] = c.length <= 64 ? c : '';
  final hr = e['hr'];
  if (hr is String && horaRE.hasMatch(hr)) o['hr'] = hr;
  // SERIE JB: el ingreso anotado desde «Para revisar» recuerda de qué jornada de Trabajo es
  // (id de la jornada). Así el aviso sabe que ese cobro ya está, en los dos aparatos, sin
  // depender de la fuente elegida ni del monto.
  final jr = e['jr'];
  if (jr is String && _idSeguro.hasMatch(jr)) o['jr'] = jr;
  // (dic 2026) el GASTO anotado desde una jornada (sus «Gastos de la jornada») recuerda su jornada
  // en «jg», y los dos —ingreso y gasto— guardan cómo estaban la jornada («jv») y el movimiento
  // («jm») la última vez que coincidieron: si después uno de los dos cambia, Serie JB ofrece
  // actualizar el otro (lib/serie/avisos_serie.dart, aviso «cambio»).
  final jg = e['jg'];
  if (jg is String && _idSeguro.hasMatch(jg)) o['jg'] = jg;
  for (final k in const ['jv', 'jm']) {
    final v = e[k];
    if (v is num && v.isFinite && v >= 0 && v < maxMonto) o[k] = limpiarNum((v * 100).round() / 100);
  }
  return o;
}

/// (parseBackup) valida un respaldo. Lanza nada: devuelve qué pasó.
LecturaRespaldo parsearRespaldo(dynamic d) {
  if (d is! Map || d['entries'] is! List) return LecturaRespaldo.invalido();
  if (d['type'] != null && d['type'] != tipoRespaldo) return LecturaRespaldo.otroTipo();
  final lista = d['entries'] as List;
  if (lista.length > _maxMovs) return LecturaRespaldo.invalido();
  final vistos = <String>{};
  final entries = <Map<String, dynamic>>[];
  for (final e in lista) {
    final o = movimientoValido(e);
    if (o == null || vistos.contains(o['id'])) continue;
    vistos.add(o['id'] as String);
    entries.add(o);
  }
  final cy = <int>[];
  if (d['customYears'] is List) {
    for (final y in d['customYears'] as List) {
      if (y is int && y >= 2000 && y <= 2100) cy.add(y);
      if (y is double && y == y.truncateToDouble() && y >= 2000 && y <= 2100) cy.add(y.toInt());
    }
  }
  final tm = d['themeMode'];
  return LecturaRespaldo.ok(Respaldo(
    cats: _okC(d['cats']),
    srcs: _okC(d['srcs']),
    entries: entries,
    customYears: cy,
    descartados: lista.length - entries.length,
    themeMode: (tm == 'auto' || tm == 'light' || tm == 'dark') ? tm as String : null,
    serie: serieValida(d['serie']),
  ));
}

/// (mergeList) pasa las categorías (o fuentes) del respaldo a las que ya existen, SIN mezclar por
/// id: dos archivos distintos pueden usar el mismo id («c0») para cosas distintas. Se compara por
/// nombre; si ya existe se reutiliza, si no se crea (con un id libre). Devuelve idDelRespaldo →
/// idEnLaApp para reasignar los movimientos.
Map<String, String> unirLista(List<Map<String, dynamic>> mias, List<Map<String, dynamic>> suyas) {
  final mapa = <String, String>{};
  String n(Object? s) => (s ?? '').toString().trim().toLowerCase();
  final r = math.Random();
  for (final c in suyas) {
    final igual = mias.where((x) => n(x['name']) == n(c['name'])).firstOrNull;
    if (igual != null) {
      mapa[c['id'] as String] = igual['id'] as String;
      continue;
    }
    var id = c['id'] as String;
    while (mias.any((x) => x['id'] == id)) {
      id = '${c['id']}_${r.nextInt(46656).toRadixString(36)}';
    }
    mias.add({'id': id, 'name': c['name'], 'color': c['color']});
    mapa[c['id'] as String] = id;
  }
  return mapa;
}
