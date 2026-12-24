// =====================================================================================
//  PANTALLA GENERAL DE SERIE JB
// =====================================================================================
//  Lo que se ve al abrir «Serie JB (Trabajo)» (no un acceso directo de una sección). De arriba
//  abajo:
//    · ENCABEZADO: logo, «Serie JB» y la fecha de hoy; a la derecha, dos botones chicos:
//      «Respaldo» (el .json ÚNICO con las tres secciones: lib/serie/respaldo_serie.dart; el de
//      cada sección sigue en su menú ☰) y la apariencia de esta pantalla (Automático / Claro /
//      Oscuro). Quedan a mano sin ocupar lugar.
//    · SALUDO y el resumen del mes, en una línea.
//    · LAS SECCIONES: una tarjeta cada una, con su número del mes bien grande (jornadas,
//      saldo, presupuestos esperando respuesta, trabajos agendados por hacer). Tocarla lleva a esa
//      sección. (El Calendario entró en dic 2026.)
//    · COMPARTIDO POR LAS TRES: la sincronización con el celular (UNA para las tres:
//      lib/serie/sincro_serie.dart), los contactos y los lugares frecuentes (los mismos en Trabajo
//      y Presupuestos: lib/serie/frecuentes_serie.dart; se editan acá, con las ventanas completas).
//    · PARA REVISAR: los avisos entre secciones (cobros de Trabajo sin anotar en Gastos, trabajos
//      propios cobrados sin presupuesto: lib/serie/avisos_serie.dart), con sus botones. Si no
//      hay nada, una sola línea tranquila.
//  Los datos de las secciones solo se LEEN acá; lo único que cambia algo son los botones de los
//  avisos (y siempre lo hacen con las funciones de cada sección).
//  PC (ancho) y celular (angosto) tienen su propia distribución, no una versión achicada.
// =====================================================================================

import 'package:flutter/material.dart';

import '../calendario/datos/agenda.dart' as ca;
import '../calendario/datos/modelo.dart' as cm show TipoEvento;
import '../gastos/datos/gastos.dart';
import '../gastos/datos/util.dart' as ug show money, moneyShort;
import '../presupuestos/datos/editor.dart';
import '../presupuestos/ui/frecuentes_ui.dart' show TrabajosFrecuentes, abrirContactos, abrirLugares;
import '../presupuestos/ui/iconos.dart' show Icono, Ic, IcG;
import '../trabajo/datos/registro.dart';
import '../trabajo/datos/util.dart' show normalizar;
import 'avisos_serie.dart';
import 'cambiar.dart';
import 'detalle_aviso.dart';
import 'papelera_serie.dart';
import 'respaldo_auto.dart';
import 'respaldo_serie.dart';
import 'sincro_serie.dart';
import 'movimiento.dart';
import 'secciones.dart';
import 'ventanas_frecuentes.dart';
import 'vinculos.dart' show vinculosSerie;

const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// Colores de la pantalla general (los mismos grises «zinc» de las apps JB).
class PalSerie {
  const PalSerie(this.oscuro);
  final bool oscuro;
  static PalSerie de(BuildContext c) => PalSerie(Theme.of(c).brightness == Brightness.dark);
  Color get fondo => oscuro ? const Color(0xFF09090B) : const Color(0xFFF4F4F5);
  Color get tarjeta => oscuro ? const Color(0xFF131315) : const Color(0xFFFFFFFF);
  Color get tarjetaHover => oscuro ? const Color(0xFF19191C) : const Color(0xFFFAFAFA);
  Color get borde => oscuro ? const Color(0x1AFFFFFF) : const Color(0x14000000);
  Color get bordeFuerte => oscuro ? const Color(0x2EFFFFFF) : const Color(0x24000000);
  Color get fuerte => oscuro ? const Color(0xFFFAFAFA) : const Color(0xFF18181B);
  Color get suave => oscuro ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);
  Color get tenue => oscuro ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);
  Color get azul => oscuro ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  Color get azulFondo => oscuro ? const Color(0x263B82F6) : const Color(0xFFEFF6FF);
  Color get verde => oscuro ? const Color(0xFF34D399) : const Color(0xFF047857);
  Color get rojo => oscuro ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
  Color get ambar => oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get ambarFondo => oscuro ? const Color(0x1FF59E0B) : const Color(0xFFFFFBEB);
}

TextStyle _ts(double size, {FontWeight w = FontWeight.w400, Color? c, double? h, double? ls}) => TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);

String _plural(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

/// «jue 11/12»
String fechaCorta(String iso) {
  try {
    final d = DateTime.parse(iso);
    return '${_dias[d.weekday - 1].substring(0, 3)} ${d.day}/${d.month}';
  } catch (_) {
    return iso;
  }
}

class InicioSerie extends StatelessWidget {
  const InicioSerie({super.key, required this.registro, required this.gastos, required this.editor, this.agenda, required this.avisos, this.sincro, required this.modoTema, required this.alCambiarTema, required this.alAnotar, required this.alPresupuesto, this.alVerTrabajos, this.alVerPresupuestos});
  final Registro registro;
  final Gastos gastos;
  final Editor editor;
  /// Calendario JB (null en pruebas viejas: entonces no hay tarjeta).
  final ca.Agenda? agenda;
  final AvisosSerie avisos;
  /// La sincronización única (null en las pruebas sin red).
  final SincroSerie? sincro;
  /// 'auto', 'light' o 'dark' (solo de esta pantalla).
  final String modoTema;
  final ValueChanged<String> alCambiarTema;
  /// Los botones de los avisos (los hace el marco: pueden preguntar la fuente o abrir una sección).
  final Future<void> Function(BuildContext, Aviso) alAnotar;
  final Future<void> Function(BuildContext, Aviso) alPresupuesto;
  /// Contactos / Lugares → «Ver sus trabajos» (texto, ¿es un contacto?) y «Ver sus presupuestos».
  final Future<void> Function(String texto, bool contacto)? alVerTrabajos;
  final Future<void> Function(String texto)? alVerPresupuestos;

  /// Los trabajos de Registro de Trabajo de cada contacto / lugar (para sus ventanas).
  TrabajosFrecuentes _trabajos({required bool contacto}) => TrabajosFrecuentes(
        deContacto: registro.trabajosDeContacto,
        enLugar: (calle, altura) {
          final c = normalizar(calle), a = altura.trim();
          return registro.jornadas.values.where((j) => Registro.destinosDe(j).any((d) => normalizar('${d['location'] ?? ''}') == c && '${d['altura'] ?? ''}'.trim() == a)).length;
        },
        alVer: (t) => alVerTrabajos?.call(t, contacto),
      );

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    return Scaffold(
      backgroundColor: p.fondo,
      body: ListenableBuilder(
        listenable: Listenable.merge([registro, gastos, editor, ?agenda, avisos, ?sincro]),
        builder: (c, _) => LayoutBuilder(builder: (c, cons) {
          final angosto = cons.maxWidth < 720;
          final hoy = DateTime.now();
          final mes = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}';
          final nombreMes = _meses[hoy.month - 1];

          // ── el mes (solo lectura) ──
          final delMes = registro.todas.where((j) => '${j['date'] ?? ''}'.startsWith(mes)).toList();
          final cobradoTrabajo = delMes.where((j) => j['noCharge'] != true).fold<num>(0, (s, j) => s + ((j['income'] as num?) ?? 0));
          final movs = gastos.entries.where((e) => '${e['d']}'.startsWith(mes));
          final tot = Gastos.totals(movs);
          final saldo = tot.i - tot.g;
          final esperandoResp = editor.lista.where((x) => x.estado == 'enviado').length;
          final borradores = editor.lista.where((x) => x.estado == 'borrador').length;
          final lista = avisos.lista();
          final enEspera = avisos.esperandoCobro();

          final tarjetas = [
            _Tarjeta(
              seccion: Seccion.trabajo,
              angosto: angosto,
              numero: '${delMes.length}',
              unidad: delMes.length == 1 ? 'jornada' : 'jornadas',
              detalle: delMes.isEmpty ? 'Ninguna en $nombreMes todavía' : 'Cobrado ${ug.money(cobradoTrabajo)}',
              // (presupuestos aceptados que todavía no tienen su jornada)
              avisos: lista.where((a) => a.tipo == TipoAviso.trabajo).length,
            ),
            _Tarjeta(
              seccion: Seccion.gastos,
              angosto: angosto,
              numero: ug.money(saldo),
              colorNumero: movs.isEmpty ? null : (saldo >= 0 ? p.verde : p.rojo),
              unidad: 'saldo',
              detalle: movs.isEmpty ? 'Sin movimientos en $nombreMes' : (angosto ? 'Entró ${ug.moneyShort(tot.i)} · salió ${ug.moneyShort(tot.g)}' : 'Entró ${ug.money(tot.i)} · salió ${ug.money(tot.g)}'),
              // (los cobros de Trabajo que faltan anotar, se marcan donde faltan: en Gastos)
              avisos: lista.where((a) => a.tipo == TipoAviso.gastos || a.tipo == TipoAviso.gasto || a.tipo == TipoAviso.cambio).length,
            ),
            _Tarjeta(
              seccion: Seccion.presupuestos,
              angosto: angosto,
              numero: '${esperandoResp > 0 ? esperandoResp : editor.lista.length}',
              unidad: esperandoResp > 0 ? 'esperando respuesta' : (editor.lista.length == 1 ? 'presupuesto' : 'presupuestos'),
              detalle: borradores > 0 ? _plural(borradores, 'borrador por mandar', 'borradores por mandar') : (editor.lista.isEmpty ? 'Todavía no hay ninguno' : 'Ninguno por mandar'),
              avisos: lista.where((a) => a.tipo == TipoAviso.presupuesto).length,
            ),
            if (agenda != null) _tarjetaCalendario(agenda!, angosto, nombreMes),
          ];

          final saludo = hoy.hour < 6 ? 'Buenas noches' : (hoy.hour < 13 ? 'Buen día' : (hoy.hour < 20 ? 'Buenas tardes' : 'Buenas noches'));
          final fecha = '${_dias[hoy.weekday - 1]} ${hoy.day} de $nombreMes';

          return SafeArea(
            child: Scrollbar(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(angosto ? 16 : 44, angosto ? 12 : 28, angosto ? 16 : 44, angosto ? 28 : 44),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // ── Encabezado ──
                      Row(children: [
                        IconoSeccion(Seccion.inicio, size: angosto ? 40 : 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text.rich(
                              TextSpan(children: [
                                const TextSpan(text: 'Serie '),
                                TextSpan(text: 'JB', style: TextStyle(color: p.azul)),
                              ]),
                              style: _ts(angosto ? 19 : 21, w: FontWeight.w800, c: p.fuerte, ls: -0.3),
                            ),
                            Text('${fecha[0].toUpperCase()}${fecha.substring(1)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(12.5, w: FontWeight.w500, c: p.tenue)),
                          ]),
                        ),
                        _BotonRespaldo(angosto: angosto),
                        const SizedBox(width: 8),
                        _BotonTema(modo: modoTema, alCambiar: alCambiarTema),
                      ]),
                      SizedBox(height: angosto ? 26 : 44),
                      // ── Saludo y el mes ──
                      Text('$saludo, Javier', style: _ts(angosto ? 26 : 34, w: FontWeight.w800, c: p.fuerte, ls: -0.8, h: 1.15)),
                      const SizedBox(height: 6),
                      Text(
                        lista.isEmpty ? 'Todo en orden entre tus secciones.' : 'Hay ${_plural(lista.length, 'cosa', 'cosas')} para revisar entre tus secciones.',
                        style: _ts(angosto ? 14 : 15.5, c: p.tenue, h: 1.4),
                      ),
                      SizedBox(height: angosto ? 20 : 30),
                      // ── Las secciones (PC: cuatro en una fila si entran; si no, de a dos) ──
                      if (angosto)
                        Column(children: [
                          for (final t in tarjetas) Padding(padding: const EdgeInsets.only(bottom: 10), child: t),
                        ])
                      else
                        Builder(builder: (_) {
                          final porFila = cons.maxWidth >= 1040 || tarjetas.length < 4 ? tarjetas.length : 2;
                          return Column(children: [
                            for (var f = 0; f < tarjetas.length; f += porFila) ...[
                              if (f > 0) const SizedBox(height: 16),
                              IntrinsicHeight(
                                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  for (var i = f; i < f + porFila && i < tarjetas.length; i++) ...[
                                    if (i > f) const SizedBox(width: 16),
                                    Expanded(child: tarjetas[i]),
                                  ],
                                ]),
                              ),
                            ],
                          ]);
                        }),
                      SizedBox(height: angosto ? 26 : 36),
                      // ── Lo compartido por todas ──
                      Text('Compartido por todas', style: _ts(angosto ? 16 : 17, w: FontWeight.w800, c: p.fuerte, ls: -0.2)),
                      const SizedBox(height: 12),
                      Builder(builder: (c) {
                        final s = sincro;
                        final mosaicos = [
                          if (s != null && s.disponible)
                            _Mosaico(
                              icono: Ic.wifi,
                              color: const Color(0xFF3B82F6),
                              titulo: s.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC',
                              sub: textoEstadoSerie(s),
                              punto: s.ocupado ? p.azul : colorEstadoSerie(s.estado),
                              angosto: angosto,
                              alTocar: () => abrirSincroSerie(context, s),
                            ),
                          _Mosaico(
                            icono: Ic.grupo,
                            color: const Color(0xFFA855F7),
                            titulo: 'Contactos',
                            sub: '${_plural(editor.contactos.length, 'contacto', 'contactos')} · ${agenda != null ? 'compartidos con todas' : 'Trabajo y Presupuestos'}',
                            angosto: angosto,
                            // (la ventana única de toda Serie JB; sin configurar, la de siempre)
                            alTocar: () => VentanasFrecuentes.contactos(context) ? null : abrirContactos(context, editor, alVerPresupuestos: alVerPresupuestos, trabajos: _trabajos(contacto: true)),
                          ),
                          _Mosaico(
                            icono: Ic.pin,
                            color: const Color(0xFF10B981),
                            titulo: 'Lugares frecuentes',
                            sub: '${_plural(editor.lugares.length, 'lugar', 'lugares')} · ${agenda != null ? 'compartidos con todas' : 'Trabajo y Presupuestos'}',
                            angosto: angosto,
                            alTocar: () => VentanasFrecuentes.lugares(context) ? null : abrirLugares(context, editor, alVerPresupuestos: alVerPresupuestos, trabajos: _trabajos(contacto: false)),
                          ),
                          // la papelera de todas las secciones juntas (lib/serie/papelera_serie.dart)
                          Builder(builder: (_) {
                            final nT = registro.papelera().length, nG = gastos.papelera().length, nP = editor.enPapelera, nC = agenda?.papelera().length ?? 0;
                            final total = nT + nG + nP + nC;
                            return _Mosaico(
                              icono: IcG.trash,
                              color: const Color(0xFFEF4444),
                              titulo: 'Papelera',
                              sub: total == 0 ? 'Vacía · todas las secciones' : '${_plural(total, 'cosa borrada', 'cosas borradas')} · se pueden restaurar',
                              angosto: angosto,
                              alTocar: () => abrirPapeleraSerie(context, registro, gastos, editor, agenda),
                            );
                          }),
                        ];
                        if (angosto) {
                          return Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.borde)),
                            child: Column(children: [
                              for (var i = 0; i < mosaicos.length; i++) ...[
                                if (i > 0) Container(height: 1, color: p.borde, margin: const EdgeInsets.only(left: 64)),
                                mosaicos[i],
                              ],
                            ]),
                          );
                        }
                        // (PC: de a dos por fila, así los textos entran enteros)
                        return Column(children: [
                          for (var f = 0; f < mosaicos.length; f += 2) ...[
                            if (f > 0) const SizedBox(height: 16),
                            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: mosaicos[f]),
                              const SizedBox(width: 16),
                              Expanded(child: f + 1 < mosaicos.length ? mosaicos[f + 1] : const SizedBox.shrink()),
                            ]),
                          ],
                        ]);
                      }),
                      SizedBox(height: angosto ? 26 : 36),
                      // ── Para revisar ──
                      _ParaRevisar(avisos: avisos, lista: lista, enEspera: enEspera, angosto: angosto, alAnotar: alAnotar, alPresupuesto: alPresupuesto),
                      SizedBox(height: angosto ? 28 : 40),
                      Text(
                        esCelular
                            ? 'Cada sección tiene además su propio ícono. Para pasar de una a otra: la fila «Serie JB» arriba de todo en el menú de cada sección.'
                            : 'Cada sección tiene además su acceso directo. Para pasar de una a otra: la fila «Serie JB» arriba del menú ☰ de cada sección, Ctrl + 1 · 2 · 3 · 4 · 5, o los botones Atrás / Adelante del mouse.',
                        textAlign: TextAlign.center,
                        style: _ts(11.5, c: p.tenue, h: 1.5),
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

/// La tarjeta del Calendario: los trabajos que quedan por hacer este mes y lo próximo que viene.
_Tarjeta _tarjetaCalendario(ca.Agenda a, bool angosto, String nombreMes) {
  final ahora = DateTime.now();
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final finMes = DateTime(ahora.year, ahora.month + 1, 0);
  var trabajos = 0;
  String? proximo;
  for (var d = hoy; !d.isAfter(finMes); d = DateTime(d.year, d.month, d.day + 1)) {
    for (final o in a.delDia(d)) {
      final e = o.evento;
      if (e == null || ca.Agenda.yaPaso(o, ahora)) continue;
      if (e.tipo == cm.TipoEvento.trabajo) trabajos++;
      if (proximo == null && !e.permanente) {
        final cuando = d == hoy ? 'Hoy' : (d.difference(hoy).inDays == 1 ? 'Mañana' : '${d.day}/${d.month}');
        proximo = '$cuando${e.todoElDia ? '' : ' ${e.horaInicio}'} · ${e.titulo}';
      }
    }
  }
  return _Tarjeta(
    seccion: Seccion.calendario,
    angosto: angosto,
    numero: '$trabajos',
    unidad: 'por hacer',
    detalle: proximo == null ? 'Nada agendado en lo que queda de $nombreMes' : 'Próximo: $proximo',
    // (los trabajos que ya pasaron y esperan «¿Qué pasó?»)
    avisos: a.paraRevisar(ahora: ahora).length,
  );
}

// ── Tarjeta de una sección ──────────────────────────────────────────────────────────

class _Tarjeta extends StatefulWidget {
  const _Tarjeta({required this.seccion, required this.angosto, required this.numero, required this.unidad, required this.detalle, this.colorNumero, this.avisos = 0});
  final Seccion seccion;
  final bool angosto;
  final String numero, unidad, detalle;
  final Color? colorNumero;
  final int avisos;
  @override
  State<_Tarjeta> createState() => _TarjetaState();
}

class _TarjetaState extends State<_Tarjeta> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final s = widget.seccion;
    final badge = widget.avisos > 0
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: p.ambarFondo, borderRadius: BorderRadius.circular(99)),
            child: Text(_plural(widget.avisos, 'aviso', 'avisos'), style: _ts(11, w: FontWeight.w700, c: p.ambar)),
          )
        : null;
    final contenido = widget.angosto
        // celular: una fila compacta (ícono · nombre y detalle · número)
        ? Row(children: [
            IconoSeccion(s, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  // (con el cartel de avisos, el nombre corto: «Gastos», para que entre entero)
                  Flexible(child: Text(badge != null ? s.corto : s.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(15, w: FontWeight.w700, c: p.fuerte))),
                  if (badge != null) ...[const SizedBox(width: 8), badge],
                ]),
                const SizedBox(height: 3),
                Text(widget.detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(12.5, c: p.tenue)),
              ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(widget.numero, style: _ts(19, w: FontWeight.w800, c: widget.colorNumero ?? p.fuerte, ls: -0.4)),
              Text(widget.unidad, style: _ts(11, w: FontWeight.w600, c: p.tenue)),
            ]),
          ])
        // PC: ícono arriba, el número grande, el detalle abajo
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedScale(scale: _h ? 1.05 : 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOutBack, child: IconoSeccion(s, size: 52)),
              const Spacer(),
              if (badge != null) badge,
              const SizedBox(width: 6),
              AnimatedSlide(
                offset: Offset(_h ? 0.15 : 0, 0),
                duration: const Duration(milliseconds: 160),
                child: Icono(IcG.right, size: 20, color: _h ? p.azul : p.tenue),
              ),
            ]),
            const SizedBox(height: 18),
            Text(s.nombre, style: _ts(16, w: FontWeight.w700, c: p.fuerte)),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Flexible(flex: 3, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(widget.numero, style: _ts(32, w: FontWeight.w800, c: widget.colorNumero ?? p.fuerte, ls: -1, h: 1)))),
              const SizedBox(width: 8),
              // (con cuatro tarjetas por fila son más angostas: la palabra se corta con «…» antes
              //  que desbordar; el número ya se achica solo)
              Flexible(flex: 2, child: Text(widget.unidad, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(13, w: FontWeight.w600, c: p.tenue))),
            ]),
            const SizedBox(height: 8),
            Text(widget.detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(13, c: p.tenue)),
          ]);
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
          // (se hunde apenas al apretarla; la sección entra con su animación —marco.dart—)
          child: AlApretar(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.all(widget.angosto ? 14 : 22),
            decoration: BoxDecoration(
              color: _h ? p.tarjetaHover : p.tarjeta,
              borderRadius: BorderRadius.circular(widget.angosto ? 18 : 22),
              border: Border.all(color: _h ? p.azul.withValues(alpha: 0.5) : p.borde),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: p.oscuro ? 0.3 : 0.04), blurRadius: 14, offset: const Offset(0, 4)),
                if (_h) BoxShadow(color: p.azul.withValues(alpha: p.oscuro ? 0.12 : 0.08), blurRadius: 28, spreadRadius: -4),
              ],
            ),
            child: contenido,
          ),
          ),
        ),
      ),
    );
  }
}

// ── Mosaico de «Compartido por las tres» ─────────────────────────────────────────────

class _Mosaico extends StatefulWidget {
  const _Mosaico({required this.icono, required this.color, required this.titulo, required this.sub, required this.angosto, required this.alTocar, this.punto});
  final List<String> icono;
  final Color color;
  final String titulo, sub;
  final bool angosto;
  final VoidCallback alTocar;
  /// Puntito de estado (sincronización: verde al día, ámbar esperando, gris apagada).
  final Color? punto;
  @override
  State<_Mosaico> createState() => _MosaicoState();
}

class _MosaicoState extends State<_Mosaico> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final icono = Stack(clipBehavior: Clip.none, children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: widget.color.withValues(alpha: p.oscuro ? 0.16 : 0.1), borderRadius: BorderRadius.circular(12)),
        child: Center(child: Icono(widget.icono, size: 20, color: widget.color)),
      ),
      if (widget.punto != null)
        Positioned(right: -2, top: -2, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: widget.punto, shape: BoxShape.circle, border: Border.all(color: p.tarjeta, width: 2)))),
    ]);
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(14.5, w: FontWeight.w700, c: p.fuerte)),
      const SizedBox(height: 2),
      Text(widget.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(12.5, c: p.tenue)),
    ]);
    return Semantics(
      button: true,
      label: widget.titulo,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.alTocar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: EdgeInsets.all(widget.angosto ? 12 : 16),
            decoration: widget.angosto
                ? BoxDecoration(color: _h ? p.tarjetaHover : Colors.transparent)
                : BoxDecoration(
                    color: _h ? p.tarjetaHover : p.tarjeta,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _h ? p.azul.withValues(alpha: 0.5) : p.borde),
                  ),
            child: Row(children: [
              icono,
              const SizedBox(width: 12),
              Expanded(child: textos),
              Icono(IcG.right, size: 18, color: _h ? p.azul : p.tenue),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── Para revisar (los avisos entre secciones) ────────────────────────────────────────

class _ParaRevisar extends StatefulWidget {
  const _ParaRevisar({required this.avisos, required this.lista, required this.enEspera, required this.angosto, required this.alAnotar, required this.alPresupuesto});
  final AvisosSerie avisos;
  final List<Aviso> lista, enEspera;
  final bool angosto;
  final Future<void> Function(BuildContext, Aviso) alAnotar;
  final Future<void> Function(BuildContext, Aviso) alPresupuesto;
  @override
  State<_ParaRevisar> createState() => _ParaRevisarState();
}

class _ParaRevisarState extends State<_ParaRevisar> {
  bool _verEspera = false;

  Future<void> _todoRevisado(BuildContext context, int n) async {
    final p = PalSerie.de(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: p.tarjeta,
        title: Text('¿Marcar todo como revisado?', style: _ts(17, w: FontWeight.w800, c: p.fuerte)),
        content: Text(
          'Los $n avisos de «Para revisar» dejan de aparecer, en este aparato y en el otro. No se anota ni se borra nada en ninguna sección.\n\nÚsalo cuando ya sabés que todo eso está hecho (por ejemplo, después de reinstalar). Lo que anotes de acá en adelante va a seguir avisando.',
          style: _ts(14, c: p.suave, h: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Marcar todo')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final claves = widget.avisos.descartarTodo();
    if (!context.mounted || claves.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text('${_plural(claves.length, 'aviso marcado', 'avisos marcados')} como revisados.'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'Deshacer', onPressed: () => widget.avisos.volverAAvisar(claves)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final l = widget.lista;
    final esp = widget.enEspera;
    final totalEspera = esp.fold<int>(0, (s, a) => s + a.falta);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('Para revisar', style: _ts(widget.angosto ? 16 : 17, w: FontWeight.w800, c: p.fuerte, ls: -0.2)),
        if (l.isNotEmpty) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: p.ambarFondo, borderRadius: BorderRadius.circular(99)),
            child: Text('${l.length}', style: _ts(12, w: FontWeight.w800, c: p.ambar)),
          ),
        ],
        const Spacer(),
        if (!widget.angosto && l.length < 2) Text('Lo que anotaste en una sección y falta en otra', style: _ts(12, c: p.tenue)),
        // (dos o más: un solo toque para darlos todos por revisados, con «Deshacer»)
        if (l.length >= 2)
          TextButton.icon(
            onPressed: () => _todoRevisado(context, l.length),
            style: TextButton.styleFrom(foregroundColor: p.azul, visualDensity: VisualDensity.compact),
            icon: Icono(IcG.check, size: 16, color: p.azul),
            label: Text(widget.angosto ? 'Todo revisado' : 'Marcar todo como revisado', style: _ts(12.5, w: FontWeight.w700, c: p.azul)),
          ),
      ]),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (l.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              child: Row(children: [
                Container(width: 34, height: 34, decoration: BoxDecoration(color: p.verde.withValues(alpha: 0.14), shape: BoxShape.circle), child: Center(child: Icono(IcG.check, size: 18, color: p.verde))),
                const SizedBox(width: 14),
                Expanded(child: Text('Todo en orden: los presupuestos aceptados tienen su jornada, los cobros y los gastos de Trabajo están anotados en Gastos (y coinciden) y tus trabajos propios tienen su presupuesto.', style: _ts(13.5, c: p.suave, h: 1.4))),
              ]),
            ),
          for (var i = 0; i < l.length; i++) ...[
            if (i > 0) Container(height: 1, color: p.borde, margin: const EdgeInsets.symmetric(horizontal: 18)),
            _FilaAviso(aviso: l[i], avisos: widget.avisos, angosto: widget.angosto, alAnotar: widget.alAnotar, alPresupuesto: widget.alPresupuesto),
          ],
          if (esp.isNotEmpty) ...[
            Container(height: 1, color: p.borde),
            InkWell(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
              onTap: () => setState(() => _verEspera = !_verEspera),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                child: Row(children: [
                  Icono(Ic.reloj, size: 16, color: p.tenue),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Esperando cobro: ${_plural(esp.length, 'jornada', 'jornadas')} · ${ug.money(totalEspera)}', style: _ts(13, w: FontWeight.w600, c: p.suave))),
                  Icono(_verEspera ? IcG.up : IcG.down, size: 16, color: p.tenue),
                ]),
              ),
            ),
            if (_verEspera)
              for (final a in esp) _FilaAviso(aviso: a, avisos: widget.avisos, angosto: widget.angosto, alAnotar: widget.alAnotar, alPresupuesto: widget.alPresupuesto, enEspera: true),
          ],
        ]),
      ),
    ]);
  }
}

/// Un aviso de «Para revisar». COMPACTO a la vista (qué pasó, cuánto y cuándo); tocándolo se
/// DESPLIEGA con todo el detalle (lib/serie/detalle_aviso.dart) y los botones, en la PC y en el
/// celular. Se vuelve a plegar tocando la cabecera.
class _FilaAviso extends StatefulWidget {
  const _FilaAviso({required this.aviso, required this.avisos, required this.angosto, required this.alAnotar, required this.alPresupuesto, this.enEspera = false});
  final Aviso aviso;
  final AvisosSerie avisos;
  final bool angosto, enEspera;
  final Future<void> Function(BuildContext, Aviso) alAnotar;
  final Future<void> Function(BuildContext, Aviso) alPresupuesto;
  @override
  State<_FilaAviso> createState() => _FilaAvisoState();
}

class _FilaAvisoState extends State<_FilaAviso> {
  bool _abierto = false, _h = false;

  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final a = widget.aviso;
    final avisos = widget.avisos;
    final angosto = widget.angosto, enEspera = widget.enEspera;
    final deGastos = a.tipo == TipoAviso.gastos;
    final deTrabajo = a.tipo == TipoAviso.trabajo;
    final deGasto = a.tipo == TipoAviso.gasto;
    final c = a.cambio;
    final titulo = c != null
        ? '${c.ingreso ? 'El cobro' : 'El gasto'} cambió en ${c.enGastos ? 'Gastos' : 'Trabajo'}'
        : deGasto
            ? 'Gasto de la jornada sin anotar'
            : deGastos
                ? (enEspera ? 'Esperando el cobro' : (a.falta < a.cobro ? 'Cobro anotado a medias' : 'Cobro sin anotar en Gastos'))
                : (deTrabajo ? 'Presupuesto aceptado, sin jornada' : 'Trabajo cobrado sin presupuesto');
    final monto = c != null
        ? '${ug.money(c.antes)} → ${ug.money(c.propuesto)}'
        : deGasto
            ? '-${ug.money(a.falta)}'
            : (deGastos && a.falta < a.cobro ? 'faltan ${ug.money(a.falta)}' : ug.money(a.cobro));
    final colorMonto = c != null ? p.azul : (deGasto ? p.rojo : (deGastos ? p.verde : p.fuerte));
    // (lo mínimo: cuándo y de qué; el resto está al desplegar)
    final linea = deTrabajo
        ? [fechaCorta(a.fecha), if (a.titulo.isNotEmpty) '«${a.titulo}»' else if (a.contacto.isNotEmpty) a.contacto].join(' · ')
        : [fechaCorta(a.fecha), a.perfil].join(' · ');
    final opciones = <(String, bool, VoidCallback)>[
      if (c != null) ...[
        (c.enGastos ? 'Actualizar la jornada' : 'Actualizar en Gastos', true, () => widget.alAnotar(context, a)),
        ('Dejar como está', false, () => avisos.dejarComoEsta(a)),
      ] else if (deGasto) ...[
        ('Anotar en Gastos', true, () => widget.alAnotar(context, a)),
        ('Ya está', false, () => avisos.descartar(a)),
      ] else if (deGastos) ...[
        (enEspera ? 'Ya me pagaron' : 'Anotar en Gastos', true, () => widget.alAnotar(context, a)),
        if (!enEspera) ('Todavía no me pagaron', false, () => avisos.esperarCobro(a)),
        ('Ya está', false, () => avisos.descartar(a)),
      ] else if (deTrabajo) ...[
        ('Anotar en Trabajo', true, () => widget.alAnotar(context, a)),
        ('Ya está', false, () => avisos.descartar(a)),
      ] else ...[
        ('Hacer el presupuesto', true, () => widget.alPresupuesto(context, a)),
        ('No hacía falta', false, () => avisos.descartar(a)),
      ],
    ];
    final icono = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: deGastos || deGasto || c != null ? p.ambarFondo : p.azulFondo, borderRadius: BorderRadius.circular(11)),
      child: Center(child: IconoSeccion(c != null && c.enGastos ? Seccion.trabajo : (deGastos || deGasto || c != null ? Seccion.gastos : (deTrabajo ? Seccion.trabajo : Seccion.presupuestos)), size: 26)),
    );
    final cabecera = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _abierto = !_abierto),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          color: _h ? p.tarjetaHover : Colors.transparent,
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: angosto ? 12 : 13),
          child: Row(children: [
            icono,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(14, w: FontWeight.w700, c: p.fuerte)),
                const SizedBox(height: 2),
                // (celular: el monto va en la segunda línea, así el título entra entero)
                Row(children: [
                  Expanded(child: Text(linea, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(12.5, c: p.tenue))),
                  if (angosto) ...[const SizedBox(width: 8), Text(monto, style: _ts(13.5, w: FontWeight.w800, c: colorMonto))],
                ]),
              ]),
            ),
            if (!angosto) ...[const SizedBox(width: 10), Text(monto, style: _ts(14, w: FontWeight.w800, c: colorMonto))],
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: _abierto ? 0.5 : 0,
              duration: const Duration(milliseconds: 220),
              child: Icono(IcG.down, size: 16, color: _h || _abierto ? p.azul : p.tenue),
            ),
          ]),
        ),
      ),
    );
    final detalle = Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DetalleAviso(
          contenido: detalleDeAviso(a, avisos, enEspera: enEspera),
          angosto: angosto,
          colores: ColoresDetalle(fuerte: p.fuerte, tenue: p.tenue, borde: p.borde, fondo: p.fondo, acento: p.azul),
          // ir directo a la jornada / al movimiento / al presupuesto (ver destinosDeAviso)
          irA: [
            if (vinculosSerie != null)
              for (final (t, v) in destinosDeAviso(a, avisos)) (t, () => vinculosSerie!.ir(v)),
          ],
        ),
        const SizedBox(height: 12),
        if (angosto)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < opciones.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _Boton(opciones[i].$1, principal: opciones[i].$2, centrado: true, alTocar: opciones[i].$3),
            ],
          ])
        else
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
            for (final o in opciones) _Boton(o.$1, principal: o.$2, alTocar: o.$3),
          ]),
      ]),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      cabecera,
      AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _abierto ? detalle : const SizedBox(width: double.infinity),
      ),
    ]);
  }
}

class _Boton extends StatefulWidget {
  const _Boton(this.texto, {required this.alTocar, this.principal = false, this.centrado = false});
  final String texto;
  final VoidCallback alTocar;
  final bool principal, centrado;
  @override
  State<_Boton> createState() => _BotonState();
}

class _BotonState extends State<_Boton> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    final fondo = widget.principal ? (_h ? (p.oscuro ? const Color(0xFF3B82F6) : const Color(0xFF1D4ED8)) : (p.oscuro ? const Color(0xFF2563EB) : const Color(0xFF2563EB))) : (_h ? (p.oscuro ? const Color(0x14FFFFFF) : const Color(0x0A000000)) : Colors.transparent);
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.alTocar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.symmetric(horizontal: widget.centrado ? 6 : 13, vertical: widget.centrado ? 10 : 8),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10), border: widget.principal ? null : Border.all(color: p.borde)),
            child: Text(widget.texto, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ts(12.5, w: FontWeight.w700, c: widget.principal ? Colors.white : p.suave)),
          ),
        ),
      ),
    );
  }
}

// ── Botones del encabezado ──────────────────────────────────────────────────────────

/// Botón redondeado del encabezado (ícono, y en la PC también texto) que abre un menú.
class _BotonMenu<T> extends StatelessWidget {
  const _BotonMenu({required this.icono, this.texto, required this.tooltip, required this.opciones, required this.alElegir});
  final List<String> icono;
  final String? texto;
  final String tooltip;
  final List<PopupMenuEntry<T>> opciones;
  final ValueChanged<T> alElegir;
  @override
  Widget build(BuildContext context) {
    final p = PalSerie.de(context);
    return PopupMenuButton<T>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: p.tarjeta,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.borde)),
      onSelected: alElegir,
      itemBuilder: (_) => opciones,
      child: Container(
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: texto == null ? 0 : 14),
        width: texto == null ? 40 : null,
        decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icono(icono, size: 18, color: p.suave),
          if (texto != null) ...[
            const SizedBox(width: 8),
            Text(texto!, style: _ts(13, w: FontWeight.w600, c: p.suave)),
            const SizedBox(width: 6),
            Icono(IcG.down, size: 14, color: p.tenue),
          ],
        ]),
      ),
    );
  }
}

PopupMenuItem<T> _opcion<T>(BuildContext context, T valor, List<String> icono, String titulo, String? sub, {bool marcado = false}) {
  final p = PalSerie.de(context);
  return PopupMenuItem<T>(
    value: valor,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: Row(children: [
      Icono(icono, size: 18, color: marcado ? p.azul : p.suave),
      const SizedBox(width: 12),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo, style: _ts(13.5, w: FontWeight.w600, c: marcado ? p.azul : p.fuerte)),
          if (sub != null) Text(sub, style: _ts(11.5, c: p.tenue)),
        ]),
      ),
      if (marcado) ...[const SizedBox(width: 12), Icono(IcG.check, size: 16, color: p.azul)],
    ]),
  );
}

/// «Respaldo»: el .json ÚNICO con las tres secciones (exportar / importar).
class _BotonRespaldo extends StatelessWidget {
  const _BotonRespaldo({required this.angosto});
  final bool angosto;
  @override
  Widget build(BuildContext context) => _BotonMenu<String>(
        icono: Ic.guardar,
        texto: angosto ? null : 'Respaldo',
        tooltip: 'Respaldo de todo Serie JB',
        opciones: [
          _opcion(context, 'exportar', Ic.descargar, 'Exportar todo', nombreRespaldoSerie()),
          _opcion(context, 'importar', Ic.subir, 'Importar respaldo', 'El de Serie JB (o el de una sección)'),
          const PopupMenuDivider(),
          _opcion(context, 'carpeta', Ic.reloj, esCelular ? 'Respaldo automático' : 'Abrir la carpeta del respaldo automático', 'Se guarda solo a cada cambio'),
        ],
        alElegir: (v) {
          if (v == 'exportar') respaldoSerie?.exportar(context);
          if (v == 'importar') respaldoSerie?.importar(context);
          if (v == 'carpeta') {
            final r = respaldoAutoSerie;
            if (r == null) return;
            if (esCelular) {
              showDialog<void>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Respaldo automático'),
                  content: Text('Serie JB guarda sola una copia de todo a cada cambio en:\n\nDocumentos › Serie JB › Respaldo automático\n\nAhí está «$nombreArchivoAuto» (lo último) y uno por día. Se ve con la app «Archivos» del celular y queda aunque desinstales la app.${r.error != null ? '\n\nOjo: la última vez no se pudo guardar (${r.error}).' : ''}'),
                  actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))],
                ),
              );
            } else {
              r.abrirCarpeta();
            }
          }
        },
      );
}

/// Apariencia de esta pantalla (cada sección tiene la suya en su menú ☰).
class _BotonTema extends StatelessWidget {
  const _BotonTema({required this.modo, required this.alCambiar});
  final String modo;
  final ValueChanged<String> alCambiar;
  @override
  Widget build(BuildContext context) => _BotonMenu<String>(
        icono: modo == 'light' ? Ic.sol : (modo == 'dark' ? Ic.luna : Ic.monitor),
        tooltip: 'Apariencia de esta pantalla',
        opciones: [
          _opcion(context, 'auto', Ic.monitor, 'Automático', 'Claro de día, oscuro de noche', marcado: modo == 'auto'),
          _opcion(context, 'light', Ic.sol, 'Claro', null, marcado: modo == 'light'),
          _opcion(context, 'dark', Ic.luna, 'Oscuro', null, marcado: modo == 'dark'),
        ],
        alElegir: alCambiar,
      );
}
