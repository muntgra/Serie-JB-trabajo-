// PRUEBA DE PUNTA A PUNTA DE LA SINCRONIZACIÓN ÚNICA (lib/serie/sincro_serie.dart), con la red de
// verdad (en esta misma máquina): una «PC» con las tres secciones atendiendo y un «celular» que se
// conecta con UN código, queda conectado en las TRES y recibe todo. Datos INVENTADOS.
//
// Es la prueba del problema que vio Javier: el celular se conectaba solo con una sección (al
// emparejarse la primera, la ventana de la PC armaba otro código para las tres y las otras dos ya
// no coincidían). Y el lector de QR rechazaba el QR único.
@Timeout(Duration(minutes: 3))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:serie_jb/gastos/datos/gastos.dart';
import 'package:serie_jb/gastos/datos/red.dart' as rg;
import 'package:serie_jb/presupuestos/datos/editor.dart';
import 'package:serie_jb/presupuestos/datos/red.dart' as rp;
import 'package:serie_jb/serie/secciones.dart';
import 'package:serie_jb/serie/sincro_serie.dart';
import 'package:serie_jb/trabajo/datos/red.dart' as rt;
import 'package:serie_jb/trabajo/datos/registro.dart';

import 'ayuda_serie.dart';

void main() {
  test('el QR único se reconoce y abre la pantalla general', () {
    final u = Uri.parse('seriejb://conectar?c=123456&ip=192.168.0.10&t=a&g=b&p=c');
    expect(esLinkSerie(u), isTrue);
    expect(seccionDeLink(u), Seccion.inicio);
    expect(esLinkSerie(Uri.parse('seriejbtrabajo://conectar?c=123456')), isFalse);
  });

  test('SEGURIDAD: un link solo lleva a direcciones de una red de casa (nunca a internet)', () async {
    for (final ip in ['192.168.0.10', '10.0.0.5', '172.16.3.4', '172.31.255.1']) {
      expect(SincroSerie.ipDeRedLocal(ip), isTrue, reason: ip);
    }
    for (final ip in ['8.8.8.8', '200.45.1.1', '172.32.0.1', '127.0.0.1', '169.254.1.1', 'evil.com', '192.168.1', '999.1.1.1', '']) {
      expect(SincroSerie.ipDeRedLocal(ip), isFalse, reason: ip);
    }
    expect(SincroSerie.nombreDeLink(Uri.parse('seriejb://conectar?c=123456&n=PC-Casa')), 'PC-Casa');
    // un link armado con una dirección de internet no intenta conectarse a ella
    final s = SincroSerie(trabajo: rt.Sincronizador(Registro()), gastos: rg.Sincronizador(Gastos()), presupuestos: rp.Sincronizador(Editor()));
    final r = await s.conectarConLink(Uri.parse('seriejb://conectar?c=123456&ip=8.8.8.8&t=zzz&n=Falsa'));
    expect(r, isNotNull);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('el código único no cambia cuando una sección se empareja (y se le vuelve a poner)', () {
    final s = SincroSerie(
      trabajo: rt.Sincronizador(Registro(), esServidor: true),
      gastos: rg.Sincronizador(Gastos(), esServidor: true),
      presupuestos: rp.Sincronizador(Editor(), esServidor: true),
    );
    addTearDown(s.dispose);
    final c = s.codigoComun();
    // la sección Trabajo «gasta» su código al emparejarse
    s.trabajo!.codigo = null;
    expect(s.codigoComun(), c, reason: 'el mismo código para las otras dos');
    expect(s.trabajo!.codigo, c);
    expect(s.gastos!.codigo, c);
    expect(s.presupuestos!.codigo, c);
    expect(s.codigoComun(nuevo: true), isNot(c));
  });

  test('PC y celular: un código, las TRES secciones conectadas y sincronizadas', () async {
    // la «PC», con datos
    final rPc = registroInventado(), gPc = gastosInventados(), ePc = presupuestosInventados();
    final pc = SincroSerie(
      trabajo: rt.Sincronizador(rPc, esServidor: true),
      gastos: rg.Sincronizador(gPc, esServidor: true),
      presupuestos: rp.Sincronizador(ePc, esServidor: true),
    );
    await pc.trabajo!.iniciar();
    await pc.gastos!.iniciar();
    await pc.presupuestos!.iniciar();
    await pc.activar(true);
    expect(pc.serviciosListos, isTrue, reason: 'las tres atienden');
    final codigo = pc.codigoComun();
    // el «celular», vacío
    final rCel = Registro(), gCel = Gastos(), eCel = Editor();
    final cel = SincroSerie(
      trabajo: rt.Sincronizador(rCel, esServidor: false),
      gastos: rg.Sincronizador(gCel, esServidor: false),
      presupuestos: rp.Sincronizador(eCel, esServidor: false),
    );
    await cel.trabajo!.iniciar();
    await cel.gastos!.iniciar();
    await cel.presupuestos!.iniciar();
    addTearDown(() async {
      await cel.activar(false);
      await pc.activar(false);
    });
    // la pantalla de la PC se redibuja cuando una sección se conecta (eso armaba otro código)
    pc.addListener(() => pc.codigoComun());
    final error = await cel.emparejar('127.0.0.1', codigo);
    expect(error, isNull);
    expect(cel.conectada, isTrue, reason: 'el celular quedó conectado en las tres');
    expect(pc.conectada, isTrue, reason: 'la PC ve al celular en las tres');
    // al conectarse, cada sección sincroniza sola: el celular recibe todo
    for (var i = 0; i < 100 && (rCel.jornadas.length < rPc.jornadas.length || gCel.entries.length < gPc.entries.length || eCel.lista.length < ePc.lista.length); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(rCel.jornadas.length, rPc.jornadas.length);
    expect(gCel.entries.length, gPc.entries.length);
    expect(eCel.lista.length, ePc.lista.length);
    expect(cel.estado, isNot(EstadoSerie.sinConectar));
    // un código equivocado no conecta
    final otro = SincroSerie(
      trabajo: rt.Sincronizador(Registro(), esServidor: false)..cargarConfig(),
      gastos: rg.Sincronizador(Gastos(), esServidor: false)..cargarConfig(),
      presupuestos: rp.Sincronizador(Editor(), esServidor: false)..cargarConfig(),
    );
    final mal = await otro.emparejar('127.0.0.1', codigo == '111111' ? '222222' : '111111');
    expect(mal, isNotNull);
    expect(otro.conectada, isFalse);
    // 5 equivocados (el de arriba y 4 más): la PC arma OTRO código (el anterior no se vuelve a poner)
    for (var i = 0; i < 4; i++) {
      expect(pc.codigoComun(), codigo, reason: 'hasta el 5.º intento sigue el mismo');
      await otro.emparejar('127.0.0.1', codigo == '111111' ? '222222' : '111111');
    }
    expect(pc.codigoComun(), isNot(codigo));
    expect(await otro.emparejar('127.0.0.1', codigo), isNotNull, reason: 'el código viejo ya no sirve');
  });
}
