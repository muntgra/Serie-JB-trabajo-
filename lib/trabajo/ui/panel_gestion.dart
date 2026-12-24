// =====================================================================================
//  PANEL «GESTIÓN Y ENTORNOS» (drawer izquierdo del registro original)
// =====================================================================================
//  ORDEN (pensado para entenderlo de un vistazo): Entornos → Día a día (Prompt para la IA, Jornadas a
//  cobrar, Imprimir / PDF) → Tu base de datos (Lugares Frecuentes, Contactos) → Sincronización →
//  Respaldo y recuperación (Exportar, Importar, Copias automáticas, Papelera) → Apariencia (el ÚNICO
//  lugar donde se elige el tema). Cada sección tiene una línea que dice para qué es.
//  · Entornos de Trabajo: Visión General y cada entorno con su punto de color (tocarlo cambia
//    el color), editar nombre y borrar (si tiene jornadas, pide a qué entorno pasarlas).
//    «Añadir Nuevo Entorno» y «Restaurar colores originales».
//  · Día a día: Prompt para la IA (cargar el día dictándolo), Jornadas a cobrar, Imprimir / PDF.
//  · Tu base de datos: Lugares Frecuentes y Contactos (con sus direcciones: ver ventanas.dart).
//  · Sincronización: PC y celular por el Wi-Fi de casa (ver lib/ui/sincro_ui.dart).
//  · Respaldo y recuperación: Exportar e Importar (.json), Copias automáticas y la Papelera
//    (jornadas borradas de los últimos 180 días). (Todo se guarda solo: no hay botón de guardar.)
//  · Apariencia: tema Automático (según la hora: claro de 7:00 a 18:59), Claro u Oscuro.
// =====================================================================================


import 'package:flutter/material.dart';


import '../datos/red.dart';
import '../datos/registro.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'inicio.dart';
import 'sincro_ui.dart';
import 'ventanas.dart';
import '../../serie/cambiar.dart';
import '../../serie/secciones.dart';
import '../../serie/ventanas_frecuentes.dart';

class PanelGestion extends StatelessWidget {
  const PanelGestion({super.key, required this.registro, required this.inicio, this.sincro});
  final Registro registro;
  final InicioState inicio;
  final Sincronizador? sincro;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = registro;
    final pend = r.cantidadPendientes;
    final donde = r.entornoActual == 'Todos' ? '' : ' en ${r.entornoActual}';
    return ClipRect(
      child: vidrio(
        sigma: 16,
        child: Container(
          decoration: BoxDecoration(color: p.vidrio, border: Border(right: BorderSide(color: p.borde))),
          child: Column(children: [
            Container(
              padding: EdgeInsets.fromLTRB(24, 20 + MediaQuery.paddingOf(context).top, 16, 20),
              decoration: BoxDecoration(color: p.cabeceraPanel, border: Border(bottom: BorderSide(color: p.borde))),
              child: Row(children: [
                Expanded(child: Text('Gestión y Entornos', style: ts(20, w: w7, c: p.fuerte))),
                BotonIcono(Ic.cruz, onTap: inicio.pedirCerrar, size: 24, padding: 12),
              ]),
            ),
            Expanded(
              child: ListView(padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.paddingOf(context).bottom), children: [
                // (Serie JB, celular: saltar a la pantalla general o a otra sección)
                if (hayCambiarSeccion) ...[CambiarSeccion(aca: Seccion.trabajo, antes: inicio.pedirCerrar), const SizedBox(height: 24)],
                // ── Entornos ──
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 16), child: const TituloSeccion('Entornos de Trabajo')),
                _FilaEntorno(nombre: 'Todos', etiqueta: 'Visión General (Todos)', registro: r, inicio: inicio),
                for (final e in r.entornos.keys) Padding(padding: const EdgeInsets.only(top: 8), child: _FilaEntorno(nombre: e, etiqueta: e, registro: r, inicio: inicio)),
                const SizedBox(height: 12),
                _Punteado(
                  onTap: () => pedirNombreEntorno(context, r),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icono(Ic.mas, size: 20, color: p.suave), const SizedBox(width: 8), Text('Añadir Nuevo Entorno', style: ts(14, w: w7, c: p.suave))]),
                ),
                const SizedBox(height: 8),
                CajaPulsable(
                  onTap: () {
                    final ok = r.restaurarColores();
                    dialogo(context, ok ? 'Restaurados' : 'Información', ok ? 'Los entornos volvieron a sus colores originales (calculados al momento de su creación).' : 'Todos los entornos ya tienen su color original intacto.');
                  },
                  hoverColor: p.hover,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icono(Ic.restaurar, size: 16, color: p.tenue), const SizedBox(width: 8), Text('Restaurar colores originales', style: ts(12, w: w7, c: p.tenue))]),
                ),
                const SizedBox(height: 32),
                // (ORDEN: primero lo de todos los días, después los datos, la sincronización,
                // el respaldo y al final la apariencia, que se elige una sola vez)
                // ── Uso diario ──
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 4), child: const TituloSeccion('Día a día')),
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 14), child: Text('Cargar el día con la IA, cobrar e imprimir.', style: ts(12, c: p.tenue))),
                _BotonMenu(
                  icono: Ic.chispas,
                  colorIcono: p.violeta,
                  fondoIcono: p.oscuro ? const Color(0x4D4C1D95) : const Color(0xFFEDE9FE),
                  titulo: 'Prompt para la IA',
                  sub: 'Copialo en un chat nuevo y dictale el día.',
                  onTap: () {
                    inicio.cerrarPaneles();
                    abrirPromptIA(context, r);
                  },
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.moneda,
                  colorIcono: p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                  fondoIcono: p.oscuro ? const Color(0x4D78350F) : const Color(0xFFFEF3C7),
                  titulo: 'Jornadas a cobrar',
                  sub: pend == 0 ? 'No hay jornadas pendientes$donde.' : '$pend ${pend == 1 ? 'jornada pendiente' : 'jornadas pendientes'}$donde.',
                  onTap: () {
                    inicio.cerrarPaneles();
                    if (!r.alternarPendientes()) {
                      aviso(context, 'No hay jornadas a cobrar');
                    } else {
                      inicio.irArriba();
                    }
                  },
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.impresora,
                  chico: true,
                  titulo: 'Imprimir / PDF Oficial',
                  sub: 'Elegís entorno, mes y contacto.',
                  onTap: () {
                    // OJO: se abre con el context de la pantalla principal (inicio), NO con el de
                    // este panel. El panel se cierra acá y desaparece; si la ventana de imprimir se
                    // abriera con su context, al tocar «Guardar PDF» ese context ya no existe y el
                    // PDF no se armaba (no pasaba nada, sin ningún aviso).
                    inicio.cerrarPaneles();
                    abrirImprimir(inicio.context, r);
                  },
                ),
                const SizedBox(height: 32),
                // ── Base de datos ──
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 4), child: const TituloSeccion('Tu base de datos')),
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 14), child: Text('Lo que se autocompleta al cargar una jornada.', style: ts(12, c: p.tenue))),
                _BotonMenu(
                  icono: Ic.caja,
                  colorIcono: p.oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                  fondoIcono: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE),
                  titulo: 'Lugares Frecuentes',
                  sub: '${r.lugares.length} ${r.lugares.length == 1 ? 'lugar' : 'lugares'}: calle, altura, mapa y sus contactos.',
                  // (Serie JB: la MISMA ventana en todas las secciones, lib/serie/ventanas_frecuentes.dart)
                  onTap: () => VentanasFrecuentes.lugares(context) ? null : abrirLugares(context, r),
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.grupo,
                  colorIcono: p.purpura,
                  fondoIcono: p.oscuro ? const Color(0x4D581C87) : const Color(0xFFF3E8FF),
                  titulo: 'Contactos',
                  sub: '${r.contactos.length} ${r.contactos.length == 1 ? 'contacto' : 'contactos'}: teléfono, direcciones y notas.',
                  onTap: () => VentanasFrecuentes.contactos(context) ? null : abrirContactos(context, r, alVerHistorial: (n) {
                    inicio.cerrarPaneles();
                    r.verHistorialContacto(n);
                    inicio.irArriba();
                  }),
                ),
                const SizedBox(height: 32),
                // Serie JB: la sincronización es una sola, en la pantalla general (lib/serie/sincro_serie.dart)
                if (sincro != null && serie == null) ...[
                  // ── Sincronización ──
                  Padding(padding: const EdgeInsets.only(left: 8, bottom: 16), child: const TituloSeccion('Sincronización')),
                  ListenableBuilder(
                    listenable: sincro!,
                    builder: (c, _) => _BotonMenu(
                      icono: Ic.wifi,
                      colorIcono: p.azul,
                      fondoIcono: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE),
                      punto: colorEstado(sincro!.estado),
                      titulo: sincro!.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC',
                      sub: _subSincro(sincro!),
                      onTap: () => abrirSincronizacion(context, sincro!),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
                // ── Respaldo ──
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 4), child: const TituloSeccion('Respaldo y recuperación')),
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 14), child: Text('Todo se guarda solo. Esto es para tener una copia aparte o recuperar algo.', style: ts(12, c: p.tenue))),
                _BotonMenu(
                  icono: Ic.descargar,
                  chico: true,
                  hoverColorIcono: p.azul,
                  hoverFondoIcono: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE),
                  titulo: 'Exportar Respaldo (.json)',
                  sub: 'Una copia para guardar aparte u otra PC.',
                  onTap: () => exportarRespaldo(context, r),
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.subir,
                  chico: true,
                  hoverColorIcono: p.ambarTexto,
                  hoverFondoIcono: p.oscuro ? const Color(0x4D78350F) : const Color(0xFFFEF3C7),
                  titulo: 'Importar Respaldo',
                  sub: 'Restaura datos desde un archivo.',
                  onTap: () async {
                    await importarRespaldo(context, r);
                  },
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.caja,
                  chico: true,
                  hoverColorIcono: p.azul,
                  hoverFondoIcono: p.oscuro ? const Color(0x4D1E3A8A) : const Color(0xFFDBEAFE),
                  titulo: 'Copias automáticas',
                  sub: 'Las que hace la app sola, por día y por mes.',
                  onTap: () => abrirCopias(context, r),
                ),
                const SizedBox(height: 12),
                _BotonMenu(
                  icono: Ic.tacho,
                  colorIcono: p.oscuro ? const Color(0xFFF87171) : const Color(0xFFDC2626),
                  fondoIcono: p.oscuro ? const Color(0x4D7F1D1D) : const Color(0xFFFEE2E2),
                  titulo: 'Papelera',
                  sub: () {
                    final n = r.papelera().length;
                    return n == 0 ? 'Vacía.' : '$n ${n == 1 ? 'jornada borrada' : 'jornadas borradas'} (se pueden restaurar).';
                  }(),
                  onTap: () => abrirPapelera(context, r),
                ),
                const SizedBox(height: 32),
                // ── Apariencia ──
                Padding(padding: const EdgeInsets.only(left: 8, bottom: 16), child: const TituloSeccion('Apariencia')),
                _SelectorTema(registro: r),
                if (r.modoTema == 'auto')
                  Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Text('Automático: claro de 7:00 a 18:59 y oscuro de noche.', style: ts(12, c: p.tenue))),
                const SizedBox(height: 32),
                const SizedBox(height: 8),
              ]),
            ),
          ]),
        ),
      ),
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

class _FilaEntorno extends StatelessWidget {
  const _FilaEntorno({required this.nombre, required this.etiqueta, required this.registro, required this.inicio});
  final String nombre, etiqueta;
  final Registro registro;
  final InicioState inicio;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final sel = registro.entornoActual == nombre;
    final todos = nombre == 'Todos';
    final hex = todos ? '#a1a1aa' : registro.entornos[nombre]!;
    return Pulsable(
      onTap: () {
        registro.cambiarEntorno(nombre);
        inicio.cerrarPaneles();
      },
      builder: (c, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: sel ? (p.oscuro ? Z.b(0.10) : Z.z200) : (h ? (p.oscuro ? Z.b(0.05) : Z.z100) : Colors.transparent), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          if (todos)
            Container(width: 16, height: 16, decoration: const BoxDecoration(color: Z.z400, shape: BoxShape.circle))
          else
            Pulsable(
              onTap: () async {
                final c2 = await elegirColorEntorno(context, hex);
                if (c2 != null) registro.cambiarColorEntorno(nombre, c2);
              },
              tooltip: 'Cambiar color',
              builder: (_, hv) => AnimatedScale(
                scale: hv ? 1.2 : 1,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: colorDe(hex), shape: BoxShape.circle, border: Border.all(color: p.oscuro ? Z.b(0.35) : Z.n(0.25))),
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(child: Text(etiqueta, overflow: TextOverflow.ellipsis, style: ts(14, w: w5, c: sel ? p.fuerte : (p.oscuro ? Z.z400 : Z.z600)))),
          if (!todos)
            AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: h ? 1 : 0,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                BotonIcono(Ic.lapiz, size: 16, padding: 6, radius: 8, fondoHover: p.oscuro ? Z.z700 : Z.z300, tooltip: 'Renombrar', onTap: () => pedirNombreEntorno(context, registro, viejo: nombre)),
                BotonIcono(Ic.tacho, size: 16, padding: 6, radius: 8, hoverColor: const Color(0xFFEF4444), fondoHover: p.oscuro ? const Color(0x807F1D1D) : const Color(0xFFFECACA), tooltip: 'Borrar', onTap: () => borrarEntorno(context, registro, nombre)),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Punteado extends StatelessWidget {
  const _Punteado({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      builder: (c, h) => CustomPaint(
        painter: _BordePunteado(color: p.oscuro ? Z.b(0.2) : Z.z300, radio: 16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: h ? (p.oscuro ? Z.b(0.05) : Z.z100) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: child,
        ),
      ),
    );
  }
}

/// Borde de rayitas (border-dashed).
class _BordePunteado extends CustomPainter {
  _BordePunteado({required this.color, required this.radio, this.grosor = 1, this.raya = 4, this.hueco = 3});
  final Color color;
  final double radio, grosor, raya, hueco;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(grosor / 2), Radius.circular(radio)));
    final pt = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + raya), pt);
        d += raya + hueco;
      }
    }
  }

  @override
  bool shouldRepaint(_BordePunteado o) => o.color != color;
}

/// Borde punteado reutilizable (también lo usa el formulario).
class BordePunteado extends StatelessWidget {
  const BordePunteado({super.key, required this.child, required this.color, this.radio = 16, this.grosor = 2});
  final Widget child;
  final Color color;
  final double radio, grosor;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _BordePunteado(color: color, radio: radio, grosor: grosor, raya: 6, hueco: 4), child: child);
}

class _BotonMenu extends StatelessWidget {
  const _BotonMenu({required this.icono, required this.titulo, required this.sub, required this.onTap, this.colorIcono, this.fondoIcono, this.chico = false, this.hoverColorIcono, this.hoverFondoIcono, this.punto});
  final List<String> icono;
  final String titulo, sub;
  final VoidCallback onTap;
  final Color? colorIcono, fondoIcono, hoverColorIcono, hoverFondoIcono;
  final bool chico;
  /// Puntito de estado sobre el ícono (sincronización: verde / ámbar / gris).
  final Color? punto;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: onTap,
      builder: (c, h) {
        final ci = chico ? (h && hoverColorIcono != null ? hoverColorIcono! : (p.oscuro ? Z.blanco : Z.z700)) : colorIcono!;
        final fi = chico ? (h ? (hoverFondoIcono ?? (p.oscuro ? Z.b(0.1) : Z.z200)) : (p.oscuro ? Z.z900 : Z.z100)) : fondoIcono!;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: h ? p.cajaMenuHover : p.cajaMenu, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.cajaMenuBorde), boxShadow: sombraSm),
          child: Row(children: [
            AnimatedScale(
              scale: !chico && h ? 1.1 : 1,
              duration: const Duration(milliseconds: 150),
              child: Stack(clipBehavior: Clip.none, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: EdgeInsets.all(chico ? 10 : 12),
                  decoration: BoxDecoration(color: fi, borderRadius: BorderRadius.circular(12)),
                  child: Icono(icono, size: chico ? 20 : 24, color: ci),
                ),
                if (punto != null)
                  Positioned(
                    right: -3,
                    top: -3,
                    child: Container(width: 13, height: 13, decoration: BoxDecoration(color: punto, shape: BoxShape.circle, border: Border.all(color: p.cajaMenu, width: 2.5))),
                  ),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
                const SizedBox(height: 2),
                Text(sub, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}


/// Tema en tres opciones (en el celular reemplaza al botón del encabezado):
/// Automático = según la hora (claro de 7:00 a 18:59, oscuro de noche); Claro; Oscuro.
class _SelectorTema extends StatelessWidget {
  const _SelectorTema({required this.registro});
  final Registro registro;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget opcion(String modo, String texto, List<String> icono) {
      final activo = registro.modoTema == modo;
      return Expanded(
        child: CajaPulsable(
          onTap: () => registro.elegirTema(modo),
          color: activo ? (p.oscuro ? Z.b(0.12) : Z.blanco) : Colors.transparent,
          hoverColor: activo ? null : p.hover,
          radius: 12,
          shadow: activo ? sombraSm : null,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            Icono(icono, size: 20, color: activo ? p.fuerte : p.tenue),
            const SizedBox(height: 4),
            Text(texto, style: ts(12, w: activo ? w7 : w5, c: activo ? p.fuerte : p.suave)),
          ]),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
      child: Row(children: [
        opcion('auto', 'Automático', Ic.monitor),
        const SizedBox(width: 4),
        opcion('light', 'Claro', Ic.sol),
        const SizedBox(width: 4),
        opcion('dark', 'Oscuro', Ic.luna),
      ]),
    );
  }
}
