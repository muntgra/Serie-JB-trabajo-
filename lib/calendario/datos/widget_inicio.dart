// =====================================================================================
//  WIDGET DEL CELULAR (pantalla de inicio de Android) — los datos
// =====================================================================================
//  El widget es NATIVO (android/.../WidgetCalendario.kt): el mes interactivo como el de Google
//  Calendar (‹ › para cambiar de mes, + para agendar, tocar un día abre la app ahí). Acá solo se
//  le dejan los datos («calendario_datos», en las preferencias que comparte home_widget):
//    {"domingo": true, "tema": "auto", "dias": {"2026-12-18": [["t", "Cambiar tablero"], …]}}
//  Tipos: t trabajo · p personal · c cumpleaños · r recordatorio · f feriado · e fecha especial.
//  Van desde 3 meses atrás hasta 13 meses adelante (para poder recorrer meses en el widget).
//  AL INSTANTE: cada cambio se manda a los 0,2 s (antes se juntaba 1,5 s y se dibujaba una
//  imagen). La medianoche, la hora del celular, etc. las maneja el widget solo.
//  También se guarda acá si la app tiene que arrancar «siempre activa» al prender el celular
//  (ArranqueReceiver.kt lee «siempre_activa»).
// =====================================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';

import 'agenda.dart';
import 'feriados.dart';
import 'modelo.dart';

class WidgetInicio {
  WidgetInicio(this.agenda);
  final Agenda agenda;
  Timer? _t;
  String _ultimo = '';

  void iniciar() {
    if (!Platform.isAndroid) return;
    agenda.addListener(_cambio);
    unawaited(actualizar());
    // cada minuto: lo que acaba de pasar se pone gris en el widget (y los meses que se pueden
    // recorrer van corriéndose). Solo se manda al widget si algo cambió.
    Timer.periodic(const Duration(minutes: 1), (_) => actualizar());
  }

  void _cambio() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 200), actualizar);
  }

  /// Los datos del widget (también los usan las pruebas).
  static Map<String, dynamic> datos(Agenda a, DateTime hoy) {
    final dias = <String, List<List<String>>>{};
    final desde = DateTime(hoy.year, hoy.month - 3, 1);
    final hasta = DateTime(hoy.year, hoy.month + 14, 0);
    for (var d = desde; !d.isAfter(hasta); d = DateTime(d.year, d.month, d.day + 1)) {
      final l = <List<String>>[];
      for (final o in a.delDia(d)) {
        final f = o.fija;
        if (f != null) {
          l.add([f.clase == ClaseFecha.especial ? 'e' : 'f', f.nombre]);
        } else {
          final e = o.evento!;
          // lo que ya pasó, en gris con un ✓ (WidgetCalendario.kt: tipo «x»)
          if (Agenda.yaPaso(o, hoy)) {
            l.add(['x', '✓ ${e.titulo}']);
            continue;
          }
          final tipo = switch (e.tipo) {
            TipoEvento.trabajo => 't',
            TipoEvento.personal => 'p',
            TipoEvento.cumple => 'c',
            TipoEvento.recordatorio => 'r',
            TipoEvento.fecha => 'a',
          };
          l.add([tipo, e.tipo == TipoEvento.cumple ? '🎂 ${e.titulo}' : (e.tipo == TipoEvento.fecha ? '⭐ ${e.titulo}' : e.titulo)]);
        }
      }
      if (l.isNotEmpty) dias[isoDia(d)] = l;
    }
    // «tema»: el de la app (light / dark / auto), para que el widget se vea igual
    return {'domingo': a.semanaDomingo, 'tema': a.modoTema, 'dias': dias};
  }

  Future<void> actualizar() async {
    if (!Platform.isAndroid) return;
    try {
      final texto = jsonEncode(datos(agenda, DateTime.now()));
      // (a la medianoche el widget se redibuja solo; acá solo si cambió algo)
      if (texto != _ultimo) {
        _ultimo = texto;
        await HomeWidget.saveWidgetData<String>('calendario_datos', texto);
        await HomeWidget.updateWidget(androidName: 'WidgetCalendario');
      }
      await HomeWidget.saveWidgetData<bool>('siempre_activa', agenda.siempreActiva);
    } catch (_) {}
  }
}
