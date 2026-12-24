// =====================================================================================
//  CONTACTOS Y LUGARES FRECUENTES COMPARTIDOS (Registro de Trabajo ↔ Presupuestos)
// =====================================================================================
//  Cada sección guarda sus contactos y lugares en SU base (como en su app suelta: sus respaldos,
//  su sincronización y sus pantallas siguen igual). Serie JB los mantiene IGUALES entre las dos:
//  lo que se agrega, se corrige o se borra en una aparece en la otra, venga de donde venga (a
//  mano, de un presupuesto que «aprendió» un cliente nuevo, de la IA o de la sincronización con
//  el celular). Gastos no tiene contactos ni lugares.
//
//  QUÉ SE COMPARTE (lo que tienen las dos):
//    · contacto: nombre, teléfono, notas y direcciones (calle + altura + su detalle corto:
//      «Oficina», «Casa»). Lo que solo tiene
//      Presupuestos (email, CUIT, con quién tratás, piso/depto) queda allá, sin tocarse.
//      El APELLIDO (dic 2026) viaja también, así el respaldo de Trabajo solo lo lleva; si un lado
//      no lo tiene, nunca le borra el suyo al otro (en Trabajo no se edita).
//    · lugar: calle (en Trabajo, «Calle y Esquina» si tiene esquina), altura, link de Google Maps
//      y notas. Los entornos del lugar (solo Trabajo) quedan en Trabajo.
//  Cómo se reconoce «el mismo»: contacto por el NOMBRE (sin tildes ni mayúsculas); lugar por
//  calle + altura (claveLugar de Presupuestos).
//
//  CÓMO FUNCIONA:
//    · Al arrancar, se UNEN: lo que falta en una se agrega en la otra; si están en las dos, se
//      completan los datos vacíos (nunca se pisa uno lleno ni se borra nada).
//      (Un contacto o lugar que borraste en Presupuestos no vuelve a entrar ahí desde Trabajo.)
//    · Después, cada vez que una cambia, se compara con cómo estaba («firmas») y se pasa SOLO la
//      diferencia a la otra: nuevo / cambiado → se guarda igual allá; borrado → se borra allá;
//      uno solo que desaparece y uno solo que aparece a la vez → es un CAMBIO DE NOMBRE (en Trabajo
//      se renombra también en sus jornadas, con la función de siempre).
//    · NUNCA REPETIDOS (dic 2026): un contacto por nombre y un lugar por dirección, en las dos.
//      Cada sección junta sus repetidos sola (unirRepetidos: al abrir, al importar y al
//      sincronizar). Lo que se crea acá en Presupuestos lleva un id ESTABLE (el mismo en la PC y
//      en el celular para el mismo nombre / dirección): al sincronizar los dos aparatos es UNO
//      solo, no dos copias con ids distintos —eso era lo que duplicaba—.
//    · DESPUÉS DE IMPORTAR un respaldo (de la app suelta o el de Serie JB) se vuelven a UNIR, en
//      vez de pasar la diferencia: un respaldo de Presupuestos no trae los contactos que solo
//      estaban en Trabajo, y eso no es «los borré» (antes se borraban de Trabajo).
//    · Las escrituras usan las funciones de cada sección (guardarContacto, guardarLugar, borrar…):
//      cada una guarda, marca para sincronizar y avisa a su pantalla como siempre.
//  La pantalla general abre las ventanas de Contactos y Lugares (las de Presupuestos, que tienen
//  todos los campos): lo que se edita ahí queda en las dos.
// =====================================================================================

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/frecuentes.dart';
import '../trabajo/datos/notas.dart' show notaATextoPlano;
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show nombreLugar;

/// Desde cuántos contactos/lugares que desaparecen de un solo cambio se toma como un borrado
/// MASIVO (que no se pasa a las otras secciones: ver _pasar). A mano se borra de a uno.
const borradoMasivo = 3;

/// Contacto en la forma común.
class _C {
  _C(this.nombre, this.telefono, this.notas, this.dirs, [this.apellido = '']);
  final String nombre, telefono, notas;
  /// Qué parte del final del nombre es el apellido (ver partesNombre); '' si no se sabe.
  final String apellido;
  /// (calle, altura, detalle): el detalle es «Oficina», «Casa»… ('label' en Trabajo, 'detalle' en
  /// Presupuestos).
  final List<(String, String, String)> dirs;
  String get clave => normalFrec(nombre);
  String get firma => jsonEncode([nombre, telefono, notas, [for (final d in dirs) '${d.$1}|${d.$2}|${d.$3}'], apellido]);
}

/// Lugar en la forma común.
class _L {
  _L(this.calle, this.altura, this.link, this.notas);
  final String calle, altura, link, notas;
  String get clave => claveLugar(calle, altura);
  String get firma => jsonEncode([calle, altura, link, notas]);
}

String _s(Object? v) => (v ?? '').toString().trim();

/// Las notas de Trabajo son HTML (con formato); en Presupuestos, texto. Se comparan como texto.
String _textoT(Object? html) => notaATextoPlano(html?.toString()).trim();

/// Notas de Presupuestos, comparables con las de Trabajo (sin renglones vacíos de más).
String _textoP(String t) => t.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n\s*\n+'), '\n').trim();

/// Texto → nota de Trabajo (sin formato, con sus renglones).
String _htmlT(String texto) => texto.isEmpty ? '' : texto.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('\n', '<br>');

class FrecuentesSerie {
  FrecuentesSerie({required this.registro, required this.editor});
  final Registro registro;
  final Editor editor;

  bool _aplicando = false;
  bool _iniciado = false;
  int _impT = 0, _impP = 0;
  String _crudoT = '', _crudoP = '';
  Map<String, String> _fcT = {}, _flT = {}, _fcP = {}, _flP = {};

  // ── lectura ──
  List<_C> _contactosT() => [
        for (final c in registro.contactos)
          if (_s(c['name']).isNotEmpty) _C(_s(c['name']), _s(c['phone']), _textoT(c['description']), [for (final d in registro.direccionesContacto(c)) (_s(d['street']), _s(d['altura']), _s(d['label']))], _s(c['apellido'])),
      ];
  List<_L> _lugaresT() => [
        for (final l in registro.lugares)
          if (nombreLugar(l).trim().isNotEmpty) _L(nombreLugar(l).trim(), _s(l['altura']), _s(l['link']), _textoT(l['description'])),
      ];
  List<_C> _contactosP() => [
        for (final c in editor.contactos)
          if (c.nombre.trim().isNotEmpty) _C(c.nombre.trim(), c.telefono.trim(), _textoP(c.notas), [for (final d in c.direcciones) (d.calle.trim(), d.altura.trim(), d.detalle.trim())], c.apellido.trim()),
      ];
  List<_L> _lugaresP() => [
        for (final l in editor.lugares) _L(l.calle.trim(), l.altura.trim(), l.link.trim(), _textoP(l.notas)),
      ];

  Map<String, String> _firmasC(List<_C> l) => {for (final c in l) c.clave: c.firma};
  Map<String, String> _firmasL(List<_L> l) => {for (final x in l) x.clave: x.firma};
  String _crudoDeT() => jsonEncode([registro.contactos, registro.lugares]);
  String _crudoDeP() => jsonEncode([[for (final c in editor.contactos) c.toJson()], [for (final l in editor.lugares) l.toJson()]]);

  void _tomarFirmas() {
    _crudoT = _crudoDeT();
    _crudoP = _crudoDeP();
    _fcT = _firmasC(_contactosT());
    _flT = _firmasL(_lugaresT());
    _fcP = _firmasC(_contactosP());
    _flP = _firmasL(_lugaresP());
  }

  /// Los nombres / direcciones que se borraron en Presupuestos (no vuelven a entrar desde Trabajo).
  Set<String> _borradosP(String tipo) {
    final out = <String>{};
    for (final e in editor.borrados.entries) {
      if (!e.key.startsWith('$tipo:')) continue;
      final v = e.value['v'];
      if (v is! Map) continue;
      out.add(tipo == 'c' ? normalFrec(_s(v['nombre'])) : claveLugar(_s(v['calle']), _s(v['altura'])));
    }
    return out;
  }

  // ── arranque: unir las dos ──
  void iniciar() {
    if (_iniciado) return;
    _iniciado = true;
    registro.unirRepetidos();
    editor.unirRepetidos();
    _unir();
    _impT = registro.importaciones;
    _impP = editor.importaciones;
    registro.addListener(_cambioT);
    editor.addListener(_cambioP);
  }

  /// Une las dos (al arrancar y después de importar): lo que falta en una se agrega en la otra y
  /// lo que está en las dos se completa. Nunca borra.
  void _unir() {
    _aplicando = true;
    try {
      final borradosC = _borradosP('c'), borradosL = _borradosP('l');
      final cT = {for (final c in _contactosT()) c.clave: c}, cP = {for (final c in _contactosP()) c.clave: c};
      final lT = {for (final l in _lugaresT()) l.clave: l}, lP = {for (final l in _lugaresP()) l.clave: l};
      // lugares primero (las direcciones de los contactos los usan)
      for (final k in {...lT.keys, ...lP.keys}) {
        final a = lT[k], b = lP[k];
        if (a != null && b == null) {
          if (!borradosL.contains(k)) _ponerLugarP(a);
        } else if (b != null && a == null) {
          _ponerLugarT(b);
        } else if (a != null && b != null) {
          final m = _L(a.calle, a.altura, a.link.isNotEmpty ? a.link : b.link, a.notas.isNotEmpty ? a.notas : b.notas);
          if (m.firma != a.firma) _ponerLugarT(m);
          if (m.firma != _L(b.calle, b.altura, b.link, b.notas).firma) _ponerLugarP(m);
        }
      }
      for (final k in {...cT.keys, ...cP.keys}) {
        final a = cT[k], b = cP[k];
        if (a != null && b == null) {
          if (!borradosC.contains(k)) _ponerContactoP(a);
        } else if (b != null && a == null) {
          _ponerContactoT(b);
        } else if (a != null && b != null) {
          final dirs = [...a.dirs];
          for (final d in b.dirs) {
            final i = dirs.indexWhere((x) => claveLugar(x.$1, x.$2) == claveLugar(d.$1, d.$2));
            if (i < 0) {
              dirs.add(d);
            } else if (dirs[i].$3.isEmpty && d.$3.isNotEmpty) {
              dirs[i] = (dirs[i].$1, dirs[i].$2, d.$3); // (el detalle que tenga uno de los dos)
            }
          }
          final m = _C(a.nombre, a.telefono.isNotEmpty ? a.telefono : b.telefono, a.notas.isNotEmpty ? a.notas : b.notas, dirs.take(maxDirecciones).toList(), a.apellido.isNotEmpty ? a.apellido : b.apellido);
          if (m.firma != a.firma) _ponerContactoT(m);
          if (m.firma != b.firma) _ponerContactoP(m);
        }
      }
    } finally {
      _aplicando = false;
    }
    _tomarFirmas();
  }

  void dispose() {
    if (!_iniciado) return;
    registro.removeListener(_cambioT);
    editor.removeListener(_cambioP);
  }

  void _cambioT() {
    if (_aplicando) return;
    if (registro.importaciones != _impT) {
      _impT = registro.importaciones;
      _unir();
      return;
    }
    final crudo = _crudoDeT();
    if (crudo == _crudoT) return;
    final cs = _contactosT(), ls = _lugaresT();
    _pasar(antesC: _fcT, ahoraC: cs, antesL: _flT, ahoraL: ls, aP: true);
    _tomarFirmas();
  }

  void _cambioP() {
    if (_aplicando) return;
    if (editor.importaciones != _impP) {
      _impP = editor.importaciones;
      _unir();
      return;
    }
    final crudo = _crudoDeP();
    if (crudo == _crudoP) return;
    final cs = _contactosP(), ls = _lugaresP();
    _pasar(antesC: _fcP, ahoraC: cs, antesL: _flP, ahoraL: ls, aP: false);
    _tomarFirmas();
  }

  /// Pasa la diferencia de un lado al otro ([aP]: de Trabajo a Presupuestos).
  // PROTECCIÓN (dic 2026, después de que un error al importar borró de golpe todos los contactos y
  // lugares): a mano se borra DE A UNO. Si de un solo cambio desaparecen 3 o más contactos o lugares
  // de una sección (un respaldo mal importado, un archivo que se recargó, una sincronización rara),
  // ese borrado NO se pasa a las otras secciones: al contrario, se devuelven a la sección que los
  // perdió, copiados de la que todavía los tiene. Así nunca se pierden en todas a la vez.
  void _pasar({required Map<String, String> antesC, required List<_C> ahoraC, required Map<String, String> antesL, required List<_L> ahoraL, required bool aP}) {
    _aplicando = true;
    try {
      final idos0 = [for (final k in antesL.keys) if (!ahoraL.any((l) => l.clave == k)) k].length + [for (final k in antesC.keys) if (!ahoraC.any((c) => c.clave == k)) k].length;
      final masivo = idos0 >= borradoMasivo;
      // (lo que todavía tiene la otra sección, para devolverlo)
      final otrosL = masivo ? {for (final l in (aP ? _lugaresP() : _lugaresT())) l.clave: l} : const <String, _L>{};
      final otrosC = masivo ? {for (final c in (aP ? _contactosP() : _contactosT())) c.clave: c} : const <String, _C>{};
      // lugares
      final mL = {for (final l in ahoraL) l.clave: l};
      final nuevosL = [for (final l in ahoraL) if (antesL[l.clave] != l.firma) l];
      final idosL = [for (final k in antesL.keys) if (!mL.containsKey(k)) k];
      final soloNuevosL = nuevosL.where((l) => !antesL.containsKey(l.clave)).toList();
      if (idosL.length == 1 && soloNuevosL.length == 1) {
        // cambio de calle o altura de un lugar
        aP ? _ponerLugarP(soloNuevosL.single, claveVieja: idosL.single) : _ponerLugarT(soloNuevosL.single, claveVieja: idosL.single);
        nuevosL.remove(soloNuevosL.single);
        idosL.clear();
      }
      for (final l in nuevosL) {
        aP ? _ponerLugarP(l) : _ponerLugarT(l);
      }
      for (final k in idosL) {
        if (masivo) {
          final l = otrosL[k];
          if (l != null) aP ? _ponerLugarT(l) : _ponerLugarP(l);
        } else {
          aP ? _sacarLugarP(k) : _sacarLugarT(k);
        }
      }
      // contactos
      final mC = {for (final c in ahoraC) c.clave: c};
      final nuevosC = [for (final c in ahoraC) if (antesC[c.clave] != c.firma) c];
      final idosC = [for (final k in antesC.keys) if (!mC.containsKey(k)) k];
      final soloNuevosC = nuevosC.where((c) => !antesC.containsKey(c.clave)).toList();
      if (idosC.length == 1 && soloNuevosC.length == 1) {
        // cambio de nombre
        aP ? _ponerContactoP(soloNuevosC.single, claveVieja: idosC.single) : _ponerContactoT(soloNuevosC.single, claveVieja: idosC.single);
        nuevosC.remove(soloNuevosC.single);
        idosC.clear();
      }
      for (final c in nuevosC) {
        aP ? _ponerContactoP(c) : _ponerContactoT(c);
      }
      for (final k in idosC) {
        if (masivo) {
          final c = otrosC[k];
          if (c != null) aP ? _ponerContactoT(c) : _ponerContactoP(c);
        } else {
          aP ? _sacarContactoP(k) : _sacarContactoT(k);
        }
      }
    } finally {
      _aplicando = false;
    }
  }

  // ── escribir en Trabajo ──
  void _ponerContactoT(_C c, {String? claveVieja}) {
    final buscar = claveVieja ?? c.clave;
    final i = registro.contactos.indexWhere((x) => normalFrec(_s(x['name'])) == buscar);
    if (i >= 0) {
      final x = registro.contactos[i];
      final actual = _C(_s(x['name']), _s(x['phone']), _textoT(x['description']), [for (final d in registro.direccionesContacto(x)) (_s(d['street']), _s(d['altura']), _s(d['label']))], _s(x['apellido']));
      if (actual.firma == c.firma) return;
    }
    // (si el texto de la nota no cambió, se deja la de Trabajo con su formato)
    final nota = i >= 0 && _textoT(registro.contactos[i]['description']) == c.notas ? _s(registro.contactos[i]['description']) : _htmlT(c.notas);
    registro.guardarContacto(i, nombre: c.nombre, telefono: c.telefono, descripcion: nota, direcciones: [for (final d in c.dirs) {'street': d.$1, 'altura': d.$2, if (d.$3.isNotEmpty) 'label': d.$3}], apellido: c.apellido);
  }

  void _sacarContactoT(String clave) {
    final i = registro.contactos.indexWhere((x) => normalFrec(_s(x['name'])) == clave);
    if (i >= 0) registro.borrarContacto(i);
  }

  void _ponerLugarT(_L l, {String? claveVieja}) {
    final buscar = claveVieja ?? l.clave;
    final i = registro.lugares.indexWhere((x) => claveLugar(nombreLugar(x), _s(x['altura'])) == buscar);
    final base = i >= 0 ? Map<String, dynamic>.from(registro.lugares[i]) : <String, dynamic>{'profiles': <String>[]};
    if (i >= 0 && _L(nombreLugar(base).trim(), _s(base['altura']), _s(base['link']), _textoT(base['description'])).firma == l.firma) return;
    if (nombreLugar(base).trim() != l.calle) {
      base['name'] = l.calle;
      base['name2'] = '';
    }
    base
      ..['altura'] = l.altura
      ..['link'] = l.link
      ..['description'] = _textoT(base['description']) == l.notas ? (base['description'] ?? '') : _htmlT(l.notas);
    registro.guardarLugar(i, base);
  }

  void _sacarLugarT(String clave) {
    final i = registro.lugares.indexWhere((x) => claveLugar(nombreLugar(x), _s(x['altura'])) == clave);
    if (i >= 0) registro.borrarLugar(i);
  }

  // ── escribir en Presupuestos ──
  void _ponerContactoP(_C c, {String? claveVieja}) {
    final buscar = claveVieja ?? c.clave;
    final x = editor.contactos.where((y) => normalFrec(y.nombre) == buscar).firstOrNull;
    if (x != null) {
      // (un apellido vacío del otro lado no borra el de acá)
      final ap = c.apellido.isNotEmpty ? c.apellido : x.apellido.trim();
      final actual = _C(x.nombre.trim(), x.telefono.trim(), _textoP(x.notas), [for (final d in x.direcciones) (d.calle.trim(), d.altura.trim(), d.detalle.trim())], x.apellido.trim());
      if (actual.firma == _C(c.nombre, c.telefono, c.notas, c.dirs, ap).firma) return;
      // se conserva el piso/depto de las direcciones que siguen
      final deptos = {for (final d in x.direcciones) d.clave: d.depto};
      x
        ..nombre = c.nombre
        ..apellido = ap
        ..telefono = c.telefono
        ..notas = c.notas;
      x.direcciones
        ..clear()
        ..addAll([for (final d in c.dirs) Direccion(calle: d.$1, altura: d.$2, depto: deptos[claveLugar(d.$1, d.$2)] ?? '', detalle: d.$3)]);
      editor.guardarContacto(x);
    } else {
      editor.guardarContacto(Contacto(id: _idLibre('c', 'contacto|${c.clave}', editor.contactos.map((x) => x.id)), nombre: c.nombre, apellido: c.apellido, telefono: c.telefono, notas: c.notas, direcciones: [for (final d in c.dirs) Direccion(calle: d.$1, altura: d.$2, detalle: d.$3)]));
    }
  }

  void _sacarContactoP(String clave) {
    final x = editor.contactos.where((y) => normalFrec(y.nombre) == clave).firstOrNull;
    if (x != null) editor.eliminarContacto(x);
  }

  void _ponerLugarP(_L l, {String? claveVieja}) {
    final buscar = claveVieja ?? l.clave;
    final x = editor.lugares.where((y) => y.clave == buscar).firstOrNull;
    if (x != null) {
      if (_L(x.calle.trim(), x.altura.trim(), x.link.trim(), _textoP(x.notas)).firma == l.firma) return;
      final vieja = x.clave;
      x
        ..calle = l.calle
        ..altura = l.altura
        ..link = l.link
        ..notas = l.notas;
      editor.guardarLugar(x, claveVieja: vieja);
    } else {
      editor.guardarLugar(Lugar(id: _idLibre('l', l.clave, editor.lugares.map((x) => x.id)), calle: l.calle, altura: l.altura, link: l.link, notas: l.notas));
    }
  }

  void _sacarLugarP(String clave) {
    final x = editor.lugares.where((y) => y.clave == clave).firstOrNull;
    if (x != null) editor.eliminarLugar(x);
  }
}

/// Id ESTABLE para lo que se crea en Presupuestos desde Trabajo: la PC y el celular le dan el
/// mismo al mismo contacto / lugar, y al sincronizar quedan como uno (null si ya está usado).
String? _idLibre(String prefijo, String texto, Iterable<String> usados) {
  final id = idEstable(prefijo, texto);
  return usados.contains(id) ? null : id;
}

/// Para las pruebas: cuántos contactos y lugares hay en cada lado.
@visibleForTesting
({int cT, int cP, int lT, int lP}) contarFrecuentes(Registro r, Editor e) => (cT: r.contactos.length, cP: e.contactos.length, lT: r.lugares.length, lP: e.lugares.length);
