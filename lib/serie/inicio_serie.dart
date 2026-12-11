// =====================================================================================
//  PANTALLA GENERAL DE SERIE JB
// =====================================================================================
//  Lo que se ve al abrir «Serie JB (Trabajo)» (no un acceso directo de una sección):
//    · el encabezado con el logo y el mes;
//    · una tarjeta por sección (Registro de Trabajo, Registro de Gastos, Presupuestos) con un
//      resumen del mes que se lee de sus datos (solo se LEE: acá no se cambia nada);
//    · el RESPALDO ÚNICO: un solo .json con las tres secciones (lib/serie/respaldo_serie.dart);
//    · la apariencia de esta pantalla (cada sección tiene la suya en su menú ☰, como siempre).
//  Tocar una tarjeta lleva a esa sección; en la PC también está la barra de la izquierda.
// =====================================================================================

import 'package:flutter/material.dart';

import '../gastos/datos/gastos.dart';
import '../gastos/datos/util.dart' as ug show money;
import '../presupuestos/datos/editor.dart';
import '../presupuestos/ui/iconos.dart' show Icono, Ic, IcG;
import '../trabajo/datos/registro.dart';
import 'cambiar.dart';
import 'respaldo_serie.dart';
import 'secciones.dart';

const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// Colores de la pantalla general (los mismos grises «zinc» de las apps JB).
class PalSerie {
  const PalSerie(this.oscuro);
  final bool oscuro;
  static PalSerie de(BuildContext c) => PalSerie(Theme.of(c).brightness == Brightness.dark);
  Color get fondo => oscuro ? const Color(0xFF09090B) : const Color(0xFFF5F5F7);
  Color get tarjeta => oscuro ? const Color(0xFF131315) : const Color(0xFFFFFFFF);
  Color get tarjetaHover => oscuro ? const Color(0xFF1A1A1D) : const Color(0xFFFAFAFA);
  Color get borde => oscuro ? const Color(0x1AFFFFFF) : const Color(0x14000000);
  Color get fuerte => oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
  Color get suave => oscuro ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);
  Color get tenue => oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
  Color get azul => oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  Color get verde => oscuro ? const Color(0xFF34D399) : const Color(0xFF047857);
  Color get rojo => oscuro ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
}

TextStyle _ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls}) => TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);

class InicioSerie extends StatelessWidget {
  const InicioSerie({super.key, required this.registro, required this.gastos, required this.editor, required this.modoTema, required this.alCambiarTema});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  /// 'auto', 'light' o 'dark' (solo de esta pantalla).
  final String modoTema;
  final ValueChanged<String> alCambiarTema;

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    return Scaffold(
      backgroundColor: p.fondo,
      body: ListenableBuilder(
        listenable: Listenable.merge([registro, gastos, editor]),
        builder: (c, _) => LayoutBuilder(builder: (c, cons) {
          final ancho = cons.maxWidth;
          final angosto = ancho < 720;
          final hoy = DateTime.now();
          final mes = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}';
          final nombreMes = _meses[hoy.month - 1];

          // ── Resúmenes del mes (solo lectura) ──
          final jornadas = registro.todas.where((j) => (j['date'] ?? '').toString().startsWith(mes)).length;
          final movs = gastos.entries.where((e) => (e['d'] as String).startsWith(mes));
          final tot = Gastos.totals(movs);
          final esperando = editor.lista.where((x) => x.estado == 'enviado').length;
          final borradores = editor.lista.where((x) => x.estado == 'borrador').length;

          final tarjetas = [
            _Tarjeta(
              seccion: Seccion.trabajo,
              descripcion: 'Jornadas, entornos, cobros y reportes en PDF.',
              dato: jornadas == 0 ? 'Sin jornadas en $nombreMes' : '$jornadas ${jornadas == 1 ? 'jornada' : 'jornadas'} en $nombreMes',
            ),
            _Tarjeta(
              seccion: Seccion.gastos,
              descripcion: 'Gastos e ingresos del día a día, por categoría.',
              dato: movs.isEmpty ? 'Sin movimientos en $nombreMes' : null,
              datoRico: movs.isEmpty
                  ? null
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: 'Ingresos ', style: _ts(13, c: p.tenue)),
                      TextSpan(text: ug.money(tot.i), style: _ts(13, w: FontWeight.w700, c: p.verde)),
                      TextSpan(text: '   Gastos ', style: _ts(13, c: p.tenue)),
                      TextSpan(text: ug.money(tot.g), style: _ts(13, w: FontWeight.w700, c: p.rojo)),
                    ])),
            ),
            _Tarjeta(
              seccion: Seccion.presupuestos,
              descripcion: 'Presupuestos para el cliente, con PDF y su estado.',
              dato: editor.lista.isEmpty
                  ? 'Todavía no hay presupuestos'
                  : [
                      if (esperando > 0) '$esperando esperando respuesta',
                      if (borradores > 0) '$borradores por mandar',
                      if (esperando == 0 && borradores == 0) '${editor.lista.length} ${editor.lista.length == 1 ? 'presupuesto' : 'presupuestos'}',
                    ].join(' · '),
            ),
          ];

          return SafeArea(
            child: Scrollbar(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: angosto ? 16 : 40, vertical: angosto ? 20 : 40),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 1100, minHeight: angosto ? 0 : (cons.maxHeight - 80).clamp(0, double.infinity)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // ── Encabezado ──
                      Row(children: [
                        IconoSeccion(Seccion.inicio, size: angosto ? 52 : 64),
                        SizedBox(width: angosto ? 14 : 18),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Serie JB', style: _ts(angosto ? 24 : 30, w: FontWeight.w800, c: p.fuerte, ls: -0.5)),
                            const SizedBox(height: 2),
                            Text('Trabajo · Gastos · Presupuestos', style: _ts(angosto ? 12 : 13, w: FontWeight.w700, c: p.azul, ls: 0.3)),
                          ]),
                        ),
                      ]),
                      SizedBox(height: angosto ? 24 : 36),
                      Text('${nombreMes[0].toUpperCase()}${nombreMes.substring(1)} ${hoy.year}', style: _ts(13, w: FontWeight.w700, c: p.tenue, ls: 0.4)),
                      const SizedBox(height: 12),
                      // ── Tarjetas de las secciones ──
                      if (angosto)
                        Column(children: [
                          for (final t in tarjetas) Padding(padding: const EdgeInsets.only(bottom: 12), child: t),
                        ])
                      else
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (var i = 0; i < tarjetas.length; i++) ...[
                              if (i > 0) const SizedBox(width: 16),
                              Expanded(child: tarjetas[i]),
                            ],
                          ]),
                        ),
                      SizedBox(height: angosto ? 20 : 28),
                      // ── Respaldo único ──
                      _Respaldo(angosto: angosto),
                      SizedBox(height: angosto ? 24 : 32),
                      // ── Apariencia de esta pantalla ──
                      _Apariencia(modo: modoTema, alCambiar: alCambiarTema),
                      const SizedBox(height: 16),
                      Text(
                        esCelular
                            ? 'Cada sección tiene su ícono propio en el celular. Para pasar de una a otra, usá la fila «Serie JB» que está arriba de todo en el menú de cada sección (las tres rayitas).'
                            : 'Cada sección tiene su acceso directo (escritorio y menú Inicio). Para pasar de una a otra, usá la barra de la izquierda.',
                        style: _ts(12, c: p.tenue, h: 1.45),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _Tarjeta extends StatefulWidget {
  const _Tarjeta({required this.seccion, required this.descripcion, this.dato, this.datoRico});
  final Seccion seccion;
  final String descripcion;
  final String? dato;
  final Widget? datoRico;
  @override
  State<_Tarjeta> createState() => _TarjetaState();
}

class _TarjetaState extends State<_Tarjeta> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final s = widget.seccion;
    return Semantics(
      button: true,
      label: 'Abrir ${s.nombre}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => serie?.irA(s),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _h ? p.tarjetaHover : p.tarjeta,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _h ? p.azul.withValues(alpha: 0.45) : p.borde),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.oscuro ? 0.25 : 0.05), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AnimatedScale(scale: _h ? 1.06 : 1, duration: const Duration(milliseconds: 150), child: IconoSeccion(s, size: 56)),
                const SizedBox(width: 14),
                Expanded(child: Text(s.nombre, style: _ts(17, w: FontWeight.w800, c: p.fuerte, h: 1.2))),
                Icono(IcG.right, size: 20, color: _h ? p.azul : p.tenue),
              ]),
              const SizedBox(height: 14),
              Text(widget.descripcion, style: _ts(13, c: p.suave, h: 1.4)),
              const SizedBox(height: 12),
              Container(height: 1, color: p.borde),
              const SizedBox(height: 12),
              widget.datoRico ?? Text(widget.dato ?? '', style: _ts(13, w: FontWeight.w600, c: p.tenue)),
              const SizedBox(height: 14),
              Row(children: [
                Text('Abrir', style: _ts(13, w: FontWeight.w700, c: _h ? p.azul : p.suave)),
                const SizedBox(width: 6),
                Icono(IcG.right, size: 16, color: _h ? p.azul : p.suave),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// «Respaldo de todo»: exportar e importar el .json único de Serie JB.
class _Respaldo extends StatelessWidget {
  const _Respaldo({required this.angosto});
  final bool angosto;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    Widget boton(List<String> icono, String texto, VoidCallback alTocar, {bool principal = false}) => _BotonRespaldo(icono: icono, texto: texto, principal: principal, alTocar: alTocar);
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Respaldo de todo', style: _ts(15, w: FontWeight.w800, c: p.fuerte)),
      const SizedBox(height: 4),
      Text('Un solo archivo con las tres secciones («${nombreRespaldoSerie()}»). Se acuerda de la carpeta: «Guardar», «Reemplazar» y listo.', style: _ts(12.5, c: p.tenue, h: 1.45)),
    ]);
    final botones = Wrap(spacing: 10, runSpacing: 10, children: [
      boton(Ic.guardar, 'Exportar respaldo', () => respaldoSerie?.exportar(context), principal: true),
      boton(Ic.subir, 'Importar', () => respaldoSerie?.importar(context)),
    ]);
    return Container(
      padding: EdgeInsets.all(angosto ? 16 : 20),
      decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
      child: angosto
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [textos, const SizedBox(height: 14), botones])
          : Row(children: [Expanded(child: textos), const SizedBox(width: 20), botones]),
    );
  }
}

class _BotonRespaldo extends StatefulWidget {
  const _BotonRespaldo({required this.icono, required this.texto, required this.principal, required this.alTocar});
  final List<String> icono;
  final String texto;
  final bool principal;
  final VoidCallback alTocar;
  @override
  State<_BotonRespaldo> createState() => _BotonRespaldoState();
}

class _BotonRespaldoState extends State<_BotonRespaldo> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final fondo = widget.principal ? (_h ? (p.oscuro ? const Color(0xFF3B82F6) : const Color(0xFF1D4ED8)) : p.azul) : (_h ? p.tarjetaHover : Colors.transparent);
    final color = widget.principal ? Colors.white : p.fuerte;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.alTocar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12), border: widget.principal ? null : Border.all(color: p.borde)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icono(widget.icono, size: 18, color: color),
              const SizedBox(width: 8),
              Text(widget.texto, style: _ts(13.5, w: FontWeight.w700, c: color)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Apariencia extends StatelessWidget {
  const _Apariencia({required this.modo, required this.alCambiar});
  final String modo;
  final ValueChanged<String> alCambiar;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    Widget opcion(String m, String texto, List<String> icono) {
      final on = modo == m;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => alCambiar(m),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: on ? p.tarjeta : Colors.transparent, borderRadius: BorderRadius.circular(12), border: on ? Border.all(color: p.borde) : null),
              child: Column(children: [
                Icono(icono, size: 20, color: on ? p.fuerte : p.tenue),
                const SizedBox(height: 4),
                Text(texto, style: _ts(12, w: on ? FontWeight.w700 : FontWeight.w500, c: on ? p.fuerte : p.tenue)),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Apariencia de esta pantalla', style: _ts(13, w: FontWeight.w700, c: p.tenue, ls: 0.4)),
      const SizedBox(height: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x0DFFFFFF) : const Color(0x0A000000), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            opcion('auto', 'Automático', Ic.monitor),
            opcion('light', 'Claro', Ic.sol),
            opcion('dark', 'Oscuro', Ic.luna),
          ]),
        ),
      ),
    ]);
  }
}
