// =====================================================================================
//  PRESUPUESTO — los datos de UN presupuesto y sus reglas (sin pantalla: se puede probar solo)
// =====================================================================================
//  Es el mismo «estado» del HTML original (PRESUPUESTO (Javier Boccanera).html → emptyState):
//    me       Mis datos (columna «Electricista»): name, profession, zone, id, phone, email, contact
//    client   Cliente: name, address, mapLink, id, phone, email, contact
//    job      Trabajo: title (título corto), date (AAAA-MM-DD), description
//    items    Ítems: desc, link, qty, price (TEXTO tal cual se escribió: «50.000», «1,5»…)
//    extras   Datos extras (las aclaraciones del pie): text, link
//  El .json que se descarga tiene EXACTAMENTE el formato del HTML («boccanera_presupuesto_v1»):
//  un .json descargado desde el HTML se abre acá, y uno de acá se abre en el HTML.
//
//  REGLAS (las mismas del HTML):
//    · Cantidad vacía = 1 (en la hoja se muestra «-»). Precios en pesos; se aceptan decimales con
//      coma y puntos de miles («$ 10.000,50»).
//    · Un ítem cuenta si tiene descripción o precio; una aclaración, si tiene texto.
//    · Nombre del PDF (el que ve el cliente en WhatsApp): «Presupuesto - TRABAJO» (sin trabajo,
//      el cliente). Nombre del .json (para ordenar la carpeta): «FECHA - DIRECCIÓN - CLIENTE -
//      TRABAJO». Sin hora del día: al volver a descargar el mismo presupuesto, se REEMPLAZA.
//    · Al leer un .json se valida todo (tipos, largos, cantidades) y lo que no sirve se descarta.
// =====================================================================================

import 'dart:convert';

const formatoPresupuesto = 'boccanera_presupuesto_v1';

/// Límites al leer un .json (un presupuesto real está MUY lejos de estos números).
const maxJsonBytes = 5 * 1024 * 1024, maxTexto = 20000, maxItems = 400, maxExtras = 60;

/// Claves de cada bloque, en el orden del HTML.
/// Mis datos. «license» y «licenseLink»: la matrícula (texto) y el link para verificarla; solo
/// salen en la hoja si el presupuesto tiene marcada la casilla [Presupuesto.conMatricula].
const clavesMe = ['name', 'profession', 'zone', 'id', 'phone', 'email', 'contact', 'license', 'licenseLink'];
const clavesCliente = ['name', 'address', 'mapLink', 'id', 'phone', 'email', 'contact'];

/// Las aclaraciones que vienen puestas en un presupuesto nuevo (las del HTML).
const extrasDeSiempre = ['Se acepta cualquier método de pago.', 'Se garantiza por 2 años el perfecto funcionamiento de todo lo instalado.'];

class Item {
  Item({this.desc = '', this.link = '', this.qty = '', this.price = ''});
  String desc, link, qty, price;

  bool get vacio => desc.trim().isEmpty && qty.isEmpty && price.isEmpty && link.isEmpty;
  /// ¿Cuenta para la hoja? (tiene descripción o precio)
  bool get usado => desc.trim().isNotEmpty || parseMoney(price) != null;
  double? get total {
    final p = parseMoney(price);
    return p == null ? null : p * (parseQty(qty) ?? 1);
  }

  Map<String, String> toJson() => {'desc': desc, 'link': link, 'qty': qty, 'price': price};
}

class Extra {
  Extra({this.text = '', this.link = ''});
  String text, link;
  Map<String, String> toJson() => {'text': text, 'link': link};
}

/// Los ESTADOS de un presupuesto (clave, nombre). El orden es el del camino habitual.
const estados = [('borrador', 'Borrador'), ('enviado', 'Enviado'), ('pausado', 'En pausa'), ('aceptado', 'Aceptado'), ('terminado', 'Terminado'), ('rechazado', 'Rechazado')];
String nombreEstado(String e) => estados.firstWhere((x) => x.$1 == e, orElse: () => estados.first).$2;

/// Un id nuevo, único y con forma segura (letras, números y «-»).
String idNuevo([DateTime? ahora]) {
  final t = (ahora ?? DateTime.now()).microsecondsSinceEpoch;
  _contadorId = (_contadorId + 1) % 1679616;
  return 'p${t.toRadixString(36)}-${_contadorId.toRadixString(36).padLeft(4, '0')}';
}

int _contadorId = DateTime.now().microsecond * 1000 % 1679616;
final idValido = RegExp(r'^[A-Za-z0-9_.-]{1,64}$');

class Presupuesto {
  Presupuesto({required this.me, required this.client, required this.job, required this.items, required this.extras, String? id, this.estado = 'borrador', int? creado, int? modificado, this.pdf = 0, this.conMatricula = false})
      : id = id ?? idNuevo(),
        creado = creado ?? DateTime.now().millisecondsSinceEpoch,
        modificado = modificado ?? creado ?? DateTime.now().millisecondsSinceEpoch;

  final Map<String, String> me, client, job;

  /// Datos de la base de datos (además de lo que tiene el .json del HTML, que los ignora):
  /// id único, estado (ver [estados]), cuándo se creó y se modificó por última vez, y cuándo se
  /// descargó el PDF por última vez (0 = nunca). Horas en milisegundos.
  String id;
  String estado;
  int creado, modificado, pdf;
  /// La casilla «Mostrar mi matrícula»: si está marcada, la hoja (y el PDF) suman la línea
  /// «Matrícula» de Mis datos, con el link para verificarla.
  bool conMatricula;
  final List<Item> items;
  final List<Extra> extras;

  /// Uno nuevo («virgen»): con [me] (Mis datos) y [extras] si se pasan; si no, vacíos y las
  /// aclaraciones de siempre. Fecha de hoy y un ítem vacío para empezar.
  factory Presupuesto.nuevo({Map<String, String>? me, List<Extra>? extras, DateTime? hoy}) => Presupuesto(
        me: {for (final k in clavesMe) k: me?[k] ?? ''},
        client: {for (final k in clavesCliente) k: ''},
        job: {'title': '', 'date': isoDia(hoy ?? DateTime.now()), 'description': ''},
        items: [Item()],
        extras: extras != null ? [for (final e in extras) Extra(text: e.text, link: e.link)] : [for (final t in extrasDeSiempre) Extra(text: t)],
      );

  /// Copia independiente (mismo id si [mismoId]; si no, uno nuevo y como borrador).
  Presupuesto copia({bool mismoId = true}) => Presupuesto(
        id: mismoId ? id : null,
        estado: mismoId ? estado : 'borrador',
        creado: mismoId ? creado : null,
        modificado: mismoId ? modificado : null,
        pdf: mismoId ? pdf : 0,
        conMatricula: conMatricula,
        me: Map.of(me),
        client: Map.of(client),
        job: Map.of(job),
        items: [for (final i in items) Item(desc: i.desc, link: i.link, qty: i.qty, price: i.price)],
        extras: [for (final e in extras) Extra(text: e.text, link: e.link)],
      );

  /// El contenido (sin id ni fechas), para reconocer dos copias del mismo presupuesto.
  String get huellaContenido => jsonEncode({'me': me, 'client': client, 'job': job, if (conMatricula) 'mat': true, 'items': [for (final i in items) i.toJson()], 'extras': [for (final e in extras) e.toJson()]});

  List<Item> get itemsUsados => items.where((i) => i.usado).toList();
  List<Extra> get extrasUsados => extras.where((e) => e.text.trim().isNotEmpty).toList();
  double get total => items.fold(0.0, (a, i) => a + (i.total ?? 0));

  /// ¿Hay algo cargado del trabajo o del cliente? (Mis datos y las aclaraciones no cuentan.)
  bool get tieneContenido =>
      client.values.any((v) => v.trim().isNotEmpty) || (job['title'] ?? '').trim().isNotEmpty || (job['description'] ?? '').trim().isNotEmpty || items.any((i) => !i.vacio);

  /// El .json, en el formato del HTML (con savedAt y el tema, como el snapshot del HTML), más los
  /// datos de la base de datos (id, estado, fechas): el HTML los ignora sin problema.
  Map<String, dynamic> toJson({String themeMode = 'auto', DateTime? ahora}) => {
        'type': formatoPresupuesto,
        'id': id,
        'estado': estado,
        'creado': creado,
        'modificado': modificado,
        if (pdf > 0) 'pdf': pdf,
        if (conMatricula) 'conMatricula': true,
        'me': me,
        'client': client,
        'job': job,
        'items': [for (final i in items) i.toJson()],
        'extras': [for (final e in extras) e.toJson()],
        'themeMode': themeMode,
        'savedAt': (ahora ?? DateTime.now()).millisecondsSinceEpoch,
      };

  /// Para la base de datos y el respaldo: lo mismo sin «type», el tema ni savedAt.
  Map<String, dynamic> toJsonBase() => toJson()
    ..remove('type')
    ..remove('themeMode')
    ..remove('savedAt');

  String toJsonTexto({String themeMode = 'auto', DateTime? ahora}) => const JsonEncoder.withIndent(' ').convert(toJson(themeMode: themeMode, ahora: ahora));

  /// Nombre del PDF (lo que ve el cliente): «Presupuesto - TRABAJO».
  String get nombrePdf {
    final t = (job['title'] ?? '').trim().isNotEmpty ? job['title']!.trim() : (client['name'] ?? '').trim();
    return _nombreArchivo('Presupuesto${t.isNotEmpty ? ' - $t' : ''}', 120);
  }

  /// Nombre del .json: «FECHA - DIRECCIÓN - CLIENTE - TRABAJO» (para ordenar la carpeta).
  String get nombreJson {
    final partes = [fechaLarga(job['date']).replaceAll('/', '_'), client['address'], client['name'], job['title']].map((x) => (x ?? '').trim()).where((x) => x.isNotEmpty).join(' - ');
    final n = _nombreArchivo(partes, 150);
    return n.isEmpty ? 'Presupuesto' : n;
  }
}

/// Sin los caracteres que Windows no acepta en un nombre de archivo, espacios simples y con tope.
String _nombreArchivo(String s, int tope) {
  var n = s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (n.length > tope) n = n.substring(0, tope).trim();
  // (Windows tampoco acepta un nombre que termine en punto o espacio, ni los nombres reservados
  // del sistema: CON, PRN, AUX, NUL, COM1…, LPT1…)
  n = n.replaceAll(RegExp(r'[. ]+$'), '');
  if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$', caseSensitive: false).hasMatch(n)) n = '_$n';
  return n;
}

// ── Leer un .json (importar, o el borrador al abrir) ─────────────────────────────────

/// Un presupuesto completo y válido a partir de un .json (del HTML o de esta app), o null si no es
/// un presupuesto. Tolera campos faltantes (quedan vacíos) y descarta lo que no sirve.
({Presupuesto p, String? themeMode})? leerPresupuesto(Object? d) {
  // (nunca tira error: lo raro es «no es un presupuesto»)
  try {
    return _leerPresupuesto(d);
  } catch (_) {
    return null;
  }
}

({Presupuesto p, String? themeMode})? _leerPresupuesto(Object? d) {
  if (d is! Map || d['type'] != formatoPresupuesto) return null;
  String str(Object? v) {
    final s = v is String ? v : (v == null || v is Map || v is List ? '' : '$v');
    return s.length > maxTexto ? s.substring(0, maxTexto) : s;
  }

  Map<String, String> bloque(Object? src, List<String> claves) => {for (final k in claves) k: str(src is Map ? src[k] : null)};
  final job = d['job'] is Map ? d['job'] as Map : const {};
  final fecha = str(job['date']);
  final items = [
    for (final x in (d['items'] is List ? d['items'] as List : const []).whereType<Map>().take(maxItems)) Item(desc: str(x['desc']), link: str(x['link']), qty: str(x['qty']), price: str(x['price'])),
  ];
  final extras = [
    for (final x in (d['extras'] is List ? d['extras'] as List : const []).whereType<Map>().take(maxExtras)) Extra(text: str(x['text']), link: str(x['link'])),
  ];
  if (items.isEmpty) items.add(Item());
  final tema = d['themeMode'];
  int? hora(Object? v) => horaValida(v);
  final id = d['id'];
  final est = d['estado'];
  final creado = hora(d['creado']) ?? hora(d['savedAt']);
  return (
    p: Presupuesto(
      id: id is String && idValido.hasMatch(id) ? id : null,
      estado: est is String && estados.any((e) => e.$1 == est) ? est : 'borrador',
      creado: creado,
      modificado: hora(d['modificado']) ?? creado,
      pdf: hora(d['pdf']) ?? 0,
      conMatricula: d['conMatricula'] == true,
      me: bloque(d['me'], clavesMe),
      client: bloque(d['client'], clavesCliente),
      job: {'title': str(job['title']), 'date': fechaValida(fecha) ? fecha : isoDia(DateTime.now()), 'description': str(job['description'])},
      items: items,
      extras: extras,
    ),
    themeMode: tema is String && const ['auto', 'light', 'dark'].contains(tema) ? tema : null,
  );
}

/// Una hora guardada (milisegundos) válida, o null. Una hora del FUTURO (un archivo editado a mano,
/// o un aparato con la fecha mal puesta) se toma como «ahora»: si no, ese presupuesto le ganaría
/// para siempre a cualquier cambio de verdad al sincronizar o al importar.
int? horaValida(Object? v) {
  if (v is! num || !v.isFinite || v <= 0) return null;
  final ahora = DateTime.now().millisecondsSinceEpoch;
  // (un día de margen: la PC y el celular nunca tienen la hora exactamente igual)
  return v > ahora + 86400000 ? ahora : v.toInt();
}

/// Texto de un archivo, venga en UTF-8 (con o sin BOM) o en UTF-16 (el «Unicode» del Bloc de notas).
String decodificarTexto(List<int> b) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | (b[i + 1] << 8)]);
  }
  if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) (b[i] << 8) | b[i + 1]]);
  }
  return utf8.decode(b, allowMalformed: true).replaceFirst('﻿', '');
}

// ── Números, fechas y links ─────────────────────────────────────────────────────────

/// «10.000», «10000», «$ 10.000,50» → número. Vacío o inválido → null. (parseMoney del HTML)
double? parseMoney(String? v) {
  var t = (v ?? '').replaceAll(RegExp(r'[^\d.,-]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceFirst(',', '.');
  } else if (RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  final n = double.tryParse(_hastaNumero(t));
  return n != null && n.isFinite ? n : null;
}

/// Lo que parseFloat de JavaScript lee del principio («12.5.3» → «12.5»).
String _hastaNumero(String t) => RegExp(r'^-?\d*\.?\d*').firstMatch(t)?.group(0) ?? '';

/// Cantidad: «2», «1,5» → número mayor que 0; vacío o 0 → null (= 1). (parseQty del HTML)
double? parseQty(String? v) {
  final t = (v ?? '').replaceFirst(',', '.').replaceAll(RegExp(r'[^\d.]'), '');
  if (t.isEmpty) return null;
  final n = double.tryParse(_hastaNumero(t));
  return n != null && n.isFinite && n > 0 ? n : null;
}

/// $1.234.567 o $1.234,50 (decimales solo si hay centavos). (fmtMoney del HTML)
String fmtMoney(double? n) {
  if (n == null) return '';
  final neg = n < 0;
  final cent = (n.abs() * 100).round();
  final ent = cent ~/ 100, dec = cent % 100;
  final s = ent.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${neg ? '-' : ''}\$$b${dec != 0 ? ',${dec.toString().padLeft(2, '0')}' : ''}';
}

/// Número sin el signo $ (para dejar acomodado el campo Precio: 50000 → 50.000).
String fmtNumero(double n) => fmtMoney(n).replaceFirst('\$', '');

/// Cantidad para mostrar: 1.5 → «1,5»; 2 → «2».
String fmtQty(double? q) {
  if (q == null) return '-';
  final s = q == q.roundToDouble() ? q.toInt().toString() : q.toString();
  return s.replaceAll('.', ',');
}

String isoDia(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

bool fechaValida(String f) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(f);
  if (m == null) return false;
  final d = DateTime.tryParse(f);
  return d != null && d.month == int.parse(m[2]!) && d.day == int.parse(m[3]!);
}

/// AAAA-MM-DD → DD/MM/AAAA (vacío si no es una fecha).
String fechaLarga(String? iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso ?? '');
  return m == null ? '' : '${m[3]}/${m[2]}/${m[1]}';
}

/// Un link que se puede abrir: http(s), mailto o tel; si viene sin esquema, se le pone https://.
/// (safeUrl del HTML: nunca deja pasar «javascript:», «file:» u otros.)
String linkSeguro(String? u) {
  final t = (u ?? '').trim();
  if (t.isEmpty) return '';
  if (RegExp(r'^(https?:|mailto:|tel:)', caseSensitive: false).hasMatch(t)) return t;
  return 'https://${t.replaceFirst(RegExp(r'^[a-z]+:', caseSensitive: false), '')}';
}
