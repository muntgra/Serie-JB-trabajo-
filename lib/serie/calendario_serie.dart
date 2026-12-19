// =====================================================================================
//  DEL CALENDARIO AL REGISTRO DE TRABAJO
// =====================================================================================
//  Cuando en el Calendario se contesta «¿Qué pasó? → Lo hice» con un TRABAJO, el marco ofrece
//  «Anotar en Trabajo»: abre «Nueva Jornada» YA LLENA con lo agendado (no la guarda: se revisa el
//  entorno, el horario y la forma de pago, y se guarda a mano). Es el mismo camino que «Presupuesto
//  aceptado → Anotar en Trabajo» (lib/serie/avisos_serie.dart, jornadaDesdePresupuesto): después,
//  al guardarla, sigue el aviso de siempre para anotar el cobro en Gastos.
// =====================================================================================

import '../calendario/datos/modelo.dart';

String _esc(String t) => t.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// La jornada (en el formato de Registro de Trabajo) de un trabajo hecho del Calendario.
Map<String, dynamic> jornadaDesdeEvento(Evento e, {required int cobro, required bool cobrado, String nota = '', required String entorno, String? hecho}) {
  final html = [
    '<p><b>${_esc(e.titulo)}</b></p>',
    if (e.notas.trim().isNotEmpty) '<p>${_esc(e.notas.trim()).replaceAll('\n', '<br>')}</p>',
    if (nota.trim().isNotEmpty) '<p>${_esc(nota.trim())}</p>',
    if (!cobrado && cobro > 0) '<p>Quedaron debiendo.</p>',
  ].join();
  return {
    'profile': entorno,
    'date': e.fecha,
    'status': 'Finalizado',
    'startTime': e.todoElDia ? '' : e.horaInicio,
    'endTime': e.todoElDia ? '' : e.horaFin,
    'income': cobro,
    'expense': 0,
    'noCharge': false,
    'description': html,
    'location': e.calle,
    'altura': e.altura,
    'contact': e.contacto,
    'destinations': [
      {
        'location': e.calle,
        'altura': e.altura,
        'mapLink': e.link,
        'contact': e.contacto,
        'type': '',
        'startTime': e.todoElDia ? '' : e.horaInicio,
        'endTime': e.todoElDia ? '' : e.horaFin,
        'description': '',
      },
    ],
    'warns': const <String>[],
    // (vínculo con el hecho del Calendario: lib/serie/vinculos.dart)
    if (hecho != null) 'hecho': hecho,
    // (el cartel de arriba del formulario: de dónde salió)
    'origen': 'Completada con el trabajo «${e.titulo}» del Calendario. Revisá el entorno, el horario y la forma de pago, y apretá «Guardar Jornada».',
  };
}
