// =====================================================================================
//  UN EVENTO — verlo y crearlo / cambiarlo
// =====================================================================================
//  · [verEvento]: la ficha del evento con todo lo que tiene y los atajos (Maps, WhatsApp,
//    Llamar). Borrar un TRABAJO que ya pasó no lo borra de una: primero pregunta «¿Qué pasó?»
//    (pedido de Javier: «¿Te ganaste plata?»), ver lib/ui/revisar.dart.
//  · [editarEvento]: el formulario. Cambia según el tipo:
//      Trabajo      → lugar (calle y altura, con lo ya usado), contacto (con los guardados: al
//                     elegirlo completa el teléfono y la dirección), cuánto se cobra.
//      Personal     → lugar opcional.
//      Cumpleaños   → todo el día y todos los años, con el año de nacimiento opcional (para
//                     mostrar cuántos cumple).
//      Recordatorio → solo qué y cuándo.
//    Los avisos («1 hora antes»...) se eligen con chips; arranca con el de Ajustes.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import '../datos/recordatorios.dart';
import '../jb/plataforma.dart';
import 'estilo.dart';
import 'ia.dart';
import 'revisar.dart';

// ── Atajos (Maps, WhatsApp, Llamar) ──

Future<void> abrirUrl(String u) async {
  try {
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// El número para WhatsApp de un teléfono argentino («11 5555-0000» → 5491155550000).
String? numeroWhatsapp(String tel) {
  var d = tel.replaceAll(RegExp(r'\D'), '');
  if (d.length < 8) return null;
  if (d.startsWith('549')) return d;
  if (d.startsWith('54')) return '549${d.substring(2)}';
  if (d.startsWith('0')) d = d.substring(1);
  if (d.length == 12 && d.substring(2, 4) == '15') d = '${d.substring(0, 2)}${d.substring(4)}'; // 11 15 xxxx xxxx
  return '549$d';
}

/// (SEGURIDAD: el link guardado solo se usa si es una página web —http/https—. Puede venir del
/// celular, de un respaldo importado o de «Pegar de la IA», y en Windows un link «file:» o de otro
/// tipo podría abrir un programa. Si no es web, se busca la dirección en Google Maps.)
String linkMapa(String calle, String altura, {String link = ''}) =>
    RegExp(r'^https?://', caseSensitive: false).hasMatch(link.trim()) ? link.trim() : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$calle $altura, Buenos Aires, Argentina')}';

// =====================================================================================
//  VER
// =====================================================================================

Future<void> verEvento(BuildContext context, Agenda agenda, Ocurrencia o, {DateTime? ahora}) {
  return abrirVentana(context, ancho: 520, builder: (ctx) => _Ver(agenda: agenda, o: o, ahora: ahora));
}

class _Ver extends StatelessWidget {
  const _Ver({required this.agenda, required this.o, this.ahora});
  final Agenda agenda;
  final Ocurrencia o;
  final DateTime? ahora;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final e = o.evento!;
    final c = colorTipo(e.tipo);
    final pasado = e.tipo == TipoEvento.trabajo && e.repetir == Repetir.nunca && e.finEn(o.dia).isBefore(ahora ?? DateTime.now());
    final wa = numeroWhatsapp(e.telefono);
    final lugar = agenda.lugarDe(e.calle, e.altura);
    Widget dato(IconData i, String t, {String? sub, List<Widget> acciones = const []}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(i, size: 19, color: p.tenue)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText(t, style: ts(14.5, w: FontWeight.w600, c: p.fuerte)),
                if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: ts(12.5, c: p.tenue))),
                if (acciones.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 8, children: acciones)),
              ]),
            ),
          ]),
        );
    return Ventana(
      titulo: o.titulo,
      subtitulo: e.tipo.nombre,
      icono: iconoTipo(e.tipo),
      color: c,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pasado)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: p.ambarFondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.ambar.withValues(alpha: 0.3))),
            child: Row(children: [
              Icon(Icons.help_rounded, color: p.ambar, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('Este trabajo ya pasó. Contame qué pasó y lo saco del calendario.', style: ts(13, c: p.medio, h: 1.35))),
            ]),
          ),
        dato(Icons.event_rounded, mayus(fechaLarga(o.dia, conAnio: true)),
            sub: e.todoElDia ? 'Todo el día' : 'De ${e.horaInicio}${e.horaFin.isNotEmpty ? ' a ${e.horaFin}' : ''}${e.repetir != Repetir.nunca ? ' · ${e.repetir.nombre.toLowerCase()}' : ''}'),
        if (e.tieneLugar)
          dato(Icons.place_rounded, e.lugarTexto, sub: lugar?.notas.isNotEmpty == true ? lugar!.notas : null, acciones: [
            Boton('Cómo llegar', icono: Icons.map_rounded, tipo: 'secundario', onTap: () => abrirUrl(linkMapa(e.calle, e.altura, link: e.link.isNotEmpty ? e.link : (lugar?.link ?? '')))),
          ]),
        if (e.contacto.isNotEmpty || e.telefono.isNotEmpty)
          dato(Icons.person_rounded, e.contacto.isNotEmpty ? e.contacto : e.telefono, sub: e.contacto.isNotEmpty && e.telefono.isNotEmpty ? e.telefono : null, acciones: [
            if (wa != null) Boton('WhatsApp', icono: Icons.chat_rounded, tipo: 'secundario', onTap: () => abrirUrl('https://wa.me/$wa')),
            if (e.telefono.isNotEmpty) Boton('Llamar', icono: Icons.call_rounded, tipo: 'secundario', onTap: () => abrirUrl('tel:${e.telefono.replaceAll(RegExp(r'[^\d+]'), '')}')),
          ]),
        if (e.tipo == TipoEvento.trabajo && e.importe > 0) dato(Icons.payments_rounded, plata(e.importe), sub: 'Lo que se cobra'),
        if (e.tipo == TipoEvento.cumple && e.anioNacimiento > 0) dato(Icons.cake_rounded, 'Cumple ${o.dia.year - e.anioNacimiento}', sub: 'Nació en ${e.anioNacimiento}'),
        if (e.avisos.isNotEmpty) dato(Icons.notifications_rounded, e.avisos.map(textoAviso).join(' · '), sub: 'Avisos'),
        if (e.notas.isNotEmpty) dato(Icons.notes_rounded, e.notas),
      ]),
      pie: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
        Boton('Borrar', icono: Icons.delete_outline_rounded, tipo: 'texto', onTap: () => _borrar(context)),
        Boton('Editar', icono: Icons.edit_rounded, tipo: 'secundario', onTap: () async {
          // (la ventana se cierra: lo que sigue se abre desde la pantalla de abajo)
          final nav = Navigator.of(context);
          nav.pop();
          await editarEvento(nav.context, agenda, evento: e);
        }),
        if (pasado)
          Boton('¿Qué pasó?', icono: Icons.task_alt_rounded, onTap: () async {
            final nav = Navigator.of(context);
            nav.pop();
            await revisarUno(nav.context, agenda, o);
          }),
      ]),
    );
  }

  Future<void> _borrar(BuildContext ventana) async {
    final e = o.evento!;
    final pasado = e.tipo == TipoEvento.trabajo && e.repetir == Repetir.nunca && e.finEn(o.dia).isBefore(ahora ?? DateTime.now());
    final nav = Navigator.of(ventana);
    nav.pop();
    final context = nav.context;
    if (pasado) {
      // (un trabajo que ya pasó: antes de sacarlo, ¿qué pasó? ¿cobraste?)
      await revisarUno(context, agenda, o);
      return;
    }
    if (e.repetir != Repetir.nunca) {
      final si = await confirmar(context, '¿Borrar «${e.titulo}»?', 'Se repite (${e.repetir.nombre.toLowerCase()}): se borran todas las veces. Queda 30 días en la papelera.', si: 'Borrar', peligro: true);
      if (!si) return;
    }
    final b = agenda.borrarEvento(e.id);
    if (b != null && context.mounted) aviso(context, '«${b.titulo}» borrado', deshacer: () => agenda.deshacerBorrado(b));
  }
}

// =====================================================================================
//  CREAR / CAMBIAR
// =====================================================================================

/// Abre el formulario. Devuelve el evento guardado (o null si se canceló). [permanente]: abrir
/// directamente en «Para recordar» (cumpleaños, fechas, lo que se repite).
Future<Evento?> editarEvento(BuildContext context, Agenda agenda, {Evento? evento, DateTime? dia, TipoEvento? tipo, bool? permanente}) {
  return abrirVentana<Evento>(context, ancho: 640, cerrarAfuera: false, completaEnCelular: true, builder: (ctx) => FormularioEvento(agenda: agenda, evento: evento, dia: dia, tipo: tipo, permanente: permanente));
}

/// Los dos caminos del formulario (pedido de Javier: «tiene que diferenciarse mucho»):
///  · AGENDA: para el momento. Un trabajo, una cita, algo para hacer un día. Cuando pasa, el
///    trabajo pregunta «¿Qué pasó?» y lo demás se borra solo al día siguiente.
///  · PARA RECORDAR: queda siempre. Cumpleaños, aniversarios y lo que se repite.
const _colorAgenda = Color(0xFF2563EB), _colorRecordar = Color(0xFFDB2777);

class FormularioEvento extends StatefulWidget {
  const FormularioEvento({super.key, required this.agenda, this.evento, this.dia, this.tipo, this.permanente});
  final Agenda agenda;
  final Evento? evento;
  final DateTime? dia;
  final TipoEvento? tipo;
  final bool? permanente;
  @override
  State<FormularioEvento> createState() => _FormularioEventoState();
}

class _FormularioEventoState extends State<FormularioEvento> {
  late Evento e;
  late final bool nuevo;
  late bool _permanente;
  final _titulo = TextEditingController(), _calle = TextEditingController(), _altura = TextEditingController(), _link = TextEditingController();
  final _contacto = TextEditingController(), _telefono = TextEditingController(), _importe = TextEditingController(), _notas = TextEditingController(), _anio = TextEditingController();
  String? _error;

  /// Para qué sirve el tipo elegido (la línea de ayuda debajo de los tipos).
  String _queEs() {
    if (_permanente) {
      return switch (e.tipo) {
        TipoEvento.cumple => 'Cumpleaños: el nombre de la persona. Con el año de nacimiento te digo cuántos cumple. Te aviso todos los años.',
        TipoEvento.fecha => 'Aniversario o fecha: algo que vuelve cada año (un aniversario, un vencimiento anual). Con el año, dice cuántos se cumplen.',
        _ => 'Algo que se repite: una clase, un pago, un turno fijo… cada día, semana, mes o año. Queda hasta que lo borres.',
      };
    }
    return switch (e.tipo) {
      TipoEvento.trabajo => 'Trabajo: una obra, una instalación o un presupuesto para ir a ver. Lleva dirección, cliente, teléfono y cuánto se cobra. También te aviso, como todo lo de la agenda.',
      TipoEvento.personal => 'Cita o algo personal: médico, un trámite, una salida, buscar algo… lo tuyo que no es trabajo. Puede llevar dirección y con quién.',
      _ => 'Recordatorio: una cosa suelta para acordarte a una hora («llamar a Betty», «pagar la luz», «comprar cable»). Sin dirección ni cliente.',
    };
  }

  /// « y además 1 hora antes» (los avisos de antes, si hay).
  String _avisosAntes() {
    final antes = [for (final m in e.avisos) if (m > 0) textoAviso(m).toLowerCase()];
    return antes.isEmpty ? '' : ' (y también ${antes.join(', ')})';
  }

  /// «se borra solo a los 7 días» según Avisos y preferencias.
  String _cuandoSeBorra() {
    final d = widget.agenda.diasBorrar;
    if (d <= 0) return 'queda hasta que lo borres';
    return d == 1 ? 'se borra solo al día siguiente' : 'se borra solo a los $d días';
  }

  @override
  void initState() {
    super.initState();
    nuevo = widget.evento == null;
    final d = widget.dia ?? DateTime.now();
    final tipo = widget.tipo ?? (widget.permanente == true ? TipoEvento.cumple : TipoEvento.trabajo);
    e = widget.evento?.copia() ?? Evento(tipo: tipo, fecha: isoDia(d), horaInicio: '09:00', horaFin: tipo == TipoEvento.trabajo ? '13:00' : '', avisos: [widget.agenda.avisoPorDefecto]);
    _permanente = widget.evento?.permanente ?? (widget.permanente ?? (tipo == TipoEvento.cumple || tipo == TipoEvento.fecha));
    if (nuevo && _permanente) _aPermanente(tipo == TipoEvento.fecha ? TipoEvento.fecha : (tipo == TipoEvento.cumple ? TipoEvento.cumple : null));
    _titulo.text = e.titulo;
    _calle.text = e.calle;
    _altura.text = e.altura;
    _link.text = e.link;
    _contacto.text = e.contacto;
    _telefono.text = e.telefono;
    _importe.text = e.importe > 0 ? '${e.importe}' : '';
    _notas.text = e.notas;
    _anio.text = e.anioNacimiento > 0 ? '${e.anioNacimiento}' : '';
  }

  @override
  void dispose() {
    for (final c in [_titulo, _calle, _altura, _link, _contacto, _telefono, _importe, _notas, _anio]) {
      c.dispose();
    }
    super.dispose();
  }

  /// «Para recordar»: cumpleaños / fecha (todo el día, todos los años) o algo que se repite.
  void _aPermanente(TipoEvento? t) {
    _permanente = true;
    if (t == TipoEvento.cumple || t == TipoEvento.fecha) {
      e
        ..tipo = t!
        ..horaInicio = ''
        ..horaFin = ''
        ..repetir = Repetir.anual;
      if (!e.avisos.every(opcionesAvisoFecha.contains)) e.avisos = [0];
    } else {
      // algo que se repite (una clase, un turno fijo, pagar algo todos los meses)
      if (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha) e.tipo = TipoEvento.personal;
      if (e.horaInicio.isEmpty) e.horaInicio = '09:00';
      if (e.repetir == Repetir.nunca) e.repetir = Repetir.semanal;
    }
  }

  /// «Agenda»: una sola vez, con hora.
  void _aAgenda(TipoEvento t) {
    _permanente = false;
    final antes = e.tipo;
    e
      ..tipo = t
      ..repetir = Repetir.nunca;
    if (antes == TipoEvento.cumple || antes == TipoEvento.fecha || e.horaInicio.isEmpty) {
      e
        ..horaInicio = '09:00'
        ..horaFin = t == TipoEvento.trabajo ? '13:00' : ''
        ..avisos = [widget.agenda.avisoPorDefecto];
    }
    final hoy = DateTime.now();
    if (e.dia.isBefore(DateTime(hoy.year, hoy.month, hoy.day))) e.fecha = isoDia(hoy);
  }

  bool get _esFecha => e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha;

  /// «Pegar de la IA» desde el formulario: una sola cosa completa el formulario (la revisás y
  /// guardás vos); varias se agregan todas y se cierra.
  Future<void> _pegarIA() async {
    final r = await abrirPegarIA(context, widget.agenda, desdeFormulario: true);
    if (r == null || !mounted) return;
    if (r.agregados) {
      Navigator.of(context).pop();
      return;
    }
    final x = r.eventos.first;
    setState(() {
      e = x;
      _permanente = x.permanente;
      _error = null;
      _titulo.text = x.titulo;
      _calle.text = x.calle;
      _altura.text = x.altura;
      _link.text = x.link;
      _contacto.text = x.contacto;
      _telefono.text = x.telefono;
      _importe.text = x.importe > 0 ? '${x.importe}' : '';
      _notas.text = x.notas;
      _anio.text = x.anioNacimiento > 0 ? '${x.anioNacimiento}' : '';
    });
    aviso(context, 'Completado con lo de la IA: revisalo y tocá «${_permanente ? 'Guardar' : 'Agendar'}»', icono: Icons.auto_awesome_rounded);
  }

  Future<void> _elegirFecha() async {
    final d = await showDatePicker(context: context, initialDate: e.dia, firstDate: DateTime(1900), lastDate: DateTime(2100), helpText: _esFecha ? 'Elegí el día (el año no importa)' : 'Elegí el día');
    if (d != null) setState(() => e.fecha = isoDia(d));
  }

  Future<void> _elegirHora(bool inicio) async {
    final actual = minutosDe(inicio ? e.horaInicio : e.horaFin) ?? (minutosDe(e.horaInicio) ?? 540) + (inicio ? 0 : 120);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (actual ~/ 60) % 24, minute: actual % 60),
      helpText: inicio ? 'Desde' : 'Hasta',
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    final h = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (inicio) {
        // (si había un «hasta», se corre igual)
        final dur = (minutosDe(e.horaFin) ?? 0) - (minutosDe(e.horaInicio) ?? 0);
        e.horaInicio = h;
        if (e.horaFin.isNotEmpty && dur > 0) {
          final f = (minutosDe(h)! + dur).clamp(0, 23 * 60 + 59);
          e.horaFin = '${(f ~/ 60).toString().padLeft(2, '0')}:${(f % 60).toString().padLeft(2, '0')}';
        }
      } else {
        e.horaFin = h;
      }
    });
  }

  void _guardar() {
    final titulo = _titulo.text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    if (titulo.isEmpty) {
      setState(() => _error = switch (e.tipo) {
            TipoEvento.cumple => 'Poné de quién es el cumpleaños.',
            TipoEvento.fecha => 'Poné qué fecha es (por ejemplo «Aniversario»).',
            _ => 'Poné qué es (el título).',
          });
      return;
    }
    if (!e.todoElDia && e.horaFin.isNotEmpty && (minutosDe(e.horaFin) ?? 0) <= (minutosDe(e.horaInicio) ?? 0)) {
      setState(() => _error = 'El «hasta» tiene que ser después del «desde».');
      return;
    }
    final conLugar = e.tipo == TipoEvento.trabajo || e.tipo == TipoEvento.personal;
    e
      ..titulo = titulo
      ..calle = conLugar ? _calle.text.trim() : ''
      ..altura = conLugar ? _altura.text.trim() : ''
      ..link = e.tipo == TipoEvento.trabajo ? _link.text.trim() : ''
      ..contacto = e.tipo == TipoEvento.trabajo ? _contacto.text.trim() : ''
      ..telefono = e.tipo == TipoEvento.trabajo || e.tipo == TipoEvento.cumple ? _telefono.text.trim() : ''
      ..importe = e.tipo == TipoEvento.trabajo ? (int.tryParse(_importe.text) ?? 0) : 0
      ..notas = _notas.text.trim()
      ..anioNacimiento = _esFecha ? (int.tryParse(_anio.text) ?? 0) : 0;
    if (e.anioNacimiento < 1900 || e.anioNacimiento > DateTime.now().year) e.anioNacimiento = 0;
    // (un cumpleaños o una fecha con su año: la fecha queda en ese año, así se repite desde ahí)
    if (_esFecha && e.anioNacimiento > 0) {
      final d = e.dia;
      e.fecha = isoDia(DateTime(e.anioNacimiento, d.month, d.day));
    }
    if (!_permanente) e.repetir = Repetir.nunca;
    widget.agenda.guardarEvento(e);
    final cuando = _esFecha ? '${e.dia.day} de ${meses[e.dia.month - 1]}, todos los años' : cuandoEs(e.dia).toLowerCase();
    aviso(context, nuevo ? (_permanente ? '«${e.titulo}» guardado: $cuando' : '«${e.titulo}» agendado para $cuando') : 'Cambios guardados');
    Navigator.pop(context, e);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cModo = _permanente ? _colorRecordar : _colorAgenda;
    final ancho = MediaQuery.sizeOf(context).width;
    final dos = ancho >= 560;
    Widget par(Widget a, Widget b, {int fa = 3, int fb = 2}) => dos
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: fa, child: a), const SizedBox(width: 12), Expanded(flex: fb, child: b)])
        : Column(children: [a, const SizedBox(height: 12), b]);

    // ── el camino: Agenda o Para recordar ──
    Widget modo(bool perm, IconData icono, String titulo, String sub) {
      final on = _permanente == perm;
      final c = perm ? _colorRecordar : _colorAgenda;
      return Expanded(
        child: Tocable(
          onTap: () => setState(() => perm ? _aPermanente(TipoEvento.cumple) : _aAgenda(TipoEvento.trabajo)),
          radio: 16,
          color: on ? c.withValues(alpha: p.oscuro ? 0.16 : 0.07) : p.hundido,
          padding: const EdgeInsets.all(14),
          child: AnimatedContainer(
            duration: Ritmo.toque,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: on ? c : p.borde, borderRadius: BorderRadius.circular(11)),
                child: Icon(icono, size: 19, color: on ? Colors.white : p.tenue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ts(14.5, w: FontWeight.w800, c: on ? c : p.suave)),
                  const SizedBox(height: 2),
                  Text(sub, style: ts(12, c: p.tenue, h: 1.3)),
                ]),
              ),
              if (on) Icon(Icons.check_circle_rounded, size: 18, color: c),
            ]),
          ),
        ),
      );
    }

    final tipos = _permanente
        ? [
            (TipoEvento.cumple, 'Cumpleaños', Icons.cake_rounded, colorTipo(TipoEvento.cumple)),
            (TipoEvento.fecha, 'Aniversario o fecha', Icons.star_rounded, colorTipo(TipoEvento.fecha)),
            (TipoEvento.personal, 'Algo que se repite', Icons.repeat_rounded, colorTipo(TipoEvento.personal)),
          ]
        : [
            (TipoEvento.trabajo, 'Trabajo', Icons.handyman_rounded, colorTipo(TipoEvento.trabajo)),
            (TipoEvento.personal, 'Cita o algo personal', Icons.person_rounded, colorTipo(TipoEvento.personal)),
            (TipoEvento.recordatorio, 'Recordatorio', Icons.notifications_active_rounded, colorTipo(TipoEvento.recordatorio)),
          ];
    bool tipoElegido(TipoEvento t) => _permanente && t == TipoEvento.personal ? !_esFecha : e.tipo == t;

    // qué pasa después (lo que diferencia los dos caminos)
    final destino = switch ((_permanente, e.tipo)) {
      (true, TipoEvento.cumple) => (Icons.all_inclusive_rounded, 'Queda siempre. Todos los años te aviso${e.avisos.isEmpty ? '' : ' (${e.avisos.map((m) => m == 0 ? 'el mismo día a las 9' : textoAviso(m).toLowerCase()).join(', ')})'} y lo ves en el calendario y el widget.'),
      (true, TipoEvento.fecha) => (Icons.all_inclusive_rounded, 'Queda siempre. Se repite todos los años; con el año, dice cuántos se cumplen.'),
      (true, _) => (Icons.all_inclusive_rounded, 'Queda siempre: se repite ${e.repetir.nombre.toLowerCase()} hasta que lo borres.'),
      (false, TipoEvento.trabajo) => (Icons.auto_delete_rounded, 'Es para el momento: te aviso con alarma a la hora${_avisosAntes()}. Cuando pase queda en gris con un ✓, te pregunto «¿Qué pasó?» (¿cobraste?) y ${_cuandoSeBorra()}. Lo que quieras guardar, al Registro de Trabajo.'),
      _ => (Icons.auto_delete_rounded, 'Es para el momento: te aviso con alarma a la hora${_avisosAntes()}. Cuando pase queda en gris con un ✓ y ${_cuandoSeBorra()} (30 días en la papelera, por las dudas).'),
    };

    return Ventana(
      titulo: nuevo ? (_permanente ? 'Nueva fecha para recordar' : 'Nuevo en la agenda') : 'Cambiar «${widget.evento!.titulo}»',
      icono: _permanente ? Icons.star_rounded : Icons.event_note_rounded,
      color: cModo,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (dos)
          Row(children: [
            modo(false, Icons.event_note_rounded, 'Agenda', 'Para el momento: un trabajo, una cita. Avisa con alarma; cuando pasa queda en gris y se va sola.'),
            const SizedBox(width: 10),
            modo(true, Icons.star_rounded, 'Para recordar', 'Cumpleaños, aniversarios y lo que se repite. Queda siempre.'),
          ])
        else
          // celular: un selector de dos mitades, de una línea (la explicación va abajo, en la
          // línea de «para qué es»); los textos nunca se cortan aunque la letra del celular sea grande
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              for (final (perm, icono, titulo) in [(false, Icons.event_note_rounded, 'Agenda'), (true, Icons.star_rounded, 'Para recordar')])
                Expanded(
                  child: Tocable(
                    onTap: () => setState(() => perm ? _aPermanente(TipoEvento.cumple) : _aAgenda(TipoEvento.trabajo)),
                    radio: 11,
                    borde: false,
                    color: _permanente == perm ? (perm ? _colorRecordar : _colorAgenda) : Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icono, size: 18, color: _permanente == perm ? Colors.white : p.tenue),
                        const SizedBox(width: 7),
                        Text(titulo, maxLines: 1, style: ts(14.5, w: FontWeight.w800, c: _permanente == perm ? Colors.white : p.suave)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 16),
        // ── tipo dentro del camino ──
        if (dos)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (t, nombre, icono, color) in tipos)
              _ChipTipo(nombre, icono, color, elegido: tipoElegido(t), onTap: () => setState(() => _permanente ? _aPermanente(t == TipoEvento.personal ? null : t) : _aAgenda(t))),
          ])
        else
          // celular: los tres tipos en una fila pareja (ícono arriba, nombre corto abajo)
          Row(children: [
            for (final (i, (t, _, icono, color)) in tipos.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _ChipTipo(
                  switch ((_permanente, t)) {
                    (false, TipoEvento.personal) => 'Cita',
                    (true, TipoEvento.fecha) => 'Fecha',
                    (true, TipoEvento.personal) => 'Se repite',
                    _ => t == TipoEvento.cumple ? 'Cumpleaños' : t.nombre,
                  },
                  icono,
                  color,
                  vertical: true,
                  elegido: tipoElegido(t),
                  onTap: () => setState(() => _permanente ? _aPermanente(t == TipoEvento.personal ? null : t) : _aAgenda(t)),
                ),
              ),
            ],
          ]),
        // ── para qué es cada tipo (Javier: «no sé qué tendría que poner») ──
        AnimatedSwitcher(
          duration: Ritmo.toque,
          child: Padding(
            key: ValueKey('${e.tipo}$_permanente$_esFecha'),
            padding: const EdgeInsets.only(top: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline_rounded, size: 16, color: p.tenue),
              const SizedBox(width: 8),
              Expanded(child: Text(_queEs(), style: ts(12.5, c: p.tenue, h: 1.4))),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        etiqueta(p, switch (e.tipo) {
          TipoEvento.cumple => 'De quién es',
          TipoEvento.fecha => 'Qué se recuerda',
          TipoEvento.trabajo => 'Qué hay que hacer',
          _ => 'Qué es',
        }),
        // (el campo principal: grande y de varias líneas, crece mientras se escribe; Enter guarda)
        TextField(
          controller: _titulo,
          // (en el celular NO se abre el teclado solo al tocar «+»: se toca el cuadro para escribir)
          autofocus: nuevo && !esCelular,
          minLines: 2,
          maxLines: 5,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          style: ts(17, w: FontWeight.w600, c: p.fuerte, h: 1.35),
          decoration: InputDecoration(hintText: switch (e.tipo) {
            TipoEvento.trabajo => 'Ej.: Cambiar tablero, instalar 3 tomas…',
            TipoEvento.cumple => 'Ej.: Mamá, Tío Carlos…',
            TipoEvento.fecha => 'Ej.: Aniversario, vence el seguro del auto…',
            TipoEvento.recordatorio => 'Ej.: Pagar la luz, comprar cable…',
            TipoEvento.personal => _permanente ? 'Ej.: Clase de inglés, pagar el alquiler…' : 'Ej.: Turno médico, cena con amigos…',
          }),
          onSubmitted: (_) => _guardar(),
        ),
        const SizedBox(height: 16),
        // ── cuándo ──
        if (_esFecha) ...[
          par(
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              etiqueta(p, 'Qué día'),
              Align(alignment: Alignment.centerLeft, child: _Selector(icono: Icons.calendar_today_rounded, texto: '${e.dia.day} de ${meses[e.dia.month - 1]}', onTap: _elegirFecha)),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              etiqueta(p, e.tipo == TipoEvento.cumple ? 'Año en que nació (opcional)' : 'Desde qué año (opcional)'),
              TextField(controller: _anio, keyboardType: TextInputType.number, inputFormatters: soloNumeros, decoration: InputDecoration(hintText: e.tipo == TipoEvento.cumple ? 'Para saber cuántos cumple' : 'Para saber cuántos años son')),
            ]),
            fa: 1,
            fb: 1,
          ),
        ] else ...[
          etiqueta(p, 'Cuándo'),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _Selector(icono: Icons.calendar_today_rounded, texto: _permanente ? 'Desde el ${fechaCorta(e.dia)}' : mayus(fechaLarga(e.dia, conAnio: e.dia.year != DateTime.now().year)), onTap: _elegirFecha),
            if (!e.todoElDia) ...[
              _Selector(icono: Icons.schedule_rounded, texto: e.horaInicio, onTap: () => _elegirHora(true)),
              Text('a', style: ts(13, c: p.tenue)),
              _Selector(icono: Icons.schedule_rounded, texto: e.horaFin.isEmpty ? 'sin fin' : e.horaFin, onTap: () => _elegirHora(false)),
            ],
            FilterChip(
              label: const Text('Todo el día'),
              selected: e.todoElDia,
              onSelected: (v) => setState(() {
                e.horaInicio = v ? '' : '09:00';
                e.horaFin = v ? '' : (e.tipo == TipoEvento.trabajo ? '13:00' : '');
              }),
            ),
          ]),
          if (_permanente) ...[
            const SizedBox(height: 12),
            etiqueta(p, 'Se repite'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in [Repetir.semanal, Repetir.mensual, Repetir.anual]) ChoiceChip(label: Text(r.nombre), selected: e.repetir == r, onSelected: (_) => setState(() => e.repetir = r)),
            ]),
          ],
        ],
        // ── dónde (trabajo y personal) ──
        if (e.tipo == TipoEvento.trabajo || (e.tipo == TipoEvento.personal && !_esFecha)) ...[
          const SizedBox(height: 16),
          etiqueta(p, e.tipo == TipoEvento.trabajo ? 'Dónde' : 'Dónde (si hace falta)'),
          par(
            _Autocompletar(
              controller: _calle,
              hint: 'Calle',
              opciones: () => {
                for (final l in widget.agenda.lugares) l.calle,
                for (final c in widget.agenda.contactos)
                  for (final d in c.direcciones) d.calle,
              }.where((x) => x.trim().isNotEmpty).toList(),
              onElegir: (calle) {
                // (si esa calle tiene una sola altura guardada, se completa)
                final alturas = widget.agenda.lugares.where((l) => normal(l.calle) == normal(calle)).toList();
                if (alturas.length == 1 && _altura.text.isEmpty) _altura.text = alturas.first.altura;
              },
            ),
            TextField(controller: _altura, keyboardType: TextInputType.text, decoration: const InputDecoration(hintText: 'Altura / depto')),
          ),
          if (e.tipo == TipoEvento.trabajo) ...[
            const SizedBox(height: 10),
            TextField(controller: _link, decoration: InputDecoration(hintText: 'Link de Google Maps (opcional)', prefixIcon: Icon(Icons.link_rounded, size: 18, color: p.apagado))),
          ],
        ],
        // ── con quién (trabajo) ──
        if (e.tipo == TipoEvento.trabajo) ...[
          const SizedBox(height: 16),
          etiqueta(p, 'Con quién'),
          par(
            _Autocompletar(
              controller: _contacto,
              hint: 'Contacto',
              opciones: () => [for (final c in widget.agenda.contactos) c.nombre],
              onElegir: (n) {
                final c = widget.agenda.contactoPorNombre(n);
                if (c == null) return;
                setState(() {
                  if (_telefono.text.isEmpty) _telefono.text = c.telefono;
                  if (_calle.text.isEmpty && c.direcciones.isNotEmpty) {
                    _calle.text = c.direcciones.first.calle;
                    _altura.text = [c.direcciones.first.altura, c.direcciones.first.depto].where((x) => x.isNotEmpty).join(' ');
                  }
                });
              },
            ),
            TextField(controller: _telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: 'Teléfono')),
          ),
          const SizedBox(height: 16),
          etiqueta(p, 'Cuánto se cobra (opcional)'),
          TextField(controller: _importe, keyboardType: TextInputType.number, inputFormatters: soloNumeros, decoration: InputDecoration(hintText: '0', prefixText: '\$ ', prefixStyle: ts(15, w: FontWeight.w700, c: p.tenue))),
        ],
        if (e.tipo == TipoEvento.cumple) ...[
          const SizedBox(height: 16),
          etiqueta(p, 'Teléfono (opcional, para saludar)'),
          TextField(controller: _telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: 'Así lo saludás por WhatsApp desde su ficha')),
        ],
        // ── avisos ──
        const SizedBox(height: 16),
        etiqueta(p, 'Avisarme'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in (_esFecha ? opcionesAvisoFecha : opcionesAviso))
            FilterChip(
              label: Text(e.todoElDia && m < 1440 && m > 0 ? '${textoAviso(m)} (de las 9)' : (e.todoElDia && m == 0 ? 'Ese día a las 9' : textoAviso(m))),
              selected: e.avisos.contains(m),
              onSelected: (v) => setState(() {
                final l = {...e.avisos};
                v ? l.add(m) : l.remove(m);
                e.avisos = l.toList()..sort();
              }),
            ),
        ]),
        const SizedBox(height: 16),
        etiqueta(p, 'Notas'),
        TextField(controller: _notas, minLines: 2, maxLines: 6, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: _esFecha ? 'Ideas de regalo, a quién avisar…' : 'Materiales, qué llevar, detalles…')),
        const SizedBox(height: 16),
        // ── qué pasa después ──
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: cModo.withValues(alpha: p.oscuro ? 0.12 : 0.06), borderRadius: BorderRadius.circular(12), border: Border.all(color: cModo.withValues(alpha: 0.25))),
          child: Row(children: [
            Icon(destino.$1, size: 19, color: cModo),
            const SizedBox(width: 10),
            Expanded(child: Text(destino.$2, style: ts(12.5, c: p.medio, h: 1.35))),
          ]),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: ts(13, w: FontWeight.w600, c: p.rojo)),
        ],
      ]),
      // pie: «Pegar de la IA» (como en Registro de Trabajo: en el celular dice «IA»), Cancelar y
      // Agendar. En el celular los tres entran en una fila sin cortarse.
      pie: Row(children: [
        if (nuevo) ...[
          Tooltip(
            message: 'Pegar de la IA',
            child: Boton(dos ? 'Pegar de la IA' : 'IA', icono: Icons.auto_awesome_rounded, tipo: 'suave', color: const Color(0xFF7C3AED), onTap: _pegarIA),
          ),
          const SizedBox(width: 8),
        ],
        const Spacer(),
        if (dos) ...[
          Boton('Cancelar', tipo: 'secundario', onTap: () => Navigator.pop(context)),
          const SizedBox(width: 8),
        ],
        Flexible(child: Boton(nuevo ? (_permanente ? 'Guardar' : 'Agendar') : 'Guardar', icono: Icons.check_rounded, color: cModo, onTap: _guardar)),
      ]),
    );
  }
}

class _ChipTipo extends StatelessWidget {
  const _ChipTipo(this.nombre, this.icono, this.c, {required this.elegido, required this.onTap, this.vertical = false});
  final String nombre;
  final IconData icono;
  final Color c;
  final bool elegido;
  final VoidCallback onTap;
  /// Celular: el ícono arriba y el nombre abajo (tres iguales en una fila).
  final bool vertical;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    if (vertical) {
      return Tocable(
        onTap: onTap,
        radio: 12,
        borde: !elegido,
        color: elegido ? c.withValues(alpha: p.oscuro ? 0.22 : 0.12) : p.hundido,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 20, color: elegido ? c : p.tenue),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(nombre, maxLines: 1, style: ts(13, w: FontWeight.w700, c: elegido ? c : p.suave))),
        ]),
      );
    }
    return Tocable(
      onTap: onTap,
      radio: 12,
      color: elegido ? c.withValues(alpha: p.oscuro ? 0.22 : 0.12) : p.hundido,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icono, size: 17, color: elegido ? c : p.tenue),
        const SizedBox(width: 7),
        Text(nombre, style: ts(13.5, w: FontWeight.w700, c: elegido ? c : p.suave)),
      ]),
    );
  }
}

class _Selector extends StatelessWidget {
  const _Selector({required this.icono, required this.texto, required this.onTap});
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Tocable(
      onTap: onTap,
      radio: 12,
      color: p.hundido,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icono, size: 16, color: p.azul),
        const SizedBox(width: 8),
        Text(texto, style: ts(14, w: FontWeight.w600, c: p.fuerte)),
      ]),
    );
  }
}

/// Un campo que sugiere lo ya guardado mientras se escribe.
class _Autocompletar extends StatefulWidget {
  const _Autocompletar({required this.controller, required this.hint, required this.opciones, this.onElegir});
  final TextEditingController controller;
  final String hint;
  final List<String> Function() opciones;
  final void Function(String s)? onElegir;
  @override
  State<_Autocompletar> createState() => _AutocompletarState();
}

class _AutocompletarState extends State<_Autocompletar> {
  final _foco = FocusNode();
  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final opciones = widget.opciones, onElegir = widget.onElegir, hint = widget.hint;
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _foco,
      optionsBuilder: (v) {
        final q = normal(v.text);
        if (q.isEmpty) return const [];
        return opciones().where((o) => normal(o).contains(q) && normal(o) != q).take(6);
      },
      onSelected: (s) => onElegir?.call(s),
      fieldViewBuilder: (ctx, c, f, enviar) => TextField(controller: c, focusNode: f, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: hint)),
      optionsViewBuilder: (ctx, elegir, ops) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 8,
          color: p.tarjeta,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
            child: ListView(padding: const EdgeInsets.symmetric(vertical: 6), shrinkWrap: true, children: [
              for (final o in ops) InkWell(onTap: () => elegir(o), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Text(o, style: ts(14, c: p.fuerte)))),
            ]),
          ),
        ),
      ),
    );
  }
}
