// =====================================================================================
//  INTELIGENCIA ARTIFICIAL — «Prompt para la IA» + «Pegar de la IA» (como en las otras apps JB,
//  adaptado a los presupuestos)
// =====================================================================================
//  Para qué: Javier le cuenta a una IA de chat (ChatGPT, Gemini, Claude…) el trabajo que tiene
//  que presupuestar («cuatro tomas dobles embutidos en el living y cambiar el plafón»). La IA le
//  pregunta lo que falta, lo calcula con la tabla AAIERIC (costos sugeridos de mano de obra) con
//  precios redondos, y le devuelve el presupuesto y un CÓDIGO (JSON) que la app entiende: con
//  «Pegar de la IA» el presupuesto se arma solo.
//
//  · PROMPT: assets/textos/prompt_ia.txt (texto fijo, con las reglas, el paso a paso y el formato
//    del código) + assets/textos/tabla_aaieric.txt (la tabla, PARTE 9; para cambiarla por una
//    edición nueva se reemplaza ese archivo) + contextoIA() (PARTE 10, armada en el momento:
//    hoy, Mis datos, la matrícula, las aclaraciones de siempre, los contactos frecuentes y los
//    trabajos e ítems con precio que ya se presupuestaron).
//  · CÓDIGO: { registro: "presupuestos-jb", version: 1, presupuesto: { codigo, titulo, fecha,
//    descripcion, cliente {nombre, direccion, telefono, email, cuit, contacto}, items
//    [{descripcion, cantidad, precio}], aclaraciones [texto], matricula } } — PARTE 8 del prompt.
//  · leerCodigoIA() NO modifica nada: arma el Presupuesto (con Mis datos, las aclaraciones de
//    siempre + las nuevas y, si el cliente está en los contactos frecuentes, lo que falte de su
//    teléfono, email, dirección y link del mapa) y dice si ya existe (mismo "codigo" → se
//    ACTUALIZA ese, manteniendo su estado y su papelera; si no, es uno nuevo).
//    Es tolerante con lo que agregan los chats y WhatsApp al copiar: texto alrededor, ```,
//    comillas tipográficas, comas de más, espacios duros, precios «$89.000» o «89.000,50».
//  · Todo lo que entra pasa por leerPresupuesto (los mismos topes y validaciones que un .json).
// =====================================================================================

import 'dart:convert';

import 'editor.dart';
import 'frecuentes.dart';
import 'presupuesto.dart';

/// Topes del código de la IA (pegar algo gigante no cuelga la app).
const iaMaxTexto = 400000;

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

// ── El prompt ─────────────────────────────────────────────────────────────────────────

/// El prompt entero: el texto fijo con la tabla AAIERIC (PARTE 9) y mis datos de hoy (PARTE 10).
String armarPromptIA(String base, String tabla, Editor ed, {DateTime? ahora}) =>
    base.replaceFirst('{{TABLA_AAIERIC}}', tabla.trim()).replaceFirst('{{CONTEXTO}}', contextoIA(ed, ahora: ahora));

/// PARTE 10 del prompt: lo que sale de la app en el momento de copiarlo.
String contextoIA(Editor ed, {DateTime? ahora}) {
  final now = ahora ?? DateTime.now();
  String limpio(String? s, [int tope = 160]) {
    final t = (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > tope ? '${t.substring(0, tope)}…' : t;
  }

  final md = ed.misDatos;
  final l = <String>[
    '══════════════════════════════════',
    'PARTE 10. MIS DATOS DE HOY (salen de mi app)',
    '══════════════════════════════════',
    'Copié este prompt el ${_dias[now.weekday - 1]} ${now.day} de ${_meses[now.month - 1]} de ${now.year} (${isoDia(now)}). Ese es «hoy».',
    '',
    'YO (ya están en la app: NO van en el código):',
    '• ${[limpio(md['name']), limpio(md['profession']), limpio(md['zone'])].where((x) => x.isNotEmpty).join(' · ').ifEmpty('Javier Boccanera · Electricista matriculado')}',
    if (limpio(md['license']).isNotEmpty) '• Matrícula: ${limpio(md['license'])} (en la app, con el link para verificarla)',
    '',
    'MIS ACLARACIONES DE SIEMPRE (la app las pone sola al pie de cada presupuesto; no las repitas):',
    for (final e in ed.aclaraciones)
      if (e.text.trim().isNotEmpty) '• ${limpio(e.text, 300)}${e.link.trim().isNotEmpty ? ' (con link: ${limpio(e.link, 200)})' : ''}',
    if (ed.aclaraciones.every((e) => e.text.trim().isEmpty)) '• (todavía no tengo)',
  ];

  // contactos frecuentes (los más recientes primero), con su dirección
  final cons = [...ed.contactos]..sort((a, b) => b.modificado.compareTo(a.modificado));
  l
    ..add('')
    ..add('MIS CONTACTOS FRECUENTES (si el cliente es uno de estos, usá el nombre tal cual):');
  for (final c in cons.take(60)) {
    final dirs = c.direcciones.map((d) => d.texto).where((t) => t.isNotEmpty).join(' / ');
    l.add('• ${limpio(c.nombre, 80)}${dirs.isNotEmpty ? ' — ${limpio(dirs, 160)}' : ''}');
  }
  if (cons.isEmpty) l.add('• (todavía no tengo)');
  if (cons.length > 60) l.add('• (y ${cons.length - 60} más)');

  // trabajos que ya presupuesté (los últimos), para el estilo y el nivel de precios
  final pres = [...ed.lista.where((p) => p.tieneContenido)]..sort((a, b) => (b.job['date'] ?? '').compareTo(a.job['date'] ?? ''));
  l
    ..add('')
    ..add('MIS ÚLTIMOS PRESUPUESTOS (fecha · trabajo · total · estado), para que veas cómo trabajo y qué cobro:');
  for (final p in pres.take(25)) {
    final t = limpio(p.job['title'], 80);
    l.add('• ${fechaLarga(p.job['date'])} · ${t.isEmpty ? limpio(p.client['name'], 60) : t} · ${fmtMoney(p.total)} · ${nombreEstado(p.estado)}');
  }
  if (pres.isEmpty) l.add('• (todavía no tengo)');

  // ítems con precio que ya usé (el más reciente de cada uno), con su fecha: la plata pierde
  // valor, así que un precio viejo es una referencia, no un precio para copiar
  final vistos = <String>{};
  final its = <String>[];
  for (final p in pres) {
    for (final it in p.items) {
      final d = limpio(it.desc, 110);
      final precio = parseMoney(it.price);
      if (d.isEmpty || precio == null || precio <= 0) continue;
      if (!vistos.add(normal(d))) continue;
      final q = parseQty(it.qty);
      its.add('• ${fechaLarga(p.job['date'])} · $d${q != null && q != 1 ? ' · ${fmtQty(q)} u.' : ''} · ${fmtMoney(precio)} c/u');
      if (its.length >= 50) break;
    }
    if (its.length >= 50) break;
  }
  l
    ..add('')
    ..add('ÍTEMS Y PRECIOS QUE YA USÉ (el más reciente de cada uno, con su fecha: son referencia, la plata pierde valor):')
    ..addAll(its);
  if (its.isEmpty) l.add('• (todavía no tengo)');
  return l.join('\n');
}

extension on String {
  String ifEmpty(String otro) => trim().isEmpty ? otro : this;
}

// ── Pegar el código ───────────────────────────────────────────────────────────────────

/// Lo que se leyó del código de la IA.
class LecturaIA {
  LecturaIA(this.presupuesto, {this.existente, this.avisos = const []});
  /// El presupuesto armado (con el id del "codigo" de la IA).
  final Presupuesto presupuesto;
  /// Si ya hay uno con ese "codigo" (se pegó antes): se ACTUALIZA ese.
  final Presupuesto? existente;
  final List<String> avisos;
}

/// Lee lo que pegó el usuario. Devuelve la lectura, o un texto con el problema (String).
Object leerCodigoIA(String texto, Editor ed) {
  if (texto.length > iaMaxTexto) return 'Es demasiado largo para ser un presupuesto. Copiá solo el código de la última respuesta de la IA.';
  final d = _decodificar(texto);
  if (d == null) return 'No encontré el código. En la respuesta de la IA, copiá el bloque de código (empieza con { y dice "presupuestos-jb") y pegalo acá.';
  final reg = d['registro'];
  if (reg is String && reg != 'presupuestos-jb') return 'Ese código es de otra app («$reg»). Para un presupuesto, usá el prompt de Presupuestos JB.';
  final src = d['presupuesto'] is Map ? d['presupuesto'] as Map : (d['items'] is List ? d : null);
  if (src == null) return 'El código no trae un presupuesto. Pedile a la IA: «pasame el código».';
  final avisos = <String>[];

  String txt(Object? v) => v is String ? v.trim() : (v is num ? fmtCantidad(v) : '');
  final cli = src['cliente'] is Map ? src['cliente'] as Map : const {};
  final cliente = <String, String>{
    'name': txt(cli['nombre']),
    'address': txt(cli['direccion']),
    'mapLink': txt(cli['mapa']),
    'id': txt(cli['cuit']),
    'phone': txt(cli['telefono']),
    'email': txt(cli['email']),
    'contact': txt(cli['contacto']),
  };
  // el cliente de siempre: lo que la IA no sabe (teléfono, email, dirección, link del mapa)
  final con = _contactoDe(ed, cliente['name']!, cliente['address']!);
  if (con != null) {
    void poner(String k, String v) {
      if ((cliente[k] ?? '').isEmpty && v.trim().isNotEmpty) cliente[k] = v.trim();
    }

    cliente['name'] = con.nombre;
    poner('phone', con.telefono);
    poner('email', con.email);
    poner('id', con.cuit);
    poner('contact', con.contacto);
    if (cliente['address']!.isEmpty && con.direcciones.length == 1) cliente['address'] = con.direcciones.first.texto;
  }
  if (cliente['mapLink']!.isEmpty && cliente['address']!.isNotEmpty) {
    final lug = ed.lugarDeTexto(cliente['address']!);
    if (lug != null && lug.link.isNotEmpty) cliente['mapLink'] = lug.link;
  }

  final items = <Map<String, String>>[];
  for (final x in (src['items'] is List ? src['items'] as List : const []).whereType<Map>()) {
    final desc = txt(x['descripcion'] ?? x['desc']);
    final precio = _numero(x['precio'] ?? x['price']);
    final cant = _numero(x['cantidad'] ?? x['qty']);
    if (desc.isEmpty && precio == null) continue;
    if (precio == null || precio == 0) avisos.add('Falta el precio de «${desc.isEmpty ? 'un ítem' : desc}»: completalo en el presupuesto.');
    items.add({
      'desc': desc,
      'qty': cant != null && cant > 0 && cant != 1 ? fmtCantidad(cant) : '',
      'price': precio != null && precio > 0 ? fmtNumero(precio) : '',
    });
  }
  if (items.isEmpty) avisos.add('El código no trae ítems.');

  // las aclaraciones de siempre + las nuevas (sin repetir)
  final extras = [for (final e in ed.aclaraciones) if (e.text.trim().isNotEmpty) {'text': e.text, 'link': e.link}];
  for (final a in (src['aclaraciones'] is List ? src['aclaraciones'] as List : const [])) {
    final t = a is String ? a.trim() : (a is Map ? txt(a['texto'] ?? a['text']) : '');
    if (t.isEmpty || extras.any((e) => normal(e['text']!) == normal(t))) continue;
    extras.add({'text': t, 'link': ''});
  }

  final codigo = txt(src['codigo']);
  final id = idValido.hasMatch(codigo) && codigo.length >= 4 ? codigo : null;
  Presupuesto? existente;
  if (id != null) {
    for (final p in ed.lista) {
      if (p.id == id) existente = p;
    }
  }
  final fecha = txt(src['fecha']);
  final l = leerPresupuesto({
    'type': formatoPresupuesto,
    'id': ?id,
    'estado': existente?.estado ?? 'borrador',
    if (existente != null) 'creado': existente.creado,
    if (existente != null) 'pdf': existente.pdf,
    'conMatricula': src['matricula'] == true || (existente?.conMatricula ?? false),
    'me': existente?.me ?? ed.misDatos,
    'client': cliente,
    'job': {'title': txt(src['titulo']), 'date': fechaValida(fecha) ? fecha : isoDia(DateTime.now()), 'description': src['descripcion'] is String ? (src['descripcion'] as String).trim() : ''},
    'items': items,
    'extras': extras,
  });
  if (l == null) return 'El código no se pudo leer. Pedile a la IA: «pasame el código».';
  final p = l.p;
  if (p.conMatricula && (p.me['license'] ?? '').trim().isEmpty) avisos.add('La IA marcó «Mostrar mi matrícula», pero todavía no está cargada en Mis datos.');
  return LecturaIA(p, existente: existente, avisos: avisos);
}

/// El contacto frecuente con ese nombre (si hay uno solo, o uno en esa dirección).
Contacto? _contactoDe(Editor ed, String nombre, String direccion) {
  final n = normalFrec(nombre);
  if (n.isEmpty) return null;
  final mismos = [for (final c in ed.contactos) if (normalFrec(c.nombre) == n) c];
  if (mismos.length == 1) return mismos.first;
  final clave = ed.lugarDeTexto(direccion)?.clave;
  if (clave == null) return null;
  for (final c in mismos) {
    if (c.direcciones.any((d) => d.clave == clave)) return c;
  }
  return null;
}

/// Un número de la IA: 89000, "89000", "$89.000", "89.000,50", "1,5".
double? _numero(Object? v) {
  if (v is num) return v.isFinite ? v.toDouble() : null;
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty) return null;
  // «1.5» (decimal con punto, como en el código) también vale
  if (RegExp(r'^-?\d+\.\d{1,2}$').hasMatch(t)) return double.tryParse(t);
  return parseMoney(t);
}

/// 4 → «4», 1.5 → «1,5».
String fmtCantidad(num n) => n == n.roundToDouble() ? n.toInt().toString() : n.toString().replaceAll('.', ',');

/// El objeto del código, venga como venga pegado (con texto alrededor, ```, comillas de Word…).
Map? _decodificar(String texto) {
  var t = texto
      .replaceAll(RegExp('[“”„«»]'), '"')
      .replaceAll(RegExp('[‘’]'), "'")
      .replaceAll(' ', ' ')
      .replaceAll('﻿', '');
  // si hay varios bloques de código, el último (el más actualizado de la respuesta)
  final bloques = RegExp(r'```(?:json)?\s*([\s\S]*?)```').allMatches(t).toList();
  if (bloques.isNotEmpty) t = bloques.last.group(1)!;
  final a = t.indexOf('{'), b = t.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  t = t.substring(a, b + 1);
  try {
    final d = jsonDecode(t);
    if (d is Map) return d;
  } catch (_) {}
  // con comas de más antes de } o ] (pasa al copiar de algunos chats)
  try {
    final d = jsonDecode(t.replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!));
    if (d is Map) return d;
  } catch (_) {}
  return null;
}
