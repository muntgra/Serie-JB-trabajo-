// AUDITORÍA DE LOS CUATRO RESPALDOS (.json): el de cada sección (Registro de Trabajo, Registro de
// Gastos, Presupuestos) y el de todo Serie JB, más el respaldo automático. Se exporta, se importa
// en una app vacía y se comprueba que vuelve TODO. Datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart' as rg;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/serie/respaldo_auto.dart';
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart' as rt;

import 'ayuda_serie.dart';

Registro _trabajo() {
  final r = registroInventado();
  r.guardarContacto(-1, nombre: 'Contacto Inventado', telefono: '11 0000-0000', descripcion: '<p>Nota <b>con formato</b></p>', direcciones: const [{'street': 'Calle Falsa', 'altura': '123'}]);
  r.guardarLugar(-1, {'name': 'Calle Falsa', 'name2': '', 'altura': '123', 'link': 'https://maps.example/a', 'description': '', 'profiles': ['Tío José']});
  return r;
}

/// Lo importante de cada sección, para comparar (sin horas de guardado).
Map<String, Object?> _resumenT(Registro r) => {
      'jornadas': {for (final j in r.jornadas.values) '${j['id']}': [j['date'], j['income'], j['expense'], j['location'], j['profile'], j['status']]},
      'contactos': [for (final c in r.contactos) [c['name'], c['phone'], c['description'], jsonEncode(c['addresses'])]],
      'lugares': [for (final l in r.lugares) [l['name'], l['altura'], l['link'], jsonEncode(l['profiles'])]],
      'entornos': r.entornos,
    };
Map<String, Object?> _resumenG(Gastos g) => {
      'movs': {for (final e in g.entries) '${e['id']}': [e['k'], e['d'], e['a'], e['t'], e['c'], e['hr']]},
      'cats': jsonEncode(g.cats),
      'srcs': jsonEncode(g.srcs),
      'anios': jsonEncode(g.customYears),
    };
Map<String, Object?> _resumenP(Editor e) => {
      'lista': {for (final x in e.lista) x.id: jsonEncode([x.estado, x.client, x.job, x.items.length, x.extras.length])},
      'contactos': [for (final c in e.contactos) jsonEncode(c.toJson()..remove('modificado'))],
      'lugares': [for (final l in e.lugares) jsonEncode(l.toJson()..remove('modificado'))],
      'misDatos': jsonEncode(e.misDatos),
    };

void main() {
  test('Registro de Trabajo: su .json vuelve entero', () {
    final r = _trabajo();
    final d = jsonDecode(r.respaldoTexto());
    expect((d as Map)['type'], 'boccanera_backup_v2');
    final r2 = Registro()..aplicarRespaldo(rt.parsearRespaldo(d), 'replace');
    expect(_resumenT(r2), _resumenT(r));
    expect(r2.jornadas.length, 4);
  });

  test('Registro de Gastos: su .json vuelve entero', () {
    final g = gastosInventados();
    final d = jsonDecode(g.respaldoTexto());
    expect((d as Map)['type'], 'boccanera_gastos_v1');
    final b = rg.parsearRespaldo(d).respaldo!;
    final g2 = Gastos()..importar(b, 'replace');
    expect(_resumenG(g2), _resumenG(g));
  });

  test('Presupuestos: su .json vuelve entero', () {
    final e = presupuestosInventados();
    final d = jsonDecode(e.respaldoTexto());
    expect((d as Map)['type'], 'boccanera_presupuestos_v1');
    final e2 = Editor()..importarBase(leerBase(d)!, reemplazar: true);
    expect(_resumenP(e2)['lista'], _resumenP(e)['lista']);
    expect(_resumenP(e2)['contactos'], _resumenP(e)['contactos']);
    expect(_resumenP(e2)['lugares'], _resumenP(e)['lugares']);
  });

  testWidgets('el de TODO Serie JB vuelve entero en una app vacía (las tres secciones)', (t) async {
    final r = _trabajo(), g = gastosInventados(), e = presupuestosInventados();
    final rs = RespaldoSerie(registro: r, gastos: g, editor: e, prefs: PrefsSerie(Directory.systemTemp.createTempSync('json_').path), contextoDe: (_) async => null);
    final texto = rs.texto();
    final r2 = Registro(), g2 = Gastos(), e2 = Editor();
    final rs2 = RespaldoSerie(registro: r2, gastos: g2, editor: e2, prefs: PrefsSerie(Directory.systemTemp.createTempSync('json_').path), contextoDe: (_) async => null);
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));
    final hecho = rs2.importarTextos(ctx, [texto]);
    await t.pumpAndSettle();
    await t.tap(find.text('Entendido'));
    await t.pumpAndSettle();
    await hecho;
    expect(_resumenT(r2), _resumenT(r));
    expect(_resumenG(g2), _resumenG(g));
    expect(_resumenP(e2)['lista'], _resumenP(e)['lista']);
    // y un respaldo de UNA sección, importado desde la pantalla general, va a su sección
    expect(leerRespaldoSerie(jsonDecode(g.respaldoTexto())), isNull);
    await t.pump(const Duration(seconds: 2));
  });

  test('un archivo roto o ajeno no rompe nada', () {
    expect(leerRespaldoSerie('no es json'), isNull);
    expect(leerRespaldoSerie({'type': 'otra_cosa'}), isNull);
    final p = leerRespaldoSerie({'type': tipoRespaldoSerie, 'trabajo': 5, 'gastos': 'x', 'presupuestos': null});
    expect(p, isNotNull);
    expect(p!.vacio, isTrue);
  });

  test('respaldo automático: si desaparece más de la mitad, deja aparte una copia de lo que había', () {
    final dir = Directory.systemTemp.createTempSync('auto_grande_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = RespaldoAuto(registro: _trabajo(), gastos: gastosInventados(), editor: presupuestosInventados(), carpeta: dir.path);
    expect(a.guardarYa(), isTrue);
    bool hayCopia() => dir.listSync().any((x) => x.path.contains('Antes de un cambio grande'));
    expect(hayCopia(), isFalse);
    // (la app «se vacía»: otra sesión, sin nada)
    final b = RespaldoAuto(registro: Registro(), gastos: Gastos(), editor: Editor(), carpeta: dir.path);
    expect(b.guardarYa(), isTrue);
    expect(hayCopia(), isTrue);
    final copia = dir.listSync().whereType<File>().firstWhere((x) => x.path.contains('Antes de un cambio grande'));
    expect(leerRespaldoSerie(jsonDecode(copia.readAsStringSync()))!.trabajo!.jobs.length, 4, reason: 'la copia tiene lo de antes');
  });

  test('importar el respaldo de Trabajo SUMANDO completa lo que le faltaba a un contacto o lugar', () {
    final r = Registro()
      ..cargar({
        'type': 'boccanera_backup_v2',
        'jobs': [],
        'locations': [{'name': 'Calle Ficticia', 'altura': '10', 'link': '', 'description': '', 'profiles': []}],
        'contacts': [{'name': 'Contacto Inventado', 'phone': '', 'description': '', 'addresses': []}],
      });
    final snap = rt.parsearRespaldo({
      'type': 'boccanera_backup_v2',
      'jobs': [],
      'locations': [{'name': 'calle ficticia', 'altura': '10', 'link': 'https://maps.app.goo.gl/inventado', 'description': '', 'profiles': []}],
      'contacts': [{'name': 'contacto inventado', 'phone': '11 0000-0099', 'description': '', 'addresses': [{'street': 'Calle Ficticia', 'altura': '10'}]}],
    });
    r.aplicarRespaldo(snap, 'merge');
    expect(r.contactos, hasLength(1));
    expect(r.contactos.single['name'], 'Contacto Inventado', reason: 'lo que ya tenías manda');
    expect(r.contactos.single['phone'], '11 0000-0099');
    expect(r.direccionesContacto(r.contactos.single).single['street'], 'Calle Ficticia');
    expect(r.lugares, hasLength(1));
    expect(r.lugares.single['link'], 'https://maps.app.goo.gl/inventado');
  });

  test('respaldo automático: escribe todo, uno por día, un LEEME, y no reescribe si nada cambió', () {
    final dir = Directory.systemTemp.createTempSync('auto_');
    final r = _trabajo(), g = gastosInventados(), e = presupuestosInventados();
    final a = RespaldoAuto(registro: r, gastos: g, editor: e, carpeta: dir.path);
    expect(a.guardarYa(), isTrue);
    final f = File('${dir.path}${Platform.pathSeparator}$nombreArchivoAuto');
    expect(f.existsSync(), isTrue);
    final p = leerRespaldoSerie(jsonDecode(f.readAsStringSync()))!;
    expect(p.trabajo!.jobs.length, 4);
    expect(p.gastos!.entries.length, g.entries.length);
    expect(p.presupuestos!.lista.length, e.lista.length);
    expect(dir.listSync().whereType<File>().where((x) => RegExp(r'Serie JB - \d{4}-\d{2}-\d{2}\.json$').hasMatch(x.path)).length, 1);
    expect(File('${dir.path}${Platform.pathSeparator}LEEME.txt').existsSync(), isTrue);
    expect(dir.listSync().where((x) => x.path.endsWith('.tmp')), isEmpty);
    expect(a.guardarYa(), isFalse, reason: 'sin cambios no se reescribe');
    r.guardarContacto(-1, nombre: 'Otro Contacto', telefono: '', descripcion: '', direcciones: const []);
    expect(a.guardarYa(), isTrue);
    expect(leemeRespaldoAuto, contains('Importar respaldo'));
  });
}
