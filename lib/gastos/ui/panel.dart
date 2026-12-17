// =====================================================================================
//  PANEL LATERAL «Gestión y Datos» (☰) — buildMenu / openDrawer del HTML
// =====================================================================================
//  Entra desde la izquierda con el fondo oscurecido (se cierra tocando afuera, con la X o Esc).
//  Secciones, ORDENADAS POR USO (lo de todos los días arriba, lo que se toca una vez abajo; cada
//  una con una línea que dice para qué sirve):
//    Día a día ........... Nuevo gasto (G), Nuevo ingreso (I).
//    Inteligencia artificial  «Pegar de la IA» (cargar los movimientos que dictaste a la IA) y
//                          «Prompt para la IA» (copiar, una sola vez por chat). Ver lib/ui/ia.dart.
//    Tus datos ........... Categorías y fuentes, Papelera (los borrados de los últimos 180 días:
//                          restaurar o borrar para siempre).
//    Sincronización ...... «Sincronizar con el celular» (PC) / «con la PC» (celular), con un
//                          puntito: verde al día, ámbar esperando, gris apagada (sincro_ui.dart).
//    Respaldo y PDF ...... estado del guardado automático (cada cambio reemplaza el .json de la
//                          carpeta de la app), Descargar PDF (Ctrl+P), Exportar respaldo (el
//                          manual) e Importar respaldo. Sin «Descargar copia» ni «Copias
//                          automáticas» (restaurar con un toque podía pisar datos: el dueño no lo
//                          quiere).
//    Apariencia .......... Automático (oscuro de 19 a 7, el predeterminado), Claro, Oscuro. Es de
//                          este aparato (no viaja en los respaldos). Al final: se toca una vez.
//  Abrir / cerrar ARRASTRANDO (mouse o dedo): ver inicio.dart (franja del borde izquierdo).
//  El panel es OPACO (antes era translúcido y se veía el título de la app por detrás).
//  Para agregar una acción: una tarjeta más en build().
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/gastos.dart';
import '../datos/red.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'categorias.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'ia.dart';
import 'movimiento.dart';
import 'papelera.dart';
import 'sincro_ui.dart';
import '../../serie/cambiar.dart';
import '../../serie/secciones.dart';
import '../../serie/movimiento.dart';

class PanelLateral extends StatelessWidget {
  const PanelLateral({super.key, required this.abierto, required this.gastos, required this.alCerrar, this.sincro});
  final bool abierto;
  final Gastos gastos;
  /// Sincronización PC ↔ celular (null en las pruebas de pantalla: no se muestra).
  final Sincronizador? sincro;
  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final w = ancho >= 768 ? 420.0 : ancho;
    void accion(Future<void> Function() f) {
      alCerrar();
      f();
    }

    Widget tarjeta(List<String> icono, Color fondo, Color color, String titulo, String sub, VoidCallback onTap, {String? atajo, Color? punto}) => Padding(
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
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)), child: Icono(icono, size: 22, color: color)),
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
                    // (dos renglones: en el celular la explicación entera, sin cortarse con «…»)
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave, h: 1.3)),
                  ]),
                ),
                if (atajo != null && ancho >= 640)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.n(0.04), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.borde)),
                    child: Text(atajo, style: ts(10, w: w7, c: p.suave)),
                  ),
              ]),
            ),
          ),
        );
    // título de sección + una línea que dice para qué sirve (como en el Registro de Trabajo)
    Widget seccion(String t, String ayuda) => Padding(
          padding: const EdgeInsets.only(left: 8, right: 8, bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.toUpperCase(), style: ts(11.5, w: w8, c: p.suave, ls: 1)),
            const SizedBox(height: 3),
            Text(ayuda, style: ts(12, c: p.tenue, h: 1.35)),
          ]),
        );
    const entre = SizedBox(height: 22);
    // tonos (bg-*-100 / *-900/30 del HTML)
    (Color, Color) tono(Color claroFondo, Color claroTexto, Color oscuroFondo, Color oscuroTexto) => p.oscuro ? (oscuroFondo, oscuroTexto) : (claroFondo, claroTexto);
    final rojo = tono(const Color(0xFFFEE2E2), const Color(0xFFB91C1C), const Color(0x4D7F1D1D), const Color(0xFFF87171));
    final verde = tono(const Color(0xFFD1FAE5), const Color(0xFF047857), const Color(0x4D064E3B), const Color(0xFF34D399));
    final azul = tono(const Color(0xFFDBEAFE), const Color(0xFF1D4ED8), const Color(0x4D1E3A8A), const Color(0xFF60A5FA));
    final violeta = tono(const Color(0xFFEDE9FE), const Color(0xFF7C3AED), const Color(0x338B5CF6), const Color(0xFFC4B5FD));
    final gris = tono(const Color(0xFFF4F4F5), const Color(0xFF52525B), const Color(0x1AFFFFFF), const Color(0xFFD4D4D8));
    final teal = tono(const Color(0xFFCCFBF1), const Color(0xFF0F766E), const Color(0x4D134E4A), const Color(0xFF2DD4BF));
    final cielo = tono(const Color(0xFFE0F2FE), const Color(0xFF0369A1), const Color(0x4D0C4A6E), const Color(0xFF38BDF8));

    final panel = Container(
      width: w,
      height: double.infinity,
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF18181B) : Z.blanco, border: Border(right: BorderSide(color: p.borde))),
      child: Column(children: [
        Container(
          padding: EdgeInsets.fromLTRB(24, 20 + MediaQuery.paddingOf(context).top, 16, 20),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            Expanded(child: Text('Gestión y Datos', style: ts(20, w: w7, c: p.fuerte))),
            BotonIcono(IcG.x, onTap: alCerrar, size: 22, padding: 12, tooltip: 'Cerrar el menú'),
          ]),
        ),
        Expanded(
          child: ListView(padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + MediaQuery.paddingOf(context).bottom), children: [
            // (Serie JB, celular: saltar a la pantalla general o a otra sección)
            if (hayCambiarSeccion) ...[CambiarSeccion(aca: Seccion.gastos, antes: alCerrar), const SizedBox(height: 22)],
            seccion('Día a día', 'Lo que más vas a usar: cargar lo que gastaste o cobraste.'),
            tarjeta(IcG.plus, rojo.$1, rojo.$2, 'Nuevo gasto', 'Cargar un gasto', () => accion(() => abrirMovimiento(context, gastos, kind: 'g')), atajo: 'G'),
            tarjeta(IcG.plus, verde.$1, verde.$2, 'Nuevo ingreso', 'Cargar un ingreso', () => accion(() => abrirMovimiento(context, gastos, kind: 'i')), atajo: 'I'),
            entre,
            seccion('Inteligencia artificial', 'Dictale tus movimientos a la IA y pegá acá lo que te devuelve.'),
            tarjeta(Ic.chispas, violeta.$1, violeta.$2, 'Pegar de la IA', 'Cargar los movimientos que le dictaste a la IA', () => accion(() => abrirPegarIA(context, gastos))),
            tarjeta(Ic.portapapeles, violeta.$1, violeta.$2, 'Prompt para la IA', 'Copiarlo una vez en un chat nuevo (ChatGPT, Gemini…)', () => accion(() => abrirPromptIA(context, gastos))),
            entre,
            seccion('Tus datos', 'Cómo se agrupan tus movimientos y lo que borraste.'),
            tarjeta(IcG.tag, azul.$1, azul.$2, 'Categorías y fuentes', 'Nombres, colores y borrado', () => accion(() => abrirCategorias(context, gastos))),
            Builder(builder: (context) {
              final n = gastos.papelera().length;
              return tarjeta(Ic.tacho, gris.$1, gris.$2, 'Papelera', n == 0 ? 'Vacía' : '$n ${n == 1 ? 'movimiento borrado' : 'movimientos borrados'} (se pueden restaurar)', () => accion(() => abrirPapelera(context, gastos)));
            }),
            entre,
            // Serie JB: la sincronización es una sola, en la pantalla general (lib/serie/sincro_serie.dart)
            if (sincro != null && serie == null) ...[
              seccion('Sincronización', 'La PC y el celular con los mismos datos, solo por el Wi-Fi de tu casa.'),
              ListenableBuilder(
                listenable: sincro!,
                builder: (c, _) => tarjeta(Ic.wifi, azul.$1, azul.$2, sincro!.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC', _subSincro(sincro!),
                    () => accion(() => abrirSincronizacion(context, sincro!)),
                    punto: colorEstado(sincro!.estado)),
              ),
              entre,
            ],
            seccion('Respaldo y PDF', 'Todo se guarda solo. Esto es para archivar o pasar tus datos a otro lado.'),
            _EstadoGuardado(gastos: gastos),
            const SizedBox(height: 12),
            tarjeta(IcG.doc, rojo.$1, rojo.$2, 'Descargar PDF', 'Un año o un mes, para archivar o imprimir', () => accion(() => abrirPdf(context, gastos)), atajo: 'Ctrl P'),
            tarjeta(IcG.braces, teal.$1, teal.$2, 'Exportar respaldo (.json)', 'Guardar una copia de todo donde elijas', () => accion(() => exportarRespaldo(context, gastos))),
            tarjeta(IcG.inbox, cielo.$1, cielo.$2, 'Importar respaldo (.json)', 'Traer un respaldo: sumarlo o reemplazar todo', () => accion(() => importarRespaldo(context, gastos))),
            entre,
            seccion('Apariencia', 'Claro, oscuro o que cambie solo según la hora. Es de este aparato.'),
            _SelectorTema(gastos: gastos),
          ]),
        ),
      ]),
    );
    return Stack(children: [
      // fondo oscurecido
      IgnorePointer(
        ignoring: !abierto,
        child: AnimatedOpacity(
          opacity: abierto ? 1 : 0,
          duration: ritmo(context, const Duration(milliseconds: 380)),
          child: GestureDetector(onTap: alCerrar, child: Container(color: const Color(0x99000000))),
        ),
      ),
      AnimatedPositioned(
        duration: ritmo(context, const Duration(milliseconds: 380)),
        curve: Ritmo.crece,
        left: abierto ? 0 : -w - 2,
        top: 0,
        bottom: 0,
        child: Material(type: MaterialType.transparency, child: panel),
      ),
    ]);
  }
}

class _SelectorTema extends StatelessWidget {
  const _SelectorTema({required this.gastos});
  final Gastos gastos;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget opcion(String modo, String texto, List<String> icono) {
      final on = gastos.modoTema == modo;
      return Expanded(
        child: CajaPulsable(
          onTap: () => gastos.elegirTema(modo),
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
      if (gastos.modoTema == 'auto') Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Text('Automático: claro de 7:00 a 18:59 y oscuro de noche.', style: ts(12, c: p.tenue))),
    ]);
  }
}

/// Cómo está el guardado automático (el respaldo automático: cada cambio reemplaza el .json de la
/// carpeta de la app por uno nuevo). Se redibuja solo con cada cambio.
class _EstadoGuardado extends StatelessWidget {
  const _EstadoGuardado({required this.gastos});
  final Gastos gastos;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return ListenableBuilder(
      listenable: gastos,
      builder: (context, _) {
        final error = gastos.errorGuardado != null;
        final color = error ? const Color(0xFFEF4444) : (gastos.sucio ? const Color(0xFFF59E0B) : const Color(0xFF10B981));
        final titulo = error ? 'No se pudo guardar: reintentando…' : (gastos.sucio ? 'Guardando…' : 'Todo guardado');
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: p.oscuro ? Z.b(0.04) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: ts(13.5, w: w7, c: error ? color : p.fuerte)),
                const SizedBox(height: 3),
                Text('Cada cambio se guarda solo y reemplaza al anterior.', style: ts(12, c: p.suave, h: 1.35)),
                if (gastos.savedAt > 0) Text('Último guardado: ${fmtSaved(gastos.savedAt)}', style: ts(12, c: p.suave, h: 1.35)),
              ]),
            ),
          ]),
        );
      },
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
