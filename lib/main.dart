// =====================================================================================
//  SERIE JB (TRABAJO) — Javier Boccanera · una sola app para Windows y Android
// =====================================================================================
//  QUÉ ES
//    Las cuatro apps del día a día de trabajo de Javier juntas en UNA sola aplicación:
//      · Registro de Trabajo JB   (jornadas, entornos Tío José / Papá (Luis) / Trabajos Propios,
//                                  cobros, contactos, lugares, PDF, IA);
//      · Registro de Gastos JB    (gastos e ingresos personales, categorías, PDF, IA);
//      · Presupuestos JB          (presupuestos de electricista, PDF para el cliente, IA);
//      · Calendario JB            (dic 2026: la agenda de trabajos y lo personal, feriados de
//                                  Argentina, cumpleaños, avisos con alarma, widget del celular,
//                                  Gemini / Google Calendar, IA).
//    Cada sección es EXACTAMENTE la app suelta (mismo código, misma pantalla, mismos entornos);
//    lo nuevo es lo que las une: una instalación, una ventana, una pantalla general y un acceso
//    directo por sección.
//
//  CÓMO SE ABRE
//    · «Serie JB (Trabajo)» → la pantalla general (lib/serie/inicio_serie.dart).
//    · El acceso directo de una sección → directo a esa sección:
//        PC:      el instalador crea un acceso por sección que abre la app con «--seccion=gastos»
//                 (windows/installer/serie.iss). Si la app ya estaba abierta, windows/runner/main.cpp
//                 le pasa el pedido a esa ventana (WM_COPYDATA → canal «seriejb/abrir») y termina.
//        Android: cada sección tiene su ícono (un alias de la misma pantalla, AndroidManifest.xml);
//                 MainActivity.kt le dice a Dart con cuál se abrió (canal «seriejb/abrir»).
//    · Desinstalar Serie JB saca todo junto (es una sola app).
//
//  MAPA DEL CÓDIGO
//    lib/main.dart          arranque: una sola copia, datos de las cuatro secciones, ventana.
//    lib/serie/             lo de Serie JB:
//      marco.dart           la ventana (sin pestañas: se pasa con el menú ☰), la pantalla general y las
//                           cuatro secciones; guardar/cerrar, «atrás», tema del sistema.
//      inicio_serie.dart    la pantalla general (resumen del mes de cada sección).
//      secciones.dart       las secciones, por dónde se llega a cada una, links pendientes.
//      cambiar.dart         íconos de las secciones y la fila «Serie JB» del menú ☰ (celular).
//      rutas.dart           dónde guarda cada sección (%APPDATA%\Serie JB (Trabajo)\<sección>).
//      timbre.dart          «--salir» del instalador (y respaldo de «una sola copia»).
//    lib/trabajo/           el Registro de Trabajo (código de su app; app.dart = su raíz).
//    lib/gastos/            el Registro de Gastos (ídem).
//    lib/presupuestos/      Presupuestos (ídem).
//    lib/calendario/        Calendario JB (ídem; app.dart = su raíz). Su parte nativa de Android
//                           (widget, servicio «siempre activa», motor que queda vivo, Google
//                           Calendar) está en android/app/src/main/kotlin/.../seriejb/.
//                           CELULAR SIEMPRE ACTIVO: este main() puede correr SIN PANTALLA (al prender
//                           el celular arranca el servicio del Calendario): nada acá puede depender
//                           de que haya una ventana.
//    Lo que se les cambió a las apps al traerlas (y nada más):
//      · su carpeta de datos (datos/almacen.dart → lib/serie/rutas.dart): Serie JB arranca VACÍA y
//        nunca toca los datos de las apps sueltas;
//      · sus puertos, nombre en la red y esquema del QR de la sincronización (datos/red.dart):
//        propios de Serie JB, para no conectarse nunca con una app suelta;
//      · sus textos de ayuda de la sincronización (dicen «Serie JB»; sin «junto al reloj»);
//      · sus atajos de teclado no actúan con otra sección a la vista (ui/inicio.dart);
//      · la fila «Serie JB» arriba de su menú ☰, solo en el celular;
//      · la ruta de sus textos de la IA (assets/<sección>/).
//
//  REGLAS QUE NO SE DEBEN ROMPER
//    1. Las secciones se ven y funcionan IGUAL que sus apps sueltas: no se rediseñan acá.
//    2. Nada de datos reales en el repositorio: la app sale vacía; las pruebas usan datos inventados.
//    3. SEGUNDO PLANO (PC), pedido por Javier: Serie JB arranca con Windows sin ventana
//       («--escondida») y queda junto al reloj; la X guarda todo y la esconde ahí; se cierra del
//       todo con clic derecho en el ícono → «Salir». Ícono y menú: nativos, sin plugins
//       (windows/runner/flutter_window.cpp); en Dart: lib/serie/marco.dart («Segundo plano»).
//    3b. UN SOLO RESPALDO (.json) con las cuatro secciones: lib/serie/respaldo_serie.dart.
//    4. El AppId del instalador y la firma del APK no se cambian nunca (actualizar sin perder datos).
//    5. Nada de Mac / iPhone: solo Windows y Android.
// =====================================================================================

import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'calendario/datos/agenda.dart';
import 'calendario/datos/almacen.dart' as ac;
import 'calendario/datos/recordatorios.dart';
import 'calendario/datos/red.dart' as rc;
import 'calendario/datos/sistema.dart';
import 'calendario/datos/widget_inicio.dart';
import 'gastos/datos/almacen.dart' as ag;
import 'gastos/datos/gastos.dart';
import 'gastos/datos/red.dart' as rg;
import 'presupuestos/datos/almacen.dart' as ap;
import 'presupuestos/datos/editor.dart';
import 'presupuestos/datos/red.dart' as rp;
import 'serie/marco.dart';
import 'serie/resumen_launcher.dart';
import 'serie/rutas.dart';
import 'serie/secciones.dart';
import 'serie/carpetas.dart';
import 'serie/segundo_plano.dart';
import 'serie/timbre.dart';
import 'trabajo/datos/almacen.dart' as at;
import 'trabajo/datos/red.dart' as rt;
import 'trabajo/datos/registro.dart';

bool get _escritorio => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  var inicial = Seccion.deArgumentos(args) ?? Seccion.inicio;
  if (_escritorio) {
    // ¿ya hay una Serie JB abierta? → que se muestre en la sección pedida (o que salga) y esta
    // termina. (Normalmente ya lo resolvió windows/runner/main.cpp antes de llegar acá.)
    final salir = args.contains('--salir');
    final pedido = salir ? 'salir' : (inicial == Seccion.inicio ? 'mostrar' : 'seccion:${inicial.clave}');
    if (await tocarTimbre(pedido)) exit(0);
    if (salir) exit(0); // no había ninguna abierta
  }
  if (Platform.isAndroid) {
    // con qué ícono se abrió (la app general o el de una sección)…
    try {
      inicial = Seccion.deTexto(await canalSerie.invokeMethod<String>('inicial')) ?? inicial;
    } catch (_) {}
    // …o si la abrió el QR de la PC (link de la sincronización de una sección)
    try {
      final l = await AppLinks().getInitialLink();
      inicial = seccionDeLink(l) ?? inicial;
      // (el QR único de Serie JB: lo toma el marco al arrancar)
      if (l != null && l.scheme == 'seriejb') linkPendiente = l;
    } catch (_) {}
  }

  // Celular: sincronizar también con la app cerrada (lib/serie/segundo_plano.dart)
  await iniciarSegundoPlano();

  // Los datos de las cuatro secciones (cada una en su carpeta, como sus apps sueltas).
  final registro = Registro(almacen: await at.Almacen.delDispositivo())
    ..abrir()
    ..irAlMesDeHoy();
  final gastos = Gastos(almacen: await ag.Almacen.delDispositivo())..abrir();
  final editor = Editor(almacen: await ap.Almacen.delDispositivo())..abrir();
  final agenda = Agenda(almacen: await ac.Almacen.delDispositivo())..abrir();
  final prefs = PrefsSerie(await carpetaGeneral());
  // (cada sección recuerda su carpeta de respaldos / PDF: lib/serie/carpetas.dart)
  CarpetasRecordadas.archivo = '${prefs.carpeta}${Platform.pathSeparator}preferencias.json';

  if (_escritorio) {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    await windowManager.setTitle(nombreSerie);
    // (lo mínimo de las tres apps, 900 × 600, más la barra de título de Windows)
    await windowManager.setMinimumSize(const Size(900, 640));
    await _restaurarVentana(prefs);
  }

  // Sincronización PC ↔ celular por Wi-Fi de cada sección: viene apagada; si se activó, arranca.
  final sTrabajo = rt.Sincronizador(registro);
  final sGastos = rg.Sincronizador(gastos);
  final sPresupuestos = rp.Sincronizador(editor);
  final sCalendario = rc.Sincronizador(agenda);
  // Calendario: avisos (Android: notificaciones programadas; PC: globito + alarma + tarjeta),
  // el widget del celular y lo del sistema (siempre activa, Google Calendar / Gemini)
  final recordatorios = Recordatorios(agenda);
  final widgetInicio = WidgetInicio(agenda);
  final sistema = Sistema(agenda);
  runApp(SerieApp(
    registro: registro,
    gastos: gastos,
    editor: editor,
    prefs: prefs,
    inicial: inicial,
    escondida: _escritorio && args.contains('--escondida'),
    sincroTrabajo: sTrabajo,
    sincroGastos: sGastos,
    sincroPresupuestos: sPresupuestos,
    agenda: agenda,
    sincroCalendario: sCalendario,
    recordatorios: recordatorios,
    sistema: Sistema.disponible ? sistema : null,
  ));
  sTrabajo.iniciar();
  sGastos.iniciar();
  sPresupuestos.iniciar();
  // El Calendario entró después (dic 2026): si la sincronización ya estaba prendida, se prende
  // también la suya (en la PC abre su servidor, así el celular lo empareja al escanear el QR).
  sCalendario.iniciar().then((_) {
    if (sTrabajo.activa && !sCalendario.activa) sCalendario.activar(true);
  });
  recordatorios.iniciar();
  widgetInicio.iniciar();
  sistema.iniciar();
  // el resumen de solo lectura para Launcher JB (lib/serie/resumen_launcher.dart)
  ResumenLauncher(registro: registro, gastos: gastos, editor: editor, agenda: agenda).iniciar();
}

Future<void> _restaurarVentana(PrefsSerie prefs) async {
  final v = prefs.leerVentana();
  if (v != null && v['maximizada'] == false) {
    try {
      final b = Rect.fromLTWH((v['x'] as num).toDouble(), (v['y'] as num).toDouble(), (v['width'] as num).toDouble(), (v['height'] as num).toDouble());
      if (b.width >= 600 && b.height >= 400) {
        await windowManager.unmaximize();
        await windowManager.setBounds(b);
      }
    } catch (_) {}
  }
  // (si no, la ventana ya sale maximizada: ver windows/runner/win32_window.cpp)
}
