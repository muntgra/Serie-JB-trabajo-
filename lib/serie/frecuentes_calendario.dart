// =====================================================================================
//  CONTACTOS Y LUGARES COMPARTIDOS CON EL CALENDARIO (Presupuestos ↔ Calendario JB)
// =====================================================================================
//  El Calendario tiene contactos y lugares con el MISMO formato que Presupuestos (nombre,
//  teléfono, email, CUIT, con quién tratás, notas y direcciones con piso/depto y detalle; lugar:
//  calle, altura, link de Maps y notas). Esto los mantiene IGUALES entre los dos, con la misma
//  manera probada que lib/serie/frecuentes_serie.dart usa entre Trabajo y Presupuestos.
//
//  Así quedan las TRES secciones juntas en cadena: Trabajo ↔ Presupuestos ↔ Calendario. Lo que
//  se agrega, corrige o borra en el Calendario pasa a Presupuestos, y de ahí (frecuentes_serie)
//  a Trabajo, y al revés. UN solo contacto por nombre y UN solo lugar por dirección en todas.
//
//  CÓMO FUNCIONA (igual que frecuentes_serie.dart):
//    · al arrancar y después de IMPORTAR un respaldo se UNEN: lo que falta en uno se agrega en el
//      otro y lo vacío se completa (nunca se borra ni se pisa algo lleno). Lo borrado a mano en el
//      Calendario no vuelve a entrar desde Presupuestos (y al revés).
//    · después se pasa SOLO la diferencia: nuevo / cambiado → igual del otro lado; borrado → se
//      borra; uno que se va y uno que aparece a la vez → cambio de nombre (o de dirección).
//    · se escribe con las funciones de cada sección (guardan, marcan para sincronizar y avisan).
// =====================================================================================

import 'dart:convert';

import '../calendario/datos/agenda.dart' as ca;
import '../calendario/datos/modelo.dart' as cm;
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/frecuentes.dart' as pf;
import 'frecuentes_serie.dart' show borradoMasivo;

String _s(Object? v) => (v ?? '').toString().trim();

/// Contacto en la forma común (todo lo que tienen los dos).
class _C {
  _C(this.nombre, this.telefono, this.email, this.cuit, this.contacto, this.notas, this.dirs, [this.apellido = '']);
  final String nombre, telefono, email, cuit, contacto, notas;
  /// (dic 2026) el apellido viaja; uno vacío nunca borra el del otro lado.
  final String apellido;
  /// (calle, altura, depto, detalle)
  final List<(String, String, String, String)> dirs;
  String get clave => pf.normalFrec(nombre);
  String get firma => jsonEncode([nombre, telefono, email, cuit, contacto, notas, [for (final d in dirs) '${d.$1}|${d.$2}|${d.$3}|${d.$4}'], apellido]);
}

class _L {
  _L(this.calle, this.altura, this.link, this.notas);
  final String calle, altura, link, notas;
  String get clave => pf.claveLugar(calle, altura);
  String get firma => jsonEncode([calle, altura, link, notas]);
}

class FrecuentesCalendario {
  FrecuentesCalendario({required this.editor, required this.agenda});
  final Editor editor;
  final ca.Agenda agenda;

  bool _aplicando = false, _iniciado = false;
  int _impP = 0, _impC = 0;
  String _crudoP = '', _crudoC = '';
  Map<String, String> _fcP = {}, _flP = {}, _fcC = {}, _flC = {};

  // ── lectura ──
  List<_C> _contactosP() => [
        for (final c in editor.contactos)
          if (c.nombre.trim().isNotEmpty) _C(c.nombre.trim(), c.telefono.trim(), c.email.trim(), c.cuit.trim(), c.contacto.trim(), c.notas.trim(), [for (final d in c.direcciones) (d.calle.trim(), d.altura.trim(), d.depto.trim(), d.detalle.trim())], c.apellido.trim()),
      ];
  List<_L> _lugaresP() => [for (final l in editor.lugares) _L(l.calle.trim(), l.altura.trim(), l.link.trim(), l.notas.trim())];
  List<_C> _contactosC() => [
        for (final c in agenda.contactos)
          if (c.nombre.trim().isNotEmpty) _C(c.nombre.trim(), c.telefono.trim(), c.email.trim(), c.cuit.trim(), c.contacto.trim(), c.notas.trim(), [for (final d in c.direcciones) (d.calle.trim(), d.altura.trim(), d.depto.trim(), d.detalle.trim())], c.apellido.trim()),
      ];
  List<_L> _lugaresC() => [for (final l in agenda.lugares) _L(l.calle.trim(), l.altura.trim(), l.link.trim(), l.notas.trim())];

  Map<String, String> _firmasC(List<_C> l) => {for (final c in l) c.clave: c.firma};
  Map<String, String> _firmasL(List<_L> l) => {for (final x in l) x.clave: x.firma};
  String _crudoDeP() => jsonEncode([[for (final c in editor.contactos) c.toJson()], [for (final l in editor.lugares) l.toJson()]]);
  String _crudoDeC() => jsonEncode([[for (final c in agenda.contactos) c.toJson()], [for (final l in agenda.lugares) l.toJson()]]);

  void _tomarFirmas() {
    _crudoP = _crudoDeP();
    _crudoC = _crudoDeC();
    _fcP = _firmasC(_contactosP());
    _flP = _firmasL(_lugaresP());
    _fcC = _firmasC(_contactosC());
    _flC = _firmasL(_lugaresC());
  }

  /// Lo borrado a mano en un lado (no vuelve a entrar desde el otro al unir).
  Set<String> _borrados(Map<String, Map<String, dynamic>> borrados, String tipo) {
    final out = <String>{};
    for (final e in borrados.entries) {
      if (!e.key.startsWith('$tipo:')) continue;
      final v = e.value['v'];
      if (v is! Map) continue;
      out.add(tipo == 'c' ? pf.normalFrec(_s(v['nombre'])) : pf.claveLugar(_s(v['calle']), _s(v['altura'])));
    }
    return out;
  }

  void iniciar() {
    if (_iniciado) return;
    _iniciado = true;
    _unir();
    _impP = editor.importaciones;
    _impC = agenda.importaciones;
    editor.addListener(_cambioP);
    agenda.addListener(_cambioC);
  }

  void dispose() {
    if (!_iniciado) return;
    editor.removeListener(_cambioP);
    agenda.removeListener(_cambioC);
  }

  /// Une los dos: lo que falta se agrega, lo que está en los dos se completa. Nunca borra.
  void _unir() {
    _aplicando = true;
    try {
      final bPc = _borrados(editor.borrados, 'c'), bPl = _borrados(editor.borrados, 'l');
      final bCc = _borrados(agenda.borrados, 'c'), bCl = _borrados(agenda.borrados, 'l');
      final lP = {for (final l in _lugaresP()) l.clave: l}, lC = {for (final l in _lugaresC()) l.clave: l};
      for (final k in {...lP.keys, ...lC.keys}) {
        final a = lP[k], b = lC[k];
        if (a != null && b == null) {
          if (!bCl.contains(k)) _ponerLugarC(a);
        } else if (b != null && a == null) {
          if (!bPl.contains(k)) _ponerLugarP(b);
        } else if (a != null && b != null) {
          final m = _L(a.calle, a.altura, a.link.isNotEmpty ? a.link : b.link, a.notas.isNotEmpty ? a.notas : b.notas);
          if (m.firma != a.firma) _ponerLugarP(m);
          if (m.firma != b.firma) _ponerLugarC(m);
        }
      }
      final cP = {for (final c in _contactosP()) c.clave: c}, cC = {for (final c in _contactosC()) c.clave: c};
      for (final k in {...cP.keys, ...cC.keys}) {
        final a = cP[k], b = cC[k];
        if (a != null && b == null) {
          if (!bCc.contains(k)) _ponerContactoC(a);
        } else if (b != null && a == null) {
          if (!bPc.contains(k)) _ponerContactoP(b);
        } else if (a != null && b != null) {
          final dirs = [...a.dirs];
          for (final d in b.dirs) {
            final i = dirs.indexWhere((x) => pf.claveLugar(x.$1, x.$2) == pf.claveLugar(d.$1, d.$2));
            if (i < 0) {
              dirs.add(d);
            } else {
              final x = dirs[i];
              dirs[i] = (x.$1, x.$2, x.$3.isEmpty ? d.$3 : x.$3, x.$4.isEmpty ? d.$4 : x.$4);
            }
          }
          String o(String x, String y) => x.isNotEmpty ? x : y;
          final m = _C(a.nombre, o(a.telefono, b.telefono), o(a.email, b.email), o(a.cuit, b.cuit), o(a.contacto, b.contacto), o(a.notas, b.notas), dirs.take(pf.maxDirecciones).toList(), o(a.apellido, b.apellido));
          if (m.firma != a.firma) _ponerContactoP(m);
          if (m.firma != b.firma) _ponerContactoC(m);
        }
      }
    } finally {
      _aplicando = false;
    }
    _tomarFirmas();
  }

  void _cambioP() {
    if (_aplicando) return;
    if (editor.importaciones != _impP) {
      _impP = editor.importaciones;
      _unir();
      return;
    }
    if (_crudoDeP() == _crudoP) return;
    _pasar(antesC: _fcP, ahoraC: _contactosP(), antesL: _flP, ahoraL: _lugaresP(), aC: true);
    _tomarFirmas();
  }

  void _cambioC() {
    if (_aplicando) return;
    if (agenda.importaciones != _impC) {
      _impC = agenda.importaciones;
      _unir();
      return;
    }
    if (_crudoDeC() == _crudoC) return;
    _pasar(antesC: _fcC, ahoraC: _contactosC(), antesL: _flC, ahoraL: _lugaresC(), aC: false);
    _tomarFirmas();
  }

  /// Pasa la diferencia de un lado al otro ([aC]: de Presupuestos al Calendario).
  // PROTECCIÓN (dic 2026, después de que un error al importar borró de golpe todos los contactos y
  // lugares): a mano se borra DE A UNO. Si de un solo cambio desaparecen 3 o más contactos o lugares
  // de una sección (un respaldo mal importado, un archivo que se recargó, una sincronización rara),
  // ese borrado NO se pasa a las otras secciones: al contrario, se devuelven a la sección que los
  // perdió, copiados de la que todavía los tiene. Así nunca se pierden en todas a la vez.
  void _pasar({required Map<String, String> antesC, required List<_C> ahoraC, required Map<String, String> antesL, required List<_L> ahoraL, required bool aC}) {
    _aplicando = true;
    try {
      final idos0 = [for (final k in antesL.keys) if (!ahoraL.any((l) => l.clave == k)) k].length + [for (final k in antesC.keys) if (!ahoraC.any((c) => c.clave == k)) k].length;
      final masivo = idos0 >= borradoMasivo;
      // (lo que todavía tiene la otra sección, para devolverlo)
      final otrosL = masivo ? {for (final l in (aC ? _lugaresC() : _lugaresP())) l.clave: l} : const <String, _L>{};
      final otrosC = masivo ? {for (final c in (aC ? _contactosC() : _contactosP())) c.clave: c} : const <String, _C>{};
      final mL = {for (final l in ahoraL) l.clave: l};
      final nuevosL = [for (final l in ahoraL) if (antesL[l.clave] != l.firma) l];
      final idosL = [for (final k in antesL.keys) if (!mL.containsKey(k)) k];
      final soloNuevosL = nuevosL.where((l) => !antesL.containsKey(l.clave)).toList();
      if (idosL.length == 1 && soloNuevosL.length == 1) {
        aC ? _ponerLugarC(soloNuevosL.single, claveVieja: idosL.single) : _ponerLugarP(soloNuevosL.single, claveVieja: idosL.single);
        nuevosL.remove(soloNuevosL.single);
        idosL.clear();
      }
      for (final l in nuevosL) {
        aC ? _ponerLugarC(l) : _ponerLugarP(l);
      }
      for (final k in idosL) {
        if (masivo) {
          final l = otrosL[k];
          if (l != null) aC ? _ponerLugarP(l) : _ponerLugarC(l);
        } else {
          aC ? _sacarLugarC(k) : _sacarLugarP(k);
        }
      }
      final mC = {for (final c in ahoraC) c.clave: c};
      final nuevosC = [for (final c in ahoraC) if (antesC[c.clave] != c.firma) c];
      final idosC = [for (final k in antesC.keys) if (!mC.containsKey(k)) k];
      final soloNuevosC = nuevosC.where((c) => !antesC.containsKey(c.clave)).toList();
      if (idosC.length == 1 && soloNuevosC.length == 1) {
        aC ? _ponerContactoC(soloNuevosC.single, claveVieja: idosC.single) : _ponerContactoP(soloNuevosC.single, claveVieja: idosC.single);
        nuevosC.remove(soloNuevosC.single);
        idosC.clear();
      }
      for (final c in nuevosC) {
        aC ? _ponerContactoC(c) : _ponerContactoP(c);
      }
      for (final k in idosC) {
        if (masivo) {
          final c = otrosC[k];
          if (c != null) aC ? _ponerContactoP(c) : _ponerContactoC(c);
        } else {
          aC ? _sacarContactoC(k) : _sacarContactoP(k);
        }
      }
    } finally {
      _aplicando = false;
    }
  }

  // ── escribir en Presupuestos ──
  void _ponerContactoP(_C c, {String? claveVieja}) {
    final buscar = claveVieja ?? c.clave;
    final x = editor.contactos.where((y) => pf.normalFrec(y.nombre) == buscar).firstOrNull;
    final dirs = [for (final d in c.dirs) pf.Direccion(calle: d.$1, altura: d.$2, depto: d.$3, detalle: d.$4)];
    if (x != null) {
      final ap = c.apellido.isNotEmpty ? c.apellido : x.apellido.trim();
      if (_contactosP().where((y) => y.clave == pf.normalFrec(x.nombre)).firstOrNull?.firma == _C(c.nombre, c.telefono, c.email, c.cuit, c.contacto, c.notas, c.dirs, ap).firma) return;
      x
        ..nombre = c.nombre
        ..apellido = ap
        ..telefono = c.telefono
        ..email = c.email
        ..cuit = c.cuit
        ..contacto = c.contacto
        ..notas = c.notas;
      x.direcciones
        ..clear()
        ..addAll(dirs);
      editor.guardarContacto(x);
    } else {
      final id = pf.idEstable('c', 'contacto|${c.clave}');
      editor.guardarContacto(pf.Contacto(id: editor.contactos.any((y) => y.id == id) ? null : id, nombre: c.nombre, apellido: c.apellido, telefono: c.telefono, email: c.email, cuit: c.cuit, contacto: c.contacto, notas: c.notas, direcciones: dirs));
    }
  }

  void _sacarContactoP(String clave) {
    final x = editor.contactos.where((y) => pf.normalFrec(y.nombre) == clave).firstOrNull;
    if (x != null) editor.eliminarContacto(x);
  }

  void _ponerLugarP(_L l, {String? claveVieja}) {
    final buscar = claveVieja ?? l.clave;
    final x = editor.lugares.where((y) => y.clave == buscar).firstOrNull;
    if (x != null) {
      if (_L(x.calle.trim(), x.altura.trim(), x.link.trim(), x.notas.trim()).firma == l.firma) return;
      final vieja = x.clave;
      x
        ..calle = l.calle
        ..altura = l.altura
        ..link = l.link
        ..notas = l.notas;
      editor.guardarLugar(x, claveVieja: vieja);
    } else {
      final id = pf.idEstable('l', l.clave);
      editor.guardarLugar(pf.Lugar(id: editor.lugares.any((y) => y.id == id) ? null : id, calle: l.calle, altura: l.altura, link: l.link, notas: l.notas));
    }
  }

  void _sacarLugarP(String clave) {
    final x = editor.lugares.where((y) => y.clave == clave).firstOrNull;
    if (x != null) editor.eliminarLugar(x);
  }

  // ── escribir en el Calendario ──
  void _ponerContactoC(_C c, {String? claveVieja}) {
    final buscar = claveVieja ?? c.clave;
    final x = agenda.contactos.where((y) => pf.normalFrec(y.nombre) == buscar).firstOrNull;
    final dirs = [for (final d in c.dirs) cm.Direccion(calle: d.$1, altura: d.$2, depto: d.$3, detalle: d.$4)];
    if (x != null) {
      final ap = c.apellido.isNotEmpty ? c.apellido : x.apellido.trim();
      if (_contactosC().where((y) => y.clave == pf.normalFrec(x.nombre)).firstOrNull?.firma == _C(c.nombre, c.telefono, c.email, c.cuit, c.contacto, c.notas, c.dirs, ap).firma) return;
      x
        ..nombre = c.nombre
        ..apellido = ap
        ..telefono = c.telefono
        ..email = c.email
        ..cuit = c.cuit
        ..contacto = c.contacto
        ..notas = c.notas;
      x.direcciones
        ..clear()
        ..addAll(dirs);
      agenda.guardarContacto(x);
    } else {
      // (el MISMO id estable que en Presupuestos: en la PC y en el celular es uno solo)
      final id = pf.idEstable('c', 'contacto|${c.clave}');
      agenda.guardarContacto(cm.Contacto(id: agenda.contactos.any((y) => y.id == id) ? null : id, nombre: c.nombre, apellido: c.apellido, telefono: c.telefono, email: c.email, cuit: c.cuit, contacto: c.contacto, notas: c.notas, direcciones: dirs));
    }
  }

  void _sacarContactoC(String clave) {
    final x = agenda.contactos.where((y) => pf.normalFrec(y.nombre) == clave).firstOrNull;
    if (x != null) agenda.eliminarContacto(x);
  }

  void _ponerLugarC(_L l, {String? claveVieja}) {
    final buscar = claveVieja ?? l.clave;
    final x = agenda.lugares.where((y) => pf.claveLugar(y.calle, y.altura) == buscar).firstOrNull;
    if (x != null) {
      if (_L(x.calle.trim(), x.altura.trim(), x.link.trim(), x.notas.trim()).firma == l.firma) return;
      final vieja = x.clave;
      x
        ..calle = l.calle
        ..altura = l.altura
        ..link = l.link
        ..notas = l.notas;
      agenda.guardarLugar(x, claveVieja: vieja);
    } else {
      final id = pf.idEstable('l', l.clave);
      agenda.guardarLugar(cm.Lugar(id: agenda.lugares.any((y) => y.id == id) ? null : id, calle: l.calle, altura: l.altura, link: l.link, notas: l.notas));
    }
  }

  void _sacarLugarC(String clave) {
    final x = agenda.lugares.where((y) => pf.claveLugar(y.calle, y.altura) == clave).firstOrNull;
    if (x != null) agenda.eliminarLugar(x);
  }
}
