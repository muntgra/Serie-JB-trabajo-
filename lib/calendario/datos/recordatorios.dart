// =====================================================================================
//  RECORDATORIOS — que te avise antes de cada cosa
// =====================================================================================
//  Cada evento tiene sus avisos («1 hora antes», «1 día antes»...; los de todo el día avisan a
//  las 9:00). [Recordatorios.proximos] arma la lista de los próximos 30 días.
//  · CELULAR: se programan en Android (flutter_local_notifications) y llegan aunque la app esté
//    cerrada o el celular se reinicie. Se reprograma todo cada vez que cambia algo (hasta 60
//    avisos: los más cercanos). Si Android no deja «alarmas exactas», llegan igual pero pueden
//    demorar unos minutos (Ajustes lo explica y tiene el botón para permitirlas).
//  · PC: la app queda junto al reloj (arranca con Windows) y cada 30 segundos se fija si toca
//    avisar algo: muestra el globito de Windows (canal «calendariojb/bandeja», el runner) y,
//    con la ventana abierta, un cartel en la app.
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'agenda.dart';
import 'modelo.dart';

/// Un aviso para dar: cuándo, título y texto.
class Aviso {
  Aviso(this.cuando, this.titulo, this.texto, this.clave);
  final DateTime cuando;
  final String titulo, texto;
  /// «id del evento|día|minutos» (para no avisar dos veces lo mismo).
  final String clave;
}

/// «1 hora antes», «1 día antes»…
String textoAviso(int m) {
  if (m == 0) return 'A la hora';
  if (m < 60) return '$m minutos antes';
  if (m == 10080) return '1 semana antes';
  if (m % 1440 == 0) return m == 1440 ? '1 día antes' : '${m ~/ 1440} días antes';
  if (m % 60 == 0) return m == 60 ? '1 hora antes' : '${m ~/ 60} horas antes';
  return '${m ~/ 60} h ${m % 60} min antes';
}

/// Las opciones de aviso que se ofrecen.
const opcionesAviso = [0, 10, 30, 60, 120, 1440, 2880];

/// Los avisos de lo que es «para recordar» (cumpleaños, fechas): el mismo día (9:00) o antes.
const opcionesAvisoFecha = [0, 1440, 2880, 10080];

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

class Recordatorios {
  Recordatorios(this.agenda);
  final Agenda agenda;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _listo = false;
  Timer? _tProgramar, _tPc;
  DateTime _ultimaRevision = DateTime.now();
  final _dados = <String>{};
  // (Serie JB: el ícono junto al reloj es el de Serie JB; su runner hace el globito, la alarma y
  //  el titileo: windows/runner/flutter_window.cpp)
  static const _canalBandeja = MethodChannel('seriejb/bandeja');

  /// La app (PC) muestra el cartel en pantalla con esto.
  void Function(Aviso a)? alAvisar;

  /// Avisos de los próximos [dias] días, ordenados.
  static List<Aviso> proximos(Agenda agenda, {DateTime? ahora, int dias = 30}) {
    final h = ahora ?? DateTime.now();
    final out = <Aviso>[];
    for (final o in agenda.proximos(dias: dias, ahora: h.subtract(const Duration(days: 2)), conFeriados: false)) {
      final e = o.evento;
      if (e == null) continue;
      final base = e.todoElDia ? DateTime(o.dia.year, o.dia.month, o.dia.day, 9) : e.inicioEn(o.dia);
      // lo de la agenda avisa SIEMPRE a la hora, además de lo que se eligió
      final avisos = {...e.avisos, if (!e.permanente) 0}.toList()..sort((a, b) => b.compareTo(a));
      var perdido = false;
      for (final m in avisos) {
        var cuando = base.subtract(Duration(minutes: m));
        if (!cuando.isAfter(h.subtract(const Duration(minutes: 1)))) {
          // (se agendó tarde —por ejemplo para dentro de 20 minutos con aviso de «1 hora antes»—:
          // ese aviso ya pasó pero lo agendado no; se avisa enseguida, una sola vez)
          if (perdido || m == 0 || !base.isAfter(h) || e.modificado <= cuando.millisecondsSinceEpoch || h.millisecondsSinceEpoch - e.modificado > 120000) continue;
          perdido = true;
          cuando = h.add(const Duration(seconds: 3));
        }
        final cuandoTxt = e.todoElDia ? '${o.dia.day} ${_meses[o.dia.month - 1]}' : '${o.dia.day} ${_meses[o.dia.month - 1]} · ${e.horaInicio}${e.horaFin.isNotEmpty ? ' a ${e.horaFin}' : ''}';
        final titulo = switch (e.tipo) {
          TipoEvento.cumple => '🎂 ${o.titulo}',
          TipoEvento.fecha => '⭐ ${o.titulo}',
          TipoEvento.trabajo => '🔧 ${e.titulo}',
          _ => e.titulo,
        };
        final faltan = base.difference(cuando).inMinutes;
        final antes = m == 0 ? '' : (faltan >= 1440 ? (faltan ~/ 1440 == 1 ? 'Mañana' : 'En ${faltan ~/ 1440} días') : (faltan >= 60 ? 'En ${faltan ~/ 60} h${faltan % 60 > 0 ? ' ${faltan % 60} min' : ''}' : 'En $faltan min'));
        final t = [if (antes.isNotEmpty) antes, cuandoTxt, if (e.lugarTexto.isNotEmpty) e.lugarTexto, if (e.contacto.isNotEmpty) e.contacto].join(' · ');
        out.add(Aviso(cuando, m == 0 && !e.permanente ? '¡Ahora! $titulo' : titulo, t, '${e.id}|${isoDia(o.dia)}|$m'));
      }
    }
    out.sort((a, b) => a.cuando.compareTo(b.cuando));
    return out;
  }

  Future<void> iniciar() async {
    agenda.addListener(_cambio);
    if (Platform.isAndroid) {
      try {
        tzdata.initializeTimeZones();
        try {
          tz.setLocalLocation(tz.getLocation('America/Argentina/Buenos_Aires'));
        } catch (_) {}
        await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notificacion')));
        _listo = true;
        await programar();
        // (sin permiso, Android 13+ no muestra NADA: se pide al abrir, como hacen las apps de alarmas)
        unawaited(pedirPermiso());
      } catch (_) {}
    } else if (Platform.isWindows) {
      _ultimaRevision = DateTime.now();
      _tPc = Timer.periodic(const Duration(seconds: 30), (_) => _revisarPc());
    }
  }

  void dispose() {
    agenda.removeListener(_cambio);
    _tProgramar?.cancel();
    _tPc?.cancel();
  }

  void _cambio() {
    if (!Platform.isAndroid) return;
    _tProgramar?.cancel();
    _tProgramar = Timer(const Duration(seconds: 2), programar);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Pide permiso para mostrar avisos (Android 13+). true si quedó permitido.
  Future<bool> pedirPermiso() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> puedeExactas() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> pedirExactas() async {
    try {
      await _android?.requestExactAlarmsPermission();
      await programar();
    } catch (_) {}
  }

  /// Cómo suena un aviso en el celular (pedido de Javier: «que suene, vibre, de todo, mucho»):
  /// prioridad máxima, el SONIDO DE ALARMA del celular (no el de notificación), vibración larga,
  /// el sonido se REPITE hasta que se toca el aviso (FLAG_INSISTENT), luz, se ve con el celular
  /// bloqueado y enciende la pantalla (fullScreenIntent). Deja de insistir a los 10 minutos.
  /// (El canal es nuevo —«avisos_fuertes»—: Android no deja cambiar el sonido de un canal ya creado.)
  static NotificationDetails detallesFuertes({bool fuerte = true, String texto = ''}) => NotificationDetails(
        android: AndroidNotificationDetails(
          fuerte ? 'avisos_fuertes' : 'avisos_suaves',
          fuerte ? 'Avisos de la agenda (fuertes)' : 'Cumpleaños y fechas',
          channelDescription: fuerte ? 'Trabajos, citas y recordatorios: suenan como alarma y repiten hasta que los mirás' : 'Cumpleaños y fechas para recordar',
          importance: Importance.max,
          priority: Priority.max,
          channelBypassDnd: fuerte,
          playSound: true,
          sound: fuerte ? const UriAndroidNotificationSound('content://settings/system/alarm_alert') : null,
          audioAttributesUsage: fuerte ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
          enableVibration: true,
          vibrationPattern: Int64List.fromList(fuerte ? [0, 900, 500, 900, 500, 900, 500, 1400] : [0, 400, 250, 400]),
          enableLights: true,
          ledColor: const Color(0xFF2563EB),
          ledOnMs: 600,
          ledOffMs: 400,
          color: const Color(0xFF2563EB),
          category: fuerte ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.reminder,
          fullScreenIntent: fuerte,
          visibility: NotificationVisibility.public,
          ticker: 'Calendario JB',
          additionalFlags: fuerte ? Int32List.fromList([4]) : null, // 4 = FLAG_INSISTENT
          timeoutAfter: fuerte ? 10 * 60 * 1000 : null,
          styleInformation: texto.isEmpty ? null : BigTextStyleInformation(texto),
        ),
      );

  /// Reprograma todos los avisos del celular (cada uno por su lado: si uno falla, siguen los demás).
  Future<void> programar() async {
    if (!_listo) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
    final exactas = await puedeExactas();
    final l = proximos(agenda).take(60).toList();
    for (var i = 0; i < l.length; i++) {
      final a = l[i];
      final fuerte = !a.titulo.startsWith('🎂') && !a.titulo.startsWith('⭐');
      for (final modo in [if (exactas) AndroidScheduleMode.alarmClock, if (exactas) AndroidScheduleMode.exactAllowWhileIdle, AndroidScheduleMode.inexactAllowWhileIdle]) {
        try {
          await _plugin.zonedSchedule(
            id: i + 1,
            title: a.titulo,
            body: a.texto,
            scheduledDate: tz.TZDateTime.from(a.cuando, tz.local),
            notificationDetails: detallesFuertes(fuerte: fuerte, texto: a.texto),
            androidScheduleMode: modo,
          );
          break;
        } catch (_) {}
      }
    }
  }

  /// «Probar un aviso ahora» (Ajustes): para ver y escuchar cómo avisa.
  Future<void> probar() async {
    final a = Aviso(DateTime.now(), '¡Ahora! 🔧 Prueba de aviso', 'Así te va a avisar Calendario JB · Tocalo para que deje de sonar', 'prueba');
    if (Platform.isAndroid) {
      if (!_listo) return;
      await pedirPermiso();
      try {
        await _plugin.show(id: 999, title: a.titulo, body: a.texto, notificationDetails: detallesFuertes(texto: a.texto));
      } catch (_) {}
    } else {
      _darPc(a);
    }
  }

  void _darPc(Aviso a) {
    try {
      _canalBandeja.invokeMethod('aviso', {'titulo': a.titulo, 'texto': a.texto, 'fuerte': true});
      _canalBandeja.invokeMethod('alarma');
    } catch (_) {}
    alAvisar?.call(a);
  }

  /// PC: corta el sonido de la alarma (al tocar «Listo» en el aviso grande, o al minuto).
  static void callar() {
    try {
      _canalBandeja.invokeMethod('callar');
    } catch (_) {}
  }

  /// PC: ¿toca avisar algo desde la última vez que se miró?
  void _revisarPc() {
    final ahora = DateTime.now();
    final desde = _ultimaRevision;
    _ultimaRevision = ahora;
    for (final a in proximos(agenda, ahora: desde, dias: 2)) {
      if (a.cuando.isAfter(ahora)) break;
      if (!_dados.add(a.clave)) continue;
      _darPc(a);
    }
  }
}
