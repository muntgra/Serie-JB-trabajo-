// =====================================================================================
//  VENTANA DE MOVIMIENTO — nuevo / editar gasto o ingreso (openEntry del HTML)
// =====================================================================================
//  Se abre con el + de cada lista, G / I, el panel ☰ o con «Editar» de la ficha (tocar una fila
//  abre primero la FICHA para ver: ficha.dart). El tipo (gasto o
//  ingreso) lo define dónde se abrió y no se cambia. Solo se cierra con la X o Cancelar (un clic
//  afuera no pierde lo escrito).
//  De arriba hacia abajo: MONTO (grande, con la vista previa «= $12.500») · CATEGORÍA o FUENTE
//  (un toque; «Gestionar» abre el selector completo: buscar, crear, renombrar, color, borrar) ·
//  FECHA (flechas ± 1 día y el día en palabras) y HORA opcional («Ahora» / ✕) · DESCRIPCIÓN con
//  formato y links · Eliminar / Duplicar / Cancelar / Guardar (Ctrl+Enter).
//  Validaciones (las del HTML): monto > 0 y < 10^300, fecha válida, categoría elegida, hora
//  HH:MM, descripción de hasta 600 letras y HTML de hasta 20.000.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/descripcion.dart';
import '../datos/gastos.dart';
import '../datos/util.dart';
import 'categorias.dart';
import 'editor_desc.dart';
import 'estilo.dart';
import 'ia.dart';
import '../../serie/vinculos.dart' show BloqueVinculos;
import 'iconos.dart';

/// Abre la ventana. [id] = movimiento a editar; [kind] = 'g' o 'i' para uno nuevo; [semilla] =
/// datos para precargar uno nuevo (Duplicar).
Future<void> abrirMovimiento(BuildContext context, Gastos s, {String? id, String kind = 'g', Mov? semilla}) async {
  final ed = id == null ? null : s.entries.where((e) => e['id'] == id).firstOrNull;
  if (id != null && ed == null) return;
  final res = await abrirVentana<String>(context, builder: (c) => _Movimiento(s: s, ed: ed, kind: kind, semilla: semilla));
  if (!context.mounted || res == null) return;
  if (res == 'ia') {
    await abrirPegarIA(context, s);
    return;
  }
  if (res == 'borrar' && ed != null) {
    borrarConDeshacer(context, s, ed);
  } else if (res == 'duplicar' && ed != null) {
    await duplicarMovimiento(context, s, ed);
  }
}

/// Borra el movimiento y ofrece «Deshacer» (lo usan esta ventana y la ficha: ficha.dart).
void borrarConDeshacer(BuildContext context, Gastos s, Mov ed) {
  final e = s.borrarMovimiento(ed['id'] as String);
  if (e != null) {
    final c = s.catOf(e['k'] as String, e['c']);
    avisoAccion(context, 'Movimiento eliminado: ${(e['t'] as String).isNotEmpty ? e['t'] : c['name']} ${money(Gastos.monto(e))}', 'Deshacer', () => s.deshacerBorrado(e));
  }
}

/// Abre uno nuevo con los mismos datos (sin la fecha ni la hora).
Future<void> duplicarMovimiento(BuildContext context, Gastos s, Mov ed) async {
  final sem = <String, dynamic>{'k': ed['k'], 'a': ed['a'], 't': ed['t'], if (ed['h'] != null) 'h': ed['h'], 'c': ed['c']};
  aviso(context, 'Duplicado: cambiá lo que haga falta y agregalo');
  await abrirMovimiento(context, s, kind: ed['k'] as String, semilla: sem);
}

class _Movimiento extends StatefulWidget {
  const _Movimiento({required this.s, this.ed, required this.kind, this.semilla});
  final Gastos s;
  final Mov? ed, semilla;
  final String kind;
  @override
  State<_Movimiento> createState() => _MovimientoState();
}

class _MovimientoState extends State<_Movimiento> {
  Gastos get s => widget.s;
  late final Mov? src = widget.ed ?? widget.semilla;
  late final String k = (src?['k'] as String?) ?? widget.kind;
  late String? cat = (src != null && src!['k'] == k && s.listaDe(k).any((c) => c['id'] == src!['c'])) ? src!['c'] as String : s.defCat(k);
  late final _monto = TextEditingController(text: src != null ? _montoTexto(Gastos.monto(src!)) : '');
  final _focoMonto = FocusNode();
  late String fecha = (widget.ed?['d'] as String?) ?? s.defaultDate();
  late String hora = (widget.ed?['hr'] as String?) ?? ''; // la hora NO se copia al duplicar
  late final DescControlador _desc = DescControlador(src != null ? descHtml(src!) : '');
  bool _montoMal = false;

  static String _montoTexto(double a) {
    final r = (a * 100).round() / 100;
    return (r == r.truncateToDouble() ? r.toInt().toString() : r.toString()).replaceAll('.', ',');
  }

  @override
  void initState() {
    super.initState();
    _desc.alCambiar = () => setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focoMonto.requestFocus();
      _monto.selection = TextSelection(baseOffset: 0, extentOffset: _monto.text.length);
    });
  }

  @override
  void dispose() {
    _monto.dispose();
    _focoMonto.dispose();
    _desc.dispose();
    super.dispose();
  }

  String get _previa {
    final raw = _monto.text.trim();
    if (raw.isEmpty) return '';
    final n = parseAmount(raw);
    if (n == null || n <= 0) return 'monto no válido';
    if (n >= maxMonto) return 'demasiado grande';
    return money(n) == '\$$raw' ? '' : '= ${moneyC(n, 24)}';
  }

  void _guardar() {
    final amt = parseAmount(_monto.text);
    if (amt != null && amt >= maxMonto) {
      setState(() => _montoMal = true);
      _focoMonto.requestFocus();
      aviso(context, 'Ese monto es demasiado grande (máximo 10³⁰⁰)', 'error');
      return;
    }
    if (amt == null || amt <= 0) {
      setState(() => _montoMal = true);
      _focoMonto.requestFocus();
      aviso(context, 'Poné un monto mayor a cero', 'error');
      return;
    }
    if (parseISO(fecha) == null) {
      aviso(context, 'Elegí una fecha válida', 'error');
      return;
    }
    if (cat == null) {
      aviso(context, 'Elegí ${k == 'g' ? 'una categoría' : 'una fuente'}', 'error');
      return;
    }
    if (hora.isNotEmpty && !horaRE.hasMatch(hora)) {
      aviso(context, 'La hora no es válida (formato HH:MM)', 'error');
      return;
    }
    final html = _desc.html, texto = htmlATexto(html);
    if (texto.length > maxDesc) {
      aviso(context, 'La descripción es muy larga (máximo $maxDesc caracteres)', 'error');
      return;
    }
    if (html.length > maxHtml) {
      aviso(context, 'La descripción tiene demasiado formato o demasiados links', 'error');
      return;
    }
    final data = <String, dynamic>{'k': k, 'd': fecha, 'a': limpiarNum((amt * 100).round() / 100), 't': texto, 'h': tieneFormato(html) ? html : '', 'c': cat};
    if (hora.isNotEmpty) data['hr'] = hora;
    s.guardarMovimiento(data, id: widget.ed?['id'] as String?);
    Navigator.of(context).pop('ok');
  }

  Future<void> _elegirFecha() async {
    final f = parseISO(fecha) ?? DateTime.now();
    final r = await showDatePicker(context: context, initialDate: f, firstDate: DateTime(2000), lastDate: DateTime(2100, 12, 31), locale: const Locale('es', 'AR'));
    if (r != null) setState(() => fecha = iso(r));
  }

  Future<void> _elegirHora() async {
    final m = horaRE.hasMatch(hora) ? hora.split(':') : null;
    final r = await showTimePicker(
      context: context,
      initialTime: m != null ? TimeOfDay(hour: int.parse(m[0]), minute: int.parse(m[1])) : TimeOfDay.now(),
      builder: (c, ch) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: ch!),
    );
    if (r != null) setState(() => hora = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final acento = k == 'g' ? (p.oscuro ? const Color(0xFFF87171) : const Color(0xFFDC2626)) : (p.oscuro ? const Color(0xFF34D399) : const Color(0xFF059669));
    final ed = widget.ed;
    final lbl = ts(11, w: w8, c: p.suave, ls: 1);
    Widget etiqueta(String t, [Widget? derecha]) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [Expanded(child: Text(t.toUpperCase(), style: lbl)), if (derecha != null) derecha]),
        );
    final caja = BoxDecoration(color: p.oscuro ? Z.b(0.03) : Z.n(0.02), borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde));
    final montoCaja = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: _focoMonto.hasFocus ? p.tarjeta : (p.oscuro ? Z.b(0.05) : Z.n(0.04)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _montoMal ? const Color(0xFFEF4444) : (_focoMonto.hasFocus ? acento : p.borde)),
        boxShadow: _focoMonto.hasFocus ? [BoxShadow(color: acento.withValues(alpha: 0.16), spreadRadius: 4)] : null,
      ),
      child: Row(children: [
        Text('\$', style: ts(26, w: w8, c: acento)),
        const SizedBox(width: 6),
        Expanded(
          child: Focus(
            onFocusChange: (_) => setState(() {}),
            child: TextField(
              controller: _monto,
              focusNode: _focoMonto,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _montoMal = false),
              onSubmitted: (_) => _guardar(),
              style: ts(32, w: w8, c: p.fuerte, ls: -0.6),
              cursorColor: p.fuerte,
              decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: '0', hintStyle: ts(32, w: w8, c: p.suave.withValues(alpha: 0.5))),
            ),
          ),
        ),
        ConstrainedBox(constraints: BoxConstraints(maxWidth: ancho * 0.3), child: Text(_previa, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: w7, c: p.suave))),
      ]),
    );
    final chips = Wrap(spacing: 7, runSpacing: 7, children: [
      for (final c in s.listaDe(k)) _Chip(c: c, on: c['id'] == cat, onTap: () => setState(() => cat = c['id'] as String)),
      _Chip(c: const {'name': 'Gestionar', 'color': '#71717a'}, mas: true, onTap: () async {
        final r = await abrirSelector(context, s, k, cat);
        if (!mounted) return;
        setState(() {
          if (r != null) cat = r;
          if (!s.listaDe(k).any((c) => c['id'] == cat)) cat = s.defCat(k);
        });
      }),
    ]);
    final f = parseISO(fecha);
    final fechaCaja = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: caja,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('FECHA', style: lbl),
        const SizedBox(height: 8),
        Row(children: [
          BotonIcono(IcG.left, size: 18, padding: 6, tooltip: 'Día anterior', onTap: () => setState(() => fecha = shiftDay(fecha, -1))),
          Expanded(
            child: CajaPulsable(
              onTap: _elegirFecha,
              color: p.oscuro ? Z.b(0.05) : Z.n(0.04),
              border: p.borde,
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Expanded(child: Text(f == null ? 'Elegí la fecha' : '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}', style: ts(15, w: w6, c: p.fuerte))),
                Icono(IcG.calendar, size: 17, color: p.suave),
              ]),
            ),
          ),
          BotonIcono(IcG.right, size: 18, padding: 6, tooltip: 'Día siguiente', onTap: () => setState(() => fecha = shiftDay(fecha, 1))),
        ]),
        const SizedBox(height: 7),
        Text(dayWords(fecha), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w6, c: p.suave)),
      ]),
    );
    final horaCaja = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: caja,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text('HORA', style: lbl)), Text('OPCIONAL', style: ts(10, w: w7, c: p.suave, ls: 0.8))]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: CajaPulsable(
              onTap: _elegirHora,
              color: p.oscuro ? Z.b(0.05) : Z.n(0.04),
              border: p.borde,
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Expanded(child: Text(hora.isEmpty ? '--:--' : hora, style: ts(15, w: w6, c: hora.isEmpty ? p.suave : p.fuerte))),
                Icono(IcG.clock, size: 17, color: p.suave),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          CajaPulsable(
            onTap: () => setState(() {
              if (hora.isNotEmpty) {
                hora = '';
              } else {
                final n = DateTime.now();
                hora = '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
              }
            }),
            tooltip: hora.isNotEmpty ? 'Quitar la hora' : 'Poner la hora actual',
            color: p.tarjeta,
            border: p.borde,
            radius: 9,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icono(hora.isNotEmpty ? IcG.x : IcG.clock, size: 15, color: p.suave),
              if (hora.isEmpty) ...[const SizedBox(width: 5), Text('Ahora', style: ts(12, w: w7, c: p.suave))],
            ]),
          ),
        ]),
        if (ancho >= 640) ...[const SizedBox(height: 7), Text('Se ve en la lista ampliada', style: ts(12, w: w6, c: p.suave))],
      ]),
    );
    final n = _desc.texto.length;
    final botones = Row(children: [
      if (ed != null) ...[
        CajaPulsable(
          onTap: () => Navigator.of(context).pop('borrar'),
          tooltip: 'Eliminar',
          radius: 16,
          border: const Color(0x59EF4444),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Icono(IcG.trash, size: 18, color: p.rojo400),
        ),
        const SizedBox(width: 8),
        CajaPulsable(
          onTap: () => Navigator.of(context).pop('duplicar'),
          tooltip: 'Duplicar: abre uno nuevo con los mismos datos',
          radius: 16,
          color: p.oscuro ? Z.b(0.05) : Z.n(0.04),
          border: p.borde,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Icono(IcG.copy, size: 18, color: p.fuerte),
        ),
        const SizedBox(width: 8),
      ],
      // (celular angosto: los textos se cortaban —«Canc…», «Guardar …»—; ahí queda solo Guardar a lo
      //  ancho y se cancela con la ✕ de arriba)
      if (ancho >= 440) ...[Expanded(flex: 10, child: BotonCaja('Cancelar', tipo: 'secundario', grande: true, onTap: () => Navigator.of(context).pop())), const SizedBox(width: 8)],
      Expanded(flex: 13, child: BotonCaja(ed != null ? (ancho >= 440 ? 'Guardar cambios' : 'Guardar') : (k == 'g' ? 'Agregar gasto' : 'Agregar ingreso'), grande: true, onTap: _guardar)),
    ]);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.enter, control: true): _guardar},
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(context).height * 0.94),
        child: FondoVentana(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(ancho < 640 ? 18 : 24, 22, ancho < 640 ? 18 : 24, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: k == 'g' ? const Color(0xFFEF4444) : const Color(0xFF10B981), shape: BoxShape.circle)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${ed != null ? 'Editar' : 'Nuevo'} ${k == 'g' ? 'gasto' : 'ingreso'}', style: ts(20, w: w8, c: p.fuerte, ls: -0.4))),
                    // cargar desde el código de la IA (solo al crear)
                    if (ed == null) ...[
                      CajaPulsable(
                        onTap: () => Navigator.of(context).pop('ia'),
                        color: p.oscuro ? const Color(0x1A8B5CF6) : const Color(0xFFF5F3FF),
                        hoverColor: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE),
                        border: p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE),
                        radius: 10,
                        tooltip: 'Pegar el código que te dio la IA',
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icono(Ic.chispas, size: 15, color: p.violeta),
                          const SizedBox(width: 6),
                          Text(ancho < 400 ? 'IA' : 'Pegar de la IA', style: ts(12.5, w: w7, c: p.violeta)),
                        ]),
                      ),
                      const SizedBox(width: 6),
                    ],
                    BotonIcono(IcG.x, onTap: () => Navigator.of(context).pop(), tooltip: 'Cerrar'),
                  ]),
                  // (Serie JB: si este ingreso salió de una jornada —«Anotar en Gastos»—, botón para ir
                  //  a esa jornada y a su presupuesto; ver lib/serie/vinculos.dart)
                  if (ed != null) BloqueVinculos(de: (v) => v.deMovimiento(ed['id'] as String?), espacioArriba: 16),
                  const SizedBox(height: 18),
                  etiqueta('Monto'),
                  montoCaja,
                  const SizedBox(height: 20),
                  etiqueta(k == 'g' ? 'Categoría' : 'Fuente', Text('${s.listaDe(k).length} ${k == 'g' ? 'categorías' : 'fuentes'}', style: ts(11, w: w6, c: p.suave))),
                  chips,
                  const SizedBox(height: 20),
                  ancho >= 640
                      ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: 145, child: fechaCaja), const SizedBox(width: 12), Expanded(flex: 100, child: horaCaja)]))
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [fechaCaja, const SizedBox(height: 12), horaCaja]),
                  const SizedBox(height: 20),
                  etiqueta('Descripción', Text('$n / $maxDesc', style: ts(11, w: w6, c: n > maxDesc ? const Color(0xFFEF4444) : p.suave))),
                  EditorDesc(
                    controlador: _desc,
                    alGuardar: _guardar,
                    placeholder: k == 'g' ? 'Qué gastaste… (negrita, listas y links: elegí el texto y tocá el link)' : 'De dónde entró… (negrita, listas y links: elegí el texto y tocá el link)',
                  ),
                ]),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(ancho < 640 ? 18 : 24, 10, ancho < 640 ? 18 : 24, 14),
              child: Column(children: [
                botones,
                if (ancho >= 640) ...[const SizedBox(height: 10), Text('Ctrl + Enter para guardar', style: ts(11, c: p.suave))],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Chip de categoría/fuente de un toque (.cchip); el elegido lleva tilde.
class _Chip extends StatelessWidget {
  const _Chip({required this.c, this.on = false, this.mas = false, required this.onTap});
  final Map c;
  final bool on, mas;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final col = colorDe(c['color'] as String?);
    return Pulsable(
      onTap: onTap,
      tooltip: mas ? 'Buscar, crear, renombrar, cambiar color o borrar' : null,
      builder: (cx, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: on ? Color.alphaBlend(col.withValues(alpha: 0.17), p.tarjeta) : (p.oscuro ? Z.b(0.05) : Z.n(0.04)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? col.withValues(alpha: 0.7) : (h ? Color.lerp(p.borde, col, 0.45)! : p.borde)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (mas) Icono(IcG.pencil, size: 14, color: h ? p.fuerte : p.suave) else Container(width: 9.6, height: 9.6, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(mas ? 'Gestionar' : (c['name'] as String).toUpperCase(), style: ts(11.5, w: mas ? w7 : w8, c: on || h ? p.fuerte : p.suave, ls: mas ? 0 : 0.4)),
          if (on) ...[const SizedBox(width: 6), Icono(IcG.check, size: 14, color: col)],
        ]),
      ),
    );
  }
}
