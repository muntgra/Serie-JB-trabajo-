// =====================================================================================
//  VENTANAS DE CONTACTOS Y LUGARES FRECUENTES (☰ → Contactos frecuentes / Lugares frecuentes)
// =====================================================================================
//  La base se arma SOLA con cada presupuesto (Editor.aprender); acá se mira, se busca, se corrige,
//  se agrega a mano y se elimina. Como en el Registro de Trabajo JB:
//    · CONTACTOS: nombre, teléfono, email, CUIT/DNI, con quién tratás, notas y sus DIRECCIONES
//      (calle, altura y piso/depto, cada cosa en su lugar; un cliente puede tener varias).
//      Cada uno muestra cuántos presupuestos tiene y «Ver sus presupuestos» (la lista filtrada).
//    · LUGARES: calle y altura (aparte, en su recuadro), link de Google Maps y notas. Cada uno
//      muestra los contactos que están ahí y cuántos presupuestos se hicieron ahí.
//  Eliminar pide confirmación y no se vuelve a aprender solo (queda anotado en la base).
//  Los datos y la lógica están en lib/datos/frecuentes.dart y lib/datos/editor.dart.
//
//  AUDITORÍA dic 2026 (Javier: «en contactos ves la dirección pero no podés ir a Google Maps; el
//  número tendría que abrir WhatsApp»). Ahora, en PC y celular (lib/serie/enlaces.dart):
//    · el TELÉFONO se toca → WhatsApp / Llamar (celular) / Copiar;
//    · el MAIL se toca → escribir / copiar;
//    · cada DIRECCIÓN se toca → Google Maps (con el link del lugar si está guardado; si no, Maps
//      busca la dirección) / copiar; los lugares sin link también abren el mapa;
//    · en el formulario del lugar: «Probar» abre el link pegado, y si es un link largo de Maps
//      completa solo la calle y la altura;
//    · en Serie JB, desde la pantalla general: cuántos TRABAJOS tiene cada contacto / lugar en
//      Registro de Trabajo, con «Ver sus trabajos» y «Ver sus presupuestos» (llevan a cada
//      sección ya filtrada).
//
//  2.ª AUDITORÍA dic 2026 (Javier, mirando la pantalla general):
//    · una sola forma de abrir el mapa: el ícono 📍 de cada dirección (AZUL si el lugar tiene su
//      link guardado, GRIS si no: Maps busca la dirección); se sacó el texto «Mapa» / «Abrir
//      mapa» que hacía lo mismo;
//    · «Editar» lleva el formulario a la vista (antes, editando uno de abajo de todo, había que
//      subir a mano);
//    · cada dirección del contacto es una ficha: DETALLE corto («Oficina», «Casa»: un
//      administrador con la oficina en una calle y la casa en otra), CALLE con la lista de tus
//      lugares frecuentes (elegir uno completa calle, altura y su link), ALTURA, PISO/DEPTO y el
//      LINK de Google Maps: si la dirección es nueva, al guardar queda como lugar frecuente CON
//      su link; si ya era un lugar, cambiar el link acá lo cambia en el lugar;
//    · las notas, más grandes y sin texto de ejemplo;
//    · en los lugares, sus contactos con el detalle de esa dirección («Bratter · Oficina»).
//  Todo queda igual en Registro de Trabajo (lib/serie/frecuentes_serie.dart: el detalle viaja
//  como 'label') y en el otro aparato (sincronización).
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/editor.dart';
import '../datos/frecuentes.dart';
import '../datos/presupuesto.dart' show linkSeguro;
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/enlaces.dart';
import '../../serie/secciones.dart' show serie;
import '../../serie/movimiento.dart';

const _violeta = Color(0xFFA855F7);

/// Lo que Serie JB le agrega a estas ventanas desde la pantalla general: los trabajos de
/// Registro de Trabajo de cada contacto / lugar y cómo ir a verlos.
class TrabajosFrecuentes {
  const TrabajosFrecuentes({required this.deContacto, required this.enLugar, required this.alVer});
  final int Function(String nombre) deContacto;
  final int Function(String calle, String altura) enLugar;
  /// Va a Registro de Trabajo con ese contacto (o esa dirección) buscado.
  final void Function(String buscar) alVer;
}

/// Qué se eligió al cerrar: ver presupuestos ('p:…') o trabajos ('t:…').
Future<void> abrirContactos(BuildContext context, Editor ed, {void Function(String buscar)? alVerPresupuestos, TrabajosFrecuentes? trabajos}) async {
  final r = await abrirVentana<String>(context, cerrarAfuera: true, builder: (c) => _Contactos(editor: ed, trabajos: trabajos, conPresupuestos: alVerPresupuestos != null));
  _despues(r, alVerPresupuestos, trabajos);
}

Future<void> abrirLugares(BuildContext context, Editor ed, {void Function(String buscar)? alVerPresupuestos, TrabajosFrecuentes? trabajos}) async {
  final r = await abrirVentana<String>(context, cerrarAfuera: true, builder: (c) => _Lugares(editor: ed, trabajos: trabajos, conPresupuestos: alVerPresupuestos != null));
  _despues(r, alVerPresupuestos, trabajos);
}

void _despues(String? r, void Function(String)? alVerPresupuestos, TrabajosFrecuentes? trabajos) {
  if (r == null) return;
  if (r.startsWith('t:')) {
    trabajos?.alVer(r.substring(2));
  } else {
    alVerPresupuestos?.call(r.startsWith('p:') ? r.substring(2) : r);
  }
}

/// El ícono del mapa de una dirección: azul si el lugar tiene su link, gris si no (Maps busca la
/// dirección). Es lo único que abre el mapa en las tarjetas.
Widget _pinMapa(BuildContext context, Pal p, String calle, String altura, String link, {double size = 15}) => Tocable(
      tooltip: link.isNotEmpty ? 'Abrir en Google Maps' : 'Sin link guardado: buscar en Google Maps',
      alTocar: (pos) => menuDireccion(context, calle, altura, link: link, donde: pos),
      child: Padding(padding: const EdgeInsets.all(3), child: Icono(Ic.pin, size: size, color: link.isNotEmpty ? p.azul : p.tenue)),
    );

/// Lleva [clave] (el formulario recién abierto) a la vista, arriba (después de dibujarlo).
void _mostrarArriba(GlobalKey clave) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = clave.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  });
}

/// Una dirección en el formulario de un contacto (ver la 2.ª auditoría arriba).
class _FilaDir {
  _FilaDir([Direccion? d, String link = ''])
      : calle = TextEditingController(text: d?.calle ?? ''),
        altura = TextEditingController(text: d?.altura ?? ''),
        depto = TextEditingController(text: d?.depto ?? ''),
        detalle = TextEditingController(text: d?.detalle ?? ''),
        link = TextEditingController(text: link);
  final TextEditingController calle, altura, depto, detalle, link;
  final foco = FocusNode();
  void dispose() {
    for (final c in [calle, altura, depto, detalle, link]) {
      c.dispose();
    }
    foco.dispose();
  }
}

/// Enlace de texto azul («Ver sus presupuestos»).
Widget _enlace(Pal p, String texto, VoidCallback alTocar) => Pulsable(onTap: alTocar, builder: (bc, h) => Text(texto, style: ts(13, w: w7, c: p.azul, deco: h ? TextDecoration.underline : null)));

bool _coincide(String q, List<String> partes) {
  final ps = normalFrec(q).split(' ').where((w) => w.isNotEmpty).toList();
  if (ps.isEmpty) return true;
  final t = normalFrec(partes.join(' '));
  return ps.every(t.contains);
}

/// Etiqueta + campo.
Widget _conEtiqueta(String e, Widget campo) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Etiqueta(e, size: 11), campo]);

/// La altura en su recuadro («Nº 1460»), como en el Registro de Trabajo.
class _Altura extends StatelessWidget {
  const _Altura(this.altura);
  final String altura;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: p.oscuro ? Z.b(0.06) : Z.z100, borderRadius: BorderRadius.circular(7), border: Border.all(color: p.borde)),
      child: Text(altura.isEmpty ? 'S/N' : 'Nº $altura', style: ts(12, w: w7, c: p.medio)),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.texto, {this.icono, this.color});
  final String texto;
  final List<String>? icono;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final c = color ?? p.suave;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: p.oscuro ? 0.12 : 0.08), borderRadius: BorderRadius.circular(7), border: Border.all(color: c.withValues(alpha: 0.3))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icono != null) ...[Icono(icono!, size: 13, color: c), const SizedBox(width: 4)],
        Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, w: w7, c: c))),
      ]),
    );
  }
}

// =====================================================================================
//  CONTACTOS
// =====================================================================================

class _Contactos extends StatefulWidget {
  const _Contactos({required this.editor, this.trabajos, this.conPresupuestos = true});
  final Editor editor;
  final TrabajosFrecuentes? trabajos;
  final bool conPresupuestos;
  @override
  State<_Contactos> createState() => _ContactosState();
}

class _ContactosState extends State<_Contactos> {
  Editor get ed => widget.editor;
  final _buscar = TextEditingController();
  final _nombre = TextEditingController(), _tel = TextEditingController(), _email = TextEditingController(), _cuit = TextEditingController(), _contacto = TextEditingController(), _notas = TextEditingController();
  final _dirs = <_FilaDir>[];
  /// null = el formulario está cerrado; '' = contacto nuevo; si no, el id del que se edita.
  String? _editando;
  final _claveForm = GlobalKey();

  @override
  void initState() {
    super.initState();
    ed.addListener(_cambio);
  }

  @override
  void dispose() {
    ed.removeListener(_cambio);
    for (final c in [_buscar, _nombre, _tel, _email, _cuit, _contacto, _notas]) {
      c.dispose();
    }
    _soltarDirs();
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  void _soltarDirs() {
    for (final d in _dirs) {
      d.dispose();
    }
    _dirs.clear();
  }

  void _abrirFormulario([Contacto? c]) {
    _editando = c?.id ?? '';
    _nombre.text = c?.nombre ?? '';
    _tel.text = c?.telefono ?? '';
    _email.text = c?.email ?? '';
    _cuit.text = c?.cuit ?? '';
    _contacto.text = c?.contacto ?? '';
    _notas.text = c?.notas ?? '';
    _soltarDirs();
    for (final d in c?.direcciones ?? const <Direccion>[]) {
      _dirs.add(_FilaDir(d, ed.lugarDe(d.calle, d.altura)?.link ?? ''));
    }
    if (_dirs.isEmpty) _dirs.add(_FilaDir());
    setState(() {});
    _mostrarArriba(_claveForm);
  }

  void _cerrarFormulario() => setState(() => _editando = null);

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      await dialogo(context, 'Falta el nombre', 'El contacto necesita un nombre.');
      return;
    }
    final filas = [for (final d in _dirs) if (d.calle.text.trim().isNotEmpty) d];
    final dirs = [for (final d in filas) Direccion(calle: d.calle.text.trim(), altura: d.altura.text.trim(), depto: d.depto.text.trim(), detalle: d.detalle.text.trim())];
    final viejo = ed.contactos.where((x) => x.id == _editando).firstOrNull;
    final c = Contacto(
      id: viejo?.id,
      nombre: nombre,
      telefono: _tel.text.trim(),
      email: _email.text.trim(),
      cuit: _cuit.text.trim(),
      contacto: _contacto.text.trim(),
      notas: _notas.text.trim(),
      direcciones: dirs,
    );
    // (las direcciones nuevas también quedan como lugares frecuentes, CON su link; si ya eran un
    // lugar y se cambió el link acá, se cambia en el lugar)
    for (final f in filas) {
      final calle = f.calle.text.trim(), altura = f.altura.text.trim(), link = linkSeguro(f.link.text.trim());
      final l = ed.lugarDe(calle, altura);
      if (l == null) {
        if (altura.isNotEmpty || link.isNotEmpty) ed.guardarLugar(Lugar(calle: calle, altura: altura, link: link));
      } else if (link != l.link && (link.isNotEmpty || f.link.text.trim().isEmpty)) {
        ed.guardarLugar(Lugar(id: l.id, calle: l.calle, altura: l.altura, link: link, notas: l.notas), claveVieja: l.clave);
      }
    }
    ed.guardarContacto(c);
    _cerrarFormulario();
    if (mounted) aviso(context, viejo == null ? 'Contacto agregado' : 'Contacto actualizado');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final todos = [...ed.contactos]..sort((a, b) => normalFrec(a.nombre).compareTo(normalFrec(b.nombre)));
    final visibles = [
      for (final c in todos)
        if (_coincide(q, [c.nombre, c.telefono, c.email, c.contacto, c.notas, for (final d in c.direcciones) d.texto])) c,
    ];
    final cel = MediaQuery.sizeOf(context).width < 640;
    return MarcoVentana(
      titulo: 'Contactos frecuentes',
      icono: Ic.grupo,
      colorIcono: _violeta,
      ancho: 640,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Se arman solos con tus presupuestos: cada cliente nuevo queda acá con su teléfono y su dirección. En el presupuesto, al escribir el nombre o la dirección, te los ofrece. También los podés agregar o corregir a mano.${serie != null ? ' Son los mismos que en Registro de Trabajo: lo que cambies acá queda en los dos.' : ''}', style: ts(13, c: p.suave, h: 1.45)),
        const SizedBox(height: 14),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: _editando == null
              ? Align(alignment: Alignment.centerLeft, child: BotonCaja('Nuevo contacto', icono: Ic.mas, tipo: 'secundario', onTap: () => _abrirFormulario()))
              : KeyedSubtree(key: _claveForm, child: _formulario(p, cel)),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Text('GUARDADOS', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
          const SizedBox(width: 8),
          Text(visibles.length == todos.length ? '${todos.length}' : '${visibles.length} de ${todos.length}', style: ts(12, w: w7, c: p.tenue)),
        ]),
        const SizedBox(height: 8),
        Campo(
          controller: _buscar,
          hint: 'Buscar por nombre, teléfono, dirección o nota…',
          onChanged: (_) => setState(() {}),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Icono(IcG.search, size: 17, color: p.tenue)),
        ),
        const SizedBox(height: 12),
        if (todos.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Todavía no hay contactos. Aparecen solos al cargar presupuestos.', textAlign: TextAlign.center, style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final c in visibles) Padding(padding: const EdgeInsets.only(bottom: 10), child: _tarjeta(p, c)),
      ]),
    );
  }

  Widget _formulario(Pal p, bool cel) {
    Widget par(Widget a, Widget b) => cel ? Column(children: [a, const SizedBox(height: 10), b]) : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_editando == '' ? 'Nuevo contacto' : 'Editar contacto', style: ts(14, w: w7, c: p.medio)),
        const SizedBox(height: 12),
        par(_conEtiqueta('Nombre', Campo(controller: _nombre, hint: 'Ej: Marta Gómez', autofocus: _editando == '')), _conEtiqueta('Teléfono / WhatsApp', Campo(controller: _tel, hint: 'Ej: 11 5555-1234', teclado: TextInputType.phone))),
        const SizedBox(height: 10),
        par(_conEtiqueta('Email', Campo(controller: _email, teclado: TextInputType.emailAddress)), _conEtiqueta('CUIT / DNI', Campo(controller: _cuit))),
        const SizedBox(height: 10),
        _conEtiqueta('Con quién tratás (opcional)', Campo(controller: _contacto, hint: 'Ej: Marta y su hijo Pablo')),
        const SizedBox(height: 14),
        const Etiqueta('Direcciones', size: 11),
        Text('Si tiene varias (su casa, su oficina), una ficha por cada una. Elegí un lugar frecuente de la lista y se completan la calle, la altura y su link.', style: ts(11.5, c: p.tenue, h: 1.35)),
        const SizedBox(height: 8),
        for (final (i, d) in _dirs.indexed) Padding(padding: const EdgeInsets.only(bottom: 10), child: _fichaDireccion(p, cel, i, d)),
        Align(
          alignment: Alignment.centerLeft,
          child: Pulsable(
            onTap: () => setState(() => _dirs.add(_FilaDir())),
            builder: (c, h) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('+ Agregar otra dirección', style: ts(13, w: w7, c: p.azul, deco: h ? TextDecoration.underline : null))),
          ),
        ),
        const SizedBox(height: 10),
        _conEtiqueta('Notas (opcional)', Campo(controller: _notas, lineas: 5, maxLineas: 14, teclado: TextInputType.multiline)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BotonCaja('Cancelar', tipo: 'secundario', onTap: _cerrarFormulario),
          const SizedBox(width: 8),
          BotonCaja(_editando == '' ? 'Guardar' : 'Actualizar', onTap: _guardar),
        ]),
      ]),
    );
  }

  /// Una dirección del contacto: detalle, calle (con la lista de lugares frecuentes), altura,
  /// piso/depto y el link de Google Maps (con su 📍: azul con link, gris sin).
  Widget _fichaDireccion(Pal p, bool cel, int i, _FilaDir d) {
    final lugar = d.calle.text.trim().isEmpty ? null : ed.lugarDe(d.calle.text.trim(), d.altura.text.trim());
    final link = d.link.text.trim();
    void quitar() => setState(() {
          _dirs.removeAt(i).dispose();
          if (_dirs.isEmpty) _dirs.add(_FilaDir());
        });
    final calle = LayoutBuilder(
      builder: (lc, cons) => RawAutocomplete<Lugar>(
        textEditingController: d.calle,
        focusNode: d.foco,
        displayStringForOption: (l) => l.calle,
        optionsBuilder: (v) {
          final q = normalFrec(v.text);
          if (q.isEmpty) return const Iterable<Lugar>.empty();
          return ed.lugares.where((l) => normalFrec(l.texto).contains(q)).take(30);
        },
        onSelected: (l) => setState(() {
          d.calle.text = l.calle;
          d.altura.text = l.altura;
          d.link.text = l.link;
        }),
        fieldViewBuilder: (fc, ctrl, foco, alEnviar) => Campo(controller: ctrl, focusNode: foco, hint: 'Calle', onChanged: (_) => setState(() {})),
        optionsViewBuilder: (oc, alElegir, ops) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: p.oscuro ? Z.z900 : Z.blanco,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 240, maxWidth: cons.maxWidth.isFinite ? cons.maxWidth : 360),
              child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [
                for (final o in ops)
                  Pulsable(
                    onTap: () => alElegir(o),
                    builder: (_, h) => Container(
                      color: h ? p.hover : Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        Icono(Ic.pin, size: 14, color: o.link.isNotEmpty ? p.azul : p.tenue),
                        const SizedBox(width: 6),
                        Expanded(child: Text(o.calle, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte))),
                        const SizedBox(width: 8),
                        _Altura(o.altura),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
    final altura = SizedBox(width: cel ? 76 : 86, child: Campo(controller: d.altura, hint: 'Altura', alineacion: TextAlign.center, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11), onChanged: (_) => setState(() {})));
    final depto = SizedBox(width: cel ? 76 : 92, child: Campo(controller: d.depto, hint: 'Depto', alineacion: TextAlign.center, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11)));
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.bordeSuave)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Campo(controller: d.detalle, hint: 'Qué es (oficina, casa, local…)', formatos: [LengthLimitingTextInputFormatter(60)])),
          BotonIcono(IcG.x, size: 16, padding: 7, radius: 8, tooltip: 'Quitar esta dirección', onTap: quitar),
        ]),
        const SizedBox(height: 8),
        if (cel) ...[
          calle,
          const SizedBox(height: 8),
          Row(children: [altura, const SizedBox(width: 6), depto]),
        ] else
          Row(children: [Expanded(child: calle), const SizedBox(width: 6), altura, const SizedBox(width: 6), depto, const SizedBox(width: 34)]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Campo(
              controller: d.link,
              hint: 'Link de Google Maps (opcional)',
              teclado: TextInputType.url,
              onChanged: (v) {
                // (un link largo de Maps trae la dirección: completa la calle y la altura si faltan)
                final x = direccionDeLinkMapa(v);
                if (x != null && d.calle.text.trim().isEmpty && d.altura.text.trim().isEmpty) {
                  d.calle.text = x.$1;
                  d.altura.text = x.$2;
                }
                setState(() {});
              },
            ),
          ),
          const SizedBox(width: 4),
          BotonIcono(Ic.pin, size: 17, padding: 7, radius: 8, color: link.isNotEmpty ? p.azul : p.tenue, tooltip: link.isNotEmpty ? 'Probar el link' : 'Buscar la dirección en Google Maps', onTap: () => abrirMapa(d.calle.text, d.altura.text, link: link)),
        ]),
        if (d.calle.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 4),
            child: Text(
              lugar != null ? 'Está en tus lugares frecuentes${lugar.link.isNotEmpty ? ' (con su link)' : ''}.' : 'Es nueva: al guardar queda también en tus lugares frecuentes${link.isNotEmpty ? ', con este link' : ''}.',
              style: ts(11.5, w: w6, c: lugar != null ? p.azul : p.tenue),
            ),
          ),
      ]),
    );
  }

  Widget _tarjeta(Pal p, Contacto c) {
    final n = ed.presupuestosDe(c).length;
    final nt = widget.trabajos?.deContacto(c.nombre) ?? 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.nombre, style: ts(15.5, w: w7, c: p.fuerte)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Chip('$n ${n == 1 ? 'presupuesto' : 'presupuestos'}'),
              if (widget.trabajos != null) _Chip('$nt ${nt == 1 ? 'trabajo' : 'trabajos'}'),
              // (se tocan: WhatsApp / llamar / copiar, y escribir un mail)
              if (c.telefono.isNotEmpty)
                Tocable(tooltip: 'WhatsApp, llamar o copiar', alTocar: (d) => menuTelefono(context, c.telefono, donde: d), child: _Chip(c.telefono, icono: Ic.telefono, color: p.verde)),
              if (c.email.isNotEmpty)
                Tocable(tooltip: 'Escribir o copiar el mail', alTocar: (d) => menuMail(context, c.email, donde: d), child: _Chip(c.email, color: p.azul)),
              if (c.contacto.isNotEmpty) _Chip(c.contacto, icono: Ic.persona, color: _violeta),
              if (c.cuit.isNotEmpty) _Chip('CUIT/DNI ${c.cuit}'),
            ]),
            for (final d in c.direcciones)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                // (el 📍 abre el mapa: azul con link, gris sin; el detalle va adelante: «Oficina»)
                child: Row(children: [
                  _pinMapa(context, p, d.calle, d.altura, ed.lugarDe(d.calle, d.altura)?.link ?? '', size: 14),
                  const SizedBox(width: 4),
                  if (d.detalle.isNotEmpty) ...[
                    Flexible(flex: 0, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Text('${d.detalle}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, w: w7, c: _violeta)))),
                    const SizedBox(width: 6),
                  ],
                  Flexible(child: Text(d.calle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: w6, c: p.medio))),
                  const SizedBox(width: 6),
                  _Altura(d.altura),
                  if (d.depto.isNotEmpty) ...[const SizedBox(width: 6), Text(d.depto, style: ts(12.5, w: w6, c: p.suave))],
                ]),
              ),
            if (c.notas.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.notas.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.ambarTexto, h: 1.35))),
            if ((n > 0 && widget.conPresupuestos) || nt > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 16, runSpacing: 4, children: [
                  if (n > 0 && widget.conPresupuestos) _enlace(p, 'Ver sus presupuestos', () => Navigator.of(context).pop('p:${c.nombre}')),
                  if (nt > 0) _enlace(p, 'Ver sus trabajos', () => Navigator.of(context).pop('t:${c.nombre}')),
                ]),
              ),
          ]),
        ),
        BotonIcono(Ic.editar, size: 16, padding: 7, radius: 8, color: p.azul, tooltip: 'Editar', onTap: () => _abrirFormulario(c)),
        BotonIcono(Ic.tacho, size: 16, padding: 7, radius: 8, color: p.rojo400, hoverColor: p.rojo, tooltip: 'Eliminar', onTap: () async {
          if (await confirmar(context, 'Eliminar contacto', '«${c.nombre}» sale de los contactos frecuentes y no se vuelve a agregar solo. Sus presupuestos NO se tocan.')) ed.eliminarContacto(c);
        }),
      ]),
    );
  }
}

// =====================================================================================
//  LUGARES
// =====================================================================================

class _Lugares extends StatefulWidget {
  const _Lugares({required this.editor, this.trabajos, this.conPresupuestos = true});
  final Editor editor;
  final TrabajosFrecuentes? trabajos;
  final bool conPresupuestos;
  @override
  State<_Lugares> createState() => _LugaresState();
}

class _LugaresState extends State<_Lugares> {
  Editor get ed => widget.editor;
  final _buscar = TextEditingController();
  final _calle = TextEditingController(), _altura = TextEditingController(), _link = TextEditingController(), _notas = TextEditingController();
  String? _editando;
  final _claveForm = GlobalKey();

  @override
  void initState() {
    super.initState();
    ed.addListener(_cambio);
  }

  @override
  void dispose() {
    ed.removeListener(_cambio);
    for (final c in [_buscar, _calle, _altura, _link, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  void _abrirFormulario([Lugar? l]) {
    _editando = l?.id ?? '';
    _calle.text = l?.calle ?? '';
    _altura.text = l?.altura ?? '';
    _link.text = l?.link ?? '';
    _notas.text = l?.notas ?? '';
    setState(() {});
    _mostrarArriba(_claveForm);
  }

  Future<void> _guardar() async {
    final calle = _calle.text.trim(), altura = _altura.text.trim();
    if (calle.isEmpty || altura.isEmpty) {
      await dialogo(context, 'Faltan datos', 'El lugar necesita la calle y la altura (cada una en su campo).');
      return;
    }
    final viejo = ed.lugares.where((x) => x.id == _editando).firstOrNull;
    final otro = ed.lugarDe(calle, altura);
    if (otro != null && otro.id != viejo?.id) {
      await dialogo(context, 'Ya está', '«${otro.texto}» ya está en tus lugares frecuentes.');
      return;
    }
    ed.guardarLugar(Lugar(id: viejo?.id, calle: calle, altura: altura, link: _link.text.trim(), notas: _notas.text.trim()), claveVieja: viejo?.clave);
    setState(() => _editando = null);
    if (mounted) aviso(context, viejo == null ? 'Lugar agregado' : 'Lugar actualizado');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final todos = [...ed.lugares]..sort((a, b) => normalFrec(a.texto).compareTo(normalFrec(b.texto)));
    final visibles = [
      for (final l in todos)
        if (_coincide(q, [l.texto, l.notas, for (final c in ed.contactosEn(l)) c.nombre])) l,
    ];
    final cel = MediaQuery.sizeOf(context).width < 640;
    return MarcoVentana(
      titulo: 'Lugares frecuentes',
      icono: Ic.pin,
      colorIcono: const Color(0xFF3B82F6),
      ancho: 640,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Las direcciones donde trabajaste, con su link de Google Maps. Se arman solas con tus presupuestos; en el presupuesto, al escribir la dirección, te las ofrece (y después, los clientes de ese lugar).${serie != null ? ' Son los mismos que en Registro de Trabajo: lo que cambies acá queda en los dos.' : ''}', style: ts(13, c: p.suave, h: 1.45)),
        const SizedBox(height: 14),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: _editando == null
              ? Align(alignment: Alignment.centerLeft, child: BotonCaja('Nuevo lugar', icono: Ic.mas, tipo: 'secundario', onTap: () => _abrirFormulario()))
              : Container(
                  key: _claveForm,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(_editando == '' ? 'Nuevo lugar' : 'Editar lugar', style: ts(14, w: w7, c: p.medio)),
                    const SizedBox(height: 12),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: _conEtiqueta('Calle', Campo(controller: _calle, hint: 'Ej: Ecuador', autofocus: _editando == ''))),
                      const SizedBox(width: 10),
                      SizedBox(width: cel ? 90 : 120, child: _conEtiqueta('Altura', Campo(controller: _altura, hint: '1460', alineacion: TextAlign.center))),
                    ]),
                    const SizedBox(height: 10),
                    _conEtiqueta(
                      'Link de Google Maps (opcional)',
                      Row(children: [
                        Expanded(
                          child: Campo(
                            controller: _link,
                            hint: 'Pegá el enlace acá',
                            teclado: TextInputType.url,
                            // (un link largo de Maps trae la dirección: completa la calle y la altura si faltan)
                            onChanged: (v) {
                              final d = direccionDeLinkMapa(v);
                              if (d != null && _calle.text.trim().isEmpty && _altura.text.trim().isEmpty) {
                                _calle.text = d.$1;
                                _altura.text = d.$2;
                              }
                              setState(() {});
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        BotonIcono(Ic.pin, size: 18, padding: 9, radius: 10, color: _link.text.trim().isNotEmpty ? p.azul : p.tenue, tooltip: _link.text.trim().isNotEmpty ? 'Probar el link' : 'Buscar la dirección en Google Maps', onTap: () => abrirMapa(_calle.text, _altura.text, link: _link.text)),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    _conEtiqueta('Notas (opcional)', Campo(controller: _notas, lineas: 5, maxLineas: 14, teclado: TextInputType.multiline)),
                    const SizedBox(height: 14),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      BotonCaja('Cancelar', tipo: 'secundario', onTap: () => setState(() => _editando = null)),
                      const SizedBox(width: 8),
                      BotonCaja(_editando == '' ? 'Guardar' : 'Actualizar', onTap: _guardar),
                    ]),
                  ]),
                ),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Text('GUARDADOS', style: ts(12, w: w7, c: p.suave, ls: 0.6)),
          const SizedBox(width: 8),
          Text(visibles.length == todos.length ? '${todos.length}' : '${visibles.length} de ${todos.length}', style: ts(12, w: w7, c: p.tenue)),
        ]),
        const SizedBox(height: 8),
        Campo(
          controller: _buscar,
          hint: 'Buscar por calle, altura, cliente o nota…',
          onChanged: (_) => setState(() {}),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Icono(IcG.search, size: 17, color: p.tenue)),
        ),
        const SizedBox(height: 12),
        if (todos.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Todavía no hay lugares. Aparecen solos al cargar presupuestos.', textAlign: TextAlign.center, style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final l in visibles) Padding(padding: const EdgeInsets.only(bottom: 10), child: _tarjeta(p, l)),
      ]),
    );
  }

  Widget _tarjeta(Pal p, Lugar l) {
    final quienes = ed.contactosEn(l);
    final n = ed.presupuestosEn(l).length;
    final nt = widget.trabajos?.enLugar(l.calle, l.altura) ?? 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF151517) : Z.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave), boxShadow: sombraSm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _pinMapa(context, p, l.calle, l.altura, l.link, size: 17),
              const SizedBox(width: 4),
              Flexible(child: Text(l.calle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, w: w7, c: p.fuerte))),
              const SizedBox(width: 8),
              _Altura(l.altura),
            ]),
            const SizedBox(height: 7),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Chip('$n ${n == 1 ? 'presupuesto' : 'presupuestos'}'),
              if (widget.trabajos != null) _Chip('$nt ${nt == 1 ? 'trabajo' : 'trabajos'}'),
              // (los contactos de ahí: un toque a su teléfono)
              for (final c in quienes)
                Builder(builder: (_) {
                  // (con el detalle de ESTA dirección para ese contacto: «Bratter · Oficina»)
                  final det = c.direcciones.where((d) => d.clave == l.clave && d.detalle.isNotEmpty).firstOrNull?.detalle;
                  final texto = det == null ? c.nombre : '${c.nombre} · $det';
                  return c.telefono.isEmpty
                      ? _Chip(texto, icono: Ic.persona, color: _violeta)
                      : Tocable(tooltip: '${c.telefono}: WhatsApp, llamar o copiar', alTocar: (d) => menuTelefono(context, c.telefono, donde: d), child: _Chip(texto, icono: Ic.telefono, color: _violeta));
                }),
            ]),
            if (l.notas.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(l.notas.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.ambarTexto, h: 1.35))),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 16, runSpacing: 4, children: [
                if (n > 0 && widget.conPresupuestos) _enlace(p, 'Ver sus presupuestos', () => Navigator.of(context).pop('p:${l.texto}')),
                if (nt > 0) _enlace(p, 'Ver sus trabajos', () => Navigator.of(context).pop('t:${l.calle} ${l.altura}'.trim())),
              ]),
            ),
          ]),
        ),
        BotonIcono(Ic.editar, size: 16, padding: 7, radius: 8, color: p.azul, tooltip: 'Editar', onTap: () => _abrirFormulario(l)),
        BotonIcono(Ic.tacho, size: 16, padding: 7, radius: 8, color: p.rojo400, hoverColor: p.rojo, tooltip: 'Eliminar', onTap: () async {
          if (await confirmar(context, 'Eliminar lugar', '«${l.texto}» sale de los lugares frecuentes y no se vuelve a agregar solo. Los presupuestos y los contactos NO se tocan.')) ed.eliminarLugar(l);
        }),
      ]),
    );
  }
}
