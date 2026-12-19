// AUDITORÍA DE LOS RESPALDOS (dic 2026, con el Calendario JB adentro de Serie JB).
// Que NADA se pierda al exportar e importar: el .json del Calendario solo y el .json único de
// Serie JB con las cuatro secciones; que «Sumar» no duplique; que «Reemplazar» no borre los
// contactos de las otras secciones; y que «Pegar de la IA» no agende dos veces lo mismo.
// Todo con datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/datos/agenda.dart' as ca;
import 'package:serie_jb/calendario/datos/feriados.dart';
import 'package:serie_jb/calendario/datos/ia.dart';
import 'package:serie_jb/calendario/datos/modelo.dart' as cm;
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart' as pf;
import 'package:serie_jb/serie/frecuentes_calendario.dart';
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/serie/marco.dart' show PrefsSerie;
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

import 'ayuda_serie.dart';

/// Una agenda con TODO lo que puede tener (cada campo con algo), inventada.
ca.Agenda agendaCompleta() {
  final a = ca.Agenda()..cargar(null);
  a.eventos['cumple1'] = cm.Evento(id: 'cumple1', tipo: cm.TipoEvento.cumple, titulo: 'Prima Inventada', fecha: '2025-03-10', repetir: cm.Repetir.anual, anioNacimiento: 1990, avisos: [0, 1440], notas: 'Le gusta el chocolate');
  a.eventos['fecha1'] = cm.Evento(id: 'fecha1', tipo: cm.TipoEvento.fecha, titulo: 'Cumple de un juego', fecha: '2011-11-11', repetir: cm.Repetir.anual, anioNacimiento: 2011, avisos: [0]);
  a.eventos['mes1'] = cm.Evento(id: 'mes1', tipo: cm.TipoEvento.recordatorio, titulo: 'Pagar el alquiler', fecha: '2026-07-31', horaInicio: '10:00', repetir: cm.Repetir.mensual, avisos: [30]);
  a.eventos['trab1'] = cm.Evento(
    id: 'trab1',
    tipo: cm.TipoEvento.trabajo,
    titulo: 'Cambiar tablero <principal> & "térmicas"',
    fecha: '2099-01-15',
    horaInicio: '08:30',
    horaFin: '12:45',
    calle: 'Calle Falsa',
    altura: '123',
    link: 'https://maps.example/x?a=1&b=2',
    contacto: 'Cliente Inventado',
    telefono: '11 5555-0000',
    notas: 'Línea 1\nLínea 2 con ñ, acentos (á é í ó ú) y emoji 🔧',
    importe: 185000,
    avisos: [60, 1440],
  );
  a.contactos = [
    cm.Contacto(id: 'c1', nombre: 'Cliente Inventado', telefono: '11 5555-0000', email: 'cliente@ejemplo.com', cuit: '20-00000000-0', contacto: 'Portero', notas: 'Tocar timbre 2', direcciones: [cm.Direccion(calle: 'Calle Falsa', altura: '123', depto: '4B', detalle: 'Oficina')]),
  ];
  a.lugares = [cm.Lugar(id: 'l1', calle: 'Calle Falsa', altura: '123', link: 'https://maps.example/x', notas: 'Portón verde')];
  a.hechos = [cm.Hecho(id: 'h1', titulo: 'Trabajo terminado', fecha: '2026-12-01', lugar: 'Calle Falsa 123', contacto: 'Cliente Inventado', cobro: 50000, cobrado: false, nota: 'Debe la mitad')];
  a.feriadosExtra = [const FechaFija('2027-03-03', 'Feriado inventado', ClaseFecha.feriado)];
  a.google = {'gabc123': 'huella12345|0'};
  return a;
}

/// Lo que importa de una agenda (sin la hora de guardado), para comparar.
String datosDe(ca.Agenda a) => jsonEncode(a.snapshot(conSync: false)..remove('savedAt'));

void main() {
  group('Calendario: su .json', () {
    test('ida y vuelta: Reemplazar y Sumar en una agenda vacía dejan EXACTAMENTE lo mismo', () {
      final a = agendaCompleta();
      final texto = a.respaldoTexto();
      final b = ca.Agenda()..cargar(null);
      b.importar(texto, reemplazar: true);
      expect(datosDe(b), datosDe(a));
      final c = ca.Agenda()..cargar(null);
      c.importar(texto);
      expect(datosDe(c), datosDe(a));
      // los detalles que más se pierden: texto con símbolos, saltos de línea, repetición, año, avisos
      final t = c.eventos['trab1']!;
      expect(t.titulo, 'Cambiar tablero <principal> & "térmicas"');
      expect(t.notas, contains('🔧'));
      expect(t.horaFin, '12:45');
      expect(t.importe, 185000);
      expect(t.avisos, [60, 1440]);
      expect(c.eventos['mes1']!.repetir, cm.Repetir.mensual);
      expect(c.eventos['cumple1']!.anioNacimiento, 1990);
      expect(c.contactos.single.direcciones.single.depto, '4B');
      expect(c.hechos.single.cobrado, isFalse);
    });

    test('Sumar dos veces el mismo archivo no duplica nada', () {
      final texto = agendaCompleta().respaldoTexto();
      final b = ca.Agenda()..cargar(null);
      b.importar(texto);
      final antes = datosDe(b);
      final r = b.importar(texto);
      expect(datosDe(b), antes);
      expect(r, startsWith('Sumado: 0 eventos'));
    });

    test('Sumar: el mismo cumpleaños cargado a mano (otro id) no se repite', () {
      final b = ca.Agenda()..cargar(null);
      b.eventos['amano'] = cm.Evento(id: 'amano', tipo: cm.TipoEvento.cumple, titulo: 'prima inventada', fecha: '2026-03-10', repetir: cm.Repetir.anual, avisos: [0]);
      final r = b.importar(agendaCompleta().respaldoTexto());
      expect(b.eventos.values.where((e) => e.tipo == cm.TipoEvento.cumple).length, 1);
      expect(r, contains('1 ya estaba'));
    });

    test('Reemplazar: lo de ahora que no está en el respaldo va a la papelera (no se pierde)', () {
      final b = agendaCompleta();
      b.cargar(jsonDecode(jsonEncode(b.snapshot())) as Map<String, dynamic>); // (como abierta del archivo)
      b.eventos['solo_aca'] = cm.Evento(id: 'solo_aca', tipo: cm.TipoEvento.personal, titulo: 'Solo acá', fecha: '2099-02-02', horaInicio: '09:00');
      b.marcarCambio();
      final otro = ca.Agenda()..cargar(null);
      otro.eventos['x'] = cm.Evento(id: 'x', tipo: cm.TipoEvento.personal, titulo: 'Del respaldo', fecha: '2099-03-03', horaInicio: '09:00');
      b.importar(otro.respaldoTexto(), reemplazar: true);
      expect(b.eventos.keys, ['x']);
      expect(b.papelera().map((x) => x.$3.id), contains('solo_aca'));
    });
  });

  group('Calendario: «Reemplazar» no borra los contactos de las otras secciones', () {
    test('un .json del Calendario sin contactos, con «Reemplazar», deja los contactos en Trabajo, Presupuestos y el Calendario', () {
      final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': []});
      final e = Editor();
      final a = ca.Agenda()..cargar(null);
      final fs = FrecuentesSerie(registro: r, editor: e)..iniciar();
      final fc = FrecuentesCalendario(editor: e, agenda: a)..iniciar();
      addTearDown(fs.dispose);
      addTearDown(fc.dispose);
      e.guardarContacto(pf.Contacto(nombre: 'Cliente Uno Inventado', telefono: '11 0000-0001'));
      e.guardarLugar(pf.Lugar(calle: 'Pasaje Inventado', altura: '55'));
      expect(a.contactos.any((x) => x.nombre == 'Cliente Uno Inventado'), isTrue);
      expect(r.contactoPorNombre('Cliente Uno Inventado'), isNotNull);
      // un respaldo del Calendario con solo cumpleaños (sin contactos ni lugares)
      final soloCumples = ca.Agenda()..cargar(null);
      soloCumples.eventos['k1'] = cm.Evento(id: 'k1', tipo: cm.TipoEvento.cumple, titulo: 'Tía Inventada', fecha: '2025-05-05', repetir: cm.Repetir.anual, avisos: [0]);
      a.importar(soloCumples.respaldoTexto(), reemplazar: true);
      expect(e.contactos.any((x) => x.nombre == 'Cliente Uno Inventado'), isTrue, reason: 'Presupuestos no pierde el contacto');
      expect(r.contactoPorNombre('Cliente Uno Inventado'), isNotNull, reason: 'Trabajo no pierde el contacto');
      expect(a.contactos.any((x) => x.nombre == 'Cliente Uno Inventado'), isTrue, reason: 'vuelve a unirse en el Calendario');
      expect(e.lugares.any((x) => x.calle == 'Pasaje Inventado'), isTrue);
      expect(a.eventos.keys, ['k1']);
    });
  });

  group('Protección contra borrados masivos de contactos y lugares', () {
    (Registro, Editor, ca.Agenda) armar() {
      final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': []});
      final e = Editor();
      final a = ca.Agenda()..cargar(null);
      final fs = FrecuentesSerie(registro: r, editor: e)..iniciar();
      final fc = FrecuentesCalendario(editor: e, agenda: a)..iniciar();
      addTearDown(fs.dispose);
      addTearDown(fc.dispose);
      for (var i = 1; i <= 4; i++) {
        e.guardarContacto(pf.Contacto(nombre: 'Cliente Inventado $i', telefono: '11 0000-000$i'));
        e.guardarLugar(pf.Lugar(calle: 'Calle Inventada $i', altura: '${i}00'));
      }
      return (r, e, a);
    }

    test('si el Calendario pierde todos de golpe, no se borran en las otras y vuelven al Calendario', () {
      final (r, e, a) = armar();
      expect(a.contactos.length, 4);
      a.contactos = [];
      a.lugares = [];
      a.marcarCambio();
      expect(e.contactos.length, 4, reason: 'Presupuestos no pierde nada');
      expect(e.lugares.length, 4);
      expect(r.contactos.length, 4, reason: 'Trabajo no pierde nada');
      expect(a.contactos.length, 4, reason: 'vuelven al Calendario');
      expect(a.lugares.length, 4);
    });

    test('si Trabajo pierde todos de golpe, vuelven a Trabajo y el resto queda igual', () {
      final (r, e, a) = armar();
      r.contactos = [];
      r.lugares = [];
      r.marcarCambio();
      expect(e.contactos.length, 4);
      expect(a.contactos.length, 4);
      expect(r.contactos.length, 4);
      expect(r.lugares.length, 4);
    });

    test('borrar UNO a mano sigue borrándolo en todas', () {
      final (r, e, a) = armar();
      a.eliminarContacto(a.contactos.firstWhere((c) => c.nombre == 'Cliente Inventado 2'));
      expect(e.contactos.any((c) => c.nombre == 'Cliente Inventado 2'), isFalse);
      expect(r.contactoPorNombre('Cliente Inventado 2'), isNull);
      expect(a.contactos.length, 3);
    });
  });

  test('Presupuestos: un contacto que volvió (mismo id, más nuevo que su borrado) no se pierde al exportar e importar', () {
    final e = Editor();
    final c = pf.Contacto(nombre: 'Cliente Que Volvió', telefono: '11 0000-0099');
    e.guardarContacto(c);
    e.eliminarContacto(c);
    expect(e.borrados.containsKey('c:${c.id}'), isTrue);
    // vuelve con el mismo id (como al importar un respaldo con «Sumar»)
    final d = jsonDecode(e.respaldoTexto()) as Map<String, dynamic>;
    (d['contactos'] as List).add({...c.toJson(), 'modificado': DateTime.now().millisecondsSinceEpoch + 1000});
    final b = leerBase(d)!;
    expect(b.contactos.map((x) => x.nombre), contains('Cliente Que Volvió'));
    final otro = Editor()..importarBase(b, reemplazar: false);
    expect(otro.contactos.map((x) => x.nombre), contains('Cliente Que Volvió'));
    // y al revés: si el borrado es más nuevo que el contacto, queda borrado
    final d2 = jsonDecode(e.respaldoTexto()) as Map<String, dynamic>;
    (d2['contactos'] as List).add({...c.toJson(), 'modificado': 1});
    expect(leerBase(d2)!.contactos, isEmpty);
  });

  group('Calendario: «Pegar de la IA»', () {
    const codigo = '{"calendario_jb": 1, "cosas": ['
        '{"tipo": "cumple", "titulo": "Amigo Inventado", "fecha": "1995-04-04", "anioNacimiento": 1995},'
        '{"tipo": "trabajo", "titulo": "Instalar ventilador", "fecha": "2099-05-05", "horaInicio": "09:00", "importe": "\$ 80.000"},'
        '{"tipo": "trabajo", "titulo": "Instalar ventilador", "fecha": "2099-05-05", "horaInicio": "09:00"}]}';

    test('lo que venía repetido en el código entra una vez', () {
      final a = ca.Agenda()..cargar(null);
      final l = leerCodigoIA(codigo, a);
      expect(l.eventos.length, 2);
      expect(l.descartados.single, contains('venía repetido'));
      final t = l.eventos.firstWhere((e) => e.tipo == cm.TipoEvento.trabajo);
      expect(t.importe, 80000);
      final c = l.eventos.firstWhere((e) => e.tipo == cm.TipoEvento.cumple);
      expect(c.repetir, cm.Repetir.anual);
      expect(c.anioNacimiento, 1995);
    });

    test('pegar dos veces el mismo código no agenda dos veces', () {
      final a = ca.Agenda()..cargar(null);
      for (final e in leerCodigoIA(codigo, a).eventos) {
        a.guardarEvento(e);
      }
      expect(a.eventos.length, 2);
      final otra = leerCodigoIA(codigo, a);
      expect(otra.eventos, isEmpty);
      expect(otra.descartados.where((x) => x.contains('ya está en tu agenda')).length, 3, reason: 'las tres cosas del código ya estaban');
    });

    test('más de 100 cosas: se avisa cuántas quedaron afuera', () {
      final cosas = [for (var i = 0; i < 105; i++) '{"tipo": "recordatorio", "titulo": "Cosa $i", "fecha": "2099-01-01", "horaInicio": "10:00"}'];
      final l = leerCodigoIA('{"cosas": [${cosas.join(',')}]}', ca.Agenda()..cargar(null));
      expect(l.eventos.length, 100);
      expect(l.descartados.first, contains('Venían 105'));
    });
  });

  group('Serie JB: el .json único con las cuatro secciones', () {
    setUpAll(cargarFuentes);

    RespaldoSerie respaldo(Registro r, Gastos g, Editor e, ca.Agenda a) =>
        RespaldoSerie(registro: r, gastos: g, editor: e, agenda: a, prefs: PrefsSerie(Directory.systemTemp.createTempSync('serie_prefs_').path), contextoDe: (_) async => null);

    Future<BuildContext> contexto(WidgetTester t) async {
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      return ctx;
    }

    testWidgets('exportar → importar en una app vacía: las cuatro secciones quedan enteras', (t) async {
      final origen = respaldo(registroInventado(), gastosInventados(), presupuestosInventados(), agendaCompleta());
      final texto = origen.texto();
      final d = jsonDecode(texto) as Map<String, dynamic>;
      expect(d.keys, containsAll(['trabajo', 'gastos', 'presupuestos', 'calendario']));
      final r = Registro(), g = Gastos(), e = Editor(), a = ca.Agenda()..cargar(null);
      final destino = respaldo(r, g, e, a);
      final ctx = await contexto(t);
      final hecho = destino.importarTextos(ctx, [texto]);
      await t.pumpAndSettle();
      expect(find.text('Importación exitosa'), findsOneWidget);
      expect(find.textContaining('Calendario JB: 4 cosas'), findsOneWidget);
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      expect(destino.resumenActual(), origen.resumenActual());
      expect(datosDe(a), datosDe(origen.agenda!), reason: 'el Calendario, campo por campo');
      // y lo que vuelve a exportar es lo mismo que entró (cada sección, sin las horas de guardado)
      Map<String, dynamic> sinHoras(Map<String, dynamic> m) => jsonDecode(jsonEncode(m).replaceAll(RegExp(r'"savedAt":\s*\d+'), '"savedAt":0')) as Map<String, dynamic>;
      final d2 = jsonDecode(destino.texto()) as Map<String, dynamic>;
      expect(jsonEncode(sinHoras(d2['calendario'] as Map<String, dynamic>)), jsonEncode(sinHoras(d['calendario'] as Map<String, dynamic>)));
      List<String> ids(Map m, String k) => [for (final x in (m[k] as List)) '${(x as Map)['id']}']..sort();
      expect(ids(d2['trabajo'] as Map, 'jobs'), ids(d['trabajo'] as Map, 'jobs'));
      expect(ids(d2['gastos'] as Map, 'entries'), ids(d['gastos'] as Map, 'entries'));
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('un respaldo de Serie JB de antes (sin el Calendario) no toca el Calendario', (t) async {
      final viejo = jsonDecode(respaldo(registroInventado(), gastosInventados(), presupuestosInventados(), ca.Agenda()..cargar(null)).texto()) as Map<String, dynamic>..remove('calendario');
      final a = agendaCompleta();
      final antes = datosDe(a);
      final destino = respaldo(Registro(), Gastos(), Editor(), a);
      final ctx = await contexto(t);
      final hecho = destino.importarTextos(ctx, [jsonEncode(viejo)]);
      await t.pumpAndSettle();
      // (hay datos en el Calendario: pregunta; «Reemplazar todo» igual no lo toca)
      await t.tap(find.text('Reemplazar todo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      expect(datosDe(a), antes);
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('«Sumar» el mismo respaldo de Serie JB no duplica nada en el Calendario', (t) async {
      final a = agendaCompleta();
      final rs = respaldo(registroInventado(), gastosInventados(), presupuestosInventados(), a);
      final texto = rs.texto();
      final antes = datosDe(a);
      final ctx = await contexto(t);
      final hecho = rs.importarTextos(ctx, [texto]);
      await t.pumpAndSettle();
      await t.tap(find.text('Sumar a lo que tengo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entendido'));
      await t.pumpAndSettle();
      await hecho;
      expect(datosDe(a), antes);
      await t.pump(const Duration(seconds: 2));
    });

    test('un .json del Calendario suelto que entra por «Importar» de la pantalla general va al Calendario', () {
      // (lo resuelve leerRespaldoSerie: no es de Serie JB → se toma como de la sección)
      final texto = agendaCompleta().respaldoTexto();
      expect(leerRespaldoSerie(jsonDecode(texto)), isNull);
      expect((jsonDecode(texto) as Map)['type'], ca.tipoRespaldo);
    });
  });
}
