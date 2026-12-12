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
// =====================================================================================

import 'dart:io';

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
