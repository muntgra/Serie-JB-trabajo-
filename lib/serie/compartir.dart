// =====================================================================================
//  COPIAR / MANDAR TEXTOS LARGOS (los prompts para la IA de las tres secciones)
// =====================================================================================
//  En el celular, el prompt de Registro de Trabajo (el más largo: ~30.000 caracteres más tus
//  listas) a veces llegaba CORTADO al chat de la IA. El texto se copia entero; lo que lo corta
//  es el camino del pegado (la sugerencia del portapapeles del teclado, o el cuadro de algunas
//  apps). Por eso:
//    · [copiarEntero]: copia y relee el portapapeles para confirmar que quedó entero;
//    · [compartirTexto] (solo celular): «Mandar a la IA» — el texto va DIRECTO a la app que
//      elijas (ChatGPT, Gemini, Claude…) con el «Compartir» de Android, sin portapapeles ni
//      teclado de por medio (MainActivity.kt, canal «seriejb/compartir»).
//    · [compartirArchivo] (solo celular, dic 2026: «el prompt de gastos me queda cortado»): el
//      prompt va como ARCHIVO .txt adjunto, con un mensaje corto que le dice a la IA que lo lea y
//      lo siga. Un archivo no lo corta ni el teclado ni la app que lo recibe. [mandarALaIA] ofrece
//      las dos formas (archivo, recomendada; o texto).
// =====================================================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _canal = MethodChannel('seriejb/compartir');

/// «Mandar a la IA» solo existe en el celular.
bool get puedeCompartir => Platform.isAndroid;

/// Abre el «Compartir» de Android con [texto]. false si no se pudo.
Future<bool> compartirTexto(String texto, {String titulo = 'Mandar a…'}) async {
  try {
    return await _canal.invokeMethod<bool>('texto', {'texto': texto, 'titulo': titulo}) ?? false;
  } catch (_) {
    return false;
  }
}

/// Abre el «Compartir» de Android con [texto] como archivo .txt adjunto ([nombre]) y [mensaje].
Future<bool> compartirArchivo(String texto, {required String nombre, required String mensaje, String titulo = 'Mandar a…'}) async {
  try {
    return await _canal.invokeMethod<bool>('archivo', {'texto': texto, 'nombre': nombre, 'mensaje': mensaje, 'titulo': titulo}) ?? false;
  } catch (_) {
    return false;
  }
}

/// «Mandar a la IA» (celular): pregunta cómo (archivo —siempre entero— o texto) y lo manda.
/// false si no se pudo abrir «Compartir».
Future<bool> mandarALaIA(BuildContext context, String texto, {required String nombreArchivo}) async {
  final forma = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('¿Cómo se lo mando a la IA?', style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ListTile(
          leading: const Icon(Icons.description_rounded),
          title: const Text('Como archivo (recomendado)'),
          subtitle: const Text('Llega siempre entero: la IA recibe el prompt adjunto y lo lee completo.'),
          onTap: () => Navigator.of(c).pop('archivo'),
        ),
        ListTile(
          leading: const Icon(Icons.notes_rounded),
          title: const Text('Como texto'),
          subtitle: const Text('Va escrito en el mensaje. Algunas apps cortan los textos muy largos.'),
          onTap: () => Navigator.of(c).pop('texto'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (forma == null) return true;
  if (forma == 'archivo') {
    return compartirArchivo(texto,
        nombre: nombreArchivo,
        titulo: 'Mandar el prompt a…',
        mensaje: 'Te adjunto mi prompt en un archivo. Leelo ENTERO y seguí sus instrucciones al pie de la letra desde ahora en este chat (empezá respondiendo lo que dice que respondas al primer mensaje).');
  }
  return compartirTexto(texto, titulo: 'Mandar el prompt a…');
}

/// Copia [texto] y comprueba que el portapapeles lo tiene entero. Devuelve false si quedó cortado.
Future<bool> copiarEntero(String texto) async {
  await Clipboard.setData(ClipboardData(text: texto));
  try {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text;
    return t == null || t.length >= texto.length;
  } catch (_) {
    return true;
  }
}

/// «36.512»
String milesSerie(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
