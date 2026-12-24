// =====================================================================================
//  RESPALDO .JSON — leer y validar (parseBackup del registro original)
// =====================================================================================
//  Formato "boccanera_backup_v2": el mismo de siempre. Un respaldo exportado del HTML viejo
//  se importa directo en la app, y uno exportado de la app se abre en el HTML viejo.
//  Campos ausentes quedan en null (= "no tocar" al aplicar). Las jornadas sin id o sin fecha
//  válida se descartan (se informa cuántas) y cada campo se normaliza, para que un archivo
//  incompleto o de una versión vieja nunca rompa la pantalla.
// =====================================================================================

import 'notas.dart';
import 'util.dart';

class Respaldo {
  List<Map<String, dynamic>> jobs = [];
  List<Map<String, dynamic>>? locations;
  List<Map<String, dynamic>>? contacts;
  Map<String, String>? profiles;
  Map<String, String>? originalProfiles;
  List<String>? customYears;
  String? themeMode;
  Map<String, bool>? iaPrompt;
  int savedAt = 0;
  bool legacy = false;
  int discarded = 0;
}

/// Tamaño máximo que se acepta al importar (un respaldo real pesa ~1 MB).
const importarMaxMB = 100;

String _str(dynamic v) => v == null ? '' : (v is num ? jsNum(v) : v.toString());

String _hora(dynamic v) {
  final s = _str(v);
  return RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s) ? s : '';
}

Map<String, String> coloresSeguros(dynamic obj) {
  final ok = <String, String>{};
  if (obj is Map) {
    obj.forEach((k, v) {
      if (k != '__proto__' && esColorHex(v)) ok[k.toString()] = v as String;
    });
  }
  return ok;
}

/// (parseBackup) Lanza FormatException si no es un respaldo del registro.
Respaldo parsearRespaldo(dynamic data) {
  final out = Respaldo();
  List rawJobs;
  if (data is List) {
    rawJobs = data;
    out.legacy = true;
  } else if (data is Map && data['type'] == 'boccanera_backup_v2') {
    rawJobs = data['jobs'] is List ? data['jobs'] as List : [];
    if (data['locations'] is List) out.locations = [for (final l in data['locations'] as List) if (l is Map && l['name'] != null && _str(l['name']).isNotEmpty) Map<String, dynamic>.from(l)];
    if (data['contacts'] is List) {
      out.contacts = [
        for (final c in data['contacts'] as List)
          if (c is String && c.isNotEmpty) {'name': c, 'phone': '', 'description': ''} else if (c is Map && c['name'] != null && _str(c['name']).isNotEmpty) Map<String, dynamic>.from(c)
      ];
    }
    if (data['profiles'] is Map && (data['profiles'] as Map).isNotEmpty) out.profiles = (data['profiles'] as Map).map((k, v) => MapEntry(k.toString(), _str(v)));
    if (data['originalProfiles'] is Map) out.originalProfiles = coloresSeguros(data['originalProfiles']);
    if (data['customYears'] is List) out.customYears = [for (final y in data['customYears'] as List) _str(y)].where((y) => RegExp(r'^\d{4}$').hasMatch(y)).toList();
    if (const ['auto', 'light', 'dark'].contains(data['themeMode'])) out.themeMode = data['themeMode'] as String;
    final ia = data['iaPrompt'];
    if (ia is Map) out.iaPrompt = {'lugares': ia['lugares'] != false, 'contactos': ia['contactos'] != false};
    out.savedAt = numSeguro(data['savedAt']).toInt();
  } else {
    throw const FormatException('Formato inválido');
  }

  final total = rawJobs.length;
  final jobs = <Map<String, dynamic>>[];
  for (final r in rawJobs) {
    if (r is! Map) continue;
    final j = Map<String, dynamic>.from(r);
    if (j['id'] == null || _str(j['id']).isEmpty || j['date'] is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(j['date'] as String)) continue;
    j['id'] = idSeguro(_str(j['id']));
    j['income'] = numSeguro(j['income']);
    j['expense'] = numSeguro(j['expense']);
    // (pago mixto: cuánto en efectivo y por transferencia; si viene algo raro, se saca)
    for (final k in const ['pagoEfectivo', 'pagoTransferencia']) {
      if (j.containsKey(k)) {
        final v = numSeguro(j[k]);
        if (v > 0 && j['paymentMethod'] == 'Mixto') {
          j[k] = v;
        } else {
          j.remove(k);
        }
      }
    }
    j['profile'] = _str(j['profile']).isNotEmpty ? _str(j['profile']) : 'Sin entorno';
    j['startTime'] = _hora(j['startTime']);
    j['endTime'] = _hora(j['endTime']);
    j['description'] = limpiarNota(_str(j['description']));
    j['status'] = const ['Finalizado', 'Pendiente', 'En Progreso'].contains(j['status']) ? j['status'] : 'Finalizado';
    j['noCharge'] = j['noCharge'] == true || (j['noCharge'] != null && j['noCharge'] != false && j['noCharge'] != 0 && j['noCharge'] != '');
    final src = (j['destinations'] is List && (j['destinations'] as List).isNotEmpty)
        ? j['destinations'] as List
        : [
            {'location': j['location'], 'altura': j['altura'], 'mapLink': j['mapLink'], 'contact': j['contact'], 'type': j['type']}
          ];
    var dests = [
      for (final d in src)
        if (d is Map)
          <String, dynamic>{
            'location': _str(d['location']).isNotEmpty ? _str(d['location']) : 'Lugar sin especificar',
            'altura': _str(d['altura']),
            'mapLink': linkSeguro(_str(d['mapLink'])),
            'contact': _str(d['contact']),
            'type': _str(d['type']),
            'startTime': _hora(d['startTime']),
            'endTime': _hora(d['endTime']),
            'description': limpiarNota(_str(d['description'])),
          }
    ];
    if (dests.isEmpty) {
      dests = [
        {'location': 'Lugar sin especificar', 'altura': '', 'mapLink': '', 'contact': '', 'type': '', 'startTime': '', 'endTime': '', 'description': ''}
      ];
    }
    j['destinations'] = dests;
    final f = dests.first;
    j['location'] = f['location'];
    j['altura'] = f['altura'];
    j['mapLink'] = f['mapLink'];
    j['contact'] = f['contact'];
    j['type'] = f['type'];
    j.removeWhere((k, _) => k.startsWith('_'));
    // (Serie JB: vínculos con otras secciones —id del presupuesto, del hecho del Calendario—;
    //  si no son un id válido, se sacan. Ver lib/serie/vinculos.dart)
    for (final k in const ['presupuesto', 'hecho']) {
      final v = j[k];
      if (v == null) continue;
      if (v is String && RegExp(r'^[A-Za-z0-9_.\-]{1,64}$').hasMatch(v)) continue;
      j.remove(k);
    }
    jobs.add(j);
  }
  final vistos = <String>{};
  out.jobs = [for (final j in jobs) if (vistos.add(j['id'] as String)) j];
  out.discarded = total - out.jobs.length;
  if (out.locations != null) {
    out.locations = [
      for (final l in out.locations!)
        {
          'name': _str(l['name']),
          'name2': _str(l['name2']),
          'altura': _str(l['altura']),
          'link': linkSeguro(_str(l['link'])),
          'description': limpiarNota(_str(l['description'])),
          'profiles': l['profiles'] is List ? [for (final p in l['profiles'] as List) _str(p)] : <String>[],
        }
    ];
  }
  if (out.contacts != null) {
    out.contacts = [
      for (final c in out.contacts!)
        {
          'name': _str(c['name']),
          // (dic 2026: qué parte del nombre es el apellido; lo carga la ventana única de Contactos)
          if (_str(c['apellido']).trim().isNotEmpty) 'apellido': _str(c['apellido']).trim(),
          'phone': _str(c['phone']),
          'description': limpiarNota(_str(c['description'])),
          if (_str(c['place']).trim().isNotEmpty) 'place': _str(c['place']).trim(),
          // (sus direcciones: calle y altura, solo texto; el registro las ordena al cargar)
          if (c['addresses'] is List)
            'addresses': [
              for (final d in (c['addresses'] as List).take(30))
                if (d is Map) {'street': _str(d['street']), 'altura': _str(d['altura']), if (_str(d['label']).trim().isNotEmpty) 'label': _str(d['label']).trim()},
            ],
        }
    ];
  }
  if (out.profiles != null) {
    final ok = <String, String>{};
    out.profiles!.forEach((k, v) {
      if (esColorHex(v)) ok[k] = v;
    });
    out.profiles = ok.isEmpty ? null : ok;
  }
  return out;
}

/// (snapshotHasData) ¿tiene jornadas, lugares o contactos?
bool tieneDatos(Map s) => (s['jobs'] is List && (s['jobs'] as List).isNotEmpty) || (s['locations'] is List && (s['locations'] as List).isNotEmpty) || (s['contacts'] is List && (s['contacts'] as List).isNotEmpty);
