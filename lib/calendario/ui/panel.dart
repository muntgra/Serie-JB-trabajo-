// =====================================================================================
//  PANEL LATERAL «Gestión y Datos» (☰) — como en las otras apps JB (Registro de Gastos)
// =====================================================================================
//  Entra desde la izquierda con el fondo oscurecido. Se abre con ☰, tocando el logo del
//  encabezado o ARRASTRANDO desde el borde izquierdo; se cierra tocando afuera, con la X, con Esc
//  o arrastrando hacia la izquierda. Secciones ORDENADAS POR USO (cada una dice para qué sirve):
//    Día a día ........ Nuevo en la agenda (Ctrl+N), Nueva fecha para recordar, Buscar en todo
//                       (Ctrl+K / Ctrl+F), Prompt para la IA y Pegar de la IA (lib/ui/ia.dart), ¿Qué pasó?
//    Tus datos ........ Hechos, Contactos, Lugares, Papelera.
//    Ajustes .......... avisos (probarlos), cuánto queda lo que ya pasó, la semana, feriados propios
//                       (y en el celular: siempre activa, batería, Google Calendar / Gemini).
//    Sincronización ... con el celular / con la PC (puntito: verde al día, ámbar esperando).
//    Respaldo ......... estado del guardado, exportar TODO (un solo archivo) e importar.
//    Apariencia ....... Automático (claro de 7 a 19, oscuro de noche), Claro, Oscuro. Es el ÚNICO
//                       lugar del tema (el botón del encabezado se cambió por «Buscar en todo»).
//  Auditoría dic 2026: se sacaron «Agregar una fecha» (está en Ajustes → Feriados) y «Exportar
//  feriados y cumpleaños» (exportar es todo, punto).
// =====================================================================================

import '../../serie/cambiar.dart';
import '../../serie/secciones.dart' show Seccion, serie;
import 'package:flutter/material.dart';

import '../datos/agenda.dart';
import '../datos/modelo.dart';
import '../datos/recordatorios.dart';
import '../datos/red.dart';
import '../datos/sistema.dart';
import 'ajustes.dart';
import 'buscar.dart';
import 'ia.dart';
import 'estilo.dart';
import 'evento.dart';
import 'gestion.dart';
import 'revisar.dart';
import 'sincro_ui.dart';

class PanelLateral extends StatelessWidget {
  const PanelLateral({super.key, required this.abierto, required this.agenda, required this.alCerrar, this.sincro, this.sistema, this.recordatorios, this.ahora});
  final bool abierto;
  final Agenda agenda;
  final VoidCallback alCerrar;
  final Sincronizador? sincro;
  final Sistema? sistema;
  final Recordatorios? recordatorios;
  final DateTime? ahora;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final w = ancho >= 768 ? 420.0 : ancho;
    void accion(Future<void> Function() f) {
      alCerrar();
      f();
    }

    (Color, Color) tono(Color c) => (c.withValues(alpha: p.oscuro ? 0.18 : 0.1), p.oscuro ? Color.lerp(c, Colors.white, 0.3)! : c);
    final azul = tono(const Color(0xFF2563EB)), rosa = tono(const Color(0xFFDB2777)), ambar = tono(const Color(0xFFD97706));
    final verde = tono(const Color(0xFF059669)), violeta = tono(const Color(0xFF7C3AED)), gris = tono(const Color(0xFF71717A));
    final teal = tono(const Color(0xFF0D9488)), cielo = tono(const Color(0xFF0284C7));

    Widget tarjeta(IconData icono, (Color, Color) t, String titulo, String sub, VoidCallback onTap, {String? atajo, Color? punto}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _Tarjeta(icono: icono, fondo: t.$1, color: t.$2, titulo: titulo, sub: sub, onTap: onTap, atajo: ancho >= 640 ? atajo : null, punto: punto),
        );
    Widget seccion(String t, String ayuda) => Padding(
          padding: const EdgeInsets.only(left: 6, right: 6, bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.toUpperCase(), style: ts(11.5, w: FontWeight.w800, c: p.suave, ls: 1)),
            const SizedBox(height: 3),
            Text(ayuda, style: ts(12, c: p.tenue, h: 1.35)),
          ]),
        );
    const entre = SizedBox(height: 20);
    final revisar = agenda.paraRevisar(ahora: ahora).length;
    final papelera = agenda.papelera().length;

    final panel = Container(
      width: w,
      height: double.infinity,
      decoration: BoxDecoration(color: p.oscuro ? const Color(0xFF18181B) : Colors.white, border: Border(right: BorderSide(color: p.borde))),
      child: Column(children: [
        Container(
          padding: EdgeInsets.fromLTRB(22, 18 + MediaQuery.paddingOf(context).top, 12, 18),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
          child: Row(children: [
            const Logo(size: 34),
            const SizedBox(width: 12),
            Expanded(child: Text('Gestión y Datos', style: ts(20, w: FontWeight.w700, c: p.fuerte))),
            IconButton(onPressed: alCerrar, tooltip: 'Cerrar el menú', icon: Icon(Icons.close_rounded, color: p.tenue)),
          ]),
        ),
        Expanded(
          child: ListView(padding: EdgeInsets.fromLTRB(18, 22, 18, 22 + MediaQuery.paddingOf(context).bottom), children: [
            // (Serie JB: la fila para ir a la pantalla general o a otra sección)
            if (hayCambiarSeccion) ...[CambiarSeccion(aca: Seccion.calendario, antes: alCerrar), const SizedBox(height: 22)],
            seccion('Día a día', 'Lo que más vas a usar: anotar, buscar y contestar lo que pasó.'),
            tarjeta(Icons.event_note_rounded, azul, 'Nuevo en la agenda', 'Trabajo, cita o recordatorio. Avisa con alarma y cuando pasa queda en gris', () => accion(() => editarEvento(context, agenda, dia: ahora)), atajo: 'Ctrl N'),
            tarjeta(Icons.star_rounded, rosa, 'Nueva fecha para recordar', 'Cumpleaños, aniversarios y lo que se repite. No se borra nunca', () => accion(() => editarEvento(context, agenda, dia: ahora, permanente: true))),
            tarjeta(Icons.auto_awesome_rounded, violeta, 'Prompt para la IA', 'Agendar dictándole a un chat: ver, editar y copiar el prompt', () => accion(() => abrirPromptIA(context, agenda, ahora: ahora))),
            tarjeta(Icons.content_paste_go_rounded, violeta, 'Pegar de la IA', 'El código que te dio el chat: ves cómo queda y lo agregás', () => accion(() => abrirPegarIA(context, agenda, ahora: ahora))),
            tarjeta(Icons.search_rounded, cielo, 'Buscar en todo', 'Un nombre, una calle o un teléfono: su cumpleaños, sus trabajos, su contacto…', () => accion(() => abrirBusqueda(context, agenda, ahora: ahora)), atajo: 'Ctrl K'),
            if (revisar > 0) tarjeta(Icons.help_rounded, ambar, '¿Qué pasó?', revisar == 1 ? 'Un trabajo ya pasó: contame cómo salió' : '$revisar trabajos ya pasaron: contame cómo salieron', () => accion(() => abrirRevisar(context, agenda, ahora: ahora))),
            entre,
            seccion('Tus datos', 'Lo terminado, tu gente, tus direcciones y lo que borraste.'),
            tarjeta(Icons.task_alt_rounded, verde, 'Hechos', agenda.hechos.isEmpty ? 'Los trabajos terminados (30 días), con lo cobrado' : '${agenda.hechos.length} en los últimos 30 días, con lo cobrado', () => accion(() => abrirHechos(context, agenda))),
            tarjeta(Icons.contacts_rounded, violeta, 'Contactos', '${agenda.contactos.length} · los mismos de toda Serie JB: WhatsApp, llamar, Maps', () => accion(() => abrirContactos(context, agenda))),
            tarjeta(Icons.place_rounded, violeta, 'Lugares', '${agenda.lugares.length} · las direcciones de tus trabajos, con su mapa', () => accion(() => abrirLugares(context, agenda))),
            tarjeta(Icons.delete_outline_rounded, gris, 'Papelera', papelera == 0 ? 'Vacía' : '$papelera ${papelera == 1 ? 'cosa borrada' : 'cosas borradas'} (se pueden recuperar 30 días)', () => accion(() => abrirPapelera(context, agenda))),
            entre,
            seccion('Ajustes', 'Cómo y cuándo avisa, cuánto queda lo que ya pasó, la semana y tus feriados.'),
            tarjeta(Icons.notifications_active_rounded, ambar, 'Avisos y preferencias', sistema != null ? 'Probar la alarma, lo que ya pasó, feriados, siempre activa, Gemini…' : 'Probar la alarma, lo que ya pasó, la semana, feriados propios…', () => accion(() => abrirAjustes(context, agenda, sincro: sincro, recordatorios: recordatorios, sistema: sistema))),
            tarjeta(Icons.help_outline_rounded, gris, 'Cómo funciona', 'Agenda o Para recordar, cada tipo, los avisos y qué pasa después', () => accion(() => abrirGuia(context))),
            entre,
            // (dentro de Serie JB la sincronización es UNA sola, en la pantalla general)
            if (sincro != null && serie == null) ...[
              seccion('Sincronización', 'La PC y el celular con los mismos datos, solo por el Wi-Fi de tu casa.'),
              ListenableBuilder(
                listenable: sincro!,
                builder: (c, _) => tarjeta(Icons.wifi_rounded, azul, sincro!.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC', textoEstado(sincro!), () => accion(() => abrirSincro(context, sincro!)), punto: colorEstado(p, sincro!.estado)),
              ),
              entre,
            ],
            seccion('Respaldo', 'Todo se guarda solo, al instante. Esto es para tener una copia aparte o pasar tus datos.'),
            _EstadoGuardado(agenda: agenda),
            const SizedBox(height: 10),
            tarjeta(Icons.data_object_rounded, teal, 'Exportar todo (.json)', 'Una copia de TODO: agenda, fechas, hechos, contactos, lugares y feriados', () => accion(() => exportarRespaldo(context, agenda))),
            tarjeta(Icons.move_to_inbox_rounded, teal, 'Importar (.json)', 'Un respaldo del Calendario (de acá o de la app suelta Calendario JB). Suma, no borra lo que tenés', () => accion(() => importarRespaldo(context, agenda))),
            entre,
            seccion('Apariencia', 'Claro, oscuro o que cambie solo según la hora. Es de este aparato.'),
            SelectorTema(agenda: agenda),
          ]),
        ),
      ]),
    );
    return Stack(children: [
      IgnorePointer(
        ignoring: !abierto,
        child: AnimatedOpacity(
          opacity: abierto ? 1 : 0,
          duration: Ritmo.ventana,
          child: GestureDetector(onTap: alCerrar, child: Container(color: const Color(0x99000000))),
        ),
      ),
      AnimatedPositioned(
        duration: Ritmo.ventana,
        curve: Ritmo.entra,
        left: abierto ? 0 : -w - 2,
        top: 0,
        bottom: 0,
        child: Material(type: MaterialType.transparency, child: panel),
      ),
    ]);
  }
}

class _Tarjeta extends StatefulWidget {
  const _Tarjeta({required this.icono, required this.fondo, required this.color, required this.titulo, required this.sub, required this.onTap, this.atajo, this.punto});
  final IconData icono;
  final Color fondo, color;
  final String titulo, sub;
  final VoidCallback onTap;
  final String? atajo;
  final Color? punto;
  @override
  State<_Tarjeta> createState() => _TarjetaState();
}

class _TarjetaState extends State<_Tarjeta> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: Ritmo.toque,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _h ? (p.oscuro ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03)) : (p.oscuro ? const Color(0xFF131315) : Colors.white),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.borde),
            boxShadow: [BoxShadow(color: p.sombra, blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Row(children: [
            AnimatedScale(
              scale: _h ? 1.1 : 1,
              duration: Ritmo.toque,
              child: Stack(clipBehavior: Clip.none, children: [
                Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: widget.fondo, borderRadius: BorderRadius.circular(12)), child: Icon(widget.icono, size: 21, color: widget.color)),
                if (widget.punto != null)
                  Positioned(
                    right: -3,
                    top: -3,
                    child: Container(width: 13, height: 13, decoration: BoxDecoration(color: widget.punto, shape: BoxShape.circle, border: Border.all(color: p.oscuro ? const Color(0xFF131315) : Colors.white, width: 2.5))),
                  ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w700, c: p.fuerte)),
                const SizedBox(height: 2),
                Text(widget.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave, h: 1.3)),
              ]),
            ),
            if (widget.atajo != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.borde)),
                child: Text(widget.atajo!, style: ts(10, w: FontWeight.w700, c: p.suave)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Automático / Claro / Oscuro (también lo usa Ajustes).
class SelectorTema extends StatelessWidget {
  const SelectorTema({super.key, required this.agenda});
  final Agenda agenda;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    Widget opcion(String modo, String texto, IconData icono) {
      final on = agenda.modoTema == modo;
      return Expanded(
        child: Tocable(
          onTap: () => agenda.elegirTema(modo),
          radio: 12,
          borde: false,
          color: on ? (p.oscuro ? Colors.white.withValues(alpha: 0.12) : Colors.white) : Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            Icon(icono, size: 20, color: on ? p.fuerte : p.tenue),
            const SizedBox(height: 4),
            Text(texto, style: ts(12, w: on ? FontWeight.w700 : FontWeight.w500, c: on ? p.fuerte : p.suave)),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde)),
        child: Row(children: [
          opcion('auto', 'Automático', Icons.brightness_auto_rounded),
          const SizedBox(width: 4),
          opcion('light', 'Claro', Icons.light_mode_rounded),
          const SizedBox(width: 4),
          opcion('dark', 'Oscuro', Icons.dark_mode_rounded),
        ]),
      ),
      if (agenda.modoTema == 'auto') Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Text('Automático: claro de 7:00 a 18:59 y oscuro de noche.', style: ts(12, c: p.tenue))),
    ]);
  }
}

/// Cómo está el guardado automático.
class _EstadoGuardado extends StatelessWidget {
  const _EstadoGuardado({required this.agenda});
  final Agenda agenda;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final color = agenda.sucio ? const Color(0xFFF59E0B) : const Color(0xFF10B981);
    final t = agenda.savedAt > 0 ? DateTime.fromMillisecondsSinceEpoch(agenda.savedAt) : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borde)),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(agenda.sucio ? 'Guardando…' : 'Todo guardado', style: ts(13.5, w: FontWeight.w700, c: p.fuerte)),
            const SizedBox(height: 3),
            Text('Cada cambio se guarda solo, con copias diarias y mensuales.', style: ts(12, c: p.suave, h: 1.35)),
            if (t != null) Text('Último guardado: ${cuandoEs(t).toLowerCase()} a las ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}', style: ts(12, c: p.suave, h: 1.35)),
          ]),
        ),
      ]),
    );
  }
}

/// «Cómo funciona»: la guía corta de la app (qué va en cada lado, los tipos y los avisos).
Future<void> abrirGuia(BuildContext context) => abrirVentana(context, ancho: 640, builder: (ctx) {
      final p = Pal.de(ctx);
      Widget bloque(IconData icono, Color color, String titulo, String texto) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)), child: Icon(icono, size: 19, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ts(14.5, w: FontWeight.w800, c: p.fuerte)),
                  const SizedBox(height: 3),
                  Text(texto, style: ts(13, c: p.suave, h: 1.45)),
                ]),
              ),
            ]),
          );
      Widget sub(String t) => Padding(padding: const EdgeInsets.only(top: 6, bottom: 10), child: Text(t.toUpperCase(), style: ts(11.5, w: FontWeight.w800, c: p.tenue, ls: 1)));
      return Ventana(
        titulo: 'Cómo funciona',
        subtitulo: 'Una agenda para acordarte, no un registro',
        icono: Icons.help_outline_rounded,
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          sub('Dos lados'),
          bloque(Icons.event_note_rounded, const Color(0xFF2563EB), 'Agenda (azul)', 'Lo que tenés que hacer un día y hora: es una nota para que no se te pase. Te avisa con alarma, sonido y vibración. Cuando la hora pasa se pone en gris con un ✓ («ya pasó») y unos días después se borra solo (los días se eligen en Avisos y preferencias). Lo que querés guardar para siempre va al Registro de Trabajo.'),
          bloque(Icons.star_rounded, const Color(0xFFDB2777), 'Para recordar (rosa)', 'Lo que vuelve siempre: cumpleaños, aniversarios, una fecha importante o algo que se repite. No se borra nunca y avisa todos los años (o cada vez que se repite).'),
          sub('Los tipos'),
          bloque(Icons.handyman_rounded, colorTipo(TipoEvento.trabajo), 'Trabajo', 'Una obra, una instalación, un presupuesto para ir a ver. Lleva dirección, cliente, teléfono e importe. Avisa como todos, y cuando pasa te pregunta «¿Qué pasó?»: si lo hiciste va a Hechos con lo cobrado.'),
          bloque(Icons.person_rounded, colorTipo(TipoEvento.personal), 'Cita o algo personal', 'Médico, trámite, una salida, buscar algo: lo tuyo que no es trabajo. Avisa igual que un trabajo.'),
          bloque(Icons.notifications_rounded, colorTipo(TipoEvento.recordatorio), 'Recordatorio', 'Una cosa suelta para acordarte a una hora: «comprar cable», «llamar a Betty», «pagar la luz». Sin dirección ni cliente.'),
          bloque(Icons.cake_rounded, colorTipo(TipoEvento.cumple), 'Cumpleaños', 'Para recordar: si ponés el año de nacimiento te dice cuántos cumple.'),
          bloque(Icons.star_rounded, colorTipo(TipoEvento.fecha), 'Aniversario o fecha', 'Para recordar: un aniversario o una fecha que vuelve cada año (con los años que pasaron).'),
          sub('Los avisos'),
          bloque(Icons.alarm_rounded, const Color(0xFFEF4444), 'Siempre a la hora', 'Todo lo de la agenda avisa SIEMPRE a la hora justa, más los avisos de antes que elijas (10 min, 1 h, 1 día…). En el celular suena como alarma, vibra fuerte e insiste hasta que lo mirás; en la PC suena la alarma de Windows, titila la barra de tareas y aparece una tarjeta grande arriba. Probalo en Avisos y preferencias → «Probar un aviso ahora».'),
          bloque(Icons.auto_awesome_rounded, const Color(0xFF7C3AED), 'Agendar con la IA', 'En «Prompt para la IA» copiás el prompt (lo podés ver y editar) y lo pegás en un chat (Claude, ChatGPT, Gemini). Le contás lo que hay que agendar como a una persona y te devuelve un código. En «Pegar de la IA» (también en el pie de «Nuevo») lo pegás, ves cómo queda y lo agregás. El teléfono y la dirección se completan solos desde tus Contactos.'),
          bloque(Icons.search_rounded, const Color(0xFF0284C7), 'Buscar en todo', 'Escribí un nombre y aparece todo lo que tenga que ver: cumpleaños, trabajos, citas, hechos, contactos, lugares y feriados.'),
        ]),
      );
    });
