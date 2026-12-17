// EL COBRO EN EL CÓDIGO DE LA IA DE TRABAJO (lib/trabajo/datos/ia.dart): la IA a veces escribe el
// cobro con palabras («Cobrado: $60.000», «60.000 por transferencia», «60 mil») o solo
// «Cobrado»; la app tiene que entenderlo y no dejarlo «A cobrar» por error. Datos INVENTADOS.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/trabajo/datos/ia.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/ui/formulario.dart' show montoConPuntos;

Map<String, dynamic> _leer(Object? cobro, {Object? pago = '', String notas = '', String clave = 'cobro'}) {
  final r = Registro();
  final j = {
    'entorno': 'Tío José',
    'fecha': '2026-03-10',
    'inicio': '09:00',
    'fin': '12:00',
    clave: cobro,
    'pago': pago,
    'gastos': 0,
    'notas': notas,
    'destinos': [
      {'lugar': 'Calle Inventada', 'altura': '100', 'inicio': '09:00', 'fin': '12:00', 'contactos': [], 'tareas': ['Algo.'], 'nota': ''},
    ],
  };
  return parsearCodigoIA(r, jsonCodigo({'registro': 'jornadas-boccanera', 'version': 1, 'jornadas': [j]})).jornadas.single;
}

String jsonCodigo(Map m) {
  String v(Object? x) => x is String ? '"${x.replaceAll('"', r'\"').replaceAll('\n', r'\n')}"' : x is List ? '[${x.map(v).join(',')}]' : x is Map ? '{${x.entries.map((e) => '"${e.key}":${v(e.value)}').join(',')}}' : '$x';
  return v(m);
}

/// Los avisos sobre el cobro o la forma de pago (los demás —lugar nuevo, etc.— no importan acá).
List<String> _avisosDePlata(Map<String, dynamic> j) => [for (final w in j['warns'] as List) if (RegExp('cobr|pago').hasMatch('$w')) '$w'];

void main() {
  test('montos escritos de muchas formas', () {
    for (final (txt, n) in [
      (60000, 60000),
      ('60000', 60000),
      ('60.000', 60000),
      ('\$60.000', 60000),
      ('Cobrado: \$60.000', 60000),
      ('60.000 por transferencia', 60000),
      ('\$60.000 (transferencia)', 60000),
      ('60 mil', 60000),
      ('60k', 60000),
      ('60 lucas', 60000),
      ('\$ 60.000 ARS', 60000),
      ('60.000 pesos', 60000),
      ('1.500,50', 1500.5),
      ('60,000', 60000),
      ('60000.00', 60000),
      ('1,500.50', 1500.5),
      ('1.5 mil', 1500),
      ('Cobrado \$60.000 por transferencia.', 60000),
    ]) {
      final j = _leer(txt);
      expect(j['income'], n, reason: '$txt');
      expect(j['noCharge'], isFalse, reason: '$txt');
    }
  });

  test('la forma de pago se saca del cobro o del pago', () {
    expect(_leer('60.000 por transferencia')['paymentMethod'], 'Transferencia');
    expect(_leer(45500, pago: 'en efectivo')['paymentMethod'], 'Efectivo');
    expect(_leer(45500, pago: 'Transferencia (alias)')['paymentMethod'], 'Transferencia');
    expect(_avisosDePlata(_leer('a cobrar', pago: '—')), isEmpty, reason: '«—» no es una forma de pago rara');
  });

  test('«Cobrado» sin monto: lo busca en la nota del día y avisa', () {
    final j = _leer('Cobrado', pago: 'transferencia', notas: 'En Calle Inventada cambié un tubo.\n\nCobré \$60.000 por transferencia.');
    expect(j['income'], 60000);
    expect(j['paymentMethod'], 'Transferencia');
    expect((j['warns'] as List).join(), contains('tomé \$60.000 de la nota'));
  });

  test('«Cobrado» sin monto en ningún lado: avisa claro que falta el monto', () {
    final j = _leer('cobrado por transferencia');
    expect(j['income'], 0);
    expect(j['paymentMethod'], 'Transferencia');
    expect((j['warns'] as List).join(), contains('no cuánto'));
  });

  test('a cobrar / no se cobra / otro nombre del campo', () {
    expect(_leer('a cobrar')['income'], 0);
    expect(_avisosDePlata(_leer('A cobrar')), isEmpty);
    expect(_leer('no se cobra (favor)')['noCharge'], isTrue);
    expect(_leer(null, clave: 'ingresos')['income'], 0);
    expect(_leer(30000, clave: 'ingresos')['income'], 30000, reason: 'si la IA lo llamó «ingresos»');
  });

  test('«cobro»: «Cobrado» y el número en «ingresos»: usa el número', () {
    final r = Registro();
    final l = parsearCodigoIA(r, '{"registro":"jornadas-boccanera","version":1,"jornadas":[{"entorno":"Tío José","fecha":"2026-03-10","inicio":"09:00","fin":"12:00","cobro":"Cobrado","ingresos":75000,"pago":"transferencia","gastos":0,"notas":"","destinos":[{"lugar":"Calle Inventada","altura":"100","inicio":"09:00","fin":"12:00","contactos":[],"tareas":[],"nota":""}]}]}');
    expect(l.jornadas.single['income'], 75000);
    expect(l.jornadas.single['paymentMethod'], 'Transferencia');
  });

  test('dos montos distintos no se adivinan', () {
    final j = _leer('30.000 y 25.000');
    expect(j['income'], 0);
    expect((j['warns'] as List).join(), contains('no se entiende'));
  });

  test('el monto se ve con puntos mientras se escribe', () {
    expect(montoConPuntos('100000'), '100.000');
    expect(montoConPuntos('10000'), '10.000');
    expect(montoConPuntos('999'), '999');
    expect(montoConPuntos('1500.5'), '1.500,5');
    expect(montoConPuntos('1500.'), '1.500,');
    expect(montoConPuntos('1234567'), '1.234.567');
  });
}
