// =====================================================================================
//  VENTANAS — todas las ventanitas del registro original
// =====================================================================================
//   abrirBusqueda     «Buscar en todo» (Ctrl K): calles, contactos, notas, fechas, montos
//                     (>50000, <=20000, 30000..60000) y frases entre comillas.
//   abrirCobro        «Cargar cobro» de una jornada a cobrar (o «Esta jornada no se cobra»).
//   abrirImprimir     «Imprimir / PDF»: filtros, resumen y cuadro de impresión.
//   abrirLugares      Lugares Frecuentes: agregar / editar, entornos (puntos), buscar, borrar.
//   abrirContactos    Contactos: agregar / editar, edificio, notas, trabajos, ver historial.
//                     (dic 2026: el teléfono se toca → WhatsApp / llamar / copiar, y cada dirección
//                     → Google Maps, con el link del lugar o buscando la dirección; lo mismo en
//                     Lugares. Las acciones están en lib/serie/enlaces.dart.)
//   abrirPromptIA     Prompt para la IA: pasos, qué lleva, vista previa y copiar.
//   abrirPegarIA      Pegar el código de la IA: cómo se entendió, avisos y nuevos de la base.
//   pedirNombreEntorno / borrarEntorno / elegirColorEntorno   entornos de trabajo.
// =====================================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/ia.dart';
import '../datos/notas.dart';
import '../datos/registro.dart';
import '../datos/reporte.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'desplazamiento.dart';
import 'editor_nota.dart';
import 'estilo.dart';
import '../../serie/movimiento.dart';
import 'iconos.dart';
import 'nota_vista.dart';
import '../../serie/compartir.dart';
import '../../serie/enlaces.dart';
import '../../serie/secciones.dart' show esCelular;

// =====================================================================================
//  BUSCADOR GLOBAL
// =====================================================================================

Future<void> abrirBusqueda(BuildContext context, Registro r, {required void Function(String id) alAbrir}) async {
  final id = await abrirVentana<String>(
    context,
    cerrarAfuera: true,
    barrera: Pal.de(context).oscuro ? Z.n(0.6) : const Color(0x6618181B),
    desenfoque: 12,
    alineacion: Alignment.topCenter,
    margen: const EdgeInsets.fromLTRB(16, 80, 16, 16),
    builder: (c) => _Busqueda(registro: r),
  );
  if (id != null) alAbrir(id);
}

class _Busqueda extends StatefulWidget {
  const _Busqueda({required this.registro});
  final Registro registro;
  @override
  State<_Busqueda> createState() => _BusquedaState();
}

class _BusquedaState extends State<_Busqueda> {
  final _q = TextEditingController();
  Timer? _t;
  List<Map<String, dynamic>>? _res;
  static const _max = 50;

  @override
  void dispose() {
    _t?.cancel();
    _q.dispose();
    super.dispose();
  }

  /// (executeGlobalSearch)
  void _buscar(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _res = null);
      return;
    }
    final tokens = RegExp(r'"[^"]+"|\S+').allMatches(q).map((m) => m[0]!).toList();
    var minI = double.negativeInfinity, maxI = double.infinity;
    final texto = <String>[];
    for (final t0 in tokens) {
      final t = t0.replaceAll('"', '');
      final am = RegExp(r'^(>|<|>=|<=)(\d+(\.\d+)?)$').firstMatch(t);
      if (am != null) {
        final v = double.parse(am[2]!);
        switch (am[1]) {
          case '>':
            minI = minI > v + 0.01 ? minI : v + 0.01;
          case '>=':
            minI = minI > v ? minI : v;
          case '<':
            maxI = maxI < v - 0.01 ? maxI : v - 0.01;
          case '<=':
            maxI = maxI < v ? maxI : v;
        }
        continue;
      }
      final rm = RegExp(r'^(\d+(\.\d+)?)\.\.(\d+(\.\d+)?)$').firstMatch(t);
      if (rm != null) {
        final a = double.parse(rm[1]!), b = double.parse(rm[3]!);
        if (a > minI) minI = a;
        if (b < maxI) maxI = b;
        continue;
      }
      texto.add(t);
    }
    final r = widget.registro;
    final todas = r.todas..sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
    final out = <Map<String, dynamic>>[];
    for (final j in todas) {
      final inc = Registro.ingreso(j);
      if ((minI != double.negativeInfinity || maxI != double.infinity) && (inc < minI || inc > maxI)) continue;
      final s = r.textoBusqueda(j);
      if (texto.every(s.contains)) {
        out.add(j);
        if (out.length >= _max) break;
      }
    }
    setState(() => _res = out);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = widget.registro;
    Widget cuerpo;
    if (_res == null) {
      cuerpo = Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
        child: Column(children: [
          Text('Buscador Inteligente de Boccanera', style: ts(18, w: w5, c: p.suave)),
          const SizedBox(height: 8),
          Text('Podes buscar por calle, administrador, tipo de tarea o incluso por importes y fechas.', textAlign: TextAlign.center, style: ts(14, c: p.tenue)),
        ]),
      );
    } else if (_res!.isEmpty) {
      cuerpo = Padding(padding: const EdgeInsets.symmetric(vertical: 48), child: Center(child: Text('No se encontraron resultados.', style: ts(18, w: w5, c: p.suave))));
    } else {
      // Cada resultado: lugar (y cuántos más), día y horario a la izquierda; monto y entorno a la
      // derecha. Separadores rectos entre filas; al pasar el mouse la fila se resalta entera.
      cuerpo = ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        itemCount: _res!.length,
        separatorBuilder: (c, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: p.bordeLinea)),
        itemBuilder: (c, i) {
          final j = _res![i];
          final hex = r.entornos[j['profile']] ?? '#52525b';
          final ds = Registro.destinosDe(j);
          final titulo = '${ds.first['location'] ?? ''} ${ds.first['altura'] ?? ''}'.trim();
          final fecha = j['date'].toString();
          final ini = j['startTime']?.toString(), fin = j['endTime']?.toString();
          final detalle = [
            '${diaSemana(fecha)} ${fechaCorta(fecha)}',
            if (tieneHorario(ini, fin)) rangoHorario(ini, fin),
            if (ds.length > 1) '${ds.length} lugares',
          ].join('  ·  ');
          final ingreso = Registro.ingreso(j);
          return Pulsable(
            onTap: () => Navigator.of(context).pop(j['id']),
            builder: (bc, h) => AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: h ? p.hover : Colors.transparent, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Container(width: 4, height: 36, decoration: BoxDecoration(color: colorDe(hex), borderRadius: BorderRadius.circular(999))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo.isEmpty ? 'Lugar sin especificar' : titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: w7, c: h ? p.azul : p.fuerte)),
                    const SizedBox(height: 3),
                    Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, w: w5, c: p.medio)),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(ingreso > 0 ? pesos(ingreso) : 'A cobrar', style: ts(15, w: w7, c: ingreso > 0 ? p.verde : (p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFD97706)))),
                  const SizedBox(height: 4),
                  Text(entornoLimpio(j['profile']?.toString() ?? 'S/D').toUpperCase(), style: ts(10, w: w7, c: tinta(hex, p.oscuro), ls: 0.5)),
                ]),
              ]),
            ),
          );
        },
      );
    }
    final cant = _res == null ? 'Esperando búsqueda...' : (_res!.isEmpty ? '0 resultados' : (_res!.length == 1 ? '1 resultado encontrado' : '${_res!.length}${_res!.length == _max ? '+' : ''} resultados encontrados'));
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 768, maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: FondoVentana(
          sombra: const [BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 20), spreadRadius: -15)],
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : const Color(0x80FAFAFA), border: Border(bottom: BorderSide(color: p.bordeLinea))),
              child: Row(children: [
                Icono(Ic.lupa, size: 28, color: const Color(0xFF3B82F6)),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _q,
                    autofocus: true,
                    onChanged: (v) {
                      _t?.cancel();
                      _t = Timer(const Duration(milliseconds: 250), () => _buscar(v));
                    },
                    style: ts(24, w: w5, c: p.fuerte),
                    cursorColor: p.fuerte,
                    decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: 'Busca una calle, contacto, importe...', hintStyle: ts(24, w: w5, c: Z.z400)),
                  ),
                ),
                const SizedBox(width: 8),
                CajaPulsable(
                  onTap: () => Navigator.of(context).pop(),
                  color: p.oscuro ? Z.b(0.05) : Z.z100,
                  hoverColor: p.hoverFuerte,
                  padding: const EdgeInsets.all(10),
                  child: Text('ESC', style: ts(12, w: w7, c: Z.z400)),
                ),
              ]),
            ),
            Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6), child: cuerpo)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.z50, border: Border(top: BorderSide(color: p.bordeLinea))),
              child: Row(children: [
                Text(cant, style: ts(12, w: w5, c: p.suave)),
                const SizedBox(width: 12),
                Expanded(child: Text('Buscando en toda tu base de datos', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w5, c: p.suave))),
              ]),
            ),
          ]),
      ),
    );
  }
}

// =====================================================================================
//  CARGAR COBRO
// =====================================================================================

Future<void> abrirCobro(BuildContext context, Registro r, String id) async {
  final j = r.jornadas[id];
  if (j == null) return;
  final res = await abrirVentana<(num, bool, String?, num?)>(context, builder: (c) => _Cobro(jornada: j));
  if (res == null || !context.mounted) return;
  r.cargarCobro(id, monto: res.$1, noSeCobra: res.$2, pago: res.$3, efectivo: res.$4);
  aviso(context, res.$2 ? 'Marcada como "No se cobra"' : 'Cobro cargado: ${pesos(res.$1)}${res.$3 != null ? ' (${(Registro.textoPago(r.jornadas[id] ?? {}) ?? res.$3!).toLowerCase()})' : ''}');
}

class _Cobro extends StatefulWidget {
  const _Cobro({required this.jornada});
  final Map<String, dynamic> jornada;
  @override
  State<_Cobro> createState() => _CobroState();
}

class _CobroState extends State<_Cobro> {
  final _c = TextEditingController();
  /// Pago mixto: cuánto fue en efectivo.
  final _ef = TextEditingController();
  String? _pago;

  int _n(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'\D'), '')) ?? 0;

  void _guardar(bool noSeCobra) {
    final n = _n(_c);
    if (!noSeCobra && n <= 0) {
      aviso(context, 'Escribí el monto cobrado', 'warn');
      return;
    }
    final mixto = !noSeCobra && _pago == 'Mixto';
    if (mixto && _n(_ef) > n) {
      aviso(context, 'El efectivo es más que el cobro', 'warn');
      return;
    }
    Navigator.of(context).pop((n, noSeCobra, noSeCobra ? null : _pago, mixto ? _n(_ef) : null));
  }

  @override
  void dispose() {
    _c.dispose();
    _ef.dispose();
    super.dispose();
  }

  void _formatear(TextEditingController c, String v) {
    final n = v.replaceAll(RegExp(r'\D'), '');
    final f = n.isEmpty ? '' : montoAR(int.parse(n));
    if (f != v) c.value = TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final j = widget.jornada;
    final info = [
      capitalizarPalabras(fechaLarga(j['date'].toString())),
      capitalizarPalabras(Registro.destinosDe(j).map((x) => '${x['location'] ?? ''} ${x['altura'] ?? ''}'.trim()).join(' · ')),
      j['profile'].toString(),
    ].join('\n');
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop()},
      child: CajaVentana(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Cargar cobro', style: ts(20, w: w7, c: p.fuerte)),
          const SizedBox(height: 4),
          Text(info, style: ts(14, c: p.suave, h: 1.45)),
          const SizedBox(height: 16),
          Campo(
            controller: _c,
            autofocus: true,
            hint: '0',
            estilo: ts(24, w: w7, c: p.verde),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            prefijo: Padding(padding: const EdgeInsets.only(left: 16), child: Text('\$', style: ts(20, w: w7, c: Z.z400))),
            onChanged: (v) => _formatear(_c, v),
            onSubmitted: (_) => _guardar(false),
          ),
          const SizedBox(height: 16),
          const Etiqueta('¿Cómo te pagaron? (opcional)'),
          SelectorPago(valor: _pago, alCambiar: (v) => setState(() => _pago = v)),
          // pago mixto: cuánto en efectivo; el resto es por transferencia
          if (_pago == 'Mixto') ...[
            const SizedBox(height: 14),
            const Etiqueta('¿Cuánto en efectivo?'),
            Campo(
              controller: _ef,
              hint: '0',
              estilo: ts(18, w: w7, c: p.verde),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              prefijo: Padding(padding: const EdgeInsets.only(left: 16), child: Text('\$', style: ts(16, w: w7, c: Z.z400))),
              onChanged: (v) => _formatear(_ef, v),
              onSubmitted: (_) => _guardar(false),
            ),
            const SizedBox(height: 6),
            Text(
              _n(_ef) > _n(_c) ? 'El efectivo es más que el cobro.' : 'Por transferencia: ${pesos(_n(_c) - _n(_ef))}',
              style: ts(13, w: w6, c: _n(_ef) > _n(_c) ? p.rojo400 : p.suave),
            ),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop())),
            const SizedBox(width: 12),
            Expanded(child: BotonCaja('Guardar cobro', tipo: 'verde', onTap: () => _guardar(false))),
          ]),
          const SizedBox(height: 12),
          Pulsable(
            onTap: () => _guardar(true),
            builder: (c, h) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Center(child: Text('Esta jornada no se cobra', style: ts(12, w: w7, c: h ? p.fuerte : Z.z400)))),
          ),
        ]),
      ),
    );
  }
}

/// Dos campos lado a lado en la PC; en el celular, uno debajo del otro (si no, no se lee qué piden).
Widget _par(BuildContext context, Widget a, Widget b) {
  if (MediaQuery.sizeOf(context).width < 600) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b]);
  return Row(children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
}

// =====================================================================================
//  IMPRIMIR / PDF
// =====================================================================================

/// «Guardar PDF» (elige dónde guardarlo, en la PC y en el celular) o «Imprimir» (cuadro de impresión).
Future<void> abrirImprimir(BuildContext context, Registro r) async {
  // (el context tiene que seguir vivo cuando se cierra la ventana: usar el de la pantalla
  // principal, no el de un panel que se cierra; ver panel_gestion.dart)
  final res = await abrirVentana<(OpcionesReporte, bool)>(context, builder: (c) => _Imprimir(registro: r));
  if (res == null || !context.mounted) return;
  final (o, imprimir) = res;
  await imprimirReporte(context, r, filtrarReporte(r.todas, o), o, imprimir: imprimir);
}

class _Imprimir extends StatefulWidget {
  const _Imprimir({required this.registro});
  final Registro registro;
  @override
  State<_Imprimir> createState() => _ImprimirState();
}

class _ImprimirState extends State<_Imprimir> {
  late OpcionesReporte o = opcionesDeVista(widget.registro);
  late final _texto = TextEditingController(text: o.texto);

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = widget.registro;
    final todas = r.todas;
    final entornos = <String>{...r.entornos.keys, ...todas.map((j) => j['profile'].toString())};
    final anios = todas.map((j) => j['date'].toString().split('-')[0]).toSet().toList()..sort();
    if (o.anio != 'Todos' && !anios.contains(o.anio)) anios.add(o.anio);
    final nombres = <String>[];
    void sumar(String n) {
      if (n.isNotEmpty && !esNA(n) && !nombres.contains(n)) nombres.add(n);
    }
    for (final c in r.contactos) {
      sumar(c['name'].toString());
    }
    for (final j in todas) {
      for (final d in Registro.destinosDe(j)) {
        listaContactos(d['contact']?.toString()).forEach(sumar);
      }
    }
    final contactoSel = nombres.firstWhere((n) => n.toLowerCase() == o.contacto.toLowerCase(), orElse: () => '');
    o.contacto = contactoSel;
    o.texto = _texto.text;
    final js = filtrarReporte(todas, o);
    return CajaVentana(
      ancho: 448,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Imprimir / PDF', style: ts(20, w: w7, c: p.fuerte)),
        const SizedBox(height: 4),
        Text('Sale cada jornada completa, con todas sus notas. Elegí qué querés incluir.', style: ts(14, c: p.suave)),
        const SizedBox(height: 16),
        const Etiqueta('Entorno'),
        Desplegable<String>(valor: o.entorno, opciones: [('Todos', 'Todos los entornos'), for (final e in entornos) (e, entornoLimpio(e))], onChanged: (v) => setState(() => o.entorno = v)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Etiqueta('Mes'), Desplegable<String>(valor: o.mes, opciones: [('Todos', 'Todo el año'), for (var i = 0; i < 12; i++) ((i + 1).toString().padLeft(2, '0'), mesesTitulo[i])], onChanged: (v) => setState(() => o.mes = v))])),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Etiqueta('Año'), Desplegable<String>(valor: o.anio, opciones: [('Todos', 'Todos los años'), for (final y in anios) (y, y)], onChanged: (v) => setState(() => o.anio = v))])),
        ]),
        const SizedBox(height: 12),
        const Etiqueta('Contacto'),
        Desplegable<String>(valor: o.contacto, opciones: [('', 'Cualquier contacto'), for (final n in nombres) (n, n)], onChanged: (v) => setState(() => o.contacto = v)),
        const SizedBox(height: 12),
        const Etiqueta('Que contenga (opcional)'),
        Campo(controller: _texto, hint: 'Ej: una calle, una palabra de las notas...', onChanged: (_) => setState(() {})),
        const SizedBox(height: 16),
        _FilaCasilla(texto: 'Solo jornadas a cobrar', valor: o.soloACobrar, color: const Color(0xFFF59E0B), onChanged: (v) => setState(() => o.soloACobrar = v)),
        const SizedBox(height: 12),
        _FilaCasilla(texto: 'Incluir montos', valor: o.montos, color: const Color(0xFF059669), onChanged: (v) => setState(() => o.montos = v)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z100, borderRadius: BorderRadius.circular(12)),
          child: _resumen(p, js),
        ),
        const SizedBox(height: 16),
        Builder(builder: (c) {
          final cancelar = BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop());
          final imprimir = BotonCaja('Imprimir', tipo: 'secundario', enabled: js.isNotEmpty, onTap: () => Navigator.of(context).pop((o, true)));
          // «Guardar PDF» pregunta dónde guardarlo (Guardar como de Windows o de Android)
          final guardar = BotonCaja('Guardar PDF', enabled: js.isNotEmpty, onTap: () => Navigator.of(context).pop((o, false)));
          if (MediaQuery.sizeOf(c).width < 600) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: imprimir), const SizedBox(width: 12), Expanded(child: guardar)]),
              const SizedBox(height: 10),
              cancelar,
            ]);
          }
          return Row(children: [Expanded(child: cancelar), const SizedBox(width: 12), Expanded(child: imprimir), const SizedBox(width: 12), Expanded(child: guardar)]);
        }),
      ]),
    );
  }

  Widget _resumen(Pal p, List<Map<String, dynamic>> js) {
    if (js.isEmpty) return Text('No hay jornadas con esos filtros.', textAlign: TextAlign.center, style: ts(14, c: p.medio));
    final t = totalesReporte(js);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: '${t.cantidad} ${t.cantidad == 1 ? 'jornada' : 'jornadas'}', style: ts(14, w: w7, c: p.medio)),
        TextSpan(text: ' · ${fijo1(t.horas)} Hs${o.montos ? ' · ${pesosRedondo(t.ingreso)}' : ''}${t.aCobrar > 0 ? ' · ${t.aCobrar} a cobrar' : ''}', style: ts(14, c: p.medio)),
      ]),
      textAlign: TextAlign.center,
    );
  }
}

class _FilaCasilla extends StatelessWidget {
  const _FilaCasilla({required this.texto, required this.valor, required this.onChanged, this.color});
  final String texto;
  final bool valor;
  final ValueChanged<bool> onChanged;
  final Color? color;
  @override
  Widget build(BuildContext context) => Pulsable(
        onTap: () => onChanged(!valor),
        builder: (c, h) => Row(children: [
          Casilla(valor: valor, onChanged: onChanged, color: color),
          const SizedBox(width: 12),
          Text(texto, style: ts(14, w: w5, c: Pal.de(context).medio)),
        ]),
      );
}

// =====================================================================================
//  LUGARES FRECUENTES
// =====================================================================================

Future<void> abrirLugares(BuildContext context, Registro r) => abrirVentana<void>(context, builder: (c) => _Lugares(registro: r));

class _Lugares extends StatefulWidget {
  const _Lugares({required this.registro});
  final Registro registro;
  @override
  State<_Lugares> createState() => _LugaresState();
}

class _LugaresState extends State<_Lugares> {
  Registro get r => widget.registro;
  final _nombre = TextEditingController(), _esquina = TextEditingController(), _altura = TextEditingController(), _link = TextEditingController(), _buscar = TextEditingController();
  late NotaControlador _nota = NotaControlador();
  int _editando = -1;
  List<String> _entornos = [];
  int _version = 0;
  final _claveForm = GlobalKey();

  @override
  void initState() {
    super.initState();
    r.addListener(_cambio);
  }

  @override
  void dispose() {
    r.removeListener(_cambio);
    _nota.dispose();
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  void _limpiar() {
    _editando = -1;
    _entornos = [];
    _nombre.clear();
    _esquina.clear();
    _altura.clear();
    _link.clear();
    _nota.dispose();
    _nota = NotaControlador();
    _version++;
    setState(() {});
  }

  void _editar(int i) {
    final l = r.lugares[i];
    _editando = i;
    _nombre.text = (l['name'] ?? '').toString();
    _esquina.text = (l['name2'] ?? '').toString();
    _altura.text = (l['altura'] ?? '').toString();
    _link.text = (l['link'] ?? '').toString();
    _entornos = ((l['profiles'] as List?) ?? const []).map((e) => e.toString()).where(r.entornos.containsKey).toList();
    _nota.dispose();
    _nota = NotaControlador((l['description'] ?? '').toString());
    _version++;
    setState(() {});
    // (lleva el formulario a la vista)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _claveForm.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  Future<void> _guardar() async {
    final name = _nombre.text.trim();
    if (name.isEmpty) {
      await dialogo(context, 'Atención', 'La calle es obligatoria (la altura va en su propio campo).');
      return;
    }
    final l = <String, dynamic>{'name': name, 'name2': _esquina.text.trim(), 'altura': _altura.text.trim(), 'link': _link.text.trim(), 'description': limpiarNota(_nota.html), 'profiles': [..._entornos]};
    final editaba = _editando > -1;
    r.guardarLugar(_editando, l);
    _limpiar();
    if (editaba && mounted) await dialogo(context, 'Lugar Actualizado', 'El lugar ha sido editado correctamente.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final total = r.lugares.length;
    final visibles = <int>[for (var i = 0; i < total; i++) if (coincideBusqueda(q, _partes(r.lugares[i]))) i];
    return MarcoVentana(
      titulo: 'Lugares Frecuentes',
      icono: Ic.caja,
      colorIcono: const Color(0xFF3B82F6),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          key: _claveForm,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Agregar / Editar Lugar', style: ts(14, w: w7, c: p.medio)),
            const SizedBox(height: 16),
            // la CALLE y la ALTURA, cada una en su lugar (nunca juntas en un mismo campo)
            calleYAltura(context, Campo(controller: _nombre, hint: 'Calle'), Campo(controller: _altura, hint: 'Altura', alineacion: TextAlign.center, teclado: TextInputType.text)),
            const SizedBox(height: 12),
            _par(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Etiqueta('Esquina (opcional)', size: 12), Campo(controller: _esquina, hint: 'Ej: Córdoba')]),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Etiqueta('Link de Google Maps (opcional)', size: 12), Campo(controller: _link, hint: 'Pegá el enlace acá')]),
            ),
            const SizedBox(height: 16),
            const Etiqueta('Entornos (tocá para marcar)', size: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in r.entornos.keys)
                _ChipEntorno(
                  nombre: e,
                  hex: r.entornos[e]!,
                  marcado: _entornos.contains(e),
                  onTap: () => setState(() => _entornos.contains(e) ? _entornos.remove(e) : _entornos.add(e)),
                ),
            ]),
            const SizedBox(height: 16),
            const Etiqueta('Notas del Lugar (Opcional)', size: 12),
            EditorNota(key: ValueKey('lug$_version'), controlador: _nota, altoMin: 120),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_editando > -1) ...[BotonCaja('Cancelar', tipo: 'secundario', onTap: _limpiar), const SizedBox(width: 8)],
              BotonCaja(_editando > -1 ? 'Actualizar' : 'Guardar', onTap: _guardar),
            ]),
          ]),
        ),
        const SizedBox(height: 24),
        TituloSeccion('Lugares Guardados', extra: _Contador(visibles.length == total ? '$total' : '${visibles.length} de $total')),
        const SizedBox(height: 8),
        Campo(controller: _buscar, hint: 'Buscar por calle, altura, contacto, nota o entorno…', onChanged: (_) => setState(() {}), prefijo: Padding(padding: const EdgeInsets.only(left: 12), child: Icono(Ic.lupa, size: 20, color: p.tenue))),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final e in r.entornos.keys)
            Row(mainAxisSize: MainAxisSize.min, children: [_Punto(hex: r.entornos[e]!, lleno: true, size: 10), const SizedBox(width: 6), Text(e, style: ts(11, w: w6, c: p.suave))]),
          SizedBox(width: double.infinity, child: Text('Punto lleno = el lugar es de ese entorno. Tocá un punto para cambiarlo. Debajo de cada lugar, en violeta, sus contactos (los que tienen esa dirección).', style: ts(11, c: p.tenue))),
        ]),
        const SizedBox(height: 12),
        if (total == 0)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('No hay lugares.', style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final i in visibles) Padding(padding: const EdgeInsets.only(bottom: 8), child: _filaLugar(p, i)),
      ]),
    );
  }

  List<String?> _partes(Map l) => [for (final c in r.contactosEn(nombreLugar(l), (l['altura'] ?? '').toString())) c['name']?.toString(), l['name']?.toString(), l['name2']?.toString(), l['altura']?.toString(), '${l['name'] ?? ''} ${l['altura'] ?? ''}', (l['name2'] ?? '').toString().isNotEmpty ? '${l['name']} y ${l['name2']}' : '', textoDeNota(l['description']?.toString()), ((l['profiles'] as List?) ?? const []).join(' ')];

  Widget _filaLugar(Pal p, int i) {
    final l = r.lugares[i];
    final contactosAca = r.contactosEn(nombreLugar(l), (l['altura'] ?? '').toString());
    final tieneNota = notaConTexto(l['description']?.toString());
    final ps = ((l['profiles'] as List?) ?? const []).map((e) => e.toString()).toList();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.bordeSuave)),
      child: Row(children: [
        if (tieneNota) ...[Icono(Ic.nota, size: 16, color: const Color(0xFFF59E0B)), const SizedBox(width: 8)],
        // calle (y debajo, sus contactos) · la altura aparte, en su recuadro
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // (la calle se toca: Google Maps —con su link o buscando la dirección— o copiar)
            Tocable(
              tooltip: (l['link'] ?? '').toString().isNotEmpty ? 'Abrir en Google Maps' : 'Buscar en Google Maps',
              alTocar: (pos) => menuDireccion(context, nombreLugar(l), (l['altura'] ?? '').toString(), link: (l['link'] ?? '').toString(), donde: pos),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(nombreLugar(l), style: ts(14, w: w7, c: p.fuerte))),
                const SizedBox(width: 6),
                // (azul si tiene su link; gris si no: Maps busca la dirección)
                Icono(Ic.pin, size: 13, color: (l['link'] ?? '').toString().isNotEmpty ? p.azul : Z.z400),
              ]),
            ),
            if (contactosAca.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final c in contactosAca)
                    Builder(builder: (_) {
                      // (con el detalle de ESTA dirección: «Bratter · Oficina»)
                      final det = r.direccionesContacto(c).where((d) => (d['label'] ?? '').isNotEmpty && mismaDireccion(d['street'], d['altura'], nombreLugar(l), l['altura'])).firstOrNull?['label'];
                      final texto = det == null ? c['name'].toString() : '${c['name']} · $det';
                      return (c['phone'] ?? '').toString().isEmpty
                          ? ChipPersona(texto)
                          : Tocable(tooltip: '${c['phone']}: WhatsApp, llamar o copiar', alTocar: (d) => menuTelefono(context, c['phone'].toString(), donde: d), child: ChipPersona(texto));
                    }),
                ]),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        RecuadroAltura((l['altura'] ?? '').toString()),
        const SizedBox(width: 6),
        for (final e in r.entornos.keys)
          Pulsable(
            onTap: () => r.alternarEntornoLugar(i, e),
            tooltip: '$e: ${ps.contains(e) ? 'sí' : 'no'} (clic para cambiar)',
            builder: (c, h) => AnimatedScale(scale: h ? 1.25 : 1, duration: const Duration(milliseconds: 120), child: Padding(padding: const EdgeInsets.all(3), child: _Punto(hex: r.entornos[e]!, lleno: ps.contains(e)))),
          ),
        const SizedBox(width: 4),
        BotonIcono(Ic.editar, size: 16, padding: 6, radius: 8, color: const Color(0xFF3B82F6), hoverColor: const Color(0xFF3B82F6), fondoHover: p.oscuro ? const Color(0x1A3B82F6) : const Color(0xFFEFF6FF), tooltip: 'Editar', onTap: () => _editar(i)),
        BotonIcono(Ic.tacho, size: 16, padding: 6, radius: 8, color: const Color(0xFFEF4444), hoverColor: const Color(0xFFEF4444), fondoHover: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), tooltip: 'Borrar', onTap: () async {
          if (await confirmar(context, 'Eliminar Lugar', '¿Seguro que querés borrar este lugar?')) {
            r.borrarLugar(i);
            _limpiar();
          }
        }),
      ]),
    );
  }
}

class _Punto extends StatelessWidget {
  const _Punto({required this.hex, required this.lleno, this.size = 14});
  final String hex;
  final bool lleno;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = colorDe(hex);
    final f = filete(hex, Pal.de(context).oscuro);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: lleno ? c : Colors.transparent, border: Border.all(color: c, width: 2), boxShadow: f != null ? [BoxShadow(color: f, spreadRadius: 1)] : null),
    );
  }
}

class _ChipEntorno extends StatelessWidget {
  const _ChipEntorno({required this.nombre, required this.hex, required this.marcado, required this.onTap});
  final String nombre, hex;
  final bool marcado;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return CajaPulsable(
      onTap: onTap,
      color: marcado ? (p.oscuro ? Z.b(0.10) : Z.blanco) : Colors.transparent,
      border: marcado ? (p.oscuro ? Z.b(0.30) : Z.z400) : (p.oscuro ? Z.b(0.10) : Z.z200),
      shadow: marcado ? sombraSm : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _Punto(hex: hex, lleno: marcado),
        const SizedBox(width: 8),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 144), child: Text(nombre, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: marcado ? p.fuerte : Z.z400))),
      ]),
    );
  }
}

class _Contador extends StatelessWidget {
  const _Contador(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.10) : Z.z100, borderRadius: BorderRadius.circular(6)),
      child: Text(texto, style: ts(12, w: w7, c: p.suave)),
    );
  }
}

// =====================================================================================
//  CONTACTOS
// =====================================================================================

Future<void> abrirContactos(BuildContext context, Registro r, {required void Function(String nombre) alVerHistorial}) async {
  final n = await abrirVentana<String>(context, builder: (c) => _Contactos(registro: r));
  if (n != null) alVerHistorial(n);
}

class _Contactos extends StatefulWidget {
  const _Contactos({required this.registro});
  final Registro registro;
  @override
  State<_Contactos> createState() => _ContactosState();
}

class _ContactosState extends State<_Contactos> {
  Registro get r => widget.registro;
  final _nombre = TextEditingController(), _tel = TextEditingController(), _buscar = TextEditingController();
  late NotaControlador _nota = NotaControlador();
  int _editando = -1;
  int _version = 0;
  final _abiertos = <int>{};

  /// Las direcciones del formulario (siempre al menos una): calle, altura, detalle corto
  /// («Oficina», «Casa») y el link de Google Maps (el de su Lugar Frecuente; si la dirección es
  /// nueva, al guardar queda como lugar con ese link).
  final _dirs = <(TextEditingController, TextEditingController, TextEditingController, TextEditingController)>[(TextEditingController(), TextEditingController(), TextEditingController(), TextEditingController())];
  final _claveForm = GlobalKey();

  static void _soltar((TextEditingController, TextEditingController, TextEditingController, TextEditingController) d) {
    d.$1.dispose();
    d.$2.dispose();
    d.$3.dispose();
    d.$4.dispose();
  }

  void _ponerDirs(List<Map<String, String>> ds) {
    for (final d in _dirs) {
      _soltar(d);
    }
    _dirs
      ..clear()
      ..addAll([
        for (final d in ds)
          (
            TextEditingController(text: d['street']),
            TextEditingController(text: d['altura']),
            TextEditingController(text: d['label'] ?? ''),
            TextEditingController(text: (r.lugarDe(d['street'] ?? '', d['altura'] ?? '')?['link'] ?? '').toString()),
          )
      ]);
    if (_dirs.isEmpty) _dirs.add((TextEditingController(), TextEditingController(), TextEditingController(), TextEditingController()));
  }

  @override
  void initState() {
    super.initState();
    r.addListener(_cambio);
  }

  @override
  void dispose() {
    r.removeListener(_cambio);
    _nota.dispose();
    _ponerDirs(const []);
    for (final d in _dirs) {
      _soltar(d);
    }
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  void _limpiar() {
    _editando = -1;
    _nombre.clear();
    _tel.clear();
    _ponerDirs(const []);
    _nota.dispose();
    _nota = NotaControlador();
    _version++;
    setState(() {});
  }

  void _editar(int i) {
    final c = r.contactos[i];
    _editando = i;
    _nombre.text = (c['name'] ?? '').toString();
    _tel.text = (c['phone'] ?? '').toString();
    _ponerDirs(r.direccionesContacto(c));
    _nota.dispose();
    _nota = NotaControlador((c['description'] ?? '').toString());
    _version++;
    setState(() {});
    // (lleva el formulario a la vista: editando uno de abajo de todo, antes había que subir a mano)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _claveForm.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  Future<void> _guardar() async {
    final editaba = _editando > -1;
    final ds = [for (final d in _dirs) {'street': d.$1.text.trim(), 'altura': d.$2.text.trim(), if (d.$3.text.trim().isNotEmpty) 'label': d.$3.text.trim()}];
    final sinCalle = ds.where((d) => d['street']!.isEmpty && d['altura']!.isNotEmpty).toList();
    if (sinCalle.isNotEmpty) {
      await dialogo(context, 'Atención', 'Falta la calle de la dirección con altura ${sinCalle.first['altura']}.');
      return;
    }
    final err = r.guardarContacto(_editando, nombre: _nombre.text, telefono: _tel.text, descripcion: limpiarNota(_nota.html), direcciones: ds);
    if (err != null) {
      await dialogo(context, 'Atención', err);
      return;
    }
    // (las direcciones nuevas quedan como Lugares Frecuentes con su link; si ya eran un lugar y se
    // cambió el link acá, se cambia en el lugar)
    for (final d in _dirs) {
      final calle = d.$1.text.trim(), altura = d.$2.text.trim(), link = linkSeguro(d.$4.text.trim());
      if (calle.isEmpty) continue;
      final i = r.lugares.indexWhere((l) => mismaDireccion(nombreLugar(l), l['altura'], calle, altura));
      if (i < 0) {
        if (altura.isNotEmpty || link.isNotEmpty) r.guardarLugar(-1, {'name': calle, 'name2': '', 'altura': altura, 'link': link, 'description': '', 'profiles': <String>[]});
      } else if (link != (r.lugares[i]['link'] ?? '').toString()) {
        r.guardarLugar(i, {...r.lugares[i], 'link': link});
      }
    }
    _limpiar();
    if (editaba && mounted) await dialogo(context, 'Contacto Actualizado', 'Editado con éxito.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final total = r.contactos.length;
    final visibles = <int>[
      for (var i = 0; i < total; i++)
        if (coincideBusqueda(q, [r.contactos[i]['name']?.toString(), ...r.direccionesContacto(r.contactos[i]).map(textoDireccion), r.contactos[i]['phone']?.toString(), textoDeNota(r.contactos[i]['description']?.toString())])) i
    ];
    return MarcoVentana(
      titulo: 'Contactos (Base Inteligente)',
      icono: Ic.grupo,
      colorIcono: const Color(0xFFA855F7),
      ancho: 576,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          key: _claveForm,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Agregar / Editar Contacto', style: ts(14, w: w7, c: p.medio)),
            const SizedBox(height: 16),
            _par(context, Campo(controller: _nombre, hint: 'Nombre'), Campo(controller: _tel, hint: 'WhatsApp / Teléfono', teclado: TextInputType.phone)),
            const SizedBox(height: 12),
            const Etiqueta('Dónde está (opcional)', size: 12),
            Text('Una ficha por dirección (por ejemplo, la oficina y la casa de un administrador), con qué es cada una. Elegí un Lugar Frecuente de la lista y se completan la calle, la altura y su link.', style: ts(11.5, c: p.tenue, h: 1.35)),
            const SizedBox(height: 10),
            for (var k = 0; k < _dirs.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilaDireccion(
                  key: ObjectKey(_dirs[k].$1),
                  registro: r,
                  calle: _dirs[k].$1,
                  altura: _dirs[k].$2,
                  detalle: _dirs[k].$3,
                  link: _dirs[k].$4,
                  alCambiar: () => setState(() {}),
                  alQuitar: _dirs.length > 1 || _dirs[k].$1.text.isNotEmpty || _dirs[k].$2.text.isNotEmpty
                      ? () => setState(() {
                            _soltar(_dirs.removeAt(k));
                            if (_dirs.isEmpty) _dirs.add((TextEditingController(), TextEditingController(), TextEditingController(), TextEditingController()));
                          })
                      : null,
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: BotonCaja('+ Agregar otra dirección', tipo: 'secundario', onTap: () => setState(() => _dirs.add((TextEditingController(), TextEditingController(), TextEditingController(), TextEditingController())))),
            ),
            const SizedBox(height: 16),
            const Etiqueta('Notas del Contacto (Opcional)', size: 12),
            EditorNota(key: ValueKey('con$_version'), controlador: _nota, altoMin: 120),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_editando > -1) ...[BotonCaja('Cancelar', tipo: 'secundario', onTap: _limpiar), const SizedBox(width: 8)],
              BotonCaja(_editando > -1 ? 'Actualizar' : 'Guardar', onTap: _guardar),
            ]),
          ]),
        ),
        const SizedBox(height: 24),
        TituloSeccion('Contactos Guardados', extra: _Contador(visibles.length == total ? '$total' : '${visibles.length} de $total')),
        const SizedBox(height: 12),
        Campo(controller: _buscar, hint: 'Buscar por nombre, calle, altura, teléfono o nota…', onChanged: (_) => setState(() {}), prefijo: Padding(padding: const EdgeInsets.only(left: 12), child: Icono(Ic.lupa, size: 20, color: p.tenue))),
        const SizedBox(height: 12),
        if (total == 0)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('No hay contactos guardados.', style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final i in visibles) Padding(padding: const EdgeInsets.only(bottom: 12), child: _tarjeta(p, i)),
      ]),
    );
  }

  Widget _tarjeta(Pal p, int i) {
    final c = r.contactos[i];
    final nombre = c['name'].toString();
    final n = r.trabajosDeContacto(nombre);
    final tel = (c['phone'] ?? '').toString();
    final dirs = r.direccionesContacto(c);
    final abierto = _abiertos.contains(i);
    Widget chip(Widget icono, String t, Color fg, Color bg, Color bd) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: bd)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [icono, const SizedBox(width: 4), Flexible(child: Text(t, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: fg)))]),
        );
    return Container(
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Pulsable(
          onTap: () => setState(() => abierto ? _abiertos.remove(i) : _abiertos.add(i)),
          builder: (bc, h) => Container(
            color: h ? p.hover.withValues(alpha: p.oscuro ? 0.5 : 0.6) : Colors.transparent,
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: p.oscuro ? Z.b(0.10) : Z.z100, borderRadius: BorderRadius.circular(8)), child: Icono(Ic.persona, size: 20, color: Z.z500)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(nombre, style: ts(16, w: w7, c: p.fuerte))),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    chip(const SizedBox.shrink(), '$n ${n == 1 ? 'Trabajo' : 'Trabajos'}', p.oscuro ? Z.z400 : Z.z600, p.oscuro ? Z.z800 : Z.z100, p.oscuro ? Z.z700 : Z.z200),
                    if (tel.isNotEmpty)
                      Tocable(
                        tooltip: 'WhatsApp, llamar o copiar',
                        alTocar: (d) => menuTelefono(context, tel, donde: d),
                        child: chip(Icono(Ic.telefono, size: 14, color: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF059669)), tel, p.oscuro ? const Color(0xFF34D399) : const Color(0xFF059669), p.oscuro ? const Color(0x1A10B981) : const Color(0xFFECFDF5), p.oscuro ? const Color(0x3310B981) : const Color(0xFFA7F3D0)),
                      ),
                  ]),
                  // sus direcciones: la calle y, aparte, la altura
                  if (dirs.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final d in dirs)
                        Tocable(
                          tooltip: 'Abrir en Google Maps',
                          alTocar: (pos) => menuDireccion(context, d['street'] ?? '', d['altura'] ?? '', link: (r.lugarDe(d['street'] ?? '', d['altura'] ?? '')?['link'] ?? '').toString(), donde: pos),
                          child: ChipDireccion(d, conLink: (r.lugarDe(d['street'] ?? '', d['altura'] ?? '')?['link'] ?? '').toString().isNotEmpty),
                        ),
                    ]),
                  ],
                ]),
              ),
              BotonIcono(Ic.editar, size: 16, padding: 6, radius: 8, color: const Color(0xFF3B82F6), hoverColor: const Color(0xFF3B82F6), fondoHover: p.oscuro ? const Color(0x1A3B82F6) : const Color(0xFFEFF6FF), tooltip: 'Editar', onTap: () => _editar(i)),
              BotonIcono(Ic.tacho, size: 16, padding: 6, radius: 8, color: const Color(0xFFEF4444), hoverColor: const Color(0xFFEF4444), fondoHover: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), tooltip: 'Borrar', onTap: () async {
                if (await confirmar(context, 'Eliminar Contacto', '¿Seguro que querés borrar este contacto?')) {
                  r.borrarContacto(i);
                  _abiertos.clear();
                  _limpiar();
                }
              }),
              Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: AnimatedRotation(turns: abierto ? 0.5 : 0, duration: const Duration(milliseconds: 200), child: Icono(Ic.abajo, size: 20, color: Z.z400))),
            ]),
          ),
        ),
        // (el detalle se despliega suave: lib/serie/movimiento.dart)
        Despliegue(
          abierto: abierto,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.bordeLinea))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (dirs.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z50, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.bordeLinea)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(dirs.length == 1 ? 'DÓNDE ESTÁ' : 'DÓNDE ESTÁ (${dirs.length} DIRECCIONES)', style: ts(10, w: w7, c: p.tenue, ls: 0.5)),
                    for (final d in dirs)
                      Builder(builder: (_) {
                        final l = r.lugarDe(d['street']!, d['altura']!);
                        final link = (l?['link'] ?? '').toString();
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(children: [
                            // (el 📍 abre el mapa: azul si el lugar tiene su link; gris si no, Maps busca la dirección)
                            Tocable(
                              tooltip: link.isNotEmpty ? 'Abrir en Google Maps' : 'Sin link guardado: buscar en Google Maps',
                              alTocar: (pos) => menuDireccion(context, d['street']!, d['altura']!, link: link, donde: pos),
                              child: Padding(padding: const EdgeInsets.all(2), child: Icono(Ic.pin, size: 16, color: link.isNotEmpty ? p.azul : Z.z400)),
                            ),
                            const SizedBox(width: 6),
                            if ((d['label'] ?? '').isNotEmpty) ...[
                              Text('${d['label']}:', style: ts(13, w: w8, c: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE))),
                              const SizedBox(width: 6),
                            ],
                            Flexible(child: Text(d['street']!, style: ts(14, w: w7, c: p.medio))),
                            const SizedBox(width: 8),
                            RecuadroAltura(d['altura']!),
                            if (l != null) ...[const SizedBox(width: 8), Tooltip(message: 'Está en tus Lugares Frecuentes', child: Text('★ Frecuente', style: ts(11, w: w7, c: p.tenue)))],
                          ]),
                        );
                      }),
                  ]),
                ),
              if (notaConTexto(c['description']?.toString()))
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.oscuro ? const Color(0x1A78350F) : const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.oscuro ? const Color(0x3378350F) : const Color(0xFFFEF3C7))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Icono(Ic.nota, size: 12, color: p.oscuro ? const Color(0xFFF59E0B) : const Color(0xFFD97706)), const SizedBox(width: 4), Text('NOTA DEL CONTACTO', style: ts(10, w: w7, c: p.oscuro ? const Color(0xFFF59E0B) : const Color(0xFFD97706), ls: 0.5))]),
                    const SizedBox(height: 8),
                    NotaVista(c['description']?.toString(), size: 12, color: p.oscuro ? const Color(0xFFFDE68A) : const Color(0xFF78350F), alto: 1.4),
                  ]),
                ),
              CajaPulsable(
                onTap: () => Navigator.of(context).pop(nombre),
                color: p.oscuro ? const Color(0x4D581C87) : const Color(0xFFF3E8FF),
                hoverColor: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF),
                shadow: sombraSm,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icono(Ic.reloj, size: 20, color: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE)),
                  const SizedBox(width: 8),
                  Text('Ver Historial de Trabajos', style: ts(14, w: w7, c: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE))),
                ]),
              ),
            ]),
          )),
      ]),
    );
  }
}

// ── Piezas de direcciones (las usan Lugares, Contactos y la nueva jornada) ─────────

/// Calle y altura, cada una con su etiqueta y su campo (la altura, angosta, a la derecha).
Widget calleYAltura(BuildContext context, Widget calle, Widget altura, {String etiquetaCalle = 'Calle', Widget? quitar}) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Etiqueta(etiquetaCalle, size: 12), calle])),
      const SizedBox(width: 10),
      SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? 92 : 112, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Etiqueta('Altura', size: 12), altura])),
      if (quitar != null) ...[const SizedBox(width: 4), quitar],
    ]);

/// La ALTURA en su propio recuadro («Nº 1517»; sin altura: «S/N»).
class RecuadroAltura extends StatelessWidget {
  const RecuadroAltura(this.altura, {super.key, this.chico = false});
  final String altura;
  final bool chico;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final a = altura.trim();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: chico ? 6 : 8, vertical: chico ? 1 : 2),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.10) : Z.z100, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.oscuro ? Z.b(0.08) : Z.z200)),
      child: Text.rich(
        TextSpan(children: [
          if (a.isNotEmpty) TextSpan(text: 'Nº ', style: ts(chico ? 9.5 : 10, w: w6, c: p.tenue)),
          TextSpan(text: a.isEmpty ? 'S/N' : a, style: ts(chico ? 11.5 : 12.5, w: w7, c: p.oscuro ? Z.z200 : Z.z700)),
        ]),
      ),
    );
  }
}

/// Una dirección como chip: 📍 calle + la altura en su recuadro.
class ChipDireccion extends StatelessWidget {
  const ChipDireccion(this.d, {super.key, this.destacada = false, this.conLink});
  final Map<String, String> d;
  final bool destacada;
  /// (ventana de contactos) el 📍 azul si el lugar tiene su link, gris si no.
  final bool? conLink;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.only(left: 8, right: 4, top: 3, bottom: 3),
      decoration: BoxDecoration(
        color: destacada ? (p.oscuro ? const Color(0x1A3B82F6) : const Color(0xFFEFF6FF)) : (p.oscuro ? Z.z800 : Z.z50),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: destacada ? const Color(0x803B82F6) : (p.oscuro ? Z.z700 : Z.z200)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icono(Ic.pin, size: 13, color: (destacada || conLink == true) ? p.azul : p.tenue),
        const SizedBox(width: 4),
        if ((d['label'] ?? '').isNotEmpty) ...[
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text('${d['label']}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w8, c: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE)))),
          const SizedBox(width: 4),
        ],
        Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(d['street'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: p.oscuro ? Z.z300 : Z.z700)))),
        const SizedBox(width: 6),
        RecuadroAltura(d['altura'] ?? '', chico: true),
      ]),
    );
  }
}

/// Un contacto como chip violeta chiquito (los contactos de un lugar).
class ChipPersona extends StatelessWidget {
  const ChipPersona(this.nombre, {super.key, this.tooltip});
  final String nombre;
  final String? tooltip;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final w = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0x33581C87) : const Color(0xFFFAF5FF), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icono(Ic.persona, size: 11, color: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE)),
        const SizedBox(width: 4),
        Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w7, c: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE))))),
      ]),
    );
    return tooltip == null ? w : Tooltip(message: tooltip!, child: w);
  }
}

/// Un renglón de dirección del formulario de un contacto: CALLE (con la lista de Lugares
/// Frecuentes: elegir uno completa calle y altura) + ALTURA + quitar. Debajo, si coincide con un
/// Lugar Frecuente, lo dice (y ofrece su mapa).
class FilaDireccion extends StatefulWidget {
  const FilaDireccion({super.key, required this.registro, required this.calle, required this.altura, required this.alCambiar, this.alQuitar, this.detalle, this.link});
  final Registro registro;
  final TextEditingController calle, altura;
  /// (formulario de contactos) qué es esa dirección («Oficina») y su link de Google Maps.
  final TextEditingController? detalle, link;
  final VoidCallback alCambiar;
  final VoidCallback? alQuitar;
  @override
  State<FilaDireccion> createState() => _FilaDireccionState();
}

class _FilaDireccionState extends State<FilaDireccion> {
  final _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = widget.registro;
    final l = widget.calle.text.trim().isEmpty ? null : r.lugarDe(widget.calle.text, widget.altura.text);
    final link = (l?['link'] ?? '').toString();
    final calle = LayoutBuilder(
      builder: (c, cons) => RawAutocomplete<Map<String, dynamic>>(
        textEditingController: widget.calle,
        focusNode: _foco,
        displayStringForOption: nombreLugar,
        optionsBuilder: (v) {
          final q = normalizar(v.text);
          return r.lugares.where((x) => q.isEmpty || normalizar(etiquetaLugar(x)).contains(q)).take(40);
        },
        onSelected: (x) {
          widget.calle.text = nombreLugar(x);
          widget.altura.text = (x['altura'] ?? '').toString();
          widget.link?.text = (x['link'] ?? '').toString();
          widget.alCambiar();
          setState(() {});
        },
        fieldViewBuilder: (ctx, ctrl, foco, alEnviar) => Campo(controller: ctrl, focusNode: foco, hint: 'Ej: Uriburu', onChanged: (_) {
          widget.alCambiar();
          setState(() {});
        }),
        optionsViewBuilder: (ctx, alElegir, ops) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: p.oscuro ? Z.z900 : Z.blanco,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 240, maxWidth: cons.maxWidth),
              child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [
                for (final o in ops)
                  Pulsable(
                    onTap: () => alElegir(o),
                    builder: (_, h) => Container(
                      color: h ? p.hover : Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        Icono(Ic.pin, size: 14, color: p.tenue),
                        const SizedBox(width: 6),
                        Expanded(child: Text(nombreLugar(o), overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte))),
                        const SizedBox(width: 8),
                        RecuadroAltura((o['altura'] ?? '').toString()),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
    final filaCalle = calleYAltura(
      context,
      calle,
      Campo(controller: widget.altura, hint: 'Altura', alineacion: TextAlign.center, onChanged: (_) {
        widget.alCambiar();
        setState(() {});
      }),
      quitar: widget.alQuitar == null
          ? const SizedBox(width: 32)
          : BotonIcono(Ic.cruz, size: 16, padding: 8, radius: 8, color: Z.z400, hoverColor: const Color(0xFFEF4444), fondoHover: Colors.transparent, tooltip: 'Quitar esta dirección', onTap: widget.alQuitar),
    );
    // (formulario de contactos: una ficha con qué es la dirección, calle y altura, y su link)
    if (widget.detalle != null && widget.link != null) {
      final ln = widget.link!.text.trim();
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.bordeSuave)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Campo(controller: widget.detalle!, hint: 'Qué es (oficina, casa, local…)', formatos: [LengthLimitingTextInputFormatter(60)]),
          const SizedBox(height: 8),
          filaCalle,
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Campo(controller: widget.link!, hint: 'Link de Google Maps (opcional)', teclado: TextInputType.url, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 4),
            BotonIcono(Ic.pin, size: 17, padding: 8, radius: 8, color: ln.isNotEmpty ? p.azul : Z.z400, tooltip: ln.isNotEmpty ? 'Probar el link' : 'Buscar la dirección en Google Maps', onTap: () => abrirMapa(widget.calle.text, widget.altura.text, link: ln)),
          ]),
          if (widget.calle.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                l != null ? 'Está en tus Lugares Frecuentes${link.isNotEmpty ? ' (con su link)' : ''}.' : 'Es nueva: al guardar queda en tus Lugares Frecuentes${ln.isNotEmpty ? ', con este link' : ''}.',
                style: ts(11.5, w: w6, c: l != null ? p.azul : p.tenue),
              ),
            ),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      filaCalle,
      if (l != null)
        Padding(
          padding: const EdgeInsets.only(top: 5, left: 2),
          child: Row(children: [
            Icono(Ic.pin, size: 12, color: p.azul),
            const SizedBox(width: 4),
            Flexible(child: Text('Está en tus Lugares Frecuentes', style: ts(11.5, w: w6, c: p.azul))),
            if (link.isNotEmpty) ...[
              const SizedBox(width: 8),
              Pulsable(onTap: () => abrirLink(link), builder: (_, h) => Text('Abrir mapa', style: ts(11.5, w: w7, c: p.azul, deco: TextDecoration.underline))),
            ],
          ]),
        ),
    ]);
  }
}

// =====================================================================================
//  PROMPT PARA LA IA
// =====================================================================================

String? _baseIA;
Future<String> textoBaseIA() async => _baseIA ??= await rootBundle.loadString('assets/trabajo/prompt_ia.txt');

Future<void> abrirPromptIA(BuildContext context, Registro r) async {
  final base = await textoBaseIA();
  if (!context.mounted) return;
  await abrirVentana<void>(context, builder: (c) => _PromptIA(registro: r, base: base));
}

class _PromptIA extends StatefulWidget {
  const _PromptIA({required this.registro, required this.base});
  final Registro registro;
  final String base;
  @override
  State<_PromptIA> createState() => _PromptIAState();
}

class _PromptIAState extends State<_PromptIA> {
  final _scroll = ControlSuave();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final r = widget.registro;
    final o = r.iaOpciones;
    final txt = armarPromptIA(widget.base, r);
    String fmt(int n) => montoAR(n);
    int costo(String k) => caracteres(armarPromptIA(widget.base, r, opciones: {...o, k: true})) - caracteres(armarPromptIA(widget.base, r, opciones: {...o, k: false}));
    final partes = [if (o['lugares'] != false) 'con Lugares Frecuentes', if (o['contactos'] != false) 'con Contactos'];
    final violetaTxt = p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
    Widget paso(int n, String negrita, String resto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 24, height: 24, decoration: BoxDecoration(color: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE), shape: BoxShape.circle), child: Center(child: Text('$n', style: ts(12, w: w9, c: violetaTxt)))),
            const SizedBox(width: 12),
            Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: negrita, style: ts(14, w: w7, c: p.fuerte)), TextSpan(text: resto, style: ts(14, c: p.medio))]), style: ts(14, h: 1.375))),
          ]),
        );
    Widget opcion(String k, String titulo, String desc, int cuantos, String unidad, String unidades) {
      final on = o[k] != false;
      return Pulsable(
          onTap: () => r.cambiarOpcionIA(k, !on),
          builder: (c, h) => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: on ? (p.oscuro ? const Color(0x0D8B5CF6) : const Color(0x80F5F3FF)) : Colors.transparent, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? (p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE)) : p.borde)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Casilla(valor: on, onChanged: (v) => r.cambiarOpcionIA(k, v), color: const Color(0xFF7C3AED)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ts(14, w: w7, c: p.fuerte)),
                  const SizedBox(height: 2),
                  Text(desc, style: ts(12, c: p.suave, h: 1.35)),
                  const SizedBox(height: 4),
                  Text('${fmt(cuantos)} ${cuantos == 1 ? unidad : unidades} · ${on ? 'suma' : 'sumaría'} ${fmt(costo(k))} caracteres', style: ts(11, w: w7, c: violetaTxt)),
                ]),
              ),
            ]),
          ),
      );
    }

    return MarcoVentana(
      titulo: 'Prompt para la IA',
      icono: Ic.chispas,
      colorIcono: const Color(0xFF8B5CF6),
      ancho: 672,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        paso(1, 'Copiá el prompt', ' y pegalo en un chat nuevo (ChatGPT, Gemini, Claude…). Te contesta «Registro de Trabajo listo». Si tenés el día en dos trabajos separados, te pregunta si son jornadas aparte.'),
        paso(2, 'Dictale el día', ' en uno o en varios mensajes: con cada uno te muestra el día actualizado.'),
        paso(3, 'Decile «terminé el día»:', ' te da el día completo y el código.'),
        paso(4, 'En la jornada, tocá «Pegar de la IA»', ' y pegá el código. Revisás y guardás.'),
        Text('Si el chat se llena, abrí uno nuevo y copiá el prompt otra vez: siempre sale con tus datos al día.', style: ts(12, c: p.suave, h: 1.6)),
        const SizedBox(height: 20),
        const Etiqueta('Qué lleva el prompt'),
        Builder(builder: (c) {
          final a = opcion('lugares', 'Lugares Frecuentes', 'La IA escribe cada lugar exacto y deduce el jefe. Sin la lista, el registro los reconoce igual al pegar.', r.lugares.length, 'lugar', 'lugares');
          final b = opcion('contactos', 'Contactos', 'La IA usa el nombre exacto, con su rol. Sin la lista, el registro los reconoce igual al pegar.', r.contactos.length, 'contacto', 'contactos');
          // celular: una debajo de la otra; PC: lado a lado, del mismo alto
          if (MediaQuery.sizeOf(c).width < 600) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 8), b]);
          return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));
        }),
        const SizedBox(height: 20),
        Row(children: [
          const Etiqueta('Vista previa'),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${fmt(caracteres(txt))} caracteres · ${partes.isEmpty ? 'sin listas' : partes.join(' y ')}', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w6, c: p.suave)))),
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
      // En la app alcanza con copiar (en el HTML también se podía bajar un .txt).
      // Celular: además «Mandar a la IA» (el texto va entero, directo a la app: ver
      // lib/serie/compartir.dart; pegado, a veces llegaba cortado).
      pie: Row(children: [
        Expanded(
          flex: 2,
          child: BotonCaja('Copiar prompt', tipo: 'violeta', onTap: () async {
            final entero = await copiarEntero(txt);
            if (!context.mounted) return;
            aviso(context, entero
                ? 'Prompt copiado entero (${milesSerie(txt.length)} caracteres): pegalo en un chat nuevo de la IA${puedeCompartir ? '. Si al pegar sale cortado, pegalo manteniendo apretado el cuadro del chat → «Pegar» (no con la sugerencia del teclado), o usá «Mandar a la IA» → «Como archivo»' : ''}'
                : 'El portapapeles lo cortó. Usá «Mandar a la IA» → «Como archivo»: llega siempre entero.');
          }),
        ),
        if (puedeCompartir) ...[
          const SizedBox(width: 8),
          Expanded(flex: 2, child: BotonCaja('Mandar a la IA', tipo: 'secundario', onTap: () async {
            final ok = await mandarALaIA(context, txt, nombreArchivo: 'Prompt Registro de Trabajo.txt');
            if (!ok && context.mounted) aviso(context, 'No se pudo abrir «Compartir». Usá «Copiar prompt».');
          })),
        ],
      ]),
    );
  }
}

// =====================================================================================
//  PEGAR EL CÓDIGO DE LA IA
// =====================================================================================

/// Devuelve las jornadas leídas del código (ya agregados a la base los contactos / lugares nuevos marcados), o null.
Future<List<Map<String, dynamic>>?> abrirPegarIA(BuildContext context, Registro r, {String? entornoFormulario}) async {
  final res = await abrirVentana<Object>(context, builder: (c) => _PegarIA(registro: r, entornoFormulario: entornoFormulario));
  if (res == 'prompt' && context.mounted) {
    await abrirPromptIA(context, r);
    return null;
  }
  if (res is! LecturaIA) return null;
  return res.jornadas;
}

class _PegarIA extends StatefulWidget {
  const _PegarIA({required this.registro, this.entornoFormulario});
  final Registro registro;
  final String? entornoFormulario;
  @override
  State<_PegarIA> createState() => _PegarIAState();
}

class _PegarIAState extends State<_PegarIA> {
  final _codigo = TextEditingController();
  LecturaIA? _lectura;
  String? _error;
  Timer? _t;
  final _marcadosC = <int>{}, _marcadosL = <int>{};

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
      try {
        _lectura = parsearCodigoIA(widget.registro, v, entornoFormulario: widget.entornoFormulario);
        // ¿alguna jornada del código ya está cargada? (la IA a veces repite una jornada que ya me
        // había dado: pegarla otra vez la duplicaría)
        String paradas(Map j) => Registro.destinosDe(j).map((d) => normalizar('${d['location'] ?? ''} ${d['altura'] ?? ''}')).join('|');
        for (final j in _lectura!.jornadas) {
          final igual = widget.registro.todas.any((x) => x['date'] == j['date'] && x['profile'] == j['profile'] && (x['startTime'] ?? '') == (j['startTime'] ?? '') && paradas(x) == paradas(j));
          if (igual) {
            final donde = Registro.destinosDe(j).map((d) => '${d['location'] ?? ''} ${d['altura'] ?? ''}'.trim()).where((t) => t.isNotEmpty).join(', ');
            _lectura!.avisos.add('La jornada del ${fechaCorta(j['date'].toString())}${donde.isEmpty ? '' : ' ($donde)'} es IGUAL a una que ya tenés cargada: si la pegás, va a quedar repetida.');
          }
        }
        _marcadosC
          ..clear()
          ..addAll(List.generate(_lectura!.contactosNuevos.length, (i) => i));
        _marcadosL
          ..clear()
          ..addAll(List.generate(_lectura!.lugaresNuevos.length, (i) => i));
      } on FormatException catch (e) {
        _error = e.message;
      } catch (e) {
        _error = 'No se pudo leer el código: $e';
      }
    });
  }

  /// (iaApply) agrega a la base los nuevos marcados.
  void _aplicar() {
    final l = _lectura;
    if (l == null) return;
    final r = widget.registro;
    final addC = [for (final i in _marcadosC) l.contactosNuevos[i]].where((c) => !r.contactos.any((x) => normalizar(x['name']) == normalizar(c['name']))).toList();
    final addL = [for (final i in _marcadosL) l.lugaresNuevos[i]].where((x) => iaBuscarLugar(r, x['name'].toString(), x['altura'].toString()) == null).toList();
    for (final c in addC) {
      // (con su teléfono, su dirección y su nota, como los dictaste)
      r.contactos.add({'name': c['name'], 'phone': c['phone'], 'description': (c['description'] ?? '').toString(), if ((c['place'] ?? '').toString().isNotEmpty) 'place': c['place'], if (c['addresses'] is List) 'addresses': c['addresses']});
    }
    for (final x in addL) {
      r.lugares.add({'name': x['name'], 'name2': '', 'altura': x['altura'], 'link': x['link'], 'description': (x['description'] ?? '').toString(), 'profiles': r.entornos.keys.where((e) => (x['profiles'] as List).contains(e)).toList()});
    }
    if (addC.isNotEmpty || addL.isNotEmpty) {
      r.marcarCambio();
      final partes = [if (addC.isNotEmpty) '${addC.length} ${addC.length == 1 ? 'contacto' : 'contactos'}', if (addL.isNotEmpty) '${addL.length} ${addL.length == 1 ? 'lugar' : 'lugares'}'];
      aviso(context, '${addC.length + addL.length == 1 ? 'Se agregó ' : 'Se agregaron '}${partes.join(' y ')} a tu base');
    }
    Navigator.of(context).pop(l);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final l = _lectura;
    final ok = l != null;
    return MarcoVentana(
      titulo: 'Pegar el código de la IA',
      icono: Ic.chispas,
      colorIcono: const Color(0xFF8B5CF6),
      ancho: 576,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pegá el bloque de código que te dio la IA cuando le dijiste «terminé el día» (o «agendame este contacto / este lugar»).', style: ts(14, c: p.suave)),
        const SizedBox(height: 12),
        Campo(
          controller: _codigo,
          hint: esCelular ? 'Mantené apretado acá y elegí «Pegar»' : 'Pegá acá el código (Ctrl+V)',
          lineas: 5,
          maxLineas: 10,
          monoespaciada: true,
          estilo: TextStyle(fontFamily: 'Consolas', fontFamilyFallback: const ['Courier New', 'monospace'], fontSize: 12, height: 1.6, color: p.fuerte),
          // (en el celular NO: si no, se abre el teclado solo y tapa la ventana; se pega con el botón «Pegar» o tocando el cuadro)
          autofocus: !esCelular,
          onChanged: (_) {
            _t?.cancel();
            _t = Timer(const Duration(milliseconds: 120), _leer);
          },
        ),
        const SizedBox(height: 8),
        Row(children: [
          CajaPulsable(
            onTap: () async {
              final d = await Clipboard.getData(Clipboard.kTextPlain);
              if (d?.text != null && d!.text!.isNotEmpty) {
                _codigo.text = d.text!;
                _leer();
              } else if (context.mounted) {
                aviso(context, esCelular ? 'Mantené apretado el recuadro y elegí «Pegar»' : 'Pegalo con Ctrl+V', 'warn');
              }
            },
            color: p.oscuro ? Z.b(0.05) : Z.z100,
            hoverColor: p.hoverFuerte,
            border: p.borde,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icono(Ic.portapapeles, size: 16, color: p.oscuro ? Z.z200 : Z.z700), const SizedBox(width: 8), Text('Pegar', style: ts(14, w: w7, c: p.oscuro ? Z.z200 : Z.z700))]),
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
        if (l != null) ...[const SizedBox(height: 16), ..._resultado(p, l)],
      ]),
      pie: Row(children: [
        Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', tamTexto: MediaQuery.sizeOf(context).width < 600 ? 13 : null, padding: MediaQuery.sizeOf(context).width < 600 ? const EdgeInsets.symmetric(horizontal: 8, vertical: 10) : null, onTap: () => Navigator.of(context).pop())),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: BotonCaja(
            // (en el celular, más corto para que entre)
            // (código solo con contactos / lugares: los agrega y listo)
            ok && l.jornadas.isEmpty
                ? 'Agregar a tu base'
                : MediaQuery.sizeOf(context).width < 600
                    ? (ok && l.jornadas.length > 1 ? 'Completar 1 de ${l.jornadas.length}' : 'Completar')
                    : (ok && l.jornadas.length > 1 ? 'Completar la jornada 1 de ${l.jornadas.length}' : 'Completar la jornada'),
            tipo: 'violeta',
            enabled: ok,
            onTap: _aplicar,
          ),
        ),
      ]),
    );
  }

  List<Widget> _resultado(Pal p, LecturaIA l) {
    String dinero(Map j) {
      final medio = Registro.textoPago(j, corto: true);
      final base = j['noCharge'] == true ? 'No se cobra' : ((j['income'] as num) > 0 ? pesos(j['income'] as num) : 'A cobrar');
      return medio == null ? base : '$base (${medio.toLowerCase()})';
    }
    final w = <Widget>[
      if (l.jornadas.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text((l.jornadas.length == 1 ? 'Se entiende así' : 'Trae ${l.jornadas.length} jornadas: se completan de a una').toUpperCase(), style: ts(12, w: w7, c: p.suave, ls: 0.6))),
    ];
    for (var i = 0; i < l.jornadas.length; i++) {
      final j = l.jornadas[i];
      final hex = widget.registro.entornos[j['profile']] ?? '#52525b';
      final ds = (j['destinations'] as List).cast<Map>();
      // Borde de color a la izquierda con esquinas redondeadas: Flutter no pinta bordes de distinto color con
      // radio, así que la franja va por dentro de un ClipRRect (mismo aspecto que el original).
      w.add(Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: colorDe(hex), width: 5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // (fecha y plata en una fila; en un celular angosto, la plata va debajo de la fecha)
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, runSpacing: 2, children: [
            Text('${l.jornadas.length > 1 ? '${i + 1}. ' : ''}${fechaTexto(j['date'].toString())}', style: ts(15, w: w7, c: p.fuerte)),
            Text.rich(TextSpan(children: [
              TextSpan(text: dinero(j), style: ts(14, w: w7, c: j['noCharge'] == true ? Z.z500 : ((j['income'] as num) > 0 ? p.verde : p.ambarTexto))),
              if ((j['expense'] as num) > 0) TextSpan(text: ' · gastos ${pesos(j['expense'] as num)}', style: ts(14, w: w6, c: const Color(0xFFEF4444))),
            ])),
          ]),
          const SizedBox(height: 2),
          Text.rich(TextSpan(children: [
            TextSpan(text: j['profile'].toString(), style: ts(13, w: w6, c: tinta(hex, p.oscuro))),
            TextSpan(text: ' · ${rangoHorario(j['startTime'].toString(), j['endTime'].toString())}', style: ts(13, w: w6, c: p.medio)),
          ])),
          const SizedBox(height: 8),
          for (final d in ds)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•  ', style: ts(13, c: Z.z400)),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${d['location']} ${d['altura']}'.trim().isEmpty ? 'Sin dirección' : '${d['location']} ${d['altura']}'.trim(), style: ts(13, w: w7, c: p.medio)),
                    if ((d['mapLink'] ?? '').toString().isNotEmpty) TextSpan(text: ' (mapa)', style: ts(11, w: w7, c: p.azul)),
                    if ((d['startTime'] ?? '').toString().isNotEmpty || (d['endTime'] ?? '').toString().isNotEmpty) TextSpan(text: ' · ${formato12h(d['startTime'].toString())} - ${formato12h(d['endTime'].toString())}', style: ts(13, c: Z.z500)),
                    if ((d['contact'] ?? '').toString().isNotEmpty) TextSpan(text: ' · ${d['contact'].toString().replaceAll('; ', ', ')}', style: ts(13, w: w6, c: p.purpura)),
                  ])),
                ),
              ]),
            ),
        ]),
        ))));
    }
    if (l.avisos.isNotEmpty) {
      final c = p.oscuro ? const Color(0xFFFDE68A) : const Color(0xFF78350F);
      w.add(Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: p.oscuro ? const Color(0x1AF59E0B) : const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.oscuro ? const Color(0x4DF59E0B) : const Color(0xFFFDE68A))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('REVISÁ ESTO', style: ts(12, w: w7, c: p.oscuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309), ls: 0.6)),
          const SizedBox(height: 6),
          for (final a in l.avisos) Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('⚠  ', style: ts(14, c: c)), Expanded(child: Text(a, style: ts(14, c: c)))])),
        ]),
      ));
    }
    final nNuevos = l.contactosNuevos.length + l.lugaresNuevos.length;
    if (nNuevos > 0) {
      final destino = l.contactosNuevos.isNotEmpty && l.lugaresNuevos.isNotEmpty ? 'Contactos y Lugares Frecuentes' : (l.contactosNuevos.isNotEmpty ? 'Contactos' : 'Lugares Frecuentes');
      Widget fila(bool marcado, VoidCallback alt, String titulo, String sub) => Pulsable(
            onTap: alt,
            builder: (c, h) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Casilla(valor: marcado, onChanged: (_) => alt(), color: const Color(0xFF9333EA)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo, style: ts(14, w: w7, c: p.fuerte)),
                    if (sub.isNotEmpty) Text(sub, style: ts(12, c: p.suave)),
                  ]),
                ),
              ]),
            ),
          );
      w.add(Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z50, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((nNuevos == 1 ? 'Nuevo: no está en tu base' : 'Nuevos: no están en tu base').toUpperCase(), style: ts(12, w: w7, c: p.suave, ls: 0.6)),
          Text(l.jornadas.isEmpty ? 'Los marcados se agregan a $destino.' : 'Los marcados se agregan a $destino. Los desmarcados quedan solo escritos en la jornada.', style: ts(12, c: p.suave)),
          for (var i = 0; i < l.contactosNuevos.length; i++)
            fila(_marcadosC.contains(i), () => setState(() => _marcadosC.contains(i) ? _marcadosC.remove(i) : _marcadosC.add(i)), '👤 ${l.contactosNuevos[i]['name']}', [
              'Contacto',
              if ((l.contactosNuevos[i]['place'] ?? '').toString().isNotEmpty) 'dirección: ${l.contactosNuevos[i]['place']}',
              if ((l.contactosNuevos[i]['phone'] ?? '').toString().isNotEmpty) l.contactosNuevos[i]['phone'].toString(),
              if (notaConTexto(l.contactosNuevos[i]['description']?.toString())) 'con nota',
            ].join(' · ')),
          for (var i = 0; i < l.lugaresNuevos.length; i++)
            fila(_marcadosL.contains(i), () => setState(() => _marcadosL.contains(i) ? _marcadosL.remove(i) : _marcadosL.add(i)), '📍 ${'${l.lugaresNuevos[i]['name']} ${l.lugaresNuevos[i]['altura']}'.trim()}', [
              'Lugar frecuente',
              if ((l.lugaresNuevos[i]['profiles'] as List).isNotEmpty) 'entorno: ${(l.lugaresNuevos[i]['profiles'] as List).join(', ')}',
              (l.lugaresNuevos[i]['link'] ?? '').toString().isNotEmpty ? 'con link de mapa' : 'sin link de mapa (lo agregás después)',
              if (notaConTexto(l.lugaresNuevos[i]['description']?.toString())) 'con nota',
            ].join(' · ')),
        ]),
      ));
    }
    return w;
  }
}

// =====================================================================================
//  ENTORNOS
// =====================================================================================

/// (openProfilePrompt / saveProfilePrompt) nuevo entorno o renombrar uno.
Future<void> pedirNombreEntorno(BuildContext context, Registro r, {String? viejo}) async {
  final ctrl = TextEditingController(text: viejo ?? '');
  await abrirVentana<void>(context, builder: (c) {
    final p = Pal.de(c);
    Future<void> guardar() async {
      final err = viejo == null ? r.crearEntorno(ctrl.text) : r.renombrarEntorno(viejo, ctrl.text);
      if (err != null) {
        await dialogo(c, 'Error', err);
        return;
      }
      if (c.mounted) Navigator.of(c).pop();
    }

    return CajaVentana(
      // centrado, con el nombre grande y «Guardar» azul, como el original
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(viejo == null ? 'Nuevo Entorno' : 'Renombrar Entorno', textAlign: TextAlign.center, style: ts(20, w: w7, c: p.fuerte)),
        const SizedBox(height: 8),
        Text('Ingresa el nombre del entorno de trabajo.', textAlign: TextAlign.center, style: ts(14, c: p.suave)),
        const SizedBox(height: 16),
        Campo(controller: ctrl, hint: 'Ej: Nueva Empresa', autofocus: true, alineacion: TextAlign.center, estilo: ts(20, w: w7, c: p.fuerte), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), onSubmitted: (_) => guardar()),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(c).pop())),
          const SizedBox(width: 12),
          Expanded(child: BotonCaja('Guardar', tipo: 'azul', onTap: guardar)),
        ]),
      ]),
    );
  });
}

/// (deleteProfile) si tiene jornadas, pide a qué entorno pasarlas.
Future<void> borrarEntorno(BuildContext context, Registro r, String nombre) async {
  if (r.entornos.length <= 1) {
    await dialogo(context, 'Error', 'Debes tener al menos un entorno activo.');
    return;
  }
  final n = r.jornadasDeEntorno(nombre);
  if (n == 0) {
    if (await confirmar(context, 'Eliminar', '¿Borrar "$nombre"?')) r.borrarEntorno(nombre);
    return;
  }
  if (!context.mounted) return;
  final otros = r.entornos.keys.where((e) => e != nombre).toList();
  var destino = otros.first;
  final ok = await abrirVentana<bool>(context, builder: (c) {
    final p = Pal.de(c);
    return StatefulBuilder(
      builder: (c2, set) => CajaVentana(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 56, height: 56, decoration: BoxDecoration(color: p.oscuro ? const Color(0x4D78350F) : const Color(0xFFFEF3C7), shape: BoxShape.circle), child: Center(child: Icono(Ic.alerta, size: 28, color: const Color(0xFFF59E0B))))),
          const SizedBox(height: 16),
          Text('¡Atención! Entorno en uso', textAlign: TextAlign.center, style: ts(20, w: w7, c: p.fuerte)),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'El entorno '),
              TextSpan(text: nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: ' tiene '),
              TextSpan(text: '$n', style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: ' trabajos registrados.\nPara no perder datos, elegí a qué entorno querés transferirlos antes de borrarlo.'),
            ]),
            textAlign: TextAlign.center,
            style: ts(14, c: p.suave, h: 1.45),
          ),
          const SizedBox(height: 16),
          Desplegable<String>(valor: destino, opciones: [for (final e in otros) (e, e)], onChanged: (v) => set(() => destino = v)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(c2).pop(false))),
            const SizedBox(width: 12),
            Expanded(child: BotonCaja('Transferir y Borrar', tipo: 'rojo', onTap: () => Navigator.of(c2).pop(true))),
          ]),
        ]),
      ),
    );
  });
  if (ok == true) {
    r.borrarEntorno(nombre, destino: destino);
    if (context.mounted) await dialogo(context, 'Éxito', 'Migración completa a "$destino".');
  }
}

/// Elegir el color de un entorno (paleta + código #rrggbb).
Future<String?> elegirColorEntorno(BuildContext context, String actual) {
  const paleta = [
    '#ef4444', '#f97316', '#f59e0b', '#eab308', '#84cc16', '#22c55e', '#10b981', '#14b8a6', '#06b6d4',
    '#0ea5e9', '#3b82f6', '#6366f1', '#8b5cf6', '#a855f7', '#d946ef', '#ec4899', '#f43f5e',
    '#dc2626', '#ea580c', '#d97706', '#ca8a04', '#65a30d', '#16a34a', '#059669', '#0d9488', '#0891b2',
    '#0284c7', '#2563eb', '#4f46e5', '#7c3aed', '#9333ea', '#c026d3', '#db2777', '#e11d48', '#ffffff', '#71717a', '#000000'
  ];
  final ctrl = TextEditingController(text: actual);
  return abrirVentana<String>(context, cerrarAfuera: true, builder: (c) {
    final p = Pal.de(c);
    return CajaVentana(
      ancho: 360,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Color del entorno', style: ts(18, w: w7, c: p.fuerte)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in paleta)
            Pulsable(
              onTap: () => Navigator.of(c).pop(h),
              tooltip: h,
              builder: (_, hv) => AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: colorDe(h), shape: BoxShape.circle, border: Border.all(color: h == actual || hv ? p.fuerte : p.borde, width: h == actual || hv ? 2.5 : 1)),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Campo(controller: ctrl, hint: '#rrggbb')),
          const SizedBox(width: 8),
          BotonCaja('Usar', onTap: () {
            final v = ctrl.text.trim().toLowerCase();
            final h = v.startsWith('#') ? v : '#$v';
            if (esColorHex(h)) Navigator.of(c).pop(h);
          }),
        ]),
      ]),
    );
  });
}

