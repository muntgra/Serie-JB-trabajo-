// =====================================================================================
//  PANEL ☰ — el menú (se abre con ☰ o arrastrando desde el borde izquierdo)
// =====================================================================================
//  Arriba, si hay un presupuesto abierto, una tarjeta con ESE presupuesto (trabajo, cliente,
//  total, estado, cuándo se bajó el PDF) y sus acciones. Después, lo de todos:
//    Este presupuesto .... Descargar el PDF (Ctrl+S) · Imprimir (Ctrl+P) · Nuevo a partir de este ·
//                          Exportar su .json (formato del HTML) · Eliminar
//    Presupuestos ........ Ver todos (vuelve a la lista) · Presupuesto nuevo (Ctrl+N) · Papelera
//    Inteligencia artificial  «Pegar de la IA» (armar el presupuesto con el código de la IA) y
//                          «Prompt para la IA» (con la tabla AAIERIC y los datos de hoy): ia.dart.
//    Contactos y lugares . Contactos frecuentes · Lugares frecuentes (se arman solos con los
//                          presupuestos; acá se miran y se corrigen: frecuentes_ui.dart).
//    Sincronización ...... «Sincronizar con el celular» (PC) / «con la PC» (celular), con un
//                          puntito: verde al día, ámbar esperando, gris apagada (sincro_ui.dart).
//    Respaldo ............ Exportar respaldo (UN .json con todo) · Importar .json (respaldo o
//                          presupuestos sueltos, varios a la vez; Ctrl+O)
//    Dónde se guardan .... (PC) los PDF: Descargas o una carpeta elegida (la de Google Drive), y
//                          si cada presupuesto va en su propia carpeta.
//    Apariencia .......... Automático (oscuro de 19 a 7, el predeterminado), Claro, Oscuro.
// =====================================================================================

import 'dart:io';

import 'package:flutter/material.dart';

import '../datos/editor.dart';
import '../datos/presupuesto.dart' show fmtMoney, fechaLarga, isoDia;
import '../datos/red.dart';
import 'acciones.dart';
import 'estados.dart';
import 'estilo.dart';
import 'frecuentes_ui.dart';
import 'ia.dart';
import 'iconos.dart';
import 'lista.dart' show tituloDe, eliminarConDeshacer;
import 'papelera.dart';
import 'sincro_ui.dart';
import '../../serie/cambiar.dart';
import '../../serie/secciones.dart';
import '../../serie/ventanas_frecuentes.dart';

class PanelMenu extends StatelessWidget {
  const PanelMenu({super.key, required this.editor, required this.alCerrar, required this.pantalla, required this.alNuevo, required this.alVolver, this.sincro, this.alBuscar});
  /// «Ver sus presupuestos» de un contacto o un lugar: la lista filtrada por ese texto.
  final void Function(String texto)? alBuscar;
  final Editor editor;
  /// Sincronización PC ↔ celular (null en las pruebas de pantalla: no se muestra).
  final Sincronizador? sincro;
  /// El contexto de la pantalla principal: las acciones siguen después de cerrar el menú (el del
  /// menú ya no existe para mostrar un aviso o un diálogo).
  final BuildContext pantalla;
  final VoidCallback alCerrar, alNuevo, alVolver;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([editor, ?sincro]), builder: (c, _) => _armar(c));

  Widget _armar(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final w = ancho >= 768 ? 420.0 : ancho;
    final pc = !Platform.isAndroid && ancho >= 640;
    final pr = editor.actual;
    void accion(Future<void> Function() f) {
      alCerrar();
      f();
    }

    (Color, Color) tono(Color claroFondo, Color claroTexto, Color oscuroFondo, Color oscuroTexto) => p.oscuro ? (oscuroFondo, oscuroTexto) : (claroFondo, claroTexto);
    final azul = tono(const Color(0xFFDBEAFE), const Color(0xFF1D4ED8), const Color(0x4D1E3A8A), const Color(0xFF60A5FA));
    final gris = tono(const Color(0xFFF4F4F5), const Color(0xFF52525B), const Color(0x1AFFFFFF), const Color(0xFFD4D4D8));
    final verde = tono(const Color(0xFFD1FAE5), const Color(0xFF047857), const Color(0x33065F46), const Color(0xFF34D399));
    final violeta = tono(const Color(0xFFF3E8FF), const Color(0xFF7E22CE), const Color(0x4D581C87), const Color(0xFFD8B4FE));
    final rojo = tono(const Color(0xFFFEE2E2), const Color(0xFFB91C1C), const Color(0x337F1D1D), const Color(0xFFF87171));

    Widget tarjeta(List<String> icono, (Color, Color) t, String titulo, String sub, VoidCallback onTap, {String? atajo, Widget? cola, Color? punto}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Pulsable(
            onTap: onTap,
            builder: (c, h) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: h ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : (p.oscuro ? const Color(0xFF131315) : Z.blanco), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde), boxShadow: sombraSm),
              child: Row(children: [
                AnimatedScale(
                  scale: h ? 1.1 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: t.$1, borderRadius: BorderRadius.circular(12)), child: Icono(icono, size: 22, color: t.$2)),
                    // puntito de estado (sincronización: verde / ámbar / gris)
                    if (punto != null)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(width: 13, height: 13, decoration: BoxDecoration(color: punto, shape: BoxShape.circle, border: Border.all(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, width: 2.5))),
                      ),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
                    const SizedBox(height: 2),
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave, h: 1.3)),
                  ]),
                ),
                ?cola,
                if (atajo != null && pc)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.borde)),
                    child: Text(atajo, style: ts(10, w: w7, c: p.suave)),
                  ),
              ]),
            ),
          ),
        );
    Widget seccion(String t, String ayuda) => Padding(
          padding: const EdgeInsets.only(left: 8, right: 8, bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.toUpperCase(), style: ts(11.5, w: w8, c: p.suave, ls: 1)),
            const SizedBox(height: 3),
            Text(ayuda, style: ts(12, c: p.tenue, h: 1.35)),
          ]),
        );
    const entre = SizedBox(height: 22);
    final donde = Platform.isAndroid ? 'Elegís dónde guardarlo (Descargas, Google Drive…).' : 'Va directo a la carpeta de «Dónde se guardan los PDF».';
    final enPapelera = editor.enPapelera;
    final n = editor.lista.length;

    return Container(
      width: w,
      height: double.infinity,
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF18181B) : Z.blanco, border: Border(right: BorderSide(color: p.borde))),
      child: Column(children: [
        Container(
          padding: EdgeInsets.fromLTRB(24, 20 + MediaQuery.paddingOf(context).top, 16, 20),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            Expanded(child: Text('Presupuestos JB', style: ts(20, w: w7, c: p.fuerte))),
            BotonIcono(IcG.x, onTap: alCerrar, size: 22, padding: 12, tooltip: 'Cerrar el menú'),
          ]),
        ),
        Expanded(
          child: ListView(padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + MediaQuery.paddingOf(context).bottom), children: [
            // (Serie JB, celular: saltar a la pantalla general o a otra sección)
            if (hayCambiarSeccion) ...[CambiarSeccion(aca: Seccion.presupuestos, antes: alCerrar), entre],
            if (pr != null) ...[
              _Resumen(editor: editor),
              entre,
              seccion('Este presupuesto', 'El PDF es lo que le mandás al cliente. $donde'),
              tarjeta(Ic.descargar, azul, 'Descargar el PDF', 'Para mandárselo al cliente por WhatsApp o mail', () => accion(() => descargarPdf(pantalla, editor)), atajo: 'Ctrl S'),
              tarjeta(Ic.impresora, gris, 'Imprimir', 'La misma hoja, en papel o como PDF', () => accion(() => imprimir(pantalla, editor)), atajo: 'Ctrl P'),
              tarjeta(Ic.copiar, gris, 'Nuevo a partir de este', 'Para un trabajo parecido: quedan el trabajo y los ítems, se vacía el cliente', () => accion(() async => editor.nuevoDesdeEste())),
              tarjeta(IcG.braces, gris, 'Exportar su .json', 'Solo este presupuesto, en el formato del HTML', () => accion(() => exportarJsonDe(pantalla, editor, pr))),
              tarjeta(Ic.tacho, rojo, 'Eliminar este presupuesto', 'Va a la papelera: se puede recuperar', () => accion(() async => eliminarConDeshacer(pantalla, editor, pr))),
              entre,
            ],
            seccion('Presupuestos', n == 0 ? 'Todavía no hay ninguno.' : 'Hay $n guardados en ${Platform.isAndroid ? 'este celular' : 'esta PC'}. Se guardan solos.'),
            if (pr != null) tarjeta(IcG.lista, azul, 'Ver todos', 'Volver a la lista de presupuestos', () => accion(() async => alVolver()), atajo: 'Esc'),
            tarjeta(Ic.mas, pr == null ? azul : gris, 'Presupuesto nuevo', 'Con tus datos y las aclaraciones de siempre', () => accion(() async => alNuevo()), atajo: 'Ctrl N'),
            tarjeta(Ic.tacho, gris, 'Papelera', enPapelera == 0 ? 'Vacía. Lo que elimines queda acá 180 días' : '$enPapelera ${enPapelera == 1 ? 'presupuesto eliminado' : 'presupuestos eliminados'}: se pueden recuperar', () => accion(() => abrirPapelera(pantalla, editor))),
            entre,
            seccion('Inteligencia artificial', 'Contale el trabajo a la IA: te pregunta lo que falta y lo calcula con la tabla AAIERIC, con precios redondos.'),
            tarjeta(Ic.chispas, violeta, 'Pegar de la IA', 'Armar el presupuesto con el código que te dio la IA', () => accion(() => abrirPegarIA(pantalla, editor))),
            tarjeta(Ic.portapapeles, violeta, 'Prompt para la IA', 'Copiarlo una vez en un chat nuevo (ChatGPT, Gemini, Claude…)', () => accion(() => abrirPromptIA(pantalla, editor))),
            entre,
            seccion('Contactos y lugares', 'Se arman solos con tus presupuestos. Al escribir el nombre o la dirección del cliente, te completan el resto.'),
            tarjeta(Ic.grupo, violeta, 'Contactos frecuentes', '${editor.contactos.length} ${editor.contactos.length == 1 ? 'contacto' : 'contactos'}: teléfono, direcciones y sus presupuestos', () => accion(() async {
                  // (Serie JB: la MISMA ventana en todas las secciones, lib/serie/ventanas_frecuentes.dart)
                  if (!VentanasFrecuentes.contactos(pantalla)) await abrirContactos(pantalla, editor, alVerPresupuestos: alBuscar);
                })),
            tarjeta(Ic.pin, azul, 'Lugares frecuentes', '${editor.lugares.length} ${editor.lugares.length == 1 ? 'lugar' : 'lugares'}: calle, altura, link de Google Maps y quién está ahí', () => accion(() async {
                  if (!VentanasFrecuentes.lugares(pantalla)) await abrirLugares(pantalla, editor, alVerPresupuestos: alBuscar);
                })),
            // Serie JB: la sincronización es una sola, en la pantalla general (lib/serie/sincro_serie.dart)
            if (sincro != null && serie == null) ...[
              entre,
              seccion('Sincronización', 'La PC y el celular con los mismos presupuestos, solo por el Wi-Fi de tu casa.'),
              tarjeta(Ic.wifi, azul, sincro!.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC', _subSincro(sincro!), () => accion(() => abrirSincronizacion(pantalla, sincro!)), punto: colorSincro(sincro!.estado)),
            ],
            entre,
            seccion('Respaldo', 'UN solo archivo .json con todo. Guardalo en Drive de vez en cuando: el del mes se reemplaza.'),
            tarjeta(Ic.guardar, verde, 'Exportar respaldo', 'Todos los presupuestos, la papelera y tus datos', () => accion(() => exportarRespaldo(pantalla, editor))),
            tarjeta(Ic.subir, gris, 'Importar .json', 'Un respaldo, o presupuestos sueltos (varios a la vez, también los del HTML)', () => accion(() => importar(pantalla, editor)), atajo: 'Ctrl O'),
            if (!Platform.isAndroid) ...[
              entre,
              seccion('Dónde se guardan los PDF', 'Por ejemplo, tu carpeta de presupuestos de Google Drive. Es de esta PC.'),
              _Destino(editor: editor, pantalla: pantalla, alCerrar: alCerrar),
            ],
            entre,
            seccion('Apariencia', 'Claro, oscuro o que cambie solo según la hora. Es de este aparato.'),
            _SelectorTema(editor: editor),
          ]),
        ),
      ]),
    );
  }
}

class _SelectorTema extends StatelessWidget {
  const _SelectorTema({required this.editor});
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget opcion(String modo, String texto, List<String> icono) {
      final on = editor.modoTema == modo;
      return Expanded(
        child: CajaPulsable(
          onTap: () => editor.cambiarTema(modo),
          color: on ? (p.oscuro ? Z.b(0.12) : Z.blanco) : Colors.transparent,
          hoverColor: on ? null : p.hover,
          radius: 12,
          shadow: on ? sombraSm : null,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            Icono(icono, size: 20, color: on ? p.fuerte : p.tenue),
            const SizedBox(height: 4),
            Text(texto, style: ts(12, w: on ? w7 : w5, c: on ? p.fuerte : p.suave)),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
        child: Row(children: [opcion('auto', 'Automático', IcG.auto), const SizedBox(width: 4), opcion('light', 'Claro', IcG.sun), const SizedBox(width: 4), opcion('dark', 'Oscuro', IcG.moon)]),
      ),
      if (editor.modoTema == 'auto') Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Text('Automático: claro de 7:00 a 18:59 y oscuro de noche.', style: ts(12, c: p.tenue))),
    ]);
  }
}

/// Tarjeta con el presupuesto ABIERTO: trabajo, cliente, total, estado y el nombre del PDF.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.editor});
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final pr = editor.p;
    final cliente = (pr.client['name'] ?? '').trim();
    String? bajado;
    if (pr.pdf > 0) {
      final d = DateTime.fromMillisecondsSinceEpoch(pr.pdf);
      bajado = 'PDF descargado el ${fechaLarga(isoDia(d))} a las ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: p.oscuro ? [const Color(0xFF1C2540), const Color(0xFF131315)] : [const Color(0xFFEFF6FF), Z.blanco]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.oscuro ? const Color(0x332563EB) : const Color(0xFFBFDBFE)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('ESTE PRESUPUESTO', style: ts(10.5, w: w8, c: p.azul, ls: 1.2)),
          const Spacer(),
          ChipEstado(pr.estado, chica: true, alCambiar: (e) => editor.cambiarEstado(pr, e)),
        ]),
        const SizedBox(height: 10),
        Text(tituloDe(pr), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(16, w: w7, c: (pr.job['title'] ?? '').trim().isEmpty ? p.suave : p.fuerte, h: 1.25)),
        const SizedBox(height: 2),
        Text(cliente.isEmpty ? 'Sin cliente' : cliente, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.suave)),
        const SizedBox(height: 10),
        Text(fmtMoney(pr.total).isEmpty ? '\$0' : fmtMoney(pr.total), style: ts(24, w: w8, c: p.fuerte, ls: -0.4)),
        const SizedBox(height: 6),
        Row(children: [
          Icono(IcG.doc, size: 14, color: p.tenue),
          const SizedBox(width: 8),
          Expanded(child: Text('${pr.nombrePdf}.pdf', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11.5, c: p.suave))),
        ]),
        if (bajado != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(bajado, style: ts(11.5, c: p.tenue))),
      ]),
    );
  }
}

/// PC: dónde se guardan los PDF (Descargas o una carpeta elegida) y si va una carpeta
/// por presupuesto («FECHA - DIRECCIÓN - CLIENTE - TRABAJO», como las de Google Drive).
class _Destino extends StatelessWidget {
  const _Destino({required this.editor, required this.pantalla, required this.alCerrar});
  final Editor editor;
  final BuildContext pantalla;
  final VoidCallback alCerrar;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final elegida = editor.carpetaDestino;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF131315) : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde), boxShadow: sombraSm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(12)),
            child: Icono(IcG.inbox, size: 20, color: p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nombreCarpeta(editor), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
              const SizedBox(height: 2),
              Text(elegida ?? carpetaDescargas(), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(11.5, c: p.suave, h: 1.3)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: BotonCaja('Cambiar carpeta', tipo: 'secundario', tamTexto: 13, onTap: () {
            alCerrar();
            elegirCarpetaDestino(pantalla, editor);
          })),
          if (elegida != null) ...[
            const SizedBox(width: 8),
            Expanded(child: BotonCaja('Volver a Descargas', tipo: 'secundario', tamTexto: 13, onTap: () => editor.cambiarDestino(volverADescargas: true))),
          ],
        ]),
        const SizedBox(height: 12),
        Pulsable(
          onTap: () => editor.cambiarDestino(sub: !editor.subcarpeta),
          builder: (c, h) => Row(children: [
            Casilla(valor: editor.subcarpeta, onChanged: (v) => editor.cambiarDestino(sub: v)),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: 'Una carpeta por presupuesto', style: ts(13, w: w7, c: p.fuerte)),
                TextSpan(text: '\n«FECHA - DIRECCIÓN - CLIENTE - TRABAJO», con el PDF adentro', style: ts(11.5, c: p.suave, h: 1.4)),
              ])),
            ),
          ]),
        ),
      ]),
    );
  }
}

String _subSincro(Sincronizador s) {
  final otro = s.otro;
  return switch (s.estado) {
    EstadoSincro.apagada => 'Apagada. Tocá para ver cómo funciona.',
    EstadoSincro.sinConectar => s.esServidor ? 'Activada: falta conectar el celular.' : 'Activada: falta conectar con la PC.',
    EstadoSincro.alDia => s.ocupado ? 'Sincronizando…' : 'Al día con ${otro?.nombre ?? ''}.',
    EstadoSincro.esperando => s.esServidor ? 'Esperando al celular.' : 'Esperando a la PC.',
  };
}
