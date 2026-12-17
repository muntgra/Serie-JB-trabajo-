// PRUEBAS: UN SOLO CONTACTO POR NOMBRE Y UN SOLO LUGAR POR DIRECCIÓN, en las tres secciones,
// también después de importar los respaldos de las apps sueltas y de sincronizar la PC con el
// celular (dic 2026: Javier encontró contactos y lugares repetidos). Datos INVENTADOS.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart';

/// Un respaldo de Registro de Trabajo (la app suelta), con 3 contactos y 3 lugares.
Map<String, dynamic> _jsonTrabajo() => {
      'type': 'boccanera_backup_v2',
      'jobs': [
        {
          'id': 'j1',
          'date': '2026-11-02',
          'destinations': [
            {'contact': 'Admin. Inventado', 'place': 'Calle Ficticia 10'},
          ],
        },
      ],
      'locations': [
        {'name': 'Calle Ficticia', 'altura': '10', 'link': 'https://maps.app.goo.gl/ficticia', 'description': '', 'profiles': ['Tío José']},
        {'name': 'Avenida Imaginaria', 'altura': '20', 'link': '', 'description': '', 'profiles': []},
        {'name': 'Pasaje Falso', 'altura': '30', 'link': '', 'description': '', 'profiles': []},
      ],
      'contacts': [
        {'name': 'Admin. Inventado', 'phone': '11 0000-0001', 'description': '', 'addresses': [{'street': 'Calle Ficticia', 'altura': '10'}]},
        {'name': 'Encargado de Prueba', 'phone': '11 0000-0002', 'description': '', 'addresses': [{'street': 'Avenida Imaginaria', 'altura': '20'}]},
        {'name': 'Vecino Ejemplo', 'phone': '', 'description': '', 'addresses': []},
      ],
    };

/// Un respaldo de Presupuestos (la app suelta): un contacto que también está en Trabajo, otro que
/// no, y un lugar compartido.
Map<String, dynamic> _jsonPresupuestos() => {
      'type': formatoBase,
      'presupuestos': [],
      'contactos': [
        {'id': 'pres01', 'nombre': 'Encargado de Prueba', 'telefono': '11 0000-0002', 'direcciones': [{'calle': 'Avenida Imaginaria', 'altura': '20', 'depto': '3B'}]},
        {'id': 'pres02', 'nombre': 'Clienta Solo Presupuestos', 'telefono': '11 0000-0003', 'direcciones': [{'calle': 'Pasaje Falso', 'altura': '30'}]},
      ],
      'lugares': [
        {'id': 'lug01', 'calle': 'Avenida Imaginaria', 'altura': '20', 'link': 'https://maps.app.goo.gl/imaginaria', 'notas': ''},
      ],
    };

/// Ni un nombre ni una dirección repetidos, y las dos secciones con lo mismo.
void _sinRepetidos(Registro r, Editor e) {
  final nT = [for (final c in r.contactos) normalFrec('${c['name']}')];
  final nP = [for (final c in e.contactos) normalFrec(c.nombre)];
  expect(nT.toSet().length, nT.length, reason: 'contactos repetidos en Trabajo: $nT');
  expect(nP.toSet().length, nP.length, reason: 'contactos repetidos en Presupuestos: $nP');
  expect(nT.toSet(), nP.toSet(), reason: 'los mismos contactos en las dos');
  final lP = [for (final l in e.lugares) l.clave];
  expect(lP.toSet().length, lP.length, reason: 'lugares repetidos en Presupuestos: $lP');
  expect(r.lugares.length, e.lugares.length, reason: 'los mismos lugares en las dos');
}

void main() {
  test('importar los respaldos de las apps sueltas (sumar y reemplazar, en cualquier orden) no repite nada ni borra de la otra sección', () {
    for (final reemplazar in [false, true]) {
      final r = Registro(), e = Editor();
      final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
      addTearDown(f.dispose);
      // 1) Trabajo, 2) Presupuestos, 3) Trabajo otra vez, 4) Presupuestos otra vez
      r.aplicarRespaldo(parsearRespaldo(_jsonTrabajo()), reemplazar ? 'replace' : 'merge');
      e.importarBase(leerBase(_jsonPresupuestos())!, reemplazar: reemplazar);
      r.aplicarRespaldo(parsearRespaldo(_jsonTrabajo()), reemplazar ? 'replace' : 'merge');
      e.importarBase(leerBase(_jsonPresupuestos())!, reemplazar: reemplazar);
      _sinRepetidos(r, e);
      // nada se perdió: los de Trabajo y el que solo estaba en Presupuestos, en las dos
      expect(r.contactos.map((c) => c['name']).toSet(), {'Admin. Inventado', 'Encargado de Prueba', 'Vecino Ejemplo', 'Clienta Solo Presupuestos'}, reason: 'reemplazar: $reemplazar');
      expect(e.contactos, hasLength(4));
      expect(e.lugarDe('avenida imaginaria', '20')?.link, isNotEmpty);
      expect(e.contactos.firstWhere((c) => c.nombre == 'Encargado de Prueba').direcciones.single.depto, '3B');
    }
  });

  test('la PC y el celular crean el mismo contacto desde Trabajo con el MISMO id (al sincronizar es uno)', () {
    final pc = Editor(), cel = Editor();
    final rPc = Registro()..cargar(_jsonTrabajo()), rCel = Registro()..cargar(_jsonTrabajo());
    final f1 = FrecuentesSerie(registro: rPc, editor: pc)..iniciar();
    final f2 = FrecuentesSerie(registro: rCel, editor: cel)..iniciar();
    addTearDown(f1.dispose);
    addTearDown(f2.dispose);
    expect(pc.contactos.map((c) => c.id).toSet(), cel.contactos.map((c) => c.id).toSet());
    expect(pc.lugares.map((l) => l.id).toSet(), cel.lugares.map((l) => l.id).toSet());
    // y un contacto agregado después en Trabajo, también
    rPc.guardarContacto(-1, nombre: 'Nuevo Inventado', telefono: '', descripcion: '', direcciones: const []);
    rCel.guardarContacto(-1, nombre: 'nuevo inventado', telefono: '', descripcion: '', direcciones: const []);
    expect(pc.contactos.firstWhere((c) => normalFrec(c.nombre) == 'nuevo inventado').id, cel.contactos.firstWhere((c) => normalFrec(c.nombre) == 'nuevo inventado').id);
  });

  test('copias repetidas que llegan por la sincronización (de antes) quedan en una, sin perder datos', () {
    final e = Editor();
    final est = {
      'items': {
        'c:aaaa01': {'m': 1000, 'v': {'nombre': 'Cliente Repetido', 'telefono': '11 0000-0001', 'notas': 'Timbre 2', 'direcciones': [{'calle': 'Calle Ficticia', 'altura': '10'}]}},
        'c:bbbb02': {'m': 2000, 'v': {'nombre': 'cliente repetido', 'telefono': '11 0000-0009', 'email': 'rep@ejemplo.com', 'direcciones': [{'calle': 'Calle Ficticia', 'altura': '10', 'detalle': 'Oficina'}, {'calle': 'Pasaje Falso', 'altura': '30'}]}},
        'l:cccc01': {'m': 1000, 'v': {'calle': 'Calle Ficticia', 'altura': '10', 'link': ''}},
        'l:dddd02': {'m': 2000, 'v': {'calle': 'calle ficticia', 'altura': '10', 'link': 'https://maps.app.goo.gl/ficticia'}},
      },
      'borrados': {},
      'historial': [],
    };
    e.aplicarEstadoSincro(jsonDecode(jsonEncode(est)) as Map<String, dynamic>);
    expect(e.contactos, hasLength(1));
    final c = e.contactos.single;
    expect(c.id, 'aaaa01', reason: 'queda el de id menor (la PC y el celular eligen el mismo)');
    expect(c.telefono, '11 0000-0001');
    expect(c.notas, contains('Timbre 2'));
    expect(c.notas, contains('Otro teléfono: 11 0000-0009'));
    expect(c.email, 'rep@ejemplo.com');
    expect(c.direcciones.map((d) => d.clave), {claveLugar('Calle Ficticia', '10'), claveLugar('Pasaje Falso', '30')});
    expect(c.direcciones.first.detalle, 'Oficina');
    expect(e.lugares, hasLength(1));
    expect(e.lugares.single.link, 'https://maps.app.goo.gl/ficticia');
    // el que sobra queda borrado SIN contenido: se va también del otro aparato y no cuenta como
    // «contacto olvidado» (se puede volver a aprender)
    expect(e.borrados['c:bbbb02'], isNotNull);
    expect(e.borrados['c:bbbb02']!.containsKey('v'), isFalse);
    // y el estado que se manda ya no lo trae
    expect((e.estadoSincro()['items'] as Map).keys.where((k) => '$k'.startsWith('c:')), ['c:aaaa01']);
  });

  test('Trabajo: «Admin. Inventado» y «admin inventado» son el mismo (y sus jornadas pasan al que queda)', () {
    final d = _jsonTrabajo();
    (d['contacts'] as List).add({'name': 'admin inventado', 'phone': '', 'description': '<p>Portón negro</p>', 'addresses': [{'street': 'Pasaje Falso', 'altura': '30', 'label': 'Casa'}]});
    ((d['jobs'] as List).first as Map)['destinations'] = [
      {'contact': 'admin inventado', 'place': 'Pasaje Falso 30'},
    ];
    final r = Registro()..cargar(d);
    expect(r.unirRepetidos(), isTrue);
    final quedan = r.contactos.where((c) => normalFrec('${c['name']}') == 'admin inventado').toList();
    expect(quedan, hasLength(1));
    expect(quedan.single['name'], 'Admin. Inventado');
    expect(quedan.single['phone'], '11 0000-0001');
    expect('${quedan.single['description']}', contains('Portón negro'));
    final ds = r.direccionesContacto(quedan.single);
    expect(ds.map((x) => x['street']), containsAll(['Calle Ficticia', 'Pasaje Falso']));
    expect(ds.firstWhere((x) => x['street'] == 'Pasaje Falso')['label'], 'Casa');
    expect((((r.jornadas['j1']!['destinations'] as List).first) as Map)['contact'], 'Admin. Inventado');
    // y no se puede crear otro igual
    expect(r.guardarContacto(-1, nombre: 'ADMIN INVENTADO', telefono: '', descripcion: '', direcciones: const []), isNotNull);
  });

  test('el respaldo único de Serie JB importado encima de lo mismo no repite nada', () {
    final r = Registro(), e = Editor();
    final f = FrecuentesSerie(registro: r, editor: e)..iniciar();
    addTearDown(f.dispose);
    r.aplicarRespaldo(parsearRespaldo(_jsonTrabajo()), 'merge');
    e.importarBase(leerBase(_jsonPresupuestos())!, reemplazar: false);
    // lo que tiene ahora la app, exportado e importado otra vez (sumando)
    final copiaP = leerBase(jsonDecode(jsonEncode({'type': formatoBase, 'presupuestos': [], 'contactos': [for (final c in e.contactos) c.toJson()], 'lugares': [for (final l in e.lugares) l.toJson()]})))!;
    final copiaT = parsearRespaldo(jsonDecode(jsonEncode({'type': 'boccanera_backup_v2', 'jobs': [], 'locations': r.lugares, 'contacts': r.contactos})));
    r.aplicarRespaldo(copiaT, 'merge');
    e.importarBase(copiaP, reemplazar: false);
    _sinRepetidos(r, e);
    expect(e.contactos, hasLength(4));
  });
}
