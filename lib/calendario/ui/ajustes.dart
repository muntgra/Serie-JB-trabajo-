// =====================================================================================
//  AJUSTES — apariencia, avisos, feriados, respaldo, traer de Serie JB, sincronización
// =====================================================================================
//  · Respaldo (.json): todo el calendario. Al importar uno de Calendario JB se elige si SUMARLO a
//    lo que hay o REEMPLAZAR todo (antes se guarda una copia). También entiende:
//      - un respaldo de Serie JB o de Presupuestos JB → trae sus contactos y lugares;
//      - una lista de feriados ([{"fecha": "2028-01-01", "nombre": "Año Nuevo"}, …]).
//  · «Feriados y cumpleaños» exporta solo eso (para pasarlo o tenerlo aparte) y se importa igual.
//  · Guardar archivos: Windows → «Guardar como»; Android → el selector del sistema (canal
//    «calendariojb/guardar_como», MainActivity.kt).
// =====================================================================================

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos/agenda.dart';
import '../datos/feriados.dart';
import '../datos/modelo.dart';
import '../datos/recordatorios.dart';
import '../datos/red.dart';
import '../datos/sistema.dart';
import '../jb/plataforma.dart';
import 'estilo.dart';
import '../../serie/carpetas.dart';

const _canalGuardar = MethodChannel('calendariojb/guardar_como');

/// Guarda un .json donde elija el usuario. Devuelve el nombre o null si canceló.
Future<String?> guardarJson(String nombre, String texto) async {
  final bytes = utf8.encode(texto);
  if (Platform.isAndroid) {
    return _canalGuardar.invokeMethod<String>('guardar', {'nombre': nombre, 'tipo': 'application/json', 'bytes': Uint8List.fromList(bytes)});
  }
  // (la última carpeta de los .json del Calendario: lib/serie/carpetas.dart)
  final lugar = await getSaveLocation(suggestedName: nombre, initialDirectory: CarpetasRecordadas.de('calendario.json'), acceptedTypeGroups: const [XTypeGroup(label: 'Archivo .json', extensions: ['json'])], confirmButtonText: 'Guardar');
  if (lugar == null) return null;
  var ruta = lugar.path;
  if (!ruta.toLowerCase().endsWith('.json')) ruta = '$ruta.json';
  await File(ruta).writeAsBytes(bytes, flush: true);
  CarpetasRecordadas.recordar('calendario.json', ruta);
  return ruta.split(RegExp(r'[\\/]')).last;
}

/// Lee un .json elegido por el usuario (UTF-8 o el «Unicode» del Bloc de notas). null si canceló.
Future<String?> leerJson() async {
  final f = await openFile(
    acceptedTypeGroups: Platform.isAndroid ? const [XTypeGroup(label: 'Archivo .json', mimeTypes: ['application/json', 'text/json', 'text/plain'], extensions: ['json'])] : const [XTypeGroup(label: 'Archivo .json', extensions: ['json'])],
    confirmButtonText: 'Importar',
    initialDirectory: Platform.isAndroid ? null : CarpetasRecordadas.de('calendario.json'),
  );
  if (f == null) return null;
  CarpetasRecordadas.recordar('calendario.json', f.path);
  if (await f.length() > 30 * 1024 * 1024) throw const FormatException('El archivo es demasiado grande.');
  return decodificarTexto(await f.readAsBytes());
}

String decodificarTexto(List<int> b) {
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | (b[i + 1] << 8)]);
  }
  if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) (b[i] << 8) | b[i + 1]]);
  }
  return utf8.decode(b, allowMalformed: true);
}


Future<void> abrirAjustes(BuildContext context, Agenda agenda, {Sincronizador? sincro, Recordatorios? recordatorios, Sistema? sistema}) {
  return abrirVentana(context, ancho: 660, builder: (_) => _Ajustes(agenda: agenda, sincro: sincro, recordatorios: recordatorios, sistema: sistema));
}

class _Ajustes extends StatefulWidget {
  const _Ajustes({required this.agenda, this.sincro, this.recordatorios, this.sistema});
  final Agenda agenda;
  final Sincronizador? sincro;
  final Recordatorios? recordatorios;
  final Sistema? sistema;
  @override
  State<_Ajustes> createState() => _AjustesState();
}

class _AjustesState extends State<_Ajustes> {
  bool? _exactas, _bateria;
  /// Fabricante y marca («xiaomi redmi»): algunas marcas tienen su propio «Inicio automático».
  String _marca = '';
  List<CalendarioGoogle>? _calendarios;
  bool _trayendo = false;

  Agenda get a => widget.agenda;

  @override
  void initState() {
    super.initState();
    a.addListener(_c);
    if (Platform.isAndroid) widget.recordatorios?.puedeExactas().then((v) => mounted ? setState(() => _exactas = v) : null);
    _revisarCelular();
  }

  Future<void> _revisarCelular() async {
    final s = widget.sistema;
    if (s == null) return;
    final b = await s.bateriaLibre();
    final m = await s.fabricante();
    final l = a.googleActivo ? await s.calendarios() : null;
    if (mounted) {
      setState(() {
        _bateria = b;
        _marca = m;
        _calendarios = l;
      });
    }
  }

  List<Widget> _celular(Pal p) {
    final s = widget.sistema!;
    Widget fila(String t, String sub, Widget derecha) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: ts(14, w: FontWeight.w600, c: p.fuerte)),
                Text(sub, style: ts(12.5, c: p.tenue, h: 1.35)),
              ]),
            ),
            const SizedBox(width: 10),
            derecha,
          ]),
        );
    return [
      _seccion(p, Icons.bolt_rounded, 'Celular siempre al día', ayuda: 'Como la app de música: aunque cierres la pantalla, Calendario JB sigue trabajando de fondo (avisos a la hora justa, widget al instante, lo de Gemini entra solo, la PC sincronizada).', [
        fila('Siempre activa', 'Una notificación fija y discreta con lo próximo que tenés. Es lo que evita que Android la duerma.', Switch(
          value: a.siempreActiva,
          onChanged: (v) async {
            a.cambiarSiempreActiva(v);
            v ? await s.iniciarServicio() : await s.detenerServicio();
          },
        )),
        fila(
          'Batería sin restricciones',
          _bateria == true ? 'Listo: Android no la frena para ahorrar batería.' : 'Algunos celulares (Samsung, Xiaomi, Motorola…) cierran las apps para ahorrar batería. Tocá «Permitir» y elegí «Permitir» o «Sin restricciones».',
          _bateria == true
              ? Icon(Icons.check_circle_rounded, color: p.verde)
              : Boton('Permitir', tipo: 'secundario', onTap: () async {
                  await s.pedirBateria();
                  await Future<void>.delayed(const Duration(seconds: 2));
                  await _revisarCelular();
                }),
        ),
        if (RegExp('xiaomi|redmi|poco|huawei|honor|oppo|realme|vivo|iqoo|oneplus|asus').hasMatch(_marca))
          fila(
            'Inicio automático',
            'En este celular la marca no deja que la app vuelva a arrancar sola si no lo permitís: en la lista, activá «Serie JB».',
            Boton('Abrir', tipo: 'secundario', onTap: () => s.abrirAutoinicio()),
          ),
      ]),
      _seccion(p, Icons.mic_rounded, 'Google Calendar y Gemini', ayuda: 'Decile a Gemini «agendame el martes a las 10 cambiar el tablero en Av. Siempreviva 742» (o agendalo en Google Calendar) y aparece solo acá y en el widget, en segundos. Solo se LEE tu calendario de Google: nunca se cambia nada ahí. Si cambiás algo acá, lo de acá manda.', [
        fila('Traer lo de Google Calendar', s.estadoGoogle.value ?? (a.googleActivo ? 'Activado' : 'Apagado'), Switch(
          value: a.googleActivo,
          onChanged: (v) async {
            final msg = await s.activarGoogle(v);
            if (msg != null && mounted) aviso(context, msg);
            await _revisarCelular();
          },
        )),
        if (a.googleActivo) ...[
          Text('De qué calendarios', style: ts(13, w: FontWeight.w600, c: p.suave)),
          const SizedBox(height: 4),
          if (_calendarios == null) const LinearProgressIndicator(),
          for (final c in _calendarios ?? const <CalendarioGoogle>[])
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                final l = {...a.googleCalendarios};
                l.contains(c.id) ? l.remove(c.id) : l.add(c.id);
                a.cambiarGoogle(calendarios: l.toList());
                s.traerGoogle();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  IgnorePointer(child: Checkbox(value: a.googleCalendarios.contains(c.id), onChanged: (_) {})),
                  Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(c.color | 0xFF000000), shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.nombre, style: ts(13.5, c: p.fuerte)),
                      if (c.cuenta.isNotEmpty && c.cuenta != c.nombre) Text(c.cuenta, style: ts(12, c: p.tenue)),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Text('Lo que entra, entra como', style: ts(13, w: FontWeight.w600, c: p.suave)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in [TipoEvento.trabajo, TipoEvento.personal, TipoEvento.recordatorio])
              ChoiceChip(avatar: Icon(iconoTipo(t), size: 16, color: colorTipo(t)), label: Text(t.nombre), selected: a.tipoGoogle == t, onSelected: (_) => a.cambiarGoogle(tipo: t)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Boton(_trayendo ? 'Trayendo…' : 'Traer ahora', icono: Icons.download_rounded, tipo: 'secundario', onTap: _trayendo
                ? null
                : () async {
                    setState(() => _trayendo = true);
                    final m = await s.traerGoogle();
                    if (!mounted) return;
                    setState(() => _trayendo = false);
                    if (m != null) aviso(context, m);
                  }),
          ]),
        ],
      ]),
    ];
  }

  @override
  void dispose() {
    a.removeListener(_c);
    super.dispose();
  }

  void _c() => mounted ? setState(() {}) : null;

  Widget _seccion(Pal p, IconData i, String t, List<Widget> hijos, {String? ayuda}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.hundido, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(i, size: 19, color: p.azul),
            const SizedBox(width: 10),
            Text(t, style: ts(15, w: FontWeight.w800, c: p.fuerte)),
          ]),
          if (ayuda != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(ayuda, style: ts(12.5, c: p.tenue, h: 1.4))),
          const SizedBox(height: 12),
          ...hijos,
        ]),
      );

  Future<void> _agregarFeriado() => agregarFechaFija(context, a);

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final anios = {for (final f in feriadosDeFabrica) f.fecha.substring(0, 4)}.toList()..sort();
    return Ventana(
      titulo: 'Ajustes',
      icono: Icons.tune_rounded,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _seccion(p, Icons.notifications_active_rounded, 'Avisos', ayuda: esCelular
            ? 'Suenan fuerte (con el sonido de alarma), vibran y repiten el sonido hasta que los mirás, aunque la app esté cerrada o el celular bloqueado. Lo de la agenda avisa SIEMPRE a la hora, además del aviso que elijas.'
            : 'Suena la alarma de Windows, titila la barra de tareas, sale el globito junto al reloj y la ventana se abre con el aviso grande. Lo de la agenda avisa SIEMPRE a la hora, además del aviso que elijas.', [
          Text('Aviso de antes que se propone al agendar', style: ts(13, w: FontWeight.w600, c: p.suave)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in opcionesAviso.where((m) => m > 0)) ChoiceChip(label: Text(textoAviso(m)), selected: a.avisoPorDefecto == m, onSelected: (_) => a.cambiarAvisoPorDefecto(m)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Boton('Probar un aviso ahora', icono: Icons.campaign_rounded, onTap: () => widget.recordatorios?.probar()),
            if (Platform.isAndroid)
              Boton('Permitir avisos', icono: Icons.notifications_active_rounded, tipo: 'secundario', onTap: () async {
                final ok = await widget.recordatorios?.pedirPermiso() ?? false;
                if (mounted) aviso(context, ok ? 'Listo: los avisos están permitidos' : 'Android no dejó: activalos en Ajustes del celular → Apps → Calendario JB → Notificaciones');
              }),
            if (Platform.isAndroid && _exactas == false)
              Boton('Avisos a la hora justa', icono: Icons.alarm_rounded, tipo: 'secundario', onTap: () async {
                await widget.recordatorios?.pedirExactas();
                final v = await widget.recordatorios?.puedeExactas();
                if (mounted) setState(() => _exactas = v);
              }),
          ]),
          if (Platform.isAndroid && _exactas == false) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Ahora los avisos pueden llegar unos minutos tarde. Tocá «Avisos a la hora justa» y activalo.', style: ts(12.5, c: p.ambar))),
        ]),
        _seccion(p, Icons.calendar_month_rounded, 'El calendario', [
          Text('Lo de la agenda que ya pasó', style: ts(13, w: FontWeight.w600, c: p.suave)),
          Padding(padding: const EdgeInsets.only(top: 2, bottom: 8), child: Text('Apenas pasa queda en gris con un ✓ (ya está). Después de unos días se borra solo: la agenda es para acordarte, lo que queda va al Registro de Trabajo. Lo borrado queda 30 días en la papelera.', style: ts(12.5, c: p.tenue, h: 1.35))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in const [1, 3, 7, 15, 30, 0]) ChoiceChip(label: Text(d == 0 ? 'No borrar nunca' : (d == 1 ? 'Se borra al otro día' : 'Se borra a los $d días')), selected: a.diasBorrar == d, onSelected: (_) => a.cambiarDiasBorrar(d)),
          ]),
          const SizedBox(height: 14),
          Text('La semana empieza el', style: ts(13, w: FontWeight.w600, c: p.suave)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: const Text('Domingo'), selected: a.semanaDomingo, onSelected: (_) => a.cambiarSemana(true)),
            ChoiceChip(label: const Text('Lunes'), selected: !a.semanaDomingo, onSelected: (_) => a.cambiarSemana(false)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Fechas especiales', style: ts(14, w: FontWeight.w600, c: p.fuerte)),
                Text('Día de la Madre, del Padre, del Amigo, de las Infancias, San Valentín…', style: ts(12.5, c: p.tenue)),
              ]),
            ),
            Switch(value: a.verEspeciales, onChanged: a.cambiarEspeciales),
          ]),
        ]),
        _seccion(p, Icons.flag_rounded, 'Feriados', ayuda: 'Ya vienen los feriados de Argentina de ${anios.join(' y ')}. Cuando el Gobierno publique uno nuevo (o si querés una fecha propia), agregalo acá.', [
          for (final f in a.feriadosExtra)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Icon(Icons.circle, size: 8, color: colorFecha(f.clase)),
                const SizedBox(width: 10),
                Text(fechaCorta(diaDe(f.fecha)!), style: ts(13, w: FontWeight.w700, c: p.suave)),
                Text(' ${diaDe(f.fecha)!.year}', style: ts(13, c: p.apagado)),
                const SizedBox(width: 10),
                Expanded(child: Text(f.nombre, overflow: TextOverflow.ellipsis, style: ts(13.5, c: p.fuerte))),
                IconButton(tooltip: 'Quitar', icon: Icon(Icons.close_rounded, size: 18, color: p.apagado), onPressed: () => a.quitarFeriado(f)),
              ]),
            ),
          Row(children: [Boton('Agregar una fecha', icono: Icons.add_rounded, tipo: 'secundario', onTap: _agregarFeriado)]),
        ]),
        if (widget.sistema != null) ..._celular(p),
        Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Calendario JB · versión $versionApp · Javier Boccanera', style: ts(12, c: p.apagado)),
          ),
        ),
      ]),
    );
  }
}

/// Guarda el respaldo .json (todo, o [soloFijas]: solo feriados agregados y cumpleaños / fechas).
Future<void> exportarRespaldo(BuildContext context, Agenda a, {bool soloFijas = false}) async {
  try {
    final String texto;
    final String nombre;
    if (soloFijas) {
      texto = const JsonEncoder.withIndent(' ').convert({
        'type': tipoRespaldo,
        'app': 'Calendario JB - feriados y cumpleaños',
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'eventos': [for (final e in a.eventos.values) if (e.tipo == TipoEvento.cumple || e.tipo == TipoEvento.fecha) e.toJson()],
        'feriados': [for (final f in a.feriadosExtra) f.toJson()],
      });
      nombre = 'Calendario JB - feriados y cumpleaños.json';
    } else {
      texto = a.respaldoTexto();
      // (nombre fácil de reemplazar: uno por mes, como el de Serie JB)
      final d = DateTime.now();
      nombre = 'Calendario JB - Respaldo ${d.year}-${d.month.toString().padLeft(2, '0')}.json';
    }
    final n = await guardarJson(nombre, texto);
    if (n != null && context.mounted) aviso(context, 'Guardado: $n');
  } catch (_) {
    if (context.mounted) aviso(context, 'No se pudo guardar el archivo.');
  }
}

/// Importa un .json: respaldo propio (sumar o reemplazar), de Serie JB / Presupuestos JB o feriados.
Future<void> importarRespaldo(BuildContext context, Agenda a) async {
  try {
    final texto = await leerJson();
    if (texto == null || !context.mounted) return;
    var reemplazar = false;
    Object? d;
    try {
      d = jsonDecode(texto.replaceFirst('\uFEFF', ''));
    } catch (_) {}
    if (d is Map && d['type'] == tipoRespaldo && (d['eventos'] is List) && (d['eventos'] as List).length > 3) {
      final r = await showDialog<int>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¿Cómo lo traigo?'),
          content: const Text('Es un respaldo de Calendario JB. Podés sumarlo a lo que ya tenés, o dejar todo exactamente como el respaldo (antes se guarda una copia de lo de ahora).'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(c, 2), child: const Text('Reemplazar todo')),
            FilledButton(onPressed: () => Navigator.pop(c, 1), child: const Text('Sumar')),
          ],
        ),
      );
      if (r == null) return;
      reemplazar = r == 2;
    }
    final msg = a.importar(texto, reemplazar: reemplazar);
    if (context.mounted) aviso(context, msg);
  } on FormatException catch (e) {
    if (context.mounted) aviso(context, e.message);
  } catch (_) {
    if (context.mounted) aviso(context, 'No se pudo leer el archivo. Probá copiarlo a Descargas y volvé a intentar.');
  }
}

/// Agregar una fecha (feriado nuevo, no laborable o fecha especial propia). Con la ventana de la
/// app (antes era un cartel de Android que no combinaba y cortaba la fecha).
Future<void> agregarFechaFija(BuildContext context, Agenda a) async {
  final nombre = TextEditingController();
  var dia = DateTime.now();
  var clase = ClaseFecha.feriado;
  String? error;
  final f = await abrirVentana<FechaFija>(
    context,
    ancho: 520,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final p = Pal.de(c);
      void agregar() {
        if (nombre.text.trim().isEmpty) {
          set(() => error = 'Poné el nombre de la fecha.');
          return;
        }
        Navigator.pop(c, FechaFija(isoDia(dia), nombre.text.trim(), clase));
      }

      return Ventana(
        titulo: 'Agregar una fecha',
        subtitulo: 'Un feriado nuevo o una fecha tuya',
        icono: Icons.flag_rounded,
        color: colorFecha(clase),
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          etiqueta(p, 'Nombre'),
          TextField(controller: nombre, autofocus: !esCelular, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => agregar(), decoration: const InputDecoration(hintText: 'Ej.: Día del Electricista')),
          const SizedBox(height: 16),
          etiqueta(p, 'Qué día'),
          Align(
            alignment: Alignment.centerLeft,
            child: Tocable(
              onTap: () async {
                final d = await showDatePicker(context: c, initialDate: dia, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) set(() => dia = d);
              },
              radio: 12,
              color: p.hundido,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.calendar_today_rounded, size: 16, color: p.azul),
                const SizedBox(width: 8),
                Flexible(child: Text(mayus(fechaLarga(dia, conAnio: true)), style: ts(14, w: FontWeight.w600, c: p.fuerte))),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          etiqueta(p, 'Qué es'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, t) in [(ClaseFecha.feriado, 'Feriado'), (ClaseFecha.noLaborable, 'No laborable'), (ClaseFecha.especial, 'Fecha especial')])
              Tocable(
                onTap: () => set(() => clase = k),
                radio: 11,
                color: clase == k ? colorFecha(k).withValues(alpha: p.oscuro ? 0.22 : 0.12) : p.hundido,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Text(t, style: ts(13.5, w: FontWeight.w700, c: clase == k ? colorFecha(k) : p.suave)),
              ),
          ]),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: ts(13, w: FontWeight.w600, c: p.rojo))),
        ]),
        pie: Row(children: [
          const Spacer(),
          Boton('Cancelar', tipo: 'secundario', onTap: () => Navigator.pop(c)),
          const SizedBox(width: 8),
          Boton('Agregar', icono: Icons.check_rounded, onTap: agregar),
        ]),
      );
    }),
  );
  nombre.dispose();
  if (f != null) a.agregarFeriado(f);
}
