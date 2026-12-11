// AUDITORÍA (diciembre 2026): leer el .json venga como venga, la copia antes de importar, la
// limpieza de las categorías de un respaldo, las CORRECCIONES de la IA (no quedan repetidos),
// la lectura del código con texto raro alrededor y el PDF con muchas categorías (la tabla de
// dos columnas se parte entre páginas sin romperse). Solo datos inventados.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/almacen.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/ia.dart';
import 'package:serie_jb/gastos/datos/reporte.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart';
import 'package:serie_jb/gastos/ui/acciones.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hoy = DateTime(2026, 12, 5, 15, 40);
  Gastos nuevo() => Gastos()..cargar(null);
  String codigo(List<Map<String, Object>> movs) => '```json\n${jsonEncode({'registro': 'gastos-jb', 'version': 1, 'movimientos': movs})}\n```';

  test('el .json se lee en UTF-8 (con y sin BOM) y en UTF-16 (el «Unicode» del Bloc de notas)', () {
    const t = '{"type":"boccanera_gastos_v1","entries":[],"x":"Ñandú – café ✓"}';
    expect(decodificarTexto(utf8.encode(t)), t);
    expect(decodificarTexto([0xEF, 0xBB, 0xBF, ...utf8.encode(t)]), t);
    final le = <int>[0xFF, 0xFE];
    final be = <int>[0xFE, 0xFF];
    for (final u in t.codeUnits) {
      le.addAll([u & 0xFF, u >> 8]);
      be.addAll([u >> 8, u & 0xFF]);
    }
    expect(decodificarTexto(le), t);
    expect(decodificarTexto(be), t);
    expect(jsonDecode(decodificarTexto(le))['x'], 'Ñandú – café ✓');
  });

  test('respaldo: una categoría con un id gigante no entra y una que no existe queda en la primera', () {
    final r = parsearRespaldo({
      'type': tipoRespaldo,
      'entries': [
        {'id': 'a', 'k': 'g', 'd': '2026-12-01', 'a': 100, 't': 'ok', 'c': 'c0'},
        {'id': 'b', 'k': 'g', 'd': '2026-12-01', 'a': 100, 't': 'id raro', 'c': '<img src=x>'},
        {'id': 'c', 'k': 'g', 'd': '2026-12-01', 'a': 100, 't': 'id gigante', 'c': 'x' * 5000},
      ],
    }).respaldo!;
    expect(r.entries.map((e) => e['c']), ['c0', '<img src=x>', '']);
    final s = nuevo()..importar(r, 'merge');
    for (final e in s.entries) {
      expect(s.cats.any((c) => c['id'] == e['c']), isTrue);
    }
  });

  test('antes de importar queda una copia «antes-de-importar» (se guardan las últimas 10)', () async {
    final dir = Directory.systemTemp.createTempSync('aud_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Almacen('${dir.path}${Platform.pathSeparator}datos');
    final s = Gastos(almacen: a)..abrir();
    s.guardarMovimiento({'k': 'g', 'd': '2026-12-03', 'a': 999, 't': 'lo que tenía', 'h': '', 'c': 'c0'});
    await s.guardarAhora();
    for (var i = 0; i < 12; i++) {
      expect(a.copiaAntesDeImportar(), isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final copias = a.dirCopias.listSync().whereType<File>().where((f) => f.path.contains('antes-de-importar-')).toList();
    expect(copias.length, 10);
    expect(copias.first.readAsStringSync(), contains('lo que tenía'));
  });

  test('IA: una CORRECCIÓN de monto reemplaza al que ya estaba (no queda repetido) y se puede deshacer', () {
    final s = nuevo();
    final m1 = [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'hora': '', 'monto': 2000, 'descripcion': 'Carga de la SUBE', 'detalle': '', 'categoria': 'TRANSPORTE'},
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'hora': '12:00', 'monto': 8000, 'descripcion': 'Almuerzo', 'detalle': '', 'categoria': 'COMIDA'},
    ];
    aplicarIA(s, parsearCodigoIA(s, codigo(m1), ahora: hoy).movimientos);
    expect(s.entries.length, 2);
    final sube = s.entries.firstWhere((e) => (e['t'] as String).startsWith('Carga'))['id'];
    final antes = s.foto();

    // «no, la SUBE fue de 3000»: el código trae la nueva y ya no la vieja
    final m2 = [
      {...m1[0], 'monto': 3000},
      m1[1],
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'hora': '', 'monto': 12000, 'descripcion': 'Cine', 'detalle': '', 'categoria': 'SALIDAS'},
    ];
    final l = parsearCodigoIA(s, codigo(m2), ahora: hoy);
    expect(l.movimientos[0].corrige?['id'], sube);
    expect(l.movimientos[1].yaEsta, isTrue);
    expect(l.movimientos[2].corrige, isNull);
    final ids = aplicarIA(s, l.movimientos.where((m) => !m.yaEsta).toList());
    expect(ids.first, sube);
    expect(s.entries.length, 3);
    expect(Gastos.monto(s.entries.firstWhere((e) => e['id'] == sube)), 3000);

    // si el usuario dice «es otro»: se agrega aparte y el de antes queda
    s.volverAFoto(antes);
    final l2 = parsearCodigoIA(s, codigo(m2), ahora: hoy);
    aplicarIA(s, [l2.movimientos[0].comoNuevo()]);
    expect(s.entries.where((e) => (e['t'] as String).startsWith('Carga')).length, 2);
  });

  test('IA: si la versión vieja SIGUE en el código, el nuevo es otro movimiento (no una corrección)', () {
    final s = nuevo();
    final a = {'tipo': 'gasto', 'fecha': '2026-12-05', 'hora': '', 'monto': 2000, 'descripcion': 'Carga de la SUBE', 'detalle': '', 'categoria': 'TRANSPORTE'};
    aplicarIA(s, parsearCodigoIA(s, codigo([a]), ahora: hoy).movimientos);
    final l = parsearCodigoIA(s, codigo([a, {...a, 'monto': 1500}]), ahora: hoy);
    expect(l.movimientos[1].corrige, isNull);
    expect(l.movimientos[1].yaEsta, isFalse);
  });

  test('IA: un «[Lista]» en el texto de arriba no rompe la lectura; una categoría corta no «contiene» a cualquiera', () {
    final s = nuevo();
    s.crearCategoria('g', 'TV', '#123456');
    final txt = '[Lista actualizada]\n🔴 GASTO · algo\n${jsonEncode({
      'registro': 'gastos-jb',
      'movimientos': [
        {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 500, 'descripcion': 'Pilas', 'categoria': 'ELECTRÓNICA Y TV VARIOS'},
      ],
    })}';
    final l = parsearCodigoIA(s, txt, ahora: hoy);
    expect(l.movimientos, hasLength(1));
    expect(l.movimientos.first.categoria, isNot('TV'));
  });

  test('PDF con muchas categorías y movimientos: la tabla de dos columnas se parte entre hojas sin romperse', () async {
    final s = nuevo();
    for (var c = 0; c < 45; c++) {
      s.crearCategoria('g', 'CATEGORÍA INVENTADA $c', '#3b82f6');
    }
    var n = 0;
    for (final cat in s.cats) {
      for (var d = 1; d <= 12; d++) {
        s.guardarMovimiento({'k': 'g', 'd': '2026-${d.toString().padLeft(2, '0')}-0${1 + n % 9}', 'a': 100 + n, 't': 'Gasto inventado $n', 'h': '', 'c': cat['id']});
        n++;
      }
    }
    for (var d = 1; d <= 12; d++) {
      s.guardarMovimiento({'k': 'i', 'd': '2026-${d.toString().padLeft(2, '0')}-10', 'a': 900000, 't': 'Ingreso inventado', 'h': '', 'c': s.srcs.first['id']});
    }
    final anio = await pdfGastos(s, OpcionesPdf(year: 2026, month: 0));
    final mes = await pdfGastos(s, OpcionesPdf(year: 2026, month: 3));
    final soloG = await pdfGastos(s, OpcionesPdf(year: 2026, month: 3, i: false));
    expect(anio.length, greaterThan(20000));
    expect(mes.length, greaterThan(5000));
    expect(soloG.length, greaterThan(5000));
    Directory('test/capturas').createSync(recursive: true);
    File('test/capturas/pdf-muchas-categorias.pdf').writeAsBytesSync(mes);
  });
}
