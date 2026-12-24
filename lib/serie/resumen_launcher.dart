// ═══════════════════════════════════════════════════════════════════════════════════════════════
//  RESUMEN PARA LAUNCHER JB (dic 2026, pedido de Javier: «que el Panel y el Calendario del launcher
//  muestren lo mismo que las imágenes»)
//
//  Launcher JB es una app APARTE (repo Launcher-JB). Para mostrar la agenda, «Lo último que
//  tocaste» y los avisos de «Para vos», Serie JB le deja un RESUMEN chico, de SOLO LECTURA:
//    · se guarda en las preferencias que comparte home_widget (clave «launcher_resumen»);
//    · lo entrega ResumenLauncher.kt (ContentProvider «com.boccanera.seriejb.resumen»), protegido
//      con un permiso de FIRMA: solo lo puede leer una app firmada con la misma llave que Serie JB
//      (Launcher JB). Ninguna otra app del celular lo ve;
//    · el launcher no puede cambiar nada: para editar, abre Serie JB en el lugar justo (extra «ir»
//      de MainActivity.kt: «jornada:<id>», «presupuesto:<id>», «movimiento:<id>»; el Calendario
//      usa los extras «dia» / «nuevo» de siempre, los del widget).
//
//  FORMATO (v 1). Fechas «AAAA-MM-DD», horas en milisegundos:
//    dias:         {"2026-12-23": [{t, titulo, hora, fin, donde, con}, …]}   de 1 mes atrás a 13
//                  adelante. t: t trabajo · p personal · c cumpleaños · r recordatorio · a fecha
//                  para recordar · f feriado · e fecha especial. «aviso»: tiene recordatorio.
//    ultimos:      hasta 8 cosas tocadas hace poco, de todas las secciones: {app, titulo, detalle,
//                  cuando, ir}
//    aCobrar:      jornadas sin cobrar (como el filtro de Trabajo)
//    sinRespuesta: presupuestos «Enviado» sin cambios hace 7 días o más: {id, titulo, cliente,
//                  total, enviado}
//    gastos:       {"2026-12": {"total": …, "porCat": {"COMIDA": …}, "porDia": {"23": …}}} de este
//                  mes y el anterior (para «gastaste X % menos que el mes pasado»).
//  Se rehace 0,5 s después de cada cambio en cualquier sección y cada 15 minutos (lo «de hoy»).
//  Nada de esto sale del celular.
// ═══════════════════════════════════════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../calendario/datos/agenda.dart';
import '../calendario/datos/feriados.dart';
import '../calendario/datos/modelo.dart';
import '../gastos/datos/gastos.dart';
import '../presupuestos/datos/editor.dart';
import '../presupuestos/datos/presupuesto.dart' show nombreEstado;
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show pesosRedondo;

class ResumenLauncher {
  ResumenLauncher({required this.registro, required this.gastos, required this.editor, required this.agenda});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  final Agenda agenda;

  Timer? _t, _cada;
  String _ultimo = '';

  void iniciar() {
    if (!Platform.isAndroid) return;
    final todo = Listenable.merge([registro, gastos, editor, agenda]);
    todo.addListener(() {
      _t?.cancel();
      _t = Timer(const Duration(milliseconds: 500), actualizar);
    });
    unawaited(actualizar());
    _cada = Timer.periodic(const Duration(minutes: 15), (_) => actualizar());
  }

  void dispose() {
    _t?.cancel();
    _cada?.cancel();
  }

  Future<void> actualizar() async {
    try {
      final texto = jsonEncode(armar(DateTime.now()));
      if (texto == _ultimo) return;
      _ultimo = texto;
      await HomeWidget.saveWidgetData<String>('launcher_resumen', texto);
    } catch (_) {}
  }

  static String _dia(Object? iso) {
    final p = '${iso ?? ''}'.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}' : '';
  }

  /// El resumen (también lo usan las pruebas).
  Map<String, dynamic> armar(DateTime ahora) {
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);

    // ── La agenda, día por día ──
    final dias = <String, List<Map<String, dynamic>>>{};
    final desde = DateTime(hoy.year, hoy.month - 1, 1), hasta = DateTime(hoy.year, hoy.month + 14, 0);
    for (var d = desde; !d.isAfter(hasta); d = DateTime(d.year, d.month, d.day + 1)) {
      final l = <Map<String, dynamic>>[];
      for (final o in agenda.delDia(d)) {
        final f = o.fija;
        if (f != null) {
          l.add({'t': f.clase == ClaseFecha.especial ? 'e' : 'f', 'titulo': f.nombre});
          continue;
        }
        final e = o.evento!;
        final donde = [e.calle.trim(), e.altura.trim()].where((x) => x.isNotEmpty).join(' ');
        l.add({
          't': switch (e.tipo) {
            TipoEvento.trabajo => 't',
            TipoEvento.personal => 'p',
            TipoEvento.cumple => 'c',
            TipoEvento.recordatorio => 'r',
            TipoEvento.fecha => 'a',
          },
          'titulo': o.titulo,
          if (e.horaInicio.isNotEmpty) 'hora': e.horaInicio,
          if (e.horaFin.isNotEmpty) 'fin': e.horaFin,
          if (donde.isNotEmpty) 'donde': donde,
          if (e.contacto.trim().isNotEmpty) 'con': e.contacto.trim(),
          if (e.tipo == TipoEvento.cumple && e.anioNacimiento > 0) 'cumple': d.year - e.anioNacimiento,
          'aviso': e.avisos.isNotEmpty,
        });
      }
      if (l.isNotEmpty) dias[isoDia(d)] = l;
    }

    // ── Lo último que tocaste (de todas las secciones) ──
    final ultimos = <Map<String, dynamic>>[];
    for (final j in registro.jornadas.values) {
      final cuando = (j['updatedAt'] as num?)?.toInt() ?? 0;
      if (cuando <= 0) continue;
      final ing = Registro.ingreso(j);
      final nueva = ((j['createdAt'] as num?)?.toInt() ?? 0) >= cuando - 2000;
      ultimos.add({
        'app': 'trabajo',
        'titulo': ['Jornada del ${_dia(j['date'])}', '${j['profile'] ?? ''}'.trim()].where((x) => x.isNotEmpty).join(' · '),
        'detalle': [nueva ? 'Nueva' : 'Editada', if (ing > 0) pesosRedondo(ing) else if (Registro.aCobrar(j)) 'a cobrar'].join(' · '),
        'cuando': cuando,
        'ir': 'jornada:${j['id']}',
      });
    }
    for (final p in editor.lista) {
      if (!p.tieneContenido) continue;
      final t = '${p.job['title'] ?? ''}'.trim(), c = '${p.client['name'] ?? ''}'.trim();
      ultimos.add({
        'app': 'presupuestos',
        'titulo': t.isNotEmpty ? 'Presupuesto «$t»' : (c.isNotEmpty ? 'Presupuesto para $c' : 'Presupuesto'),
        'detalle': [nombreEstado(p.estado), if (p.total > 0) pesosRedondo(p.total)].join(' · '),
        'cuando': p.modificado,
        'ir': 'presupuesto:${p.id}',
      });
    }
    for (final e in gastos.entries) {
      final cuando = gastos.marcas['m:${e['id']}'] ?? 0;
      if (cuando <= 0) continue;
      final ingreso = e['k'] == 'i';
      final txt = '${e['t'] ?? ''}'.trim();
      ultimos.add({
        'app': 'gastos',
        'titulo': txt.isNotEmpty ? txt : '${gastos.catOf('${e['k']}', e['c'])['name']}',
        'detalle': '${ingreso ? 'Ingreso' : 'Gasto'} · ${pesosRedondo(Gastos.monto(e))}',
        'cuando': cuando,
        'ir': 'movimiento:${e['id']}',
      });
    }
    for (final e in agenda.eventos.values) {
      if (e.modificado <= 0) continue;
      ultimos.add({
        'app': 'calendario',
        'titulo': e.titulo.trim().isEmpty ? e.tipo.nombre : e.titulo.trim(),
        'detalle': [e.tipo.nombre, _dia(e.fecha), if (e.horaInicio.isNotEmpty) e.horaInicio].join(' · '),
        'cuando': e.modificado,
        'ir': 'dia:${e.fecha}',
      });
    }
    ultimos.sort((a, b) => (b['cuando'] as int).compareTo(a['cuando'] as int));

    // ── Presupuestos enviados que siguen sin respuesta (7 días o más) ──
    final limite = ahora.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    final sinRespuesta = [
      for (final p in editor.lista)
        if (p.estado == 'enviado' && p.modificado <= limite)
          {
            'id': p.id,
            'titulo': '${p.job['title'] ?? ''}'.trim(),
            'cliente': '${p.client['name'] ?? ''}'.trim(),
            'total': p.total.round(),
            'enviado': p.modificado,
          }
    ]..sort((a, b) => (a['enviado'] as int).compareTo(b['enviado'] as int));

    // ── Gastos de este mes y del anterior ──
    String mes(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
    final este = mes(hoy), anterior = mes(DateTime(hoy.year, hoy.month - 1, 1));
    final meses = <String, Map<String, dynamic>>{};
    for (final e in gastos.entries) {
      if (e['k'] != 'g') continue;
      final d = '${e['d'] ?? ''}';
      if (d.length < 10) continue;
      final m = d.substring(0, 7);
      if (m != este && m != anterior) continue;
      final x = meses.putIfAbsent(m, () => {'total': 0.0, 'porCat': <String, double>{}, 'porDia': <String, double>{}});
      final a = Gastos.monto(e);
      final cat = '${gastos.catOf('g', e['c'])['name']}';
      x['total'] = (x['total'] as double) + a;
      final pc = x['porCat'] as Map<String, double>, pd = x['porDia'] as Map<String, double>;
      pc[cat] = (pc[cat] ?? 0) + a;
      final dia = '${int.tryParse(d.substring(8, 10)) ?? 0}';
      pd[dia] = (pd[dia] ?? 0) + a;
    }

    return {
      'v': 1,
      'generado': ahora.millisecondsSinceEpoch,
      'dias': dias,
      'ultimos': ultimos.take(8).toList(),
      'aCobrar': registro.todas.where(Registro.aCobrar).length,
      'sinRespuesta': sinRespuesta.take(5).toList(),
      'gastos': meses,
    };
  }
}
