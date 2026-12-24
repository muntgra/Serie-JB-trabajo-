// =====================================================================================
//  MODELO DE CALENDARIO JB
// =====================================================================================
//  · [Evento]: lo que anotás en el calendario. Cuatro tipos:
//      - trabajo   : un trabajo para hacer (dónde, con quién, a qué hora, cuánto se cobra más
//                    o menos). Cuando pasa la hora, la app pregunta «¿qué pasó?» (lib/ui/revisar.dart)
//                    y, hecho, se borra del calendario: la agenda es para recordar EN EL MOMENTO,
//                    no para juntar trabajos viejos (queda una línea en «Hechos» 30 días).
//      - personal  : un turno, una salida, un trámite.
//      - cumple    : se repite todos los años (muestra la edad si sabés el año).
//      - recordatorio: algo corto para acordarte («pagar la luz»), con o sin hora.
//    Se pueden repetir (semanal, mensual, anual) y avisar antes (minutos, horas, días).
//  · [Contacto] y [Lugar]: con EXACTAMENTE el mismo formato que los contactos y lugares
//    frecuentes de Serie JB (presupuestos: id, nombre, teléfono, email, CUIT, con quién tratás,
//    notas y direcciones / calle, altura, link de Maps y notas). Así se pueden traer desde un
//    respaldo de Serie JB y, el día que la agenda entre en Serie JB, se juntan sin convertir nada.
//  · [Hecho]: lo que quedó de un trabajo terminado (qué, cuándo, cuánto cobraste) por 30 días.
//  Todo se valida al leer (un archivo raro no rompe la app: lo que no se entiende se descarta).
// =====================================================================================

import 'dart:math';

/// Id corto y único («k3x9a2…»).
String idNuevo() {
  final r = Random.secure();
  const l = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${List.generate(6, (_) => l[r.nextInt(l.length)]).join()}';
}

final idValido = RegExp(r'^[A-Za-z0-9_.\-]{1,64}$');
final _hora = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final _fecha = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String _str(Object? v, int max) {
  final s = v == null ? '' : '$v';
  return s.length > max ? s.substring(0, max) : s;
}

int _int(Object? v, [int def = 0]) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? def);

/// «2026-12-18»
String isoDia(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// «2026-12-18» → DateTime (00:00). null si no es una fecha.
DateTime? diaDe(String s) {
  if (!_fecha.hasMatch(s)) return null;
  final d = DateTime.tryParse(s);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// «08:30» → minutos desde las 00:00. null si no hay hora.
int? minutosDe(String h) {
  if (!_hora.hasMatch(h)) return null;
  return int.parse(h.substring(0, 2)) * 60 + int.parse(h.substring(3));
}

bool esHora(String h) => _hora.hasMatch(h);

enum TipoEvento {
  trabajo('Trabajo'),
  personal('Personal'),
  cumple('Cumpleaños'),
  recordatorio('Recordatorio'),
  /// Una fecha para recordar que no es un cumpleaños: aniversario, un vencimiento anual… (con el
  /// «año de inicio» en anioNacimiento, para decir cuántos años cumple).
  fecha('Fecha para recordar');

  const TipoEvento(this.nombre);
  final String nombre;

  static TipoEvento de(Object? s) => TipoEvento.values.firstWhere((t) => t.name == s, orElse: () => TipoEvento.personal);
}

enum Repetir {
  nunca('No se repite'),
  semanal('Todas las semanas'),
  mensual('Todos los meses'),
  anual('Todos los años');

  const Repetir(this.nombre);
  final String nombre;

  static Repetir de(Object? s) => Repetir.values.firstWhere((t) => t.name == s, orElse: () => Repetir.nunca);
}

class Evento {
  Evento({
    String? id,
    this.tipo = TipoEvento.trabajo,
    this.titulo = '',
    required this.fecha,
    this.horaInicio = '',
    this.horaFin = '',
    this.calle = '',
    this.altura = '',
    this.link = '',
    this.contacto = '',
    this.telefono = '',
    this.notas = '',
    this.importe = 0,
    List<int>? avisos,
    this.repetir = Repetir.nunca,
    this.anioNacimiento = 0,
    int? creado,
    int? modificado,
  })  : id = id ?? idNuevo(),
        avisos = avisos ?? [60],
        creado = creado ?? DateTime.now().millisecondsSinceEpoch,
        modificado = modificado ?? DateTime.now().millisecondsSinceEpoch;

  String id;
  TipoEvento tipo;
  String titulo;
  /// «2026-12-18» (la primera vez, si se repite).
  String fecha;
  /// «08:30» o '' (todo el día).
  String horaInicio, horaFin;
  /// Dónde (como en las direcciones de trabajo: calle y número aparte).
  String calle, altura, link;
  /// Con quién (nombre y teléfono; el nombre se elige de tus contactos).
  String contacto, telefono;
  String notas;
  /// Más o menos cuánto se cobra (trabajos). 0 = sin decir.
  int importe;
  /// Avisar: minutos antes de la hora (o del día, a las 9:00, si es todo el día). Vacío = sin aviso.
  List<int> avisos;
  Repetir repetir;
  /// Cumpleaños: año en que nació (para «cumple 40»). 0 = no se sabe.
  int anioNacimiento;
  int creado, modificado;

  bool get todoElDia => horaInicio.isEmpty;
  bool get tieneLugar => calle.trim().isNotEmpty;

  /// PERMANENTE («Para recordar»): cumpleaños, fechas para recordar y lo que se repite. Lo demás
  /// es AGENDA, para el momento: cuando pasa, el trabajo pregunta «¿Qué pasó?» y lo personal o
  /// los recordatorios se borran solos al día siguiente (Agenda.limpiarPasados).
  bool get permanente => tipo == TipoEvento.cumple || tipo == TipoEvento.fecha || repetir != Repetir.nunca;
  /// «Ecuador 1460»
  String get lugarTexto => [calle.trim(), altura.trim()].where((x) => x.isNotEmpty).join(' ');
  DateTime get dia => diaDe(fecha)!;

  /// Cuándo empieza en el día [d] (para ordenar y avisar).
  DateTime inicioEn(DateTime d) {
    final m = minutosDe(horaInicio) ?? 0;
    return DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
  }

  /// Cuándo termina en el día [d]: la hora de fin, o 2 horas después de empezar, o el día entero.
  DateTime finEn(DateTime d) {
    final f = minutosDe(horaFin);
    if (f != null) return DateTime(d.year, d.month, d.day, f ~/ 60, f % 60);
    final i = minutosDe(horaInicio);
    if (i != null) return inicioEn(d).add(const Duration(hours: 2));
    return DateTime(d.year, d.month, d.day, 23, 59);
  }

  /// ¿Cae (alguna vez) el día [d]?
  bool caeEl(DateTime d) {
    final f = diaDe(fecha);
    if (f == null || d.isBefore(f)) return false;
    switch (repetir) {
      case Repetir.nunca:
        return d == f;
      case Repetir.semanal:
        return d.difference(f).inDays % 7 == 0;
      case Repetir.mensual:
        // (el 31 en un mes de 30: el último día del mes)
        final ultimo = DateTime(d.year, d.month + 1, 0).day;
        return d.day == min(f.day, ultimo);
      case Repetir.anual:
        if (f.month == 2 && f.day == 29 && d.month == 2) {
          final bis = DateTime(d.year, 2, 29).month == 2;
          return d.day == (bis ? 29 : 28);
        }
        return d.month == f.month && d.day == f.day;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tipo': tipo.name,
        'titulo': titulo,
        'fecha': fecha,
        if (horaInicio.isNotEmpty) 'horaInicio': horaInicio,
        if (horaFin.isNotEmpty) 'horaFin': horaFin,
        if (calle.isNotEmpty) 'calle': calle,
        if (altura.isNotEmpty) 'altura': altura,
        if (link.isNotEmpty) 'link': link,
        if (contacto.isNotEmpty) 'contacto': contacto,
        if (telefono.isNotEmpty) 'telefono': telefono,
        if (notas.isNotEmpty) 'notas': notas,
        if (importe != 0) 'importe': importe,
        'avisos': avisos,
        if (repetir != Repetir.nunca) 'repetir': repetir.name,
        if (anioNacimiento != 0) 'anioNacimiento': anioNacimiento,
        'creado': creado,
        'modificado': modificado,
      };

  static Evento? leer(Object? d) {
    if (d is! Map) return null;
    final id = '${d['id'] ?? ''}';
    final fecha = '${d['fecha'] ?? ''}';
    if (!idValido.hasMatch(id) || diaDe(fecha) == null) return null;
    final titulo = _str(d['titulo'], 200).trim();
    if (titulo.isEmpty) return null;
    final hi = '${d['horaInicio'] ?? ''}', hf = '${d['horaFin'] ?? ''}';
    final av = <int>[
      if (d['avisos'] is List)
        for (final a in (d['avisos'] as List).take(5))
          if (a is num && a >= 0 && a <= 60 * 24 * 30) a.toInt(),
    ];
    final imp = _int(d['importe']);
    final an = _int(d['anioNacimiento']);
    return Evento(
      id: id,
      tipo: TipoEvento.de(d['tipo']),
      titulo: titulo,
      fecha: fecha,
      horaInicio: esHora(hi) ? hi : '',
      horaFin: esHora(hf) && esHora(hi) ? hf : '',
      calle: _str(d['calle'], 200).trim(),
      altura: _str(d['altura'], 20).trim(),
      link: _str(d['link'], 2000).trim(),
      contacto: _str(d['contacto'], 200).trim(),
      telefono: _str(d['telefono'], 60).trim(),
      notas: _str(d['notas'], 4000),
      importe: imp.abs() < 1000000000000 ? imp : 0,
      avisos: av,
      repetir: Repetir.de(d['repetir']),
      anioNacimiento: an >= 1900 && an <= 2100 ? an : 0,
      creado: _int(d['creado'], DateTime.now().millisecondsSinceEpoch),
      modificado: _int(d['modificado'], DateTime.now().millisecondsSinceEpoch),
    );
  }

  Evento copia() => Evento.leer(toJson())!;
}

/// Lo que quedó de un trabajo terminado (30 días, después se va solo).
class Hecho {
  Hecho({String? id, required this.titulo, required this.fecha, this.lugar = '', this.contacto = '', this.cobro = 0, this.cobrado = true, this.nota = '', int? cuando})
      : id = id ?? idNuevo(),
        cuando = cuando ?? DateTime.now().millisecondsSinceEpoch;
  String id, titulo, fecha, lugar, contacto, nota;
  int cobro;
  bool cobrado;
  /// Cuándo se marcó hecho (ms).
  int cuando;

  Map<String, dynamic> toJson() => {
        'id': id,
        'titulo': titulo,
        'fecha': fecha,
        if (lugar.isNotEmpty) 'lugar': lugar,
        if (contacto.isNotEmpty) 'contacto': contacto,
        if (cobro != 0) 'cobro': cobro,
        'cobrado': cobrado,
        if (nota.isNotEmpty) 'nota': nota,
        'cuando': cuando,
      };

  static Hecho? leer(Object? d) {
    if (d is! Map) return null;
    final id = '${d['id'] ?? ''}';
    if (!idValido.hasMatch(id)) return null;
    final t = _str(d['titulo'], 200).trim();
    if (t.isEmpty) return null;
    return Hecho(
      id: id,
      titulo: t,
      fecha: diaDe('${d['fecha']}') == null ? '' : '${d['fecha']}',
      lugar: _str(d['lugar'], 220),
      contacto: _str(d['contacto'], 200),
      cobro: _int(d['cobro']),
      cobrado: d['cobrado'] != false,
      nota: _str(d['nota'], 2000),
      cuando: _int(d['cuando'], DateTime.now().millisecondsSinceEpoch),
    );
  }
}

// ── Contactos y lugares (mismo formato que Serie JB) ──────────────────────────────

String normal(String s) {
  const de = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
  const a = 'aaaaaeeeeiiiiooooouuuuncAAAAAEEEEIIIIOOOOOUUUUNC';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Clave de una dirección («ecuador|1460»): la misma calle y altura es el mismo lugar.
String claveLugar(String calle, String altura) => '${normal(calle)}|${altura.trim().toLowerCase()}';

/// Tope de las notas de contactos y lugares (el mismo que Presupuestos: maxTexto).
const maxTextoFrecuentes = 20000;

class Direccion {
  Direccion({this.calle = '', this.altura = '', this.depto = '', this.detalle = ''});
  String calle, altura, depto, detalle;
  String get clave => claveLugar(calle, altura);
  String get texto => [calle, altura, depto].map((x) => x.trim()).where((x) => x.isNotEmpty).join(' ');
  Map<String, dynamic> toJson() => {'calle': calle, 'altura': altura, 'depto': depto, if (detalle.isNotEmpty) 'detalle': detalle};
  static Direccion? leer(Object? d) {
    if (d is! Map) return null;
    final c = _str(d['calle'], 200).trim();
    if (c.isEmpty) return null;
    // (topes IGUALES a los de Presupuestos —lib/presupuestos/datos/frecuentes.dart—: los contactos
    // y lugares son los mismos en toda Serie JB; con un tope más chico acá, un depto, unas notas
    // largas o la dirección 21 se cortaban y el recorte volvía a Presupuestos al sincronizar.
    // Auditoría dic 2026)
    return Direccion(calle: c, altura: _str(d['altura'], 20).trim(), depto: _str(d['depto'], 100).trim(), detalle: _str(d['detalle'], 60).trim());
  }
}

class Contacto {
  Contacto({String? id, this.nombre = '', this.apellido = '', this.telefono = '', this.email = '', this.cuit = '', this.contacto = '', this.notas = '', List<Direccion>? direcciones, int? modificado})
      : id = id ?? idNuevo(),
        direcciones = direcciones ?? [],
        modificado = modificado ?? DateTime.now().millisecondsSinceEpoch;
  /// [apellido] (dic 2026): qué parte del final del nombre es el apellido, como en Presupuestos.
  String id, nombre, apellido, telefono, email, cuit, contacto, notas;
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

  static Contacto? leer(Object? d) {
    if (d is! Map) return null;
    final nombre = _str(d['nombre'], 200).trim();
    if (nombre.isEmpty) return null;
    final i = '${d['id'] ?? ''}';
    return Contacto(
      id: idValido.hasMatch(i) ? i : null,
      nombre: nombre,
      apellido: _str(d['apellido'], 100).trim(),
      telefono: _str(d['telefono'], 100).trim(),
      email: _str(d['email'], 200).trim(),
      cuit: _str(d['cuit'], 100).trim(),
      contacto: _str(d['contacto'], 500).trim(),
      notas: _str(d['notas'], maxTextoFrecuentes),
      direcciones: [
        if (d['direcciones'] is List) ...(d['direcciones'] as List).take(30).map(Direccion.leer).whereType<Direccion>(),
      ],
      modificado: _int(d['modificado'], DateTime.now().millisecondsSinceEpoch),
    );
  }
}

class Lugar {
  Lugar({String? id, this.calle = '', this.altura = '', this.link = '', this.notas = '', int? modificado})
      : id = id ?? idNuevo(),
        modificado = modificado ?? DateTime.now().millisecondsSinceEpoch;
  String id, calle, altura, link, notas;
  int modificado;
  String get clave => claveLugar(calle, altura);
  String get texto => [calle.trim(), altura.trim()].where((x) => x.isNotEmpty).join(' ');

  Map<String, dynamic> toJson() => {'id': id, 'calle': calle, 'altura': altura, 'link': link, 'notas': notas, 'modificado': modificado};

  static Lugar? leer(Object? d) {
    if (d is! Map) return null;
    final calle = _str(d['calle'], 200).trim();
    if (calle.isEmpty) return null;
    final i = '${d['id'] ?? ''}';
    return Lugar(
      id: idValido.hasMatch(i) ? i : null,
      calle: calle,
      altura: _str(d['altura'], 20).trim(),
      link: _str(d['link'], 2000).trim(),
      notas: _str(d['notas'], maxTextoFrecuentes),
      modificado: _int(d['modificado'], DateTime.now().millisecondsSinceEpoch),
    );
  }
}
