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
//
//  3.ª AUDITORÍA dic 2026 — UNA SOLA VENTANA PARA TODA SERIE JB (lib/serie/ventanas_frecuentes.
//  dart): Trabajo, Presupuestos, el Calendario y la pantalla general abren ESTA. Para eso:
//    · CONTACTOS: «Título o puesto» (Encargado, Administrador…), «Nombre» y «Apellido» en campos
//      separados; el nombre completo sigue siendo «(Encargado) Walter Pérez» (ver partesNombre en
//      lib/presupuestos/datos/frecuentes.dart). Los títulos que ya usaste aparecen como atajos.
//      A–Z ordena por el NOMBRE (no por el paréntesis) y las iniciales salen del nombre; el título
//      se ve como etiqueta violeta. Si ya hay otro contacto con ese nombre, avisa antes de guardar.
//    · LUGARES (con Trabajo): ESQUINA y ENTORNOS de Trabajo en el formulario; en la ficha, los
//      entornos como puntos de color que se tocan para marcar / desmarcar (como en la de Trabajo).
//    · Comodidad: Ctrl+Enter o Ctrl+S guarda, Esc cancela la edición; al guardar queda desplegado.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/editor.dart';
import '../datos/frecuentes.dart';
import '../datos/presupuesto.dart' show linkSeguro;
import 'estilo.dart';
import 'iconos.dart';
import '../../serie/enlaces.dart';
import '../../serie/secciones.dart' show serie, esCelular;
import '../../serie/movimiento.dart';

const _violeta = Color(0xFFA855F7);

/// Lo que Serie JB le agrega a estas ventanas desde la pantalla general: los trabajos de
/// Registro de Trabajo de cada contacto / lugar y cómo ir a verlos.
class TrabajosFrecuentes {
  const TrabajosFrecuentes({required this.deContacto, required this.enLugar, required this.alVer, this.lugares});
  final int Function(String nombre) deContacto;
  final int Function(String calle, String altura) enLugar;
  /// Va a Registro de Trabajo con ese contacto (o esa dirección) buscado.
  final void Function(String buscar) alVer;
  /// La esquina y los entornos de los lugares (solo los tiene Trabajo). null: no se muestran.
  final LugaresTrabajo? lugares;
}

/// Lo que solo tienen los lugares de Registro de Trabajo: la ESQUINA (allá va aparte; acá la calle
/// es «Calle y Esquina») y los ENTORNOS (de qué jefe / cliente es el lugar). Lo arma
/// lib/serie/ventanas_frecuentes.dart.
class LugaresTrabajo {
  const LugaresTrabajo({required this.entornos, required this.de, required this.guardar, required this.alternar});
  /// Los entornos de Trabajo con su color.
  final List<(String, Color)> Function() entornos;
  /// La calle sola, la esquina y los entornos del lugar en Trabajo (por la calle completa y la
  /// altura de acá). null si Trabajo todavía no lo tiene.
  final ({String calle, String esquina, List<String> entornos})? Function(String calle, String altura) de;
  /// Después de guardar el lugar acá: separa la esquina y marca los entornos en Trabajo.
  final void Function({required String calleCompleta, required String altura, required String calle, required String esquina, required List<String> entornos}) guardar;
  /// Marca / desmarca un entorno (el punto de color de la ficha).
  final void Function(String calle, String altura, String entorno) alternar;
}

/// Guardar con Ctrl+Enter / Ctrl+S y cancelar con Esc mientras se edita (formularios de acá).
Widget _atajos({required Widget child, required VoidCallback guardar, required VoidCallback cancelar}) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): guardar,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, control: true): guardar,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): guardar,
        const SingleActivator(LogicalKeyboardKey.escape): cancelar,
      },
      child: child,
    );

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
  /// [_nombre]: el nombre de pila (sin título ni apellido: ver partesNombre).
  final _titulo = TextEditingController(), _nombre = TextEditingController(), _apellido = TextEditingController(), _tel = TextEditingController(), _email = TextEditingController(), _cuit = TextEditingController(), _contacto = TextEditingController(), _notas = TextEditingController();
  final _dirs = <_FilaDir>[];
  /// null = el formulario está cerrado; '' = contacto nuevo; si no, el id del que se edita.
  String? _editando;
  /// El contacto desplegado (con todo a la vista).
  String? _abierto;
  _Orden _orden = _Orden.alfabetico;
  final _claveForm = GlobalKey();

  @override
  void initState() {
    super.initState();
    ed.addListener(_cambio);
  }

  @override
  void dispose() {
    ed.removeListener(_cambio);
    for (final c in [_buscar, _titulo, _nombre, _apellido, _tel, _email, _cuit, _contacto, _notas]) {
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
    final partes = c?.partes;
    _titulo.text = partes?.titulo ?? '';
    _nombre.text = partes?.nombre ?? '';
    _apellido.text = partes?.apellido ?? '';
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
    // (uno nuevo se escribe arriba; uno existente se edita EN SU LUGAR de la lista)
    _mostrarArriba(_claveForm);
  }

  void _cerrarFormulario() => setState(() => _editando = null);

  Future<void> _guardar() async {
    final nombre = componerNombre(_titulo.text, _nombre.text, _apellido.text);
    if (_nombre.text.trim().isEmpty && _apellido.text.trim().isEmpty) {
      await dialogo(context, 'Falta el nombre', 'El contacto necesita un nombre (o al menos el apellido).');
      return;
    }
    // (un contacto por nombre en toda Serie JB: si ya hay otro igual, se avisa en vez de juntarlos
    // sin querer)
    final igual = ed.contactos.where((x) => x.id != _editando && normalFrec(x.nombre) == normalFrec(nombre)).firstOrNull;
    if (igual != null) {
      await dialogo(context, 'Ya hay un contacto así', '«${igual.nombre}» ya está en tus contactos. Cambiá el nombre (o el título) o editá ese.');
      return;
    }
    final filas = [for (final d in _dirs) if (d.calle.text.trim().isNotEmpty) d];
    final dirs = [for (final d in filas) Direccion(calle: d.calle.text.trim(), altura: d.altura.text.trim(), depto: d.depto.text.trim(), detalle: d.detalle.text.trim())];
    final viejo = ed.contactos.where((x) => x.id == _editando).firstOrNull;
    final c = Contacto(
      id: viejo?.id,
      nombre: nombre,
      apellido: _apellido.text.trim().replaceAll(RegExp(r'\s+'), ' '),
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
    _abierto = c.id; // queda abierto, para ver cómo quedó
    _cerrarFormulario();
    if (mounted) aviso(context, viejo == null ? 'Contacto agregado' : 'Contacto actualizado');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final usos = {for (final c in ed.contactos) c.id: ed.presupuestosDe(c).length + (widget.trabajos?.deContacto(c.nombre) ?? 0)};
    final todos = [...ed.contactos]..sort((a, b) => switch (_orden) {
          // (A–Z por el nombre, no por el título entre paréntesis)
          _Orden.alfabetico => normalFrec(a.sinTitulo).compareTo(normalFrec(b.sinTitulo)),
          _Orden.masUsados => usos[b.id]!.compareTo(usos[a.id]!) != 0 ? usos[b.id]!.compareTo(usos[a.id]!) : normalFrec(a.sinTitulo).compareTo(normalFrec(b.sinTitulo)),
          _Orden.recientes => b.modificado.compareTo(a.modificado),
        });
    final visibles = [
      for (final c in todos)
        if (_coincide(q, [c.nombre, c.telefono, c.email, c.contacto, c.cuit, c.notas, for (final d in c.direcciones) '${d.texto} ${d.detalle}'])) c,
    ];
    final cel = MediaQuery.sizeOf(context).width < 640;
    final letras = _orden == _Orden.alfabetico && q.trim().isEmpty && todos.length > 8;
    return MarcoVentana(
      titulo: 'Contactos',
      icono: Ic.grupo,
      colorIcono: _violeta,
      ancho: 680,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Tus clientes y la gente con la que trabajás. Se arman solos ${serie != null ? 'con tus presupuestos y tus jornadas' : 'con tus presupuestos'}; tocá uno para ver todo, llamarlo o editarlo.', style: ts(13, c: p.suave, h: 1.45)),
        const SizedBox(height: 14),
        // buscar + nuevo
        Row(children: [
          Expanded(
            child: Campo(
              controller: _buscar,
              hint: cel ? 'Buscar…' : 'Buscar por nombre, teléfono, dirección o nota…',
              onChanged: (_) => setState(() {}),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
              prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Icono(IcG.search, size: 17, color: p.tenue)),
            ),
          ),
          const SizedBox(width: 8),
          BotonCaja(cel ? 'Nuevo' : 'Nuevo contacto', icono: Ic.mas, onTap: _editando == '' ? null : () => _abrirFormulario()),
        ]),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: _editando == ''
              ? Padding(padding: const EdgeInsets.only(top: 12), child: KeyedSubtree(key: _claveForm, child: _formulario(p, cel)))
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _chipsOrden(p, _orden, (o) => setState(() => _orden = o))),
          Text(visibles.length == todos.length ? '${todos.length}' : '${visibles.length} de ${todos.length}', style: ts(12, w: w7, c: p.tenue)),
        ]),
        const SizedBox(height: 10),
        if (todos.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Todavía no hay contactos. Aparecen solos al cargar presupuestos, o agregalos con «Nuevo».', textAlign: TextAlign.center, style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final (k, c) in visibles.indexed) ...[
            if (letras && (k == 0 || _inicial(visibles[k - 1].sinTitulo) != _inicial(c.sinTitulo))) _letra(p, _inicial(c.sinTitulo)),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _editando == c.id ? KeyedSubtree(key: _claveForm, child: _formulario(p, cel)) : _ficha(p, c, cel),
            ),
          ],
      ]),
    );
  }

  Widget _formulario(Pal p, bool cel) {
    Widget par(Widget a, Widget b) => cel ? Column(children: [a, const SizedBox(height: 10), b]) : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
    // título / puesto · nombre · apellido (ver partesNombre) y cómo va a quedar escrito
    final titulo = _conEtiqueta('Título o puesto (opcional)', Campo(controller: _titulo, hint: 'Ej: Encargado', formatos: [LengthLimitingTextInputFormatter(60)], onChanged: (_) => setState(() {})));
    final nombre = _conEtiqueta('Nombre', Campo(controller: _nombre, hint: 'Ej: Walter', autofocus: _editando == '', onChanged: (_) => setState(() {})));
    final apellido = _conEtiqueta('Apellido (opcional)', Campo(controller: _apellido, hint: 'Ej: Gómez', onChanged: (_) => setState(() {})));
    final queda = componerNombre(_titulo.text, _nombre.text, _apellido.text);
    // los títulos que ya usás, del más usado al menos (atajos para no escribirlos cada vez)
    final usados = <String, int>{};
    for (final x in ed.contactos) {
      final t = x.titulo;
      if (t.isNotEmpty) usados[t] = (usados[t] ?? 0) + 1;
    }
    final titulos = (usados.keys.toList()..sort((a, b) => usados[b]!.compareTo(usados[a]!))).take(10).toList();
    return _atajos(
      guardar: _guardar,
      cancelar: _cerrarFormulario,
      child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0x8018181B) : Z.z100, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_editando == '' ? 'Nuevo contacto' : 'Editar contacto', style: ts(14, w: w7, c: p.medio)),
        const SizedBox(height: 12),
        if (cel) ...[
          nombre,
          const SizedBox(height: 10),
          apellido,
          const SizedBox(height: 10),
          titulo,
        ] else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 5, child: nombre), const SizedBox(width: 12), Expanded(flex: 5, child: apellido), const SizedBox(width: 12), Expanded(flex: 4, child: titulo)]),
        if (titulos.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in titulos)
              Pulsable(
                onTap: () => setState(() => _titulo.text = normalFrec(_titulo.text) == normalFrec(t) ? '' : t),
                tooltip: normalFrec(_titulo.text) == normalFrec(t) ? 'Sacar el título' : 'Poner «$t» como título',
                builder: (c, h) => _Chip(t, color: normalFrec(_titulo.text) == normalFrec(t) ? _violeta : (h ? p.azul : p.tenue)),
              ),
          ]),
        ],
        if (queda.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [TextSpan(text: 'Va a quedar: ', style: ts(12, c: p.tenue)), TextSpan(text: queda, style: ts(12.5, w: w7, c: p.medio))])),
        ],
        const SizedBox(height: 12),
        _conEtiqueta('Teléfono / WhatsApp', Campo(controller: _tel, hint: 'Ej: 11 5555-1234', teclado: TextInputType.phone)),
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
        Row(children: [
          if (!cel) Expanded(child: Text('Ctrl+Enter guarda · Esc cancela', style: ts(11.5, c: p.tenue))) else const Spacer(),
          BotonCaja('Cancelar', tipo: 'secundario', onTap: _cerrarFormulario),
          const SizedBox(width: 8),
          BotonCaja(_editando == '' ? 'Guardar' : 'Actualizar', onTap: _guardar),
        ]),
      ]),
      ),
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

  /// Un contacto: PLEGADO muestra lo justo (iniciales, nombre, teléfono y su primera dirección);
  /// tocándolo se DESPLIEGA con todo: botones grandes para WhatsApp / llamar / mail, cada dato
  /// con su nombre, todas sus direcciones (cada una abre el mapa), las notas completas, ir a sus
  /// presupuestos y trabajos, y Editar / Eliminar con texto (antes eran dos iconitos sueltos).
  Widget _ficha(Pal p, Contacto c, bool cel) {
    final n = ed.presupuestosDe(c).length;
    final nt = widget.trabajos?.deContacto(c.nombre) ?? 0;
    final abierta = _abierto == c.id;
    final primera = c.direcciones.isEmpty ? '' : c.direcciones.first.texto;
    final resumen = [
      if (c.telefono.isNotEmpty) c.telefono,
      if (primera.isNotEmpty) c.direcciones.length > 1 ? '$primera (+${c.direcciones.length - 1})' : primera,
    ].join('  ·  ');
    final titulo = c.titulo;
    final cabeza = Row(children: [
      _Avatar(texto: c.sinTitulo, color: _violeta),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // el nombre y, al lado, el título como etiqueta («Walter  [Encargado]»)
          Row(children: [
            Flexible(child: Text(c.sinTitulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, w: w7, c: p.fuerte))),
            if (titulo.isNotEmpty) ...[const SizedBox(width: 8), Flexible(child: _Chip(titulo, color: _violeta))],
          ]),
          const SizedBox(height: 2),
          Text(resumen.isEmpty ? 'Sin teléfono ni dirección' : resumen, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
        ]),
      ),
      if (!cel && n + nt > 0) ...[const SizedBox(width: 8), _Chip([if (n > 0) '$n presup.', if (nt > 0) '$nt trab.'].join(' · '))],
      const SizedBox(width: 6),
      AnimatedRotation(turns: abierta ? 0.5 : 0, duration: const Duration(milliseconds: 220), child: Icono(IcG.down, size: 18, color: abierta ? p.azul : p.tenue)),
    ]);
    Widget cuerpo() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (c.telefono.isNotEmpty || c.email.isNotEmpty) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c.telefono.isNotEmpty && numeroWhatsApp(c.telefono) != null) BotonCaja('WhatsApp', icono: Ic.telefono, tipo: 'verde', onTap: () => abrirWhatsApp(c.telefono)),
              if (c.telefono.isNotEmpty) BotonCaja(esCelular ? 'Llamar / copiar' : 'Copiar teléfono', tipo: 'secundario', onTap: () => menuTelefono(context, c.telefono)),
              if (c.email.isNotEmpty) BotonCaja('Mail', tipo: 'secundario', onTap: () => menuMail(context, c.email)),
            ]),
            const SizedBox(height: 12),
          ],
          if (c.telefono.isNotEmpty) _dato(p, 'Teléfono', c.telefono),
          if (c.email.isNotEmpty) _dato(p, 'Email', c.email),
          if (c.cuit.isNotEmpty) _dato(p, 'CUIT / DNI', c.cuit),
          if (c.contacto.isNotEmpty) _dato(p, 'Con quién tratás', c.contacto),
          if (c.direcciones.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(c.direcciones.length == 1 ? 'DIRECCIÓN' : 'DIRECCIONES (${c.direcciones.length})', style: ts(11, w: w7, c: p.tenue, ls: 0.5)),
            const SizedBox(height: 4),
            for (final d in c.direcciones)
              Tocable(
                tooltip: 'Abrir en Google Maps o copiar',
                alTocar: (pos) => menuDireccion(context, d.calle, d.altura, link: ed.lugarDe(d.calle, d.altura)?.link ?? '', donde: pos),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Icono(Ic.pin, size: 16, color: (ed.lugarDe(d.calle, d.altura)?.link ?? '').isNotEmpty ? p.azul : p.tenue),
                    const SizedBox(width: 6),
                    if (d.detalle.isNotEmpty) ...[
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Text('${d.detalle}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: w7, c: _violeta))),
                      const SizedBox(width: 6),
                    ],
                    Flexible(child: Text(d.calle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w6, c: p.medio))),
                    const SizedBox(width: 6),
                    _Altura(d.altura),
                    if (d.depto.isNotEmpty) ...[const SizedBox(width: 6), Text(d.depto, style: ts(12.5, w: w6, c: p.suave))],
                  ]),
                ),
              ),
          ],
          if (c.notas.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _notasCaja(p, c.notas.trim()),
          ],
          if ((n > 0 && widget.conPresupuestos) || nt > 0) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (n > 0 && widget.conPresupuestos) BotonCaja('Ver sus presupuestos ($n)', tipo: 'secundario', onTap: () => Navigator.of(context).pop('p:${c.nombre}')),
              if (nt > 0) BotonCaja('Ver sus trabajos ($nt)', tipo: 'secundario', onTap: () => Navigator.of(context).pop('t:${c.nombre}')),
            ]),
          ],
          const SizedBox(height: 12),
          Container(height: 1, color: p.bordeSuave),
          const SizedBox(height: 10),
          Row(children: [
            BotonCaja('Editar', icono: Ic.editar, tipo: 'azul', onTap: () => _abrirFormulario(c)),
            const Spacer(),
            BotonCaja('Eliminar', icono: Ic.tacho, tipo: 'secundario', onTap: () async {
              if (await confirmar(context, 'Eliminar contacto', '«${c.nombre}» sale de los contactos y no se vuelve a agregar solo. Sus presupuestos y trabajos NO se tocan.')) ed.eliminarContacto(c);
            }),
          ]),
        ]);
    return _Ficha(abierta: abierta, alTocar: () => setState(() => _abierto = abierta ? null : c.id), cabeza: cabeza, cuerpo: cuerpo);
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
  final _calle = TextEditingController(), _esquina = TextEditingController(), _altura = TextEditingController(), _link = TextEditingController(), _notas = TextEditingController();
  /// Los entornos de Trabajo marcados en el formulario (solo con Trabajo: [LugaresTrabajo]).
  final _entornos = <String>{};
  LugaresTrabajo? get _lt => widget.trabajos?.lugares;
  String? _editando;
  /// El lugar desplegado.
  String? _abierto;
  _Orden _orden = _Orden.alfabetico;
  final _claveForm = GlobalKey();

  @override
  void initState() {
    super.initState();
    ed.addListener(_cambio);
  }

  @override
  void dispose() {
    ed.removeListener(_cambio);
    for (final c in [_buscar, _calle, _esquina, _altura, _link, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  void _abrirFormulario([Lugar? l]) {
    _editando = l?.id ?? '';
    // (con Trabajo: la calle y la esquina por separado, como las tiene allá, y sus entornos)
    final t = l == null ? null : _lt?.de(l.calle, l.altura);
    final conEsquina = t != null && t.esquina.isNotEmpty && normalFrec('${t.calle} y ${t.esquina}') == normalFrec(l!.calle);
    _calle.text = conEsquina ? t.calle : (l?.calle ?? '');
    _esquina.text = conEsquina ? t.esquina : '';
    _entornos
      ..clear()
      ..addAll(t?.entornos ?? const []);
    _altura.text = l?.altura ?? '';
    _link.text = l?.link ?? '';
    _notas.text = l?.notas ?? '';
    setState(() {});
    _mostrarArriba(_claveForm);
  }

  Future<void> _guardar() async {
    final soloCalle = _calle.text.trim(), esquina = _lt == null ? '' : _esquina.text.trim();
    // (la esquina, como en Trabajo: «Córdoba y Medrano»)
    final calle = esquina.isEmpty ? soloCalle : '$soloCalle y $esquina';
    final altura = _altura.text.trim();
    if (soloCalle.isEmpty || altura.isEmpty) {
      await dialogo(context, 'Faltan datos', 'El lugar necesita la calle y la altura (cada una en su campo).');
      return;
    }
    final viejo = ed.lugares.where((x) => x.id == _editando).firstOrNull;
    final otro = ed.lugarDe(calle, altura);
    if (otro != null && otro.id != viejo?.id) {
      await dialogo(context, 'Ya está', '«${otro.texto}» ya está en tus lugares frecuentes.');
      return;
    }
    final nuevo = Lugar(id: viejo?.id, calle: calle, altura: altura, link: _link.text.trim(), notas: _notas.text.trim());
    ed.guardarLugar(nuevo, claveVieja: viejo?.clave);
    // (lo que solo tiene Trabajo: la esquina aparte y los entornos)
    _lt?.guardar(calleCompleta: calle, altura: altura, calle: soloCalle, esquina: esquina, entornos: _entornos.toList());
    setState(() {
      _editando = null;
      _abierto = nuevo.id; // queda abierto, para ver cómo quedó
    });
    if (mounted) aviso(context, viejo == null ? 'Lugar agregado' : 'Lugar actualizado');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final q = _buscar.text;
    final usos = {for (final l in ed.lugares) l.id: ed.presupuestosEn(l).length + (widget.trabajos?.enLugar(l.calle, l.altura) ?? 0)};
    final todos = [...ed.lugares]..sort((a, b) => switch (_orden) {
          _Orden.alfabetico => normalFrec(a.texto).compareTo(normalFrec(b.texto)),
          _Orden.masUsados => usos[b.id]!.compareTo(usos[a.id]!) != 0 ? usos[b.id]!.compareTo(usos[a.id]!) : normalFrec(a.texto).compareTo(normalFrec(b.texto)),
          _Orden.recientes => b.modificado.compareTo(a.modificado),
        });
    final visibles = [
      for (final l in todos)
        if (_coincide(q, [l.texto, l.notas, for (final c in ed.contactosEn(l)) c.nombre, ...?_lt?.de(l.calle, l.altura)?.entornos])) l,
    ];
    final cel = MediaQuery.sizeOf(context).width < 640;
    final letras = _orden == _Orden.alfabetico && q.trim().isEmpty && todos.length > 8;
    return MarcoVentana(
      titulo: 'Lugares frecuentes',
      icono: Ic.pin,
      colorIcono: const Color(0xFF3B82F6),
      ancho: 680,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Las direcciones donde trabajás, con su link de Google Maps. Se arman solas ${serie != null ? 'con tus presupuestos y tus jornadas' : 'con tus presupuestos'}; tocá uno para ver quién está ahí, abrir el mapa o editarlo.', style: ts(13, c: p.suave, h: 1.45)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Campo(
              controller: _buscar,
              hint: cel ? 'Buscar…' : 'Buscar por calle, altura, cliente o nota…',
              onChanged: (_) => setState(() {}),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
              prefijo: Padding(padding: const EdgeInsets.only(left: 14), child: Icono(IcG.search, size: 17, color: p.tenue)),
            ),
          ),
          const SizedBox(width: 8),
          BotonCaja(cel ? 'Nuevo' : 'Nuevo lugar', icono: Ic.mas, onTap: _editando == '' ? null : () => _abrirFormulario()),
        ]),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: _editando == ''
              ? Padding(padding: const EdgeInsets.only(top: 12), child: KeyedSubtree(key: _claveForm, child: _formulario(p, cel)))
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _chipsOrden(p, _orden, (o) => setState(() => _orden = o))),
          Text(visibles.length == todos.length ? '${todos.length}' : '${visibles.length} de ${todos.length}', style: ts(12, w: w7, c: p.tenue)),
        ]),
        const SizedBox(height: 10),
        if (todos.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Todavía no hay lugares. Aparecen solos al cargar presupuestos, o agregalos con «Nuevo».', textAlign: TextAlign.center, style: ts(14, c: p.tenue))))
        else if (visibles.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('Nada coincide con «${q.trim()}».', style: ts(14, c: p.tenue))))
        else
          for (final (k, l) in visibles.indexed) ...[
            if (letras && (k == 0 || _inicial(visibles[k - 1].calle) != _inicial(l.calle))) _letra(p, _inicial(l.calle)),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _editando == l.id ? KeyedSubtree(key: _claveForm, child: _formulario(p, cel)) : _ficha(p, l, cel),
            ),
          ],
      ]),
    );
  }

  Widget _formulario(Pal p, bool cel) {
    final lt = _lt;
    final entornos = lt?.entornos() ?? const <(String, Color)>[];
    return _atajos(
      guardar: _guardar,
      cancelar: () => setState(() => _editando = null),
      child: Container(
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
                    if (lt != null) ...[
                      const SizedBox(height: 10),
                      _conEtiqueta('Esquina (opcional)', Campo(controller: _esquina, hint: 'Ej: Córdoba')),
                    ],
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
                    if (entornos.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Etiqueta('Entornos de Trabajo (tocá para marcar)', size: 11),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final (e, color) in entornos) _ChipEntorno(nombre: e, color: color, marcado: _entornos.contains(e), alTocar: () => setState(() => _entornos.contains(e) ? _entornos.remove(e) : _entornos.add(e))),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    _conEtiqueta('Notas (opcional)', Campo(controller: _notas, lineas: 5, maxLineas: 14, teclado: TextInputType.multiline)),
                    const SizedBox(height: 14),
                    Row(children: [
                      if (!cel) Expanded(child: Text('Ctrl+Enter guarda · Esc cancela', style: ts(11.5, c: p.tenue))) else const Spacer(),
                      BotonCaja('Cancelar', tipo: 'secundario', onTap: () => setState(() => _editando = null)),
                      const SizedBox(width: 8),
                      BotonCaja(_editando == '' ? 'Guardar' : 'Actualizar', onTap: _guardar),
                    ]),
                  ]),
                ),
    );
  }

  /// Un lugar: PLEGADO, la calle con su altura y quién está ahí; DESPLEGADO, abrir el mapa o
  /// copiar la dirección, si tiene link guardado, sus contactos (un toque a su teléfono), las notas
  /// completas, ir a sus presupuestos y trabajos, y Editar / Eliminar con texto.
  Widget _ficha(Pal p, Lugar l, bool cel) {
    final quienes = ed.contactosEn(l);
    final n = ed.presupuestosEn(l).length;
    final nt = widget.trabajos?.enLugar(l.calle, l.altura) ?? 0;
    final abierta = _abierto == l.id;
    final conLink = l.link.isNotEmpty;
    // (con Trabajo: de qué entornos es, como puntos de color)
    final lt = _lt;
    final entornos = lt?.entornos() ?? const <(String, Color)>[];
    final marcados = lt?.de(l.calle, l.altura)?.entornos ?? const <String>[];
    final resumen = [
      if (quienes.isNotEmpty) quienes.length > 2 ? '${quienes.take(2).map((c) => c.nombre).join(', ')} y ${quienes.length - 2} más' : quienes.map((c) => c.nombre).join(', '),
      if (quienes.isEmpty && l.notas.trim().isNotEmpty) l.notas.trim().split('\n').first,
    ].join('');
    final cabeza = Row(children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: (conLink ? p.azul : p.tenue).withValues(alpha: p.oscuro ? 0.18 : 0.1), shape: BoxShape.circle),
        child: Center(child: Icono(Ic.pin, size: 19, color: conLink ? p.azul : p.tenue)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(l.calle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, w: w7, c: p.fuerte))),
            const SizedBox(width: 8),
            _Altura(l.altura),
          ]),
          const SizedBox(height: 2),
          Text(resumen.isEmpty ? (conLink ? 'Con link de Google Maps' : 'Sin contactos todavía') : resumen, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, c: p.tenue)),
        ]),
      ),
      for (final (e, color) in entornos)
        if (marcados.contains(e)) Padding(padding: const EdgeInsets.only(left: 4), child: Tooltip(message: e, child: Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)))),
      if (!cel && n + nt > 0) ...[const SizedBox(width: 8), _Chip([if (n > 0) '$n presup.', if (nt > 0) '$nt trab.'].join(' · '))],
      const SizedBox(width: 6),
      AnimatedRotation(turns: abierta ? 0.5 : 0, duration: const Duration(milliseconds: 220), child: Icono(IcG.down, size: 18, color: abierta ? p.azul : p.tenue)),
    ]);
    Widget cuerpo() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (entornos.isNotEmpty) ...[
            Text('ENTORNOS DE TRABAJO', style: ts(11, w: w7, c: p.tenue, ls: 0.5)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (e, color) in entornos)
                _ChipEntorno(
                  nombre: e,
                  color: color,
                  marcado: marcados.contains(e),
                  alTocar: () {
                    // (si Trabajo todavía no tiene el lugar, se crea con ese entorno)
                    if (lt!.de(l.calle, l.altura) == null) {
                      lt.guardar(calleCompleta: l.calle, altura: l.altura, calle: l.calle, esquina: '', entornos: [e]);
                    } else {
                      lt.alternar(l.calle, l.altura, e);
                    }
                    setState(() {});
                  },
                ),
            ]),
            const SizedBox(height: 12),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            BotonCaja('Abrir en Google Maps', icono: Ic.pin, tipo: 'azul', onTap: () => abrirMapa(l.calle, l.altura, link: l.link)),
            BotonCaja('Copiar dirección', icono: Ic.copiar, tipo: 'secundario', onTap: () async {
              await Clipboard.setData(ClipboardData(text: l.texto));
              if (context.mounted) aviso(context, 'Dirección copiada');
            }),
          ]),
          const SizedBox(height: 10),
          _dato(p, 'Link de Maps', conLink ? 'Guardado (abre el lugar exacto)' : 'Sin link: Maps busca la dirección'),
          if (quienes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(quienes.length == 1 ? 'CONTACTO DE AHÍ' : 'CONTACTOS DE AHÍ (${quienes.length})', style: ts(11, w: w7, c: p.tenue, ls: 0.5)),
            const SizedBox(height: 4),
            for (final c in quienes)
              Builder(builder: (_) {
                final det = c.direcciones.where((d) => d.clave == l.clave && d.detalle.isNotEmpty).firstOrNull?.detalle;
                final fila = Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    _Avatar(texto: c.nombre, color: _violeta, tam: 28),
                    const SizedBox(width: 10),
                    Expanded(child: Text(det == null ? c.nombre : '${c.nombre} · $det', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: w6, c: p.medio))),
                    if (c.telefono.isNotEmpty) ...[Icono(Ic.telefono, size: 14, color: p.verde), const SizedBox(width: 4), Text(c.telefono, style: ts(13, w: w6, c: p.verde))],
                  ]),
                );
                return c.telefono.isEmpty ? fila : Tocable(tooltip: '${c.telefono}: WhatsApp, llamar o copiar', alTocar: (d) => menuTelefono(context, c.telefono, donde: d), child: fila);
              }),
          ],
          if (l.notas.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _notasCaja(p, l.notas.trim()),
          ],
          if ((n > 0 && widget.conPresupuestos) || nt > 0) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (n > 0 && widget.conPresupuestos) BotonCaja('Ver sus presupuestos ($n)', tipo: 'secundario', onTap: () => Navigator.of(context).pop('p:${l.texto}')),
              if (nt > 0) BotonCaja('Ver sus trabajos ($nt)', tipo: 'secundario', onTap: () => Navigator.of(context).pop('t:${l.calle} ${l.altura}'.trim())),
            ]),
          ],
          const SizedBox(height: 12),
          Container(height: 1, color: p.bordeSuave),
          const SizedBox(height: 10),
          Row(children: [
            BotonCaja('Editar', icono: Ic.editar, tipo: 'azul', onTap: () => _abrirFormulario(l)),
            const Spacer(),
            BotonCaja('Eliminar', icono: Ic.tacho, tipo: 'secundario', onTap: () async {
              if (await confirmar(context, 'Eliminar lugar', '«${l.texto}» sale de los lugares frecuentes y no se vuelve a agregar solo. Los presupuestos, los trabajos y los contactos NO se tocan.')) ed.eliminarLugar(l);
            }),
          ]),
        ]);
    return _Ficha(abierta: abierta, alTocar: () => setState(() => _abierto = abierta ? null : l.id), cabeza: cabeza, cuerpo: cuerpo);
  }
}

// =====================================================================================
//  PIEZAS DEL REDISEÑO (dic 2026)
// =====================================================================================
//  Javier: «que sea más fácil de entender, de manejar, de editar». Antes: un párrafo largo
//  arriba, el formulario se abría ARRIBA de todo (editando uno de abajo se perdía de vista cuál
//  era), tarjetas cargadas de chips y dos iconitos sueltos para editar / borrar. Ahora:
//    · buscar y «Nuevo» juntos arriba; ordenar por A–Z (con la letra de cada grupo si son
//      muchos), Más usados (más presupuestos + trabajos) o Recientes;
//    · cada uno es una FICHA plegada (lo justo: iniciales, nombre, teléfono y dirección / calle,
//      altura y quién está ahí) que se DESPLIEGA con todo, botones grandes (WhatsApp, Mail,
//      Google Maps, Copiar) y Editar / Eliminar con texto;
//    · «Editar» abre el formulario EN SU LUGAR de la lista; al guardar queda desplegado.
//  Los datos, el formulario y lo que se sincroniza no cambiaron.

enum _Orden { alfabetico, masUsados, recientes }

/// Un entorno de Trabajo (Tío José, Papá…): lleno con su color si el lugar es de ese entorno.
class _ChipEntorno extends StatelessWidget {
  const _ChipEntorno({required this.nombre, required this.color, required this.marcado, required this.alTocar});
  final String nombre;
  final Color color;
  final bool marcado;
  final VoidCallback alTocar;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Pulsable(
      onTap: alTocar,
      tooltip: marcado ? 'Es de $nombre (tocá para sacarlo)' : 'Marcar que es de $nombre',
      builder: (c, h) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: marcado ? color.withValues(alpha: p.oscuro ? 0.25 : 0.15) : (h ? p.hover : Colors.transparent),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: marcado ? color : p.bordeSuave),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: marcado ? color : Colors.transparent, shape: BoxShape.circle, border: Border.all(color: color, width: 1.5))),
          const SizedBox(width: 6),
          Text(nombre, style: ts(12.5, w: marcado ? w7 : w5, c: marcado ? p.fuerte : p.suave)),
        ]),
      ),
    );
  }
}

Widget _chipsOrden(Pal p, _Orden actual, ValueChanged<_Orden> alElegir) => Wrap(spacing: 6, runSpacing: 6, children: [
      for (final (o, t) in const [(_Orden.alfabetico, 'A–Z'), (_Orden.masUsados, 'Más usados'), (_Orden.recientes, 'Recientes')])
        Pulsable(
          onTap: () => alElegir(o),
          builder: (c, h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: actual == o ? p.azul.withValues(alpha: 0.12) : (h ? p.hover : Colors.transparent),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: actual == o ? p.azul.withValues(alpha: 0.5) : p.bordeSuave),
            ),
            child: Text(t, style: ts(12, w: actual == o ? w7 : w5, c: actual == o ? p.azul : p.suave)),
          ),
        ),
    ]);

String _inicial(String s) {
  final t = normalFrec(s).trim();
  if (t.isEmpty) return '#';
  final c = t[0].toUpperCase();
  return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
}

Widget _letra(Pal p, String l) => Padding(padding: const EdgeInsets.fromLTRB(6, 8, 0, 6), child: Text(l, style: ts(13, w: w8, c: p.tenue, ls: 1)));

Widget _dato(Pal p, String etiqueta, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 130, child: Text(etiqueta, style: ts(12.5, w: w6, c: p.tenue))),
        Expanded(child: SelectableText(valor, style: ts(14, w: w5, c: p.medio))),
      ]),
    );

Widget _notasCaja(Pal p, String notas) => Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: p.ambarTexto.withValues(alpha: p.oscuro ? 0.1 : 0.07), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.ambarTexto.withValues(alpha: 0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('NOTAS', style: ts(10.5, w: w7, c: p.ambarTexto, ls: 0.5)),
        const SizedBox(height: 3),
        SelectableText(notas, style: ts(13.5, c: p.medio, h: 1.4)),
      ]),
    );

/// Círculo con las iniciales («MG» de Marta Gómez).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.texto, required this.color, this.tam = 40});
  final String texto;
  final Color color;
  final double tam;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ps = texto.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final ini = ps.isEmpty ? '?' : (ps.length == 1 ? ps.first.characters.first : '${ps.first.characters.first}${ps[1].characters.first}').toUpperCase();
    return Container(
      width: tam,
      height: tam,
      decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.2 : 0.12), shape: BoxShape.circle),
      child: Center(child: Text(ini, style: ts(tam * 0.36, w: w8, c: color))),
    );
  }
}

/// Ficha plegable (contacto o lugar): la cabeza se toca para desplegar / plegar.
class _Ficha extends StatefulWidget {
  const _Ficha({required this.abierta, required this.alTocar, required this.cabeza, required this.cuerpo});
  final bool abierta;
  final VoidCallback alTocar;
  final Widget cabeza;
  final Widget Function() cuerpo;
  @override
  State<_Ficha> createState() => _FichaState();
}

class _FichaState extends State<_Ficha> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: p.oscuro ? const Color(0xFF151517) : Z.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: widget.abierta ? p.azul.withValues(alpha: 0.55) : (_h ? p.azul.withValues(alpha: 0.3) : p.bordeSuave), width: widget.abierta ? 1.4 : 1),
        boxShadow: sombraSm,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _h = true),
          onExit: (_) => setState(() => _h = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.alTocar,
            child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: widget.cabeza),
          ),
        ),
        AnimatedSize(
          duration: ritmo(context, Ritmo.desplegar),
          curve: Ritmo.crece,
          alignment: Alignment.topCenter,
          child: widget.abierta ? Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 14), child: widget.cuerpo()) : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }
}
