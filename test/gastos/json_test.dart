// AUDITORÍA DEL JSON (todo junto): lo que agrega cada función nueva (Pegar de la IA con una
// categoría nueva, la papelera, la sincronización, el tema por aparato) tiene que quedar en
// gastos.json, salir en el respaldo exportado sin lo interno («sync») y volver idéntico al
// importarlo en otro aparato, con el formato del HTML original («boccanera_gastos_v1»).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/almacen.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/ia.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hoy = DateTime(2026, 12, 5, 15, 40);
  const codigo = '''```json
{"registro":"gastos-jb","version":1,"movimientos":[
 {"tipo":"gasto","fecha":"2026-12-05","hora":"12:00","monto":8000,"descripcion":"Almuerzo","detalle":"Milanesa con papas.","categoria":"COMIDA"},
 {"tipo":"gasto","fecha":"2026-12-04","hora":"","monto":15000.5,"descripcion":"Alimento del perro","detalle":"","categoria":"MASCOTAS"},
 {"tipo":"ingreso","fecha":"2026-12-04","hora":"","monto":150000,"descripcion":"Cobro del trabajo en Callao","detalle":"","categoria":"TRABAJOS"}
]}
```''';

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('json_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('IA + papelera + sincronización → gastos.json → respaldo → otro aparato: nada se pierde ni se cuela', () async {
    final a = Almacen('${dir.path}${Platform.pathSeparator}datos');
    final s = Gastos(almacen: a)..abrir();

    // 1) Pegar de la IA: 3 movimientos, uno con una categoría que no existía
    final l = parsearCodigoIA(s, codigo, ahora: hoy);
    expect(l.movimientos.length, 3);
    aplicarIA(s, l.movimientos);
    final masc = s.cats.firstWhere((c) => c['name'] == 'MASCOTAS');
    final perro = s.entries.firstWhere((e) => (e['t'] as String).startsWith('Alimento'));
    expect(perro['c'], masc['id']);
    expect(perro['a'], 15000.5);
    final alm = s.entries.firstWhere((e) => (e['t'] as String).startsWith('Almuerzo'));
    expect(alm['hr'], '12:00');
    expect(alm['t'], 'Almuerzo\nMilanesa con papas.');

    // 2) uno a mano y después a la papelera
    s.guardarMovimiento({'k': 'g', 'd': '2026-12-03', 'a': 999, 't': 'para borrar', 'h': '', 'c': 'c0'});
    s.borrarMovimiento(s.entries.firstWhere((e) => e['t'] == 'para borrar')['id'] as String);
    await s.guardarAhora();

    // 3) gastos.json: lo de la IA + la papelera dentro de «sync»
    final d = a.leer().$1!;
    expect(d['type'], tipoRespaldo);
    expect(d['themeMode'], 'auto');
    expect((d['entries'] as List).length, 3);
    expect(jsonEncode(d['cats']), contains('MASCOTAS'));
    final sy = d['sync'] as Map;
    expect(jsonEncode(sy['borrados']), contains('para borrar'));
    expect((sy['marcas'] as Map).keys.where((k) => '$k'.startsWith('m:')).length, 3);

    // 4) el respaldo exportado: los mismos datos, SIN «sync» (ni la papelera ni las marcas)
    final texto = s.respaldoTexto();
    final r = jsonDecode(texto) as Map<String, dynamic>;
    expect(r.keys.toSet(), {'type', 'app', 'savedAt', 'themeMode', 'customYears', 'cats', 'srcs', 'entries'});
    expect(texto, isNot(contains('para borrar')));
    expect(texto, isNot(contains('"sync"')));
    // y cada movimiento con solo los campos del HTML
    for (final e in r['entries'] as List) {
      expect((e as Map).keys.toSet().difference({'id', 'k', 'd', 'a', 't', 'h', 'c', 'hr'}), isEmpty);
    }

    // 5) importarlo en otro aparato (vacío): idéntico, sin duplicar al sumarlo otra vez
    final b = Gastos()..cargar(null);
    final rb = parsearRespaldo(r).respaldo!;
    expect(rb.descartados, 0);
    expect(b.importar(rb, 'replace'), 3);
    // (se compara en la forma normal de cada movimiento: el orden de las claves no importa)
    expect(jsonEncode(b.elementos()), jsonEncode(s.elementos()));
    expect(jsonEncode(b.cats), jsonEncode(s.cats));
    expect(b.importar(rb, 'merge'), 0);

    // 6) el mismo código de la IA pegado en el otro aparato: ya está todo, no agrega nada
    expect(parsearCodigoIA(b, codigo, ahora: hoy).nuevos, 0);

    // 7) volver a abrir gastos.json: lo mismo, con la papelera
    final s2 = Gastos(almacen: a)..abrir();
    expect(jsonEncode(s2.elementos()), jsonEncode(s.elementos()));
    expect(s2.papelera().single.$3['t'], 'para borrar');
  });

  test('REEMPLAZAR con un respaldo no pierde lo que había: va a la papelera y se puede recuperar', () {
    final s = Gastos()..cargar(null);
    s.guardarMovimiento({'k': 'g', 'd': '2026-12-01', 'a': 500, 't': 'lo de antes', 'h': '', 'c': 'c0'});
    final otro = parsearRespaldo({
      'type': tipoRespaldo,
      'cats': [
        {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'}
      ],
      'srcs': [],
      'entries': [
        {'id': 'x1', 'k': 'g', 'd': '2026-12-02', 'a': 10, 't': 'nuevo', 'c': 'c0'}
      ],
    }).respaldo!;
    s.importar(otro, 'replace');
    expect(s.entries.single['t'], 'nuevo');
    final (clave, _, mov) = s.papelera().single;
    expect(mov['t'], 'lo de antes');
    expect(s.restaurarBorrado(clave), isTrue);
    expect(s.entries.length, 2);
  });

  test('un respaldo que trae «sync» (o basura en «sync») no mete marcas ni papelera ajenas al importarlo', () {
    final s = Gastos()..cargar(null);
    final r = parsearRespaldo({
      'type': tipoRespaldo,
      'cats': [
        {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'}
      ],
      'srcs': [],
      'entries': [
        {'id': 'x1', 'k': 'g', 'd': '2026-12-02', 'a': 10, 't': 'pan', 'c': 'c0'}
      ],
      'sync': {
        'borrados': {
          'm:zz': {'t': 1, 'v': {'id': 'zz', 'k': 'g', 'd': '2026-12-01', 'a': 1, 't': 'ajeno', 'c': 'c0'}}
        },
        'marcas': 'basura',
      },
    }).respaldo!;
    s.importar(r, 'merge');
    expect(s.entries.single['t'], 'pan');
    expect(s.papelera(), isEmpty);
  });
}
