// PRUEBAS DEL «JUNTADOR» (lib/datos/sincro.dart) con presupuestos: lo que se carga en un aparato
// pasa al otro sin duplicar, lo eliminado no resucita (y queda en la papelera de los dos), lo
// cambiado en los dos queda lo más nuevo (la otra versión, al historial), un aparato recién
// instalado toma todo del otro, Mis datos viajan, y el resultado es el mismo de los dos lados.
// Solo datos inventados.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/presupuesto.dart';
import 'package:serie_jb/presupuestos/datos/sincro.dart';

import 'ayuda.dart';

void main() {
  /// Sincroniza a con b como lo hace la app (los dos quedan con el resultado).
  ResultadoFusion juntar(Editor a, Editor b, {int ultima = 0}) {
    final r = fusionar(jsonDecode(jsonEncode(a.estadoSincro())) as Map<String, dynamic>, jsonDecode(jsonEncode(b.estadoSincro())) as Map<String, dynamic>, ultimaSincro: ultima);
    a.aplicarEstadoSincro(jsonDecode(jsonEncode(r.estado)) as Map<String, dynamic>);
    b.aplicarEstadoSincro(jsonDecode(jsonEncode(r.estado)) as Map<String, dynamic>);
    return r;
  }

  String contenido(Editor e) => jsonEncode(([for (final x in e.lista) x.toJsonBase()]..sort((x, y) => '${x['id']}'.compareTo('${y['id']}'))));

  Future<void> tic() => Future<void>.delayed(const Duration(milliseconds: 3));

  test('mismos datos en los dos: no cambia nada ni se duplica', () {
    final a = baseDeEjemplo(), b = Editor();
    juntar(a, b);
    final r = juntar(a, b, ultima: DateTime.now().millisecondsSinceEpoch);
    expect(r.enA.hayAlgo || r.enB.hayAlgo, isFalse);
    expect(a.lista, hasLength(9));
    expect(contenido(a), contenido(b));
  });

  test('un aparato recién instalado toma todo (y Mis datos) sin aportar nada', () {
    final pc = baseDeEjemplo(), cel = Editor();
    expect(cel.virgen, isTrue);
    final r = juntar(cel, pc);
    expect(r.enB.hayAlgo, isFalse, reason: 'a la PC no le llega nada del celular vacío');
    expect(cel.lista, hasLength(9));
    expect(cel.misDatos['name'], 'Electricista de Ejemplo');
    expect(r.enA.texto(), contains('9 presupuestos nuevos'));
    expect(contenido(cel), contenido(pc));
  });

  test('nuevos en cada aparato, cambios y eliminados: quedan iguales; lo eliminado no resucita', () async {
    final a = baseDeEjemplo(), b = Editor();
    juntar(a, b);
    final ultima = DateTime.now().millisecondsSinceEpoch;
    await tic();
    a.sumar([Presupuesto.nuevo()..job['title'] = 'Nuevo en la PC']);
    b.sumar([Presupuesto.nuevo()..job['title'] = 'Nuevo en el celular']);
    final x = b.lista.firstWhere((p) => p.job['title'] == 'Cambio de tablero y disyuntor');
    b.cambiarEstado(x, 'terminado');
    final y = a.lista.firstWhere((p) => p.job['title'] == 'Iluminación del patio');
    a.eliminar(y);
    final r = juntar(a, b, ultima: ultima);
    expect(r.enA.movNuevos, 1);
    expect(r.enA.movActualizados, 1);
    expect(r.enB.movNuevos, 1);
    expect(r.enB.movBorrados, 1);
    expect(contenido(a), contenido(b));
    expect(a.lista.firstWhere((p) => p.id == x.id).estado, 'terminado');
    // lo eliminado queda en la papelera de los DOS (se puede recuperar desde cualquiera)
    expect(b.papelera.map((e) => e.p.id), [y.id]);
    // y no vuelve aunque se junte otra vez
    juntar(a, b, ultima: DateTime.now().millisecondsSinceEpoch);
    expect(a.lista.any((p) => p.id == y.id) || b.lista.any((p) => p.id == y.id), isFalse);
    // recuperarlo en uno lo recupera en los dos
    await tic();
    b.restaurar(y.id);
    juntar(a, b, ultima: DateTime.now().millisecondsSinceEpoch);
    expect(a.lista.any((p) => p.id == y.id), isTrue);
    // eliminar para siempre en uno: en los dos, sin contenido
    await tic();
    a.eliminar(a.lista.firstWhere((p) => p.id == y.id));
    await tic();
    a.eliminarDefinitivo(y.id);
    juntar(a, b, ultima: DateTime.now().millisecondsSinceEpoch);
    expect(b.enPapelera, 0);
    expect(b.borrados['p:${y.id}']?['purgado'], isTrue);
  });

  test('el mismo presupuesto cambiado en los dos: queda el más nuevo y la otra versión va al historial', () async {
    final a = baseDeEjemplo(), b = Editor();
    juntar(a, b);
    final ultima = DateTime.now().millisecondsSinceEpoch;
    await tic();
    final xa = a.lista.first;
    a.abrirPresupuesto(xa);
    xa.client['name'] = 'Versión A';
    a.cambio();
    await tic();
    final xb = b.lista.firstWhere((p) => p.id == xa.id);
    xb.client['name'] = 'Versión B';
    b.abrirPresupuesto(xb);
    b.cambio();
    final r = juntar(a, b, ultima: ultima);
    expect(r.conflictos, ['p:${xa.id}']);
    expect(a.lista.firstWhere((p) => p.id == xa.id).client['name'], 'Versión B');
    expect(a.historial.single['v']['client']['name'], 'Versión A');
    // el abierto en A cambió del otro lado: sigue abierto, con lo nuevo
    expect(a.actual?.client['name'], 'Versión B');
    expect(contenido(a), contenido(b));
  });

  test('Mis datos y las aclaraciones viajan; el tema y la carpeta de los PDF no', () async {
    final a = baseDeEjemplo(), b = Editor();
    juntar(a, b);
    final ultima = DateTime.now().millisecondsSinceEpoch;
    await tic();
    b.nuevo();
    b.p.me['phone'] = '11 9999-0000';
    b.cambioMisDatos();
    b.modoTema = 'dark';
    b.carpetaDestino = '/algun/lado';
    juntar(a, b, ultima: ultima);
    expect(a.misDatos['phone'], '11 9999-0000');
    expect(a.modoTema, 'light');
    expect(a.carpetaDestino, isNull);
    expect(jsonEncode(b.estadoSincro()), isNot(contains('algun/lado')));
  });

  test('un presupuesto nuevo todavía vacío no viaja, y no se pierde al sincronizar', () {
    final a = baseDeEjemplo(), b = Editor();
    final vacio = a.nuevo();
    expect(a.estadoSincro()['items'], isNot(contains('p:${vacio.id}')));
    juntar(a, b);
    expect(b.lista.any((p) => p.id == vacio.id), isFalse);
    expect(identical(a.actual, vacio), isTrue);
    expect(a.lista.contains(vacio), isTrue);
  });

  test('el resultado es el mismo calculado de cualquiera de los dos lados', () {
    final a = baseDeEjemplo(), b = Editor();
    b.sumar([Presupuesto.nuevo()..job['title'] = 'Del otro']);
    final ea = jsonDecode(jsonEncode(a.estadoSincro())) as Map<String, dynamic>, eb = jsonDecode(jsonEncode(b.estadoSincro())) as Map<String, dynamic>;
    final r1 = fusionar(ea, eb, ahora: 5), r2 = fusionar(eb, ea, ahora: 5);
    String canon(Map m) => jsonEncode(Map.fromEntries((m['items'] as Map).entries.toList()..sort((x, y) => '${x.key}'.compareTo('${y.key}'))));
    expect(canon(r1.estado), canon(r2.estado));
  });

  test('un estado raro o malicioso de la sincronización no rompe nada', () {
    final a = baseDeEjemplo();
    a.aplicarEstadoSincro({
      'items': {
        'p:../../x': {'m': 5, 'v': {'job': {'title': 'malo'}}},
        'p:bien': {'m': 'nada', 'v': {}},
        'otra': 7,
        'p:ok': {'m': 10, 'v': {'client': 5, 'items': 'no'}},
      },
      'borrados': 'basura',
      'historial': 3,
    });
    expect(a.lista.every((p) => idValido.hasMatch(p.id)), isTrue);
    expect(a.lista.where((p) => p.id == 'ok'), hasLength(1));
  });

  test('contactos y lugares viajan: lo nuevo, lo corregido y lo eliminado', () async {
    final a = baseDeEjemplo(), b = Editor();
    juntar(a, b);
    expect(b.contactos, hasLength(6));
    expect(b.lugares, hasLength(6));
    final ultima = DateTime.now().millisecondsSinceEpoch;
    await tic();
    final c = b.contactos.firstWhere((x) => x.nombre == 'Señor de Mentira');
    c.telefono = '11 1234-5678';
    b.guardarContacto(c);
    a.eliminarLugar(a.lugares.firstWhere((l) => l.calle == 'Diagonal Falsa'));
    final r = juntar(a, b, ultima: ultima);
    expect(r.enA.otrosActualizados, 1);
    expect(r.enB.otrosBorrados, 1);
    expect(a.contactos.firstWhere((x) => x.nombre == 'Señor de Mentira').telefono, '11 1234-5678');
    expect(b.lugares.any((l) => l.calle == 'Diagonal Falsa'), isFalse);
    expect(r.enA.texto(), contains('contactos'));
  });
}
