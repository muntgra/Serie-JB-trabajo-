// =====================================================================================
//  LA IA — dos ventanas separadas, como en Serie JB / Registro de Trabajo
// =====================================================================================
//  · PROMPT PARA LA IA (abrirPromptIA, en Gestión y Datos → Día a día): los pasos, qué lleva el
//    prompt (Contactos / Lugares, con cuántos son), la VISTA PREVIA del prompt entero y sus
//    instrucciones EDITABLES («Editar» → «Guardar»; «Volver al original» si algo se rompió). La
//    fecha de hoy y las listas se agregan solas cada vez (lib/datos/ia.dart → contextoIA), así
//    editar las instrucciones nunca deja el prompt viejo. «Copiar el prompt» abajo.
//  · PEGAR DE LA IA (abrirPegarIA, en el panel y en el pie de «Nuevo en la agenda»): se pega el
//    código, se lee solo, se ve cómo queda cada cosa (con lo completado desde Contactos) y se
//    confirma. Desde «Nuevo»: si es UNA sola cosa, completa el formulario (lo revisás y guardás
//    vos); si son varias, las agrega todas.
//  En el celular ningún campo abre el teclado solo (se toca el cuadro o el botón «Pegar»).
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/agenda.dart';
import '../datos/ia.dart';
import '../datos/modelo.dart';
import '../jb/plataforma.dart';
import 'estilo.dart';
import 'lista.dart';

const _violeta = Color(0xFF7C3AED);

Color _violetaTexto(Pal p) => p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);

Widget _paso(Pal p, int n, String negrita, String resto) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE), shape: BoxShape.circle),
          child: Text('$n', style: ts(12, w: FontWeight.w800, c: _violetaTexto(p))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(children: [TextSpan(text: negrita, style: ts(14, w: FontWeight.w700, c: p.fuerte)), TextSpan(text: resto, style: ts(14, c: p.medio))]),
            style: ts(14, h: 1.4),
          ),
        ),
      ]),
    );

// =====================================================================================
//  PROMPT PARA LA IA
// =====================================================================================

Future<void> abrirPromptIA(BuildContext context, Agenda agenda, {DateTime? ahora}) async {
  final r = await abrirVentana<String>(context, ancho: 680, completaEnCelular: true, builder: (_) => _PromptIA(agenda: agenda, ahora: ahora));
  if (r == 'pegar' && context.mounted) await abrirPegarIA(context, agenda, ahora: ahora);
}

class _PromptIA extends StatefulWidget {
  const _PromptIA({required this.agenda, this.ahora});
  final Agenda agenda;
  final DateTime? ahora;
  @override
  State<_PromptIA> createState() => _PromptIAState();
}

class _PromptIAState extends State<_PromptIA> {
  final _edicion = TextEditingController();
  final _scroll = ScrollController();
  bool _editando = false;

  Agenda get a => widget.agenda;
  DateTime get _ahora => widget.ahora ?? DateTime.now();
  bool get _propio => a.promptPropio.trim().isNotEmpty;

  @override
  void dispose() {
    _edicion.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _editar() => setState(() {
        _edicion.text = _propio ? a.promptPropio : promptOriginalIA;
        _editando = true;
      });

  void _guardarEdicion() {
    final t = _edicion.text.trim();
    // (si quedó igual al original, se guarda como «original»: así las mejoras futuras le llegan)
    a.cambiarPromptIA(propio: t == promptOriginalIA.trim() ? '' : t);
    setState(() => _editando = false);
    aviso(context, _propio ? 'Instrucciones guardadas' : 'Quedó el prompt original', icono: Icons.auto_awesome_rounded);
  }

  Future<void> _volverAlOriginal() async {
    final si = await confirmar(context, '¿Volver al prompt original?', 'Se pierden los cambios que le hiciste a las instrucciones. Los contactos, los lugares y la fecha no cambian.', si: 'Volver al original');
    if (!si || !mounted) return;
    a.cambiarPromptIA(propio: '');
    setState(() => _editando = false);
    aviso(context, 'Volvió al prompt original', icono: Icons.restart_alt_rounded);
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: promptIA(a, ahora: _ahora)));
    if (mounted) aviso(context, 'Prompt copiado: pegalo en un chat nuevo de la IA', icono: Icons.copy_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final vt = _violetaTexto(p);
    final txt = promptIA(a, ahora: _ahora);
    Widget opcion(bool on, String titulo, String desc, int cuantos, String unidad, void Function(bool) cambiar) => Tocable(
          onTap: () => setState(() => cambiar(!on)),
          radio: 12,
          color: on ? (p.oscuro ? const Color(0x148B5CF6) : const Color(0xFFF5F3FF)) : p.tarjeta,
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Checkbox(value: on, activeColor: _violeta, onChanged: (v) => setState(() => cambiar(v == true))),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ts(14, w: FontWeight.w700, c: p.fuerte)),
                  const SizedBox(height: 2),
                  Text(desc, style: ts(12, c: p.suave, h: 1.35)),
                  const SizedBox(height: 4),
                  Text('$cuantos ${cuantos == 1 ? unidad : '${unidad}s'}', style: ts(11.5, w: FontWeight.w700, c: vt)),
                ]),
              ),
            ),
          ]),
        );
    final ancho = MediaQuery.sizeOf(context).width;
    final ca = opcion(a.iaContactos, 'Contactos', 'La IA usa el nombre exacto. Sin la lista, la app los reconoce igual al pegar.', a.contactos.length, 'contacto', (v) => a.cambiarPromptIA(contactos: v));
    final lu = opcion(a.iaLugares, 'Lugares', 'La IA escribe la dirección exacta. Sin la lista, la app la reconoce igual.', a.lugares.length, 'lugar', (v) => a.cambiarPromptIA(lugares: v));

    return Ventana(
      titulo: 'Prompt para la IA',
      subtitulo: 'Agendar dictándole a un chat (Claude, ChatGPT, Gemini…)',
      icono: Icons.auto_awesome_rounded,
      color: _violeta,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _paso(p, 1, 'Copiá el prompt', ' y pegalo en un chat nuevo. Te contesta «Listo, ¿qué agendamos?».'),
        _paso(p, 2, 'Contale lo que hay que agendar', ' como a una persona: «el lunes a las 9 voy a lo de Betty a cambiar el tablero, cobro 80 mil» o «el 3 de marzo cumple mi primo Lucas».'),
        _paso(p, 3, 'Tocá «Pegar de la IA»', ' (en «Nuevo» o en Gestión y Datos) y pegá el código que te dio. Ves cómo queda y lo agregás.'),
        Text('Si el chat se llena o pasaron días, copiá el prompt otra vez en un chat nuevo: sale siempre con la fecha de hoy y tus datos al día.', style: ts(12, c: p.suave, h: 1.5)),
        const SizedBox(height: 18),
        etiqueta(p, 'Qué lleva el prompt'),
        if (ancho < 600) ...[ca, const SizedBox(height: 8), lu] else IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: ca), const SizedBox(width: 8), Expanded(child: lu)])),
        const SizedBox(height: 18),
        // ── las instrucciones: se ven, se editan, se vuelve al original ──
        Row(children: [
          Expanded(child: etiqueta(p, _editando ? 'Editando las instrucciones' : 'Vista previa')),
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: _propio ? p.ambarFondo : p.hundido, borderRadius: BorderRadius.circular(8)),
            child: Text(_propio ? 'Editado por vos' : 'Original', style: ts(11.5, w: FontWeight.w700, c: _propio ? p.ambar : p.tenue)),
          ),
        ]),
        if (_editando) ...[
          TextField(
            controller: _edicion,
            minLines: 10,
            maxLines: 18,
            style: ts(12.5, c: p.fuerte, h: 1.45),
            decoration: const InputDecoration(hintText: 'Las instrucciones para la IA'),
          ),
          const SizedBox(height: 6),
          Text('La fecha de hoy y tus contactos y lugares se agregan solos al final: no hace falta escribirlos.', style: ts(12, c: p.tenue, h: 1.4)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
            Boton('Cancelar', tipo: 'secundario', onTap: () => setState(() => _editando = false)),
            Boton('Guardar los cambios', icono: Icons.check_rounded, color: _violeta, onTap: _guardarEdicion),
          ]),
        ] else ...[
          Container(
            height: 280,
            decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.all(14),
                child: SelectableText(txt, style: ts(12.5, c: p.medio, h: 1.45)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text('${txt.length} caracteres', textAlign: TextAlign.right, style: ts(11.5, c: p.tenue)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Boton('Editar las instrucciones', icono: Icons.edit_rounded, tipo: 'secundario', onTap: _editar),
            if (_propio) Boton('Volver al original', icono: Icons.restart_alt_rounded, tipo: 'secundario', onTap: _volverAlOriginal),
          ]),
        ],
      ]),
      // (en el celular, uno arriba del otro: así los textos nunca se cortan)
      pie: ancho < 600
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Boton('Copiar el prompt', icono: Icons.copy_rounded, color: _violeta, expandir: true, onTap: _editando ? null : _copiar),
              const SizedBox(height: 8),
              Boton('Pegar de la IA', icono: Icons.content_paste_rounded, tipo: 'suave', color: _violeta, expandir: true, onTap: () => Navigator.of(context).pop('pegar')),
            ])
          : Row(children: [
              Expanded(child: Boton('Pegar de la IA', icono: Icons.content_paste_rounded, tipo: 'suave', color: _violeta, expandir: true, onTap: () => Navigator.of(context).pop('pegar'))),
              const SizedBox(width: 8),
              Expanded(child: Boton('Copiar el prompt', icono: Icons.copy_rounded, color: _violeta, expandir: true, onTap: _editando ? null : _copiar)),
            ]),
    );
  }
}

// =====================================================================================
//  PEGAR DE LA IA
// =====================================================================================

/// Lo que devolvió «Pegar de la IA»: las cosas elegidas y si ya se agregaron a la agenda
/// (desde «Nuevo», una sola cosa vuelve SIN agregar, para completar el formulario).
typedef ResultadoIA = ({List<Evento> eventos, bool agregados});

Future<ResultadoIA?> abrirPegarIA(BuildContext context, Agenda agenda, {DateTime? ahora, bool desdeFormulario = false}) async {
  final r = await abrirVentana<Object>(context, ancho: 640, completaEnCelular: true, cerrarAfuera: false, builder: (_) => _PegarIA(agenda: agenda, ahora: ahora, desdeFormulario: desdeFormulario));
  if (r == 'prompt' && context.mounted) {
    await abrirPromptIA(context, agenda, ahora: ahora);
    return null;
  }
  return r is ResultadoIA ? r : null;
}

class _PegarIA extends StatefulWidget {
  const _PegarIA({required this.agenda, this.ahora, required this.desdeFormulario});
  final Agenda agenda;
  final DateTime? ahora;
  final bool desdeFormulario;
  @override
  State<_PegarIA> createState() => _PegarIAState();
}

class _PegarIAState extends State<_PegarIA> {
  final _codigo = TextEditingController();
  LecturaIA? _lectura;
  final _elegidos = <String>{};
  Timer? _t;

  DateTime get _ahora => widget.ahora ?? DateTime.now();

  @override
  void dispose() {
    _t?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  /// Cuándo cae (un cumpleaños de 1995 se muestra en su próximo cumpleaños, no en 1995).
  DateTime _cuando(Evento e) {
    if (e.repetir == Repetir.nunca) return e.dia;
    final h = _ahora;
    for (var i = 0; i < 400; i++) {
      final d = DateTime(h.year, h.month, h.day + i);
      if (e.caeEl(d)) return d;
    }
    return e.dia;
  }

  Future<void> _pegar() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text != null && d!.text!.trim().isNotEmpty && mounted) {
      _codigo.text = d.text!;
      _leer();
    } else if (mounted) {
      aviso(context, 'No hay nada copiado. Copiá el código en el chat de la IA y volvé.', icono: Icons.info_outline_rounded);
    }
  }

  void _leer() {
    if (_codigo.text.trim().isEmpty) {
      setState(() => _lectura = null);
      return;
    }
    final l = leerCodigoIA(_codigo.text, widget.agenda);
    setState(() {
      _lectura = l;
      _elegidos
        ..clear()
        ..addAll(l.eventos.map((e) => e.id));
    });
  }

  void _terminar() {
    final l = _lectura;
    if (l == null) return;
    final elegidos = l.eventos.where((e) => _elegidos.contains(e.id)).toList();
    if (elegidos.isEmpty) return;
    // desde «Nuevo», una sola cosa: vuelve al formulario para revisarla y guardarla
    if (widget.desdeFormulario && elegidos.length == 1) {
      Navigator.of(context).pop((eventos: elegidos, agregados: false));
      return;
    }
    for (final e in elegidos) {
      widget.agenda.guardarEvento(e);
    }
    final nav = Navigator.of(context);
    final cx = nav.context;
    nav.pop((eventos: elegidos, agregados: true));
    aviso(cx, elegidos.length == 1 ? '«${elegidos.first.titulo}» agendado' : '${elegidos.length} cosas agendadas', icono: Icons.auto_awesome_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final l = _lectura;
    final n = _elegidos.length;
    final completar = widget.desdeFormulario && n == 1;
    return Ventana(
      titulo: 'Pegar de la IA',
      subtitulo: 'El código que te dio el chat',
      icono: Icons.auto_awesome_rounded,
      color: _violeta,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pegá la respuesta del chat (entera o solo el bloque de código). Antes de agregar ves cómo queda cada cosa.', style: ts(13.5, c: p.suave, h: 1.45)),
        const SizedBox(height: 12),
        TextField(
          controller: _codigo,
          // (en el celular NO se abre el teclado solo: se pega con el botón o tocando el cuadro)
          autofocus: !esCelular,
          minLines: 4,
          maxLines: 8,
          onChanged: (_) {
            _t?.cancel();
            _t = Timer(const Duration(milliseconds: 150), _leer);
          },
          style: ts(13, c: p.fuerte, h: 1.4),
          decoration: InputDecoration(hintText: esCelular ? 'Tocá «Pegar» o mantené apretado acá → Pegar' : 'Pegá acá el código (Ctrl+V)', hintStyle: ts(13, c: p.apagado)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Boton('Pegar', icono: Icons.content_paste_rounded, tipo: 'secundario', onTap: _pegar),
          const SizedBox(width: 8),
          if (_codigo.text.isNotEmpty)
            Boton('Borrar', icono: Icons.close_rounded, tipo: 'texto', onTap: () => setState(() {
                  _codigo.clear();
                  _lectura = null;
                })),
          const Spacer(),
          Tooltip(
            message: 'Ver el prompt para la IA',
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).pop('prompt'),
              icon: Icon(Icons.auto_awesome_rounded, size: 16, color: _violetaTexto(p)),
              label: Text('Prompt', maxLines: 1, style: ts(13, w: FontWeight.w700, c: _violetaTexto(p))),
            ),
          ),
        ]),
        if (l != null) ...[
          const SizedBox(height: 14),
          if (l.error != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.ambarFondo, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(Icons.error_outline_rounded, color: p.ambar),
                const SizedBox(width: 10),
                Expanded(child: Text(l.error!, style: ts(13, c: p.suave, h: 1.35))),
              ]),
            ),
          if (l.eventos.isNotEmpty) etiqueta(p, l.eventos.length == 1 ? 'Se entendió esto' : 'Se entendieron ${l.eventos.length} cosas'),
          for (final e in l.eventos)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Checkbox(value: _elegidos.contains(e.id), activeColor: _violeta, onChanged: (v) => setState(() => v == true ? _elegidos.add(e.id) : _elegidos.remove(e.id))),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FilaOcurrencia(o: Ocurrencia.deEvento(_cuando(e), e), conDia: true, ahora: _ahora, onTap: () => setState(() => _elegidos.contains(e.id) ? _elegidos.remove(e.id) : _elegidos.add(e.id))),
                  if (e.telefono.isNotEmpty || e.notas.isNotEmpty || e.permanente)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 4),
                      child: Text(
                        [if (e.telefono.isNotEmpty) 'Tel. ${e.telefono}', if (e.permanente) e.repetir.nombre, if (e.notas.isNotEmpty) e.notas].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ts(12, c: p.tenue),
                      ),
                    ),
                ]),
              ),
            ]),
          for (final m in l.descartados)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('No se puede agregar $m', style: ts(12.5, c: p.rojo))),
        ],
      ]),
      pie: Row(children: [
        Expanded(child: Boton('Cancelar', tipo: 'secundario', expandir: true, onTap: () => Navigator.of(context).pop())),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Boton(
            completar ? 'Completar el formulario' : (n <= 1 ? 'Agregar' : 'Agregar $n'),
            icono: completar ? Icons.edit_note_rounded : Icons.check_rounded,
            color: _violeta,
            expandir: true,
            onTap: n == 0 ? null : _terminar,
          ),
        ),
      ]),
    );
  }
}
