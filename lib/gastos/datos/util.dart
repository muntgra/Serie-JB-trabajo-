// =====================================================================================
//  UTILIDADES — dinero en formato argentino, fechas, búsqueda y colores
// =====================================================================================
//  Copias fieles de las funciones chicas del HTML original (sección «2. UTILIDADES»):
//    money / moneyC / compactMoney / sci / moneyShort / pctTxt   → dinero, $1.234.567,50
//    parseAmount                                                → "12.500,50" → 12500.5
//    iso / parseISO / dayWords / shiftDay                       → fechas 'AAAA-MM-DD' locales
//    norm                                                       → texto sin tildes ni mayúsculas
//  Todo es puro (sin estado): se puede probar sin pantalla (test/datos_test.dart).
//
//  NÚMEROS EXAGERADOS (ej: un gúgol = 10^100): ningún monto puede romper la pantalla. money()
//  escribe compacto («$2,5 trillones», «$1 × 10¹⁰⁰») cuando el número completo no entraría.
//  Escala larga en español (la de Argentina): millón 10^6, billón 10^12, trillón 10^18...
// =====================================================================================

import 'dart:math' as math;
import 'dart:ui' show Color;

const meses = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const dias = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];

/// Monto máximo aceptado (por encima, los números se rompen: Infinity).
const maxMonto = 1e300;
const _moneyMax = 20;

// ── Números con formato es-AR ──────────────────────────────────────────────────────

String _miles(String entero) {
  final b = StringBuffer();
  for (var i = 0; i < entero.length; i++) {
    if (i > 0 && (entero.length - i) % 3 == 0) b.write('.');
    b.write(entero[i]);
  }
  return b.toString();
}

/// Número con separador de miles «.» y decimales «,» (Intl.NumberFormat('es-AR')).
/// [maxDec] decimales como máximo (sin ceros de más), [minDec] como mínimo.
String numeroAR(num n, {int maxDec = 0, int minDec = 0}) {
  final v = n.toDouble().abs();
  String fijo;
  if (v >= 1e21) {
    // toStringAsFixed no sirve para números tan grandes: entero exacto con BigInt
    fijo = BigInt.from(v.roundToDouble()).toString();
    if (minDec > 0) fijo += '.${'0' * minDec}';
  } else {
    fijo = v.toStringAsFixed(maxDec);
  }
  var partes = fijo.split('.');
  var ent = partes[0], dec = partes.length > 1 ? partes[1] : '';
  while (dec.length > minDec && dec.endsWith('0')) {
    dec = dec.substring(0, dec.length - 1);
  }
  final s = _miles(ent) + (dec.isNotEmpty ? ',$dec' : '');
  return (n < 0 && s.replaceAll(RegExp(r'[0.,]'), '').isNotEmpty) ? '-$s' : s;
}

const _sup = {'0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹', '-': '⁻'};

/// "1,23 × 10¹⁰⁰" (mantisa con hasta 2 decimales; corrige el redondeo 9,999 → 10).
String sci(double a) {
  var e = (math.log(a) / math.ln10).floor();
  var m = (a / math.pow(10.0, e) * 100).round() / 100; // (10.0: con 10 entero, 10^100 no entra en un int)
  if (m >= 10) {
    m = 1;
    e++;
  }
  return '${numeroAR(m, maxDec: 2)} × 10${'$e'.split('').map((c) => _sup[c] ?? c).join()}';
}

const _escalas = [
  (1e60, 'decillón', 'decillones'), (1e54, 'nonillón', 'nonillones'), (1e48, 'octillón', 'octillones'), (1e42, 'septillón', 'septillones'), (1e36, 'sextillón', 'sextillones'),
  (1e30, 'quintillón', 'quintillones'), (1e24, 'cuatrillón', 'cuatrillones'), (1e18, 'trillón', 'trillones'), (1e12, 'billón', 'billones'), (1e6, 'millón', 'millones'),
];

String _pre(num n, bool sign) => '${n < 0 ? '-' : (sign && n > 0 ? '+' : '')}\$';

/// "$2,5 millones", "$1 billón", "$3 × 10⁸⁰". Debajo de un millón, el formato normal.
String compactMoney(num n, [bool sign = false]) {
  final a = n.abs().toDouble();
  final pre = _pre(n, sign);
  if (!a.isFinite) return '$pre∞';
  if (a < 1e6) return pre + numeroAR(a.roundToDouble());
  if (a >= 1e66) return pre + sci(a);
  final e = _escalas.firstWhere((x) => a >= x.$1);
  final v = a / e.$1;
  final vs = numeroAR(v, maxDec: v >= 100 ? 0 : (v >= 10 ? 1 : 2));
  return '$pre$vs ${vs == '1' ? e.$2 : e.$3}';
}

/// Dinero es-AR: $1.234.567 (con centavos solo si el monto los tiene). [sign]: +$ para positivos.
String money(num n, [bool sign = false]) {
  final a = n.abs().toDouble();
  if (!a.isFinite) return compactMoney(n, sign);
  if (a >= 1e15) {
    final full = numeroAR(a.roundToDouble());
    if (full.length + 2 > _moneyMax) return compactMoney(n, sign);
  }
  final redondo = (a * 100).round() / 100;
  final s = (redondo == redondo.truncateToDouble() && (a - a.roundToDouble()).abs() < 0.005) ? numeroAR(a.roundToDouble()) : numeroAR(a, maxDec: 2, minDec: 2);
  return _pre(n, sign) + s;
}

/// Para lugares angostos: compacta si el texto completo pasa de [max] caracteres.
String moneyC(num n, int max, [bool sign = false]) {
  final f = money(n, sign);
  return f.length <= max ? f : compactMoney(n, sign);
}

/// Montos grandes (tarjetas y totales): sin centavos.
String moneyR(num n, [bool sign = false]) => money(n.toDouble().roundToDouble(), sign);

/// Abreviado para espacios chicos: "$1,2 M", "350 mil"; desde un billón, "× 10ⁿ".
String moneyShort(num n) {
  final a = n.abs().toDouble();
  final cuerpo = a >= 1e12
      ? sci(a)
      : a >= 1e6
          ? '${(a / 1e6).toStringAsFixed(a >= 1e7 ? 0 : 1).replaceAll('.', ',')} M'
          : a >= 1e3
              ? '${(a / 1e3).round()} mil'
              : '${a.round()}';
  return '${n < 0 ? '-' : ''}\$$cuerpo';
}

/// Porcentaje sin decimales, con tope (con montos absurdos una variación da millones de %).
String pctTxt(num p) {
  final a = p.abs();
  return (!a.isFinite || a >= 10000) ? '>9.999' : numeroAR(a.toDouble().roundToDouble());
}

/// "12.500", "12500,50", "12.500,50", "$ 12500.5" → número (o null).
double? parseAmount(String? v) {
  var s = (v ?? '').replaceAll(RegExp(r'[\s$]'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceFirst(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  if (!RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$').hasMatch(s)) return null;
  final n = double.tryParse(s);
  return (n != null && n.isFinite) ? n : null;
}

/// Número de un dato (respaldo, archivo): número o texto numérico; si no, null.
double? numeroDe(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) {
    final t = v.trim();
    if (t.isEmpty) return 0;
    return double.tryParse(t);
  }
  return null;
}

/// 12.0 → 12 (así el .json queda igual que el del HTML: 1500 y no 1500.0).
num limpiarNum(num n) => (n is double && n.isFinite && n == n.truncateToDouble() && n.abs() < 9e15) ? n.toInt() : n;

// ── Fechas ('AAAA-MM-DD', siempre locales) ────────────────────────────────────────

String _dos(int n) => n.toString().padLeft(2, '0');

/// Fecha LOCAL como 'AAAA-MM-DD'.
String iso(DateTime d) => '${d.year}-${_dos(d.month)}-${_dos(d.day)}';
String hoy() => iso(DateTime.now());

/// 'AAAA-MM-DD' → fecha (null si no existe, ej: 2026-02-30).
DateTime? parseISO(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
  final f = DateTime(y, mo, d);
  return (f.month == mo && f.day == d) ? f : null;
}

/// Día de la semana como en el HTML (0 = domingo).
int diaSemana(DateTime d) => d.weekday % 7;

String shiftDay(String d, int n) {
  final x = parseISO(d) ?? parseISO(hoy())!;
  return iso(DateTime(x.year, x.month, x.day + n));
}

/// "Martes 17 de noviembre · hoy" (para leer la fecha sin interpretar el campo).
String dayWords(String d) {
  final x = parseISO(d);
  if (x == null) return 'Fecha inválida';
  final h = hoy();
  final rel = d == h ? ' · hoy' : (d == shiftDay(h, -1) ? ' · ayer' : (d == shiftDay(h, 1) ? ' · mañana' : ''));
  return '${dias[diaSemana(x)]} ${x.day} de ${meses[x.month - 1].toLowerCase()}${x.year != DateTime.now().year ? ' de ${x.year}' : ''}$rel';
}

/// "17 nov 2026, 15:20".
String fmtSaved(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${d.day} ${m[d.month - 1]} ${d.year}, ${_dos(d.hour)}:${_dos(d.minute)}';
}

/// Hora "HH:MM".
final horaRE = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

// ── Texto ──────────────────────────────────────────────────────────────────────────

const _conTilde = 'áàâäãåÁÀÂÄÃÅéèêëÉÈÊËíìîïÍÌÎÏóòôöõÓÒÔÖÕúùûüÚÙÛÜñÑçÇýÿÝ';
const _sinTilde = 'aaaaaaAAAAAAeeeeEEEEiiiiIIIIoooooOOOOOuuuuUUUUnNcCyyY';

String sinTildes(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = _conTilde.indexOf(ch);
    b.write(i >= 0 ? _sinTilde[i] : ch);
  }
  return b.toString();
}

/// (norm) texto sin tildes ni mayúsculas, para que el buscador encuentre "cafe" aunque diga "Café".
String norm(Object? s) => sinTildes(s?.toString() ?? '').toLowerCase().trim();

/// Id nuevo para cada movimiento (tiempo + azar), como uid() del HTML.
String uid() {
  final r = math.Random();
  const c = '0123456789abcdefghijklmnopqrstuvwxyz';
  return 'e${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${List.generate(4, (_) => c[r.nextInt(36)]).join()}';
}

// ── Colores ────────────────────────────────────────────────────────────────────────

bool esColorHex(dynamic v) => v is String && RegExp(r'^#[0-9a-f]{6}$', caseSensitive: false).hasMatch(v);

Color colorDe(String? hex, [int porDefecto = 0xFF71717A]) {
  if (!esColorHex(hex)) return Color(porDefecto);
  return Color(0xFF000000 | int.parse(hex!.substring(1), radix: 16));
}

/// Colores sugeridos al crear una categoría/fuente (PALETTE del HTML).
const paleta = ['#ef4444', '#f97316', '#f59e0b', '#eab308', '#84cc16', '#10b981', '#14b8a6', '#0ea5e9', '#3b82f6', '#6366f1', '#8b5cf6', '#d946ef', '#ec4899', '#94a3b8'];
