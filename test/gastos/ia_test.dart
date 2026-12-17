// PRUEBAS DE LA IA (lib/datos/ia.dart): el prompt lleva las categorías de hoy, el código se lee
// aunque venga «ensuciado» por el chat o WhatsApp, lo ya cargado no se repite, las categorías
// nuevas se crean y lo agregado queda en el archivo, en el respaldo y en la sincronización.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/ia.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart';

void main() {
  final base = File('assets/gastos/prompt_ia.txt').readAsStringSync();
  final hoy = DateTime(2026, 12, 5, 15, 40);
  Gastos nuevo() => Gastos()..cargar(null); // COMIDA, TRANSPORTE... / SUELDO, TRABAJOS, OTROS

  test('el prompt lleva la fecha de hoy y las categorías y fuentes con su nombre exacto', () {
    final s = nuevo();
    final p = armarPromptIA(base, s, ahora: hoy);
    expect(p, contains('PROMPT DEL REGISTRO DE GASTOS DE JAVIER BOCCANERA'));
    expect(p, contains('Copié este prompt el sábado 5 de diciembre de 2026 (2026-12-05) a las 15:40'));
    for (final c in [...s.cats, ...s.srcs]) {
      expect(p, contains('• ${c['name']}'));
    }
    expect(p, contains('"registro": "gastos-jb"'));
    // el texto fijo nombra la PARTE 8 para «mis datos», y la parte armada en el momento es esa
    expect(p, contains('PARTE 8. MIS DATOS ACTUALES'));
    expect(RegExp(r'PARTE 8\. MIS DATOS').allMatches(p).length, 1);
    for (final n in [1, 2, 3, 4, 5, 6, 7]) {
      expect(p, contains('\nPARTE $n. '));
    }
  });

  test('«Qué lleva el prompt»: sin las listas, o con lo cargado en los últimos días', () {
    final s = nuevo();
    final cat = s.cats.first;
    s.entries.addAll([
      {'id': 'r1', 'k': 'g', 'd': '2026-12-04', 'hr': '10:15', 'a': 3500, 't': 'Compra inventada', 'c': cat['id']},
      {'id': 'r2', 'k': 'g', 'd': '2026-10-01', 'a': 999, 't': 'Muy vieja', 'c': cat['id']},
    ]);
    // por defecto: listas sí, recientes no
    final normal = armarPromptIA(base, s, ahora: hoy);
    expect(normal, contains('• ${cat['name']}'));
    expect(normal, isNot(contains('LO QUE YA CARGUÉ')));
    final sinListas = armarPromptIA(base, s, ahora: hoy, opciones: {'listas': false, 'recientes': false});
    expect(sinListas, isNot(contains('CATEGORÍAS DE GASTOS (nombre exacto')));
    expect(sinListas, contains('no te las paso esta vez'));
    final conRec = armarPromptIA(base, s, ahora: hoy, opciones: {'listas': true, 'recientes': true});
    expect(conRec, contains('LO QUE YA CARGUÉ'));
    expect(conRec, contains('2026-12-04 10:15 · gasto · \$3.500 · ${cat['name']} · Compra inventada'));
    expect(conRec, isNot(contains('Muy vieja')), reason: 'solo los últimos días');
    expect(recientesIA(s, ahora: hoy).map((e) => e['id']), ['r1']);
  });

  test('lee el código tal como lo da la IA y resuelve tipo, fecha, hora, monto y categoría', () {
    final s = nuevo();
    const codigo = '''Listo. Acá va:
🔴 GASTO · Sáb 5/12 · 15:30 · \$3.500 · COMIDA — Compra en el supermercado
```json
{
  "registro": "gastos-jb",
  "version": 1,
  "movimientos": [
    {"tipo": "gasto", "fecha": "2026-12-05", "hora": "15:30", "monto": 3500, "descripcion": "Compra en el supermercado", "detalle": "Carne y verduras.", "categoria": "COMIDA"},
    {"tipo": "Ingreso", "fecha": "04/12", "hora": "", "monto": "\$250.000", "descripcion": "Sueldo de noviembre", "categoria": "sueldo"},
    {"tipo": "gasto", "fecha": "2026-12-05", "hora": "9 de la mañana", "monto": "1.250,50", "descripcion": "Carga de la SUBE", "categoria": "Transporte"},
  ]
}
```
Total gastos: \$4.750,50''';
    final l = parsearCodigoIA(s, codigo, ahora: hoy);
    expect(l.movimientos, hasLength(3));
    final a = l.movimientos[0], b = l.movimientos[1], c = l.movimientos[2];
    expect(a.mov, {'k': 'g', 'd': '2026-12-05', 'hr': '15:30', 'a': 3500, 't': 'Compra en el supermercado\nCarne y verduras.', 'c': 'c0'});
    expect(b.mov['k'], 'i');
    expect(b.mov['d'], '2026-12-04');
    expect(b.mov['a'], 250000);
    expect(b.mov.containsKey('hr'), isFalse);
    expect(b.categoria, 'SUELDO');
    expect(c.mov['hr'], '09:00');
    expect(c.mov['a'], 1250.5);
    expect(c.categoria, 'TRANSPORTE');
    expect(l.movimientos.every((m) => !m.catNueva && !m.yaEsta), isTrue);
  });

  test('tolera lo que agregan los chats y WhatsApp: comillas tipográficas, espacios duros, la lista sola', () {
    final s = nuevo();
    final t = '[{\u201ctipo\u201d:\u00a0\u201cgasto\u201d, \u201cmonto\u201d: 800, \u201cdescripcion\u201d: \u201cCafé\u201d, \u201ccategoria\u201d: \u201cSALIDAS\u201d, \u201cfecha\u201d: \u201c2026-12-05\u201d}]';
    final l = parsearCodigoIA(s, t, ahora: hoy);
    expect(l.movimientos.single.categoria, 'SALIDAS');
    expect(l.movimientos.single.mov['a'], 800);
  });

  test('errores claros: sin código, código roto, respaldo de la app, montos y tipos inválidos', () {
    final s = nuevo();
    expect(() => parsearCodigoIA(s, 'hola, ¿qué tal?'), throwsA(isA<FormatException>()));
    expect(() => parsearCodigoIA(s, '{"movimientos": [ {"tipo": "gasto", '), throwsA(isA<FormatException>()));
    expect(() => parsearCodigoIA(s, jsonEncode({'type': tipoRespaldo, 'entries': []})), throwsA(predicate((e) => e is FormatException && e.message.contains('Importar respaldo'))));
    final l = parsearCodigoIA(s, jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'monto': -5, 'descripcion': 'mal'},
      {'tipo': 'regalo', 'monto': 5, 'descripcion': 'mal'},
      {'tipo': 'gasto', 'monto': 'mucho', 'descripcion': 'mal'},
      {'tipo': 'gasto', 'monto': 100, 'descripcion': 'bien', 'fecha': '31/02/2026', 'hora': '25:00', 'categoria': 'COMIDA'},
    ]}), ahora: hoy);
    expect(l.movimientos, hasLength(1));
    expect(l.movimientos.single.mov['d'], '2026-12-05', reason: 'fecha imposible → hoy, con aviso');
    expect(l.avisos.length, greaterThanOrEqualTo(5));
  });

  test('lo que ya está cargado no se repite (el código trae siempre todo el chat)', () {
    final s = nuevo();
    final cod1 = jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 3500, 'descripcion': 'Súper', 'categoria': 'COMIDA'},
    ]});
    aplicarIA(s, parsearCodigoIA(s, cod1, ahora: hoy).movimientos);
    expect(s.entries, hasLength(1));
    // el segundo mensaje trae el de antes + uno nuevo
    final cod2 = jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 3500, 'descripcion': 'Súper', 'categoria': 'COMIDA'},
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 1200, 'descripcion': 'SUBE', 'categoria': 'TRANSPORTE'},
    ]});
    final l = parsearCodigoIA(s, cod2, ahora: hoy);
    expect(l.movimientos.map((m) => m.yaEsta), [true, false]);
    expect(l.nuevos, 1);
    aplicarIA(s, l.movimientos.where((m) => !m.yaEsta).toList());
    expect(s.entries, hasLength(2));
    // una corrección (mismo día y monto, otra descripción) se avisa como «parecido»
    final cod3 = jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 1200, 'descripcion': 'Carga de SUBE', 'categoria': 'TRANSPORTE'},
    ]});
    expect(parsearCodigoIA(s, cod3, ahora: hoy).movimientos.single.parecido, isTrue);
  });

  test('categoría nueva: se crea una sola vez y el movimiento queda en ella', () {
    final s = nuevo();
    final cod = jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 5000, 'descripcion': 'Alimento del perro', 'categoria': 'Mascotas'},
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'monto': 3000, 'descripcion': 'Veterinario', 'categoria': 'MASCOTAS'},
    ]});
    final l = parsearCodigoIA(s, cod, ahora: hoy);
    expect(l.movimientos.every((m) => m.catNueva && m.categoria == 'MASCOTAS'), isTrue);
    final n = s.cats.length;
    aplicarIA(s, l.movimientos);
    expect(s.cats.length, n + 1);
    final id = s.cats.last['id'];
    expect(s.cats.last['name'], 'MASCOTAS');
    expect(s.entries.every((e) => e['c'] == id), isTrue);
  });

  test('lo agregado con la IA es un movimiento como cualquier otro: archivo, respaldo exportado e importado, sincronización', () {
    final s = nuevo();
    final cod = jsonEncode({'movimientos': [
      {'tipo': 'gasto', 'fecha': '2026-12-05', 'hora': '15:30', 'monto': 3500, 'descripcion': 'Compra en el supermercado', 'detalle': 'Carne y verduras.', 'categoria': 'COMIDA'},
      {'tipo': 'ingreso', 'fecha': '2026-12-04', 'monto': 250000, 'descripcion': 'Sueldo', 'categoria': 'SUELDO'},
    ]});
    aplicarIA(s, parsearCodigoIA(s, cod, ahora: hoy).movimientos);
    // queda en el archivo y se vuelve a abrir igual
    final abierto = Gastos()..cargar(jsonDecode(jsonEncode(s.snapshot())) as Map<String, dynamic>);
    expect(jsonEncode(abierto.elementos()), jsonEncode(s.elementos()));
    // va en el respaldo exportado y se importa bien en otra app vacía
    final r = parsearRespaldo(jsonDecode(s.respaldoTexto()));
    expect(r.respaldo!.entries, hasLength(2));
    final otra = nuevo()..importar(r.respaldo!, 'replace');
    expect(otra.entries.map((e) => e['t']), ['Compra en el supermercado\nCarne y verduras.', 'Sueldo']);
    expect(otra.entries.first['hr'], '15:30');
    // y tiene marcas para sincronizarse
    expect(s.marcas.keys.where((k) => k.startsWith('m:')), hasLength(2));
  });
}
