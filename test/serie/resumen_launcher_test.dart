// El resumen de solo lectura para Launcher JB (lib/serie/resumen_launcher.dart). Datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/calendario/datos/agenda.dart' as ca;
import 'package:serie_jb/calendario/datos/modelo.dart' as cm;
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/serie/resumen_launcher.dart';
import 'package:serie_jb/trabajo/datos/registro.dart';

void main() {
  test('arma la agenda, lo último que tocaste, lo que falta cobrar, presupuestos sin respuesta y gastos', () {
    final ahora = DateTime(2026, 12, 23, 9, 40);
    final r = Registro()
      ..cargar({
        'type': 'boccanera_backup_v2',
        'jobs': [
          {'id': 'j1', 'date': '2026-12-22', 'profile': 'Trabajos Propios', 'income': 61000, 'createdAt': 1, 'updatedAt': ahora.millisecondsSinceEpoch - 600000},
          {'id': 'j2', 'date': '2026-12-20', 'profile': 'Trabajos Propios', 'createdAt': 1, 'updatedAt': 5},
        ],
      });
    final g = Gastos()
      ..cargar({
        'type': 'boccanera_gastos_v1',
        'cats': [
          {'id': 'c0', 'name': 'COMIDA', 'color': '#f97316'},
        ],
        'srcs': [
          {'id': 's0', 'name': 'TRABAJOS', 'color': '#3b82f6'},
        ],
        'entries': [
          {'id': 'g1', 'k': 'g', 'd': '2026-12-10', 'a': 8500, 't': 'Almuerzo inventado', 'c': 'c0'},
          {'id': 'g2', 'k': 'g', 'd': '2026-11-10', 'a': 10000, 't': 'Cena inventada', 'c': 'c0'},
        ],
      });
    final e = Editor();
    final p = e.nuevo()
      ..job['title'] = 'Tablero seccional'
      ..client['name'] = 'Clienta Inventada';
    p.estado = 'enviado';
    p.modificado = DateTime(2026, 12, 10).millisecondsSinceEpoch;
    final a = ca.Agenda()..cargar(null);
    a.guardarEvento(cm.Evento(titulo: 'Cambio de tablero', fecha: '2026-12-23', horaInicio: '10:00', calle: 'Calle Falsa', altura: '123', contacto: 'Clienta Inventada'));
    a.guardarEvento(cm.Evento(tipo: cm.TipoEvento.cumple, titulo: 'Primo Inventado', fecha: '1996-12-28', repetir: cm.Repetir.anual, anioNacimiento: 1996));

    final s = ResumenLauncher(registro: r, gastos: g, editor: e, agenda: a).armar(ahora);
    final hoy = (s['dias'] as Map)['2026-12-23'] as List;
    expect(hoy.any((x) => x['t'] == 't' && x['titulo'] == 'Cambio de tablero' && x['hora'] == '10:00' && x['donde'] == 'Calle Falsa 123'), isTrue);
    final dia28 = (s['dias'] as Map)['2026-12-28'] as List;
    expect(dia28.any((x) => x['t'] == 'c' && x['cumple'] == 30), isTrue);
    // feriado de Navidad
    expect(((s['dias'] as Map)['2026-12-25'] as List).any((x) => x['t'] == 'f'), isTrue);
    final ult = s['ultimos'] as List;
    expect(ult.any((x) => x['ir'] == 'jornada:j1' && '${x['detalle']}'.contains('61.000')), isTrue);
    expect(ult.any((x) => x['ir'] == 'presupuesto:${p.id}'), isTrue);
    expect(s['aCobrar'], 1);
    expect((s['sinRespuesta'] as List).single['titulo'], 'Tablero seccional');
    final gastos = s['gastos'] as Map;
    expect(gastos['2026-12']['total'], 8500);
    expect(gastos['2026-11']['porCat']['COMIDA'], 10000);
  });
}
