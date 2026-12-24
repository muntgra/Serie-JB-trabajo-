// =====================================================================================
//  FORMULARIO — Cliente, Trabajo, Ítems, Datos extras y Mis datos (la columna izquierda)
// =====================================================================================
//  Cada campo escribe directo en el presupuesto abierto y avisa (Editor.cambio): la vista previa y
//  el total se actualizan solos, y todo se guarda solo. Mis datos y las aclaraciones avisan con
//  Editor.cambioMisDatos / cambioAclaraciones: quedan también para los presupuestos NUEVOS.
//  Los controladores de texto se arman UNA vez por presupuesto (el formulario lleva la llave
//  Editor.version: al abrir otro presupuesto se vuelve a armar desde cero).
//
//  Comodidades (las del HTML):
//    · Atajos debajo de «Agregar ítem» (Mano de obra, Viático, Materiales): agregan el ítem ya
//      titulado y dejan el cursor en el Precio.
//    · Enter en Descripción → Cantidad; Enter en Cantidad → Precio; Enter en el Precio del último
//      ítem (ya con valor) → agrega otro: se carga una lista sin tocar el mouse.
//    · Al salir del Precio se acomoda el número con puntos de miles (50000 → 50.000).
//    · Un ítem vacío al final se reutiliza (no se apilan filas en blanco).
//    · Clic en un dato de la vista previa → este campo, resaltado (ver destinos.dart).
//    · SUGERENCIAS de lo ya usado en otros presupuestos (sin escribir dos veces lo mismo):
//        Nombre del cliente → los CONTACTOS FRECUENTES (uno por cada dirección que tenga): completa
//        teléfono, email, CUIT, con quién tratás y la dirección con su link (solo lo vacío). Los
//        que están en la dirección ya escrita salen primero.
//        Dirección → los LUGARES FRECUENTES (con sus clientes): completa la calle y la altura y
//        el link de Google Maps; después se escribe el piso/depto.
//        Descripción de un ítem → la descripción y el ÚLTIMO PRECIO que se le puso (si el precio
//        está vacío). Se eligen con el mouse o el dedo; Enter sigue pasando a Cantidad.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../serie/vinculos.dart' show BloqueVinculos;

import '../datos/editor.dart';
import '../datos/frecuentes.dart';
import '../datos/presupuesto.dart';
import 'destinos.dart';
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/enlaces.dart' show abrirMapa;
import '../../serie/secciones.dart' show esCelular;
import '../../serie/movimiento.dart';

/// La página de costos sugeridos de mano de obra (AAIERIC), la misma del HTML.
const linkCostos = 'https://www.aaieric.org.ar/costos-mano-de-obra';

/// Los atajos debajo de «Agregar ítem» (editar esta lista para cambiarlos).
const atajos = ['Mano de obra', 'Viático', 'Materiales'];

class Formulario extends StatefulWidget {
  const Formulario({super.key, required this.editor, required this.destinos, this.secciones = const {}});
  final Editor editor;
  final Destinos destinos;
  /// Llaves de cada sección ('cliente', 'trabajo', 'items', 'extras', 'misdatos'): la barra de
  /// secciones de la PC salta hasta ellas.
  final Map<String, GlobalKey> secciones;

  @override
  State<Formulario> createState() => FormularioState();
}

/// Controladores de un ítem (uno por ítem, aunque cambie de lugar).
class _CtlItem {
  _CtlItem(Item it)
      : desc = TextEditingController(text: it.desc),
        link = TextEditingController(text: it.link),
        qty = TextEditingController(text: it.qty),
        price = TextEditingController(text: it.price),
        verLink = it.link.isNotEmpty;
  final TextEditingController desc, link, qty, price;
  final fDesc = FocusNode(), fLink = FocusNode(), fQty = FocusNode(), fPrice = FocusNode();
  final kDesc = GlobalKey(), kQty = GlobalKey(), kPrice = GlobalKey(), kCard = GlobalKey();
  bool verLink;
  void dispose() {
    for (final c in [desc, link, qty, price]) {
      c.dispose();
    }
    for (final f in [fDesc, fLink, fQty, fPrice]) {
      f.dispose();
    }
  }
}

class _CtlExtra {
  _CtlExtra(Extra e)
      : text = TextEditingController(text: e.text),
        link = TextEditingController(text: e.link),
        verLink = e.link.isNotEmpty;
  final TextEditingController text, link;
  final fText = FocusNode(), fLink = FocusNode();
  final kText = GlobalKey();
  bool verLink;
  void dispose() {
    text.dispose();
    link.dispose();
    fText.dispose();
    fLink.dispose();
  }
}

class FormularioState extends State<Formulario> {
  Editor get ed => widget.editor;
  Presupuesto get p => ed.p;

  // campos fijos: 'client.name', 'job.title', 'me.email'...
  final _c = <String, TextEditingController>{};
  final _f = <String, FocusNode>{};
  final _k = <String, GlobalKey>{};
  final _items = <Item, _CtlItem>{};
  final _extras = <Extra, _CtlExtra>{};
  bool misDatosAbierto = false;

  // lo ya usado en OTROS presupuestos (se calcula una vez por presupuesto abierto)
  late final List<ItemConocido> _conocidos = ed.itemsConocidos();

  @override
  void initState() {
    super.initState();
    widget.destinos.abrirMisDatos = () {
      if (!misDatosAbierto && mounted) setState(() => misDatosAbierto = true);
    };
    // Mis datos vacíos (la primera vez): se muestran abiertos, para completarlos una sola vez.
    misDatosAbierto = p.me.values.every((v) => v.trim().isEmpty);
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    for (final f in _f.values) {
      f.dispose();
    }
    for (final c in _items.values) {
      c.dispose();
    }
    for (final c in _extras.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _bloque(String b) => b == 'me' ? p.me : (b == 'client' ? p.client : p.job);

  TextEditingController _ctl(String ruta) {
    final [b, k] = ruta.split('.');
    return _c.putIfAbsent(ruta, () => TextEditingController(text: _bloque(b)[k] ?? ''));
  }

  void _escribir(String ruta, String v) {
    final [b, k] = ruta.split('.');
    _bloque(b)[k] = v;
    if (b == 'me') {
      ed.cambioMisDatos();
    } else {
      ed.cambio();
    }
  }

  _CtlItem _ci(Item it) {
    final c = _items.putIfAbsent(it, () {
      final n = _CtlItem(it);
      // al salir del Precio: 50000 → 50.000 (el valor no cambia)
      n.fPrice.addListener(() {
        if (n.fPrice.hasFocus) return;
        final v = parseMoney(n.price.text);
        if (v == null) return;
        final t = fmtNumero(v);
        if (t != n.price.text) {
          n.price.text = t;
          it.price = t;
          ed.guardarAhora();
        }
      });
      return n;
    });
    return c;
  }

  _CtlExtra _ce(Extra e) => _extras.putIfAbsent(e, () => _CtlExtra(e));

  /// Suelta los controladores de ítems / aclaraciones que ya no están.
  void _limpiar() {
    for (final it in _items.keys.where((i) => !p.items.contains(i)).toList()) {
      _items.remove(it)!.dispose();
    }
    for (final e in _extras.keys.where((e) => !p.extras.contains(e)).toList()) {
      _extras.remove(e)!.dispose();
    }
  }

  void agregarItem([String? desc]) {
    final it = ed.agregarItem(desc);
    final c = _ci(it);
    if (desc != null) c.desc.text = desc;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final foco = desc != null ? c.fPrice : c.fDesc;
      foco.requestFocus();
      final ctx = c.kCard.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    });
  }

  void _agregarExtra() {
    final e = ed.agregarExtra();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _ce(e).fText.requestFocus());
  }

  @override
  Widget build(BuildContext context) {
    _limpiar();
    final p0 = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final dos = ancho >= 700; // campos de a dos por fila
    Widget par(Widget a, Widget b) => dos ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)]) : Column(children: [a, const SizedBox(height: 16), b]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // (Serie JB: la jornada de Trabajo anotada con este presupuesto y su cobro en Gastos, con
      //  botones para ir; ver lib/serie/vinculos.dart)
      BloqueVinculos(key: ValueKey('vinc-${p.id}'), de: (v) => v.dePresupuesto(p.id), espacioAbajo: 24),
      // ── Cliente ──
      Seccion(key: widget.secciones['cliente'], titulo: 'Cliente', icono: Ic.persona, child: Column(children: [
        par(_campo('client.name', 'Nombre', hint: 'Ej: Marta Gómez', sugerirCliente: true), _campo('client.phone', 'Teléfono', teclado: TextInputType.phone)),
        const SizedBox(height: 16),
        par(_campo('client.address', 'Dirección', hint: 'Ej: Ecuador 1460 15G', sugerirLugar: true), _campo('client.mapLink', 'Link de Google Maps', hint: 'Opcional', teclado: TextInputType.url)),
        const SizedBox(height: 16),
        par(_campo('client.email', 'Email', teclado: TextInputType.emailAddress), _campo('client.id', 'CUIT / DNI')),
        const SizedBox(height: 16),
        _campo('client.contact', 'Contacto', hint: 'Con quién traté: uno o varios nombres'),
      ])),
      const SizedBox(height: 24),
      // ── Trabajo ──
      Seccion(key: widget.secciones['trabajo'], titulo: 'Trabajo', icono: Ic.nota, child: Column(children: [
        dos
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: _campo('job.title', 'Trabajo (título corto)', hint: 'Ej: Instalación de tira LED')), const SizedBox(width: 16), Expanded(child: _fecha())])
            : Column(children: [_campo('job.title', 'Trabajo (título corto)', hint: 'Ej: Instalación de tira LED'), const SizedBox(height: 16), _fecha()]),
        const SizedBox(height: 16),
        _campo('job.description', 'Descripción de los servicios', hint: 'Qué se va a hacer, cómo y con qué.', lineas: 4, maxLineas: 400, teclado: TextInputType.multiline),
      ])),
      const SizedBox(height: 24),
      // ── Ítems ──
      Seccion(
        key: widget.secciones['items'],
        titulo: 'Ítems',
        icono: IcG.lista,
        extraTitulo: ListenableBuilder(listenable: ed, builder: (c, _) {
          final n = p.itemsUsados.length;
          return n == 0 ? const SizedBox.shrink() : Text('· $n', style: ts(12, w: w7, c: p0.tenue));
        }),
        derecha: Pulsable(
          onTap: () => launchUrl(Uri.parse(linkCostos), mode: LaunchMode.externalApplication),
          tooltip: linkCostos,
          builder: (c, h) => Text.rich(
            TextSpan(children: [
              TextSpan(text: esCelular ? 'Costos de mano de obra ' : 'Costos sugeridos de mano de obra ', style: ts(12, w: w7, c: p0.azul, deco: h ? TextDecoration.underline : null)),
              WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icono(const ['M7 17L17 7M8 7h9v9'], size: 13, color: p0.azul)),
            ]),
            textAlign: TextAlign.right,
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, it) in p.items.indexed) ...[if (i > 0) const SizedBox(height: 12), _item(i, it)],
          const SizedBox(height: 16),
          _BotonPunteado(texto: 'Agregar ítem', azul: true, onTap: () => agregarItem()),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Padding(padding: const EdgeInsets.only(right: 4), child: Text('ATAJOS', style: ts(11, w: w7, c: p0.suave, ls: 0.6))),
            for (final a in atajos)
              CajaPulsable(
                onTap: () => agregarItem(a),
                radius: 999,
                border: p0.oscuro ? Z.b(0.15) : Z.z300,
                hoverColor: p0.hover,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text('+ $a', style: ts(12, w: w7, c: p0.oscuro ? Z.z300 : Z.z600)),
              ),
          ]),
          const SizedBox(height: 20),
          Container(height: 1, color: p0.borde),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('TOTAL', style: ts(12, w: w7, c: p0.suave, ls: 1.2)),
            const Spacer(),
            ListenableBuilder(listenable: ed, builder: (c, _) => Text(fmtMoney(p.total).isEmpty ? '\$0' : fmtMoney(p.total), style: ts(ancho >= 768 ? 30 : 24, w: w7, c: p0.fuerte))),
          ]),
        ]),
      ),
      const SizedBox(height: 24),
      // ── Datos extras ──
      Seccion(
        key: widget.secciones['extras'],
        titulo: 'Datos extras',
        icono: Ic.info,
        subtitulo: 'Aclaraciones que van al pie: forma de pago, garantía, validez… Quedan para los próximos presupuestos.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, e) in p.extras.indexed) ...[if (i > 0) const SizedBox(height: 12), _extra(i, e)],
          if (p.extras.isNotEmpty) const SizedBox(height: 16),
          _BotonPunteado(texto: 'Agregar aclaración', onTap: _agregarExtra),
        ]),
      ),
      const SizedBox(height: 24),
      // ── Mis datos ──
      KeyedSubtree(key: widget.secciones['misdatos'] ?? GlobalKey(), child: _misDatos(dos, par)),
    ]);
  }

  // ── Piezas ───────────────────────────────────────────────────────────────────────

  Widget _campo(String ruta, String etiqueta, {String? hint, TextInputType? teclado, int lineas = 1, int? maxLineas, bool sugerirCliente = false, bool sugerirLugar = false}) {
    final c = _ctl(ruta);
    final f = _f.putIfAbsent(ruta, FocusNode.new);
    final k = _k.putIfAbsent(ruta, GlobalKey.new);
    widget.destinos.anotar('k:$ruta', Destino(k, f, c));
    Widget campo = Campo(controller: c, focusNode: f, hint: hint, teclado: teclado, lineas: lineas, maxLineas: maxLineas, onChanged: (v) => _escribir(ruta, v));
    if (sugerirCliente) {
      campo = Sugerencias<_SugCliente>(
        controller: c,
        focusNode: f,
        buscar: _buscarClientes,
        texto: (x) => x.c.nombre,
        // (todo en dos renglones: el campo del nombre es angosto y la lista mide lo mismo que él)
        fila: (x) => (x.c.nombre, [x.d?.texto, x.c.telefono].map((s) => (s ?? '').trim()).where((s) => s.isNotEmpty).join('  ·  '), null),
        alElegir: _elegirCliente,
        campo: campo,
      );
    } else if (sugerirLugar) {
      campo = Sugerencias<Lugar>(
        controller: c,
        focusNode: f,
        buscar: (q) => _buscar(ed.lugares, q, (l) => l.texto, 2, 6),
        texto: (l) => l.texto,
        fila: (l) => (l.texto, ed.contactosEn(l).map((x) => x.nombre).join(', '), null),
        alElegir: _elegirLugar,
        campo: campo,
      );
    }
    // (dic 2026) al lado del link de Google Maps, un botón que lo abre: con el link pegado va al
    // lugar exacto; sin link, Maps busca la dirección escrita (lib/serie/enlaces.dart). AZUL con
    // link, GRIS sin, como en Contactos y Lugares.
    if (ruta == 'client.mapLink') {
      final link = campo;
      campo = Row(children: [
        Expanded(child: link),
        const SizedBox(width: 6),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: c,
          builder: (bc, v, _) {
            final pal = Pal.de(bc);
            final conLink = v.text.trim().isNotEmpty;
            final dir = partirDireccion(p.client['address'] ?? '');
            final hay = conLink || dir.calle.trim().isNotEmpty;
            return BotonIcono(
              Ic.pin,
              size: 18,
              padding: 10,
              radius: 10,
              color: conLink ? pal.azul : pal.tenue,
              tooltip: conLink ? 'Abrir en Google Maps' : (hay ? 'Buscar la dirección en Google Maps' : 'Escribí la dirección o pegá el link'),
              onTap: hay ? () => abrirMapa(dir.calle, dir.altura, link: v.text.trim()) : null,
            );
          },
        ),
      ]);
    }
    return Column(key: k, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Etiqueta(etiqueta),
      Resaltable(destinos: widget.destinos, spec: 'k:$ruta', child: campo),
    ]);
  }

  /// Contactos para el Nombre: uno por cada dirección que tengan. Los que están en la dirección ya
  /// escrita en el presupuesto, primero.
  List<_SugCliente> _buscarClientes(String q) {
    final n = normal(q);
    if (n.isEmpty) return const [];
    final aca = ed.lugarDeTexto(p.client['address'] ?? '');
    final todos = <_SugCliente>[
      for (final c in ed.contactos)
        if (normal(c.nombre).contains(n))
          if (c.direcciones.isEmpty) _SugCliente(c, null) else for (final d in c.direcciones) _SugCliente(c, d),
    ];
    int peso(_SugCliente x) => (aca != null && x.d?.clave == aca.clave ? 0 : 2) + (normal(x.c.nombre).startsWith(n) ? 0 : 1);
    todos.sort((a, b) => peso(a) != peso(b) ? peso(a).compareTo(peso(b)) : b.c.modificado.compareTo(a.c.modificado));
    // (el que ya está escrito igual y con la misma dirección no hace falta sugerirlo)
    todos.removeWhere((x) => normal(x.c.nombre) == n && (x.d == null || normal(x.d!.texto) == normal(p.client['address'] ?? '')));
    return todos.take(6).toList();
  }

  /// Lo que coincide con [q] (sin tildes ni mayúsculas): primero lo que EMPIEZA así, después lo
  /// que lo contiene; lo que ya está escrito igual no se sugiere.
  List<T> _buscar<T>(List<T> l, String q, String Function(T) texto, int minimo, int tope) {
    final n = normal(q);
    if (n.length < minimo) return const [];
    final empieza = <T>[], contiene = <T>[];
    for (final x in l) {
      final t = normal(texto(x));
      if (t == n) continue;
      if (t.startsWith(n)) {
        empieza.add(x);
      } else if (t.contains(n)) {
        contiene.add(x);
      }
      if (empieza.length >= tope) break;
    }
    return [...empieza, ...contiene].take(tope).toList();
  }

  /// Pone un valor del cliente (en el presupuesto y en su campo).
  void _poner(String k, String v) {
    p.client[k] = v;
    final c = _c['client.$k'];
    if (c != null && c.text != v) c.text = v;
  }

  /// Contacto elegido: el nombre, y sus otros datos donde todavía no hay nada escrito (también la
  /// dirección de esa sugerencia, con el link de Google Maps de su lugar).
  void _elegirCliente(_SugCliente x) {
    bool vacio(String k) => (p.client[k] ?? '').trim().isEmpty;
    _poner('name', x.c.nombre);
    if (vacio('phone')) _poner('phone', x.c.telefono);
    if (vacio('email')) _poner('email', x.c.email);
    if (vacio('id')) _poner('id', x.c.cuit);
    if (vacio('contact')) _poner('contact', x.c.contacto);
    final d = x.d;
    if (d != null && vacio('address')) {
      _poner('address', d.texto);
      final l = ed.lugarDe(d.calle, d.altura);
      if (l != null && l.link.isNotEmpty && vacio('mapLink')) _poner('mapLink', l.link);
    }
    ed.cambio();
    setState(() {});
  }

  /// Lugar elegido: la calle y la altura (y después se escribe el piso/depto) y su link.
  void _elegirLugar(Lugar l) {
    _poner('address', l.texto);
    if ((p.client['mapLink'] ?? '').trim().isEmpty && l.link.isNotEmpty) _poner('mapLink', l.link);
    ed.cambio();
    setState(() {});
  }

  Widget _fecha() {
    const ruta = 'job.date';
    final f = _f.putIfAbsent(ruta, FocusNode.new);
    final k = _k.putIfAbsent(ruta, GlobalKey.new);
    final c = _c.putIfAbsent('job.date.ver', () => TextEditingController());
    c.text = fechaLarga(p.job['date']);
    widget.destinos.anotar('k:$ruta', Destino(k, f, null));
    Future<void> elegirFecha() async {
      final hoy = DateTime.tryParse(p.job['date'] ?? '') ?? DateTime.now();
      final d = await showDatePicker(context: context, initialDate: hoy, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('es', 'AR'), helpText: 'Fecha del presupuesto');
      if (d == null || !mounted) return;
      setState(() {
        p.job['date'] = isoDia(d);
        c.text = fechaLarga(p.job['date']);
      });
      ed.cambio();
    }

    return Column(key: k, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Etiqueta('Fecha'),
      Resaltable(
        destinos: widget.destinos,
        spec: 'k:$ruta',
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.enter): elegirFecha, const SingleActivator(LogicalKeyboardKey.space): elegirFecha},
          child: Campo(controller: c, focusNode: f, soloLectura: true, onTap: elegirFecha, sufijo: Padding(padding: const EdgeInsets.only(right: 12), child: IgnorePointer(child: Icono(IcG.calendar, size: 18, color: Pal.de(context).suave)))),
        ),
      ),
    ]);
  }

  Widget _item(int i, Item it) {
    final c = _ci(it);
    final p0 = Pal.de(context);
    final pc = MediaQuery.sizeOf(context).width >= 768;
    final d = widget.destinos;
    d.anotar('item:$i:desc', Destino(c.kDesc, c.fDesc, c.desc));
    d.anotar('item:$i:qty', Destino(c.kQty, c.fQty, c.qty));
    d.anotar('item:$i:price', Destino(c.kPrice, c.fPrice, c.price));
    void escribir(void Function() f) {
      f();
      ed.cambio();
    }

    final acciones = Row(mainAxisSize: MainAxisSize.min, children: [
      Opacity(
        opacity: i == 0 ? 0 : 1,
        child: BotonIcono(Ic.arriba, size: pc ? 16 : 20, padding: pc ? 6 : 8, radius: 8, tooltip: i == 0 ? null : 'Subir', onTap: i == 0 ? null : () => setState(() => ed.moverItem(it, -1))),
      ),
      BotonIcono(Ic.enlace, size: pc ? 16 : 20, padding: pc ? 6 : 8, radius: 8, color: c.verLink || it.link.isNotEmpty ? p0.azul : null, tooltip: 'Link del producto (opcional)', onTap: () {
        setState(() => c.verLink = !c.verLink);
        if (c.verLink) WidgetsBinding.instance.addPostFrameCallback((_) => c.fLink.requestFocus());
      }),
      BotonIcono(Ic.tacho, size: pc ? 16 : 20, padding: pc ? 6 : 8, radius: 8, color: p0.rojo400, hoverColor: p0.rojo, fondoHover: p0.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), tooltip: 'Quitar ítem', onTap: () => setState(() => ed.quitarItem(it))),
    ]);
    final desc = KeyedSubtree(
      key: c.kDesc,
      child: Sugerencias<ItemConocido>(
        controller: c.desc,
        focusNode: c.fDesc,
        buscar: (q) => _buscar(_conocidos, q, (x) => x.desc, 2, 6),
        texto: (x) => x.desc,
        fila: (x) => (x.desc, null, x.precio.isEmpty ? null : '\$ ${x.precio}'),
        alElegir: (x) {
          it.desc = x.desc;
          // el último precio que se le puso, si este todavía no tiene
          if (it.price.trim().isEmpty && x.precio.isNotEmpty) {
            it.price = x.precio;
            c.price.text = x.precio;
          }
          ed.cambio();
          setState(() {});
          c.fQty.requestFocus();
        },
        campo: Campo(
        controller: c.desc,
        focusNode: c.fDesc,
        hint: 'Descripción (material, mano de obra, viático...)',
        maxLineas: 6,
        // (texto de un renglón que se acomoda en varios: Enter pasa a Cantidad, no salta de renglón)
        teclado: TextInputType.text,
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: pc ? 10 : 12),
        formatos: [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]'), replacementString: ' ')],
        onChanged: (v) => escribir(() => it.desc = v),
        onSubmitted: (_) => c.fQty.requestFocus(),
      ),
      ),
    );
    final link = c.verLink
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Campo(controller: c.link, focusNode: c.fLink, hint: 'Link del producto (MercadoLibre, etc.)', teclado: TextInputType.url, padding: EdgeInsets.symmetric(horizontal: 14, vertical: pc ? 10 : 12), onChanged: (v) => escribir(() => it.link = v)),
          )
        : const SizedBox.shrink();
    final dinero = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        SizedBox(
          width: pc ? 96 : 64,
          child: Column(key: c.kQty, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Etiqueta('Cantidad', size: 10),
            Campo(
              controller: c.qty,
              focusNode: c.fQty,
              hint: '-',
              alineacion: TextAlign.center,
              teclado: const TextInputType.numberWithOptions(decimal: true),
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: pc ? 10 : 12),
              onChanged: (v) => escribir(() => it.qty = v),
              onSubmitted: (_) => c.fPrice.requestFocus(),
            ),
          ]),
        ),
        SizedBox(width: pc ? 12 : 8),
        Expanded(
          child: Column(key: c.kPrice, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Etiqueta('Precio', size: 10),
            Campo(
              controller: c.price,
              focusNode: c.fPrice,
              hint: '0',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              estilo: ts(15.2, w: w6, c: p0.oscuro ? Z.blanco : const Color(0xFF171717)),
              prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Text('\$', style: ts(15, w: w7, c: p0.tenue))),
              padding: EdgeInsets.fromLTRB(8, pc ? 10 : 12, 12, pc ? 10 : 12),
              onChanged: (v) => escribir(() => it.price = v),
              onSubmitted: (v) {
                if (identical(p.items.last, it) && parseMoney(v) != null) {
                  agregarItem();
                } else {
                  final j = p.items.indexOf(it);
                  if (j >= 0 && j + 1 < p.items.length) _ci(p.items[j + 1]).fDesc.requestFocus();
                }
              },
            ),
          ]),
        ),
        SizedBox(width: pc ? 12 : 8),
        SizedBox(
          width: pc ? 112 : 88,
          child: Padding(
            padding: EdgeInsets.only(bottom: pc ? 10 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('TOTAL', style: ts(10, w: w7, c: p0.suave, ls: 0.5)),
              ListenableBuilder(
                listenable: ed,
                builder: (_, _) => Text(fmtMoney(it.total).isEmpty ? '—' : fmtMoney(it.total), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: w7, c: p0.verde)),
              ),
            ]),
          ),
        ),
      ]),
    );
    final numero = pc
        ? Container(
            width: 26,
            height: 26,
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(color: p0.oscuro ? const Color(0x262563EB) : const Color(0xFFEFF6FF), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text('${i + 1}', style: ts(11, w: w8, c: p0.azul)),
          )
        : Text('ÍTEM ${i + 1}', style: ts(10, w: w8, c: p0.suave, ls: 1));
    final cuerpo = pc
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            numero,
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // (los botones al lado de la descripción: así la fila de cantidad / precio / total
                // usa todo el ancho y el precio nunca queda apretado)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: desc),
                  const SizedBox(width: 4),
                  Padding(padding: const EdgeInsets.only(top: 4), child: acciones),
                ]),
                link,
                dinero,
              ]),
            ),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: numero), acciones]),
            const SizedBox(height: 4),
            desc,
            link,
            dinero,
          ]);
    return Resaltable(
      key: c.kCard,
      destinos: d,
      spec: 'item:$i:',
      prefijo: true,
      radio: 16,
      // PC: filas livianas (fondo apenas marcado, sin caja gris pesada); celular: tarjetas
      child: Container(
        padding: EdgeInsets.all(pc ? 12 : 12),
        decoration: BoxDecoration(
          color: pc ? (p0.oscuro ? Z.b(0.025) : const Color(0xFFFBFBFC)) : (p0.oscuro ? Z.b(0.03) : Z.z50),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: pc ? (p0.oscuro ? Z.b(0.06) : Z.n(0.06)) : p0.borde),
        ),
        child: cuerpo,
      ),
    );
  }

  Widget _extra(int i, Extra e) {
    final c = _ce(e);
    final p0 = Pal.de(context);
    widget.destinos.anotar('extra:$i:text', Destino(c.kText, c.fText, c.text));
    // (las aclaraciones quedan también para los presupuestos nuevos)
    void escribir(void Function() f) {
      f();
      ed.cambioAclaraciones();
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Resaltable(
            key: c.kText,
            destinos: widget.destinos,
            spec: 'extra:$i:text',
            child: Campo(
              controller: c.text,
              focusNode: c.fText,
              hint: 'Ej: Presupuesto válido por 15 días.',
              maxLineas: 6,
              teclado: TextInputType.text,
              formatos: [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]'), replacementString: ' ')],
              onChanged: (v) => escribir(() => e.text = v),
            ),
          ),
          if (c.verLink)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Campo(controller: c.link, focusNode: c.fLink, hint: 'Link (opcional)', teclado: TextInputType.url, onChanged: (v) => escribir(() => e.link = v)),
            ),
        ]),
      ),
      const SizedBox(width: 4),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: BotonIcono(Ic.enlace, size: 18, radius: 8, color: c.verLink || e.link.isNotEmpty ? p0.azul : null, tooltip: 'Link (opcional)', onTap: () {
          setState(() => c.verLink = !c.verLink);
          if (c.verLink) WidgetsBinding.instance.addPostFrameCallback((_) => c.fLink.requestFocus());
        }),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: BotonIcono(Ic.tacho, size: 18, radius: 8, color: p0.rojo400, hoverColor: p0.rojo, fondoHover: p0.oscuro ? const Color(0x1AEF4444) : const Color(0xFFFEF2F2), tooltip: 'Quitar', onTap: () => setState(() => ed.quitarExtra(e))),
      ),
    ]);
  }

  Widget _misDatos(bool dos, Widget Function(Widget, Widget) par) {
    final p0 = Pal.de(context);
    return Container(
      decoration: BoxDecoration(color: p0.tarjeta, borderRadius: BorderRadius.circular(MediaQuery.sizeOf(context).width < 768 ? 22 : 20), border: Border.all(color: p0.oscuro ? Z.b(0.07) : Z.n(0.07)), boxShadow: MediaQuery.sizeOf(context).width < 768 ? sombraSm : null),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Pulsable(
          onTap: () => setState(() => misDatosAbierto = !misDatosAbierto),
          builder: (c, h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            color: h ? p0.tarjetaHover : Colors.transparent,
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 768 ? 20 : 24),
            child: CabeceraSeccion(
              titulo: 'Mis datos',
              icono: Ic.escudo,
              subtitulo: 'Lo que sale en la columna «Electricista». Se completa una vez y queda para todos los presupuestos nuevos.',
              cola: AnimatedRotation(turns: misDatosAbierto ? 0.5 : 0, duration: const Duration(milliseconds: 220), child: Icono(Ic.abajo, size: 20, color: p0.tenue)),
            ),
          ),
        ),
        // La casilla de la matrícula: siempre a la vista (aunque Mis datos esté cerrado), porque se
        // decide presupuesto por presupuesto.
        _CasillaMatricula(editor: ed, alCargar: () => setState(() => misDatosAbierto = true)),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: !misDatosAbierto
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(children: [
                    par(_campo('me.name', 'Nombre'), _campo('me.profession', 'Profesión', hint: 'Ej: Electricista matriculado')),
                    const SizedBox(height: 16),
                    par(_campo('me.zone', 'Dirección / Zona', hint: 'Ej: CABA'), _campo('me.id', 'CUIT / DNI')),
                    const SizedBox(height: 16),
                    par(_campo('me.phone', 'Teléfono', teclado: TextInputType.phone), _campo('me.email', 'Email', teclado: TextInputType.emailAddress)),
                    const SizedBox(height: 16),
                    _campo('me.contact', 'Contacto'),
                    const SizedBox(height: 16),
                    par(_campo('me.license', 'Matrícula', hint: 'Ej: COPIME, credencial verificable'), _campo('me.licenseLink', 'Link para verificarla', hint: 'Ej: copime.org.ar/verificacion', teclado: TextInputType.url)),
                  ]),
                ),
        ),
      ]),
    );
  }
}

/// Tarjeta de sección: un cuadrito azul con su ícono, el título y (opcional) una línea que dice
/// para qué sirve; a la derecha, algo extra (un link, un contador). Borde fino, sin sombras
/// pesadas: liviana, para que lo que se escribe sea lo que resalta.
class Seccion extends StatelessWidget {
  const Seccion({super.key, required this.titulo, required this.child, this.icono, this.subtitulo, this.derecha, this.extraTitulo});
  final String titulo;
  final List<String>? icono;
  final String? subtitulo;
  final Widget child;
  final Widget? derecha, extraTitulo;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final cel = MediaQuery.sizeOf(context).width < 768;
    return Container(
      padding: EdgeInsets.all(cel ? 20 : 24),
      decoration: BoxDecoration(color: p.tarjeta, borderRadius: BorderRadius.circular(cel ? 22 : 20), border: Border.all(color: p.oscuro ? Z.b(0.07) : Z.n(0.07)), boxShadow: cel ? sombraSm : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabeceraSeccion(titulo: titulo, icono: icono, subtitulo: subtitulo, derecha: derecha, extraTitulo: extraTitulo),
        SizedBox(height: cel ? 18 : 20),
        child,
      ]),
    );
  }
}

class CabeceraSeccion extends StatelessWidget {
  const CabeceraSeccion({super.key, required this.titulo, this.icono, this.subtitulo, this.derecha, this.extraTitulo, this.cola});
  final String titulo;
  final List<String>? icono;
  final String? subtitulo;
  final Widget? derecha, extraTitulo, cola;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: p.oscuro ? const Color(0x262563EB) : const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: icono == null ? null : Icono(icono!, size: 18, color: p.azul),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(titulo, style: ts(16, w: w7, c: p.fuerte)),
            if (extraTitulo != null) ...[const SizedBox(width: 8), extraTitulo!],
            const SizedBox(width: 12),
            if (derecha != null) Expanded(child: Align(alignment: Alignment.centerRight, child: derecha!)) else const Spacer(),
          ]),
          if (subtitulo != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitulo!, style: ts(12.5, c: p.suave, h: 1.35))),
        ]),
      ),
      if (cola != null) ...[const SizedBox(width: 12), cola!],
    ]);
  }
}

/// Anillo azul que se prende un momento cuando se llega a este campo desde la vista previa.
class Resaltable extends StatelessWidget {
  const Resaltable({super.key, required this.destinos, required this.spec, required this.child, this.prefijo = false, this.radio = 12});
  final Destinos destinos;
  final String spec;
  final Widget child;
  final bool prefijo;
  final double radio;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: destinos,
        child: child,
        builder: (c, ch) {
          final si = destinos.estaResaltado(spec, prefijo: prefijo);
          return AnimatedContainer(
            duration: Duration(milliseconds: si ? 150 : 600),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(radio), boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: si ? 0.55 : 0), spreadRadius: si ? 4 : 0)]),
            child: ch,
          );
        },
      );
}

/// Botón de borde punteado («Agregar ítem», «Agregar aclaración»).
class _BotonPunteado extends StatelessWidget {
  const _BotonPunteado({required this.texto, required this.onTap, this.azul = false});
  final String texto;
  final VoidCallback onTap;
  final bool azul;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final color = azul ? p.azul : (p.oscuro ? Z.z300 : Z.z600);
    final borde = azul ? (p.oscuro ? const Color(0x4D3B82F6) : const Color(0xFF93C5FD)) : (p.oscuro ? Z.b(0.15) : Z.z300);
    return Pulsable(
      onTap: onTap,
      builder: (c, h) => CustomPaint(
        painter: _Punteado(borde, 16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: h ? (azul ? (p.oscuro ? const Color(0x1A3B82F6) : const Color(0xFFEFF6FF)) : p.hover) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icono(Ic.mas, size: 20, color: color),
            const SizedBox(width: 8),
            Text(texto, style: ts(14, w: w7, c: color)),
          ]),
        ),
      ),
    );
  }
}

class _Punteado extends CustomPainter {
  _Punteado(this.color, this.radio);
  final Color color;
  final double radio;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radio)).deflate(1);
    final path = Path()..addRRect(r);
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), pincel);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_Punteado o) => o.color != color;
}

/// SUGERENCIAS debajo de un campo (clientes e ítems ya usados). [fila] devuelve el texto
/// principal, una línea de detalle y algo a la derecha (el precio, cuántas veces). Se elige con el
/// mouse o el dedo; Enter NO elige: sigue su camino normal (Descripción → Cantidad → Precio).
class Sugerencias<T extends Object> extends StatelessWidget {
  const Sugerencias({super.key, required this.controller, required this.focusNode, required this.buscar, required this.texto, required this.fila, required this.alElegir, required this.campo});
  final TextEditingController controller;
  final FocusNode focusNode;
  final List<T> Function(String) buscar;
  final String Function(T) texto;
  final (String, String?, String?) Function(T) fila;
  final void Function(T) alElegir;
  final Widget campo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, cons) => RawAutocomplete<T>(
          textEditingController: controller,
          focusNode: focusNode,
          optionsBuilder: (v) => focusNode.hasFocus ? buscar(v.text) : <T>[],
          displayStringForOption: texto,
          onSelected: alElegir,
          fieldViewBuilder: (c, ctl, foco, enviar) => campo,
          optionsViewBuilder: (c, elegir, opciones) {
            final p = Pal.de(c);
            final resaltada = AutocompleteHighlightedOption.of(c);
            final ancho = cons.maxWidth.isFinite ? cons.maxWidth : 360.0;
            return Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  color: p.oscuro ? Z.z900 : Z.blanco,
                  elevation: 12,
                  shadowColor: Z.n(0.3),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    width: ancho,
                    constraints: const BoxConstraints(maxHeight: 280),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borde)),
                    child: ListView(padding: const EdgeInsets.all(6), shrinkWrap: true, children: [
                      Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 4), child: Text('YA USADO', style: ts(10, w: w8, c: p.tenue, ls: 1))),
                      for (final (i, o) in opciones.indexed)
                        Pulsable(
                          onTap: () => elegir(o),
                          builder: (c2, h) {
                            final (a, b, d) = fila(o);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                              decoration: BoxDecoration(color: h || i == resaltada ? p.hover : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                              child: Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w6, c: p.fuerte)),
                                    if (b != null && b.isNotEmpty) Text(b, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave)),
                                  ]),
                                ),
                                if (d != null) Padding(padding: const EdgeInsets.only(left: 10), child: Text(d, style: ts(12.5, w: w7, c: p.verde))),
                              ]),
                            );
                          },
                        ),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

/// Una sugerencia del Nombre: el contacto y una de sus direcciones (o ninguna).
class _SugCliente {
  const _SugCliente(this.c, this.d);
  final Contacto c;
  final Direccion? d;
}

/// «Mostrar mi matrícula en este presupuesto»: suma la línea «Matrícula» (con su link para
/// verificarla) a la columna «Electricista» de la hoja y del PDF. Si todavía no está cargada en
/// Mis datos, lo dice y abre Mis datos para cargarla.
class _CasillaMatricula extends StatelessWidget {
  const _CasillaMatricula({required this.editor, required this.alCargar});
  final Editor editor;
  final VoidCallback alCargar;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: editor, builder: (c, _) => _armar(c));

  Widget _armar(BuildContext context) {
    final p = Pal.de(context);
    final x = editor.actual;
    if (x == null) return const SizedBox.shrink();
    final si = x.conMatricula;
    final falta = (x.me['license'] ?? '').trim().isEmpty;
    final cel = MediaQuery.sizeOf(context).width < 768;
    return Padding(
      padding: EdgeInsets.fromLTRB(cel ? 20 : 24, 0, cel ? 20 : 24, cel ? 16 : 20),
      child: Pulsable(
        onTap: () {
          editor.ponerMatricula(!si);
          if (!si && falta) alCargar();
        },
        builder: (c, h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: si ? p.azul.withValues(alpha: p.oscuro ? 0.14 : 0.07) : (h ? p.tarjetaHover : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: si ? p.azul.withValues(alpha: 0.45) : p.borde),
          ),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: si ? p.azul : Colors.transparent, borderRadius: BorderRadius.circular(6), border: Border.all(color: si ? p.azul : p.tenue, width: 1.6)),
              child: si ? const Icono(IcG.check, size: 14, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Mostrar mi matrícula en este presupuesto', style: ts(14, w: w7, c: p.fuerte)),
                const SizedBox(height: 2),
                Text(
                  falta ? 'Todavía no está cargada: abrí Mis datos (la flecha de arriba) y completá «Matrícula» y su link para verificarla.' : (x.me['license'] ?? '').trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ts(12.5, c: falta && si ? p.ambarTexto : p.suave, h: 1.35),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
