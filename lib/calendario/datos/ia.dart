// =====================================================================================
//  AGENDAR CON LA IA (Gestión y Datos → «Prompt para la IA» y «Pegar de la IA»; lib/ui/ia.dart)
// =====================================================================================
//  1) «Prompt para la IA» (lib/ui/ia.dart): las instrucciones (se ven y se pueden EDITAR, con
//     «Volver al original») + lo que la app agrega sola cada vez: la fecha de hoy y, si querés,
//     tus contactos y lugares. Se copia y se pega en un chat de IA (Claude, ChatGPT, Gemini…).
//  2) Le contás a la IA, como a una persona: «el lunes a las 9 tengo que ir a lo de Betty a
//     cambiar el tablero, cobro 80 mil» o «el 3 de marzo es el cumple de mi primo Lucas».
//  3) La IA contesta con un CÓDIGO (un bloque JSON «calendario_jb»). «Pegar de la IA» (en el panel
//     y en el pie de «Nuevo»): lo pegás, ves lo que va a agregar y confirmás. Si viene una sola cosa
//     y estabas en «Nuevo», completa el formulario para que lo revises y lo guardes vos.
//  Al leerlo se completa solo lo que falta desde Contactos y Lugares (teléfono, dirección) y se
//  valida todo con Evento.leer (fechas, horas, tipos): lo inválido se descarta con su motivo.
//  Formato del código (versión 1):
//    {"calendario_jb": 1, "cosas": [{"tipo": "trabajo", "titulo": "…", "fecha": "2026-12-21",
//      "horaInicio": "09:00", "horaFin": "13:00", "calle": "…", "altura": "…", "contacto": "…",
//      "telefono": "…", "importe": 80000, "notas": "…", "avisos": [60], "repetir": "nunca",
//      "anioNacimiento": 1990}]}
// =====================================================================================

import 'dart:convert';

import 'agenda.dart';
import 'modelo.dart';

String _dosDig(int n) => n.toString().padLeft(2, '0');

const _diasSemana = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// Las INSTRUCCIONES del prompt (la parte que se puede editar en «Prompt para la IA»; «Volver al
/// original» vuelve a este texto). La fecha de hoy y las listas NO van acá: las agrega
/// [contextoIA] cada vez que se copia, así nunca quedan viejas aunque edites las instrucciones.
const promptOriginalIA = """Sos el asistente de mi app «Calendario JB» (una agenda de trabajos y recordatorios; soy electricista en Buenos Aires, Argentina).

CÓMO FUNCIONA LA APP
- AGENDA (se borra sola unos días después de que pasa; avisa con alarma a la hora y en los avisos de antes):
  · "trabajo": una obra, instalación o presupuesto para ir a ver. Lleva dirección, cliente, teléfono e importe.
  · "personal": una cita o algo mío que no es trabajo (médico, trámite, salida).
  · "recordatorio": una cosa suelta a una hora ("llamar a…", "pagar la luz"). Sin dirección.
- PARA RECORDAR (no se borra nunca):
  · "cumple": cumpleaños. "titulo" = el nombre de la persona. Si sé el año de nacimiento, "anioNacimiento". Siempre "repetir": "anual" y sin hora.
  · "fecha": aniversario o fecha que vuelve cada año. "repetir": "anual".
  · También puede ser cualquier tipo de agenda con "repetir": "semanal", "mensual" o "anual".

LO QUE TENÉS QUE HACER
Te voy a contar lo que tengo que agendar, como se lo diría a una persona. Si falta algo importante (el día, por ejemplo) preguntame. Cuando lo tengas, respondé con un breve resumen y UN SOLO bloque de código ```json con exactamente este formato:
```json
{"calendario_jb": 1, "cosas": [
  {"tipo": "trabajo", "titulo": "Cambiar tablero principal", "fecha": "AAAA-MM-DD", "horaInicio": "09:00", "horaFin": "13:00",
   "calle": "Av. Siempreviva", "altura": "742 2°B", "contacto": "Nombre Apellido", "telefono": "11 1234-5678",
   "importe": 80000, "notas": "Llevar disyuntor de 40 A", "avisos": [60, 1440], "repetir": "nunca"}
]}
```
REGLAS
- "fecha" en formato AAAA-MM-DD; calculá bien los días ("el lunes", "pasado mañana") desde hoy (abajo te digo qué día es).
- Horas en 24 h "HH:MM". Si es todo el día o un cumpleaños, no pongas "horaInicio" ni "horaFin".
- "importe" en pesos, número entero sin puntos (80 mil = 80000). Solo si lo digo.
- "avisos": minutos ANTES para avisarme además de la hora justa (10, 30, 60, 120, 1440 = 1 día, 2880 = 2 días, 10080 = 1 semana). Si no digo nada, [60]; en cumpleaños [1440].
- "calle" sin el número; el número (y piso/depto) va en "altura".
- Usá los nombres de mis contactos y lugares tal como están abajo cuando sea la misma persona o dirección (la app completa el resto sola).
- No inventes datos que no te di: dejá afuera los campos que no sepas.
- Puede haber varias cosas en "cosas".

Si entendiste, contestá solo «Listo, ¿qué agendamos?».""";

/// La parte que se arma sola cada vez: qué día es hoy y (si están activadas) las listas.
String contextoIA(Agenda a, {required DateTime ahora, bool? contactos, bool? lugares}) {
  final hoy = '${_diasSemana[ahora.weekday - 1]} ${isoDia(ahora)} (${_dosDig(ahora.hour)}:${_dosDig(ahora.minute)})';
  final b = StringBuffer()
    ..writeln('DATOS DE HOY (los pone la app)')
    ..writeln('Hoy es $hoy, hora de Argentina.');
  if (contactos ?? a.iaContactos) {
    final l = [...a.contactos]..sort((x, y) => x.nombre.toLowerCase().compareTo(y.nombre.toLowerCase()));
    if (l.isNotEmpty) {
      b
        ..writeln()
        ..writeln('MIS CONTACTOS')
        ..writeln([
          for (final c in l.take(300))
            '- ${c.nombre}${c.telefono.isNotEmpty ? ' · ${c.telefono}' : ''}${c.direcciones.isNotEmpty ? ' · ${c.direcciones.map((d) => d.texto).join(' / ')}' : ''}',
        ].join('\n'));
    }
  }
  if (lugares ?? a.iaLugares) {
    final l = [...a.lugares]..sort((x, y) => x.texto.toLowerCase().compareTo(y.texto.toLowerCase()));
    if (l.isNotEmpty) {
      b
        ..writeln()
        ..writeln('MIS LUGARES')
        ..writeln([for (final x in l.take(300)) '- ${x.texto}${x.notas.isNotEmpty ? ' (${x.notas})' : ''}'].join('\n'));
    }
  }
  return b.toString().trimRight();
}

/// El prompt entero para copiar: las instrucciones (las tuyas, si las editaste) + lo de hoy.
String promptIA(Agenda a, {required DateTime ahora, bool? contactos, bool? lugares}) {
  final base = a.promptPropio.trim().isEmpty ? promptOriginalIA : a.promptPropio.trim();
  return '$base\n\n${contextoIA(a, ahora: ahora, contactos: contactos, lugares: lugares)}\n';
}

/// Lo que se leyó del código de la IA: lo que se puede agregar y lo que se descartó (con motivo).
class LecturaIA {
  LecturaIA(this.eventos, this.descartados, {this.error});
  final List<Evento> eventos;
  final List<String> descartados;
  final String? error;
}

/// Lee el código que devolvió la IA (puede venir con texto alrededor y con ```json … ```).
LecturaIA leerCodigoIA(String texto, Agenda a) {
  var t = texto.trim();
  final bloque = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
  if (bloque != null) t = bloque.group(1)!.trim();
  final i = t.indexOf('{'), j = t.lastIndexOf('}');
  if (i < 0 || j <= i) return LecturaIA([], [], error: 'No encontré ningún código. Pegá la respuesta de la IA (el bloque que empieza con { ).');
  Object? d;
  try {
    d = jsonDecode(t.substring(i, j + 1));
  } catch (_) {
    return LecturaIA([], [], error: 'El código está cortado o mal copiado. Copiá de nuevo el bloque completo.');
  }
  List? cosas;
  if (d is Map && d['cosas'] is List) {
    cosas = d['cosas'] as List;
  } else if (d is Map && d['titulo'] != null) {
    cosas = [d];
  }
  if (cosas == null) return LecturaIA([], [], error: 'Ese código no es de Calendario JB (falta «cosas»).');
  final ok = <Evento>[], mal = <String>[];
  // (de a 100 por vez; si vienen más, se avisa cuántas quedaron afuera, en vez de perderlas
  //  sin decir nada)
  if (cosas.length > 100) mal.add('Venían ${cosas.length} cosas: se leen 100 por vez. Pegá el resto en otra tanda (o usá ☰ → Importar con un .json).');
  for (final c in cosas.take(100)) {
    if (c is! Map) continue;
    final m = Map<String, dynamic>.from(c);
    final nombre = '${m['titulo'] ?? '(sin título)'}';
    // (los nombres que puede usar la IA, por las dudas)
    m['horaInicio'] ??= m['hora'] ?? m['inicio'];
    m['horaFin'] ??= m['fin'];
    if (m['tipo'] == 'cumpleanios' || m['tipo'] == 'cumpleaños') m['tipo'] = 'cumple';
    if (m['tipo'] == 'cita') m['tipo'] = 'personal';
    final tipo = '${m['tipo'] ?? ''}';
    if (!TipoEvento.values.any((x) => x.name == tipo)) {
      mal.add('«$nombre»: tipo desconocido «$tipo»');
      continue;
    }
    if (m['importe'] is String) m['importe'] = int.tryParse((m['importe'] as String).replaceAll(RegExp(r'[^0-9-]'), ''));
    m['id'] = idNuevo();
    m.remove('creado');
    m.remove('modificado');
    final e = Evento.leer(m);
    if (e == null) {
      mal.add('«$nombre»: falta la fecha (AAAA-MM-DD) o el título');
      continue;
    }
    if (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha) {
      e.repetir = Repetir.anual;
      e.horaInicio = '';
      e.horaFin = '';
    }
    if (m['avisos'] is! List) e.avisos = [if (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha) 1440 else 60];
    // completar desde Contactos y Lugares (sin pisar lo que dijo la IA)
    final ct = a.contactoPorNombre(e.contacto);
    if (ct != null) {
      e.contacto = ct.nombre;
      if (e.telefono.isEmpty) e.telefono = ct.telefono;
      if (e.calle.isEmpty && ct.direcciones.isNotEmpty && e.tipo != TipoEvento.cumple && e.tipo != TipoEvento.fecha && e.tipo != TipoEvento.recordatorio) {
        e.calle = ct.direcciones.first.calle;
        e.altura = [ct.direcciones.first.altura, ct.direcciones.first.depto].where((x) => x.trim().isNotEmpty).join(' ');
      }
    }
    final l = e.calle.isEmpty ? null : a.lugarDe(e.calle, e.altura.split(' ').first);
    if (l != null && e.link.isEmpty) e.link = l.link;
    // (AUDITORÍA dic 2026: pegar dos veces el mismo código, o que la IA repita algo, no duplica)
    if (a.equivalente(e) != null) {
      mal.add('«${e.titulo}»: ya está en tu agenda');
      continue;
    }
    if (ok.any((x) => x.tipo == e.tipo && x.repetir == e.repetir && x.horaInicio == e.horaInicio && normal(x.titulo) == normal(e.titulo) && x.fecha == e.fecha)) {
      mal.add('«${e.titulo}»: venía repetido en el código');
      continue;
    }
    ok.add(e);
  }
  if (ok.isEmpty && mal.isEmpty) return LecturaIA([], [], error: 'El código no trae nada para agendar.');
  return LecturaIA(ok, mal);
}
