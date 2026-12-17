// =====================================================================================
//  INTELIGENCIA ARTIFICIAL — «Prompt para la IA» + «Pegar de la IA» (como en el Registro de
//  Trabajo JB, adaptado a los gastos)
// =====================================================================================
//  Para qué: Javier le dicta a una IA de chat (ChatGPT, Gemini, Claude…) lo que gastó y cobró
//  («hoy a las 3 gasté 3.500 en el súper») y la IA le devuelve, en cada respuesta, una lista y un
//  CÓDIGO (JSON) que la app entiende: con «Pegar de la IA» se cargan los movimientos solos.
//
//  · PROMPT: assets/textos/prompt_ia.txt (texto fijo) + contextoIA() (PARTE 8, armada en el
//    momento: la fecha de hoy y las categorías y fuentes actuales, con su nombre exacto).
//  · CÓDIGO: { registro: "gastos-jb", version: 1, movimientos: [ { tipo, fecha, hora, monto,
//    descripcion, detalle, categoria } ] } — lo describe la PARTE 6 del prompt. El código trae
//    SIEMPRE todos los movimientos del chat: los que ya están cargados se reconocen y no se
//    vuelven a agregar (mismo tipo, fecha, monto y descripción).
//  · parsearCodigoIA() NO modifica nada: devuelve los movimientos ya normalizados al formato del
//    registro (con la categoría resuelta o «nueva»), los avisos y cuáles ya estaban.
//    Es tolerante con lo que agregan los chats y WhatsApp al copiar: texto alrededor, ```,
//    comillas tipográficas, comas de más, espacios duros, montos «$3.500,50», horas «3 pm»,
//    fechas DD/MM, la lista sola sin el objeto de afuera.
//  · CORRECCIONES: si la IA corrigió algo que ya pegaste («no, eran 3.000»), el código trae la
//    versión nueva y ya no la vieja: se reconoce (MovIA.corrige) y al agregar REEMPLAZA a la que
//    tenías, en vez de dejar los dos.
//  · aplicarIA() agrega los elegidos (y crea las categorías nuevas) en UN solo cambio, así se
//    guardan, se exportan y se sincronizan como cualquier movimiento.
// =====================================================================================

import 'dart:convert';

import 'gastos.dart';
import 'util.dart';

const iaMaxMovimientos = 500, iaMaxTexto = 200000;

/// Un movimiento leído del código de la IA.
class MovIA {
  MovIA({required this.mov, required this.categoria, required this.catNueva, required this.yaEsta, required this.parecido, this.corrige});
  /// listo para Gastos.guardarMovimiento: { k, d, hr?, a, t, c } (c = id, o null si la categoría es nueva)
  final Mov mov;
  /// nombre de la categoría / fuente (el de la lista, o el nuevo que propuso la IA)
  final String categoria;
  /// la categoría no existe: se crea al agregar
  final bool catNueva;
  /// ya hay uno igual cargado (mismo tipo, fecha, monto y descripción): no se agrega de nuevo
  final bool yaEsta;
  /// hay uno con el mismo tipo, fecha y monto pero otra descripción (¿una corrección?)
  final bool parecido;
  /// CORRECCIÓN: el movimiento que ya tenías cargado y que este corrige («no, la SUBE fue de
  /// 3.000»). Se reconoce porque el código ya NO trae la versión vieja (el código trae siempre
  /// TODO el chat) y la nueva coincide en tipo, fecha y descripción, con otro monto. Al
  /// agregar, se REEMPLAZA ese movimiento en vez de sumar uno repetido.
  final Mov? corrige;

  /// El mismo, pero agregado como uno nuevo (sin reemplazar al que tenías).
  MovIA comoNuevo() => MovIA(mov: mov, categoria: categoria, catNueva: catNueva, yaEsta: yaEsta, parecido: parecido);
}

class LecturaIA {
  LecturaIA(this.movimientos, this.avisos);
  final List<MovIA> movimientos;
  final List<String> avisos;
  int get nuevos => movimientos.where((m) => !m.yaEsta).length;
}

// ── El prompt ─────────────────────────────────────────────────────────────────────────

/// Cuántos días hacia atrás lleva «Lo que ya cargué» (y como mucho cuántos movimientos).
const diasRecientesIA = 7, maxRecientesIA = 80;

/// Lo cargado en los últimos [diasRecientesIA] días (lo más nuevo primero, con tope).
List<Mov> recientesIA(Gastos s, {DateTime? ahora}) {
  final now = ahora ?? DateTime.now();
  final desde = iso(DateTime(now.year, now.month, now.day).subtract(const Duration(days: diasRecientesIA - 1)));
  final hoy = iso(now);
  final l = s.entries.where((e) => (e['d'] as String).compareTo(desde) >= 0 && (e['d'] as String).compareTo(hoy) <= 0).toList()
    ..sort((a, b) => '${b['d']} ${b['hr'] ?? ''}'.compareTo('${a['d']} ${a['hr'] ?? ''}'));
  return l.take(maxRecientesIA).toList();
}

/// PARTE 8 del prompt: la fecha de hoy y las categorías y fuentes con su nombre exacto; según
/// [opciones] (Gastos.iaOpciones) sin las listas, o con lo cargado en los últimos días.
String contextoIA(Gastos s, {DateTime? ahora, Map<String, bool>? opciones}) {
  final now = ahora ?? DateTime.now();
  final hoyIso = iso(now);
  final o = opciones ?? s.iaOpciones;
  final listas = o['listas'] != false, recientes = o['recientes'] == true;
  final rec = recientes ? recientesIA(s, ahora: now) : const <Mov>[];
  String monto(num a) {
    final n = a.round() == a ? a.round().toString() : a.toStringAsFixed(2).replaceAll('.', ',');
    return n.replaceAllMapped(RegExp(r'^(\d+)'), (m) => m[1]!.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.'));
  }
  final l = <String>[
    '══════════════════════════════════',
    'PARTE 8. MIS DATOS ACTUALES (salen de mi registro)',
    '══════════════════════════════════',
    'Copié este prompt el ${dias[diaSemana(now)].toLowerCase()} ${now.day} de ${meses[now.month - 1].toLowerCase()} de ${now.year} ($hoyIso) a las ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}. Ese es «hoy».',
    if (listas) ...[
      '',
      'CATEGORÍAS DE GASTOS (nombre exacto para "categoria" cuando "tipo" es "gasto"):',
      for (final c in s.cats) '• ${c['name']}',
      if (s.cats.isEmpty) '• (todavía no hay categorías)',
      '',
      'FUENTES DE INGRESOS (nombre exacto para "categoria" cuando "tipo" es "ingreso"):',
      for (final c in s.srcs) '• ${c['name']}',
      if (s.srcs.isEmpty) '• (todavía no hay fuentes)',
    ] else ...[
      '',
      'CATEGORÍAS Y FUENTES: no te las paso esta vez. Usá nombres cortos y claros (ej.: «Supermercado», «Transporte», «Sueldo»); mi registro los reconoce o los crea al pegar.',
    ],
    if (recientes) ...[
      '',
      'LO QUE YA CARGUÉ EN MI REGISTRO (últimos $diasRecientesIA días, lo más nuevo primero). Ya está anotado: NO lo pongas en el código. Sirve para que sepas qué hay si te pido corregir algo («la SUBE de ayer era 3.000»): en ese caso sí, ponelo en el código con el dato corregido y la misma fecha y descripción.',
      for (final e in rec) '• ${e['d']}${(e['hr'] ?? '').toString().isNotEmpty ? ' ${e['hr']}' : ''} · ${e['k'] == 'i' ? 'ingreso' : 'gasto'} · \$${monto(e['a'] as num)} · ${s.catOf(e['k'] as String, e['c'])['name']} · ${(e['t'] ?? '').toString().split('\n').first}',
      if (rec.isEmpty) '• (nada en estos días)',
    ],
  ];
  return l.join('\n');
}

/// El prompt completo: [base] es el texto de assets/textos/prompt_ia.txt.
String armarPromptIA(String base, Gastos s, {DateTime? ahora, Map<String, bool>? opciones}) => '${base.trim()}\n\n${contextoIA(s, ahora: ahora, opciones: opciones)}\n';

/// Caracteres reales (un emoji cuenta 1).
int caracteres(String t) => t.runes.length;

// ── Leer el código ────────────────────────────────────────────────────────────────────

/// Texto de un dato: sin etiquetas HTML ni negritas de Markdown, espacios prolijos, con tope.
String _texto(Object? v, [int max = 300]) {
  if (v == null || v is Map || v is List) return '';
  var t = v.toString().replaceAll(RegExp(r'\r\n?'), '\n');
  t = t.replaceAll(RegExp(r'</?[a-z][^>]*>', caseSensitive: false), '').replaceAll(RegExp(r'\*\*|__'), '');
  t = t.replaceAll(RegExp(r'[ \t ]+'), ' ').replaceAll(RegExp(r' *\n *'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return t.length > max ? t.substring(0, max).trim() : t;
}

/// Monto: número, o texto «$3.500,50», «3500», «3.500», «1,250.50» (se toma como lo escribe un
/// argentino; si trae coma y punto, el último separa los decimales). null si no es un monto.
double? montoIA(Object? v) {
  if (v is num) return v.isFinite ? v.toDouble() : null;
  if (v is! String) return null;
  var t = v.replaceAll(RegExp(r'[\s $]|ars|pesos?', caseSensitive: false), '');
  if (t.isEmpty) return null;
  final coma = t.lastIndexOf(','), punto = t.lastIndexOf('.');
  if (coma >= 0 && punto >= 0) {
    // los dos: el que va último son los decimales
    t = coma > punto ? t.replaceAll('.', '').replaceFirst(',', '.') : t.replaceAll(',', '');
  }
  return parseAmount(t);
}

/// Hora: "15:30", "15.30", "15 hs", "3 pm", "3:30 p. m.", "9 de la mañana". '' si está vacía;
/// null si hay algo que no es una hora.
String? horaIA(Object? v) {
  var t = norm(v is num ? '$v' : (v is String ? v : ''));
  t = t.replaceAllMapped(RegExp(r'\b([ap])\s*\.?\s*m\s*\.?(?=\s|$)'), (m) => '${m[1]}m');
  t = t.replaceAll(RegExp(r'\s*(hs|h|horas|hrs)\.?(?=\s|$)'), '').trim();
  if (t.isEmpty) return '';
  var ap = '';
  final parte = RegExp(r'\s*de la (manana|tarde|noche|madrugada)$').firstMatch(t);
  if (parte != null) {
    ap = (parte[1] == 'tarde' || parte[1] == 'noche') ? 'pm' : 'am';
    t = t.substring(0, parte.start);
  }
  final m = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?$').firstMatch(t.trim());
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final mi = m[2] == null ? 0 : int.parse(m[2]!);
  if ((m[3] ?? '').isNotEmpty) ap = m[3]!;
  if (h > 23 || mi > 59 || (ap.isNotEmpty && (h < 1 || h > 12))) return null;
  if (ap == 'pm' && h < 12) h += 12;
  if (ap == 'am' && h == 12) h = 0;
  return '${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}';
}

/// Fecha: AAAA-MM-DD, DD/MM/AAAA, DD-MM-AA o DD/MM (año de [hoy]). null si no es una fecha real.
String? fechaIA(Object? v, DateTime hoy) {
  final t = _texto(v, 40);
  if (t.isEmpty) return null;
  int y, mo, d;
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  if (m != null) {
    y = int.parse(m[1]!);
    mo = int.parse(m[2]!);
    d = int.parse(m[3]!);
  } else if ((m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{2,4}))?$').firstMatch(t)) != null) {
    d = int.parse(m![1]!);
    mo = int.parse(m[2]!);
    y = m[3] != null ? int.parse(m[3]!) : hoy.year;
    if (y < 100) y += 2000;
  } else {
    return null;
  }
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d || y < 2000 || y > 2100) return null;
  return iso(dt);
}

/// Saca el JSON del texto pegado (aunque venga con explicación alrededor, ``` o arreglos que
/// meten los chats y WhatsApp).
Object _json(String txt) {
  var t = txt.replaceAll(' ', ' ').replaceAll(RegExp('[“”„«»]'), '"').replaceAll(RegExp('[‘’]'), "'").replaceFirst('﻿', '');
  // si hay un bloque ```…```, el último que tenga llaves o corchetes
  final bloques = RegExp(r'```[a-zA-Z]*\s*([\s\S]*?)```').allMatches(t).map((m) => m[1]!).where((b) => b.contains('{') || b.contains('[')).toList();
  if (bloques.isNotEmpty) t = bloques.last;
  // donde empieza: probamos con la primera «{» y con el primer «[» (un «[Lista]» en el texto de
  // arriba del código no tiene que romper la lectura)
  final b = t.lastIndexOf(RegExp(r'[}\]]'));
  final inicios = {t.indexOf('{'), t.indexOf('[')}.where((i) => i >= 0 && i < b).toList()..sort();
  if (inicios.isEmpty) throw const FormatException('No encontré el código. Copiá el bloque completo que te dio la IA (empieza con «{»).');
  for (final a in inicios) {
    final c = t.substring(a, b + 1);
    try {
      return jsonDecode(c) as Object;
    } catch (_) {
      // comas de más antes de } o ]
      try {
        return jsonDecode(c.replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!)) as Object;
      } catch (_) {}
    }
  }
  throw const FormatException('El código está incompleto o roto. Pedile a la IA «pasame el código de nuevo» y copialo entero.');
}

/// Lee el código de la IA. NO cambia nada del registro. Lanza FormatException con un mensaje
/// para mostrar si el texto no sirve.
LecturaIA parsearCodigoIA(Gastos s, String texto, {DateTime? ahora}) {
  if (texto.length > iaMaxTexto) throw const FormatException('El texto es demasiado largo para ser un código de la IA.');
  final hoy = ahora ?? DateTime.now();
  final raiz = _json(texto);
  final List lista;
  if (raiz is List) {
    lista = raiz;
  } else if (raiz is Map && raiz['movimientos'] is List) {
    lista = raiz['movimientos'] as List;
  } else if (raiz is Map && (raiz.containsKey('monto') || raiz.containsKey('tipo'))) {
    lista = [raiz]; // un movimiento solo, sin el objeto de afuera
  } else if (raiz is Map && raiz['type'] == 'boccanera_gastos_v1') {
    throw const FormatException('Eso es un respaldo de la app, no un código de la IA: usalo en ☰ → Importar respaldo.');
  } else {
    throw const FormatException('Ese código no es de este registro (no trae «movimientos»).');
  }
  if (lista.isEmpty) throw const FormatException('El código no trae ningún movimiento.');
  if (lista.length > iaMaxMovimientos) throw const FormatException('El código trae demasiados movimientos.');

  final avisos = <String>[];
  final out = <MovIA>[];
  // lo que ya está cargado: tipo|fecha|monto|descripción (y sin descripción, para «parecidos»)
  String llave(String k, String d, num a, [String t = '']) => '$k|$d|${(a * 100).round()}|${norm(t)}';
  final cargados = {for (final e in s.entries) llave(e['k'] as String, '${e['d']}', Gastos.monto(e), '${e['t']}'.split('\n').first)};
  final casi = {for (final e in s.entries) llave(e['k'] as String, '${e['d']}', Gastos.monto(e))};
  final enEsteCodigo = <String>{};
  final nuevas = <String, String>{}; // categorías nuevas: norm → nombre

  for (var i = 0; i < lista.length; i++) {
    final x = lista[i];
    final n = 'Movimiento ${i + 1}';
    if (x is! Map) {
      avisos.add('$n: no se entiende, se salteó.');
      continue;
    }
    final tipoTxt = norm(x['tipo'] ?? x['type'] ?? x['k']);
    final k = (tipoTxt.startsWith('ing') || tipoTxt == 'i' || tipoTxt.startsWith('cobr') || tipoTxt == 'entrada') ? 'i' : (tipoTxt.isEmpty || tipoTxt.startsWith('gas') || tipoTxt == 'g' || tipoTxt.startsWith('egr') || tipoTxt == 'salida') ? 'g' : '';
    if (k.isEmpty) {
      avisos.add('$n: el tipo «${_texto(x['tipo'], 20)}» no es gasto ni ingreso, se salteó.');
      continue;
    }
    final monto = montoIA(x['monto'] ?? x['importe'] ?? x['amount']);
    if (monto == null || monto <= 0) {
      avisos.add('$n: el monto «${_texto(x['monto'], 30)}» no es válido, se salteó.');
      continue;
    }
    if (monto > 1e15) {
      avisos.add('$n: el monto es demasiado grande, se salteó.');
      continue;
    }
    final fechaCruda = x['fecha'] ?? x['date'];
    var fecha = fechaIA(fechaCruda, hoy);
    if (fecha == null) {
      if (_texto(fechaCruda).isNotEmpty) avisos.add('$n: la fecha «${_texto(fechaCruda, 30)}» no se entiende: va con la de hoy.');
      fecha = iso(hoy);
    }
    final hr = horaIA(x['hora'] ?? x['time']);
    if (hr == null) avisos.add('$n: la hora «${_texto(x['hora'], 20)}» no se entiende: va sin hora.');
    final desc = _texto(x['descripcion'] ?? x['descripción'] ?? x['description'], 200);
    final detalle = _texto(x['detalle'] ?? x['nota'], 1500);
    // categoría: exacta (sin importar mayúsculas ni tildes); si no, una que la contenga; si no, nueva
    final lista2 = s.listaDe(k);
    final catTxt = _texto(x['categoria'] ?? x['categoría'] ?? x['fuente'] ?? x['category'], 40);
    Map<String, dynamic>? cat = lista2.where((c) => norm(c['name']) == norm(catTxt)).firstOrNull;
    if (cat == null && norm(catTxt).length >= 3) {
      // (los dos de 3 letras o más: una categoría «TV» no tiene que «contener» a cualquier cosa)
      cat = lista2.where((c) => norm(c['name']).length >= 3 && (norm(c['name']).contains(norm(catTxt)) || norm(catTxt).contains(norm(c['name'])))).firstOrNull;
    }
    var nombreCat = cat?['name'] as String? ?? catTxt.toUpperCase();
    var nueva = false;
    if (cat == null) {
      if (catTxt.isEmpty) {
        final def = lista2.where((c) => c['id'] == s.defCat(k)).firstOrNull ?? lista2.firstOrNull;
        if (def != null) {
          cat = def;
          nombreCat = def['name'] as String;
          avisos.add('$n: sin ${k == 'g' ? 'categoría' : 'fuente'}, va en «$nombreCat».');
        } else {
          nombreCat = k == 'g' ? 'VARIOS' : 'OTROS';
          nueva = true;
        }
      } else {
        nombreCat = nuevas.putIfAbsent(norm(catTxt), () => catTxt.toUpperCase());
        nueva = true;
      }
    }
    final t = [if (desc.isNotEmpty) desc else _capital(nombreCat), if (detalle.isNotEmpty) detalle].join('\n');
    final mov = <String, dynamic>{'k': k, 'd': fecha, if (hr != null && hr.isNotEmpty) 'hr': hr, 'a': limpiarNum((monto * 100).round() / 100), 't': t, 'c': cat?['id']};
    final ll = llave(k, fecha, monto, t.split('\n').first);
    final yaEsta = cargados.contains(ll) || enEsteCodigo.contains(ll);
    if (enEsteCodigo.contains(ll)) avisos.add('$n: está repetido en el código, va una sola vez.');
    enEsteCodigo.add(ll);
    out.add(MovIA(mov: mov, categoria: nombreCat, catNueva: nueva, yaEsta: yaEsta, parecido: !yaEsta && casi.contains(llave(k, fecha, monto))));
  }
  if (out.isEmpty) throw FormatException(avisos.isEmpty ? 'El código no trae ningún movimiento válido.' : avisos.join('\n'));
  return LecturaIA(_conCorrecciones(s, out, enEsteCodigo, llave), avisos);
}

/// Busca, para cada movimiento NUEVO del código, si corrige a uno que ya estaba cargado (ver
/// MovIA.corrige). Solo cuenta un cargado que el código ya no trae tal cual (si lo trae, el nuevo
/// es otro movimiento de verdad), del mismo tipo, fecha y descripción, con otro monto. Cada
/// cargado se corrige una sola vez. En la ventana se puede elegir «agregarlo como nuevo».
List<MovIA> _conCorrecciones(Gastos s, List<MovIA> l, Set<String> enEsteCodigo, String Function(String, String, num, [String]) llave) {
  final usados = <String>{};
  String desc(Mov e) => norm('${e['t']}'.split('\n').first);
  return [
    for (final m in l)
      if (m.yaEsta)
        m
      else
        () {
          final k = m.mov['k'], d = m.mov['d'], a = Gastos.monto(m.mov);
          final viejo = s.entries.where((e) {
            if (e['k'] != k || e['d'] != d || usados.contains(e['id'])) return false;
            if (enEsteCodigo.contains(llave(k as String, '$d', Gastos.monto(e), '${e['t']}'.split('\n').first))) return false;
            // misma descripción, otro monto («no, la SUBE fue de 3.000»). (Mismo monto con otra
            // descripción NO: podría ser otro gasto de verdad; eso queda como «parecido».)
            final mismoMonto = (Gastos.monto(e) * 100).round() == (a * 100).round();
            return !mismoMonto && desc(e).isNotEmpty && desc(e) == desc(m.mov);
          }).firstOrNull;
          if (viejo == null) return m;
          usados.add(viejo['id'] as String);
          return MovIA(mov: m.mov, categoria: m.categoria, catNueva: m.catNueva, yaEsta: false, parecido: false, corrige: viejo);
        }(),
  ];
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

/// Agrega los movimientos elegidos (creando las categorías / fuentes nuevas que hagan falta).
/// Devuelve los ids agregados (para «Deshacer»).
List<String> aplicarIA(Gastos s, List<MovIA> elegidos) {
  final ids = <String>[];
  for (final m in elegidos) {
    final mov = Map<String, dynamic>.from(m.mov);
    final k = mov['k'] as String;
    if (mov['c'] == null) {
      final existe = s.listaDe(k).where((c) => norm(c['name']) == norm(m.categoria)).firstOrNull;
      mov['c'] = existe?['id'] ?? s.crearCategoria(k, m.categoria, paleta[s.listaDe(k).length % paleta.length]);
    }
    // una corrección reemplaza al que ya estaba (mismo id: también se corrige en el otro aparato)
    final viejo = m.corrige?['id'] as String?;
    final sigue = viejo != null && s.entries.any((e) => e['id'] == viejo);
    ids.add(s.guardarMovimiento(mov, id: sigue ? viejo : null));
  }
  return ids;
}
