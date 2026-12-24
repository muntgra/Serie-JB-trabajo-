// =====================================================================================
//  EL CELULAR (solo Android): siempre activa, batería, Google Calendar / Gemini y el widget
// =====================================================================================
//  · SIEMPRE ACTIVA: arranca el servicio con la notificación fija (ServicioCalendario.kt) y le
//    pone el texto con lo próximo («Hoy 14:00 · Cambiar tablero»). Se actualiza cada vez que
//    cambia algo y cada minuto (cuando algo ya pasó, muestra lo siguiente).
//  · GOOGLE CALENDAR / GEMINI: lo que agendás en Google Calendar (por ejemplo diciéndole a Gemini
//    «agendame el martes a las 10 cambiar el tablero») entra solo a Calendario JB: Android avisa
//    apenas cambia algo (Motor.kt → «calendarioCambio») y se trae con Agenda.importarGoogle.
//    Además se revisa al abrir la app y cada 15 minutos, por las dudas.
//  · WIDGET: tocar un día (o el +) abre la app ahí: queda en [pedido] hasta que la pantalla lo usa.
//  Canales: «calendariojb/sistema» (Motor.kt) y «calendariojb/actividad» (MainActivity.kt).
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'agenda.dart';
import 'modelo.dart';

/// Un calendario de Google del celular.
class CalendarioGoogle {
  CalendarioGoogle(this.id, this.nombre, this.cuenta, this.color, this.principal);
  final String id, nombre, cuenta;
  final int color;
  final bool principal;
}

/// Lo que pidió el widget: abrir tal día, y si hay que agendar.
class PedidoAbrir {
  PedidoAbrir(this.dia, this.nuevo);
  final DateTime? dia;
  final bool nuevo;
}

class Sistema {
  Sistema(this.agenda);
  final Agenda agenda;

  static const _c = MethodChannel('calendariojb/sistema');
  static const _act = MethodChannel('calendariojb/actividad');

  /// Lo que pidió el widget y la pantalla todavía no usó.
  final pedido = ValueNotifier<PedidoAbrir?>(null);
  /// Lo último que pasó con Google (para mostrarlo en Ajustes).
  final estadoGoogle = ValueNotifier<String?>(null);

  Timer? _tMinuto, _tGoogle, _tCambio;
  String _ultimoTexto = '';
  bool _trayendo = false;

  static bool get disponible => !kIsWeb && Platform.isAndroid;

  Future<void> iniciar() async {
    if (!disponible) return;
    _c.setMethodCallHandler((call) async {
      if (call.method == 'abrir') await _buscarPedido();
      if (call.method == 'calendarioCambio') unawaited(traerGoogle());
      return null;
    });
    agenda.addListener(_cambio);
    await _buscarPedido();
    if (agenda.siempreActiva) await iniciarServicio();
    _actualizarTexto();
    _tMinuto = Timer.periodic(const Duration(minutes: 1), (_) => _actualizarTexto());
    _tGoogle = Timer.periodic(const Duration(minutes: 15), (_) => traerGoogle());
    if (agenda.googleActivo) {
      await _c.invokeMethod('observarCalendario');
      unawaited(traerGoogle());
    }
  }

  void _cambio() {
    _tCambio?.cancel();
    _tCambio = Timer(const Duration(milliseconds: 400), _actualizarTexto);
  }

  Future<void> _buscarPedido() async {
    try {
      final m = await _c.invokeMethod<Map>('pendiente');
      if (m == null) return;
      pedido.value = PedidoAbrir(diaDe('${m['dia'] ?? ''}'), m['nuevo'] == true);
    } catch (_) {}
  }

  // ── Siempre activa ──
  Future<void> iniciarServicio() async {
    try {
      await _c.invokeMethod('iniciarServicio');
      _ultimoTexto = '';
      _actualizarTexto();
    } catch (_) {}
  }

  Future<void> detenerServicio() async {
    try {
      await _c.invokeMethod('detenerServicio');
    } catch (_) {}
  }

  /// El texto de la notificación fija: lo que viene.
  static (String, String) textoFijo(Agenda a, DateTime ahora) {
    final l = a.proximos(dias: 14, ahora: ahora, conFeriados: false).where((o) => o.evento != null).toList();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final deHoy = l.where((o) => o.dia == hoy).toList();
    String cuando(Ocurrencia o) {
      final n = o.dia.difference(hoy).inDays;
      final d = n == 0 ? 'Hoy' : (n == 1 ? 'Mañana' : '${['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'][o.dia.weekday - 1]} ${o.dia.day}');
      return o.evento!.todoElDia ? d : '$d ${o.evento!.horaInicio}';
    }

    if (l.isEmpty) return ('Calendario JB', 'Nada agendado en los próximos días');
    final p = l.first;
    final titulo = '${cuando(p)} · ${p.titulo}';
    final resto = deHoy.length > 1 ? 'Hoy: ${deHoy.length} cosas' : (deHoy.length == 1 && p.dia != hoy ? 'Hoy: ${deHoy.first.titulo}' : null);
    final lugar = p.evento!.lugarTexto;
    return (titulo, [if (lugar.isNotEmpty) lugar, ?resto, if (resto == null && l.length > 1) 'Después: ${cuando(l[1])} · ${l[1].titulo}'].join(' · '));
  }

  void _actualizarTexto() {
    if (!agenda.siempreActiva) return;
    final (t, x) = textoFijo(agenda, DateTime.now());
    final clave = '$t|$x';
    if (clave == _ultimoTexto) return;
    _ultimoTexto = clave;
    _c.invokeMethod('textoServicio', {'titulo': t, 'texto': x.isEmpty ? 'Calendario JB' : x}).catchError((_) => null);
  }

  // ── Batería ──
  Future<bool> bateriaLibre() async {
    try {
      return await _c.invokeMethod<bool>('bateriaLibre') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> pedirBateria() async {
    try {
      await _c.invokeMethod('pedirBateria');
    } catch (_) {}
  }

  // ── Inicio automático (Xiaomi, Huawei, Oppo, Vivo…: sin esto la marca no deja que la app vuelva
  //    a arrancar sola y la PC no la encuentra hasta que la abrís) ──
  /// «xiaomi redmi», «samsung samsung»… (fabricante y marca, en minúsculas).
  Future<String> fabricante() async {
    try {
      return (await _c.invokeMethod<String>('fabricante') ?? '').toLowerCase();
    } catch (_) {
      return '';
    }
  }

  /// Abre la pantalla de «Inicio automático» de la marca (o, si no la encuentra, la información de
  /// la app). true si abrió la pantalla propia de la marca.
  Future<bool> abrirAutoinicio() async {
    try {
      return await _c.invokeMethod<bool>('abrirAutoinicio') ?? false;
    } catch (_) {
      return false;
    }
  }

  // ── Google Calendar / Gemini ──
  Future<bool> pedirPermisoCalendario() async {
    try {
      return await _act.invokeMethod<bool>('pedirPermisoCalendario') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<CalendarioGoogle>> calendarios() async {
    try {
      final l = await _c.invokeMethod<List>('calendarios') ?? const [];
      return [
        for (final m in l)
          if (m is Map) CalendarioGoogle('${m['id']}', '${m['nombre']}', '${m['cuenta']}', (m['color'] as num? ?? 0).toInt(), m['principal'] == true),
      ];
    } catch (_) {
      return [];
    }
  }

  /// Activa (o apaga) lo de Google. Al activarlo pide el permiso y, si no se eligió ningún
  /// calendario todavía, usa los principales de cada cuenta (donde agenda Gemini).
  Future<String?> activarGoogle(bool si) async {
    if (!si) {
      agenda.cambiarGoogle(activo: false);
      return null;
    }
    if (!await pedirPermisoCalendario()) return 'Android no dio permiso para leer el calendario.';
    if (agenda.googleCalendarios.isEmpty) {
      final l = await calendarios();
      final principales = l.where((c) => c.principal && c.cuenta.contains('@')).map((c) => c.id).toList();
      agenda.cambiarGoogle(calendarios: principales.isNotEmpty ? principales : l.map((c) => c.id).toList());
    }
    agenda.cambiarGoogle(activo: true);
    try {
      await _c.invokeMethod('observarCalendario');
    } catch (_) {}
    return traerGoogle();
  }

  /// Trae lo de Google Calendar (de hoy a un año y un mes). Devuelve qué pasó, en palabras.
  Future<String?> traerGoogle() async {
    if (!disponible || !agenda.googleActivo || _trayendo) return null;
    _trayendo = true;
    try {
      final hoy = DateTime.now();
      final desde = DateTime(hoy.year, hoy.month, hoy.day);
      final hasta = DateTime(hoy.year + 1, hoy.month + 1, hoy.day);
      final l = await _c.invokeMethod<List>('eventos', {
        'calendarios': agenda.googleCalendarios,
        'desde': desde.millisecondsSinceEpoch,
        'hasta': hasta.millisecondsSinceEpoch,
      });
      if (l == null) {
        estadoGoogle.value = 'Falta el permiso para leer el calendario.';
        return estadoGoogle.value;
      }
      final n = agenda.importarGoogle([for (final m in l) if (m is Map) m], desde: desde, hasta: hasta);
      final hora = '${hoy.hour.toString().padLeft(2, '0')}:${hoy.minute.toString().padLeft(2, '0')}';
      estadoGoogle.value = n == 0 ? 'Al día (revisado a las $hora)' : '$n ${n == 1 ? 'cambio traído' : 'cambios traídos'} de Google a las $hora';
      return estadoGoogle.value;
    } catch (e) {
      estadoGoogle.value = 'No se pudo leer el calendario de Google.';
      return estadoGoogle.value;
    } finally {
      _trayendo = false;
    }
  }

  void dispose() {
    agenda.removeListener(_cambio);
    _tMinuto?.cancel();
    _tGoogle?.cancel();
    _tCambio?.cancel();
  }
}
