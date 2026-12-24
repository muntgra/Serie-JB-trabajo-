// =====================================================================================
//  FORMULARIO DE JORNADA (drawer derecho: «Nueva Jornada» / «Editar Jornada»)
// =====================================================================================
//  Igual que el registro original (SECCIONES 3, 4 y 5):
//   · Entorno, fecha, estado y horario total (hora / minutos / AM-PM, también con la ruedita).
//   · Ruta de destinos: lugar (autocompleta con Lugares Frecuentes, primero los del entorno
//     elegido; completa altura y link), altura, link de Google Maps, contactos (etiquetas;
//     autocompleta, primero los del mismo edificio; «Crear nuevo: …»), horario del destino y notas.
//   · HORARIOS QUE SE REPARTEN SOLOS (destTimeSync): un solo destino copia el inicio y el fin
//     totales; con varios, el inicio total va al primero y el fin total al último. Lo que se
//     escribe a mano en un destino nunca se pisa.
//   · Ingresos y gastos con el teclado numérico (en la PC también se puede tipear).
//   · «No se cobra» (si no se marca y no hay monto, la jornada queda «a cobrar»).
//   · Notas globales con la barra de formato completa.
//   · Tres guiones (---) en un campo = «No aplica».
//   · Pie: borrar (solo al editar), «Pegar de la IA» y «Guardar Jornada».
//  Si se cierra con cambios, pregunta (ver InicioState.pedirCerrar).
// =====================================================================================

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/notas.dart';
import '../../serie/vinculos.dart' show BloqueVinculos, clavesVinculoJornada;
import '../datos/registro.dart';
import '../datos/util.dart';
import 'desplazamiento.dart';
import 'editor_nota.dart';
import 'estilo.dart';
import 'iconos.dart';
import 'panel_gestion.dart' show BordePunteado;
import 'ventanas.dart';
import '../../serie/secciones.dart' show esCelular;

// ── Estado de un horario de 12 h ────────────────────────────────────────────────────

class Hora12 {
  Hora12(String t24, {bool esFin = false}) {
    poner(t24, esFin: esFin);
  }
  String h = '', m = '', ampm = 'AM';
  void poner(String t24, {bool esFin = false}) {
    final p = partes12(t24, esFin: esFin);
    h = p.h;
    m = p.m;
    ampm = p.ampm;
  }

  String get t24 => de12a24(h, m, ampm);
}

class _Destino {
  _Destino(Map<String, dynamic> d)
      : lugar = TextEditingController(text: (d['location'] ?? '').toString()),
        altura = TextEditingController(text: (d['altura'] ?? '').toString()),
        mapa = TextEditingController(text: (d['mapLink'] ?? '').toString()),
        contactos = listaContactos((d['contact'] ?? '').toString()),
        tipo = (d['type'] ?? '').toString(),
        inicio = Hora12((d['startTime'] ?? '').toString()),
        fin = Hora12((d['endTime'] ?? '').toString(), esFin: true),
        nota = NotaControlador((d['description'] ?? '').toString());
  final TextEditingController lugar, altura, mapa;
  final contactoEntrada = TextEditingController();
  List<String> contactos;
  String tipo;
  final Hora12 inicio, fin;
  final NotaControlador nota;
  bool autoInicio = false, autoFin = false;
  final key = UniqueKey();

  /// (destContactValue) las etiquetas + lo escrito sin confirmar.
  String valorContactos() {
    final pend = contactoEntrada.text.replaceAll(';', ',').trim();
    return listaContactos([...contactos, if (pend.isNotEmpty) pend].join('; ')).join('; ');
  }

  void dispose() {
    lugar.dispose();
    altura.dispose();
    mapa.dispose();
    contactoEntrada.dispose();
    nota.dispose();
  }
}

class FormularioJornada extends StatefulWidget {
  const FormularioJornada({super.key, required this.version, required this.registro, this.idJornada, this.deIA, this.iaN = 0, this.iaTotal = 0, required this.alCerrar, required this.alGuardar, required this.alBorrar, required this.alPegarIA});
  final int version;
  final Registro registro;
  final String? idJornada;
  final Map<String, dynamic>? deIA;
  final int iaN, iaTotal;
  final VoidCallback alCerrar, alGuardar, alBorrar;
  final void Function(List<Map<String, dynamic>>) alPegarIA;

  @override
  State<FormularioJornada> createState() => FormularioJornadaState();
}

class FormularioJornadaState extends State<FormularioJornada> {
  Registro get r => widget.registro;
  String? _id;
  int? _creada;
  late String _entorno, _fecha, _estado;
  late Hora12 _ini, _fin;
  final _ingreso = TextEditingController(), _gasto = TextEditingController();
  /// Pago «Mixto»: cuánto fue en efectivo (lo demás, por transferencia).
  final _efectivo = TextEditingController();
  bool _noCobra = false;
  late NotaControlador _nota;
  final _destinos = <_Destino>[];
  String _prevIni = '', _prevFin = '';
  String? _base; // foto del formulario al abrir (para saber si hay cambios)
  final _scroll = ControlSuave();
  String? _numpad; // 'income' | 'expense'
  /// Cómo se cobró: 'Efectivo' | 'Transferencia' | 'Mixto' | null (sin anotar).
  String? _pago;
  List<String> _iaAvisos = [];
  String? _iaTexto;

  /// Vínculos con otras secciones (Serie JB): se guardan tal cual con la jornada.
  Map<String, String> _vinculos = {};
  bool _guardando = false;
  int _versionCargada = -1;

  String? get idEditando => _id;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(FormularioJornada oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.version != _versionCargada) _cargar();
  }

  @override
  void dispose() {
    for (final d in _destinos) {
      d.dispose();
    }
    _nota.dispose();
    _ingreso.dispose();
    _efectivo.dispose();
    _gasto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// (openForm) carga una jornada (o una nueva) y, si vino del código de la IA, la completa.
  void _cargar() {
    _versionCargada = widget.version;
    if (_destinos.isNotEmpty) {
      for (final d in _destinos) {
        d.dispose();
      }
      _destinos.clear();
      _nota.dispose();
    }
    _numpad = null;
    _iaAvisos = [];
    _iaTexto = null;
    final j = widget.idJornada != null ? r.jornadas[widget.idJornada] : null;
    // (Serie JB: los vínculos con otras secciones —presupuesto, hecho del Calendario— se conservan
    //  al editar; ver lib/serie/vinculos.dart)
    _vinculos = {for (final k in clavesVinculoJornada) if (j?[k] is String && (j?[k] as String).isNotEmpty) k: j?[k] as String};
    _id = j?['id'] as String?;
    _creada = j == null ? null : numSeguro(j['createdAt']).toInt();
    _entorno = j?['profile']?.toString() ?? ((r.entornoActual != 'Todos' && r.entornos.containsKey(r.entornoActual)) ? r.entornoActual : r.entornos.keys.first);
    _fecha = j?['date']?.toString() ?? fechaISO();
    _estado = j?['status']?.toString() ?? 'Finalizado';
    _ini = Hora12(j?['startTime']?.toString() ?? '');
    _fin = Hora12(j?['endTime']?.toString() ?? '', esFin: true);
    _ingreso.text = j == null ? '' : jsNum(Registro.ingreso(j));
    _gasto.text = j == null ? '' : jsNum(Registro.gasto(j));
    _noCobra = j?['noCharge'] == true;
    _pago = j == null ? null : Registro.medioDePago(j);
    final ef = j == null ? 0 : (Registro.desglosePago(j)?.$1 ?? 0);
    _efectivo.text = ef > 0 ? jsNum(ef) : '';
    _nota = NotaControlador(j?['description']?.toString() ?? '');
    for (final d in (j != null ? Registro.destinosDe(j) : [<String, dynamic>{}])) {
      _agregarDestino(d);
    }
    _prevIni = _ini.t24;
    _prevFin = _fin.t24;
    _base = _serializar();
    if (widget.deIA != null) _llenarConIA(widget.deIA!);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _agregarDestino(Map<String, dynamic> d) {
    final x = _Destino(d);
    x.nota.alCambiar = () {};
    _destinos.add(x);
  }

  /// (iaFillForm) completa el formulario con una jornada del código de la IA (no la guarda).
  void _llenarConIA(Map<String, dynamic> job) {
    _entorno = job['profile'].toString();
    _fecha = job['date'].toString();
    _estado = (job['status'] ?? 'Finalizado').toString();
    _ini.poner(job['startTime'].toString());
    _fin.poner(job['endTime'].toString(), esFin: true);
    _ingreso.text = (job['income'] as num) > 0 ? jsNum(job['income'] as num) : '';
    _gasto.text = (job['expense'] as num) > 0 ? jsNum(job['expense'] as num) : '';
    _noCobra = job['noCharge'] == true;
    _pago = Registro.medioDePago(job);
    final ef = numSeguro(job['pagoEfectivo']);
    _efectivo.text = _pago == 'Mixto' && ef > 0 ? jsNum(ef) : '';
    _nota.dispose();
    _nota = NotaControlador(job['description'].toString());
    for (final d in _destinos) {
      d.dispose();
    }
    _destinos.clear();
    for (final d in (job['destinations'] as List)) {
      _agregarDestino(Map<String, dynamic>.from(d as Map));
    }
    _prevIni = job['startTime'].toString();
    _prevFin = job['endTime'].toString();
    // (Serie JB: una jornada armada con un presupuesto aceptado trae su propio cartel en 'origen';
    // ver jornadaDesdePresupuesto en lib/serie/avisos_serie.dart)
    for (final k in clavesVinculoJornada) {
      if (job[k] is String && (job[k] as String).isNotEmpty) _vinculos[k] = job[k] as String;
    }
    final origen = job['origen'];
    _iaTexto = origen is String && origen.isNotEmpty ? origen : 'Completada con el código de la IA${widget.iaTotal > 1 ? ' · jornada ${widget.iaN} de ${widget.iaTotal}' : ''}. Revisala y apretá «Guardar Jornada».';
    _iaAvisos = [for (final w in (job['warns'] as List? ?? const [])) w.toString()];
  }

  // ── Cambios sin guardar ──

  String _serializar() {
    final parts = <Object?>[_entorno, _fecha, _estado, _noCobra, _ini.t24, _fin.t24, _ingreso.text, _gasto.text, _nota.html, _pago, _efectivo.text];
    for (final d in _destinos) {
      parts.addAll([d.lugar.text, d.altura.text, d.mapa.text, d.valorContactos(), d.tipo, d.inicio.t24, d.fin.t24, d.nota.html]);
    }
    return jsonEncode(parts);
  }

  bool get sucio => _base != null && (_iaTexto != null || _serializar() != _base);

  // ── Horarios: el total se reparte en los destinos (destTimeSync) ──

  void _sincronizar(String motivo) {
    if (_destinos.isEmpty) return;
    final ts = _ini.t24, te = _fin.t24;
    void poner(_Destino d, bool esInicio, String v) {
      if (esInicio) {
        d.inicio.poner(v);
        d.autoInicio = v.isNotEmpty;
      } else {
        d.fin.poner(v, esFin: true);
        d.autoFin = v.isNotEmpty;
      }
    }

    bool atado(_Destino d, bool esInicio, String viejo) {
      final v = esInicio ? d.inicio.t24 : d.fin.t24;
      return v.isEmpty || (esInicio ? d.autoInicio : d.autoFin) || (viejo.isNotEmpty && v == viejo);
    }

    for (var i = 0; i < _destinos.length; i++) {
      final d = _destinos[i];
      if (i != 0 && d.autoInicio) poner(d, true, '');
      if (i != _destinos.length - 1 && (d.autoFin || (motivo == 'add' && i == _destinos.length - 2 && _prevFin.isNotEmpty && d.fin.t24 == _prevFin))) poner(d, false, '');
    }
    if (atado(_destinos.first, true, _prevIni)) poner(_destinos.first, true, ts);
    if (atado(_destinos.last, false, _prevFin)) poner(_destinos.last, false, te);
    _prevIni = ts;
    _prevFin = te;
  }

  // ── Guardar / borrar ──

  /// (saveJob) devuelve true si guardó.
  bool guardar() {
    if (_guardando) return false;
    _guardando = true;
    try {
      final dests = <Map<String, dynamic>>[];
      for (final d in _destinos) {
        dests.add({
          'location': d.lugar.text.isNotEmpty ? d.lugar.text : 'Lugar sin especificar',
          'altura': d.altura.text,
          'mapLink': d.mapa.text,
          'contact': d.valorContactos(),
          'type': d.tipo,
          'startTime': d.inicio.t24,
          'endTime': d.fin.t24,
          'description': limpiarNota(d.nota.html),
        });
      }
      final ahora = DateTime.now().millisecondsSinceEpoch;
      final job = <String, dynamic>{
        'id': _id ?? 'job_$ahora',
        'profile': _entorno,
        'date': _fecha.isNotEmpty ? _fecha : fechaISO(),
        'startTime': _ini.t24,
        'endTime': _fin.t24,
        'destinations': dests,
        'description': limpiarNota(_nota.html),
        'income': parseFloatJs(_ingreso.text),
        'expense': parseFloatJs(_gasto.text),
        'status': _estado.isNotEmpty ? _estado : 'Finalizado',
        'noCharge': _noCobra,
        // cómo se cobró (solo si se anotó y la jornada se cobra)
        if (_pago != null && !_noCobra) 'paymentMethod': _pago,
        // pago mixto: cuánto en efectivo y cuánto por transferencia (el resto del cobro)
        if (_pago == 'Mixto' && !_noCobra) ...(() {
          final total = parseFloatJs(_ingreso.text);
          final ef = parseFloatJs(_efectivo.text).clamp(0, total);
          return <String, dynamic>{'pagoEfectivo': ef, 'pagoTransferencia': total - ef};
        })(),
        'createdAt': (_creada != null && _creada! > 0) ? _creada : ahora,
        'updatedAt': ahora,
        'location': dests.first['location'],
        'altura': dests.first['altura'],
        'mapLink': dests.first['mapLink'],
        'contact': dests.first['contact'],
        'type': dests.first['type'],
        ..._vinculos,
      };
      r.guardarJornada(job);
      _base = null;
      _iaTexto = null;
      widget.alGuardar();
      return true;
    } finally {
      _guardando = false;
    }
  }

  Future<void> _borrar() async {
    final id = _id;
    if (id == null) return;
    if (await confirmar(context, 'Eliminar Jornada', '¿Seguro que querés borrar este registro?')) {
      r.borrarJornada(id);
      _base = null;
      widget.alBorrar();
    }
  }

  Future<void> _pegarIA() async {
    final editando = _id != null;
    if (editando || sucio) {
      final v = await elegir<int>(context, 'Reemplazar el formulario', editando ? 'Estás editando una jornada que ya existe. Lo que traiga el código va a reemplazar lo que tiene (al guardar, se actualiza esa misma jornada).' : 'El formulario ya tiene cosas escritas. Lo que traiga el código las va a reemplazar.', [('Cancelar', 0, false), ('Seguir', 1, true)]);
      if (v != 1) return;
    }
    if (!mounted) return;
    final js = await abrirPegarIA(context, r, entornoFormulario: _entorno);
    if (js != null && js.isNotEmpty) widget.alPegarIA(js);
  }

  // ── Interfaz ──

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final movil = MediaQuery.sizeOf(context).width < 768; // celular: márgenes y textos de celular
    final entornos = [for (final e in r.entornos.keys) (e, e), if (!r.entornos.containsKey(_entorno)) (_entorno, '$_entorno (Borrado)')];
    return ClipRect(
      child: vidrio(
        sigma: 16,
        child: Container(
          color: p.vidrio,
          // con el teclado del celular abierto, el formulario se achica para que el pie (Guardar)
          // quede arriba del teclado
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(children: [
            Container(
              padding: EdgeInsets.fromLTRB(movil ? 16 : 24, 20 + MediaQuery.paddingOf(context).top, 16, movil ? 16 : 20),
              decoration: BoxDecoration(color: p.cabeceraPanel, border: Border(bottom: BorderSide(color: p.borde))),
              child: Row(children: [
                Expanded(child: Text(_id == null ? 'Nueva Jornada' : 'Editar Jornada', style: ts(movil ? 20 : 24, w: w7, c: p.fuerte))),
                BotonIcono(Ic.cruz, onTap: widget.alCerrar, size: 24, padding: 12),
              ]),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (_numpad != null) setState(() => _numpad = null);
                },
                behavior: HitTestBehavior.translucent,
                child: ListView(controller: _scroll, padding: EdgeInsets.all(movil ? 16 : 24), children: [
                  if (_iaTexto != null) ...[_bannerIA(p), const SizedBox(height: 32)],
                  // (Serie JB: lo relacionado en otras secciones —su ingreso en Gastos, su
                  //  presupuesto, su hecho del Calendario—, con botones para ir)
                  if (_id != null) BloqueVinculos(key: ValueKey('vinc-$_id'), de: (v) => v.deJornada(_id), espacioAbajo: 24),
                  // Datos generales
                  Container(
                    padding: EdgeInsets.all(movil ? 16 : 20),
                    decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : const Color(0x80F4F4F5), borderRadius: BorderRadius.circular(24), border: Border.all(color: p.borde)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Etiqueta('Entorno / Pertenencia'),
                      Desplegable<String>(
                        valor: _entorno,
                        opciones: entornos,
                        titulo: 'Entorno / Pertenencia',
                        colores: {for (final e in r.entornos.entries) e.key: colorDe(e.value)},
                        onChanged: (v) => setState(() => _entorno = v),
                      ),
                      const SizedBox(height: 20),
                      // (en el celular la etiqueta corta, así Fecha y Estado quedan a la misma altura)
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Etiqueta(movil ? 'Fecha' : 'Fecha de la Jornada'), _CampoFecha(fecha: _fecha, alCambiar: (v) => setState(() => _fecha = v))])),
                        SizedBox(width: movil ? 12 : 20),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const Etiqueta('Estado'),
                            Desplegable<String>(valor: _estado, titulo: 'Estado', opciones: const [('Finalizado', 'Finalizado'), ('Pendiente', 'Pendiente'), ('En Progreso', 'En Progreso')], onChanged: (v) => setState(() => _estado = v)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 20),
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Etiqueta(movil ? 'Hora inicio' : 'Hora Inicio (Total)'),
                            SelectorHora(hora: _ini, alCambiar: () => setState(() => _sincronizar('total'))),
                          ]),
                        ),
                        SizedBox(width: movil ? 12 : 20),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Etiqueta(movil ? 'Hora fin' : 'Hora Fin (Total)'),
                            SelectorHora(hora: _fin, alCambiar: () => setState(() => _sincronizar('total'))),
                          ]),
                        ),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 32),
                  // Ruta
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 20),
                    child: Row(children: [
                      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: p.oscuro ? const Color(0x661E3A8A) : const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(8)), child: Icono(Ic.mapa, size: 20, color: p.azul)),
                      const SizedBox(width: 8),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('RUTA DE DESTINOS / PARADAS', maxLines: 1, style: ts(16, w: w7, c: p.medio, ls: 0.4)))),
                    ]),
                  ),
                  for (var i = 0; i < _destinos.length; i++) ...[
                    if (i > 0) const SizedBox(height: 24),
                    _BloqueDestino(
                      key: _destinos[i].key,
                      registro: r,
                      d: _destinos[i],
                      numero: i + 1,
                      borrable: _destinos.length > 1,
                      entorno: _entorno,
                      alBorrar: () => setState(() {
                        _destinos.removeAt(i).dispose();
                        _sincronizar('remove');
                      }),
                      alCambiar: () => setState(() {}),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Pulsable(
                    onTap: () => setState(() {
                      _agregarDestino({});
                      _sincronizar('add');
                    }),
                    builder: (c, h) => BordePunteado(
                      color: p.oscuro ? const Color(0x4D3B82F6) : const Color(0xFF93C5FD),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(color: h ? (p.oscuro ? const Color(0x1A3B82F6) : const Color(0xFFEFF6FF)) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icono(Ic.mas, size: 20, color: p.azul),
                          const SizedBox(width: 8),
                          Flexible(child: Text(movil ? 'Añadir otro destino' : 'Añadir otro destino en este horario', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(movil ? 15 : 16, w: w7, c: p.azul))),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Container(height: 1, color: p.borde),
                  const SizedBox(height: 24),
                  // Montos
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: _monto('Ingresos Totales (\$)', 'income', _ingreso, p.verde)),
                    const SizedBox(width: 24),
                    Expanded(child: _monto('Gastos de la Jornada (\$)', 'expense', _gasto, p.rojo400)),
                  ]),
                  const SizedBox(height: 24),
                  const Etiqueta('¿Cómo te pagaron? (opcional)'),
                  SelectorPago(valor: _pago, apagado: _noCobra, alCambiar: (v) => setState(() => _pago = v)),
                  // pago mixto: cuánto en efectivo; lo que falta para el cobro es por transferencia
                  if (_pago == 'Mixto' && !_noCobra) ...[
                    const SizedBox(height: 16),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: _monto('En efectivo (\$)', 'cash', _efectivo, p.verde)),
                      const SizedBox(width: 24),
                      Expanded(child: _transferenciaMixta(p)),
                    ]),
                  ],
                  const SizedBox(height: 24),
                  Pulsable(
                    onTap: () => setState(() => _noCobra = !_noCobra),
                    builder: (c, h) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.z50, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
                      child: Row(children: [
                        Casilla(valor: _noCobra, onChanged: (v) => setState(() => _noCobra = v)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text.rich(TextSpan(children: [
                            TextSpan(text: 'No se cobra ', style: ts(14, w: w6, c: p.medio)),
                            TextSpan(text: '(si lo dejás sin marcar y sin monto, la jornada queda "a cobrar")', style: ts(14, c: p.suave)),
                          ])),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 32),
                  const Etiqueta('Notas Globales de la Jornada'),
                  EditorNota(controlador: _nota, completo: true, altoMin: 60),
                  const SizedBox(height: 8),
                ]),
              ),
            ),
            // Pie
            Container(
              padding: EdgeInsets.fromLTRB(movil ? 16 : 24, movil ? 16 : 24, movil ? 16 : 24, (movil ? 16 : 24) + MediaQuery.paddingOf(context).bottom),
              decoration: BoxDecoration(color: p.cabeceraPanel, border: Border(top: BorderSide(color: p.borde))),
              child: Row(children: [
                if (_id != null) ...[
                  CajaPulsable(
                    onTap: _borrar,
                    tooltip: 'Eliminar registro',
                    color: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEE2E2),
                    hoverColor: p.oscuro ? const Color(0x33EF4444) : const Color(0xFFFECACA),
                    radius: 16,
                    shadow: sombraSm,
                    padding: EdgeInsets.symmetric(horizontal: movil ? 14 : 20, vertical: 15),
                    child: Icono(Ic.tacho, size: 20, color: p.oscuro ? const Color(0xFFEF4444) : const Color(0xFFDC2626)),
                  ),
                  SizedBox(width: movil ? 10 : 16),
                ],
                CajaPulsable(
                  onTap: _pegarIA,
                  tooltip: 'Pegar el código que te dio la IA',
                  color: p.oscuro ? const Color(0x1A8B5CF6) : const Color(0xFFF5F3FF),
                  hoverColor: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE),
                  border: p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE),
                  radius: 16,
                  shadow: sombraSm,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icono(Ic.chispas, size: 20, color: p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9)),
                    const SizedBox(width: 8),
                    // en el celular, «IA» solo (no entra el texto completo junto a los otros botones)
                    Text(movil ? 'IA' : 'Pegar de la IA', style: ts(14, w: w7, c: p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9))),
                  ]),
                ),
                SizedBox(width: movil ? 10 : 16),
                Expanded(
                  child: CajaPulsable(
                    onTap: guardar,
                    color: p.principal,
                    hoverColor: p.oscuro ? Z.z200 : Z.z700,
                    radius: 16,
                    shadow: sombraLg,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Guardar Jornada', maxLines: 1, style: ts(16, w: w7, c: p.sobrePrincipal)))),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bannerIA(Pal p) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.oscuro ? const Color(0x1A8B5CF6) : const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.oscuro ? const Color(0x4D8B5CF6) : const Color(0xFFDDD6FE))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: p.oscuro ? const Color(0x338B5CF6) : const Color(0xFFEDE9FE), borderRadius: BorderRadius.circular(8)), child: Icono(Ic.chispas, size: 20, color: p.oscuro ? const Color(0xFFC4B5FD) : const Color(0xFF7C3AED))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_iaTexto!, style: ts(14, w: w7, c: p.oscuro ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6))),
              for (final w in _iaAvisos)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('⚠ ', style: ts(14, c: p.oscuro ? const Color(0xFFFDE68A) : const Color(0xFF92400E))),
                    Expanded(child: Text(w, style: ts(14, c: p.oscuro ? const Color(0xFFFDE68A) : const Color(0xFF92400E)))),
                  ]),
                ),
            ]),
          ),
        ]),
      );

  // ── Ingresos / gastos con teclado numérico ──

  // MONTOS (dic 2026, Javier: «mientras escribo el monto no aparecen los puntos y no sé si puse
  // 10.000 o 100.000»; «en el celular la ventanita del teclado se me va»):
  //  · el monto se ve SIEMPRE con los puntos de miles mientras se escribe («100.000», «1.500,5»);
  //    lo guardado sigue siendo el número tal cual (no cambia el JSON ni el respaldo);
  //  · en el celular, tocar el monto abre una hoja ABAJO de la pantalla con el número grande y el
  //    teclado (siempre entera a la vista); en la PC sigue el tecladito al lado del campo.
  /// Pago mixto: lo que queda por transferencia (cobro − efectivo), calculado solo.
  Widget _transferenciaMixta(Pal p) {
    final total = parseFloatJs(_ingreso.text), ef = parseFloatJs(_efectivo.text);
    final tr = total - ef;
    final mal = ef > total;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Etiqueta('Por transferencia (\$)'),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.03) : Z.z50, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
        child: Row(children: [
          Text('\$', style: ts(18, w: w7, c: Z.z400)),
          const SizedBox(width: 10),
          Expanded(child: Text(mal ? '—' : montoConPuntos(jsNum(tr < 0 ? 0 : tr)), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, w: w7, c: p.suave))),
        ]),
      ),
      const SizedBox(height: 6),
      Text(mal ? 'El efectivo es más que el cobro: revisalo.' : 'Se calcula solo: cobro menos efectivo.', style: ts(12, c: mal ? p.rojo400 : p.suave)),
    ]);
  }

  Widget _monto(String etiqueta, String cual, TextEditingController c, Color color) {
    final p = Pal.de(context);
    final abierto = _numpad == cual;
    final caja = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(color: abierto ? p.campoFoco : p.campo, borderRadius: BorderRadius.circular(12), border: Border.all(color: abierto ? Z.z400 : p.campoBorde)),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Text('\$', style: ts(18, w: w7, c: Z.z400)),
        const SizedBox(width: 10),
        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(c.text.isEmpty ? '0' : montoConPuntos(c.text), maxLines: 1, style: ts(16, w: w7, c: c.text.isEmpty ? (p.oscuro ? Z.z400 : Z.z500) : color)))),
      ]),
    );
    if (esCelular) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Etiqueta(etiqueta),
        Pulsable(
          onTap: () async {
            setState(() => _numpad = cual);
            await _hojaMonto(context, etiqueta, c, color);
            if (mounted) setState(() => _numpad = null);
          },
          builder: (_, h) => caja,
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Etiqueta(etiqueta),
      _TecladoNumerico(
        abierto: abierto,
        controlador: c,
        alAbrir: () => setState(() => _numpad = abierto ? null : cual),
        alCerrar: () => setState(() => _numpad = null),
        alCambiar: () => setState(() {}),
        child: caja,
      ),
    ]);
  }
}

/// «100000» → «100.000»; «1500.5» → «1.500,5»; «1500.» → «1.500,» (como se ve mientras se escribe).
String montoConPuntos(String crudo) {
  final i = crudo.indexOf('.');
  final entero = i < 0 ? crudo : crudo.substring(0, i);
  final conPuntos = entero.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return i < 0 ? conPuntos : '$conPuntos,${crudo.substring(i + 1)}';
}

/// Celular: el teclado del monto en una hoja abajo, con el número grande (con sus puntos).
Future<void> _hojaMonto(BuildContext context, String etiqueta, TextEditingController c, Color color) {
  final p = Pal.de(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.oscuro ? Z.z900 : Z.blanco,
    showDragHandle: true,
    builder: (hc) => StatefulBuilder(builder: (hc, set) {
      void tipear(String v) => set(() {
            var cur = c.text;
            if (cur == '0' && v != '0' && v != '00' && v != '000') cur = '';
            if (cur.replaceAll('.', '').length + v.length > 12) return;
            c.text = cur + v;
          });
      Widget tecla(String t, {VoidCallback? onTap, Color? fondo, Color? colorTexto, Widget? hijo}) => Expanded(
            child: Pulsable(
              onTap: onTap ?? () => tipear(t),
              builder: (_, h) => Container(
                height: 54,
                decoration: BoxDecoration(color: fondo ?? (p.oscuro ? Z.b(0.06) : Z.z100), borderRadius: BorderRadius.circular(14)),
                child: Center(child: hijo ?? Text(t, style: ts(20, w: w7, c: colorTexto ?? p.fuerte))),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(etiqueta, style: ts(13, w: w7, c: p.suave)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('\$ ${c.text.isEmpty ? '0' : montoConPuntos(c.text)}', style: ts(34, w: w8, c: c.text.isEmpty ? Z.z400 : color)),
            ),
            const SizedBox(height: 14),
            for (final fila in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['0', '00', '000'],
            ])
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 8), tecla(fila[i])]])),
            Row(children: [
              tecla('C', onTap: () => set(() => c.text = ''), fondo: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEE2E2), colorTexto: p.oscuro ? const Color(0xFFEF4444) : const Color(0xFFDC2626)),
              const SizedBox(width: 8),
              tecla('⌫', onTap: () => set(() => c.text = c.text.isEmpty ? '' : c.text.substring(0, c.text.length - 1)), fondo: p.oscuro ? Z.b(0.10) : Z.z200, hijo: Icono(Ic.borrarTecla, size: 22, color: p.fuerte)),
              const SizedBox(width: 8),
              tecla('Listo', onTap: () => Navigator.of(hc).pop(), fondo: p.oscuro ? const Color(0x3310B981) : const Color(0xFFD1FAE5), colorTexto: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF047857)),
            ]),
          ]),
        ),
      );
    }),
  );
}

// ── Teclado numérico ───────────────────────────────────────────────────────────────

class _TecladoNumerico extends StatefulWidget {
  const _TecladoNumerico({required this.abierto, required this.controlador, required this.alAbrir, required this.alCerrar, required this.alCambiar, required this.child});
  final bool abierto;
  final TextEditingController controlador;
  final VoidCallback alAbrir, alCerrar, alCambiar;
  final Widget child;
  @override
  State<_TecladoNumerico> createState() => _TecladoNumericoState();
}

class _TecladoNumericoState extends State<_TecladoNumerico> {
  final _link = LayerLink();
  final _ov = OverlayPortalController();
  final _foco = FocusNode();

  @override
  void didUpdateWidget(_TecladoNumerico oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (widget.abierto && !_ov.isShowing) {
      _ov.show();
      _foco.requestFocus();
    } else if (!widget.abierto && _ov.isShowing) {
      _ov.hide();
    }
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  // (numpadType / numpadBackspace / numpadClear)
  void _tipear(String v) {
    var cur = widget.controlador.text;
    if (cur == '0' && v != '0' && v != '00' && v != '000') cur = '';
    widget.controlador.text = cur + v;
    widget.alCambiar();
  }

  void _borrar() {
    final t = widget.controlador.text;
    widget.controlador.text = t.isEmpty ? '' : t.substring(0, t.length - 1);
    widget.alCambiar();
  }

  void _limpiar() {
    widget.controlador.text = '';
    widget.alCambiar();
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final ch = e.character ?? '';
    if (RegExp(r'^[0-9]$').hasMatch(ch)) {
      _tipear(ch);
    } else if ((ch == '.' || ch == ',') && !widget.controlador.text.contains('.')) {
      widget.controlador.text = '${widget.controlador.text.isEmpty ? '0' : widget.controlador.text}.';
      widget.alCambiar();
    } else if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _borrar();
    } else if (e.logicalKey == LogicalKeyboardKey.delete) {
      _limpiar();
    } else if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.escape || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      widget.alCerrar();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget tecla(String t, {VoidCallback? onTap, Color? fondo, Color? hover, Color? color, Widget? hijo}) => Pulsable(
          onTap: onTap ?? () => _tipear(t),
          builder: (c, h) => AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            height: 44,
            decoration: BoxDecoration(color: h ? (hover ?? (p.oscuro ? Z.b(0.10) : Z.z200)) : (fondo ?? (p.oscuro ? Z.b(0.05) : Z.z100)), borderRadius: BorderRadius.circular(12), boxShadow: sombraSm),
            child: Center(child: hijo ?? Text(t, style: ts(16, w: w7, c: color ?? p.fuerte))),
          ),
        );
    return Focus(
      focusNode: _foco,
      onKeyEvent: _tecla,
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _ov,
          overlayChildBuilder: (ctx) => CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(0, 8),
            child: Align(
              alignment: Alignment.topLeft,
              child: TapRegion(
                onTapOutside: (_) => widget.alCerrar(),
                child: Container(
                  width: 206,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.oscuro ? Z.z900 : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde), boxShadow: sombra2xl),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final fila in const [
                      ['1', '2', '3'],
                      ['4', '5', '6'],
                      ['7', '8', '9'],
                      ['0', '00', '000']
                    ])
                      Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: tecla(fila[i]))]])),
                    Row(children: [
                      Expanded(child: tecla('C', onTap: _limpiar, fondo: p.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEE2E2), hover: p.oscuro ? const Color(0x33EF4444) : const Color(0xFFFECACA), color: p.oscuro ? const Color(0xFFEF4444) : const Color(0xFFDC2626))),
                      const SizedBox(width: 6),
                      Expanded(child: tecla('⌫', onTap: _borrar, fondo: p.oscuro ? Z.b(0.10) : Z.z200, hover: p.oscuro ? Z.b(0.15) : Z.z300, hijo: Icono(Ic.borrarTecla, size: 20, color: p.fuerte))),
                      const SizedBox(width: 6),
                      Expanded(child: tecla('OK', onTap: widget.alCerrar, fondo: p.oscuro ? const Color(0x3310B981) : const Color(0xFFD1FAE5), hover: p.oscuro ? const Color(0x4D10B981) : const Color(0xFFA7F3D0), color: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF047857))),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
          child: TapRegion(
            onTapInside: (_) => widget.alAbrir(),
            child: MouseRegion(cursor: SystemMouseCursors.text, child: widget.child),
          ),
        ),
      ),
    );
  }
}

// ── Fecha ────────────────────────────────────────────────────────────────────────

class _CampoFecha extends StatelessWidget {
  const _CampoFecha({required this.fecha, required this.alCambiar});
  final String fecha;
  final ValueChanged<String> alCambiar;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final d = fechaDe(fecha);
    final txt = d == null ? 'dd/mm/aaaa' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return Pulsable(
      onTap: () async {
        final sel = await showDatePicker(
          context: context,
          initialDate: d ?? DateTime.now(),
          firstDate: DateTime(1990),
          lastDate: DateTime(2200),
          locale: const Locale('es', 'AR'),
          helpText: 'Fecha de la jornada',
          cancelText: 'Cancelar',
          confirmText: 'Aceptar',
        );
        if (sel != null) alCambiar(fechaISO(sel));
      },
      builder: (c, h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(color: p.campo, borderRadius: BorderRadius.circular(12), border: Border.all(color: h ? Z.z400 : p.campoBorde)),
        child: Row(children: [
          // (una sola línea siempre: en un celular angosto se achica un poco en vez de cortarse)
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(txt, maxLines: 1, style: ts(15.2, c: p.oscuro ? Z.blanco : const Color(0xFF171717))))),
          const SizedBox(width: 6),
          Icon(Icons.calendar_today_outlined, size: 16, color: p.oscuro ? Z.z300 : Z.z700),
        ]),
      ),
    );
  }
}

// ── Selector de hora (hora / minutos / AM-PM) ─────────────────────────────────────

class SelectorHora extends StatelessWidget {
  const SelectorHora({super.key, required this.hora, required this.alCambiar, this.alTocarAMano});
  final Hora12 hora;
  final VoidCallback alCambiar;
  /// Se llama cuando el usuario cambia este horario a mano (deja de estar atado al total).
  final VoidCallback? alTocarAMano;

  static final _horas = ['', for (var i = 1; i <= 12; i++) i.toString().padLeft(2, '0')];
  static final _minutos = ['', for (var i = 0; i < 60; i++) i.toString().padLeft(2, '0')];

  void _set(String cual, String v) {
    if (cual == 'h') {
      hora.h = v;
      if (v.isNotEmpty && hora.m.isEmpty) hora.m = '00';
      if (v.isEmpty) hora.m = '';
    } else if (cual == 'm') {
      hora.m = v;
    } else {
      hora.ampm = v;
    }
    alTocarAMano?.call();
    alCambiar();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget sel(String cual, String valor, List<String> ops, {bool pastilla = false}) {
      final txt = valor.isEmpty ? '--' : valor;
      return Expanded(
        child: Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              final i = ops.indexOf(valor);
              final n = (i + (e.scrollDelta.dy < 0 ? -1 : 1)).clamp(0, ops.length - 1);
              if (n != i) _set(cual, ops[n]);
            }
          },
          child: Builder(
            builder: (bc) => Pulsable(
              onTap: () async {
                final box = bc.findRenderObject() as RenderBox;
                final o = box.localToGlobal(Offset.zero);
                final v = await showMenu<String>(
                  context: bc,
                  position: RelativeRect.fromLTRB(o.dx, o.dy + box.size.height, o.dx + box.size.width, 0),
                  constraints: const BoxConstraints(maxHeight: 320, minWidth: 72),
                  color: p.oscuro ? Z.z900 : Z.blanco,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.borde)),
                  items: [for (final op in ops) PopupMenuItem(value: op, height: 34, child: Center(child: Text(op.isEmpty ? '--' : op, style: ts(14, w: op == valor ? w8 : w6, c: p.fuerte))))],
                );
                if (v != null) _set(cual, v);
              },
              builder: (c, h) => Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: pastilla ? BoxDecoration(color: h ? (p.oscuro ? Z.b(0.15) : Z.z300) : (p.oscuro ? Z.b(0.10) : Z.z200), borderRadius: BorderRadius.circular(8)) : null,
                child: Center(child: Text(txt, style: ts(pastilla ? 12 : 14, w: w7, c: p.fuerte))),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: p.campo, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.campoBorde)),
      child: Row(children: [
        sel('h', hora.h, _horas),
        Text(':', style: ts(14, w: w7, c: Z.z400)),
        sel('m', hora.m, _minutos),
        const SizedBox(width: 4),
        sel('ampm', hora.ampm, const ['AM', 'PM'], pastilla: true),
      ]),
    );
  }
}

// ── Bloque de un destino ───────────────────────────────────────────────────────────

class _BloqueDestino extends StatefulWidget {
  const _BloqueDestino({super.key, required this.registro, required this.d, required this.numero, required this.borrable, required this.entorno, required this.alBorrar, required this.alCambiar});
  final Registro registro;
  final _Destino d;
  final int numero;
  final bool borrable;
  final String entorno;
  final VoidCallback alBorrar, alCambiar;
  @override
  State<_BloqueDestino> createState() => _BloqueDestinoState();
}

class _BloqueDestinoState extends State<_BloqueDestino> {
  _Destino get d => widget.d;
  Registro get r => widget.registro;

  /// (setupAutoReplaceForNode) tres guiones = «No aplica».
  void _guiones(TextEditingController c) {
    if (c.text.contains('---')) {
      c.text = c.text.contains('NO APLICADO') ? c.text.replaceAll('---', '') : 'No aplica';
      c.selection = TextSelection.collapsed(offset: c.text.length);
    }
  }

  /// (addDestContact)
  void _agregarContacto(String nombre) {
    final n = nombre.replaceAll(';', ',').trim();
    if (n.isNotEmpty) {
      var l = [...d.contactos];
      if (esNA(n)) {
        l = ['No aplica'];
      } else {
        l = l.where((x) => !esNA(x)).toList()..add(n);
      }
      d.contactos = listaContactos(l.join('; '));
    }
    d.contactoEntrada.clear();
    setState(() {});
    widget.alCambiar();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final lugarNA = esNA(d.lugar.text);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.oscuro ? Z.z900 : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde), boxShadow: sombraSm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.only(bottom: 8),
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            Expanded(child: Text('DESTINO / PARADA ${widget.numero}', style: ts(12, w: w7, c: p.suave, ls: 1.2))),
            if (widget.borrable) BotonIcono(Ic.tacho, size: 16, padding: 4, radius: 6, color: const Color(0xFFF87171), hoverColor: const Color(0xFFDC2626), fondoHover: Colors.transparent, tooltip: 'Eliminar destino', onTap: widget.alBorrar),
          ]),
        ),
        // la calle (con la lista de Lugares Frecuentes) y la ALTURA en su propio campo
        calleYAltura(
          context,
          etiquetaCalle: 'Lugar / Dirección (calle)',
          _Autocompletar(
              controlador: d.lugar,
              hint: 'Ej: Maipú',
              alLimpiar: () {
                d.altura.clear();
                d.mapa.clear();
              },
              cursiva: lugarNA,
              colorTexto: lugarNA ? Z.z400 : null,
              alEscribir: (v) {
                _guiones(d.lugar);
                setState(() {});
                widget.alCambiar();
              },
              opciones: (q) {
                if (q.contains('---') || esNA(q)) return const [];
                var m = r.lugares.where((l) => q.trim().isEmpty || nombreLugar(l).toLowerCase().contains(q.trim().toLowerCase())).toList();
                // (sortLocsForProfile) primero los lugares del entorno de la jornada
                bool del(Map l) => ((l['profiles'] as List?) ?? const []).contains(widget.entorno);
                final idx = {for (var i = 0; i < m.length; i++) m[i]: i};
                m.sort((a, b) {
                  final c = (del(b) ? 1 : 0) - (del(a) ? 1 : 0);
                  return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
                });
                return [
                  for (final l in m)
                    _Opcion(
                      fila: (ctx) => _filaLugar(ctx, l),
                      alElegir: () {
                        d.lugar.text = nombreLugar(l);
                        d.altura.text = (l['altura'] ?? '').toString();
                        d.mapa.text = (l['link'] ?? '').toString();
                        setState(() {});
                        widget.alCambiar();
                      },
                    )
                ];
              },
            ),
          Campo(controller: d.altura, hint: 'Ej: 1517', alineacion: TextAlign.center, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11), onChanged: (_) {
            setState(() {});
            widget.alCambiar();
          }),
        ),
        const SizedBox(height: 20),
        const Etiqueta('Link de Google Maps'),
        Campo(controller: d.mapa, hint: 'Pega el enlace aquí...', onChanged: (_) => widget.alCambiar()),
        const SizedBox(height: 20),
        const Etiqueta('Contactos relacionados'),
        // los contactos de ESTE lugar que todavía no están en la parada: se suman con un toque
        Builder(builder: (_) {
          final ya = d.contactos.map(normalizar).toSet();
          final aca = esNA(d.lugar.text) || d.lugar.text.trim().isEmpty ? const <Map<String, dynamic>>[] : r.contactosEn(d.lugar.text, d.altura.text).where((c) => !ya.contains(normalizar(c['name']))).toList();
          if (aca.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('En este lugar:', style: ts(12, w: w6, c: p.tenue)),
              for (final c in aca)
                Pulsable(
                  onTap: () => _agregarContacto(c['name'].toString()),
                  tooltip: [if ((c['phone'] ?? '').toString().isNotEmpty) c['phone'].toString(), 'Tocá para sumarlo a esta parada'].join(' · '),
                  builder: (_, h) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: h ? (p.oscuro ? const Color(0x4D581C87) : const Color(0xFFF3E8FF)) : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.oscuro ? const Color(0x99581C87) : const Color(0xFFD8B4FE)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icono(Ic.mas, size: 12, color: p.purpura),
                      const SizedBox(width: 4),
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(c['name'].toString(), overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: p.purpura))),
                    ]),
                  ),
                ),
            ]),
          );
        }),
        if (d.contactos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < d.contactos.length; i++) _chipContacto(p, d.contactos[i], () {
                d.contactos = [...d.contactos]..removeAt(i);
                setState(() {});
                widget.alCambiar();
              }),
            ]),
          ),
        _Autocompletar(
          controlador: d.contactoEntrada,
          hint: 'Agregar contacto (encargado, administración...)',
          alEscribir: (v) {
            if (v.contains('---')) {
              d.contactoEntrada.clear();
              _agregarContacto('No aplica');
            }
            setState(() {});
          },
          alEnter: (v) {
            if (v.trim().isNotEmpty) _agregarContacto(v);
          },
          alSalir: (v) {
            if (v.trim().isNotEmpty) _agregarContacto(v);
          },
          opciones: (q) {
            if (q.contains('---') || esNA(q)) return const [];
            final ya = d.contactos.map((n) => n.toLowerCase()).toList();
            var m = r.contactos.where((c) => !ya.contains(c['name'].toString().toLowerCase())).toList();
            final qt = q.trim().toLowerCase();
            if (qt.isNotEmpty) m = m.where((c) => coincideBusqueda(q, [c['name']?.toString(), c['phone']?.toString(), ...r.direccionesContacto(c).map(textoDireccion), textoDeNota(c['description']?.toString())])).toList();
            // primero los que están en la dirección de esta parada
            bool deAca(Map c) => d.lugar.text.trim().isNotEmpty && r.direccionesContacto(c).any((x) => mismaDireccion(x['street'], x['altura'], d.lugar.text, d.altura.text));
            final idx = {for (var i = 0; i < m.length; i++) m[i]: i};
            m.sort((a, b) {
              final c = (deAca(b) ? 1 : 0) - (deAca(a) ? 1 : 0);
              return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
            });
            final ops = <_Opcion>[for (final c in m) _Opcion(fila: (ctx) => _filaContacto(ctx, c, deAca(c)), alElegir: () => _agregarContacto(c['name'].toString()))];
            final exacto = r.contactos.any((c) => c['name'].toString().toLowerCase() == qt);
            if (qt.isNotEmpty && !exacto) {
              final nombre = q.trim();
              ops.add(_Opcion(
                fila: (ctx) => _filaCrear(ctx, nombre),
                alElegir: () {
                  // (queda con la dirección de esta parada, si tiene)
                  r.crearContactoRapido(nombre, calle: d.lugar.text, altura: d.altura.text);
                  _agregarContacto(nombre);
                },
              ));
            }
            return ops;
          },
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.bordeLinea))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Etiqueta(MediaQuery.sizeOf(context).width < 768 ? 'Inicio' : 'Inicio (Destino)'),
                SelectorHora(hora: d.inicio, alCambiar: () => setState(() => widget.alCambiar()), alTocarAMano: () => d.autoInicio = false),
              ]),
            ),
            SizedBox(width: MediaQuery.sizeOf(context).width < 768 ? 12 : 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Etiqueta(MediaQuery.sizeOf(context).width < 768 ? 'Fin' : 'Fin (Destino)'),
                SelectorHora(hora: d.fin, alCambiar: () => setState(() => widget.alCambiar()), alTocarAMano: () => d.autoFin = false),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        const Etiqueta('Notas del Destino'),
        EditorNota(controlador: d.nota, altoMin: 60),
      ]),
    );
  }

  Widget _chipContacto(Pal p, String n, VoidCallback quitar) {
    if (esNA(n)) {
      return Container(
        padding: const EdgeInsets.only(left: 8, right: 2),
        decoration: BoxDecoration(color: const Color(0x1F71717A), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x4071717A))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('No aplica', style: ts(11, w: w6, c: p.oscuro ? Z.z400 : Z.z600)),
          BotonIcono(Ic.cruz, size: 12, padding: 4, radius: 999, onTap: quitar, hoverColor: const Color(0xFFEF4444), fondoHover: Colors.transparent),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 2, top: 2, bottom: 2),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0x33581C87) : const Color(0xFFFAF5FF), borderRadius: BorderRadius.circular(8), border: Border.all(color: p.oscuro ? const Color(0x80581C87) : const Color(0xFFE9D5FF))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: Text(n, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE)))),
        BotonIcono(Ic.cruz, size: 12, padding: 5, radius: 6, color: p.oscuro ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE), fondoHover: p.oscuro ? const Color(0x99581C87) : const Color(0xFFE9D5FF), tooltip: 'Quitar contacto', onTap: quitar),
      ]),
    );
  }

  Widget _filaLugar(BuildContext c, Map l) {
    final p = Pal.de(c);
    final ps = ((l['profiles'] as List?) ?? const []).map((e) => e.toString()).where(r.entornos.containsKey).toList();
    return Row(children: [
      for (final e in ps) Padding(padding: const EdgeInsets.only(right: 4), child: Container(width: 10, height: 10, decoration: BoxDecoration(color: colorDe(r.entornos[e]), shape: BoxShape.circle))),
      if (ps.isNotEmpty) const SizedBox(width: 4),
      Expanded(child: Text(nombreLugar(l), overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte))),
      // cuántos contactos tiene este lugar (al elegirlo aparecen para sumarlos)
      Builder(builder: (_) {
        final n = r.contactosEn(nombreLugar(l), (l['altura'] ?? '').toString()).length;
        if (n == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icono(Ic.persona, size: 13, color: p.purpura), const SizedBox(width: 2), Text('$n', style: ts(11.5, w: w7, c: p.purpura))]),
        );
      }),
      const SizedBox(width: 8),
      RecuadroAltura((l['altura'] ?? '').toString()),
    ]);
  }

  /// Un contacto en la lista: nombre y teléfono; debajo sus direcciones (calle y, aparte, la
  /// altura; la de esta parada resaltada) y el comienzo de su nota.
  Widget _filaContacto(BuildContext c, Map ct, bool deAca) {
    final p = Pal.de(c);
    final tel = (ct['phone'] ?? '').toString();
    final dirs = r.direccionesContacto(ct);
    final nota = notaATextoPlano(ct['description']?.toString()).replaceAll('\n', ' ').trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icono(Ic.persona, size: 16, color: deAca ? p.purpura : p.tenue),
        const SizedBox(width: 8),
        Expanded(child: Text(ct['name'].toString(), overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte))),
        if (deAca) ...[
          Text('de este lugar', style: ts(10.5, w: w7, c: p.purpura)),
          const SizedBox(width: 8),
        ],
        if (tel.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: p.oscuro ? const Color(0x4D064E3B) : const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6), border: Border.all(color: p.oscuro ? const Color(0x80064E3B) : const Color(0xFFA7F3D0))),
            child: Text(tel, style: ts(10.5, w: w7, c: p.oscuro ? const Color(0xFF34D399) : const Color(0xFF059669))),
          ),
      ]),
      if (dirs.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 24),
          child: Wrap(spacing: 6, runSpacing: 4, children: [
            for (final x in dirs.take(3)) ChipDireccion(x, destacada: deAca && mismaDireccion(x['street'], x['altura'], d.lugar.text, d.altura.text)),
            if (dirs.length > 3) Text('+${dirs.length - 3}', style: ts(11.5, w: w7, c: p.tenue)),
          ]),
        ),
      if (nota.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 24),
          child: Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: p.tenue, st: FontStyle.italic)),
        ),
    ]);
  }

  Widget _filaCrear(BuildContext c, String nombre) {
    final p = Pal.de(c);
    return Row(children: [
      Icono(Ic.mas, size: 16, color: p.purpura),
      const SizedBox(width: 8),
      Expanded(child: Text('Crear nuevo: "$nombre"', overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.purpura))),
    ]);
  }
}

// ── Autocompletar (lista desplegable debajo de un campo) ───────────────────────────

class _Opcion {
  const _Opcion({required this.fila, required this.alElegir});
  final Widget Function(BuildContext) fila;
  final VoidCallback alElegir;
}

class _Autocompletar extends StatefulWidget {
  const _Autocompletar({required this.controlador, required this.opciones, this.hint, this.alEscribir, this.alEnter, this.alSalir, this.alLimpiar, this.cursiva = false, this.colorTexto});
  final TextEditingController controlador;
  final List<_Opcion> Function(String q) opciones;
  final String? hint;
  final ValueChanged<String>? alEscribir, alEnter, alSalir;
  /// Se llama al tocar la X (el lugar borra también altura y link).
  final VoidCallback? alLimpiar;
  final bool cursiva;
  final Color? colorTexto;
  @override
  State<_Autocompletar> createState() => _AutocompletarState();
}

class _AutocompletarState extends State<_Autocompletar> {
  final _link = LayerLink();
  final _ov = OverlayPortalController();
  final _foco = FocusNode();
  double _ancho = 300;
  bool _eligiendo = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      if (_foco.hasFocus) {
        _ov.show();
      } else {
        _ov.hide();
        if (!_eligiendo) widget.alSalir?.call(widget.controlador.text);
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return LayoutBuilder(builder: (c, cons) {
      _ancho = cons.maxWidth;
      return CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _ov,
          overlayChildBuilder: (ctx) {
            final ops = widget.opciones(widget.controlador.text);
            if (ops.isEmpty) return const SizedBox.shrink();
            return CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.bottomLeft,
              offset: const Offset(0, 4),
              child: Align(
                alignment: Alignment.topLeft,
                child: TextFieldTapRegion(
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: _ancho,
                      constraints: const BoxConstraints(maxHeight: 240),
                      decoration: BoxDecoration(color: p.oscuro ? Z.z900 : Z.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde), boxShadow: sombra2xl),
                      clipBehavior: Clip.antiAlias,
                      child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [
                        for (final o in ops)
                          Pulsable(
                            onTap: () {
                              _eligiendo = true;
                              o.alElegir();
                              _eligiendo = false;
                              _foco.unfocus();
                            },
                            builder: (bc, h) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(color: h ? (p.oscuro ? Z.z700 : Z.z100) : Colors.transparent, border: Border(bottom: BorderSide(color: p.bordeLinea))),
                              child: o.fila(bc),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          },
          child: Campo(
            controller: widget.controlador,
            focusNode: _foco,
            hint: widget.hint,
            cursiva: widget.cursiva,
            colorTexto: widget.colorTexto,
            onChanged: (v) {
              widget.alEscribir?.call(v);
              setState(() {});
              if (_foco.hasFocus && !_ov.isShowing) _ov.show();
            },
            onSubmitted: (v) {
              widget.alEnter?.call(v);
              _foco.requestFocus();
            },
            sufijo: widget.controlador.text.isNotEmpty
                ? BotonIcono(Ic.cruz, size: 16, padding: 8, radius: 8, fondoHover: Colors.transparent, hoverColor: const Color(0xFFEF4444), color: Z.z400, onTap: () {
                    widget.controlador.clear();
                    widget.alLimpiar?.call();
                    widget.alEscribir?.call('');
                    setState(() {});
                    _foco.requestFocus();
                  })
                : null,
          ),
        ),
      );
    });
  }
}
