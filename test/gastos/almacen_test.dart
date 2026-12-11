// PRUEBAS DEL GUARDADO EN DISCO (lib/datos/almacen.dart y el guardado automático), en una carpeta
// temporal: cada cambio reemplaza el .json, copias por día, archivo dañado, vaciar por error y
// disco bloqueado (avisa y reintenta solo).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/almacen.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';

void main() {
  late Directory dir;
  late Almacen a;
  final datos = jsonDecode(File('test/gastos/datos/demo.json').readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> copia() => jsonDecode(jsonEncode(datos)) as Map<String, dynamic>;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('gastos-');
    a = Almacen('${dir.path}${Platform.pathSeparator}datos');
  });
  tearDown(() {
    Process.runSync('chmod', ['-R', 'u+w', dir.path]);
    dir.deleteSync(recursive: true);
  });

  test('sin archivo arranca vacío (con categorías y fuentes iniciales)', () {
    final s = Gastos(almacen: a)..abrir();
    expect(s.entries, isEmpty);
    expect(s.cats, isNotEmpty);
    expect(a.leer().$1, isNull);
  });

  test('cada cambio se guarda solo: el .json se reemplaza por uno nuevo y queda la copia del día', () async {
    final s = Gastos(almacen: a)..cargar(copia());
    s.guardarMovimiento({'k': 'g', 'd': '2026-12-05', 'a': 1234.5, 't': 'café', 'h': '', 'c': 'c0'});
    await Future<void>.delayed(const Duration(milliseconds: 900)); // (se guarda solo 600 ms después)
    expect(s.sucio, isFalse);
    final (d, aviso) = a.leer();
    expect(aviso, isNull);
    expect((d!['entries'] as List).length, (datos['entries'] as List).length + 1);
    expect(jsonEncode(d), contains('café'));
    expect(d['type'], 'boccanera_gastos_v1');
    expect(a.copiasDiarias(), hasLength(1));
    expect(File('${a.archivo.path}.tmp').existsSync(), isFalse);
    // borrar también se guarda solo
    final id = s.entries.firstWhere((e) => e['t'] == 'café')['id'] as String;
    s.borrarMovimiento(id);
    await s.guardarAhora();
    final d2 = a.leer().$1!;
    expect(jsonEncode(d2['entries']), isNot(contains('café')));
    // queda en la papelera (dentro de «sync», que el respaldo exportado no lleva)
    expect(s.papelera().single.$3['t'], 'café');
    expect(s.respaldoTexto(), isNot(contains('café')));
    // y al volver a abrir el archivo, la papelera sigue ahí
    expect((Gastos(almacen: a)..abrir()).papelera().single.$3['t'], 'café');
  });

  test('un archivo dañado se aparta y se abre la copia más nueva (avisando)', () async {
    final s = Gastos(almacen: a)..cargar(copia());
    s.marcarCambio();
    await s.guardarAhora();
    a.archivo.writeAsStringSync('{ esto no es json');
    final s2 = Gastos(almacen: a)..abrir();
    expect(s2.avisoInicio, contains('copia de seguridad'));
    expect(s2.entries.length, (datos['entries'] as List).length);
    expect(Directory(a.carpeta).listSync().any((f) => f.path.contains('gastos-dañado-')), isTrue);
  });

  test('guardar vacío encima de datos deja antes una copia aparte', () async {
    final s = Gastos(almacen: a)..cargar(copia());
    s.marcarCambio();
    await s.guardarAhora();
    s.entries.clear();
    s.marcarCambio();
    await s.guardarAhora();
    final aparte = a.dirCopias.listSync().where((f) => f.path.contains('antes-de-vaciar-')).toList();
    expect(aparte, hasLength(1));
    expect(jsonDecode(File(aparte.single.path).readAsStringSync())['entries'], isNotEmpty);
  });

  test('dos guardados a la vez (cerrar durante un guardado): queda lo último', () async {
    final s = Gastos(almacen: a)..cargar(copia());
    s.marcarCambio();
    final uno = s.guardarAhora();
    s.guardarMovimiento({'k': 'i', 'd': '2026-12-05', 'a': 99, 't': 'último', 'h': '', 'c': 's0'});
    final dos = s.guardarAhora();
    expect(await uno, isTrue);
    expect(await dos, isTrue);
    expect(s.sucio, isFalse);
    expect(jsonEncode(a.leer().$1), contains('último'));
  });

  test('si no se puede escribir en el disco: avisa, no pierde el cambio y reintenta solo', () async {
    final s = Gastos(almacen: a)..cargar(copia());
    s.marcarCambio();
    expect(await s.guardarAhora(), isTrue);
    Process.runSync('chmod', ['-R', 'a-w', a.carpeta]);
    s.guardarMovimiento({'k': 'g', 'd': '2026-12-05', 'a': 50, 't': 'sin disco', 'h': '', 'c': 'c0'});
    expect(await s.guardarAhora(), isFalse);
    expect(s.errorGuardado, isNotNull);
    expect(s.sucio, isTrue);
    expect(s.entries.any((e) => e['t'] == 'sin disco'), isTrue);
    Process.runSync('chmod', ['-R', 'u+w', a.carpeta]);
    await Future<void>.delayed(const Duration(seconds: 12));
    expect(s.errorGuardado, isNull);
    expect(s.sucio, isFalse);
    expect(jsonEncode(a.leer().$1), contains('sin disco'));
  }, skip: Platform.isWindows);

  test('el tema es de este aparato: arranca en automático, se recuerda y un archivo con «dark» no lo cambia', () async {
    final d = copia()..['themeMode'] = 'dark';
    a.escribir(jsonEncode(d), d);
    final s = Gastos(almacen: a)..abrir();
    expect(s.modoTema, 'auto');
    s.elegirTema('light');
    expect(a.leerPrefs()['tema'], 'light');
    expect(Gastos(almacen: a)..abrir(), isA<Gastos>().having((g) => g.modoTema, 'modoTema', 'light'));
    s.elegirTema('auto');
    expect((Gastos(almacen: a)..abrir()).modoTema, 'auto');
    // elegir el tema no toca los datos
    expect(s.sucio, isFalse);
  });
}
