// =====================================================================================
//  CELULAR: SINCRONIZAR AUNQUE LA APP NO ESTÉ ABIERTA (Android WorkManager)
// =====================================================================================
//  El problema que tenía Javier: si la app del celular no estaba al frente, la PC no la «veía» y
//  no se sincronizaban. Con la app abierta todo es instantáneo (cada sección deja una «llamada en
//  espera» con la PC), pero Android congela las apps que quedan en el fondo. Para cubrir eso:
//
//   1. PERIÓDICO: con la sincronización activada y conectada, Android despierta Serie JB cada
//      ~15 minutos (lo mínimo que permite; él elige el momento exacto) SOLO si el celular está en
//      un Wi-Fi, y sincroniza las TRES secciones con la PC si la encuentra.
//   2. AL IRSE AL FONDO: además del último envío inmediato de cada sección, queda pedida una
//      vuelta extra a los ~2 minutos (por si en ese momento la PC no contestaba: dormida, Wi-Fi
//      que recién se conectaba…).
//   3. BUSCAR LA PC DE VERDAD: si la PC cambió de dirección (el router le dio otra) y el «grito»
//      por la red no llega (hay routers que lo bloquean), se recorre la red de la casa buscando
//      Serie JB ([SincroSerie.rescatar], lib/serie/sincro_serie.dart), con la app abierta o no.
//
//  Reglas para no pisar nada (como en las apps sueltas):
//   · Si la app está abierta (o se usó hace menos de 90 s: marca «en-uso» de cada sección, que el
//     marco renueva cada 30 s), la tarea no hace nada: la app abierta ya sincroniza sola.
//   · La tarea lee los archivos, sincroniza y guarda. Al volver la app al frente, si los archivos
//     cambiaron mientras tanto, cada sección los vuelve a leer (recargarSiCambioAfuera).
//   · Si se borraría mucho de golpe, NO lo hace: espera a que abras la app y lo confirmes.
// =====================================================================================

import 'dart:io';
import 'dart:ui';

import 'package:workmanager/workmanager.dart';

import '../calendario/datos/agenda.dart';
import '../calendario/datos/almacen.dart' as ac;
import '../calendario/datos/red.dart' as rc;
import '../gastos/datos/almacen.dart' as ag;
import '../gastos/datos/gastos.dart';
import '../gastos/datos/red.dart' as rg;
import '../presupuestos/datos/almacen.dart' as ap;
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/red.dart' as rp;
import '../trabajo/datos/almacen.dart' as at;
import '../trabajo/datos/red.dart' as rt;
import '../trabajo/datos/registro.dart';
import 'sincro_serie.dart';

const _periodica = 'serie-jb-sincronizar';
const _alIrse = 'serie-jb-sincronizar-al-irse';

@pragma('vm:entry-point')
void despachadorSegundoPlano() {
  Workmanager().executeTask((tarea, datos) async {
    DartPluginRegistrant.ensureInitialized();
    try {
      await sincronizarEnSegundoPlano();
    } catch (_) {}
    return true;
  });
}

/// Lo que hace la tarea: abrir las cuatro secciones, sincronizarlas y guardarlas.
Future<void> sincronizarEnSegundoPlano() async {
  final aT = await at.Almacen.delDispositivo(), aG = await ag.Almacen.delDispositivo(), aP = await ap.Almacen.delDispositivo();
  final aC = await ac.Almacen.delDispositivo();
  if (aT.enUsoReciente() || aG.enUsoReciente() || aP.enUsoReciente() || aC.enUsoReciente()) return;
  final registro = Registro(almacen: aT)..abrir();
  final gastos = Gastos(almacen: aG)..abrir();
  final editor = Editor(almacen: aP)..abrir();
  final agenda = Agenda(almacen: aC)..abrir();
  final s = SincroSerie(
    trabajo: rt.Sincronizador(registro, esServidor: false)..cargarConfig(),
    gastos: rg.Sincronizador(gastos, esServidor: false)..cargarConfig(),
    presupuestos: rp.Sincronizador(editor, esServidor: false)..cargarConfig(),
    calendario: rc.Sincronizador(agenda, esServidor: false)..cargarConfig(),
  );
  if (!s.activa || !s.conectada) return;
  await s.trabajo!.sincronizar(auto: true);
  await s.gastos!.sincronizar(auto: true);
  await s.presupuestos!.sincronizar(auto: true);
  if (s.calendario!.pares.isNotEmpty) await s.calendario!.sincronizar(auto: true);
  // ¿no la encontró? recorrer la red buscando la PC y probar otra vez
  if (s.noEncuentraLaPc && await s.rescatar()) {
    await s.trabajo!.sincronizar(auto: true);
    await s.gastos!.sincronizar(auto: true);
    await s.presupuestos!.sincronizar(auto: true);
    if (s.calendario!.pares.isNotEmpty) await s.calendario!.sincronizar(auto: true);
  }
  await Future.wait([registro.guardarAhora(), gastos.guardarAhora(), editor.guardarAhora(), agenda.guardarAhora()].map((f) => f.then((_) {}, onError: (_) {})));
}

/// Se llama una vez al abrir la app (solo Android).
Future<void> iniciarSegundoPlano() async {
  if (!Platform.isAndroid) return;
  try {
    await Workmanager().initialize(despachadorSegundoPlano);
  } catch (_) {}
}

/// Prende o apaga la sincronización periódica con la app cerrada.
Future<void> programarSegundoPlano(bool prender) async {
  if (!Platform.isAndroid) return;
  try {
    if (prender) {
      await Workmanager().registerPeriodicTask(
        _periodica,
        _periodica,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.unmetered),
      );
    } else {
      await Workmanager().cancelByUniqueName(_periodica);
      await Workmanager().cancelByUniqueName(_alIrse);
    }
  } catch (_) {}
}

/// La app se fue al fondo: una vuelta extra en un par de minutos.
Future<void> pedirVueltaAlIrse() async {
  if (!Platform.isAndroid) return;
  try {
    await Workmanager().registerOneOffTask(
      _alIrse,
      _alIrse,
      initialDelay: const Duration(minutes: 2),
      constraints: Constraints(networkType: NetworkType.unmetered),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  } catch (_) {}
}
