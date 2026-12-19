// Ayuda para las pruebas: una agenda con datos INVENTADOS alrededor de un «hoy» fijo y las
// fuentes de verdad (Inter y los íconos) para que las capturas se vean como en la app.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:serie_jb/calendario/app.dart';
import 'package:serie_jb/calendario/datos/agenda.dart';
import 'package:serie_jb/calendario/datos/modelo.dart';
import 'package:serie_jb/calendario/datos/recordatorios.dart';
import 'package:serie_jb/calendario/datos/red.dart';
import 'package:serie_jb/calendario/datos/sistema.dart';
import 'package:serie_jb/calendario/ui/alerta.dart';

/// Para las pruebas: la sección Calendario SOLA, como la arma el marco de Serie JB (un
/// MaterialApp en español con la sección adentro y los avisos grandes encima). Reemplaza a la
/// CalendarioApp de la app suelta, así las pruebas copiadas de Calendario JB quedan iguales.
class CalendarioApp extends StatefulWidget {
  const CalendarioApp({super.key, required this.agenda, this.sincro, this.recordatorios, this.sistema, this.ahora, this.intro = false});
  final Agenda agenda;
  final Sincronizador? sincro;
  final Recordatorios? recordatorios;
  final Sistema? sistema;
  final DateTime? ahora;
  final bool intro;
  @override
  State<CalendarioApp> createState() => _CalendarioAppState();
}

class _CalendarioAppState extends State<CalendarioApp> {
  final _nav = GlobalKey<NavigatorState>();
  final _avisos = ValueNotifier<List<Aviso>>([]);

  @override
  void dispose() {
    _avisos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('es', 'AR'),
        supportedLocales: const [Locale('es', 'AR'), Locale('es')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        // (como en el marco: la sección va en el builder, ENCIMA del Navigator de la app, así sus
        //  ventanas se abren en el Navigator propio de la sección, con su tema y sus carteles)
        home: const SizedBox.shrink(),
        builder: (c, _) => Stack(children: [
          SeccionCalendario(agenda: widget.agenda, sincro: widget.sincro, recordatorios: widget.recordatorios, sistema: widget.sistema, nav: _nav, intro: widget.intro, ahora: widget.ahora),
          Alertas(avisos: _avisos),
        ]),
      );
}

/// El «hoy» de las pruebas: viernes 18 de diciembre de 2026, 11:30.
final hoyPrueba = DateTime(2026, 12, 18, 11, 30);

String diaPrueba(int n) => isoDia(DateTime(hoyPrueba.year, hoyPrueba.month, hoyPrueba.day + n));

Future<void> cargarFuentes() async {
  final inter = FontLoader('Inter');
  for (final w in [400, 500, 600, 700, 800]) {
    inter.addFont(rootBundle.load('assets/fuentes/Inter-$w.ttf'));
  }
  await inter.load();
  final iconos = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await iconos.load();
}

/// Una agenda de prueba (todo inventado), sin archivo.
Agenda agendaInventada({String tema = 'light', bool conPasado = true}) {
  final a = Agenda()..cargar(null);
  a.modoTema = tema;
  void ev(Evento e) => a.eventos[e.id] = e;
  ev(Evento(id: 't1', tipo: TipoEvento.trabajo, titulo: 'Cambiar tablero principal', fecha: diaPrueba(0), horaInicio: '14:00', horaFin: '18:00', calle: 'Av. Siempreviva', altura: '742', contacto: 'Cliente Prueba', telefono: '11 5555-0000', importe: 180000));
  ev(Evento(id: 't2', tipo: TipoEvento.trabajo, titulo: 'Instalar 4 tomas y 2 bocas', fecha: diaPrueba(1), horaInicio: '09:00', horaFin: '13:00', calle: 'Calle Falsa', altura: '123', contacto: 'Ana Ejemplo', importe: 95000, avisos: [60, 1440]));
  ev(Evento(id: 't3', tipo: TipoEvento.trabajo, titulo: 'Cableado de cocina', fecha: diaPrueba(5), horaInicio: '08:00', horaFin: '16:00', calle: 'Av. Siempreviva', altura: '742', importe: 240000));
  ev(Evento(id: 't4', tipo: TipoEvento.trabajo, titulo: 'Puesta a tierra', fecha: diaPrueba(12), horaInicio: '10:00', horaFin: '12:00', calle: 'Pasaje Inventado', altura: '88'));
  ev(Evento(id: 'p1', tipo: TipoEvento.personal, titulo: 'Turno del auto', fecha: diaPrueba(2), horaInicio: '08:30'));
  ev(Evento(id: 'p2', tipo: TipoEvento.personal, titulo: 'Cena de fin de año', fecha: diaPrueba(13), horaInicio: '21:00', calle: 'Calle Ejemplo', altura: '400'));
  ev(Evento(id: 'c1', tipo: TipoEvento.cumple, titulo: 'Primo de prueba', fecha: '1990-12-22', repetir: Repetir.anual, anioNacimiento: 1990, avisos: [0]));
  ev(Evento(id: 'c2', tipo: TipoEvento.cumple, titulo: 'Amiga inventada', fecha: '1995-01-04', repetir: Repetir.anual, avisos: [1440]));
  ev(Evento(id: 'r1', tipo: TipoEvento.recordatorio, titulo: 'Pagar la luz', fecha: diaPrueba(3), horaInicio: '10:00', avisos: [0]));
  ev(Evento(id: 'r2', tipo: TipoEvento.recordatorio, titulo: 'Comprar cable 2,5 mm', fecha: diaPrueba(-4), horaInicio: '', repetir: Repetir.semanal));
  if (conPasado) {
    ev(Evento(id: 'v1', tipo: TipoEvento.trabajo, titulo: 'Revisión de disyuntor', fecha: diaPrueba(-1), horaInicio: '10:00', horaFin: '11:00', calle: 'Calle Inventada', altura: '50', contacto: 'Vecino Prueba', importe: 30000));
    ev(Evento(id: 'v2', tipo: TipoEvento.trabajo, titulo: 'Cambiar luminarias', fecha: diaPrueba(-3), horaInicio: '15:00', horaFin: '17:00', calle: 'Calle Falsa', altura: '123', importe: 60000));
  }
  for (final e in a.eventos.values.toList()) {
    a.aprenderDe(e);
  }
  a.hechos.add(Hecho(titulo: 'Tomacorrientes del living', fecha: diaPrueba(-6), lugar: 'Calle Falsa 123', contacto: 'Ana Ejemplo', cobro: 45000));
  a.hechos.add(Hecho(titulo: 'Reparar corto en baño', fecha: diaPrueba(-9), lugar: 'Pasaje Inventado 88', cobro: 25000, cobrado: false));
  a.refrescarMarcas();
  return a;
}
