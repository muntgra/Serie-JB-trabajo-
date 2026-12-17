// =====================================================================================
//  VENTANAS DE LA IA: «Prompt para la IA» y «Pegar de la IA» (como en el Registro de Trabajo JB)
// =====================================================================================
//   abrirPromptIA   pasos, «Qué lleva el prompt» (categorías y fuentes / lo cargado en los últimos
//                   días, como «Lugares / Contactos» en Registro de Trabajo), vista previa y
//                   «Copiar prompt» / «Mandar a la IA».
//   abrirPegarIA    pegar el código que dio la IA: cómo se entendió cada movimiento (tipo,
//                   fecha, hora, monto, categoría), cuáles ya estaban cargados (no se repiten) y
//                   «Agregar N». Se agregan en un solo paso, con «Deshacer».
//  Se abren desde ☰ (sección «Inteligencia artificial») y desde «Nuevo gasto / ingreso»
//  (botón «Pegar de la IA»). La lógica está en lib/datos/ia.dart.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/gastos.dart';
import '../datos/ia.dart';
import '../datos/util.dart';
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/compartir.dart';
import '../../serie/secciones.dart' show esCelular;

const _violeta = Color(0xFF8B5CF6);

String? _base;
Future<String> textoBaseIA() async => _base ??= await rootBundle.loadString('assets/gastos/prompt_ia.txt');

// ── PROMPT ─────────────────────────────────────────────────────────────────────────────

Future<void> abrirPromptIA(BuildContext context, Gastos s) async {
  final base = await textoBaseIA();
  if (!context.mounted) return;
  await abrirVentana<void>(context, builder: (c) => _PromptIA(s: s, base: base));
}

class _PromptIA extends StatefulWidget {
  const _PromptIA({required this.s, required this.base});
  final Gastos s;
  final String base;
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
    final s = widget.s;
    final txt = armarPromptIA(widget.base, s);
    final violetaTxt = p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
    final o = s.iaOpciones;
    int costo(String k) => caracteres(armarPromptIA(widget.base, s, opciones: {...o, k: true})) - caracteres(armarPromptIA(widget.base, s, opciones: {...o, k: false}));
    // (igual que «Qué lleva el prompt» de Registro de Trabajo)
    Widget opcion(String k, String titulo, String desc, String cuantos) {
      final on = o[k] == true;
      void cambiar(bool v) => setState(() => s.cambiarOpcionIA(k, v));
      return Pulsable(
        onTap: () => cambiar(!on),
        builder: (c, h) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: on ? (p.oscuro ? const Color(0x0D8B5CF6) : const Color(0x80F5F3FF)) : Colors.transparent, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? (p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE)) : p.borde)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Casilla(valor: on, onChanged: cambiar, color: const Color(0xFF7C3AED)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: ts(14, w: w7, c: p.fuerte)),
                const SizedBox(height: 2),
                Text(desc, style: ts(12, c: p.suave, h: 1.35)),
                const SizedBox(height: 4),
                Text('$cuantos · ${on ? 'suma' : 'sumaría'} ${numeroAR(costo(k))} caracteres', style: ts(11, w: w7, c: violetaTxt)),
              ]),
            ),
          ]),
        ),
      );
    }

    final nRec = recientesIA(s).length;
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
        paso(1, 'Copiá el prompt', ' y pegalo en un chat nuevo (ChatGPT, Gemini, Claude…). Te contesta «Pasame los gastos».'),
        paso(2, 'Dictale lo que gastaste o cobraste', ': «hoy a las 3 gasté 3.500 en el súper», «ayer cobré 250 lucas del sueldo». La IA elige la categoría.'),
        paso(3, 'Con cada mensaje te da la lista y el código.', ' Copiá el código.'),
        paso(4, 'Tocá «Pegar de la IA»', ' (en ☰ o en «Nuevo gasto») y pegalo: revisás y se agregan solos. Lo que ya cargaste no se repite.'),
        Text('Si cambiás o agregás categorías, copiá el prompt otra vez en un chat nuevo: siempre sale con tus categorías y fuentes al día.', style: ts(12, c: p.suave, h: 1.6)),
        const SizedBox(height: 20),
        const Etiqueta('Qué lleva el prompt'),
        Builder(builder: (c) {
          final a = opcion('listas', 'Categorías y fuentes', 'La IA usa tus nombres exactos. Sin la lista, inventa nombres y al pegar se crean categorías nuevas.', '${s.cats.length} categorías y ${s.srcs.length} fuentes');
          final b = opcion('recientes', 'Lo cargado en los últimos $diasRecientesIA días', 'Para seguir en un chat NUEVO cuando el anterior se llenó: la IA sabe qué ya está y no lo repite (y podés pedirle corregir algo).', '$nRec ${nRec == 1 ? 'movimiento' : 'movimientos'}');
          // celular: una debajo de la otra; PC: lado a lado, del mismo alto
          if (MediaQuery.sizeOf(c).width < 600) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 8), b]);
          return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));
        }),
        const SizedBox(height: 20),
        Row(children: [
          const Etiqueta('Vista previa'),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('${numeroAR(caracteres(txt))} caracteres · ${s.cats.length} categorías y ${s.srcs.length} fuentes', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w6, c: p.suave)),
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
          child: BotonCaja('Copiar prompt', tipo: 'violeta', icono: Ic.portapapeles, onTap: () async {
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
            final ok = await mandarALaIA(context, txt, nombreArchivo: 'Prompt Registro de Gastos.txt');
            if (!ok && context.mounted) aviso(context, 'No se pudo abrir «Compartir». Usá «Copiar prompt».');
          })),
        ],
      ]),
    );
  }
}

// ── PEGAR ──────────────────────────────────────────────────────────────────────────────

/// Pegar el código de la IA y agregar los movimientos. Devuelve cuántos se agregaron.
Future<int> abrirPegarIA(BuildContext context, Gastos s) async {
  final res = await abrirVentana<Object>(context, builder: (c) => _PegarIA(s: s));
  if (!context.mounted) return 0;
  if (res == 'prompt') {
    await abrirPromptIA(context, s);
    return 0;
  }
  if (res is! List<MovIA> || res.isEmpty) return 0;
  final antes = s.foto();
  final ids = aplicarIA(s, res);
  final n = ids.length;
  final corregidos = {for (final m in res) if (m.corrige != null) m.corrige!['id'] as String};
  final nc = ids.where(corregidos.contains).length, na = n - nc;
  final texto = [
    if (na > 0) na == 1 ? 'Se agregó 1 movimiento de la IA' : 'Se agregaron $na movimientos de la IA',
    if (nc > 0) nc == 1 ? '${na > 0 ? 'se corrigió' : 'Se corrigió'} 1' : '${na > 0 ? 'se corrigieron' : 'Se corrigieron'} $nc',
  ].join(' y ');
  avisoAccion(context, texto, 'Deshacer', () {
    s.volverAFoto(antes);
    // (lo agregado y deshecho no va a la papelera: se borra del todo; lo corregido vuelve a como estaba)
    for (final id in ids) {
      if (!corregidos.contains(id)) s.borrarDefinitivo('m:$id');
    }
  });
  return n;
}

class _PegarIA extends StatefulWidget {
  const _PegarIA({required this.s});
  final Gastos s;
  @override
  State<_PegarIA> createState() => _PegarIAState();
}

class _PegarIAState extends State<_PegarIA> {
  final _codigo = TextEditingController();
  LecturaIA? _lectura;
  String? _error;
  Timer? _t;
  final _elegidos = <int>{};
  /// correcciones que el usuario prefiere agregar como movimiento nuevo (sin reemplazar)
  final _comoNuevo = <int>{};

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
      _elegidos.clear();
      _comoNuevo.clear();
      if (v.trim().isEmpty) return;
      try {
        final l = parsearCodigoIA(widget.s, v);
        _lectura = l;
        // los que ya estaban cargados van sin marcar (no se repiten)
        for (var i = 0; i < l.movimientos.length; i++) {
          if (!l.movimientos[i].yaEsta) _elegidos.add(i);
        }
      } on FormatException catch (e) {
        _error = e.message;
      } catch (_) {
        _error = 'No se pudo leer el código.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final l = _lectura;
    final n = _elegidos.length;
    final chico = MediaQuery.sizeOf(context).width < 600;
    return MarcoVentana(
      titulo: 'Pegar de la IA',
      icono: Ic.chispas,
      colorIcono: _violeta,
      ancho: 600,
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
        if (l != null) ...[const SizedBox(height: 18), ..._resultado(p, l)],
      ]),
      pie: Row(children: [
        Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop())),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: BotonCaja(
            n == 0 ? 'Agregar' : (chico ? 'Agregar $n' : (n == 1 ? 'Agregar 1 movimiento' : 'Agregar $n movimientos')),
            tipo: 'violeta',
            enabled: n > 0,
            onTap: () => Navigator.of(context).pop([for (final i in _elegidos.toList()..sort()) _comoNuevo.contains(i) ? l!.movimientos[i].comoNuevo() : l!.movimientos[i]]),
          ),
        ),
      ]),
    );
  }

  List<Widget> _resultado(Pal p, LecturaIA l) {
    final ya = l.movimientos.where((m) => m.yaEsta).length;
    final w = <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          '${l.movimientos.length == 1 ? 'Se entiende así' : 'Trae ${l.movimientos.length} movimientos'}${ya > 0 ? ' · ${ya == 1 ? '1 ya estaba cargado' : '$ya ya estaban cargados'}' : ''}'.toUpperCase(),
          style: ts(12, w: w7, c: p.suave, ls: 0.6),
        ),
      ),
    ];
    for (var i = 0; i < l.movimientos.length; i++) {
      final m = l.movimientos[i];
      final on = _elegidos.contains(i);
      final mov = m.mov;
      final k = mov['k'] as String;
      final f = parseISO(mov['d'] as String)!;
      final cat = m.catNueva ? null : widget.s.listaDe(k).where((c) => c['id'] == mov['c']).firstOrNull;
      final color = colorDe((cat?['color'] as String?) ?? '#8b5cf6');
      final lineas = (mov['t'] as String).split('\n');
      w.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Pulsable(
          onTap: () => setState(() => on ? _elegidos.remove(i) : _elegidos.add(i)),
          builder: (c, h) => Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              color: on ? (p.oscuro ? const Color(0x0D8B5CF6) : const Color(0x80F5F3FF)) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? (p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE)) : p.borde),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Casilla(valor: on, onChanged: (v) => setState(() => v ? _elegidos.add(i) : _elegidos.remove(i)), color: const Color(0xFF7C3AED)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(lineas.first, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: on ? p.fuerte : p.suave))),
                    const SizedBox(width: 10),
                    Text('${k == 'g' ? '−' : '+'}${money(Gastos.monto(mov))}', style: ts(14, w: w8, c: k == 'g' ? p.rojo400 : p.verde)),
                  ]),
                  if (lineas.length > 1) Padding(padding: const EdgeInsets.only(top: 2), child: Text(lineas.skip(1).join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave, h: 1.35))),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('${k == 'g' ? 'Gasto' : 'Ingreso'} · ${dias[diaSemana(f)].substring(0, 3)} ${f.day}/${f.month}/${f.year}${mov['hr'] != null ? ' · ${mov['hr']}' : ''}', style: ts(12, w: w6, c: p.suave)),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(m.categoria, style: ts(11.5, w: w7, c: p.medio)),
                      if (m.catNueva) Text(' (nueva: se crea)', style: ts(11.5, w: w6, c: p.violeta)),
                    ]),
                  ]),
                  if (m.yaEsta) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Ya está cargado: no se agrega de nuevo (marcalo si igual lo querés).', style: ts(12, w: w6, c: p.suave))),
                  if (m.corrige != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(
                          _comoNuevo.contains(i)
                              ? '➕ Se agrega como uno nuevo (el de ${money(Gastos.monto(m.corrige!))} que ya tenías queda).'
                              : '✏️ Corrige al que ya tenías (${money(Gastos.monto(m.corrige!))}): se reemplaza, no queda repetido.',
                          style: ts(12, w: w6, c: p.violeta, h: 1.35),
                        ),
                        Pulsable(
                          onTap: () => setState(() => _comoNuevo.contains(i) ? _comoNuevo.remove(i) : _comoNuevo.add(i)),
                          builder: (c, h) => Text(_comoNuevo.contains(i) ? 'Mejor corregirlo' : 'No, es otro: agregarlo aparte', style: ts(12, w: w7, c: p.violeta, deco: TextDecoration.underline)),
                        ),
                      ]),
                    ),
                  if (m.parecido) Padding(padding: const EdgeInsets.only(top: 6), child: Text('⚠️ Ya tenés uno ese día con el mismo monto y otra descripción: si es una corrección, desmarcalo y editá el que tenés.', style: ts(12, w: w6, c: const Color(0xFFD97706), h: 1.35))),
                ]),
              ),
            ]),
          ),
        ),
      ));
    }
    if (l.avisos.isNotEmpty) {
      w.add(Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: p.oscuro ? const Color(0x1AF59E0B) : const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.oscuro ? const Color(0x4DF59E0B) : const Color(0xFFFDE68A))),
        child: Text(l.avisos.join('\n'), style: ts(12.5, w: w6, c: p.oscuro ? const Color(0xFFFCD34D) : const Color(0xFFB45309), h: 1.45)),
      ));
    }
    return w;
  }
}
