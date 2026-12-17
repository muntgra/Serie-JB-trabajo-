// =====================================================================================
//  UTILIDADES — copias fieles de las funciones chicas del registro original (HTML)
// =====================================================================================
//  Cada función de acá tiene su par en el registro viejo (se indica entre paréntesis) y
//  devuelve exactamente lo mismo: así los montos, las fechas, los colores de los entornos
//  y las búsquedas se ven y se comportan igual que siempre. Las pruebas de
//  test/paridad_test.dart comparan estos resultados con los del registro original.
// =====================================================================================

import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;

// ── Números y montos ───────────────────────────────────────────────────────────────

/// Número como lo escribe JavaScript (String(n)): 40000 → "40000", 40000.5 → "40000.5".
String jsNum(num n) {
  if (n is int) return n.toString();
  if (n.isNaN) return 'NaN';
  if (n == n.truncateToDouble() && n.abs() < 1e21) return n.toInt().toString();
  return n.toString();
}

/// Entero si el número no tiene decimales (para que el .json quede igual que antes: 40000 y no 40000.0).
num limpiarNum(num n) => (n is double && n.isFinite && n == n.truncateToDouble() && n.abs() < 9e15) ? n.toInt() : n;

/// (toLocaleString('es-AR')) 5670480 → "5.670.480"; 1234.5 → "1.234,5"; hasta 3 decimales.
String montoAR(num n) {
  if (!n.isFinite) return '0';
  final neg = n < 0;
  final abs = n.abs();
  final s = abs.toStringAsFixed(3);
  final partes = s.split('.');
  final ent = partes[0];
  var dec = partes[1].replaceAll(RegExp(r'0+$'), '');
  final buf = StringBuffer();
  for (var i = 0; i < ent.length; i++) {
    if (i > 0 && (ent.length - i) % 3 == 0) buf.write('.');
    buf.write(ent[i]);
  }
  var out = buf.toString();
  if (dec.isNotEmpty) out += ',$dec';
  if (neg && (out != '0')) out = '-$out';
  return out;
}

/// "$" + monto (prMoney redondea; el resto no).
String pesos(num n) => '\$${montoAR(n)}';
String pesosRedondo(num n) => '\$${montoAR(n.round())}';

/// (Number.toFixed(1)) 8.75 → "8.8"
String fijo1(num n) => n.toStringAsFixed(1);

/// (safeNum) número finito o 0.
num numSeguro(dynamic v) {
  if (v is num) return v.isFinite ? limpiarNum(v) : 0;
  if (v is bool) return v ? 1 : 0;
  if (v == null) return 0;
  final s = v.toString().trim();
  if (s.isEmpty) return 0;
  final n = num.tryParse(s);
  return (n != null && n.isFinite) ? limpiarNum(n) : 0;
}

/// (parseFloat(x) || 0) para los campos de ingreso y gasto del formulario.
num parseFloatJs(String s) {
  final m = RegExp(r'^\s*[+-]?(\d+\.?\d*|\.\d+)').firstMatch(s);
  if (m == null) return 0;
  return limpiarNum(double.tryParse(m.group(0)!.trim()) ?? 0);
}

// ── Horarios ──────────────────────────────────────────────────────────────────────

/// (parseTime) "08:30" → 510 minutos; null si está vacío o mal.
int? minutosDe(String? t) {
  if (t == null || t.isEmpty || t == ':') return null;
  final p = t.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

/// Horas entre dos horarios "HH:MM" (si el fin es antes, pasa la medianoche). 0 si falta alguno.
double horasEntre(String? a, String? b) {
  final x = minutosDe(a), y = minutosDe(b);
  if (x == null || y == null) return 0;
  var d = (y - x) / 60.0;
  if (d < 0) d += 24;
  return d;
}

/// ¿Tiene horario completo? (las cuentas de horas solo usan jornadas con inicio y fin)
bool tieneHorario(String? a, String? b) => a != null && b != null && a.isNotEmpty && b.isNotEmpty && a != ':' && b != ':';

/// (format12h) "13:05" → "01:05 PM"; vacío → "?".
String formato12h(String? t) {
  if (t == null || t.isEmpty || t == ':') return '?';
  final p = t.split(':');
  var h = int.tryParse(p[0]) ?? 0;
  final m = p.length > 1 ? p[1] : '00';
  final ampm = h >= 12 ? 'PM' : 'AM';
  h = h % 12 == 0 ? 12 : h % 12;
  return '${h.toString().padLeft(2, '0')}:$m $ampm';
}

/// (timeRangeText) "08:00 AM - 05:00 PM" o "Sin horario".
String rangoHorario(String? a, String? b) {
  bool ok(String? t) => t != null && t.isNotEmpty && t != ':';
  return (!ok(a) && !ok(b)) ? 'Sin horario' : '${formato12h(a)} - ${formato12h(b)}';
}

/// Partes de 12 h de un horario "HH:MM" para los selectores (hora "01".."12", minutos, AM/PM).
({String h, String m, String ampm}) partes12(String? t, {bool esFin = false}) {
  if (t == null || t.isEmpty || t == ':') return (h: '', m: '', ampm: esFin ? 'PM' : 'AM');
  final p = t.split(':');
  var h = int.tryParse(p[0]) ?? 0;
  final ampm = h >= 12 ? 'PM' : 'AM';
  h = h % 12 == 0 ? 12 : h % 12;
  return (h: h.toString().padLeft(2, '0'), m: p.length > 1 ? p[1] : '00', ampm: ampm);
}

/// (get24hFromSelects) de las partes de 12 h a "HH:MM"; "" si no hay hora.
String de12a24(String h, String m, String ampm) {
  if (h.isEmpty) return '';
  final mm = m.isEmpty ? '00' : m;
  var hh = int.tryParse(h) ?? 0;
  if (hh == 12 && ampm == 'AM') {
    hh = 0;
  } else if (hh != 12 && ampm == 'PM') {
    hh += 12;
  }
  return '${hh.toString().padLeft(2, '0')}:$mm';
}

// ── Fechas (en castellano, como las mostraba el navegador con 'es-AR') ─────────────

const diasSemana = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const mesesLargos = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
/// (PR_MONTHS) para el reporte y los filtros del PDF.
const mesesTitulo = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
/// Botones de meses de la pantalla principal.
const mesesBoton = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];

/// "2026-11-03" → fecha (mediodía, como el original con 'T12:00:00'). null si no es válida.
DateTime? fechaDe(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  if (m == null) return null;
  return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!), 12);
}

/// (localISODate) fecha local AAAA-MM-DD.
String fechaISO([DateTime? d]) {
  d ??= DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// "martes, 3 de noviembre de 2026" (weekday long, day numeric, month long, year numeric).
String fechaLarga(String iso) {
  final d = fechaDe(iso);
  if (d == null) return iso;
  return '${diasSemana[d.weekday - 1]}, ${d.day} de ${mesesLargos[d.month - 1]} de ${d.year}';
}

/// Como el CSS "capitalize": cada palabra con mayúscula ("Martes, 3 De Noviembre De 2026").
String capitalizarPalabras(String s) => s.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

/// Solo la primera letra en mayúscula.
String primeraMayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// (iaDateText) "Martes, 3 de noviembre de 2026".
String fechaTexto(String iso) => primeraMayuscula(fechaLarga(iso));

/// (toLocaleDateString('es-AR')) "3/11/2026".
String fechaCorta(String iso) {
  final d = fechaDe(iso);
  if (d == null) return iso;
  return '${d.day}/${d.month}/${d.year}';
}

/// Día de la semana con mayúscula ("Martes").
String diaSemana(String iso) {
  final d = fechaDe(iso);
  return d == null ? '' : primeraMayuscula(diasSemana[d.weekday - 1]);
}

/// "noviembre de 2026" (separador de meses de la agenda).
String mesAnio(String iso) {
  final d = fechaDe(iso);
  return d == null ? '' : '${mesesLargos[d.month - 1]} de ${d.year}';
}

/// (fmtStamp) "3 de dic de 2026 08:31 p. m." (como lo escribía el navegador); "nunca" si no hay fecha.
String sello(int? ms) {
  if (ms == null || ms == 0) return 'nunca';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.day} de ${mesesCortos[d.month - 1]} de ${d.year} ${_dos(h12)}:${_dos(d.minute)} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// (fmtSaved) "3 dic 2026, 20:31".
String selloGuardado(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${mesesCortos[d.month - 1]} ${d.year}, ${_dos(d.hour)}:${_dos(d.minute)}';
}

String _dos(int n) => n.toString().padLeft(2, '0');

// ── Textos del registro ───────────────────────────────────────────────────────────

/// (isNA) "No aplica" (y el marcador viejo "[ ⊘ NO APLICADO ]").
bool esNA(String? v) {
  final s = v ?? '';
  return s.contains('NO APLICADO') || RegExp(r'^\s*no aplica\s*$', caseSensitive: false).hasMatch(s);
}

/// (contactList) varios contactos guardados como "A; B": lista sin vacíos ni repetidos.
List<String> listaContactos(String? v) {
  final out = <String>[];
  for (final x in (v ?? '').split(';')) {
    final n = x.trim();
    if (n.isEmpty) continue;
    if (!out.any((o) => o.toLowerCase() == n.toLowerCase())) out.add(n);
  }
  return out;
}

/// (locLabel) "Calle y Esquina 1234".
String etiquetaLugar(Map l) => ('${l['name'] ?? ''}${(l['name2'] ?? '').toString().isNotEmpty ? ' y ${l['name2']}' : ''} ${l['altura'] ?? ''}').trim();

/// DIRECCIONES DE UN CONTACTO: cada contacto puede tener varias (el encargado, una; el
/// administrador, una por edificio), y cada una es CALLE + ALTURA por separado:
///   contacto['addresses'] = [{'street': 'Uriburu', 'altura': '1517', 'label'?: 'Oficina'}, …]
/// Los contactos de antes tenían un solo texto 'place' («Uriburu 1517»): se separa solo, primero
/// buscándolo en [lugares] (Lugares Frecuentes) y si no, cortando el número del final. 'place'
/// se sigue escribiendo (la primera dirección, en texto) para que una versión vieja de la app
/// en el otro aparato lo siga mostrando.
List<Map<String, String>> direccionesDe(Map c, [List<Map<String, dynamic>> lugares = const []]) {
  final out = <Map<String, String>>[];
  void sumar(String calle, String altura, [String detalle = '']) {
    final s = calle.trim(), a = altura.trim();
    if (s.isEmpty && a.isEmpty) return;
    if (out.any((d) => mismaDireccion(d['street'], d['altura'], s, a))) return;
    // 'label': un detalle corto de esa dirección («Oficina», «Casa»), si tiene (dic 2026)
    final l = detalle.trim().replaceAll(RegExp(r'\s+'), ' ');
    out.add({'street': s, 'altura': a, if (l.isNotEmpty) 'label': l.length > 60 ? l.substring(0, 60) : l});
  }

  final ds = c['addresses'];
  if (ds is List) {
    for (final d in ds.take(30)) {
      if (d is Map) sumar((d['street'] ?? '').toString(), (d['altura'] ?? '').toString(), (d['label'] ?? '').toString());
    }
    return out;
  }
  final viejo = (c['place'] ?? '').toString().trim();
  if (viejo.isEmpty) return out;
  for (final l in lugares) {
    if (normalizar(etiquetaLugar(l)) == normalizar(viejo)) {
      sumar(nombreLugar(l), (l['altura'] ?? '').toString());
      return out;
    }
  }
  final m = RegExp(r'^(.*\D)\s+(\d+\s?[a-zA-Z]?)$').firstMatch(viejo);
  if (m != null) {
    sumar(m[1]!, m[2]!);
  } else {
    sumar(viejo, '');
  }
  return out;
}

/// «Uriburu 1517» (para buscar y para el texto de compatibilidad).
String textoDireccion(Map d) => '${d['street'] ?? ''} ${d['altura'] ?? ''}'.trim();

/// ¿Es la misma dirección? Sin importar mayúsculas, tildes, espacios ni «Av.» adelante.
bool mismaDireccion(Object? calleA, Object? alturaA, Object? calleB, Object? alturaB) {
  String c(Object? v) => normalizar(v).replaceFirst(RegExp(r'^(av|avda|avenida)\.?\s+'), '');
  final a = c(calleA), b = c(calleB);
  return a.isNotEmpty && a == b && normalizar(alturaA) == normalizar(alturaB);
}

/// Nombre visible de un lugar sin la altura ("Calle y Esquina").
String nombreLugar(Map l) => (l['name2'] ?? '').toString().isNotEmpty ? '${l['name']} y ${l['name2']}' : '${l['name'] ?? ''}';

/// Quita " (Borrado)" del nombre de un entorno (prClean).
String entornoLimpio(String? p) => (p ?? '').replaceAll(' (Borrado)', '');

// ── Links ─────────────────────────────────────────────────────────────────────────

/// (safeUrl) link listo para abrir: agrega https:// si no tiene esquema.
String urlSegura(String? u) {
  final s = (u ?? '').trim();
  if (RegExp(r'^(https?:|mailto:|tel:|geo:)', caseSensitive: false).hasMatch(s)) return s;
  return s.isEmpty ? '' : 'https://${s.replaceFirst(RegExp(r'^[a-z]+:', caseSensitive: false), '')}';
}

/// (safeLink) un link que ejecutaría código no se guarda.
String linkSeguro(String? u) {
  final s = u ?? '';
  return RegExp(r'^\s*(javascript|data|vbscript|file|blob):', caseSensitive: false).hasMatch(s) ? '' : s;
}

/// (safeJobId) id de jornada: solo letras, números, _ . - (los de siempre no cambian).
String idSeguro(String id) {
  if (RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(id)) return id;
  if (id.isEmpty) return id;
  var h = 5381;
  for (final c in id.codeUnits) {
    h = ((h * 33) ^ c) & 0xFFFFFFFF;
  }
  return 'job_imp_${h.toRadixString(36)}_${id.length}';
}

/// Solo colores #rrggbb (safeColors).
bool esColorHex(dynamic v) => v is String && RegExp(r'^#[0-9a-f]{6}$', caseSensitive: false).hasMatch(v);

// ── Colores de los entornos ───────────────────────────────────────────────────────

Color colorDe(String? hex, [int porDefecto = 0xFF52525B]) {
  final m = RegExp(r'^#?([0-9a-f]{6})$', caseSensitive: false).firstMatch((hex ?? '').trim());
  return Color(m == null ? porDefecto : (0xFF000000 | int.parse(m.group(1)!, radix: 16)));
}

List<int> _rgb(String? hex) {
  final m = RegExp(r'^#?([0-9a-f]{6})$', caseSensitive: false).firstMatch((hex ?? '').trim());
  final n = m == null ? 0x52525b : int.parse(m.group(1)!, radix: 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

double _lum(List<num> v) {
  double f(num x) {
    final y = x / 255;
    return y <= 0.03928 ? y / 12.92 : math.pow((y + 0.055) / 1.055, 2.4).toDouble();
  }
  return 0.2126 * f(v[0]) + 0.7152 * f(v[1]) + 0.0722 * f(v[2]);
}

/// (inkColor) el color del entorno usado como TEXTO: se oscurece (tema claro) o aclara (oscuro)
/// lo justo para leerse con contraste 4.5:1 sobre el fondo teñido de su etiqueta.
Color tinta(String? hex, bool oscuro) {
  final c = _rgb(hex);
  final base = oscuro ? [24, 24, 27] : [255, 255, 255];
  final bg = [for (var i = 0; i < 3; i++) base[i] * 0.88 + c[i] * 0.12];
  final to = oscuro ? 255 : 0;
  final lb = _lum(bg);
  var out = c;
  for (var t = 0.0; t <= 1.0001; t += 0.05) {
    out = [for (final v in c) (v + (to - v) * t).round()];
    final lf = _lum(out);
    if ((math.max(lf, lb) + 0.05) / (math.min(lf, lb) + 0.05) >= 4.5) break;
  }
  return Color(0xFF000000 | (out[0] << 16) | (out[1] << 8) | out[2]);
}

/// (edgeVars) filete para un color casi igual al fondo (blanco en claro, negro en oscuro); null si contrasta solo.
Color? filete(String? hex, bool oscuro) {
  final c = _rgb(hex);
  double cr(List<int> b) {
    final a = _lum(c), d = _lum(b);
    return (math.max(a, d) + 0.05) / (math.min(a, d) + 0.05);
  }
  if (oscuro) return cr([24, 24, 27]) < 1.5 ? const Color(0x66FFFFFF) : null;
  return cr([255, 255, 255]) < 1.5 ? const Color(0x4D000000) : null;
}

/// (getUniqueColor) el color de la paleta más alejado de los entornos que ya existen.
String colorUnico(Iterable<String> existentes) {
  const candidatos = [
    '#ef4444', '#f97316', '#f59e0b', '#eab308', '#84cc16', '#22c55e', '#10b981', '#14b8a6', '#06b6d4',
    '#0ea5e9', '#3b82f6', '#6366f1', '#8b5cf6', '#a855f7', '#d946ef', '#ec4899', '#f43f5e',
    '#dc2626', '#ea580c', '#d97706', '#ca8a04', '#65a30d', '#16a34a', '#059669', '#0d9488', '#0891b2',
    '#0284c7', '#2563eb', '#4f46e5', '#7c3aed', '#9333ea', '#c026d3', '#db2777', '#e11d48'
  ];
  final ex = existentes.map(_rgb).toList();
  if (ex.isEmpty) return candidatos[0];
  var mejor = candidatos[0];
  var maxMin = -1.0;
  for (final cand in candidatos) {
    final c = _rgb(cand);
    var minD = double.infinity;
    for (final e in ex) {
      final d = math.sqrt(math.pow(c[0] - e[0], 2) + math.pow(c[1] - e[1], 2) + math.pow(c[2] - e[2], 2));
      if (d < minD) minD = d;
    }
    if (minD > maxMin) {
      maxMin = minD;
      mejor = cand;
    }
  }
  return mejor;
}

// ── Búsqueda sin tildes ───────────────────────────────────────────────────────────

const _conTilde = 'áàâäãåÁÀÂÄÃÅéèêëÉÈÊËíìîïÍÌÎÏóòôöõÓÒÔÖÕúùûüÚÙÛÜñÑçÇýÿÝ';
const _sinTilde = 'aaaaaaAAAAAAeeeeEEEEiiiiIIIIoooooOOOOOuuuuUUUUnNcCyyY';

/// Saca tildes, diéresis y la tilde de la ñ (como normalize('NFD') + quitar marcas).
String sinTildes(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = _conTilde.indexOf(ch);
    if (i >= 0) {
      b.write(_sinTilde[i]);
    } else if (r >= 0x300 && r <= 0x36F) {
      // marca combinable suelta: se descarta
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

/// (srchNorm / iaNorm) sin tildes, minúsculas, espacios simples.
String normalizar(Object? v) => sinTildes(v?.toString() ?? '').toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// (srchMatch) ¿todas las palabras buscadas aparecen en alguna parte? (los números de 3+ cifras también solo con dígitos).
bool coincideBusqueda(String consulta, List<String?> partes) {
  final q = normalizar(consulta);
  if (q.isEmpty) return true;
  final hay = normalizar(partes.map((p) => p ?? '').join(' | '));
  final digitos = partes.map((p) => p ?? '').join(' ').replaceAll(RegExp(r'\D'), '');
  return q.split(' ').every((w) => hay.contains(w) || (RegExp(r'^\d{3,}$').hasMatch(w) && digitos.contains(w)));
}
