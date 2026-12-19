// =====================================================================================
//  ENLACES DE CONTACTOS Y LUGARES — WhatsApp, llamar, mail y Google Maps (Serie JB)
// =====================================================================================
//  Lo usan las ventanas de Contactos y Lugares frecuentes de la pantalla general y de Presupuestos
//  (lib/presupuestos/ui/frecuentes_ui.dart) y las de Registro de Trabajo (lib/trabajo/ui/
//  ventanas.dart), en la PC y en el celular. Antes solo los LUGARES abrían el mapa, y solo si
//  tenían el link guardado; el teléfono y las direcciones de los contactos no hacían nada.
//
//  · TELÉFONO: un toque abre un menú: «WhatsApp» (wa.me, abre la app de WhatsApp en el celular y
//    WhatsApp / WhatsApp Web en la PC), «Llamar» (solo en el celular) y «Copiar el número».
//    [numeroWhatsApp] pasa el número como se escribe en Argentina («11 5555-0000», «15 5555-0000»,
//    «011 15 …», «+54 9 11 …») al formato internacional que pide WhatsApp (549 + área + número).
//  · DIRECCIÓN: un toque abre Google Maps. Si el lugar tiene su link guardado, ese; si no, Maps
//    busca la dirección («Ecuador 1460, Buenos Aires») — [linkMapa].
//  · MAIL: «Escribir un mail» o copiarlo.
//  Las piezas visuales las pone cada sección con su estilo; acá están las acciones y el menú.
// =====================================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'plataforma.dart' show esCelular;

/// El número para WhatsApp (solo dígitos, con 54 y el 9 de los celulares argentinos), o null si
/// no parece un teléfono. Supone CABA / GBA (área 11) cuando el número no trae la característica.
String? numeroWhatsApp(String tel) {
  final t = tel.trim();
  if (t.isEmpty) return null;
  final internacional = t.startsWith('+') || t.startsWith('00');
  var d = t.replaceAll(RegExp(r'[^0-9]'), '');
  if (t.startsWith('00')) d = d.substring(2);
  if (d.length < 8) return null;
  if (internacional || d.startsWith('54')) {
    if (!d.startsWith('54')) return d; // otro país: tal cual
    d = d.substring(2);
    if (d.startsWith('9')) d = d.substring(1);
    if (d.startsWith('0')) d = d.substring(1);
    return '549${_sin15(d)}';
  }
  if (d.startsWith('0')) d = d.substring(1); // 011…
  // sin característica: «15 5555-0000» o «5555-0000» → área 11
  if (d.length == 10 && d.startsWith('15')) return '54911${d.substring(2)}';
  if (d.length == 8) return '54911$d';
  return '549${_sin15(d)}';
}

/// «11 15 5555-0000» → «11 5555-0000» (el 15 de los celulares no va en WhatsApp).
String _sin15(String d) {
  if (d.length == 12) {
    for (final area in [2, 3, 4]) {
      if (d.substring(area, area + 2) == '15') return d.substring(0, area) + d.substring(area + 2);
    }
  }
  return d;
}

/// Link de Google Maps de una dirección: el guardado (si hay) o una búsqueda de la dirección.
Uri linkMapa(String calle, String altura, {String link = ''}) {
  final l = link.trim();
  if (l.isNotEmpty) {
    final u = Uri.tryParse(l.startsWith('http') ? l : 'https://$l');
    if (u != null && (u.scheme == 'https' || u.scheme == 'http')) return u;
  }
  final q = [calle.trim(), altura.trim()].where((x) => x.isNotEmpty).join(' ');
  return Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '$q, Buenos Aires, Argentina'});
}

/// Calle y altura sacadas de un link LARGO de Google Maps («…/maps/place/Ecuador+1460,+C1425…»).
/// Los links cortos (maps.app.goo.gl) no traen la dirección: null.
(String, String)? direccionDeLinkMapa(String link) {
  final u = Uri.tryParse(link.trim());
  if (u == null || !u.host.contains('google')) return null;
  final i = u.pathSegments.indexOf('place');
  final crudo = i >= 0 && i + 1 < u.pathSegments.length ? u.pathSegments[i + 1] : (u.queryParameters['q'] ?? u.queryParameters['query'] ?? '');
  final texto = Uri.decodeComponent(crudo.replaceAll('+', ' ')).split(',').first.trim();
  final m = RegExp(r'^(.*?\D)\s*(\d{1,5})$').firstMatch(texto);
  if (m == null) return null;
  final calle = m[1]!.trim();
  return calle.isEmpty ? null : (calle, m[2]!);
}

Future<void> abrirEnlace(Uri u) async {
  try {
    await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> abrirMapa(String calle, String altura, {String link = ''}) => abrirEnlace(linkMapa(calle, altura, link: link));

Future<void> abrirWhatsApp(String tel) async {
  final n = numeroWhatsApp(tel);
  if (n != null) await abrirEnlace(Uri.https('wa.me', '/$n'));
}

/// Una opción de [menuEnlace]: (icono, texto, acción).
typedef OpcionEnlace = (IconData, String, Future<void> Function());

/// Menú chico con las opciones (en la PC, al lado del dedo/mouse; en el celular, una hoja abajo).
Future<void> menuEnlace(BuildContext context, String titulo, List<OpcionEnlace> opciones, {Offset? donde}) async {
  if (opciones.isEmpty) return;
  if (esCelular || donde == null) {
    final elegida = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(titulo, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          for (final (i, o) in opciones.indexed) ListTile(leading: Icon(o.$1), title: Text(o.$2), onTap: () => Navigator.of(c).pop(i)),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (elegida != null) await opciones[elegida].$3();
    return;
  }
  final caja = Overlay.of(context).context.findRenderObject() as RenderBox;
  final elegida = await showMenu<int>(
    context: context,
    position: RelativeRect.fromRect(donde & const Size(1, 1), Offset.zero & caja.size),
    items: [
      for (final (i, o) in opciones.indexed)
        PopupMenuItem<int>(value: i, child: Row(children: [Icon(o.$1, size: 18), const SizedBox(width: 12), Flexible(child: Text(o.$2, overflow: TextOverflow.ellipsis))])),
    ],
  );
  if (elegida != null) await opciones[elegida].$3();
}

Future<void> _copiar(BuildContext context, String texto, String que) async {
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$que copiado'), duration: const Duration(seconds: 2)));
  }
}

/// El menú del TELÉFONO: WhatsApp, llamar (celular) y copiar.
Future<void> menuTelefono(BuildContext context, String tel, {Offset? donde}) => menuEnlace(context, tel, [
      if (numeroWhatsApp(tel) != null) (Icons.chat_rounded, 'Abrir en WhatsApp', () => abrirWhatsApp(tel)),
      if (esCelular) (Icons.call_rounded, 'Llamar', () => abrirEnlace(Uri(scheme: 'tel', path: tel.replaceAll(RegExp(r'[^0-9+]'), '')))),
      (Icons.copy_rounded, 'Copiar el número', () => _copiar(context, tel, 'Número')),
    ], donde: donde);

/// El menú del MAIL: escribir y copiar.
Future<void> menuMail(BuildContext context, String mail, {Offset? donde}) => menuEnlace(context, mail, [
      (Icons.mail_rounded, 'Escribir un mail', () => abrirEnlace(Uri(scheme: 'mailto', path: mail.trim()))),
      (Icons.copy_rounded, 'Copiar el mail', () => _copiar(context, mail, 'Mail')),
    ], donde: donde);

/// El menú de una DIRECCIÓN: abrir el mapa y copiar.
Future<void> menuDireccion(BuildContext context, String calle, String altura, {String link = '', Offset? donde}) => menuEnlace(context, '$calle $altura'.trim(), [
      (Icons.map_rounded, link.trim().isNotEmpty ? 'Abrir en Google Maps' : 'Buscar en Google Maps', () => abrirMapa(calle, altura, link: link)),
      (Icons.copy_rounded, 'Copiar la dirección', () => _copiar(context, '$calle $altura'.trim(), 'Dirección')),
    ], donde: donde);

/// Envuelve una pieza (un chip, una fila) para que se pueda tocar: manito en la PC, el lugar del
/// toque para el menú y un cartelito al pasar el mouse.
class Tocable extends StatelessWidget {
  const Tocable({super.key, required this.child, required this.alTocar, this.tooltip});
  final Widget child;
  final void Function(Offset donde) alTocar;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget w = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: (d) => alTocar(d.globalPosition), child: child),
    );
    if (tooltip != null && !esCelular) w = Tooltip(message: tooltip!, waitDuration: const Duration(milliseconds: 500), child: w);
    return w;
  }
}
