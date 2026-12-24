// AUDITORÍA DE ARCHIVOS (dic 2026, Javier: «que nunca se pierda nada; sobre todo los JSON: que al
// exportar esté absolutamente todo y que al importar vuelva todo, también los contactos y lugares
// —ahora con el apellido—»).
//
// Cada prueba arma datos INVENTADOS con TODO lo que la app guarda hoy (pago mixto, vínculos con
// Gastos, presupuesto y hecho del Calendario de una jornada, título y apellido de un contacto,
// esquina y entornos de un lugar, notas largas, muchas direcciones, lo contestado en «Para
// revisar»…), los exporta, los importa en una app VACÍA y comprueba que llegó todo igual.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/datos/agenda.dart' as ca;
import 'package:serie_jb/calendario/datos/modelo.dart' as cm;
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart' as rg;
import 'package:serie_jb/presupuestos/datos/almacen.dart' as ap;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart' as pf;
import 'package:serie_jb/serie/frecuentes_calendario.dart';
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/serie/marco.dart' show PrefsSerie;
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart' as rt;

/// Unas notas largas (más de las 4000 letras que antes cortaba el Calendario).
final notasLargas = List.generate(300, (i) => 'Renglón inventado número $i del contacto.').join('\n');

Map<String, dynamic> jornadaCompleta() => {
      'id': 'job_inventada_1',
      'profile': 'Tío José',
      'date': '2026-03-10',
      'startTime': '08:00',
      'endTime': '12:30',
      'description': '<b>Nota</b> inventada',
      'income': 100000,
      'expense': 8500,
      'status': 'Finalizado',
      'noCharge': false,
      'createdAt': 1,
      'updatedAt': 5,
      'paymentMethod': 'Mixto',
      'pagoEfectivo': 40000,
      'pagoTransferencia': 60000,
      'presupuesto': 'pres_inventado_1',
      'hecho': 'hecho_inventado_1',
      'destinations': [
        {'location': 'Calle Inventada', 'altura': '100', 'mapLink': '', 'contact': '(Encargado) Walter Inventado', 'type': 'Obra', 'startTime': '08:00', 'endTime': '10:00', 'description': ''},
        {'location': 'Otra Calle Inventada', 'altura': '5', 'mapLink': '', 'contact': '', 'type': '', 'startTime': '10:30', 'endTime': '12:30', 'description': 'Segunda parada'},
      ],
    };

Map<String, dynamic> respaldoTrabajo() => {
      'type': 'boccanera_backup_v2',
      'jobs': [jornadaCompleta()],
      'profiles': {'Tío José': '#eab308', 'Papá (Luis)': '#10b981'},
      'locations': [
        {'name': 'Calle Inventada', 'name2': 'Esquina Falsa', 'altura': '100', 'link': 'https://maps.app.goo.gl/inventado', 'description': 'Portero 4B', 'profiles': ['Tío José', 'Papá (Luis)']},
      ],
      'contacts': [
        {
          'name': '(Encargado) Walter Inventado',
          'apellido': 'Inventado',
          'phone': '11 0000-0001',
          'description': 'Nota del contacto',
          'addresses': [
            {'street': 'Calle Inventada y Esquina Falsa', 'altura': '100', 'label': 'Oficina'},
            {'street': 'Otra Calle Inventada', 'altura': '5', 'label': 'Casa'},
          ],
        },
      ],
    };

void main() {
  group('Registro de Trabajo: exportar → importar en una app vacía', () {
    test('vuelve TODO: pago mixto, vínculos, paradas, contactos con apellido, lugares con esquina y entornos', () {
      final r = Registro()..cargar(respaldoTrabajo());
      final texto = r.respaldoTexto();
      final nuevo = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': []});
      nuevo.aplicarRespaldo(rt.parsearRespaldo(jsonDecode(texto)), 'replace');
      final j = nuevo.jornadas['job_inventada_1']!;
      for (final k in ['income', 'expense', 'paymentMethod', 'pagoEfectivo', 'pagoTransferencia', 'presupuesto', 'hecho', 'status', 'profile', 'date', 'startTime', 'endTime']) {
        expect(j[k], jornadaCompleta()[k], reason: k);
      }
      expect((j['destinations'] as List).length, 2);
      expect(((j['destinations'] as List)[1] as Map)['description'], 'Segunda parada');
      expect(Registro.desglosePago(j), (40000, 60000));
      final c = nuevo.contactos.single;
      expect(c['name'], '(Encargado) Walter Inventado');
      expect(c['apellido'], 'Inventado');
      expect(c['phone'], '11 0000-0001');
      final dirs = nuevo.direccionesContacto(c);
      expect(dirs.map((d) => d['label']), containsAll(['Oficina', 'Casa']));
      final l = nuevo.lugares.single;
      expect(l['name2'], 'Esquina Falsa');
      expect(l['link'], 'https://maps.app.goo.gl/inventado');
      expect(l['profiles'], ['Tío José', 'Papá (Luis)']);
      expect(nuevo.entornos.keys, containsAll(['Tío José', 'Papá (Luis)']));
    });

    test('SUMAR no pisa una jornada que editaste después del respaldo', () {
      final r = Registro()..cargar(respaldoTrabajo());
      final viejo = rt.parsearRespaldo(jsonDecode(r.respaldoTexto()));
      r.guardarJornada({...r.jornadas['job_inventada_1']!, 'income': 120000, 'updatedAt': 99});
      r.aplicarRespaldo(viejo, 'merge');
      expect(r.jornadas['job_inventada_1']!['income'], 120000, reason: 'queda lo último que editaste');
      // y si la del respaldo es más nueva, entra la del respaldo
      final nuevo = rt.parsearRespaldo({...respaldoTrabajo(), 'jobs': [{...jornadaCompleta(), 'income': 130000, 'updatedAt': 200}]});
      r.aplicarRespaldo(nuevo, 'merge');
      expect(r.jornadas['job_inventada_1']!['income'], 130000);
    });

    test('editar un contacto sin apellido (ventana vieja / IA) no le borra el apellido', () {
      final r = Registro()..cargar(respaldoTrabajo());
      r.guardarContacto(0, nombre: '(Encargado) Walter Inventado', telefono: '11 0000-0009', descripcion: '', direcciones: []);
      expect(r.contactos.single['apellido'], 'Inventado');
      expect(r.contactos.single['phone'], '11 0000-0009');
    });
  });

  group('Registro de Gastos: exportar → importar', () {
    Gastos armar() => Gastos()
      ..cargar({
        'type': 'boccanera_gastos_v1',
        'cats': [
          {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
        ],
        'srcs': [
          {'id': 's0', 'name': 'JOSE', 'color': '#eab308'},
        ],
        'customYears': [2025],
        'entries': [
          {'id': 'g1', 'k': 'g', 'd': '2026-03-10', 'a': 8500, 't': 'Gastos de la jornada', 'c': 'c0', 'hr': '12:30', 'jg': 'job_inventada_1', 'jv': 8500, 'jm': 8500},
          {'id': 'i1', 'k': 'i', 'd': '2026-03-10', 'a': 100000, 't': 'Cobro por trabajo', 'c': 's0', 'jr': 'job_inventada_1', 'jv': 100000, 'jm': 100000},
        ],
        'serie': {
          'fg:Tío José': {'v': 'c0'},
          'f:Tío José': {'v': 's0'},
          'd:g:job_vieja': {'t': 1},
          'w:g:job_otra': {'t': 2},
        },
      });

    test('Reemplazar en una app vacía: vuelven los movimientos con sus vínculos y lo contestado en «Para revisar»', () {
      final g = armar();
      final b = rg.parsearRespaldo(jsonDecode(g.respaldoTexto())).respaldo!;
      final nuevo = Gastos()..cargar(null);
      nuevo.importar(b, 'replace');
      final g1 = nuevo.entries.firstWhere((e) => e['id'] == 'g1');
      expect(g1['jg'], 'job_inventada_1');
      expect(g1['jv'], 8500);
      expect(g1['jm'], 8500);
      expect(g1['hr'], '12:30');
      final i1 = nuevo.entries.firstWhere((e) => e['id'] == 'i1');
      expect(i1['jr'], 'job_inventada_1');
      expect(nuevo.serie.keys, containsAll(['fg:Tío José', 'f:Tío José', 'd:g:job_vieja', 'w:g:job_otra']));
      expect(nuevo.serie['fg:Tío José'], {'v': 'c0'});
      expect(nuevo.customYears, contains(2025));
    });

    test('Sumar agrega lo contestado que faltaba y no cambia lo de acá', () {
      final g = armar();
      final b = rg.parsearRespaldo(jsonDecode(g.respaldoTexto())).respaldo!;
      final otro = Gastos()
        ..cargar({
          'type': 'boccanera_gastos_v1',
          'cats': [
            {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
          ],
          'srcs': [
            {'id': 's0', 'name': 'JOSE', 'color': '#eab308'},
          ],
          'entries': [],
          'serie': {
            'fg:Tío José': {'v': 'otra'},
          },
        });
      otro.importar(b, 'merge');
      expect(otro.serie['fg:Tío José'], {'v': 'otra'}, reason: 'lo de acá manda');
      expect(otro.serie.keys, contains('d:g:job_vieja'));
    });
  });

  group('Presupuestos: contactos y lugares completos', () {
    Editor armar() {
      final e = Editor();
      e.guardarContacto(pf.Contacto(
        nombre: '(Administrador) Persona Inventada',
        apellido: 'Inventada',
        telefono: '11 0000-0002',
        email: 'inventado@example.com',
        cuit: '20-00000000-0',
        contacto: 'Con su hijo inventado',
        notas: notasLargas,
        direcciones: [for (var i = 0; i < 25; i++) pf.Direccion(calle: 'Calle Inventada $i', altura: '${i + 1}', depto: 'Depto ${i}B', detalle: 'Detalle $i')],
      ));
      e.guardarLugar(pf.Lugar(calle: 'Calle Inventada y Esquina Falsa', altura: '100', link: 'https://maps.app.goo.gl/inventado', notas: notasLargas));
      return e;
    }

    test('exportar → importar (Reemplazar) en una app vacía: vuelve el contacto entero, con título y apellido', () {
      final e = armar();
      final base = leerBase(jsonDecode(e.respaldoTexto()))!;
      final nuevo = Editor();
      nuevo.importarBase(base, reemplazar: true);
      final c = nuevo.contactos.singleWhere((x) => x.nombre.contains('Persona Inventada'));
      expect(c.apellido, 'Inventada');
      expect(c.titulo, 'Administrador');
      expect(c.partes.nombre, 'Persona');
      expect(c.email, 'inventado@example.com');
      expect(c.cuit, '20-00000000-0');
      expect(c.contacto, 'Con su hijo inventado');
      expect(c.notas, notasLargas);
      expect(c.direcciones, hasLength(25));
      expect(c.direcciones[24].depto, 'Depto 24B');
      expect(c.direcciones[24].detalle, 'Detalle 24');
      final l = nuevo.lugares.singleWhere((x) => x.altura == '100');
      expect(l.link, 'https://maps.app.goo.gl/inventado');
      expect(l.notas, notasLargas);
    });

    test('Sumar: un contacto editado acá después del respaldo no vuelve a como estaba', () {
      final e = armar();
      final base = leerBase(jsonDecode(e.respaldoTexto()))!;
      final c = e.contactos.single;
      c.telefono = '11 0000-0099';
      e.guardarContacto(c);
      e.importarBase(base, reemplazar: false);
      expect(e.contactos.single.telefono, '11 0000-0099');
      expect(e.contactos.single.apellido, 'Inventada');
    });
  });

  group('Calendario: los contactos no se recortan', () {
    test('notas largas, 25 direcciones, depto largo y apellido: vuelven enteros', () {
      final a = ca.Agenda()..cargar(null);
      a.guardarContacto(cm.Contacto(
        nombre: '(Encargado) Walter Inventado',
        apellido: 'Inventado',
        cuit: '20-00000000-0 (monotributo inventado)',
        contacto: 'x' * 400,
        notas: notasLargas,
        direcciones: [for (var i = 0; i < 25; i++) cm.Direccion(calle: 'Calle Inventada $i', altura: '${i + 1}', depto: 'Departamento inventado número $i del contrafrente')],
      ));
      final nuevo = ca.Agenda()..cargar(null);
      nuevo.importar(a.respaldoTexto(), reemplazar: true);
      final c = nuevo.contactos.single;
      expect(c.apellido, 'Inventado');
      expect(c.notas, notasLargas);
      expect(c.direcciones, hasLength(25));
      expect(c.direcciones.last.depto, 'Departamento inventado número 24 del contrafrente');
      expect(c.contacto.length, 400);
      expect(c.cuit, '20-00000000-0 (monotributo inventado)');
    });
  });

  group('Entre secciones: el apellido y las notas largas no se pierden al sincronizar', () {
    test('Presupuestos → Trabajo y Calendario; un cambio en Trabajo o el Calendario no los borra', () {
      final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': []});
      final e = Editor();
      final a = ca.Agenda()..cargar(null);
      final fs = FrecuentesSerie(registro: r, editor: e)..iniciar();
      final fc = FrecuentesCalendario(editor: e, agenda: a)..iniciar();
      addTearDown(fs.dispose);
      addTearDown(fc.dispose);
      e.guardarContacto(pf.Contacto(nombre: '(Encargado) Walter Inventado', apellido: 'Inventado', telefono: '11 0000-0001', notas: notasLargas));
      final t = r.contactoPorNombre('(Encargado) Walter Inventado')!;
      expect(t['apellido'], 'Inventado', reason: 'Trabajo lo guarda (y va en su respaldo)');
      expect(a.contactos.single.apellido, 'Inventado', reason: 'el Calendario también');
      // cambio en Trabajo (el teléfono): Presupuestos conserva apellido y notas
      final i = r.contactos.indexWhere((c) => c['name'] == '(Encargado) Walter Inventado');
      r.guardarContacto(i, nombre: '(Encargado) Walter Inventado', telefono: '11 0000-0007', descripcion: '${r.contactos[i]['description']}', direcciones: []);
      final p = e.contactos.single;
      expect(p.telefono, '11 0000-0007');
      expect(p.apellido, 'Inventado');
      expect(p.notas, notasLargas);
      // cambio en el Calendario (el mail): tampoco
      final ac = a.contactos.single..email = 'inventado@example.com';
      a.guardarContacto(ac);
      expect(e.contactos.single.email, 'inventado@example.com');
      expect(e.contactos.single.apellido, 'Inventado');
      expect(e.contactos.single.notas, notasLargas, reason: 'antes el Calendario cortaba las notas en 4000 letras y el recorte volvía');
    });
  });

  group('Respaldo único de Serie JB', () {
    test('lleva y vuelve a leer todo lo nuevo de cada sección', () {
      final r = Registro()..cargar(respaldoTrabajo());
      final g = Gastos()
        ..cargar({
          'type': 'boccanera_gastos_v1',
          'cats': [
            {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
          ],
          'srcs': [
            {'id': 's0', 'name': 'JOSE', 'color': '#eab308'},
          ],
          'entries': [
            {'id': 'g1', 'k': 'g', 'd': '2026-03-10', 'a': 8500, 't': 'Gastos', 'c': 'c0', 'jg': 'job_inventada_1', 'jv': 8500, 'jm': 8500},
          ],
          'serie': {
            'fg:Tío José': {'v': 'c0'},
          },
        });
      final e = Editor()..guardarContacto(pf.Contacto(nombre: '(Encargado) Walter Inventado', apellido: 'Inventado'));
      final a = ca.Agenda()..cargar(null);
      a.guardarContacto(cm.Contacto(nombre: '(Encargado) Walter Inventado', apellido: 'Inventado'));
      final rs = RespaldoSerie(registro: r, gastos: g, editor: e, agenda: a, prefs: PrefsSerie(Directory.systemTemp.createTempSync('serie_prefs_').path), contextoDe: (_) async => null);
      final p = leerRespaldoSerie(jsonDecode(rs.texto()))!;
      expect(p.fallidas, isEmpty);
      final j = p.trabajo!.jobs.single;
      expect(j['pagoEfectivo'], 40000);
      expect(j['presupuesto'], 'pres_inventado_1');
      expect(p.trabajo!.contacts!.single['apellido'], 'Inventado');
      expect(p.trabajo!.locations!.single['name2'], 'Esquina Falsa');
      expect(p.gastos!.entries.single['jg'], 'job_inventada_1');
      expect(p.gastos!.serie['fg:Tío José'], {'v': 'c0'});
      expect(p.presupuestos!.contactos.single.apellido, 'Inventado');
      final ac = ca.Agenda()..cargar(p.calendario);
      expect(ac.contactos.single.apellido, 'Inventado');
    });
  });

  group('Presupuestos: el archivo de datos', () {
    test('una base vacía no reemplaza a una con datos sin dejar copia; hay copia del mes anterior', () {
      final dir = Directory.systemTemp.createTempSync('pres_almacen_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final al = ap.Almacen(dir.path);
      al.escribir(jsonEncode({'type': 'x', 'presupuestos': [], 'contactos': [{'id': 'c1', 'nombre': 'Inventado'}], 'lugares': []}));
      // (el archivo «es del mes pasado»)
      al.archivo.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 40)));
      al.escribir(jsonEncode({'type': 'x', 'presupuestos': [], 'contactos': [], 'lugares': []}));
      final nombres = al.dirCopias.listSync().map((f) => f.uri.pathSegments.last).toList();
      expect(nombres.any((n) => n.startsWith('antes-de-vaciar-')), isTrue);
      expect(nombres.any((n) => n.startsWith('mensual-')), isTrue);
      final copia = al.dirCopias.listSync().whereType<File>().firstWhere((f) => f.uri.pathSegments.last.startsWith('antes-de-vaciar-'));
      expect(ap.Almacen.tieneDatos(jsonDecode(copia.readAsStringSync()) as Map), isTrue);
    });
  });
}
