// PRUEBAS (dic 2026) DE:
//  · el aviso «gasto»: una jornada con gastos (el almuerzo) que no está en Gastos avisa aunque
//    el cobro sea 0 / «a cobrar»;
//  · el aviso «cambio»: un ingreso o gasto vinculado con una jornada que se cambia de un solo lado
//    (en Gastos o en Trabajo) propone actualizar el otro, y se puede deshacer;
//  · el pago mixto (parte en efectivo, parte por transferencia) en Trabajo, en el texto que va a
//    Gastos, en el respaldo y en el código de la IA.
// Todo con datos INVENTADOS.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/respaldo.dart' as rg;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/serie/avisos_serie.dart';
import 'package:serie_jb/serie/detalle_aviso.dart' show destinosDeAviso;
import 'package:serie_jb/serie/vinculos.dart' show TipoVinculo;
import 'package:serie_jb/serie/marco.dart';
import 'package:serie_jb/trabajo/datos/ia.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';
import 'package:serie_jb/trabajo/datos/respaldo.dart' as rt;

Map<String, dynamic> _j(String id, String fecha, {int cobro = 0, int gasto = 0, String perfil = 'Tío José', String estado = 'Finalizado', String pago = 'Transferencia'}) => {
      'id': id,
      'profile': perfil,
      'date': fecha,
      'startTime': '08:00',
      'endTime': '12:30',
      'description': '',
      'income': cobro,
      'expense': gasto,
      'status': estado,
      'noCharge': false,
      'createdAt': 1,
      'updatedAt': 1,
      'location': 'Calle Inventada',
      'altura': '123',
      'contact': '',
      'paymentMethod': pago,
    };

Gastos _gastos(List<Map<String, dynamic>> movs) => Gastos()
  ..cargar({
    'type': 'boccanera_gastos_v1',
    'cats': [
      {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
      {'id': 'c1', 'name': 'TRANSPORTE', 'color': '#0ea5e9'},
    ],
    'srcs': [
      {'id': 's0', 'name': 'JOSE', 'color': '#eab308'},
    ],
    'entries': movs,
  });

({AvisosSerie av, Registro r, Gastos g}) _armar(List<Map<String, dynamic>> jornadas, List<Map<String, dynamic>> movs) {
  final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': jornadas});
  final g = _gastos(movs);
  final av = AvisosSerie(registro: r, gastos: g, editor: Editor(), prefs: PrefsSerie(Directory.systemTemp.createTempSync('serie_cambios_').path));
  return (av: av, r: r, g: g);
}

void main() {
  final hoy = DateTime(2026, 3, 20);
  final viejo = {'id': 'mov0', 'k': 'g', 'd': '2026-01-01', 'a': 500, 't': 'Inventado', 'c': 'c0'};

  group('aviso «gasto» de la jornada', () {
    test('avisa con cobro 0 («a cobrar») y gastos del almuerzo', () {
      final d = _armar([_j('j1', '2026-03-18', gasto: 8500)], [viejo]);
      final l = d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.gasto).toList();
      expect(l.map((a) => a.id), ['j1']);
      expect(l.single.falta, 8500);
      // (y no aparece como cobro sin anotar: no hay cobro)
      expect(d.av.lista(hoy: hoy).any((a) => a.tipo == TipoAviso.gastos), isFalse);
    });

    test('no avisa si la jornada está Pendiente o si ya hay un gasto igual cerca de la fecha', () {
      final d = _armar([
        _j('pend', '2026-03-18', gasto: 8500, estado: 'Pendiente'),
        _j('cubierta', '2026-03-15', gasto: 4200),
      ], [
        viejo,
        {'id': 'mov1', 'k': 'g', 'd': '2026-03-16', 'a': 4200, 't': 'Almuerzo', 'c': 'c0'},
      ]);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.gasto), isEmpty);
    });

    test('anotarGasto crea el movimiento vinculado, recuerda la categoría y el aviso se va', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 50000, gasto: 8500)], [viejo]);
      final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.gasto);
      final id = d.av.anotarGasto(a, categoria: 'c0');
      final m = d.g.entries.firstWhere((e) => e['id'] == id);
      expect(m['k'], 'g');
      expect(m['a'], 8500);
      expect(m['jg'], 'j1');
      expect(m['jv'], 8500);
      expect(m['jm'], 8500);
      expect(d.av.categoriaGastoDe('Tío José'), 'c0');
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.gasto), isEmpty);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty);
    });

    test('el respaldo de Gastos conserva el vínculo (jg, jv, jm)', () {
      final m = {'id': 'mx', 'k': 'g', 'd': '2026-03-18', 'a': 8500, 't': 'Gastos', 'c': 'c0', 'jg': 'j1', 'jv': 8500, 'jm': 8500};
      final v = rg.movimientoValido(Map<String, dynamic>.from(m));
      expect(v, isNotNull);
      expect(v!['jg'], 'j1');
      expect(v['jv'], 8500);
      expect(v['jm'], 8500);
    });
  });

  group('aviso «cambio» (vínculos que cambiaron de un lado)', () {
    Map<String, dynamic> ingreso({num a = 60000, num? jv = 60000, num? jm = 60000}) =>
        {'id': 'ing1', 'k': 'i', 'd': '2026-03-18', 'a': a, 't': 'Cobro por trabajo (Tío José)', 'c': 's0', 'jr': 'j1', if (jv != null) 'jv': jv, if (jm != null) 'jm': jm};

    test('cambiado en Gastos (60.000 → 6.000): propone actualizar la jornada, y se deshace', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 60000)], [viejo, ingreso()]);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty);
      d.g.ajustarMovimientos({'ing1': {'a': 6000}});
      final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      expect(a.cambio!.enGastos, isTrue);
      expect(a.cambio!.ingreso, isTrue);
      expect(a.cambio!.antes, 60000);
      expect(a.cambio!.propuesto, 6000);
      // (no aparece también como «falta anotar en Gastos»)
      expect(d.av.lista(hoy: hoy).any((x) => x.tipo == TipoAviso.gastos && x.id == 'j1'), isFalse);
      final deshacer = d.av.aplicarCambio(a)!;
      expect(d.r.jornadas['j1']!['income'], 6000);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty);
      deshacer();
      expect(d.r.jornadas['j1']!['income'], 60000);
      expect(d.g.entries.firstWhere((e) => e['id'] == 'ing1')['a'], 6000, reason: 'Gastos queda como lo dejó él');
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio).length, 1, reason: 'vuelve a avisar');
    });

    test('cambiado en Trabajo: propone actualizar el movimiento de Gastos', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 60000)], [viejo, ingreso()]);
      d.r.guardarJornada({...d.r.jornadas['j1']!, 'income': 65000, 'updatedAt': 2});
      final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      expect(a.cambio!.enGastos, isFalse);
      expect(a.cambio!.antes, 60000);
      expect(a.cambio!.propuesto, 65000);
      d.av.aplicarCambio(a);
      final m = d.g.entries.firstWhere((e) => e['id'] == 'ing1');
      expect(m['a'], 65000);
      expect(m['jv'], 65000);
      expect(m['jm'], 65000);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty);
    });

    test('el gasto vinculado también: cambiado en Gastos actualiza los gastos de la jornada', () {
      final d = _armar([_j('j1', '2026-03-18', gasto: 8500)], [
        viejo,
        {'id': 'g1', 'k': 'g', 'd': '2026-03-18', 'a': 8500, 't': 'Gastos de la jornada', 'c': 'c0', 'jg': 'j1', 'jv': 8500, 'jm': 8500},
      ]);
      d.g.ajustarMovimientos({'g1': {'a': 9000}});
      final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      expect(a.cambio!.ingreso, isFalse);
      expect(a.cambio!.propuesto, 9000);
      d.av.aplicarCambio(a);
      expect(d.r.jornadas['j1']!['expense'], 9000);
    });

    test('«Dejar como está» no vuelve a avisar hasta que cambie algo otra vez', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 60000)], [viejo, ingreso()]);
      d.g.ajustarMovimientos({'ing1': {'a': 30000}});
      final a = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      d.av.dejarComoEsta(a);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty);
      expect(d.r.jornadas['j1']!['income'], 60000);
      d.g.ajustarMovimientos({'ing1': {'a': 35000}});
      final b = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      expect(b.cambio!.propuesto, 65000, reason: 'la jornada sube lo mismo que subió el movimiento');
    });

    test('los ingresos anotados antes (sin jv/jm) toman lo de ahora como punto de partida', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 60000)], [viejo, ingreso(a: 50000, jv: null, jm: null)]);
      final m = d.g.entries.firstWhere((e) => e['id'] == 'ing1');
      expect(m['jv'], 60000);
      expect(m['jm'], 50000);
      expect(d.av.lista(hoy: hoy).where((a) => a.tipo == TipoAviso.cambio), isEmpty, reason: 'lo viejo no avisa');
    });
  });

  group('ir directo desde el aviso', () {
    test('gasto sin anotar → la jornada; cambio → la jornada y el movimiento de Gastos', () {
      final d = _armar([_j('j1', '2026-03-18', cobro: 60000, gasto: 8500)], [
        viejo,
        {'id': 'ing1', 'k': 'i', 'd': '2026-03-18', 'a': 60000, 't': 'Cobro', 'c': 's0', 'jr': 'j1', 'jv': 60000, 'jm': 60000},
      ]);
      final g = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.gasto);
      final dg = destinosDeAviso(g, d.av);
      expect(dg.map((x) => x.$2.tipo), [TipoVinculo.jornada]);
      expect(dg.single.$2.id, 'j1');
      d.g.ajustarMovimientos({'ing1': {'a': 6000}});
      final c = d.av.lista(hoy: hoy).firstWhere((a) => a.tipo == TipoAviso.cambio);
      final dc = destinosDeAviso(c, d.av);
      expect(dc.map((x) => x.$1), ['Ver la jornada', 'Ver el ingreso en Gastos']);
      expect(dc.last.$2.id, 'ing1');
    });
  });

  group('pago mixto', () {
    test('Registro.cargarCobro guarda cuánto fue en efectivo y cuánto por transferencia', () {
      final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': [_j('j1', '2026-03-18', estado: 'Finalizado')]});
      r.cargarCobro('j1', monto: 100, pago: 'Mixto', efectivo: 50);
      final j = r.jornadas['j1']!;
      expect(j['income'], 100);
      expect(j['paymentMethod'], 'Mixto');
      expect(Registro.desglosePago(j), (50, 50));
      expect(Registro.textoPago(j), contains('efectivo'));
      expect(textoPagoGastos(j), contains('Pago mixto'));
      // y al pasar a efectivo, el desglose se va
      r.cargarCobro('j1', monto: 100, pago: 'Efectivo');
      expect(r.jornadas['j1']!.containsKey('pagoEfectivo'), isFalse);
      expect(Registro.desglosePago(r.jornadas['j1']!), isNull);
    });

    test('el respaldo de Trabajo conserva el desglose solo si el pago es mixto', () {
      final mixto = {..._j('j1', '2026-03-18', cobro: 100, pago: 'Mixto'), 'pagoEfectivo': 40, 'pagoTransferencia': 60};
      final otro = {..._j('j2', '2026-03-18', cobro: 100, pago: 'Efectivo'), 'pagoEfectivo': 40, 'pagoTransferencia': 60};
      final jobs = {for (final j in rt.parsearRespaldo({'type': 'boccanera_backup_v2', 'jobs': [mixto, otro]}).jobs) j['id']: j};
      expect(jobs['j1']!['pagoEfectivo'], 40);
      expect(jobs['j1']!['pagoTransferencia'], 60);
      expect(jobs['j2']!.containsKey('pagoEfectivo'), isFalse);
    });

    test('la IA entiende «mixto» y cuánto en efectivo', () {
      expect(iaPago('mixto'), 'Mixto');
      expect(iaPago('50 en efectivo y 50 por transferencia'), 'Mixto');
      expect(iaPago('efectivo'), 'Efectivo');
      expect(iaPago('transferencia'), 'Transferencia');
      expect(iaEfectivo({'pago_efectivo': 50000}, 'mixto', 100000), 50000);
      expect(iaEfectivo({}, '50 mil en efectivo y 50 mil por transferencia', 100000), 50000);
      expect(iaEfectivo({}, 'mitad y mitad', 100000), 50000);
      expect(iaEfectivo({}, 'mixto', 100000), isNull);
    });
  });
}
