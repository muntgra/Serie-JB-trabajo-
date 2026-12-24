// =====================================================================================
//  DETALLE DE UN AVISO (dic 2026)
// =====================================================================================
//  Los avisos de «Para revisar» (pantalla general) y el cartel de abajo se ven COMPACTOS: lo
//  mínimo para saber de qué se trata (qué pasó y cuánto). Tocándolos se DESPLIEGAN y muestran
//  esto: qué significa el aviso en palabras simples, todos los datos de la jornada o del
//  presupuesto (fecha completa, horario, entorno, lugares, contacto, forma de pago, cuánto falta,
//  en qué fuente se anotaría…) y qué hace cada botón. Así se entiende sin adivinar, en la PC y en
//  el celular (donde antes el texto quedaba cortado).
//
//  [detalleDeAviso] arma el contenido (sin pantallas: se prueba solo); [DetalleAviso] lo dibuja
//  con los colores que le pasen (la pantalla general y el cartel tienen paletas distintas).
//
//  IR DIRECTO (dic 2026, Javier: «si aún así me pierdo, que haya un botón que me lleve a esa
//  jornada o a ese gasto»): arriba del detalle, botones que llevan a cada cosa que hay que mirar
//  —la jornada (se abre en su formulario de Trabajo), el ingreso o gasto en Gastos (se abre su
//  ventana), el presupuesto (se abre en Presupuestos)—. Los arma [destinosDeAviso]; la navegación
//  es la misma del bloque «Relacionado» (lib/serie/vinculos.dart → marco).
// =====================================================================================

import 'package:flutter/material.dart';

import 'avisos_serie.dart';
import '../trabajo/datos/registro.dart';
import 'vinculos.dart' show Vinculo, TipoVinculo;

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// «viernes 12 de diciembre de 2026»
String fechaLarga(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${_dias[d.weekday - 1]} ${d.day} de ${_meses[d.month - 1]} de ${d.year}';
}

/// «$300.000»
String plataAviso(int n) {
  final t = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${n < 0 ? '-' : ''}\$$t';
}

/// Texto sin etiquetas HTML (las notas de la jornada se guardan con formato).
String _sinHtml(String h) => h
    .replaceAll(RegExp(r'<br\s*/?>|</p>|</li>|</div>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'\n{2,}'), '\n')
    .trim();

/// Lo que muestra un aviso desplegado.
class ContenidoAviso {
  ContenidoAviso({required this.queEs, required this.datos, required this.botones});
  /// Qué significa, en una o dos oraciones.
  final String queEs;
  /// (etiqueta, valor): solo los que tienen algo.
  final List<(String, String)> datos;
  /// (botón, qué hace).
  final List<(String, String)> botones;
}

/// A dónde se puede ir desde un aviso: (texto del botón, la cosa).
List<(String, Vinculo)> destinosDeAviso(Aviso a, AvisosSerie av) {
  final out = <(String, Vinculo)>[];
  if (a.tipo == TipoAviso.trabajo) {
    final x = a.presupuesto;
    if (x != null) out.add(('Ver el presupuesto', Vinculo(TipoVinculo.presupuesto, x.id, '', '')));
    return out;
  }
  final id = '${a.jornada['id'] ?? ''}';
  if (id.isNotEmpty && av.registro.jornadas.containsKey(id)) out.add(('Ver la jornada', Vinculo(TipoVinculo.jornada, id, '', '')));
  // el movimiento de Gastos de esa jornada (el que cambió, o el gasto / ingreso ya anotado)
  final c = a.cambio;
  if (c != null) {
    if (av.gastos.entries.any((e) => e['id'] == c.mov)) out.add((c.ingreso ? 'Ver el ingreso en Gastos' : 'Ver el gasto en Gastos', Vinculo(TipoVinculo.movimiento, c.mov, '', '')));
  } else if (a.tipo == TipoAviso.presupuesto) {
    final m = av.gastos.entries.where((e) => e['jr'] == id).firstOrNull;
    if (m != null) out.add(('Ver el ingreso en Gastos', Vinculo(TipoVinculo.movimiento, '${m['id']}', '', '')));
  }
  return out;
}

ContenidoAviso detalleDeAviso(Aviso a, AvisosSerie av, {bool enEspera = false}) {
  final j = a.jornada;
  String t(Object? x) => '${x ?? ''}'.trim();
  final lugares = <String>[];
  for (final d in [j, ...((j['destinations'] as List?) ?? const []).whereType<Map>()]) {
    final l = [t(d['location']), t(d['altura'])].where((x) => x.isNotEmpty).join(' ');
    if (l.isNotEmpty && !lugares.contains(l)) lugares.add(l);
  }
  final ini = t(j['startTime']), fin = t(j['endTime']);
  final horario = ini.isNotEmpty && fin.isNotEmpty ? '$ini a $fin' : (ini.isNotEmpty ? 'desde las $ini' : (fin.isNotEmpty ? 'hasta las $fin' : ''));
  final notas = _sinHtml(t(j['description']));
  final pago = Registro.textoPago(j) ?? '';

  switch (a.tipo) {
    case TipoAviso.gastos:
      final fuente = av.fuenteDe(a.perfil);
      final anotado = a.cobro - a.falta;
      return ContenidoAviso(
        queEs: enEspera
            ? 'Marcaste que este cobro todavía no te lo pagaron. Cuando anotes el ingreso en Gastos, el aviso se va solo.'
            : anotado > 0
                ? 'En Registro de Trabajo esta jornada tiene un cobro de ${plataAviso(a.cobro)}, pero en Registro de Gastos solo encontré ingresos por ${plataAviso(anotado)}. Falta anotar ${plataAviso(a.falta)}.'
                : 'En Registro de Trabajo hay una jornada terminada con cobro, pero en Registro de Gastos no encontré el ingreso que le corresponde.',
        datos: [
          ('Fecha', fechaLarga(a.fecha)),
          if (horario.isNotEmpty) ('Horario', horario),
          ('Entorno', a.perfil),
          if (lugares.isNotEmpty) (lugares.length == 1 ? 'Lugar' : 'Lugares', lugares.join(' · ')),
          if (a.contacto.isNotEmpty) ('Contacto', a.contacto),
          if (pago.isNotEmpty) ('Forma de pago', pago),
          ('Cobro de la jornada', plataAviso(a.cobro)),
          if (anotado > 0) ('Ya anotado en Gastos', plataAviso(anotado)),
          ('Falta anotar', plataAviso(a.falta)),
          ('Se anotaría en', fuente != null ? 'Gastos → ${av.nombreFuente(fuente)}' : 'Gastos (te pregunto la fuente)'),
          if (notas.isNotEmpty) ('Notas', notas.length > 300 ? '${notas.substring(0, 300)}…' : notas),
        ],
        botones: [
          (enEspera ? 'Ya me pagaron' : 'Anotar en Gastos', 'Agrega en Gastos el ingreso de ${plataAviso(a.falta)}${fuente != null ? ' en «${av.nombreFuente(fuente)}»' : ''}, con la fecha y la hora de fin de la jornada.'),
          if (!enEspera) ('Todavía no me pagaron', 'Lo pasa a «Esperando cobro», abajo de esta lista, hasta que anotes el ingreso.'),
          ('Ya está', 'No vuelve a avisar por esta jornada (por ejemplo, si ya lo anotaste de otra forma).'),
        ],
      );
    case TipoAviso.gasto:
      final cat = av.categoriaGastoDe(a.perfil);
      return ContenidoAviso(
        queEs: 'En Registro de Trabajo esta jornada tiene ${plataAviso(a.falta)} de «Gastos de la jornada» (el almuerzo, materiales, viáticos…), pero en Registro de Gastos no encontré ese gasto. Avisa aunque la jornada todavía no esté cobrada.',
        datos: [
          ('Fecha', fechaLarga(a.fecha)),
          if (horario.isNotEmpty) ('Horario', horario),
          ('Entorno', a.perfil),
          if (lugares.isNotEmpty) (lugares.length == 1 ? 'Lugar' : 'Lugares', lugares.join(' · ')),
          ('Gastos de la jornada', plataAviso(a.falta)),
          ('Cobro de la jornada', a.jornada['noCharge'] == true ? 'No se cobra' : (a.cobro > 0 ? plataAviso(a.cobro) : 'A cobrar')),
          ('Se anotaría en', cat != null ? 'Gastos → ${av.nombreCategoria(cat)}' : 'Gastos (te pregunto la categoría)'),
          if (notas.isNotEmpty) ('Notas', notas.length > 300 ? '${notas.substring(0, 300)}…' : notas),
        ],
        botones: [
          ('Anotar en Gastos', 'Agrega en Gastos el gasto de ${plataAviso(a.falta)}${cat != null ? ' en «${av.nombreCategoria(cat)}»' : ''}, con la fecha de la jornada. Queda vinculado: si después cambiás el monto de un lado, te ofrece cambiar el otro.'),
          ('Ya está', 'No vuelve a avisar por este gasto (por ejemplo, si lo anotaste de otra forma).'),
        ],
      );
    case TipoAviso.cambio:
      final c = a.cambio!;
      final que = c.ingreso ? 'el cobro' : 'el gasto';
      final mov = c.ingreso ? 'ingreso' : 'gasto';
      return ContenidoAviso(
        queEs: c.enGastos
            ? 'Cambiaste en Registro de Gastos el $mov vinculado a esta jornada, y en Registro de Trabajo la jornada sigue con el valor de antes. Si fue una corrección, «Actualizar la jornada» lleva el mismo cambio a Trabajo.'
            : 'Cambiaste en Registro de Trabajo $que de esta jornada, y en Registro de Gastos el $mov vinculado sigue con el valor de antes. Si fue una corrección, «Actualizar en Gastos» lleva el mismo cambio a Gastos.',
        datos: [
          ('Fecha', fechaLarga(a.fecha)),
          ('Entorno', a.perfil),
          if (lugares.isNotEmpty) (lugares.length == 1 ? 'Lugar' : 'Lugares', lugares.join(' · ')),
          (c.ingreso ? 'Cobro en Trabajo' : 'Gastos en Trabajo', plataAviso(c.enTrabajoAhora)),
          (c.ingreso ? 'Ingreso en Gastos' : 'Gasto en Gastos', plataAviso(c.enGastosAhora)),
          (c.enGastos ? 'La jornada quedaría con' : 'Gastos quedaría con', plataAviso(c.propuesto)),
        ],
        botones: [
          (c.enGastos ? 'Actualizar la jornada' : 'Actualizar en Gastos', c.enGastos ? 'Cambia $que de la jornada de ${plataAviso(c.antes)} a ${plataAviso(c.propuesto)}. Se puede deshacer.' : 'Cambia el $mov de Gastos de ${plataAviso(c.antes)} a ${plataAviso(c.propuesto)}. Se puede deshacer.'),
          ('Dejar como está', 'Quedan distintos a propósito (por ejemplo, te pagaron una parte). No vuelve a avisar hasta que cambie algo de nuevo.'),
        ],
      );
    case TipoAviso.presupuesto:
      return ContenidoAviso(
        queEs: 'Esta jornada es de un trabajo propio y está cobrada, pero en Presupuestos no hay ninguno que coincida (misma dirección o mismo cliente, hecho hasta 6 meses antes).',
        datos: [
          ('Fecha', fechaLarga(a.fecha)),
          if (horario.isNotEmpty) ('Horario', horario),
          ('Entorno', a.perfil),
          if (lugares.isNotEmpty) (lugares.length == 1 ? 'Lugar' : 'Lugares', lugares.join(' · ')),
          if (a.contacto.isNotEmpty) ('Cliente', a.contacto),
          ('Cobro', plataAviso(a.cobro)),
          if (pago.isNotEmpty) ('Forma de pago', pago),
          if (notas.isNotEmpty) ('Notas', notas.length > 300 ? '${notas.substring(0, 300)}…' : notas),
        ],
        botones: [
          ('Hacer el presupuesto', 'Crea uno nuevo en Presupuestos con el cliente, la dirección y la fecha ya puestos, y lo abre para que lo completes.'),
          ('No hacía falta', 'No vuelve a avisar por esta jornada.'),
        ],
      );
    case TipoAviso.trabajo:
      final x = a.presupuesto!;
      final estado = switch (x.estado) { 'aceptado' => 'Aceptado', 'terminado' => 'Terminado', final e => e };
      final creado = DateTime.fromMillisecondsSinceEpoch(x.creado);
      return ContenidoAviso(
        queEs: 'Este presupuesto está «$estado», pero en Registro de Trabajo no hay una jornada que coincida (misma calle y altura, o mismo cliente).',
        datos: [
          if (a.titulo.isNotEmpty) ('Trabajo', a.titulo),
          if (t(x.client['name']).isNotEmpty) ('Cliente', t(x.client['name'])),
          if (t(x.client['address']).isNotEmpty) ('Dirección', t(x.client['address'])),
          ('Fecha del trabajo', fechaLarga(a.fecha)),
          ('Total', plataAviso(x.total.round())),
          ('Estado', estado),
          ('Hecho el', fechaLarga('${creado.year}-${creado.month.toString().padLeft(2, '0')}-${creado.day.toString().padLeft(2, '0')}')),
        ],
        botones: [
          ('Anotar en Trabajo', 'Va a Registro de Trabajo y abre «Nueva Jornada» con la fecha, el importe, el cliente y la dirección ya puestos. Revisás el horario y la forma de pago, y la guardás vos.'),
          ('Ya está', 'No vuelve a avisar por este presupuesto.'),
        ],
      );
  }
}

/// Colores del detalle (cada pantalla pasa los suyos).
class ColoresDetalle {
  const ColoresDetalle({required this.fuerte, required this.tenue, required this.borde, required this.fondo, this.acento = const Color(0xFF3B82F6)});
  final Color fuerte, tenue, borde, fondo;
  /// El color de los botones «Ver la jornada»…
  final Color acento;
}

/// El detalle dibujado: qué significa, los datos en dos columnas y qué hace cada botón.
class DetalleAviso extends StatelessWidget {
  const DetalleAviso({super.key, required this.contenido, required this.colores, this.angosto = false, this.irA = const []});
  final ContenidoAviso contenido;
  final ColoresDetalle colores;
  final bool angosto;
  /// «Ver la jornada», «Ver el gasto en Gastos»…: (texto, qué hacer). Ver [destinosDeAviso].
  final List<(String, VoidCallback)> irA;

  @override
  Widget build(BuildContext context) {
    final c = colores;
    TextStyle ts(double s, {FontWeight w = FontWeight.w400, Color? col, double h = 1.4, double? ls}) =>
        TextStyle(fontFamily: 'Inter', fontSize: s, fontWeight: w, color: col, height: h, letterSpacing: ls, decoration: TextDecoration.none);
    Widget fila(String e, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: angosto
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.toUpperCase(), style: ts(10.5, w: FontWeight.w700, col: c.tenue, ls: 0.5)),
                  const SizedBox(height: 1),
                  SelectableText(v, style: ts(13.5, w: FontWeight.w500, col: c.fuerte)),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 160, child: Text(e, style: ts(12.5, w: FontWeight.w600, col: c.tenue))),
                  Expanded(child: SelectableText(v, style: ts(13.5, w: FontWeight.w500, col: c.fuerte))),
                ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: c.fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(contenido.queEs, style: ts(13.5, col: c.fuerte, h: 1.45)),
        if (irA.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (t, f) in irA)
              Material(
                color: c.acento.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: f,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: c.acento.withValues(alpha: 0.45))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.arrow_outward_rounded, size: 16, color: c.acento),
                      const SizedBox(width: 6),
                      Text(t, style: ts(13, w: FontWeight.w700, col: c.acento, h: 1.2)),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 8),
        Container(height: 1, color: c.borde),
        const SizedBox(height: 4),
        for (final d in contenido.datos) fila(d.$1, d.$2),
        const SizedBox(height: 6),
        Container(height: 1, color: c.borde),
        const SizedBox(height: 8),
        Text('QUÉ HACE CADA BOTÓN', style: ts(10.5, w: FontWeight.w700, col: c.tenue, ls: 0.5)),
        const SizedBox(height: 4),
        for (final b in contenido.botones)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${b.$1}: ', style: ts(12.5, w: FontWeight.w700, col: c.fuerte)),
                TextSpan(text: b.$2),
              ]),
              style: ts(12.5, col: c.tenue),
            ),
          ),
      ]),
    );
  }
}
