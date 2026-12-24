// =====================================================================================
//  CONTACTOS Y LUGARES FRECUENTES — la base que completa sola el formulario
// =====================================================================================
//  Como en el Registro de Trabajo JB, pero que además se ARMA SOLA: cada presupuesto que se carga,
//  importa o se cierra después de editarlo le enseña a la base su cliente y su dirección
//  (Editor.aprender). También se cargan y corrigen a mano (☰ → Contactos / Lugares frecuentes).
//
//  · LUGAR = un edificio o una casa: CALLE y ALTURA separadas (como en el Registro de Trabajo),
//    el link de Google Maps y notas («portero 4B», «el tablero está en el sótano»).
//  · CONTACTO = una persona: nombre, teléfono, email, CUIT/DNI, con quién se trata y notas, y SUS
//    DIRECCIONES (calle + altura + piso/depto + un detalle corto: «Oficina», «Casa»): un cliente
//    puede tener varias (su casa, su local) y en un mismo edificio puede haber varios clientes
//    (Ecuador 1460: 12A y 15G).
//  · RELACIÓN: por la dirección (calle + altura, sin importar tildes ni mayúsculas). Un lugar
//    muestra los contactos que viven ahí; en el formulario, al elegir un lugar, sus contactos
//    aparecen primero.
//  En el presupuesto la dirección sigue siendo UN texto («Ecuador 1460 15G»): partirDireccion lo
//  separa en calle, altura y depto, y textoDireccion lo vuelve a armar.
// =====================================================================================

import 'presupuesto.dart' show horaValida, idNuevo, idValido, maxTexto;

const maxFrecuentes = 20000, maxDirecciones = 30;

String _str(Object? v, [int tope = 2000]) {
  final s = v is String ? v : (v == null || v is Map || v is List ? '' : '$v');
  return s.length > tope ? s.substring(0, tope) : s;
}

int _hora(Object? v) => horaValida(v) ?? 0;

/// Texto para comparar sin mayúsculas, tildes ni espacios de más.
String normalFrec(String s) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ', a = 'aaaaeeeeiiiioooouuuun';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().trim().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? a[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'[.,]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Solo los dígitos de un teléfono, sin el 54 9 del principio (para reconocer el mismo número
/// escrito de distintas formas: «+54 9 11 4049-5618» = «11 4049-5618»).
String digitosTelefono(String t) {
  var d = t.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('549')) d = d.substring(3);
  if (d.startsWith('54') && d.length > 10) d = d.substring(2);
  if (d.startsWith('0')) d = d.substring(1);
  return d;
}

/// «Ecuador 1460 15G» → (Ecuador, 1460, 15G). La altura es el primer número que no forma parte
/// del nombre de la calle («25 de Mayo 300» → calle «25 de Mayo», altura 300). Sin número: todo
/// es calle.
({String calle, String altura, String depto}) partirDireccion(String s) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  for (final m in RegExp(r'(?<=\s)(\d{1,6})(?=\s|$)').allMatches(t)) {
    final despues = t.substring(m.end).trimLeft().toLowerCase();
    if (despues.startsWith('de ')) continue; // («9 de Julio», «25 de Mayo»: es parte de la calle)
    final calle = t.substring(0, m.start).trim();
    if (calle.isEmpty) continue;
    return (calle: calle, altura: m.group(1)!, depto: t.substring(m.end).trim());
  }
  return (calle: t, altura: '', depto: '');
}

/// «Ecuador» + «1460» + «15G» → «Ecuador 1460 15G».
String textoDireccion(String calle, String altura, [String depto = '']) => [calle.trim(), altura.trim(), depto.trim()].where((x) => x.isNotEmpty).join(' ');

/// La clave de un lugar (calle + altura, sin tildes ni mayúsculas).
String claveLugar(String calle, String altura) => '${normalFrec(calle)}|${altura.trim()}';

/// Un id que sale IGUAL en la PC y en el celular para lo mismo (FNV-1a de [texto]). Lo que se
/// aprende solo de los presupuestos usa estos ids: si los dos aparatos aprenden el mismo cliente
/// por su cuenta, al sincronizar es UNO solo (no se duplica).
String idEstable(String prefijo, String texto) {
  var h = 0x4bf29ce484222325; // (FNV con la base recortada a 63 bits: los int de Dart son con signo)
  for (final b in texto.codeUnits) {
    h ^= b;
    h = (h * 0x100000001b3) & 0x7fffffffffffffff;
  }
  return '$prefijo-${h.toRadixString(36)}';
}

class Lugar {
  Lugar({String? id, this.calle = '', this.altura = '', this.link = '', this.notas = '', int? modificado})
      : id = id ?? idNuevo(),
        modificado = modificado ?? DateTime.now().millisecondsSinceEpoch;
  String id, calle, altura, link, notas;
  int modificado;

  String get clave => claveLugar(calle, altura);
  String get texto => textoDireccion(calle, altura);

  Map<String, dynamic> toJson() => {'id': id, 'calle': calle, 'altura': altura, 'link': link, 'notas': notas, 'modificado': modificado};

  /// Lee un lugar (del archivo, un respaldo o la sincronización). null si no sirve.
  static Lugar? leer(Object? d, {String? id}) {
    if (d is! Map) return null;
    final i = id ?? d['id'];
    final calle = _str(d['calle'], 200).trim();
    if (calle.isEmpty) return null;
    return Lugar(id: i is String && idValido.hasMatch(i) ? i : null, calle: calle, altura: _str(d['altura'], 20).trim(), link: _str(d['link'], 2000).trim(), notas: _str(d['notas'], maxTexto), modificado: _hora(d['modificado']));
  }
}

/// Una dirección de un contacto. [detalle]: qué es esa dirección para ese contacto, corto
/// («Oficina», «Casa», «Local»), si tiene: un administrador con su oficina en una calle y su casa
/// en otra (dic 2026). Es la misma que el 'label' de Registro de Trabajo (lib/serie/
/// frecuentes_serie.dart las mantiene iguales).
class Direccion {
  Direccion({this.calle = '', this.altura = '', this.depto = '', this.detalle = ''});
  String calle, altura, depto, detalle;
  String get clave => claveLugar(calle, altura);
  String get texto => textoDireccion(calle, altura, depto);
  Map<String, dynamic> toJson() => {'calle': calle, 'altura': altura, 'depto': depto, if (detalle.isNotEmpty) 'detalle': detalle};
}

// ── TÍTULO / PUESTO, NOMBRE Y APELLIDO (dic 2026) ─────────────────────────────────────────────
//  Javier escribe el puesto primero, entre paréntesis: «(Encargado) Walter», «(Administrador)
//  Bratter». El formulario ahora tiene tres campos (Título o puesto · Nombre · Apellido), pero el
//  NOMBRE COMPLETO sigue siendo uno solo —«(Encargado) Walter Pérez»—, porque es lo que reconoce
//  al contacto en toda Serie JB: las jornadas de Trabajo lo guardan así, Trabajo y el Calendario
//  lo comparan por ese texto (lib/serie/frecuentes_serie.dart) y los respaldos viejos lo traen así.
//  · El título se SACA del nombre (lo de entre paréntesis al principio; o al final, si alguien lo
//    escribió «Walter (Encargado)»): no se guarda aparte, así nunca se contradicen.
//  · El apellido SÍ se guarda aparte ([Contacto.apellido]): con «Juan Carlos Pérez» no hay forma
//    de saber dónde termina el nombre. Si el nombre ya no termina con ese apellido (lo renombraron
//    en otra sección), se toma como que no tiene.

final _tituloAdelante = RegExp(r'^\s*\(([^()]{1,60})\)\s*');
final _tituloAtras = RegExp(r'\s+\(([^()]{1,60})\)\s*$');

/// «(Encargado) Walter Pérez» + apellido «Pérez» → (Encargado, Walter, Pérez).
({String titulo, String nombre, String apellido}) partesNombre(String completo, {String apellido = ''}) {
  var t = completo.trim().replaceAll(RegExp(r'\s+'), ' ');
  var titulo = '';
  final a = _tituloAdelante.firstMatch(t);
  if (a != null) {
    titulo = a.group(1)!.trim();
    t = t.substring(a.end).trim();
  } else {
    final b = _tituloAtras.firstMatch(t);
    if (b != null && b.start > 0) {
      titulo = b.group(1)!.trim();
      t = t.substring(0, b.start).trim();
    }
  }
  final ap = apellido.trim();
  if (ap.isNotEmpty && t.length > ap.length && t.toLowerCase().endsWith(' ${ap.toLowerCase()}')) {
    return (titulo: titulo, nombre: t.substring(0, t.length - ap.length).trim(), apellido: t.substring(t.length - ap.length));
  }
  return (titulo: titulo, nombre: t, apellido: '');
}

/// (Encargado, Walter, Pérez) → «(Encargado) Walter Pérez». Sin título: «Walter Pérez».
String componerNombre(String titulo, String nombre, String apellido) {
  final ti = titulo.trim().replaceAll(RegExp(r'[()]'), '').trim();
  return [if (ti.isNotEmpty) '($ti)', nombre.trim(), apellido.trim()].where((x) => x.isNotEmpty).join(' ').replaceAll(RegExp(r'\s+'), ' ');
}

/// El nombre sin el título: «(Encargado) Walter» → «Walter» (para ordenar A–Z y las iniciales).
String nombreSinTitulo(String completo) {
  final p = partesNombre(completo);
  final n = p.nombre.trim();
  return n.isEmpty ? completo.trim() : n;
}

/// Solo el título: «(Encargado) Walter» → «Encargado»; sin título, ''.
String tituloDe(String completo) => partesNombre(completo).titulo;

class Contacto {
  Contacto({String? id, this.nombre = '', this.apellido = '', this.telefono = '', this.email = '', this.cuit = '', this.contacto = '', this.notas = '', List<Direccion>? direcciones, int? modificado})
      : id = id ?? idNuevo(),
        direcciones = direcciones ?? [],
        modificado = modificado ?? DateTime.now().millisecondsSinceEpoch;
  /// [nombre]: el nombre COMPLETO («(Encargado) Walter Pérez», ver arriba). [apellido]: cuál parte
  /// del final es el apellido («Pérez»; vacío si no se cargó).
  String id, nombre, apellido, telefono, email, cuit, contacto, notas;
  ({String titulo, String nombre, String apellido}) get partes => partesNombre(nombre, apellido: apellido);
  String get titulo => partes.titulo;
  String get sinTitulo => nombreSinTitulo(nombre);
  final List<Direccion> direcciones;
  int modificado;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        if (apellido.isNotEmpty) 'apellido': apellido,
        'telefono': telefono,
        'email': email,
        'cuit': cuit,
        'contacto': contacto,
        'notas': notas,
        'direcciones': [for (final d in direcciones) d.toJson()],
        'modificado': modificado,
      };

  static Contacto? leer(Object? d, {String? id}) {
    if (d is! Map) return null;
    final i = id ?? d['id'];
    final nombre = _str(d['nombre'], 200).trim();
    if (nombre.isEmpty) return null;
    final ds = d['direcciones'];
    return Contacto(
      id: i is String && idValido.hasMatch(i) ? i : null,
      nombre: nombre,
      apellido: _str(d['apellido'], 100).trim(),
      telefono: _str(d['telefono'], 100).trim(),
      email: _str(d['email'], 200).trim(),
      cuit: _str(d['cuit'], 100).trim(),
      contacto: _str(d['contacto'], 500).trim(),
      notas: _str(d['notas'], maxTexto),
      direcciones: [
        if (ds is List)
          for (final x in ds.whereType<Map>().take(maxDirecciones))
            if (_str(x['calle'], 200).trim().isNotEmpty) Direccion(calle: _str(x['calle'], 200).trim(), altura: _str(x['altura'], 20).trim(), depto: _str(x['depto'], 100).trim(), detalle: _str(x['detalle'], 60).trim()),
      ],
      modificado: _hora(d['modificado']),
    );
  }
}
