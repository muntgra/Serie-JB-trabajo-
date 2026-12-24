// =====================================================================================
//  INTELIGENCIA ARTIFICIAL — prompt + «Pegar de la IA» (SECCIÓN 9 del registro original)
// =====================================================================================
//  Para qué: Javier le dicta su día a una IA de chat (en un chat vacío) y la IA le devuelve un
//  CÓDIGO que el registro entiende y con el que completa la jornada sola. La jornada se revisa
//  y se guarda como siempre.
//
//  · PROMPT: assets/textos/prompt_ia.txt (texto fijo, el mismo del registro) + contextoIA()
//    (PARTE 7, armada en el momento con los datos actuales: fecha, jefes (entornos), Lugares
//    Frecuentes y contactos; sin teléfonos). Las dos listas se pueden sacar (Registro.iaOpciones).
//  · CÓDIGO (JSON): { registro, version, jornadas: [ { entorno, fecha, estado, inicio, fin, cobro,
//    pago ("efectivo" | "transferencia" | "mixto" | "", lo agregó la app), pago_efectivo (si es
//    mixto: cuánto en efectivo), gastos, notas, destinos: [ { lugar, altura, mapa?, inicio, fin, contactos: [nombre | { nombre,
//    telefono }], tareas: [], nota } ] } ] }  — lo describe la PARTE 6 del prompt.
//  · parsearCodigoIA() NO modifica nada: devuelve las jornadas ya normalizadas al formato del
//    registro, los avisos para revisar y los contactos / lugares que todavía no están en la base.
//  · CONTACTOS Y LUGARES NUEVOS COMPLETOS (dic 2026): un contacto nuevo puede traer
//    { nombre, telefono, nota } y un destino nuevo "mapa" (el link de Google Maps que le pasé) y
//    "nota_lugar" (lo fijo del lugar: «portero 3B», «el tablero está en el sótano»). Y el código
//    puede traer, además de (o EN VEZ de) las jornadas, "contactos": [{ nombre, telefono, lugar,
//    altura, nota }] y "lugares": [{ lugar, altura, mapa, entorno, nota }] para cuando le digo
//    «agendame este contacto / este lugar» sin que haya trabajo. Así el contacto entra con su
//    número, su dirección y su nota, y el lugar con su link.
//    Es tolerante con lo que agregan los chats y WhatsApp al copiar (texto alrededor, ```, comillas
//    tipográficas, comas de más, espacios duros, horas "8.30" o "6 p. m.", fechas DD/MM, "$50.000").
//
//  Todas las funciones son copia fiel del registro original (iaParse y compañía); las pruebas
//  test/ia_test.dart comparan sus resultados con los del HTML.
// =====================================================================================

import 'dart:convert';

import 'notas.dart' show escaparTexto, notaATextoPlano;
import 'registro.dart';
import 'util.dart';

const iaMaxJornadas = 62, iaMaxDestinos = 40, iaMaxTexto = 20000;

// ── Utilidades ──

/// nombre sin el rol entre paréntesis: "(ENCARGADO) Pablo", "Pablo (encargado)" → "pablo"
String iaSinRol(Object? v) => normalizar((v?.toString() ?? '').replaceAll(RegExp(r'\([^)]*\)'), ' '));

/// calle sin "Av.", "Avenida", "Calle", "Pasaje"...
String iaCalle(Object? v) => iaSinRol(v).replaceFirst(RegExp(r'^(av|avda|avenida|calle|pje|pasaje|bv|boulevard|bulevar)\.?\s+'), '');

/// (iaStr) texto limpio: sin negritas de Markdown, etiquetas HTML, viñetas al principio, espacios de más.
String iaTexto(Object? v, [int max = 500]) {
  if (v == null || v is Map || v is List) return '';
  var s = (v is num ? jsNum(v) : v.toString()).replaceAll(RegExp(r'\r\n?'), '\n');
  s = s.replaceAll(RegExp(r'</?[a-z][^>]*>', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\*\*|__'), '');
  s = s.replaceAll(RegExp(r'^[ \t]*(?:[-*•·▪◦]|\d+[.)])[ \t]+', multiLine: true), '');
  s = s.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r' *\n *'), '\n').trim();
  return s.length > max ? s.substring(0, max) : s;
}

String _parrafos(String txt) => txt.split(RegExp(r'\n+')).map((p) => p.trim()).where((p) => p.isNotEmpty).map((p) => '<p>${escaparTexto(p)}</p>').join();

/// (iaNoteHTML) notas de una parada: primero lo que hizo (lista), después la nota.
String iaNotaHTML(String nota, List<String> tareas) {
  var h = '';
  if (tareas.length == 1 && nota.isEmpty) {
    h += '<p>${escaparTexto(tareas[0])}</p>';
  } else if (tareas.isNotEmpty) {
    h += '<ul>${tareas.map((t) => '<li>${escaparTexto(t)}</li>').join()}</ul>';
  }
  if (nota.isNotEmpty) h += _parrafos(nota);
  return h;
}

class Hora {
  const Hora(this.t, this.fija);
  final String t; // "HH:MM" o '' si está vacía
  final bool fija; // la hora dice si es de mañana o de tarde
}

/// (iaClock) hora en 24 h o con AM/PM. Hora('') si está vacía; null si hay algo que no es una hora.
Hora? iaReloj(Object? v) {
  var t = normalizar(v is num ? jsNum(v) : v);
  t = t.replaceAllMapped(RegExp(r'\b([ap])\s*\.?\s*m\s*\.?(?=\s|$)'), (m) => '${m[1]}m');
  t = t.replaceAll(RegExp(r'\s*(hs|h|horas|hrs)\.?(?=\s|$)'), '').trim();
  if (t.isEmpty) return const Hora('', false);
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
  return Hora('${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}', ap.isNotEmpty || h >= 12);
}

class _Slot {
  _Slot(this.c, this.raw, this.k, this.set);
  final Hora? c;
  final String raw;
  final String k;
  final void Function(String) set;
}

/// (iaOrderTimes) las horas del día en orden; una sin AM/PM que queda más de 45 min antes de la
/// anterior pasa a la tarde si así queda en orden. Devuelve los avisos.
List<String> _ordenarHoras(List<_Slot> slots) {
  final w = <String>[];
  var last = -1;
  _Slot? lastS;
  int mins(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3));
  String hhmm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  String donde(_Slot s) => primeraMayuscula(s.k);
  for (final s in slots) {
    if (s.c == null || s.c!.t.isEmpty) continue;
    var m = mins(s.c!.t);
    if (m < last) {
      if (last - m > 45 && !s.c!.fija && m < 720 && m + 720 >= last) {
        final nt = hhmm(m + 720);
        w.add('${donde(s)}: «${s.raw}» se tomó como $nt (de la tarde), para que quede después de la hora anterior.');
        s.set(nt);
        m += 720;
      } else {
        w.add('${donde(s)} (${s.c!.t}) queda antes de ${lastS!.k} (${hhmm(last)}): revisá esos horarios.');
      }
    }
    if (m >= last) {
      last = m;
      lastS = s;
    }
  }
  return w;
}

/// (iaDate) AAAA-MM-DD, DD/MM/AAAA, DD-MM-AAAA o DD/MM. '' si falta, null si no es una fecha real.
String? iaFecha(Object? v) {
  final t = iaTexto(v, 40);
  if (t.isEmpty) return '';
  int y, mo, d;
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  if (m != null) {
    y = int.parse(m[1]!);
    mo = int.parse(m[2]!);
    d = int.parse(m[3]!);
  } else if ((m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{2,4}))?$').firstMatch(t)) != null) {
    d = int.parse(m![1]!);
    mo = int.parse(m[2]!);
    y = m[3] != null ? int.parse(m[3]!) : DateTime.now().year;
    if (y < 100) y += 2000;
  } else {
    return null;
  }
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d || y < 1990 || y > 2200) return null;
  return fechaISO(dt);
}

/// (iaMoney) número; 'nc' = no se cobra; 0 = vacío / a cobrar; null si no se entiende.
///
/// AUDITORÍA dic 2026 (Javier: «le dije que cobré por transferencia y la app no entendió el
/// cobro, tuve que ponerlo a mano»). La IA a veces escribe el cobro con palabras alrededor:
/// «Cobrado: $60.000», «60.000 por transferencia», «$60.000 (transferencia)», «60 mil», «60k»,
/// «60 lucas», «$ 60.000 ARS», «60.000 pesos». Ahora se toma el ÚNICO monto que haya en el
/// texto, con lo que lo rodee; si hay dos montos distintos (no se sabe cuál es) no se adivina.
Object? iaMonto(Object? v) {
  if (v is num) return (v.isFinite && v >= 0) ? limpiarNum((v * 100).round() / 100) : null;
  final t = normalizar(v);
  if (t.isEmpty || RegExp(r'^a cobrar|^pendiente|^sin cobrar|^no cobrado|^falta cobrar|^por cobrar').hasMatch(t)) return 0;
  if (RegExp(r'no se cobra|sin cargo|no cobr|gratis|favor|presupuesto').hasMatch(t)) return 'nc';
  return iaLeerPlata(t);
}

/// El único monto de un texto («cobré 60.000 por transferencia» → 60000; «60 mil» → 60000), o
/// null si no hay ninguno o hay varios distintos.
num? iaLeerPlata(String texto) {
  final t = normalizar(texto);
  final montos = <num>{};
  for (final m in RegExp(r'(\d[\d.,]*\d|\d)\s*(mil\b|k\b|lucas?\b)?').allMatches(t)) {
    final n = _cifra(m[1]!, conMil: m[2] != null);
    if (n == null || !n.isFinite) continue;
    montos.add(limpiarNum(((m[2] != null ? n * 1000 : n) * 100).round() / 100));
  }
  return montos.length == 1 ? montos.first : null;
}

/// Una cifra escrita a la argentina o a la yanqui: «60.000», «60,000», «60000», «1.500,50»,
/// «1,500.50», «60000.00»; con «mil» / «k» después, «1.5» y «1,5» son uno y medio. null si no se
/// entiende.
num? _cifra(String c, {bool conMil = false}) {
  if (RegExp(r'^\d+$').hasMatch(c)) return int.parse(c);
  if (conMil && RegExp(r'^\d+[.,]\d{1,2}$').hasMatch(c)) return double.parse(c.replaceAll(',', '.'));
  if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(c)) return int.parse(c.replaceAll('.', '')); // 60.000
  if (RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(c)) return int.parse(c.replaceAll(',', '')); // 60,000
  if (RegExp(r'^\d{1,3}(\.\d{3})*,\d{1,2}$').hasMatch(c)) return double.parse(c.replaceAll('.', '').replaceAll(',', '.')); // 1.500,50
  if (RegExp(r'^\d{1,3}(,\d{3})*\.\d{1,2}$').hasMatch(c)) return double.parse(c.replaceAll(',', '')); // 1,500.50
  if (RegExp(r'^\d+[.,]\d{1,2}$').hasMatch(c)) return double.parse(c.replaceAll(',', '.')); // 60000.00
  return null;
}

/// Cómo se cobró: «Efectivo», «Transferencia», «Mixto» (una parte de cada una) o null (no se dijo
/// / no se entiende). Lo agregó la app (el registro original no lo tenía).
String? iaPago(Object? v) {
  final t = normalizar(v);
  if (t.isEmpty) return null;
  final ef = RegExp(r'efectivo|cash|en mano|billete|plata en mano').hasMatch(t);
  final tr = RegExp(r'transf|mercado ?pago|\bmp\b|cbu|cvu|alias|deposit|banco|billetera virtual|uala|naranja x').hasMatch(t);
  if (RegExp(r'mixto|mitad y mitad|parte y parte').hasMatch(t) || (ef && tr)) return 'Mixto';
  if (ef) return 'Efectivo';
  if (tr) return 'Transferencia';
  return null;
}

/// Pago mixto: cuánto fue en efectivo. Lo busca en "pago_efectivo" o en el texto («50 mil en
/// efectivo y 50 por transferencia», «mitad y mitad» → la mitad del cobro). null si no se sabe.
num? iaEfectivo(Map j, Object? pagoTexto, num cobro) {
  for (final k in const ['pago_efectivo', 'pagoEfectivo', 'efectivo']) {
    final m = iaMonto(j[k]);
    if (m is num && m > 0) return m;
  }
  final t = normalizar('${pagoTexto ?? ''} ${j['notas'] ?? ''}');
  final m = RegExp(r'(\d[\d.,]*\d|\d)\s*(mil\b|k\b|lucas?\b)?\s*(?:pesos\s*)?(?:en |de |por )?(?:efectivo|mano|cash)').firstMatch(t);
  if (m != null) {
    final n = _cifra(m[1]!, conMil: m[2] != null);
    if (n != null && n.isFinite) return limpiarNum(((m[2] != null ? n * 1000 : n) * 100).round() / 100);
  }
  if (cobro > 0 && RegExp(r'mitad y mitad|la mitad|parte y parte').hasMatch(t)) return limpiarNum(cobro / 2);
  return null;
}

/// (iaProfile) nombre exacto, o la única coincidencia por palabras ("papá" → "Papá (Luis)").
String? iaEntorno(Registro r, Object? v) {
  final t = normalizar(v);
  if (t.isEmpty) return null;
  final nombres = r.entornos.keys.toList();
  for (final n in nombres) {
    if (normalizar(n) == t) return n;
  }
  List<String> palabras(String n) => normalizar(n).replaceAll(RegExp(r'[()]'), ' ').split(' ').where((w) => w.length >= 3 && !const ['los', 'las', 'del', 'con', 'para', 'trabajos'].contains(w)).toList();
  final tw = t.split(RegExp(r'[\s()]+'));
  final hits = nombres.where((n) => palabras(n).any(tw.contains)).toList();
  return hits.length == 1 ? hits[0] : null;
}

/// (iaFindPlace) exacto; si no, sin el rol; si no, sin "Av." — siempre con la MISMA altura.
Map<String, dynamic>? iaBuscarLugar(Registro r, String nombre, String altura) {
  String full(Map l) => nombreLugar(l);
  final a = normalizar(altura);
  for (final key in <String Function(Object?)>[normalizar, iaSinRol, iaCalle]) {
    for (final l in r.lugares) {
      if (key(full(l)) == key(nombre) && normalizar(l['altura']) == a) return l;
    }
  }
  return null;
}

/// (iaFindContact) exacto, o el único con ese nombre sin el rol.
Map<String, dynamic>? iaBuscarContacto(Registro r, String nombre) {
  for (final c in r.contactos) {
    if (normalizar(c['name']) == normalizar(nombre)) return c;
  }
  final bare = r.contactos.where((c) => iaSinRol(c['name']) == iaSinRol(nombre)).toList();
  return bare.length == 1 ? bare[0] : null;
}

/// (iaExtract) saca el JSON de lo pegado.
dynamic iaExtraer(String txt) {
  final raw = txt.replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2060\uFEFF]'), '').replaceAll(RegExp(r'[\u00A0\u202F\u2007]'), ' ').replaceAll(RegExp(r'\r\n?'), '\n');
  final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
  if (a < 0 || b <= a) throw const FormatException('No encontré ningún código. Copiá el bloque de código completo que te dio la IA (con el botón «Copiar» del chat).');
  final t = raw.substring(a, b + 1);
  String sinComa(String s) => s.replaceAllMapped(RegExp(r',(\s*[}\]])'), (m) => m[1]!);
  for (final s in [t, sinComa(t), sinComa(t.replaceAll(RegExp('[“”„«»]'), '"').replaceAll(RegExp('[‘’]'), "'"))]) {
    try {
      return jsonDecode(s);
    } catch (_) {}
  }
  throw const FormatException('El código está incompleto o tiene un error (puede haberse cortado al copiarlo). Pedile a la IA: «pasame el código de nuevo, completo y en un solo bloque».');
}

class LecturaIA {
  LecturaIA(this.jornadas, this.avisos, this.contactosNuevos, this.lugaresNuevos);
  /// Cada jornada con la forma del formulario (profile, date, status, startTime, endTime, income,
  /// expense, noCharge, description, destinations[]) y sus propios avisos en 'warns'.
  final List<Map<String, dynamic>> jornadas;
  final List<String> avisos;
  final List<Map<String, dynamic>> contactosNuevos;
  final List<Map<String, dynamic>> lugaresNuevos;
}

/// (iaParse) lee el código SIN modificar nada. Lanza FormatException con un mensaje para Javier.
LecturaIA parsearCodigoIA(Registro r, String txt, {String? entornoFormulario}) {
  final data = iaExtraer(txt);
  if (data is Map && (data['type'] == 'boccanera_backup_v2' || data['jobs'] is List)) {
    throw const FormatException('Eso es un respaldo completo del registro (.json), no el código de la IA. Los respaldos se cargan con «Importar Respaldo», en el menú ☰ → Respaldo (.json).');
  }
  final List? lista = data is List ? data : (data is Map && data['jornadas'] is List ? data['jornadas'] as List : ((data is Map && (_v(data['destinos']) || _v(data['fecha']) || _v(data['entorno']))) ? [data] : null));
  // contactos / lugares sueltos (sin jornada): «agendame este contacto»
  final sueltosC = data is Map && data['contactos'] is List ? (data['contactos'] as List).whereType<Map>().take(60).toList() : const <Map>[];
  final sueltosL = data is Map && data['lugares'] is List ? (data['lugares'] as List).whereType<Map>().take(60).toList() : const <Map>[];
  final haySueltos = sueltosC.isNotEmpty || sueltosL.isNotEmpty;
  if (lista == null && !haySueltos) throw const FormatException('El código no trae ninguna jornada. Pedile a la IA: «pasame el código del día de nuevo, con el formato del prompt».');
  final items = (lista ?? const []).whereType<Map>().take(iaMaxJornadas).toList();
  if (items.isEmpty && !haySueltos) throw const FormatException('El código no trae ninguna jornada válida.');
  final fallback = (entornoFormulario != null && r.entornos.containsKey(entornoFormulario))
      ? entornoFormulario
      : ((r.entornoActual != 'Todos' && r.entornos.containsKey(r.entornoActual)) ? r.entornoActual : r.entornos.keys.first);
  final nuevosC = <String, Map<String, dynamic>>{};
  final nuevosL = <String, Map<String, dynamic>>{};
  final avisos = <String>[];
  final jornadas = <Map<String, dynamic>>[];
  for (var ji = 0; ji < items.length; ji++) {
    final j = items[ji];
    final w = <String>[];
    final tag = items.length > 1 ? 'Jornada ${ji + 1}: ' : '';
    var profile = iaEntorno(r, j['entorno']);
    if (profile == null) {
      profile = fallback;
      w.add(_v(j['entorno']) ? 'El entorno «${iaTexto(j['entorno'], 60)}» no existe en el registro: quedó en «$profile». Cambialo si no es ese.' : 'El código no dice el entorno: quedó en «$profile».');
    }
    var date = iaFecha(j['fecha']);
    if (date == null || date.isEmpty) {
      if (date == null) {
        w.add('La fecha «${iaTexto(j['fecha'], 40)}» no es válida: quedó la de hoy.');
      } else {
        w.add('El código no dice la fecha: quedó la de hoy.');
      }
      date = fechaISO();
    }
    final src = (j['destinos'] is List ? j['destinos'] as List : const []).whereType<Map>().take(iaMaxDestinos).toList();
    final dests = <Map<String, dynamic>>[];
    final relojes = <List<Hora?>>[];
    final crudos = <List<String>>[];
    for (final d in (src.isNotEmpty ? src : [<String, dynamic>{}])) {
      var name = iaTexto(d['lugar'], 200);
      var alt = iaTexto(d['altura'], 20).replaceFirst(RegExp(r'^n[°º.]?\s*', caseSensitive: false), '');
      if (alt.isEmpty) {
        final m = RegExp(r'^(.*\D)\s+(\d{1,5})$').firstMatch(name);
        if (m != null) {
          name = m[1]!.trim();
          alt = m[2]!;
        }
      }
      final loc = name.isNotEmpty ? iaBuscarLugar(r, name, alt) : null;
      var mapLink = linkSeguro(iaTexto(_v(d['mapa']) ? d['mapa'] : d['link'], 600));
      if (loc != null) {
        name = nombreLugar(loc);
        alt = (loc['altura'] ?? '').toString();
        if ((loc['link'] ?? '').toString().isNotEmpty) mapLink = loc['link'].toString();
      } else if (name.isNotEmpty && !esNA(name)) {
        final key = '${normalizar(name)}|${normalizar(alt)}';
        final prev = nuevosL[key];
        if (prev != null) {
          final ps = prev['profiles'] as List<String>;
          if (!ps.contains(profile)) ps.add(profile);
        } else {
          nuevosL[key] = {'name': name, 'name2': '', 'altura': alt, 'link': mapLink, 'description': _parrafos(iaTexto(d['nota_lugar'], 2000)), 'profiles': <String>[profile]};
        }
      }
      final here = '$name $alt'.trim();
      final nombres = <String>[];
      final cs = d['contactos'] is List ? d['contactos'] as List : (_v(d['contactos']) ? [d['contactos']] : const []);
      for (final c in cs.take(30)) {
        final nm = iaTexto(c is Map ? (_v(c['nombre']) ? c['nombre'] : c['name']) : c, 120).replaceAll(';', ',');
        if (nm.isEmpty || esNA(nm)) continue;
        final phone = c is Map ? iaTexto(_v(c['telefono']) ? c['telefono'] : c['phone'], 40) : '';
        final nota = c is Map ? iaTexto(c['nota'], 2000) : '';
        final found = iaBuscarContacto(r, nm);
        final finalName = found != null ? found['name'].toString() : nm;
        if (found == null) {
          final k = normalizar(nm);
          final prev = nuevosC[k];
          if (prev == null) {
            nuevosC[k] = {'name': nm, 'phone': phone, 'description': _parrafos(nota), if (here.isNotEmpty) 'place': here, if (name.isNotEmpty) 'addresses': [{'street': name, 'altura': alt}]};
          } else {
            if ((prev['phone'] as String).isEmpty && phone.isNotEmpty) prev['phone'] = phone;
            if ((prev['description'] as String).isEmpty && nota.isNotEmpty) prev['description'] = _parrafos(nota);
          }
        }
        if (!nombres.any((n) => normalizar(n) == normalizar(finalName))) nombres.add(finalName);
      }
      final tl = d['tareas'] is List ? d['tareas'] as List : (_v(d['tareas']) ? [d['tareas']] : const []);
      final tareas = tl.map((t) => iaTexto(t, iaMaxTexto)).where((t) => t.isNotEmpty).take(200).toList();
      final st = iaReloj(d['inicio']), en = iaReloj(d['fin']);
      if (st == null || en == null) w.add('El horario del destino ${here.isNotEmpty ? here : 'sin dirección'} no se entiende («${iaTexto(d['inicio'], 20)}» / «${iaTexto(d['fin'], 20)}»): quedó vacío.');
      dests.add({
        'location': name,
        'altura': alt,
        'mapLink': mapLink,
        'contact': nombres.join('; '),
        'type': '',
        'startTime': st?.t ?? '',
        'endTime': en?.t ?? '',
        'description': iaNotaHTML(iaTexto(d['nota'], iaMaxTexto), tareas),
      });
      relojes.add([st, en]);
      crudos.add([iaTexto(d['inicio'], 20), iaTexto(d['fin'], 20)]);
    }
    final cs0 = iaReloj(j['inicio']), ce0 = iaReloj(j['fin']);
    String? start = cs0?.t, end = ce0?.t;
    if (cs0 == null || ce0 == null) w.add('El horario de la jornada no se entiende («${iaTexto(j['inicio'], 20)}» / «${iaTexto(j['fin'], 20)}»).');
    String lbl(Map x) {
      final s = '${x['location']} ${x['altura']}'.trim();
      return s.isNotEmpty ? s : 'sin dirección';
    }
    final slots = <_Slot>[_Slot(cs0, iaTexto(j['inicio'], 20), 'el inicio de la jornada', (t) => start = t)];
    for (var i = 0; i < dests.length; i++) {
      final x = dests[i];
      slots.add(_Slot(relojes[i][0], crudos[i][0], 'la llegada a ${lbl(x)}', (t) => x['startTime'] = t));
      slots.add(_Slot(relojes[i][1], crudos[i][1], 'la salida de ${lbl(x)}', (t) => x['endTime'] = t));
    }
    slots.add(_Slot(ce0, iaTexto(j['fin'], 20), 'el fin de la jornada', (t) => end = t));
    w.addAll(_ordenarHoras(slots));
    final ds = dests.map((x) => x['startTime'] as String).where((s) => s.isNotEmpty).toList()..sort();
    final de = dests.map((x) => x['endTime'] as String).where((s) => s.isNotEmpty).toList()..sort();
    if ((start == null || start!.isEmpty) && ds.isNotEmpty) start = ds.first;
    if ((end == null || end!.isEmpty) && de.isNotEmpty) end = de.last;
    start ??= '';
    end ??= '';
    if (dests.length == 1) {
      if ((dests[0]['startTime'] as String).isEmpty) dests[0]['startTime'] = start;
      if ((dests[0]['endTime'] as String).isEmpty) dests[0]['endTime'] = end;
    } else {
      if ((dests[0]['startTime'] as String).isEmpty) dests[0]['startTime'] = start;
      if ((dests.last['endTime'] as String).isEmpty) dests.last['endTime'] = end;
    }
    int? mins(String? t) => (t == null || t.isEmpty) ? null : int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3));
    final sM = mins(start), eM = mins(end);
    if (sM != null && eM != null && eM <= sM) w.add('La jornada termina ($end) antes de empezar ($start): revisá si es de mañana o de tarde.');
    for (final x in dests) {
      final s = mins(x['startTime'] as String), e = mins(x['endTime'] as String), l = lbl(x);
      if (s != null && e != null && e < s) {
        w.add('En $l el fin (${x['endTime']}) es antes del inicio (${x['startTime']}).');
      } else if (sM != null && eM != null && eM > sM && ((s != null && (s < sM || s > eM)) || (e != null && (e < sM || e > eM)))) {
        final xs = (x['startTime'] as String).isNotEmpty ? x['startTime'] : '?';
        final xe = (x['endTime'] as String).isNotEmpty ? x['endTime'] : '?';
        w.add('En $l el horario ($xs a $xe) queda fuera de la jornada ($start a $end): revisá mañana / tarde.');
      }
      if ((s != null && s < 360) || (e != null && e < 360 && e > 0)) w.add('En $l hay una hora de madrugada (${s != null && s < 360 ? x['startTime'] : x['endTime']}): ¿no era de la tarde?');
    }
    // (el cobro, aunque la IA lo haya llamado de otra forma)
    // (si «cobro» dice «Cobrado» y el número vino en «ingresos» / «monto», se usa ese)
    final candidatos = [for (final k in const ['cobro', 'ingresos', 'ingreso', 'monto', 'importe', 'cobrado']) if (j[k] != null) j[k]];
    final cobroIA = candidatos.firstWhere((x) {
      final m = iaMonto(x);
      return m == 'nc' || (m is num && m > 0);
    }, orElse: () => candidatos.isEmpty ? null : candidatos.first);
    var money = iaMonto(cobroIA);
    // «60.000 por transferencia», «Cobrado por transferencia»: la forma de pago se anota aparte
    final pagoEnCobro = iaPago(cobroIA);
    num income = 0;
    var noCharge = false;
    if (money == 'nc') {
      noCharge = true;
    } else if (money == null) {
      final dice = normalizar(cobroIA);
      // «Cobrado» / «transferencia» sin número: el monto se busca en la nota del día («cobré
      // $60.000 por transferencia»); si hay uno solo, se usa y se avisa
      final cobrado = RegExp(r'cobrad|cobre|pagad|me pag|transf|efectivo|mercado ?pago').hasMatch(dice);
      final enNota = cobrado ? _montoEnNota(j['notas']) : null;
      if (enNota != null) {
        income = enNota;
        w.add('El cobro decía «${iaTexto(cobroIA, 40)}» sin el monto: tomé \$${_miles(enNota)} de la nota del día. Revisalo.');
      } else if (cobrado) {
        w.add('Dice que cobraste («${iaTexto(cobroIA, 40)}») pero no cuánto: quedó «A cobrar». Poné el monto.');
      } else {
        w.add('El cobro «${iaTexto(cobroIA, 40)}» no se entiende: quedó «A cobrar».');
      }
    } else {
      income = money as num;
    }
    final pagoIA = j['pago'] ?? j['forma_pago'] ?? j['formaPago'] ?? j['medio'];
    final pago = noCharge ? null : (iaPago(pagoIA) ?? pagoEnCobro);
    if (!noCharge && pago == null && _v(pagoIA) && !RegExp(r'^(-|—|ninguno|no|sin|nada)$').hasMatch(normalizar(pagoIA))) w.add('La forma de pago «${iaTexto(pagoIA, 40)}» no se entiende: quedó sin anotar.');
    // pago mixto: cuánto en efectivo (lo demás, por transferencia)
    num? efectivo;
    if (pago == 'Mixto') {
      efectivo = iaEfectivo(j, pagoIA ?? cobroIA, income);
      if (efectivo == null || efectivo > income) {
        efectivo = null;
        w.add('El pago fue mixto pero no queda claro cuánto en efectivo: completalo en «En efectivo».');
      }
    }
    var expense = iaMonto(j['gastos']);
    if (expense == null || expense == 'nc') {
      if (_v(j['gastos'])) w.add('Los gastos «${iaTexto(j['gastos'], 40)}» no se entienden: quedaron en 0.');
      expense = 0;
    }
    final description = _parrafos(iaTexto(j['notas'], iaMaxTexto));
    final dup = r.jornadas.values.any((x) => x['date'] == date && x['profile'] == profile);
    if (dup) w.add('Ya tenés una jornada de $profile el ${fechaTexto(date).toLowerCase()}: esta se suma como otra (si era la misma, cancelá y editá la que ya tenés).');
    avisos.addAll(w.map((x) => tag + x));
    final est = normalizar(j['estado']);
    final status = RegExp('pendiente').hasMatch(est) ? 'Pendiente' : (RegExp(r'progreso|curso').hasMatch(est) ? 'En Progreso' : 'Finalizado');
    jornadas.add({
      'profile': profile,
      'date': date,
      'status': status,
      'startTime': start,
      'endTime': end,
      'income': income,
      'expense': expense,
      'noCharge': noCharge,
      if (pago != null) 'paymentMethod': pago,
      if (efectivo != null) ...{'pagoEfectivo': efectivo, 'pagoTransferencia': income - efectivo},
      'description': description,
      'destinations': dests,
      'warns': w,
    });
  }
  // ── contactos / lugares sueltos (sin jornada) ──
  for (final x in sueltosL) {
    var name = iaTexto(_v(x['lugar']) ? x['lugar'] : x['calle'], 200);
    var alt = iaTexto(x['altura'], 20).replaceAll(RegExp(r'[^0-9]'), '');
    if (alt.isEmpty) {
      final m = RegExp(r'^(.*?)\s+(\d{1,5})$').firstMatch(name);
      if (m != null) {
        name = m[1]!.trim();
        alt = m[2]!;
      }
    }
    if (name.isEmpty || esNA(name) || iaBuscarLugar(r, name, alt) != null) continue;
    final key = '${normalizar(name)}|${normalizar(alt)}';
    final ent = iaEntorno(r, x['entorno']);
    final prev = nuevosL[key];
    final link = linkSeguro(iaTexto(_v(x['mapa']) ? x['mapa'] : x['link'], 600));
    final nota = _parrafos(iaTexto(x['nota'], 2000));
    if (prev == null) {
      nuevosL[key] = {'name': name, 'name2': '', 'altura': alt, 'link': link, 'description': nota, 'profiles': <String>[?ent]};
    } else {
      if ((prev['link'] as String).isEmpty) prev['link'] = link;
      if ((prev['description'] as String).isEmpty) prev['description'] = nota;
    }
  }
  for (final x in sueltosC) {
    final nm = iaTexto(_v(x['nombre']) ? x['nombre'] : x['name'], 120).replaceAll(';', ',');
    if (nm.isEmpty || esNA(nm) || iaBuscarContacto(r, nm) != null) continue;
    var calle = iaTexto(_v(x['lugar']) ? x['lugar'] : (_v(x['calle']) ? x['calle'] : x['direccion']), 200);
    var alt = iaTexto(x['altura'], 20).replaceAll(RegExp(r'[^0-9]'), '');
    if (alt.isEmpty) {
      final m = RegExp(r'^(.*?)\s+(\d{1,5})$').firstMatch(calle);
      if (m != null) {
        calle = m[1]!.trim();
        alt = m[2]!;
      }
    }
    // (si la dirección ya es un lugar guardado, con su nombre exacto)
    final loc = calle.isNotEmpty ? iaBuscarLugar(r, calle, alt) : null;
    if (loc != null) {
      calle = nombreLugar(loc);
      alt = (loc['altura'] ?? '').toString();
    }
    final k = normalizar(nm);
    final here = '$calle $alt'.trim();
    nuevosC[k] = {
      ...?nuevosC[k],
      'name': nm,
      'phone': iaTexto(_v(x['telefono']) ? x['telefono'] : x['phone'], 40),
      'description': _parrafos(iaTexto(x['nota'], 2000)),
      if (here.isNotEmpty) 'place': here,
      if (calle.isNotEmpty) 'addresses': [{'street': calle, 'altura': alt}],
    };
    // (su dirección, si es nueva, también como lugar frecuente)
    if (calle.isNotEmpty && loc == null && !esNA(calle)) {
      nuevosL.putIfAbsent('${normalizar(calle)}|${normalizar(alt)}', () => {'name': calle, 'name2': '', 'altura': alt, 'link': '', 'description': '', 'profiles': <String>[]});
    }
  }
  return LecturaIA(jornadas, avisos, nuevosC.values.toList(), nuevosL.values.toList());
}

/// Valor "verdadero" a la manera de JavaScript (no vacío, no 0, no null).
bool _v(Object? x) => x != null && x != false && x != 0 && x != '';

// ── Prompt ──

/// (iaContext) PARTE 7: los datos actuales del registro.
String contextoIA(Registro r, {Map<String, bool>? opciones, DateTime? ahora}) {
  final o = opciones ?? r.iaOpciones;
  final now = ahora ?? DateTime.now();
  final l = <String>[];
  l.addAll(['══════════════════════════════════', 'PARTE 7. MIS DATOS ACTUALES (salen de mi registro)', '══════════════════════════════════']);
  l.addAll(['Copié este prompt el ${fechaTexto(fechaISO(now)).toLowerCase()} (${fechaISO(now)}) a las ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}.', '']);
  l.add('JEFES (en el registro, ENTORNOS; nombre exacto para "entorno"):');
  for (final p in r.entornos.keys) {
    l.add('• $p');
  }
  l.add('');
  if (o['lugares'] != false) {
    l.add('LUGARES FRECUENTES (${r.lugares.length}) — "lugar" | "altura" | jefe (entorno) | mapa | nota:');
    final locs = [...r.lugares]..sort((a, b) {
        final c = _compararES(normalizar(a['name']), normalizar(b['name']));
        return c != 0 ? c : _compararNumerico((a['altura'] ?? '').toString(), (b['altura'] ?? '').toString());
      });
    for (final x in locs) {
      final nota = _cortar(notaATextoPlano(x['description']?.toString()).replaceAll('\n', ' '), 140);
      final ps = ((x['profiles'] as List?) ?? const []).map((e) => e.toString()).where(r.entornos.containsKey).join(', ');
      l.add('• ${nombreLugar(x)} | ${(x['altura'] ?? '').toString().isNotEmpty ? x['altura'] : '—'} | ${ps.isNotEmpty ? ps : '—'} | ${(x['link'] ?? '').toString().isNotEmpty ? 'con link' : 'sin link'}${nota.isNotEmpty ? ' | $nota' : ''}');
    }
    if (locs.isEmpty) l.add('• (todavía no hay lugares guardados)');
  } else {
    l.add('LUGARES FRECUENTES: no van en este prompt. Escribí cada lugar como te lo digo (calle con mayúscula y tildes, y la altura en "altura"); mi registro lo reconoce solo. En la vista, el mapa va como «🗺️ Mapa: lo completa el registro». Para deducir el jefe, guiate por lo que te digo.');
  }
  l.add('');
  if (o['contactos'] != false) {
    l.add('CONTACTOS (${r.contactos.length}) — nombre exacto | edificio o lugar | nota:');
    for (final c in r.contactos) {
      final nota = _cortar(notaATextoPlano(c['description']?.toString()).replaceAll('\n', ' '), 140);
      final ds = r.direccionesContacto(c).map(textoDireccion).join(' · ');
      l.add('• ${c['name']} | ${ds.isNotEmpty ? ds : '—'}${nota.isNotEmpty ? ' | $nota' : ''}');
    }
    if (r.contactos.isEmpty) l.add('• (todavía no hay contactos guardados)');
  } else {
    l.add('CONTACTOS: no van en este prompt. Escribí a cada persona como te la digo, con su rol entre paréntesis y en mayúsculas adelante si lo dije («(ENCARGADO) Pablo»); mi registro la reconoce sola.');
  }
  return l.join('\n');
}

/// (buildIAPrompt) [base] es el texto de assets/textos/prompt_ia.txt.
String armarPromptIA(String base, Registro r, {Map<String, bool>? opciones, DateTime? ahora}) => '${base.trim()}\n\n${contextoIA(r, opciones: opciones, ahora: ahora)}\n';

/// Caracteres reales (un emoji cuenta 1).
int caracteres(String t) => t.runes.length;

/// slice(0, n) de JavaScript (cuenta unidades UTF-16, igual que substring).
String _cortar(String s, int n) => s.length <= n ? s : s.substring(0, n);

int _compararES(String a, String b) => a.compareTo(b);

/// localeCompare con números: "95" antes que "1200".
int _compararNumerico(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a).map((m) => m[0]!).toList(), pb = re.allMatches(b).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
    final c = (na != null && nb != null) ? na.compareTo(nb) : normalizar(pa[i]).compareTo(normalizar(pb[i]));
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// Un monto de dinero en la nota del día («cobré $60.000», «me pagaron 60 mil»), si hay UNO solo
/// cerca de una palabra de cobro; si no, null.
num? _montoEnNota(Object? notas) {
  final t = normalizar(notas);
  if (t.isEmpty) return null;
  final montos = <num>{};
  for (final m in RegExp(r'(cobr\w*|pag\w*|transfir\w*|ingres\w*)[^.\n]{0,40}?\$?\s*((?:\d[\d.,]*\d|\d)\s*(?:mil\b|k\b|lucas?\b)?)').allMatches(t)) {
    final n = iaLeerPlata(m[2]!);
    if (n != null && n > 0) montos.add(n);
  }
  return montos.length == 1 ? montos.first : null;
}

String _miles(num n) => n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
