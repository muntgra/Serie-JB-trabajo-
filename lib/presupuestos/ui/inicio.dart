// =====================================================================================
//  INICIO — la pantalla de la app: la LISTA de presupuestos o el EDITOR de uno
// =====================================================================================
//  CÓMO SE NAVEGA
//    · Al abrir la app se ve la LISTA con todos los presupuestos (lista.dart).
//    · Un clic (o un toque) en un presupuesto lo ABRE en el editor. «Nuevo presupuesto» (o
//      Ctrl+N) abre uno vacío.
//    · En el editor, «← Presupuestos» (arriba a la izquierda), la tecla Esc o el botón «atrás» del
//      celular VUELVEN a la lista. No hay nada que guardar: todo se guarda solo mientras se escribe.
//    · Un presupuesto nuevo que se cierra sin escribirle nada no queda en la lista.
//    · El filtro y la búsqueda de la lista se mantienen al entrar y salir de un presupuesto.
//
//  EL EDITOR (la pantalla que ya existía)
//    PC (ventana ancha, desde 1100 px): formulario a la IZQUIERDA y la vista previa GRANDE a la
//    derecha, cada uno con su propia barra de desplazamiento (la hoja queda siempre a la vista).
//    Celular o ventana angosta: una columna (formulario y, abajo, la hoja), con una barra fija abajo
//    con el TOTAL y «Ver cómo queda ↓» (se esconde mientras se escribe).
//    Encabezado: ← Presupuestos, el trabajo, cliente · fecha, el ESTADO (se cambia tocándolo), el
//    total y «Descargar PDF».
//
//  ☰ (o arrastrar desde el borde izquierdo): el menú (panel.dart).
//  SINCRONIZACIÓN: Inicio recibe el Sincronizador (null en las pruebas de pantalla): muestra los
//  avisos («Llegó del celular: 2 presupuestos nuevos»), pregunta antes de un borrado grande y, en
//  el celular, abre el link del QR de la PC (seriejbpresupuestos://conectar…). La ventana está en
//  sincro_ui.dart.
//  Atajos (PC): Ctrl+N nuevo · Ctrl+S PDF · Ctrl+P imprimir · Ctrl+O importar · Ctrl+F buscar ·
//  Esc volver a la lista · botones ATRÁS / ADELANTE del mouse (o Alt + ← / →): ver navegacion.dart
//  y [_navegar].
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';

import '../datos/editor.dart';
import '../datos/presupuesto.dart';
import '../datos/red.dart';
import 'acciones.dart';
import 'desplazamiento.dart';
import 'destinos.dart';
import 'estados.dart';
import 'estilo.dart';
import 'formulario.dart';
import 'hoja_vista.dart';
import 'iconos.dart';
import 'lista.dart';
import 'navegacion.dart';
import 'panel.dart';
import 'sincro_ui.dart';
import '../../serie/secciones.dart' show serie, tomarLinkPendiente;
import '../../serie/movimiento.dart';

/// Desde este ancho, formulario y vista previa van lado a lado.
const anchoDosColumnas = 1100.0;

class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.editor, this.sincro});
  final Editor editor;
  /// Sincronización PC ↔ celular. null en las pruebas de pantalla.
  final Sincronizador? sincro;

  @override
  State<Inicio> createState() => InicioState();
}

class InicioState extends State<Inicio> {
  Editor get ed => widget.editor;
  final filtro = FiltroLista();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _llaveEditor = GlobalKey<_VistaEditorState>();
  final _focoInicio = FocusNode(debugLabel: 'inicio');
  int _version = -1;
  double _arrastre = 0;

  @override
  void initState() {
    super.initState();
    _version = ed.version;
    ed.addListener(_cambio);
    FocusManager.instance.addListener(_foco);
    alNavegar = _navegar;
    // el archivo de datos estaba trabado al abrir: se avisa (la app no guarda nada así)
    if (ed.trabado != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          dialogo(context, 'No pude abrir tus presupuestos',
              'Otro programa (el antivirus, Google Drive…) tiene trabado el archivo donde están guardados. No se cambió ni se borró nada: cerrá la app y volvé a abrirla. Mientras tanto, lo que hagas acá NO se guarda.\n\nDetalle: ${ed.trabado}');
        }
      });
    }
    widget.sincro?.addListener(_avisoSincro);
    // si una sincronización borraría mucho de golpe, se pregunta acá
    widget.sincro?.preguntar = (res) => mounted ? confirmarBorradosGrandes(context, res) : Future.value(false);
    if (Platform.isAndroid && widget.sincro != null) _escucharLinks();
  }

  /// Celular: el QR de la PC abre la app con un link (seriejbpresupuestos://conectar?...).
  StreamSubscription<Uri>? _links;
  void _escucharLinks() {
    final al = AppLinks();
    void abrirLink(Uri? u) {
      // (Serie JB: la conexión es UNA, desde la pantalla general: lib/serie/sincro_serie.dart)
      if (u == null || serie != null || Sincronizador.leerLink(u) == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) conectarDesdeLink(context, widget.sincro!, u);
      });
    }

    al.getInitialLink().then(abrirLink).catchError((_) {});
    _links = al.uriLinkStream.listen(abrirLink, onError: (_) {});
    // (Serie JB: un link que llegó antes de que esta sección se armara)
    final pendiente = tomarLinkPendiente(esquemaLink);
    if (pendiente != null) abrirLink(pendiente);
  }

  /// Cartelito cuando la sincronización trajo algo («Llegó del celular: 2 presupuestos nuevos»).
  int _avisoVisto = 0;
  void _avisoSincro() {
    final x = widget.sincro;
    if (x == null || !mounted || x.numeroAviso == _avisoVisto) return;
    _avisoVisto = x.numeroAviso;
    final t = x.aviso ?? '';
    if (t.isNotEmpty) aviso(context, t.length > 110 ? '${t.substring(0, 110)}…' : t);
  }

  @override
  void dispose() {
    widget.sincro?.removeListener(_avisoSincro);
    widget.sincro?.preguntar = null;
    if (alNavegar == _navegar) alNavegar = null;
    _links?.cancel();
    ed.removeListener(_cambio);
    FocusManager.instance.removeListener(_foco);
    filtro.dispose();
    _focoInicio.dispose();
    super.dispose();
  }

  /// Se abrió otro presupuesto, se volvió a la lista, o la sincronización cambió el abierto.
  void _cambio() {
    if (ed.version != _version && mounted) setState(() => _version = ed.version);
  }

  /// Si el foco quedó en el aire (por ejemplo, al terminar la intro animada, o al pasar de la lista
  /// al editor), vuelve a la pantalla: si no, los atajos de teclado no llegarían a ninguna parte.
  void _foco() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f is FocusScopeNode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final g = FocusManager.instance.primaryFocus;
        if (mounted && (g == null || g is FocusScopeNode)) _focoInicio.requestFocus();
      });
    }
  }

  void abrirMenu() => _scaffold.currentState?.openDrawer();

  /// Abrir un presupuesto en el editor.
  void abrir(Presupuesto x) => ed.abrirPresupuesto(x);

  void nuevo() => ed.nuevo();

  /// Abre el presupuesto con ese id (Serie JB: el bloque «Relacionado»). false si ya no existe.
  bool abrirPorId(String id) {
    for (final x in ed.lista) {
      if (x.id == id) {
        abrir(x);
        return true;
      }
    }
    return false;
  }

  /// Volver a la lista.
  void volver() {
    // (Adelante del mouse lo vuelve a abrir; un nuevo sin nada escrito desaparece y no se reabre)
    _adelanteId = ed.actual?.id;
    FocusManager.instance.primaryFocus?.unfocus();
    ed.cerrar();
  }

  /// «Ver sus presupuestos» (contactos y lugares frecuentes): la lista, buscando ese texto.
  void verPresupuestos(String texto) {
    if (ed.actual != null) volver();
    filtro.estado = 'todos';
    filtro.buscar.text = texto;
  }

  /// El presupuesto del que se salió con Atrás: Adelante lo vuelve a abrir (como un navegador).
  String? _adelanteId;

  /// ¿Hay algo abierto encima de la pantalla (una ventana, un menú, un aviso)?
  bool get _hayVentana => !(ModalRoute.of(context)?.isCurrent ?? true);

  /// Botones ATRÁS / ADELANTE del mouse y Alt + ← / → (navegacion.dart). Atrás cierra primero lo
  /// que esté encima (ventana, menú ☰), después sale del presupuesto a la lista y, en la lista,
  /// limpia la búsqueda o el filtro. Adelante vuelve a abrir el presupuesto del que se salió.
  /// Atrás / Adelante (mouse). Devuelve si hizo algo (en Serie JB, si no hizo nada, el marco
  /// vuelve a la pantalla general o va a la sección siguiente).
  bool _navegar(bool adelante) {
    if (!mounted) return false;
    if (_hayVentana) {
      if (!adelante) Navigator.of(context).maybePop();
      return !adelante;
    }
    final s = _scaffold.currentState;
    if (s?.isDrawerOpen ?? false) {
      if (!adelante) s!.closeDrawer();
      return !adelante;
    }
    final a = ed.actual;
    if (adelante) {
      if (a != null || _adelanteId == null) return false;
      for (final x in ed.lista) {
        if (x.id == _adelanteId) {
          abrir(x);
          return true;
        }
      }
      _adelanteId = null; // (se eliminó mientras tanto)
      return false;
    }
    if (a != null) {
      volver();
      return true;
    } else if (filtro.buscar.text.isNotEmpty || filtro.estado != 'todos') {
      filtro.reiniciar();
      FocusManager.instance.primaryFocus?.unfocus();
      return true;
    }
    return false;
  }

  /// La barra de secciones de la PC (y las pruebas) saltan a una sección del formulario.
  void irASeccion(String k) => _llaveEditor.currentState?.irASeccion(k);

  void _esc() {
    if (_scaffold.currentState?.isDrawerOpen ?? false) {
      _scaffold.currentState?.closeDrawer();
    } else if (ed.actual != null) {
      volver();
    } else if (filtro.buscar.text.isNotEmpty || filtro.estado != 'todos') {
      filtro.reiniciar();
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final enEditor = ed.actual != null;
    final Widget vista = enEditor
        ? _VistaEditor(key: _llaveEditor, version: _version, editor: ed, alMenu: abrirMenu, alVolver: volver)
        : Column(children: [
            _EncabezadoLista(editor: ed, alMenu: abrirMenu, alNuevo: nuevo),
            Expanded(child: ListaPresupuestos(editor: ed, filtro: filtro, alAbrir: abrir, alNuevo: nuevo)),
          ]);

    return PopScope(
      // celular: «atrás» en el editor vuelve a la lista (en la lista, cierra la app como siempre)
      canPop: !enEditor,
      onPopInvokedWithResult: (hecho, _) {
        if (hecho) return;
        // (con el menú abierto, «atrás» primero cierra el menú)
        if (_scaffold.currentState?.isDrawerOpen ?? false) {
          _scaffold.currentState?.closeDrawer();
        } else if (ed.actual != null) {
          volver();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): nuevo,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            if (ed.actual != null) descargarPdf(context, ed);
          },
          const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
            if (ed.actual != null) imprimir(context, ed);
          },
          const SingleActivator(LogicalKeyboardKey.keyO, control: true): () => importar(context, ed),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
            if (ed.actual == null) filtro.focoBuscar.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.escape): _esc,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () => navegar(false),
          const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () => navegar(true),
        },
        child: Focus(
          focusNode: _focoInicio,
          autofocus: true,
          child: Scaffold(
            key: _scaffold,
            drawer: PanelMenu(editor: ed, sincro: widget.sincro, pantalla: context, alCerrar: () => _scaffold.currentState?.closeDrawer(), alNuevo: nuevo, alVolver: volver, alBuscar: verPresupuestos),
            drawerEdgeDragWidth: 28,
            // (en la PC el menú también se cierra arrastrándolo con el mouse hacia la izquierda)
            drawerDragStartBehavior: DragStartBehavior.down,
            drawerScrimColor: Z.n(0.6),
            body: Stack(children: [
              // (la vista nueva aparece con un fundido corto; la anterior se quita en el acto, así
              // nunca hay dos editores a la vez compartiendo datos)
              TweenAnimationBuilder<double>(
                key: ValueKey(enEditor ? 'editor-$_version' : 'lista'),
                tween: Tween(begin: 0, end: 1),
                duration: ritmo(context, const Duration(milliseconds: 340)),
                curve: Ritmo.entra,
                builder: (c, t, ch) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: ch)),
                child: vista,
              ),
              // PC: ARRASTRAR DESDE EL BORDE IZQUIERDO con el clic apretado abre el menú (como en las
              // otras apps JB). Una franja invisible pegada al borde, con el cursor de «deslizar».
              // (En el celular lo hace el propio menú: se arrastra con el dedo desde el borde.)
              if (!Platform.isAndroid)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 14,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeLeftRight,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) => _arrastre = 0,
                      onHorizontalDragUpdate: (d) {
                        _arrastre += d.delta.dx;
                        if (_arrastre > 40) {
                          _arrastre = -1e9;
                          abrirMenu();
                        }
                      },
                    ),
                  ),
                ),
            ]),
            floatingActionButton: enEditor || MediaQuery.sizeOf(context).width >= 768 || ed.lista.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: BotonCaja('Nuevo', icono: Ic.mas, tipo: 'azul', grande: true, onTap: nuevo, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15)),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Fondo del encabezado (el mismo en la lista y el editor).
BoxDecoration _fondoEncabezado(Pal p) => BoxDecoration(color: p.oscuro ? const Color(0xFF0B0B0D) : Z.blanco, border: Border(bottom: BorderSide(color: p.borde)));

Widget _logoCaja(bool pc) => Container(
      width: pc ? 44 : 38,
      height: pc ? 44 : 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF27272A), Color(0xFF000000)]),
        borderRadius: BorderRadius.circular(pc ? 14 : 12),
        border: Border.all(color: const Color(0x803F3F46)),
        boxShadow: sombraMd,
      ),
      alignment: Alignment.center,
      child: Logo(size: pc ? 26 : 22),
    );

/// Encabezado de la LISTA: ☰, logo, «Presupuestos» y cuántos hay; en la PC, «Nuevo presupuesto».
class _EncabezadoLista extends StatelessWidget {
  const _EncabezadoLista({required this.editor, required this.alMenu, required this.alNuevo});
  final Editor editor;
  final VoidCallback alMenu, alNuevo;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final pc = MediaQuery.sizeOf(context).width >= 768;
    return Container(
      padding: EdgeInsets.fromLTRB(pc ? 20 : 12, (pc ? 14 : 10) + MediaQuery.paddingOf(context).top, pc ? 24 : 12, pc ? 14 : 10),
      decoration: _fondoEncabezado(p),
      child: Row(children: [
        BotonIcono(Ic.menu, onTap: alMenu, size: 22, color: p.fuerte, tooltip: 'Menú (también arrastrando desde el borde izquierdo)'),
        SizedBox(width: pc ? 10 : 6),
        _logoCaja(pc),
        SizedBox(width: pc ? 14 : 10),
        Expanded(
          child: ListenableBuilder(
            listenable: editor,
            builder: (c, _) {
              final n = editor.lista.length;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Presupuestos', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(pc ? 18 : 16, w: w7, c: p.fuerte, h: 1.25)),
                const SizedBox(height: 2),
                Text(
                  n == 0 ? 'Se guardan solos en ${Platform.isAndroid ? 'este celular' : 'esta PC'}' : '$n ${n == 1 ? 'presupuesto' : 'presupuestos'}  ·  se guardan solos',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(pc ? 12 : 11, w: w5, c: p.suave),
                ),
              ]);
            },
          ),
        ),
        if (pc) BotonCaja('Nuevo presupuesto', icono: Ic.mas, grande: true, tooltip: 'Ctrl+N', onTap: alNuevo, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13)),
      ]),
    );
  }
}

/// El EDITOR de un presupuesto (la pantalla de siempre). Se arma de nuevo cada vez que se abre
/// otro presupuesto ([version]): el formulario y las barras de desplazamiento arrancan arriba.
class _VistaEditor extends StatefulWidget {
  const _VistaEditor({super.key, required this.version, required this.editor, required this.alMenu, required this.alVolver});
  final int version;
  final Editor editor;
  final VoidCallback alMenu, alVolver;

  @override
  State<_VistaEditor> createState() => _VistaEditorState();
}

class _VistaEditorState extends State<_VistaEditor> {
  Editor get ed => widget.editor;
  final destinos = Destinos();
  final _scrollForm = ControlSuave(), _scrollHoja = ControlSuave();
  final _llaveHoja = GlobalKey();
  bool _escribiendo = false;

  /// Llaves de las secciones del formulario (la barra de secciones de la PC salta hasta ellas).
  final _secciones = {for (final k in ['cliente', 'trabajo', 'items', 'extras', 'misdatos']) k: GlobalKey()};

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_foco);
  }

  @override
  void didUpdateWidget(_VistaEditor o) {
    super.didUpdateWidget(o);
    // otro presupuesto (o lo cambió la sincronización): arriba de todo
    if (o.version != widget.version) {
      for (final c in [_scrollForm, _scrollHoja]) {
        if (c.hasClients) c.jumpTo(0);
      }
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_foco);
    destinos.dispose();
    _scrollForm.dispose();
    _scrollHoja.dispose();
    super.dispose();
  }

  /// Celular: mientras se escribe en un campo se esconde la barra de abajo.
  void _foco() {
    final f = FocusManager.instance.primaryFocus;
    final si = f != null && f.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (si != _escribiendo && mounted) setState(() => _escribiendo = si);
  }

  void _verHoja() {
    final ctx = _llaveHoja.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  void irASeccion(String k) {
    if (k == 'misdatos') destinos.abrirMisDatos?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _secciones[k]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.02, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final dos = ancho >= anchoDosColumnas;
    final form = Formulario(key: ValueKey(widget.version), editor: ed, destinos: destinos, secciones: _secciones);

    final Widget cuerpo;
    if (dos) {
      // PC: [barra de secciones] [formulario] [la mesa con la hoja A4]
      final conBarra = ancho >= 1480;
      final anchoForm = (ancho * (conBarra ? 0.34 : 0.4)).clamp(460.0, 580.0);
      cuerpo = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (conBarra) _BarraSecciones(editor: ed, alIr: irASeccion),
        SizedBox(
          width: anchoForm + 56,
          child: Scrollbar(
            controller: _scrollForm,
            child: SingleChildScrollView(controller: _scrollForm, padding: const EdgeInsets.fromLTRB(28, 28, 28, 56), child: form),
          ),
        ),
        Expanded(child: _Mesa(editor: ed, destinos: destinos, scroll: _scrollHoja)),
      ]);
    } else {
      final cel = ancho < 768;
      final tituloHoja = Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: 'ASÍ LO VE EL CLIENTE', style: ts(12, w: w7, c: p.suave, ls: 1.2)),
            TextSpan(text: '  ·  tocá en un dato para editarlo', style: ts(12, w: w5, c: p.tenue)),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
      final hoja = ListenableBuilder(listenable: ed, builder: (c, _) => RepaintBoundary(child: HojaVista(presupuesto: ed.p, destinos: destinos)));
      cuerpo = Scrollbar(
        controller: _scrollForm,
        child: SingleChildScrollView(
          controller: _scrollForm,
          padding: EdgeInsets.fromLTRB(cel ? 16 : 24, cel ? 20 : 28, cel ? 16 : 24, 120),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [form, const SizedBox(height: 32), KeyedSubtree(key: _llaveHoja, child: tituloHoja), hoja]),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      _Encabezado(editor: ed, alMenu: widget.alMenu, alVolver: widget.alVolver),
      Expanded(child: cuerpo),
      if (!dos && !_escribiendo) _BarraTotal(editor: ed, alVer: _verHoja),
    ]);
  }
}

/// Encabezado del EDITOR. PC: ☰, «← Presupuestos», el TRABAJO como título (y debajo cliente ·
/// fecha), el estado (se cambia tocándolo), «Guardado», el total y «Descargar PDF».
/// Celular: ←, el trabajo, el estado y la fecha, ⋯ (más acciones) y «PDF».
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.editor, required this.alMenu, required this.alVolver});
  final Editor editor;
  final VoidCallback alMenu, alVolver;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final pc = ancho >= 768;
    final volver = pc
        ? Pulsable(
            onTap: alVolver,
            tooltip: 'Volver a la lista de presupuestos (Esc)',
            builder: (c, h) => AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.fromLTRB(8, 9, 14, 9),
              decoration: BoxDecoration(color: h ? p.hoverFuerte : p.secundario, borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icono(IcG.left, size: 18, color: p.fuerte),
                const SizedBox(width: 4),
                Text('Presupuestos', style: ts(13.5, w: w7, c: p.fuerte)),
              ]),
            ),
          )
        : BotonIcono(IcG.left, onTap: alVolver, size: 24, color: p.fuerte, tooltip: 'Volver a la lista');
    return Container(
      padding: EdgeInsets.fromLTRB(pc ? 20 : 6, (pc ? 14 : 10) + MediaQuery.paddingOf(context).top, pc ? 24 : 10, pc ? 14 : 10),
      decoration: _fondoEncabezado(p),
      child: ListenableBuilder(
        listenable: editor,
        builder: (c, _) {
          final pr = editor.actual;
          if (pr == null) return const SizedBox(height: 44);
          final titulo = (pr.job['title'] ?? '').trim();
          final cliente = (pr.client['name'] ?? '').trim();
          final linea = [if (cliente.isNotEmpty) cliente, fechaLarga(pr.job['date'])].where((x) => x.isNotEmpty).join('  ·  ');
          return Row(children: [
            if (pc) ...[BotonIcono(Ic.menu, onTap: alMenu, size: 22, color: p.fuerte, tooltip: 'Menú (también arrastrando desde el borde izquierdo)'), const SizedBox(width: 10)],
            volver,
            SizedBox(width: pc ? 18 : 4),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(titulo.isEmpty ? 'Presupuesto nuevo' : titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(pc ? 18 : 15, w: w7, c: titulo.isEmpty ? p.suave : p.fuerte, h: 1.25)),
                const SizedBox(height: 3),
                if (pc)
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'PRESUPUESTO', style: ts(11, w: w8, c: p.azul, ls: 0.8)),
                      if (linea.isNotEmpty) TextSpan(text: '   $linea', style: ts(12, w: w5, c: p.suave)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  Row(children: [
                    ChipEstado(pr.estado, chica: true, alCambiar: (e) => editor.cambiarEstado(pr, e)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(fechaLarga(pr.job['date']), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, w: w5, c: p.suave))),
                  ]),
              ]),
            ),
            const SizedBox(width: 12),
            if (pc) ...[
              ChipEstado(pr.estado, alCambiar: (e) => editor.cambiarEstado(pr, e)),
              // (ventanas medianas: sin «Guardado», para que el título tenga lugar)
              if (ancho >= 1100) ...[const SizedBox(width: 14), _Guardado(editor: editor)],
              const SizedBox(width: 20),
              Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                Text('TOTAL', style: ts(10, w: w7, c: p.suave, ls: 1.2)),
                Text(fmtMoney(pr.total).isEmpty ? '\$0' : fmtMoney(pr.total), style: ts(19, w: w8, c: p.fuerte, ls: -0.3)),
              ]),
              const SizedBox(width: 20),
            ] else
              Builder(
                builder: (ancla) => BotonIcono(const ['M5 12h.01M12 12h.01M19 12h.01'], size: 24, padding: 8, color: p.fuerte, tooltip: 'Más acciones', onTap: () => accionesDe(ancla, context, editor, pr, enEditor: true, alAbrir: editor.abrirPresupuesto)),
              ),
            BotonCaja(pc ? 'Descargar PDF' : 'PDF', icono: Ic.descargar, grande: pc, tamTexto: pc ? null : 13, tooltip: 'El PDF para mandarle al cliente (Ctrl+S)', onTap: () => descargarPdf(context, editor), padding: EdgeInsets.symmetric(horizontal: pc ? 20 : 12, vertical: pc ? 13 : 10)),
          ]);
        },
      ),
    );
  }
}

/// «Guardado» (se guarda solo) o, si el último guardado falló, «No se pudo guardar» en rojo.
class _Guardado extends StatelessWidget {
  const _Guardado({required this.editor});
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final mal = editor.errorAlGuardar;
    return Tooltip(
      message: mal ? 'No se pudo escribir en el disco. Revisá que haya espacio libre.' : 'Todo se guarda solo mientras escribís',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icono(mal ? Ic.alerta : IcG.check, size: 15, color: mal ? p.rojo400 : p.tenue),
        const SizedBox(width: 5),
        Text(mal ? 'No se pudo guardar' : 'Guardado', style: ts(12, w: w6, c: mal ? p.rojo400 : p.tenue)),
      ]),
    );
  }
}

/// PC ancha: la barra de SECCIONES a la izquierda. Cada sección con su ícono, un resumen de lo
/// cargado y una tilde cuando está completa; un clic salta hasta ella. Abajo, los atajos.
class _BarraSecciones extends StatelessWidget {
  const _BarraSecciones({required this.editor, required this.alIr});
  final Editor editor;
  final void Function(String) alIr;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      width: 248,
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF0B0B0D) : Z.blanco, border: Border(right: BorderSide(color: p.borde))),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
      child: ListenableBuilder(
        listenable: editor,
        builder: (c, _) {
          final pr = editor.p;
          String o(String? v, String vacio) => (v ?? '').trim().isEmpty ? vacio : v!.trim();
          final n = pr.itemsUsados.length, ne = pr.extrasUsados.length;
          final filas = [
            ('cliente', Ic.persona, 'Cliente', o(pr.client['name'], 'Sin completar'), (pr.client['name'] ?? '').trim().isNotEmpty),
            ('trabajo', Ic.nota, 'Trabajo', o(pr.job['title'], 'Sin título'), (pr.job['title'] ?? '').trim().isNotEmpty && (pr.job['description'] ?? '').trim().isNotEmpty),
            ('items', IcG.lista, 'Ítems', n == 0 ? 'Ninguno todavía' : '$n ${n == 1 ? 'ítem' : 'ítems'}  ·  ${fmtMoney(pr.total)}', n > 0),
            ('extras', Ic.info, 'Datos extras', ne == 0 ? 'Ninguna aclaración' : '$ne ${ne == 1 ? 'aclaración' : 'aclaraciones'}', ne > 0),
            ('misdatos', Ic.escudo, 'Mis datos', o(pr.me['name'], 'Completalos una vez'), (pr.me['name'] ?? '').trim().isNotEmpty && (pr.me['phone'] ?? '').trim().isNotEmpty),
          ];
          final hechas = filas.where((f) => f.$5).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Row(children: [
                Text('SECCIONES', style: ts(11, w: w8, c: p.suave, ls: 1.2)),
                const Spacer(),
                Text('$hechas de ${filas.length}', style: ts(11, w: w7, c: hechas == filas.length ? p.verde : p.tenue)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: hechas / filas.length, minHeight: 4, backgroundColor: p.oscuro ? Z.b(0.08) : Z.z100, valueColor: AlwaysStoppedAnimation(hechas == filas.length ? const Color(0xFF10B981) : const Color(0xFF3B82F6))),
              ),
            ),
            for (final f in filas)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Pulsable(
                  onTap: () => alIr(f.$1),
                  builder: (c, h) => AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    decoration: BoxDecoration(color: h ? p.hover : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: p.oscuro ? const Color(0x262563EB) : const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(9)),
                        alignment: Alignment.center,
                        child: Icono(f.$2, size: 16, color: p.azul),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f.$3, style: ts(13.5, w: w7, c: p.fuerte)),
                          const SizedBox(height: 1),
                          Text(f.$4, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11.5, c: p.suave)),
                        ]),
                      ),
                      const SizedBox(width: 6),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: f.$5 ? const Color(0xFF10B981) : Colors.transparent,
                          border: Border.all(color: f.$5 ? const Color(0xFF10B981) : (p.oscuro ? Z.z700 : Z.z300), width: 1.5),
                        ),
                        child: f.$5 ? Icono(IcG.check, size: 12, color: Z.blanco) : null,
                      ),
                    ]),
                  ),
                ),
              ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: p.oscuro ? Z.b(0.03) : Z.z50, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.bordeSuave)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ATAJOS', style: ts(10.5, w: w8, c: p.suave, ls: 1.2)),
                const SizedBox(height: 8),
                for (final (t, d) in [('Ctrl S', 'Descargar el PDF'), ('Ctrl P', 'Imprimir'), ('Ctrl N', 'Presupuesto nuevo'), ('Esc', 'Volver a la lista')])
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Container(
                        width: 50,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.oscuro ? Z.b(0.06) : Z.blanco, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.borde)),
                        child: Text(t, style: ts(10, w: w7, c: p.medio)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(d, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave))),
                    ]),
                  ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

/// PC: la MESA — la hoja A4 tal como la recibe el cliente, apoyada sobre un fondo punteado, con
/// una barrita arriba (qué es, el nombre del PDF y botones rápidos: PDF, su .json, imprimir).
class _Mesa extends StatelessWidget {
  const _Mesa({required this.editor, required this.destinos, required this.scroll});
  final Editor editor;
  final Destinos destinos;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final fondo = p.oscuro ? const Color(0xFF111113) : const Color(0xFFEDEDF0);
    return Container(
      decoration: BoxDecoration(color: fondo, border: Border(left: BorderSide(color: p.borde))),
      // (el punteado en su propia capa: no se vuelve a dibujar con cada letra que se escribe)
      child: Stack(children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Puntos(p.oscuro ? Z.b(0.045) : Z.n(0.07))))),
        Column(children: [
          // barra de la mesa
          Container(
            padding: const EdgeInsets.fromLTRB(28, 14, 20, 14),
            decoration: BoxDecoration(color: fondo.withValues(alpha: 0.9), border: Border(bottom: BorderSide(color: p.bordeSuave))),
            child: Row(children: [
              Icono(IcG.doc, size: 16, color: p.suave),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Así lo ve el cliente', style: ts(13, w: w7, c: p.medio)),
                    TextSpan(text: '   ·  clic en un dato para editarlo', style: ts(12, c: p.tenue)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ListenableBuilder(
                listenable: editor,
                builder: (c, _) => ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: p.oscuro ? Z.b(0.05) : Z.blanco, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.borde)),
                    child: Text('${editor.p.nombrePdf}.pdf', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11.5, w: w5, c: p.suave)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BotonIcono(IcG.doc, size: 18, radius: 10, tooltip: 'Descargar el PDF (Ctrl+S)', onTap: () => descargarPdf(context, editor)),
              BotonIcono(IcG.braces, size: 18, radius: 10, tooltip: 'Exportar el .json de este presupuesto (formato del HTML)', onTap: () => exportarJsonDe(context, editor, editor.p)),
              BotonIcono(Ic.impresora, size: 18, radius: 10, tooltip: 'Imprimir (Ctrl+P)', onTap: () => imprimir(context, editor)),
            ]),
          ),
          Expanded(
            child: Scrollbar(
              controller: scroll,
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(40, 32, 40, 56),
                child: ListenableBuilder(listenable: editor, builder: (c, _) => RepaintBoundary(child: HojaVista(presupuesto: editor.p, destinos: destinos, a4: true))),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Fondo punteado de la mesa (muy tenue).
class _Puntos extends CustomPainter {
  _Puntos(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()..color = color;
    const paso = 22.0;
    for (var y = paso / 2; y < size.height; y += paso) {
      for (var x = paso / 2; x < size.width; x += paso) {
        canvas.drawCircle(Offset(x, y), 1, pincel);
      }
    }
  }

  @override
  bool shouldRepaint(_Puntos o) => o.color != color;
}

class _BarraTotal extends StatelessWidget {
  const _BarraTotal({required this.editor, required this.alVer});
  final Editor editor;
  final VoidCallback alVer;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF09090B) : Z.blanco, border: Border(top: BorderSide(color: p.borde))),
      child: Row(children: [
        Expanded(
          child: ListenableBuilder(
            listenable: editor,
            builder: (c, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('TOTAL', style: ts(10, w: w7, c: p.suave, ls: 1.2)),
              Text(fmtMoney(editor.p.total).isEmpty ? '\$0' : fmtMoney(editor.p.total), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(20, w: w7, c: p.fuerte)),
            ]),
          ),
        ),
        CajaPulsable(
          onTap: alVer,
          radius: 16,
          border: p.oscuro ? Z.b(0.15) : Z.z300,
          hoverColor: p.hover,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Text('Ver cómo queda ↓', style: ts(14, w: w7, c: p.oscuro ? Z.z200 : Z.z700)),
        ),
      ]),
    );
  }
}
