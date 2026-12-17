// =====================================================================================
//  VENTANAS DE LA IA: «Prompt para la IA» y «Pegar de la IA» (como en las otras apps JB)
// =====================================================================================
//   abrirPromptIA   los pasos, la vista previa del prompt (con la tabla AAIERIC y los datos de
//                   hoy: aclaraciones, contactos frecuentes, últimos presupuestos) y «Copiar».
//   abrirPegarIA    pegar el código que dio la IA: muestra cómo quedó el presupuesto (cliente,
//                   ítems, total, avisos) y «Crear presupuesto» (o «Actualizar» si ese mismo
//                   presupuesto ya se pegó antes). Después lo abre en el editor.
//  Se abren desde ☰ (sección «Inteligencia artificial»). La lógica está en lib/datos/ia.dart.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/editor.dart';
import '../datos/ia.dart';
import '../datos/presupuesto.dart';
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/compartir.dart';
import '../../serie/secciones.dart' show esCelular;

const _violeta = Color(0xFF8B5CF6);

String? _base, _tabla;

/// El texto fijo del prompt y la tabla AAIERIC (assets/textos).
Future<(String, String)> textosIA() async => (
      _base ??= await rootBundle.loadString('assets/presupuestos/prompt_ia.txt'),
      _tabla ??= await rootBundle.loadString('assets/presupuestos/tabla_aaieric.txt'),
    );

// ── PROMPT ─────────────────────────────────────────────────────────────────────────────

Future<void> abrirPromptIA(BuildContext context, Editor ed) async {
  final (base, tabla) = await textosIA();
  if (!context.mounted) return;
  await abrirVentana<void>(context, builder: (c) => _PromptIA(ed: ed, texto: armarPromptIA(base, tabla, ed)));
}

class _PromptIA extends StatefulWidget {
  const _PromptIA({required this.ed, required this.texto});
  final Editor ed;
  final String texto;
  @override
  State<_PromptIA> createState() => _PromptIAState();
}

class _PromptIAState extends State<_PromptIA> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final txt = widget.texto;
    final violetaTxt = p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
    Widget paso(int n, String negrita, String resto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 24, height: 24, decoration: BoxDecoration(color: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE), shape: BoxShape.circle), child: Center(child: Text('$n', style: ts(12, w: w8, c: violetaTxt)))),
            const SizedBox(width: 12),
            Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: negrita, style: ts(14, w: w7, c: p.fuerte)), TextSpan(text: resto, style: ts(14, c: p.medio))]), style: ts(14, h: 1.375))),
          ]),
        );
    return MarcoVentana(
      titulo: 'Prompt para la IA',
      icono: Ic.chispas,
      colorIcono: _violeta,
      ancho: 672,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        paso(1, 'Copiá el prompt', ' y pegalo en un chat nuevo (ChatGPT, Gemini, Claude…). Te contesta «Contame el trabajo».'),
        paso(2, 'Contale el trabajo', ' como te salga, por audio o por escrito: qué hay que hacer, dónde y para quién. Si querés, mandale fotos.'),
        paso(3, 'Contestale lo que te pregunte.', ' Calcula con la tabla AAIERIC, con precios redondos, y te muestra la cuenta, el presupuesto y un código.'),
        paso(4, 'Tocá «Pegar de la IA»', ' (en el menú de las tres rayitas) y pegá el código: el presupuesto se arma solo, con tus datos y tus aclaraciones. Si le pedís cambios, pegá el código nuevo y se actualiza el mismo.'),
        Text('El prompt lleva la tabla AAIERIC de noviembre de 2025, la fecha de hoy, tus aclaraciones, tus contactos frecuentes y tus últimos presupuestos. Si la tabla es vieja, la IA te pregunta si la ajusta o si le pasás la nueva (el PDF de aaieric.org.ar).', style: ts(12, c: p.suave, h: 1.6)),
        const SizedBox(height: 20),
        Row(children: [
          const Etiqueta('Vista previa'),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('${fmtNumero(txt.length.toDouble())} caracteres', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w6, c: p.suave)),
            ),
          ),
        ]),
        Container(
          height: 260,
          decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z50, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
          child: Scrollbar(
            controller: _scroll,
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              child: SelectableText(txt, style: TextStyle(fontFamily: 'Consolas', fontFamilyFallback: const ['Courier New', 'monospace'], fontSize: 11.5, height: 1.45, color: p.medio)),
            ),
          ),
        ),
      ]),
      pie: Row(children: [
        Expanded(
          child: BotonCaja('Copiar prompt', tipo: 'violeta', icono: Ic.portapapeles, expandir: true, onTap: () async {
            final entero = await copiarEntero(txt);
            if (!context.mounted) return;
            aviso(context, entero
                ? 'Prompt copiado entero (${milesSerie(txt.length)} caracteres): pegalo en un chat nuevo de la IA${puedeCompartir ? '. Si al pegar sale cortado, pegalo manteniendo apretado el cuadro del chat → «Pegar» (no con la sugerencia del teclado), o usá «Mandar a la IA» → «Como archivo»' : ''}'
                : 'El portapapeles lo cortó. Usá «Mandar a la IA» → «Como archivo»: llega siempre entero.');
          }),
        ),
        if (puedeCompartir) ...[
          const SizedBox(width: 8),
          Expanded(child: BotonCaja('Mandar a la IA', tipo: 'secundario', onTap: () async {
            final ok = await mandarALaIA(context, txt, nombreArchivo: 'Prompt Presupuestos.txt');
            if (!ok && context.mounted) aviso(context, 'No se pudo abrir «Compartir». Usá «Copiar prompt».');
          })),
        ],
      ]),
    );
  }
}

// ── PEGAR ──────────────────────────────────────────────────────────────────────────────

/// Pegar el código de la IA: arma el presupuesto (o actualiza el que ya se pegó) y lo abre.
Future<void> abrirPegarIA(BuildContext context, Editor ed) async {
  final res = await abrirVentana<Object>(context, builder: (c) => _PegarIA(ed: ed));
  if (!context.mounted) return;
  if (res == 'prompt') return abrirPromptIA(context, ed);
  if (res is! LecturaIA) return;
  ed.agregarDeIA(res.presupuesto);
  aviso(context, res.existente != null ? 'Presupuesto actualizado con lo de la IA' : 'Presupuesto creado con lo de la IA');
}

class _PegarIA extends StatefulWidget {
  const _PegarIA({required this.ed});
  final Editor ed;
  @override
  State<_PegarIA> createState() => _PegarIAState();
}

class _PegarIAState extends State<_PegarIA> {
  final _codigo = TextEditingController();
  LecturaIA? _lectura;
  String? _error;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  void _leer() {
    final v = _codigo.text;
    setState(() {
      _error = null;
      _lectura = null;
      if (v.trim().isEmpty) return;
      final r = leerCodigoIA(v, widget.ed);
      if (r is LecturaIA) {
        _lectura = r;
      } else {
        _error = '$r';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final l = _lectura;
    return MarcoVentana(
      titulo: 'Pegar de la IA',
      icono: Ic.chispas,
      colorIcono: _violeta,
      ancho: 620,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pegá el código que te dio la IA (el bloque que empieza con «{»).', style: ts(14, c: p.suave)),
        const SizedBox(height: 12),
        Campo(
          controller: _codigo,
          hint: esCelular ? 'Mantené apretado acá y elegí «Pegar»' : 'Pegá acá el código (Ctrl+V)',
          lineas: 4,
          maxLineas: 8,
          monoespaciada: true,
          estilo: TextStyle(fontFamily: 'Consolas', fontFamilyFallback: const ['Courier New', 'monospace'], fontSize: 12, height: 1.6, color: p.fuerte),
          onChanged: (_) {
            _t?.cancel();
            _t = Timer(const Duration(milliseconds: 150), _leer);
          },
        ),
        const SizedBox(height: 8),
        Row(children: [
          CajaPulsable(
            onTap: () async {
              final d = await Clipboard.getData(Clipboard.kTextPlain);
              if (d?.text != null && d!.text!.trim().isNotEmpty) {
                _codigo.text = d.text!;
                _leer();
              } else if (context.mounted) {
                aviso(context, 'No hay nada copiado: copiá el código en el chat de la IA', 'warn');
              }
            },
            color: p.oscuro ? Z.b(0.05) : Z.z100,
            hoverColor: p.hoverFuerte,
            border: p.borde,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icono(Ic.portapapeles, size: 16, color: p.fuerte), const SizedBox(width: 8), Text('Pegar', style: ts(14, w: w7, c: p.fuerte))]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Pulsable(
              onTap: () => Navigator.of(context).pop('prompt'),
              builder: (c, h) => Text('¿No tenés el código? Copiá el prompt', textAlign: TextAlign.right, style: ts(12, w: w7, c: p.violeta, deco: h ? TextDecoration.underline : null)),
            ),
          ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.oscuro ? const Color(0x4DEF4444) : const Color(0xFFFECACA))),
            child: Text(_error!, style: ts(14, w: w6, c: p.oscuro ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C))),
          ),
        ],
        if (l != null) ...[const SizedBox(height: 18), _resultado(p, l)],
      ]),
      pie: Row(children: [
        Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop())),
        const SizedBox(width: 12),
        Expanded(
          child: BotonCaja(
            l?.existente != null ? 'Actualizar presupuesto' : 'Crear presupuesto',
            tipo: 'violeta',
            icono: Ic.chispas,
            enabled: l != null,
            onTap: l == null ? null : () => Navigator.of(context).pop(l),
          ),
        ),
      ]),
    );
  }

  Widget _resultado(Pal p, LecturaIA l) {
    final x = l.presupuesto;
    final cliente = [x.client['name'], x.client['address']].map((s) => (s ?? '').trim()).where((s) => s.isNotEmpty).join(' · ');
    final items = x.itemsUsados;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (l.existente != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Este presupuesto ya lo pegaste antes: se ACTUALIZA el mismo (queda con su estado: ${nombreEstado(l.existente!.estado)}).', style: ts(13, w: w6, c: p.violeta, h: 1.4)),
        ),
      for (final a in l.avisos)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icono(Ic.alerta, size: 15, color: p.ambarTexto)),
            const SizedBox(width: 8),
            Expanded(child: Text(a, style: ts(13, c: p.ambarTexto, h: 1.4))),
          ]),
        ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.04) : Z.z50, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text((x.job['title'] ?? '').trim().isEmpty ? 'Sin título' : x.job['title']!.trim(), style: ts(16, w: w7, c: p.fuerte)),
          if (cliente.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(cliente, style: ts(13, c: p.suave))),
          if ((x.job['description'] ?? '').trim().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 10), child: Text(x.job['description']!.trim(), maxLines: 4, overflow: TextOverflow.ellipsis, style: ts(13, c: p.medio, h: 1.45))),
          const SizedBox(height: 12),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text('${it.desc.trim()}${parseQty(it.qty) != null ? '  ×${fmtQty(parseQty(it.qty))}' : ''}', style: ts(13, c: p.medio, h: 1.35))),
                const SizedBox(width: 12),
                Text(it.total == null ? 'falta el precio' : fmtMoney(it.total), style: ts(13, w: w7, c: it.total == null ? p.ambarTexto : p.fuerte)),
              ]),
            ),
          Divider(height: 18, color: p.borde),
          Row(children: [
            Expanded(child: Text('TOTAL', style: ts(12, w: w8, c: p.suave, ls: 0.6))),
            Text(fmtMoney(x.total), style: ts(17, w: w8, c: p.fuerte)),
          ]),
          if (x.conMatricula) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Con tu matrícula en el PDF', style: ts(12, w: w6, c: p.azul))),
        ]),
      ),
    ]);
  }
}
