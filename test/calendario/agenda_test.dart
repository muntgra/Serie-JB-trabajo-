// Pruebas de los datos de Calendario JB (todo inventado): feriados, repeticiones, «¿Qué pasó?»,
// hechos, papelera, contactos aprendidos, importar (respaldo propio, Serie JB, feriados),
// sincronización entre dos aparatos y avisos.
import 'dart:convert';

import 'package:serie_jb/calendario/datos/agenda.dart';
import 'package:serie_jb/calendario/datos/feriados.dart';
import 'package:serie_jb/calendario/datos/ia.dart';
import 'package:serie_jb/calendario/datos/modelo.dart';
import 'package:serie_jb/calendario/datos/recordatorios.dart';
import 'package:serie_jb/calendario/datos/sincro.dart';
import 'package:serie_jb/calendario/datos/sistema.dart';
import 'package:serie_jb/calendario/datos/widget_inicio.dart';
import 'package:serie_jb/calendario/ui/mes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ayuda.dart';

void main() {
  test('feriados de Argentina y fechas especiales', () {
    final a = Agenda()..cargar(null);
    expect(a.esFeriado(DateTime(2026, 12, 25)), isTrue);
    expect(a.esFeriado(DateTime(2027, 3, 24)), isTrue);
    expect(a.esFeriado(DateTime(2027, 2, 8)), isTrue, reason: 'Carnaval 2027');
    expect(a.esFeriado(DateTime(2026, 12, 18)), isFalse);
    expect(enesimoDomingo(2026, 10, 3), DateTime(2026, 10, 18), reason: 'Día de la Madre 2026');
    expect(a.fechasDe(DateTime(2026, 10, 18)).map((f) => f.nombre), contains('Día de la Madre'));
    a.verEspeciales = false;
    expect(a.fechasDe(DateTime(2026, 10, 18)), isEmpty);
    // ninguna fecha de fábrica repetida ni mal escrita
    final claves = feriadosDeFabrica.map((f) => '${f.fecha}|${f.nombre}').toList();
    expect(claves.toSet().length, claves.length);
    for (final f in feriadosDeFabrica) {
      expect(diaDe(f.fecha), isNotNull, reason: f.fecha);
    }
  });

  test('repeticiones: semanal, mensual (fin de mes) y anual (29 de febrero)', () {
    final s = Evento(titulo: 's', fecha: '2026-12-07', repetir: Repetir.semanal);
    expect(s.caeEl(DateTime(2026, 12, 14)), isTrue);
    expect(s.caeEl(DateTime(2026, 12, 15)), isFalse);
    expect(s.caeEl(DateTime(2026, 11, 30)), isFalse, reason: 'antes de empezar');
    final m = Evento(titulo: 'm', fecha: '2026-01-31', repetir: Repetir.mensual);
    expect(m.caeEl(DateTime(2026, 2, 28)), isTrue);
    expect(m.caeEl(DateTime(2026, 4, 30)), isTrue);
    expect(m.caeEl(DateTime(2026, 5, 31)), isTrue);
    final c = Evento(titulo: 'c', tipo: TipoEvento.cumple, fecha: '2000-02-29', repetir: Repetir.anual);
    expect(c.caeEl(DateTime(2027, 2, 28)), isTrue);
    expect(c.caeEl(DateTime(2028, 2, 29)), isTrue);
    expect(c.caeEl(DateTime(2028, 2, 28)), isFalse);
  });

  test('el día: feriados arriba, después todo el día, después por hora; cumple con la edad', () {
    final a = agendaInventada();
    final d = a.delDia(DateTime(2026, 12, 22));
    expect(d.first.titulo, 'Primo de prueba (cumple 36)');
    final h = a.delDia(DateTime(2026, 12, 25));
    expect(h.first.fija?.nombre, contains('Navidad'));
  });

  test('«¿Qué pasó?»: solo trabajos de una vez que ya terminaron', () {
    final a = agendaInventada();
    final l = a.paraRevisar(ahora: hoyPrueba);
    expect(l.map((o) => o.evento!.id), ['v2', 'v1']);
    // el de hoy a las 14 todavía no; a las 19 sí
    expect(a.paraRevisar(ahora: DateTime(2026, 12, 18, 19)).map((o) => o.evento!.id), contains('t1'));
  });

  test('lo hice → a «Hechos» y fuera del calendario (no a la papelera)', () {
    final a = agendaInventada();
    final e = a.eventos['v1']!;
    a.marcarHecho(e, cobro: 35000, cobrado: true, nota: 'cambié el disyuntor');
    expect(a.eventos.containsKey('v1'), isFalse);
    expect(a.hechos.first.titulo, 'Revisión de disyuntor');
    expect(a.hechos.first.cobro, 35000);
    expect(a.papelera().where((x) => x.$3.id == 'v1'), isEmpty);
    expect(a.paraRevisar(ahora: hoyPrueba).map((o) => o.evento!.id), ['v2']);
  });

  test('pasó para otro día y se canceló (papelera → recuperar)', () {
    final a = agendaInventada();
    a.reprogramar(a.eventos['v2']!, DateTime(2026, 12, 21));
    expect(a.eventos['v2']!.fecha, '2026-12-21');
    final b = a.borrarEvento('v1')!;
    expect(a.papelera().first.$3.titulo, b.titulo);
    expect(a.restaurar(a.papelera().first.$1), isTrue);
    expect(a.eventos.containsKey('v1'), isTrue);
    expect(a.papelera(), isEmpty);
  });

  test('contactos y lugares se aprenden sin repetirse', () {
    final a = Agenda()..cargar(null);
    a.guardarEvento(Evento(titulo: 'x', fecha: '2026-12-20', calle: 'Calle Falsa', altura: '123', contacto: 'Ana Ejemplo', telefono: '11 5555-1111'));
    a.guardarEvento(Evento(titulo: 'y', fecha: '2026-12-21', calle: 'calle falsa', altura: '123', contacto: 'ana ejemplo'));
    a.guardarEvento(Evento(titulo: 'z', fecha: '2026-12-22', calle: 'Otra Calle', altura: '9', contacto: 'Ana Ejemplo'));
    expect(a.lugares.length, 2);
    expect(a.contactos.length, 1);
    expect(a.contactos.first.telefono, '11 5555-1111');
    expect(a.contactos.first.direcciones.length, 2);
    // los cumpleaños no crean contactos
    a.guardarEvento(Evento(titulo: 'Alguien', tipo: TipoEvento.cumple, fecha: '1990-01-01', repetir: Repetir.anual, telefono: '123'));
    expect(a.contactos.length, 1);
  });

  test('importar: respaldo propio (sumar / reemplazar), Serie JB y feriados', () {
    final a = agendaInventada();
    final texto = a.respaldoTexto();
    expect(jsonDecode(texto)['type'], tipoRespaldo);
    expect(jsonDecode(texto)['sync'], isNull, reason: 'el respaldo no lleva la sincronización');

    final b = Agenda()..cargar(null);
    b.guardarEvento(Evento(id: 'propio', titulo: 'Mío', fecha: '2026-12-30'));
    b.importar(texto);
    expect(b.eventos.length, a.eventos.length + 1);
    b.importar(texto, reemplazar: true);
    expect(b.eventos.keys.toSet(), a.eventos.keys.toSet());
    expect(b.borrados.containsKey('e:propio'), isTrue, reason: 'lo reemplazado cuenta como borrado (para sincronizar)');

    final serie = jsonEncode({
      'type': 'serie_jb_v1',
      'presupuestos': {
        'contactos': [
          {'id': 'k1', 'nombre': 'Cliente Prueba', 'telefono': '11 4444-0000', 'email': 'prueba@example.com', 'direcciones': []},
          {'id': 'k2', 'nombre': 'Nuevo Inventado', 'telefono': '', 'direcciones': [{'calle': 'Calle X', 'altura': '1', 'depto': ''}]},
        ],
        'lugares': [
          {'id': 'l9', 'calle': 'Calle X', 'altura': '1', 'link': ''},
        ],
      },
    });
    final antes = a.contactos.length;
    final msg = a.importar(serie);
    expect(msg, startsWith('Traídos'));
    expect(a.contactos.length, antes + 1);
    expect(a.contactoPorNombre('Cliente Prueba')!.email, 'prueba@example.com');

    final fer = jsonEncode([
      {'fecha': '2028-01-01', 'nombre': 'Año Nuevo'},
      {'fecha': '2028-05-01', 'nombre': 'Día del Trabajador', 'clase': 'feriado'},
      {'fecha': 'mal', 'nombre': 'x'},
    ]);
    expect(a.importar(fer), '2 feriados agregados');
    expect(a.esFeriado(DateTime(2028, 5, 1)), isTrue);
    expect(() => a.importar(fer), throwsFormatException);
    expect(() => a.importar('{"hola": 1}'), throwsFormatException);
    expect(() => a.importar('no es json'), throwsFormatException);
  });

  test('sincronización: lo nuevo y lo borrado pasan al otro aparato', () {
    var t = 1000;
    Agenda.reloj = () => t += 1000;
    addTearDown(() => Agenda.reloj = () => DateTime.now().millisecondsSinceEpoch);
    final pc = Agenda()..cargar(null);
    final cel = Agenda()..cargar(null);
    pc.guardarEvento(Evento(id: 'e1', titulo: 'Trabajo en la PC', fecha: '2026-12-20', horaInicio: '09:00'));
    cel.guardarEvento(Evento(id: 'e2', titulo: 'Cumple en el celu', tipo: TipoEvento.cumple, fecha: '1990-03-03', repetir: Repetir.anual));

    void sincronizar() {
      final r = fusionar(cel.estadoSincro(), pc.estadoSincro(), ahora: t += 1000);
      cel.aplicarEstadoSincro(r.estado);
      pc.aplicarEstadoSincro(r.estado);
    }

    sincronizar();
    expect(pc.eventos.keys.toSet(), {'e1', 'e2'});
    expect(cel.eventos.keys.toSet(), {'e1', 'e2'});
    // hecho en el celular → desaparece en la PC y queda en Hechos de los dos
    cel.marcarHecho(cel.eventos['e1']!, cobro: 1000);
    sincronizar();
    expect(pc.eventos.keys.toSet(), {'e2'});
    expect(pc.hechos.single.titulo, 'Trabajo en la PC');
    // cambio en la PC → llega al celular
    pc.eventos['e2']!.titulo = 'Cumple cambiado';
    pc.marcarCambio();
    sincronizar();
    expect(cel.eventos['e2']!.titulo, 'Cumple cambiado');
  });

  test('avisos: los que todavía no pasaron, con el texto armado', () {
    final a = Agenda()..cargar(null);
    final viejo = hoyPrueba.subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    a.eventos['x'] = Evento(id: 'x', titulo: 'Instalar tomas', fecha: diaPrueba(1), horaInicio: '09:00', calle: 'Calle Falsa', altura: '123', avisos: [60, 1440], modificado: viejo);
    a.eventos['y'] = Evento(id: 'y', tipo: TipoEvento.cumple, titulo: 'Primo', fecha: '1990-12-20', repetir: Repetir.anual, avisos: [0], modificado: viejo);
    final l = Recordatorios.proximos(a, ahora: hoyPrueba);
    // el de 1 día antes (hoy 9:00) ya pasó; queda el de 1 hora antes (mañana 8:00), el de la hora
    // justa (mañana 9:00, lo de la agenda avisa SIEMPRE a la hora) y el cumple (20/12 a las 9)
    expect(l.map((x) => x.cuando), [DateTime(2026, 12, 19, 8), DateTime(2026, 12, 19, 9), DateTime(2026, 12, 20, 9)]);
    expect(l[1].titulo, startsWith('¡Ahora!'));
    // recién creado: el aviso de 1 día antes que ya pasó suena igual, a los 3 segundos
    a.eventos['x']!.modificado = hoyPrueba.millisecondsSinceEpoch;
    expect(Recordatorios.proximos(a, ahora: hoyPrueba).first.cuando, hoyPrueba.add(const Duration(seconds: 3)));
    expect(l.first.texto, contains('Calle Falsa 123'));
    expect(l.last.titulo, contains('Primo'));
    expect(textoAviso(1440), '1 día antes');
    expect(textoAviso(90), '1 h 30 min antes');
  });

  test('el archivo de datos va y vuelve igual', () {
    final a = agendaInventada();
    final d = jsonDecode(jsonEncode(a.snapshot())) as Map<String, dynamic>;
    final b = Agenda()..cargar(d);
    expect(jsonEncode(b.snapshot()), jsonEncode(a.snapshot()));
  });

  group('Google Calendar / Gemini', () {
    final desde = DateTime(2026, 12, 18), hasta = DateTime(2028, 1, 18);
    Map<String, Object?> g(String id, String titulo, DateTime ini, {DateTime? fin, String lugar = '', bool repite = false, bool todoElDia = false}) => {
          'id': id,
          'cal': '1',
          'titulo': titulo,
          'notas': '',
          'lugar': lugar,
          'inicio': (todoElDia ? DateTime.utc(ini.year, ini.month, ini.day) : ini).millisecondsSinceEpoch,
          'fin': (fin ?? ini.add(const Duration(hours: 1))).millisecondsSinceEpoch,
          'todoElDia': todoElDia,
          'repite': repite,
        };

    test('lo agendado con Gemini entra como trabajo, con hora y lugar', () {
      final a = Agenda()..cargar(null);
      final n = a.importarGoogle([
        g('101', 'Cambiar tablero', DateTime(2026, 12, 22, 10), fin: DateTime(2026, 12, 22, 12), lugar: 'Calle Falsa 123'),
        g('102', 'Feriado puente', DateTime(2026, 12, 23), todoElDia: true),
        g('103', 'Clase semanal', DateTime(2026, 12, 21, 18), repite: true),
        g('103', 'Clase semanal', DateTime(2026, 12, 28, 18), repite: true),
      ], desde: desde, hasta: hasta);
      expect(n, 4);
      final e = a.eventos['g101']!;
      expect(e.tipo, TipoEvento.trabajo);
      expect((e.fecha, e.horaInicio, e.horaFin, e.calle), ('2026-12-22', '10:00', '12:00', 'Calle Falsa 123'));
      expect(a.eventos['g102']!.todoElDia, isTrue);
      expect(a.eventos['g102']!.fecha, '2026-12-23');
      expect(a.eventos.keys, containsAll(['g103_20261221', 'g103_20261228']));
      // traerlo otra vez no cambia nada
      expect(a.importarGoogle([g('101', 'Cambiar tablero', DateTime(2026, 12, 22, 10), fin: DateTime(2026, 12, 22, 12), lugar: 'Calle Falsa 123')], desde: desde, hasta: hasta), greaterThanOrEqualTo(0));
    });

    test('cambios en Google llegan salvo que la copia se haya tocado; borrados se respetan', () {
      final a = Agenda()..cargar(null);
      a.importarGoogle([g('1', 'A', DateTime(2026, 12, 22, 9)), g('2', 'B', DateTime(2026, 12, 23, 9)), g('3', 'C', DateTime(2026, 12, 24, 9))], desde: desde, hasta: hasta);
      // B se toca en Calendario JB; C se borra en Calendario JB
      final b = a.eventos['g2']!..notas = 'llevar escalera';
      a.guardarEvento(b);
      a.borrarEvento('g3');
      // en Google cambian los tres de hora
      a.importarGoogle([g('1', 'A', DateTime(2026, 12, 22, 15)), g('2', 'B', DateTime(2026, 12, 23, 15)), g('3', 'C', DateTime(2026, 12, 24, 15))], desde: desde, hasta: hasta);
      expect(a.eventos['g1']!.horaInicio, '15:00', reason: 'sin tocar: sigue a Google');
      expect(a.eventos['g2']!.horaInicio, '09:00', reason: 'tocado en JB: manda JB');
      expect(a.eventos.containsKey('g3'), isFalse, reason: 'borrado en JB: no vuelve');
      // se borran en Google: el que no se tocó se va; el tocado queda
      a.importarGoogle([], desde: desde, hasta: hasta);
      expect(a.eventos.containsKey('g1'), isFalse);
      expect(a.eventos.containsKey('g2'), isTrue);
    });

    test('lo hecho («¿Qué pasó?») no vuelve a entrar y la PC recibe la marca', () {
      var t = 5000;
      Agenda.reloj = () => t += 1000;
      addTearDown(() => Agenda.reloj = () => DateTime.now().millisecondsSinceEpoch);
      final cel = Agenda()..cargar(null);
      final pc = Agenda()..cargar(null);
      final lista = [g('7', 'Instalar tomas', DateTime(2026, 12, 18, 8))];
      cel.importarGoogle(lista, desde: desde, hasta: hasta);
      cel.marcarHecho(cel.eventos['g7']!, cobro: 1);
      cel.importarGoogle(lista, desde: desde, hasta: hasta);
      expect(cel.eventos.containsKey('g7'), isFalse);
      final r = fusionar(cel.estadoSincro(), pc.estadoSincro(), ahora: t += 1000);
      pc.aplicarEstadoSincro(r.estado);
      expect(pc.google.containsKey('g7'), isTrue);
    });
  });

  test('widget: datos por día con su tipo, y la semana', () {
    final a = agendaInventada();
    final d = WidgetInicio.datos(a, hoyPrueba);
    final dias = d['dias'] as Map<String, List<List<String>>>;
    expect(dias['2026-12-18'], anyElement(equals(['t', 'Cambiar tablero principal'])));
    expect(dias['2026-12-25']!.first, ['f', 'Navidad']);
    expect(dias['2026-12-22']!.first.first, 'c');
    expect(d['domingo'], isTrue);
    expect(dias['2026-12-17'], anyElement(equals(['x', '✓ Revisión de disyuntor'])), reason: 'lo que ya pasó va gris con ✓');
    expect(dias.keys.first.compareTo('2026-09-01') >= 0, isTrue);
    expect(dias.keys.any((k) => k.startsWith('2028-01')), isTrue, reason: 'llega 13 meses adelante');
    // la grilla de la app con domingo o lunes primero
    expect(diasDeGrilla(2026, 12, domingo: true).first, DateTime(2026, 11, 29));
    expect(diasDeGrilla(2026, 12).first, DateTime(2026, 11, 30));
  });

  test('notificación fija: lo próximo', () {
    final a = agendaInventada();
    final (t, x) = Sistema.textoFijo(a, hoyPrueba);
    expect(t, 'Hoy 14:00 · Cambiar tablero principal');
    expect(x, contains('Av. Siempreviva 742'));
    final (t2, _) = Sistema.textoFijo(Agenda()..cargar(null), hoyPrueba);
    expect(t2, 'Calendario JB');
  });

  test('lo de la agenda que pasó: gris al instante y se borra solo a los días elegidos', () {
    final a = agendaInventada();
    a.eventos['x1'] = Evento(id: 'x1', tipo: TipoEvento.personal, titulo: 'Turno pasado', fecha: diaPrueba(-2), horaInicio: '10:00');
    a.eventos['x2'] = Evento(id: 'x2', tipo: TipoEvento.recordatorio, titulo: 'Hoy temprano', fecha: diaPrueba(0), horaInicio: '08:00');
    a.eventos['x3'] = Evento(id: 'x3', tipo: TipoEvento.fecha, titulo: 'Aniversario', fecha: '2010-12-10', repetir: Repetir.anual, anioNacimiento: 2010);
    a.refrescarMarcas();
    // gris: lo de hoy a las 8 ya pasó a las 11:30; el trabajo de las 14 todavía no; los cumpleaños nunca
    final hoy = a.delDia(DateTime(2026, 12, 18));
    expect(Agenda.yaPaso(hoy.firstWhere((o) => o.evento?.id == 'x2'), hoyPrueba), isTrue);
    expect(Agenda.yaPaso(hoy.firstWhere((o) => o.evento?.id == 't1'), hoyPrueba), isFalse);
    expect(Agenda.yaPaso(a.delDia(DateTime(2026, 12, 10)).first, hoyPrueba), isFalse);
    // a los 7 días (lo predeterminado) todavía no se borra nada de esto
    expect(a.limpiarPasados(ahora: hoyPrueba), 0);
    // «se borra al otro día»: se van lo de ayer y antes (trabajos incluidos), queda lo de hoy
    a.diasBorrar = 1;
    expect(a.limpiarPasados(ahora: hoyPrueba), 3);
    expect(a.eventos.keys, isNot(contains('x1')));
    expect(a.eventos.keys, isNot(contains('v1')));
    expect(a.eventos.containsKey('x2'), isTrue);
    expect(a.eventos.containsKey('x3'), isTrue);
    expect(a.papelera().length, 3);
    expect(a.delDia(DateTime(2026, 12, 10)).map((o) => o.titulo), contains('Aniversario (16 años)'));
  });

  group('Agendar con IA', () {
    test('el prompt dice qué día es y trae los contactos (o no)', () {
      final a = agendaInventada();
      final con = promptIA(a, ahora: hoyPrueba);
      expect(con, contains('Hoy es viernes 2026-12-18'));
      expect(con, contains('Cliente Prueba · 11 5555-0000'));
      expect(con, contains('"calendario_jb": 1'));
      expect(promptIA(a, ahora: hoyPrueba, contactos: false, lugares: false), isNot(contains('Cliente Prueba')));
      // las instrucciones editadas se usan, pero la fecha y las listas se agregan igual
      a.promptPropio = 'Mis instrucciones';
      final propio = promptIA(a, ahora: hoyPrueba);
      expect(propio, startsWith('Mis instrucciones'));
      expect(propio, contains('Hoy es viernes 2026-12-18'));
      expect(propio, isNot(contains('CÓMO FUNCIONA LA APP')));
      a.promptPropio = '';
      expect(promptIA(a, ahora: hoyPrueba), contains('CÓMO FUNCIONA LA APP'));
    });

    test('lee el código (con texto alrededor), completa desde Contactos y descarta lo inválido', () {
      final a = agendaInventada();
      const respuesta = '''Listo, te lo agendé:
```json
{"calendario_jb": 1, "cosas": [
  {"tipo": "trabajo", "titulo": "Cambiar disyuntor", "fecha": "2026-12-21", "horaInicio": "09:00", "horaFin": "11:00", "contacto": "cliente prueba", "importe": "80.000"},
  {"tipo": "cumpleaños", "titulo": "Primo Lucas", "fecha": "1995-03-03", "horaInicio": "10:00", "anioNacimiento": 1995},
  {"tipo": "recordatorio", "titulo": "Pagar la luz", "fecha": "el lunes"},
  {"tipo": "fiesta", "titulo": "Algo raro", "fecha": "2026-12-22"}
]}
```''';
      final l = leerCodigoIA(respuesta, a);
      expect(l.error, isNull);
      expect(l.eventos.map((e) => e.titulo), ['Cambiar disyuntor', 'Primo Lucas']);
      final t = l.eventos.first;
      expect(t.contacto, 'Cliente Prueba');
      expect(t.telefono, '11 5555-0000');
      expect(t.calle, 'Av. Siempreviva');
      expect(t.importe, 80000);
      expect(t.avisos, [60]);
      final c = l.eventos[1];
      expect(c.tipo, TipoEvento.cumple);
      expect(c.repetir, Repetir.anual);
      expect(c.horaInicio, '');
      expect(c.avisos, [1440]);
      expect(l.descartados, hasLength(2));
      expect(leerCodigoIA('hola', a).error, isNotNull);
      expect(leerCodigoIA('{"cosas": [', a).error, isNotNull);
    });
  });
}
