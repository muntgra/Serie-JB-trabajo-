// =====================================================================================
//  CATEGORÍAS Y FUENTES — selector inteligente (openPicker) y administrador (openCats) del HTML
// =====================================================================================
//  · abrirSelector: la lista para elegir la categoría (gastos) o la fuente (ingresos) desde la
//    ventana del movimiento: buscar, FILTRO POR COLOR (gastos), cuántos movimientos usa cada una,
//    lápiz (renombrar y color), tacho (borrar: si tiene movimientos, pregunta a cuál pasarlos) y
//    «Nueva …» (nombre + color) que se crea y se elige al instante.
//  · abrirCategorias: «Categorías y fuentes» del panel ☰: todas juntas, con color, nombre,
//    cantidad de movimientos, borrar y agregar.
//  Reglas: nombres en MAYÚSCULAS, sin repetir; siempre queda al menos una; renombrar o cambiar
//  el color actualiza todos los movimientos (guardan el id, no el nombre).
// =====================================================================================

import 'package:flutter/material.dart';

import '../datos/gastos.dart';
import '../datos/util.dart';
import 'estilo.dart';
import 'iconos.dart';

/// Elige una categoría/fuente. Devuelve su id (o null si se cerró sin elegir).
Future<String?> abrirSelector(BuildContext context, Gastos s, String k, String? actual) =>
    abrirVentana<String>(context, cerrarAfuera: true, builder: (c) => _Selector(s: s, k: k, actual: actual));

class _Selector extends StatefulWidget {
  const _Selector({required this.s, required this.k, this.actual});
  final Gastos s;
  final String k;
  final String? actual;
  @override
  State<_Selector> createState() => _SelectorState();
}

class _SelectorState extends State<_Selector> {
  Gastos get s => widget.s;
  String get k => widget.k;
  String get palabra => k == 'g' ? 'categoría' : 'fuente';
  String modo = 'list'; // list | new | edit | del
  String? objetivo, cf, pasarA;
  final _q = TextEditingController(), _nombre = TextEditingController();
  late String color = paleta[s.listaDe(k).length % paleta.length];

  @override
  void dispose() {
    _q.dispose();
    _nombre.dispose();
    super.dispose();
  }

  void _crear() {
    final nm = _nombre.text.trim();
    if (nm.isEmpty) return;
    final antes = s.listaDe(k).length;
    final id = s.crearCategoria(k, nm, color);
    if (s.listaDe(k).length == antes) aviso(context, 'Ya existía: la elegí');
    Navigator.of(context).pop(id);
  }

  void _guardarEdicion() {
    final err = s.editarCategoria(k, objetivo!, nombre: _nombre.text, color: color);
    if (err != null) {
      aviso(context, err == 'Nombre vacío o repetido' ? 'Ya existe una con ese nombre (o quedó vacío)' : err, 'error');
      return;
    }
    setState(() => modo = 'list');
  }

  void _borrar() {
    final eraActual = objetivo == widget.actual;
    final destino = pasarA;
    final err = s.borrarCategoria(k, objetivo!, pasarA: destino);
    if (err != null) {
      aviso(context, err, 'error');
      return;
    }
    aviso(context, 'Eliminada');
    if (eraActual) {
      Navigator.of(context).pop(destino ?? s.defCat(k));
    } else {
      setState(() => modo = 'list');
    }
  }

  Widget _paleta() {
    final p = Pal.de(context);
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final c in paleta)
        Pulsable(
          onTap: () => setState(() => color = c),
          builder: (_, h) => AnimatedScale(
            scale: h ? 1.15 : 1,
            duration: const Duration(milliseconds: 100),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: colorDe(c), shape: BoxShape.circle, boxShadow: color.toLowerCase() == c ? [BoxShadow(color: p.tarjeta, spreadRadius: 2), BoxShadow(color: colorDe(c), spreadRadius: 4)] : null),
            ),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final lbl = ts(11, w: w8, c: p.suave, ls: 1);
    final l = s.listaDe(k);
    Widget cuerpo;
    if (modo == 'new' || modo == 'edit') {
      final usos = modo == 'edit' ? s.usos(k, objetivo!) : 0;
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${modo == 'new' ? 'Nueva' : 'Editar'} $palabra'.toUpperCase(), style: lbl),
        const SizedBox(height: 8),
        Campo(controller: _nombre, hint: 'Nombre (ej: Supermercado)', autofocus: true, onSubmitted: (_) => modo == 'new' ? _crear() : _guardarEdicion(), formatos: const []),
        const SizedBox(height: 14),
        Text('COLOR', style: lbl),
        const SizedBox(height: 8),
        _paleta(),
        if (modo == 'edit') ...[const SizedBox(height: 12), Text('Se actualiza en todos los movimientos que la usan ($usos).', style: ts(12, c: p.suave))],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: BotonCaja('Volver', tipo: 'secundario', onTap: () => setState(() => modo = 'list'))),
          const SizedBox(width: 8),
          Expanded(child: BotonCaja(modo == 'new' ? 'Crear' : 'Guardar', onTap: modo == 'new' ? _crear : _guardarEdicion)),
        ]),
      ]);
    } else if (modo == 'del') {
      final c = s.catOf(k, objetivo);
      final n = s.usos(k, objetivo!);
      final otras = l.where((x) => x['id'] != objetivo).toList();
      pasarA ??= otras.isNotEmpty ? otras.first['id'] as String : null;
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Eliminar «${c['name']}»'.toUpperCase(), style: lbl),
        const SizedBox(height: 8),
        if (n > 0) ...[
          Text('Tiene $n ${n == 1 ? 'movimiento' : 'movimientos'}. Pasalos a:', style: ts(13, c: p.suave)),
          const SizedBox(height: 8),
          Desplegable<String>(valor: pasarA!, opciones: [for (final x in otras) (x['id'] as String, x['name'] as String)], colores: {for (final x in otras) x['id'] as String: colorDe(x['color'] as String?)}, onChanged: (v) => setState(() => pasarA = v), titulo: 'Pasar a'),
        ] else
          Text('No tiene movimientos.', style: ts(13, c: p.suave)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: BotonCaja('Volver', tipo: 'secundario', onTap: () => setState(() => modo = 'list'))),
          const SizedBox(width: 8),
          Expanded(child: BotonCaja(n > 0 ? 'Pasar y eliminar' : 'Eliminar', tipo: 'rojo', onTap: _borrar)),
        ]),
      ]);
    } else {
      final colores = k == 'g' ? {for (final c in l) (c['color'] as String).toLowerCase()}.toList() : <String>[];
      final q = _q.text;
      final items = l.where((c) => (cf == null || (c['color'] as String).toLowerCase() == cf) && (q.isEmpty || norm(c['name']).contains(norm(q)))).toList();
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Campo(
          controller: _q,
          hint: 'Buscar…',
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (items.isNotEmpty) {
              Navigator.of(context).pop(items.first['id'] as String);
            } else if (q.trim().isNotEmpty) {
              _nombre.text = q.trim();
              setState(() => modo = 'new');
            }
          },
        ),
        if (k == 'g' && colores.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
            Text('COLOR', style: ts(10, w: w8, c: p.suave, ls: 0.8)),
            for (final c in colores)
              Pulsable(
                onTap: () => setState(() => cf = cf == c ? null : c),
                tooltip: 'Mostrar solo este color',
                builder: (_, h) => Container(width: 22, height: 22, decoration: BoxDecoration(color: colorDe(c), shape: BoxShape.circle, boxShadow: cf == c ? [BoxShadow(color: p.tarjeta, spreadRadius: 2), BoxShadow(color: colorDe(c), spreadRadius: 4)] : null)),
              ),
            if (cf != null) Pulsable(onTap: () => setState(() => cf = null), builder: (_, h) => Text('todos', style: ts(11, w: w7, c: p.suave, deco: TextDecoration.underline))),
          ]),
        ],
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: items.isEmpty
              ? Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Sin resultados', textAlign: TextAlign.center, style: ts(14, c: p.suave)))
              : ListView(shrinkWrap: true, children: [
                  for (final c in items)
                    Row(children: [
                      Expanded(
                        child: CajaPulsable(
                          onTap: () => Navigator.of(context).pop(c['id'] as String),
                          color: c['id'] == widget.actual ? (p.oscuro ? Z.b(0.05) : Z.n(0.04)) : Colors.transparent,
                          hoverColor: p.oscuro ? Z.b(0.05) : Z.n(0.04),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                          child: Row(children: [
                            Container(width: 9.6, height: 9.6, decoration: BoxDecoration(color: colorDe(c['color'] as String?), shape: BoxShape.circle)),
                            const SizedBox(width: 10),
                            Expanded(child: Text(c['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w6, c: p.fuerte))),
                            Tooltip(message: 'Movimientos que la usan', child: Text('${s.usos(k, c['id'] as String)}', style: ts(11, w: w6, c: p.suave))),
                            if (c['id'] == widget.actual) ...[const SizedBox(width: 6), Icono(IcG.check, size: 16, color: p.fuerte)],
                          ]),
                        ),
                      ),
                      BotonIcono(IcG.pencil, size: 15, padding: 7, tooltip: 'Editar nombre y color', onTap: () => setState(() {
                            objetivo = c['id'] as String;
                            _nombre.text = c['name'] as String;
                            color = c['color'] as String;
                            modo = 'edit';
                          })),
                      BotonIcono(IcG.trash, size: 15, padding: 7, tooltip: 'Eliminar', hoverColor: const Color(0xFFEF4444), onTap: () {
                        if (l.length <= 1) {
                          aviso(context, 'Tiene que quedar al menos una', 'warn');
                          return;
                        }
                        setState(() {
                          objetivo = c['id'] as String;
                          pasarA = null;
                          modo = 'del';
                        });
                      }),
                    ]),
                ]),
        ),
        Container(height: 1, color: p.borde, margin: const EdgeInsets.only(top: 6)),
        CajaPulsable(
          onTap: () => setState(() {
            _nombre.text = _q.text.trim();
            color = paleta[l.length % paleta.length];
            modo = 'new';
          }),
          hoverColor: p.oscuro ? Z.b(0.05) : Z.n(0.04),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Row(children: [
            Icono(IcG.plus, size: 16, color: p.fuerte),
            const SizedBox(width: 10),
            Expanded(child: Text('Nueva $palabra${q.trim().isNotEmpty ? ': «${q.trim()}»' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte))),
          ]),
        ),
      ]);
    }
    return CajaVentana(ancho: 400, padding: const EdgeInsets.all(14), child: cuerpo);
  }
}

// ── Categorías y fuentes (panel ☰) ───────────────────────────────────────────────

Future<void> abrirCategorias(BuildContext context, Gastos s) => abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _Categorias(s: s));

class _Categorias extends StatefulWidget {
  const _Categorias({required this.s});
  final Gastos s;
  @override
  State<_Categorias> createState() => _CategoriasState();
}

class _CategoriasState extends State<_Categorias> {
  Gastos get s => widget.s;
  String? borrando; // 'k:id'
  String? pasarA;
  final _nuevas = {'g': TextEditingController(), 'i': TextEditingController()};

  @override
  void dispose() {
    for (final c in _nuevas.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _agregar(String k) {
    final nm = _nuevas[k]!.text.trim();
    if (nm.isEmpty) return;
    if (s.listaDe(k).any((c) => norm(c['name']) == norm(nm))) {
      aviso(context, 'Ya existe una con ese nombre', 'warn');
      return;
    }
    s.crearCategoria(k, nm, paleta[s.listaDe(k).length % paleta.length]);
    _nuevas[k]!.clear();
    setState(() {});
  }

  Future<void> _color(String k, Map c) async {
    final r = await abrirVentana<String>(context, cerrarAfuera: true, builder: (cx) {
      final p = Pal.de(cx);
      return CajaVentana(
        ancho: 320,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Color de ${c['name']}', style: ts(16, w: w7, c: p.fuerte)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final h in paleta)
              Pulsable(
                onTap: () => Navigator.of(cx).pop(h),
                builder: (_, hv) => Container(width: 36, height: 36, decoration: BoxDecoration(color: colorDe(h), shape: BoxShape.circle, border: Border.all(color: hv || (c['color'] as String).toLowerCase() == h ? p.fuerte : Colors.transparent, width: 2.5))),
              ),
          ]),
        ]),
      );
    });
    if (r != null) {
      s.editarCategoria(k, c['id'] as String, color: r);
      setState(() {});
    }
  }

  Widget _seccion(String k, String titulo) {
    final p = Pal.de(context);
    final l = s.listaDe(k);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(titulo.toUpperCase(), style: ts(11, w: w8, c: p.suave, ls: 1)),
      const SizedBox(height: 8),
      for (final c in l)
        if (borrando == '$k:${c['id']}')
          () {
            final otras = l.where((x) => x['id'] != c['id']).toList();
            pasarA ??= otras.first['id'] as String;
            final n = s.usos(k, c['id'] as String);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x66EF4444))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Eliminar «${c['name']}»: tiene $n ${n == 1 ? 'movimiento' : 'movimientos'}. Pasalos a:', style: ts(12, w: w7, c: p.fuerte)),
                const SizedBox(height: 8),
                Desplegable<String>(valor: pasarA!, opciones: [for (final x in otras) (x['id'] as String, x['name'] as String)], colores: {for (final x in otras) x['id'] as String: colorDe(x['color'] as String?)}, onChanged: (v) => setState(() => pasarA = v), titulo: 'Pasar a'),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => setState(() => borrando = null))),
                  const SizedBox(width: 8),
                  Expanded(child: BotonCaja('Pasar y eliminar', tipo: 'rojo', onTap: () {
                    s.borrarCategoria(k, c['id'] as String, pasarA: pasarA);
                    setState(() => borrando = null);
                  })),
                ]),
              ]),
            );
          }()
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Pulsable(
                onTap: () => _color(k, c),
                tooltip: 'Color',
                builder: (_, h) => Container(width: 34, height: 34, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borde)), padding: const EdgeInsets.all(3), child: Container(decoration: BoxDecoration(color: colorDe(c['color'] as String?), borderRadius: BorderRadius.circular(7)))),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NombreEditable(
                  key: ValueKey('${c['id']}'),
                  nombre: c['name'] as String,
                  alGuardar: (v) {
                    final err = s.editarCategoria(k, c['id'] as String, nombre: v);
                    if (err != null) aviso(context, err, 'error');
                    setState(() {});
                  },
                ),
              ),
              SizedBox(width: 32, child: Text('${s.usos(k, c['id'] as String)}', textAlign: TextAlign.right, style: ts(11, w: w7, c: p.suave))),
              BotonIcono(IcG.trash, size: 16, padding: 7, tooltip: 'Eliminar', hoverColor: const Color(0xFFEF4444), onTap: () {
                if (l.length <= 1) {
                  aviso(context, 'Tiene que quedar al menos una', 'warn');
                  return;
                }
                if (s.usos(k, c['id'] as String) > 0) {
                  setState(() {
                    borrando = '$k:${c['id']}';
                    pasarA = null;
                  });
                } else {
                  s.borrarCategoria(k, c['id'] as String);
                  setState(() {});
                }
              }),
            ]),
          ),
      const SizedBox(height: 4),
      Row(children: [
        Expanded(child: Campo(controller: _nuevas[k], hint: 'Nueva ${k == 'g' ? 'categoría' : 'fuente'}…', onSubmitted: (_) => _agregar(k))),
        const SizedBox(width: 8),
        BotonCaja('Agregar', onTap: () => _agregar(k)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return MarcoVentana(
      titulo: 'Categorías y fuentes',
      icono: IcG.tag,
      colorIcono: p.azul,
      ancho: 520,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('El número es la cantidad de movimientos que usan cada una. Al renombrar o cambiar el color, todos los movimientos se actualizan solos.', style: ts(12.5, c: p.suave, h: 1.4)),
        const SizedBox(height: 20),
        _seccion('g', 'Categorías de gasto'),
        const SizedBox(height: 24),
        _seccion('i', 'Fuentes de ingreso'),
      ]),
      pie: BotonCaja('Listo', tipo: 'secundario', expandir: true, onTap: () => Navigator.of(context).pop()),
    );
  }
}

/// Nombre que se edita en el lugar y se guarda al salir del campo o con Enter.
class _NombreEditable extends StatefulWidget {
  const _NombreEditable({super.key, required this.nombre, required this.alGuardar});
  final String nombre;
  final ValueChanged<String> alGuardar;
  @override
  State<_NombreEditable> createState() => _NombreEditableState();
}

class _NombreEditableState extends State<_NombreEditable> {
  late final _c = TextEditingController(text: widget.nombre);
  final _f = FocusNode();
  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus) _guardar();
    });
  }

  void _guardar() {
    if (_c.text.trim().toUpperCase() != widget.nombre) widget.alGuardar(_c.text);
  }

  @override
  void didUpdateWidget(_NombreEditable o) {
    super.didUpdateWidget(o);
    if (!_f.hasFocus && _c.text != widget.nombre) _c.text = widget.nombre;
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Campo(controller: _c, focusNode: _f, onSubmitted: (_) => _guardar(), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9));
}
