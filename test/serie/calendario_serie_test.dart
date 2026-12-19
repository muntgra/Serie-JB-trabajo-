// PRUEBAS DEL CALENDARIO ADENTRO DE SERIE JB (dic 2026): lo que lo une a las otras secciones.
//   · contactos y lugares en cadena Trabajo ↔ Presupuestos ↔ Calendario (frecuentes_calendario)
//   · el respaldo único lleva también el calendario y vuelve entero
//   · la sincronización única: el mismo código y el id del calendario en el QR («k»)
//   · «Lo hice» de un trabajo → la jornada que se propone anotar en Trabajo
//   · el link «seriejbcalendario://» abre la sección
// Datos INVENTADOS.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/datos/agenda.dart' as ca;
import 'package:serie_jb/calendario/datos/modelo.dart' as cm;
import 'package:serie_jb/calendario/datos/red.dart' as rc;
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/red.dart' as rg;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/frecuentes.dart';
import 'package:serie_jb/presupuestos/datos/red.dart' as rp;
import 'package:serie_jb/serie/calendario_serie.dart';
import 'package:serie_jb/serie/frecuentes_calendario.dart';
import 'package:serie_jb/serie/frecuentes_serie.dart';
import 'package:serie_jb/serie/marco.dart' show PrefsSerie;
import 'package:serie_jb/serie/respaldo_serie.dart';
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/serie/sincro_serie.dart';
import 'package:serie_jb/trabajo/datos/red.dart' as rt;
import 'package:serie_jb/trabajo/datos/registro.dart';

import '../calendario/ayuda.dart' show agendaInventada;
import 'ayuda_serie.dart';

void main() {
  group('contactos y lugares: Trabajo ↔ Presupuestos ↔ Calendario', () {
    test('lo nuevo en una punta llega a las otras dos, y lo borrado se borra en todas', () {
      final r = Registro()..cargar({'type': 'boccanera_backup_v2', 'jobs': []});
      final e = Editor();
      final a = ca.Agenda()..cargar(null);
      final fs = FrecuentesSerie(registro: r, editor: e)..iniciar();
      final fc = FrecuentesCalendario(editor: e, agenda: a)..iniciar();
      addTearDown(fs.dispose);
      addTearDown(fc.dispose);

      // nuevo en Trabajo → Presupuestos → Calendario
      r.guardarContacto(-1, nombre: 'Cliente Inventado', telefono: '11 0000-0101', descripcion: '', direcciones: const []);
      expect(e.contactos.any((x) => x.nombre == 'Cliente Inventado'), isTrue);
      expect(a.contactos.any((x) => x.nombre == 'Cliente Inventado'), isTrue);

      // nuevo en el Calendario (con email y depto) → Presupuestos → Trabajo
      a.guardarContacto(cm.Contacto(nombre: 'Vecina Prueba', telefono: '11 0000-0202', email: 'vecina@ejemplo.com', direcciones: [cm.Direccion(calle: 'Calle Falsa', altura: '123', depto: '2A')]));
      final enP = e.contactos.firstWhere((x) => x.nombre == 'Vecina Prueba');
      expect(enP.email, 'vecina@ejemplo.com');
      expect(enP.direcciones.single.depto, '2A');
      expect(r.contactoPorNombre('Vecina Prueba')?['phone'], '11 0000-0202');

      // lugar nuevo en el Calendario → los otros dos
      a.guardarLugar(cm.Lugar(calle: 'Pasaje Imaginario', altura: '55', notas: 'Portón gris'));
      expect(e.lugares.any((x) => x.calle == 'Pasaje Imaginario' && x.altura == '55'), isTrue);
      expect(r.lugares.any((x) => x['name'] == 'Pasaje Imaginario'), isTrue);

      // borrado en Presupuestos → se va del Calendario y de Trabajo
      e.eliminarContacto(e.contactos.firstWhere((x) => x.nombre == 'Cliente Inventado'));
      expect(a.contactos.any((x) => x.nombre == 'Cliente Inventado'), isFalse);
      expect(r.contactoPorNombre('Cliente Inventado'), isNull);

      // un solo contacto por nombre en todas
      for (final n in ['Vecina Prueba']) {
        expect(a.contactos.where((x) => normalFrec(x.nombre) == normalFrec(n)).length, 1);
        expect(e.contactos.where((x) => normalFrec(x.nombre) == normalFrec(n)).length, 1);
      }
    });

    test('al arrancar se unen sin borrar nada', () {
      final e = Editor()..guardarContacto(Contacto(nombre: 'Cliente Presupuesto', telefono: '11 0000-0303'));
      final a = ca.Agenda()..cargar(null);
      a.guardarContacto(cm.Contacto(nombre: 'Cliente Agenda', telefono: '11 0000-0404'));
      final fc = FrecuentesCalendario(editor: e, agenda: a)..iniciar();
      addTearDown(fc.dispose);
      expect(a.contactos.map((x) => x.nombre), containsAll(['Cliente Presupuesto', 'Cliente Agenda']));
      expect(e.contactos.map((x) => x.nombre), containsAll(['Cliente Presupuesto', 'Cliente Agenda']));
    });
  });

  test('el respaldo único lleva el calendario y vuelve entero', () {
    final carpeta = Directory.systemTemp.createTempSync('serie_prefs_');
    final a = agendaInventada();
    final rs = RespaldoSerie(registro: registroInventado(), gastos: gastosInventados(), editor: presupuestosInventados(), agenda: a, prefs: PrefsSerie(carpeta.path), contextoDe: (_) async => null);
    final d = jsonDecode(rs.texto()) as Map<String, dynamic>;
    expect((d['calendario'] as Map)['type'], ca.tipoRespaldo);
    final p = leerRespaldoSerie(d)!;
    expect(p.calendario, isNotNull);
    expect((p.calendario!['eventos'] as List).length, a.eventos.length);
    expect(p.resumen(), contains('calendario'));
  });

  test('un código y un QR para las cuatro secciones (el calendario va en «k»)', () {
    final s = SincroSerie(
      trabajo: rt.Sincronizador(Registro(), esServidor: true),
      gastos: rg.Sincronizador(Gastos(), esServidor: true),
      presupuestos: rp.Sincronizador(Editor(), esServidor: true),
      calendario: rc.Sincronizador(ca.Agenda()..cargar(null), esServidor: true),
    );
    addTearDown(s.dispose);
    final c = s.codigoComun();
    expect(s.calendario!.codigo, c);
    final u = Uri.parse(s.linkComun(['192.168.0.10']));
    expect(u.queryParameters['k'], s.calendario!.miId);
    expect(u.queryParameters['p'], s.presupuestos!.miId);
  });

  test('el link del calendario abre su sección', () {
    expect(seccionDeLink(Uri.parse('seriejbcalendario://conectar?c=123456')), Seccion.calendario);
  });

  test('«Lo hice» de un trabajo → la jornada para anotar en Trabajo', () {
    final e = cm.Evento(id: 'x1', tipo: cm.TipoEvento.trabajo, titulo: 'Cambiar <tablero>', fecha: '2026-12-18', horaInicio: '14:00', horaFin: '18:00', calle: 'Calle Falsa', altura: '123', contacto: 'Cliente Prueba', importe: 90000);
    final j = jornadaDesdeEvento(e, cobro: 80000, cobrado: false, nota: 'Faltó un térmico', entorno: 'Trabajos Propios');
    expect(j['profile'], 'Trabajos Propios');
    expect(j['date'], '2026-12-18');
    expect(j['startTime'], '14:00');
    expect(j['endTime'], '18:00');
    expect(j['income'], 80000);
    expect(j['location'], 'Calle Falsa');
    expect(j['altura'], '123');
    expect(j['contact'], 'Cliente Prueba');
    final html = j['description'] as String;
    expect(html, contains('&lt;tablero&gt;'), reason: 'el título va escapado');
    expect(html, contains('Faltó un térmico'));
    expect(html, contains('Quedaron debiendo'));
  });
}
