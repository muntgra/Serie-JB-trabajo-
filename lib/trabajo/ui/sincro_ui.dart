// =====================================================================================
//  VENTANAS: SINCRONIZACIÓN, PAPELERA Y COPIAS AUTOMÁTICAS
// =====================================================================================
//  · «Sincronizar»: pensada para entenderse de un vistazo. Muestra UNA cosa según el momento:
//      apagada       → qué es y un botón «Activar»;
//      sin conectar  → PC: un QR grande (y el código abajo); celular: «Escaneá el QR de la PC»
//                      o «Ingresar código»;
//      conectados    → una tarjeta de estado con puntito de color (verde al día / ámbar
//                      esperando) y lo último que pasó.
//    Lo demás (aparatos conectados, versiones reemplazadas, dirección a mano, apagar) va
//    plegado en «Más opciones».
//  · «Papelera»: jornadas borradas de los últimos 180 días; cada una se abre para ver todo y se
//    puede Restaurar o Borrar definitivamente; abajo «Vaciar papelera».
//  · «Copias automáticas»: las copias diarias y mensuales que hace la app sola, con Restaurar.
//  La lógica está en lib/datos/red.dart (Sincronizador), lib/datos/registro.dart y almacen.dart.
// =====================================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../datos/red.dart';
import '../datos/registro.dart';
import '../datos/sincro.dart';
import '../datos/util.dart';
import 'acciones.dart';
import 'estilo.dart';
import '../../serie/movimiento.dart';
import 'iconos.dart';
import 'nota_vista.dart';

const _verde = Color(0xFF10B981);
const _ambar = Color(0xFFF59E0B);
const _gris = Color(0xFFA1A1AA);

/// Color del puntito de estado.
Color colorEstado(EstadoSincro e) => switch (e) {
      EstadoSincro.alDia => _verde,
      EstadoSincro.esperando => _ambar,
      _ => _gris,
    };

/// «hace 3 minutos», «hace 2 horas», o la fecha.
String haceCuanto(int ms) {
  if (ms <= 0) return 'nunca';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inSeconds < 60) return 'recién';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} ${d.inMinutes == 1 ? 'minuto' : 'minutos'}';
  if (d.inHours < 24) return 'hace ${d.inHours} ${d.inHours == 1 ? 'hora' : 'horas'}';
  return 'el ${selloGuardado(ms)}';
}

Future<void> abrirSincronizacion(BuildContext context, Sincronizador s) =>
    abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _VentanaSincro(s: s));

/// Pregunta antes de una sincronización que borraría mucho de golpe.
Future<bool> confirmarBorradosGrandes(BuildContext context, ResultadoFusion r) {
  final aca = r.enA.jornadasBorradas + r.enA.otrosBorrados, alla = r.enB.jornadasBorradas + r.enB.otrosBorrados;
  final partes = [
    if (aca > 0) 'en este celular se borrarían ${r.enA.texto()}',
    if (alla > 0) 'en la PC se borrarían ${r.enB.texto()}',
  ];
  return confirmar(context, '¿Borrar todo eso?',
      'Esta sincronización: ${partes.join(' y ')}. Si no lo hiciste a propósito (por ejemplo, importaste un respaldo viejo), cancelá. Si confirmás, igual queda todo en la papelera.');
}

/// Abre el link del QR en el celular: pregunta y conecta.
Future<void> conectarDesdeLink(BuildContext context, Sincronizador s, Uri u) async {
  final l = Sincronizador.leerLink(u);
  if (l == null) return;
  if (s.otro?.id == l.id && s.activa) {
    aviso(context, 'Ya estás conectado con ${l.nombre}');
    return;
  }
  final ok = await elegir<bool>(context, '¿Conectar con ${l.nombre}?', 'Este celular y esa PC quedan sincronizados por el Wi-Fi de casa, de forma permanente (hasta que los desconectes).', [('Cancelar', false, false), ('Conectar', true, true)]);
  if (ok != true || !context.mounted) return;
  final error = await s.conectarConLink(u);
  if (!context.mounted) return;
  if (error == null) {
    aviso(context, 'Conectado con ${l.nombre}. Desde ahora se sincronizan solos.');
  } else {
    dialogo(context, 'No se pudo conectar', error);
  }
}

class _VentanaSincro extends StatefulWidget {
  const _VentanaSincro({required this.s});
  final Sincronizador s;
  @override
  State<_VentanaSincro> createState() => _VentanaSincroState();
}

class _VentanaSincroState extends State<_VentanaSincro> {
  Sincronizador get s => widget.s;
  Registro get r => s.reg;
  List<String> _ips = [];
  bool _mas = false, _otroCelular = false, _buscando = false;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    s.addListener(_cambio);
    r.addListener(_cambio);
    if (s.esServidor) {
      Sincronizador.misDirecciones().then((v) {
        if (mounted) setState(() => _ips = v);
      });
    }
    // (para «hace X minutos» y para renovar el QR antes de que venza)
    _reloj = Timer.periodic(const Duration(seconds: 20), (_) => _cambio());
  }

  @override
  void dispose() {
    s.removeListener(_cambio);
    r.removeListener(_cambio);
    _reloj?.cancel();
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final e = s.estado;
    final mostrarQr = s.esServidor && s.activa && (e == EstadoSincro.sinConectar || _otroCelular);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop()},
      child: MarcoVentana(
        titulo: s.esServidor ? 'Sincronizar con el celular' : 'Sincronizar con la PC',
        icono: Ic.wifi,
        colorIcono: p.azul,
        ancho: 520,
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!s.activa)
            _apagada(p)
          else if (mostrarQr)
            _qr(p)
          else if (e == EstadoSincro.sinConectar)
            _celularSinConectar(p)
          else
            _conectado(p, e),
          if (s.activa) ...[const SizedBox(height: 16), _masOpciones(p)],
        ]),
      ),
    );
  }

  // ── Apagada ──
  Widget _apagada(Pal p) => Column(children: [
        const SizedBox(height: 8),
        _Circulo(color: p.azul, icono: Ic.wifi),
        const SizedBox(height: 16),
        Text('Tus jornadas, iguales en la PC y el celular', textAlign: TextAlign.center, style: ts(18, w: w7, c: p.fuerte)),
        const SizedBox(height: 8),
        Text('Por el Wi-Fi de tu casa. Sin internet, sin cuentas. Se conectan una sola vez y después se sincronizan solos.', textAlign: TextAlign.center, style: ts(14, c: p.suave, h: 1.45)),
        const SizedBox(height: 20),
        BotonCaja('Activar', tipo: 'azul', grande: true, expandir: true, onTap: () => s.activar(true)),
        const SizedBox(height: 10),
        Text('Función de prueba · por las dudas, exportá un respaldo antes.', textAlign: TextAlign.center, style: ts(12, c: p.tenue)),
      ]);

  // ── PC: QR ──
  Widget _qr(Pal p) {
    if (s.errorServidor != null) return _Tarjeta(color: _ambar, titulo: 'No se pudo activar', texto: s.errorServidor!);
    if (_ips.isEmpty) return Padding(padding: const EdgeInsets.all(32), child: Center(child: Text('Preparando…', style: ts(14, c: p.suave))));
    final link = s.linkConexion(_ips);
    final cod = s.codigo ?? '000000';
    return Column(children: [
      Text(_otroCelular ? 'Conectar otro celular' : 'Conectá tu celular', style: ts(18, w: w7, c: p.fuerte)),
      const SizedBox(height: 6),
      Text('Abrí la cámara del celular (o Google Lens) y apuntá a este código.', textAlign: TextAlign.center, style: ts(14, c: p.suave, h: 1.4)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Z.blanco, borderRadius: BorderRadius.circular(20), boxShadow: sombraMd),
        child: QrImageView(data: link, size: 220, padding: EdgeInsets.zero, backgroundColor: Z.blanco),
      ),
      const SizedBox(height: 16),
      Text('¿No se abrió la app? En el celular: Sincronizar, «Ingresar código»:', textAlign: TextAlign.center, style: ts(12, c: p.tenue)),
      const SizedBox(height: 4),
      SelectableText('${cod.substring(0, 3)} ${cod.substring(3)}', style: ts(30, w: w8, c: p.fuerte, ls: 4)),
      if (_otroCelular) ...[
        const SizedBox(height: 12),
        BotonCaja('Listo', tipo: 'secundario', onTap: () => setState(() => _otroCelular = false)),
      ],
    ]);
  }

  // ── Celular sin conectar ──
  Widget _celularSinConectar(Pal p) => Column(children: [
        const SizedBox(height: 8),
        _Circulo(color: p.azul, icono: Ic.wifi),
        const SizedBox(height: 16),
        Text('Conectá con tu PC', style: ts(18, w: w7, c: p.fuerte)),
        const SizedBox(height: 8),
        Text('En la PC abrí «Sincronizar con el celular» (menú de las tres rayitas). Después tocá «Escanear QR» y apuntá la cámara al QR de la PC.', textAlign: TextAlign.center, style: ts(14, c: p.suave, h: 1.45)),
        const SizedBox(height: 20),
        BotonCaja(s.ocupado ? 'Conectando…' : 'Escanear QR', tipo: 'azul', grande: true, expandir: true, icono: Ic.camara, enabled: !_buscando && !s.ocupado, onTap: _conQR),
        const SizedBox(height: 10),
        BotonCaja(_buscando ? 'Buscando la PC…' : 'Ingresar código', tipo: 'secundario', expandir: true, enabled: !_buscando && !s.ocupado, onTap: _conCodigo),
      ]);

  /// Escanea el QR con la cámara (dentro de la app) y se conecta sin más preguntas.
  Future<void> _conQR() async {
    final u = await escanearQR(context);
    if (u == null || !mounted) return;
    final l = Sincronizador.leerLink(u)!;
    final error = await s.conectarConLink(u);
    if (!mounted) return;
    if (error == null) {
      aviso(context, 'Conectado con ${l.nombre}. Desde ahora se sincronizan solos.');
    } else {
      dialogo(context, 'No se pudo conectar', error);
    }
  }

  Future<void> _conCodigo({String? ipManual}) async {
    setState(() => _buscando = true);
    List<PcEncontrada> pcs;
    if (ipManual != null) {
      final pc = await s.saludar(ipManual);
      pcs = pc == null ? [] : [pc];
    } else {
      pcs = await s.buscar();
    }
    if (!mounted) return;
    setState(() => _buscando = false);
    if (pcs.isEmpty) {
      dialogo(context, 'No encuentro la PC', 'Fijate que Serie JB esté abierta en la PC y que el celular esté en el mismo Wi-Fi. También podés escribir la dirección de la PC en «Más opciones».');
      return;
    }
    var pc = pcs.first;
    if (pcs.length > 1) {
      final i = await elegir<int>(context, '¿Cuál es tu PC?', 'Encontré más de una.', [for (var k = 0; k < pcs.length && k < 3; k++) (pcs[k].nombre, k, k == 0)]);
      if (i == null || !mounted) return;
      pc = pcs[i];
    }
    if (pc.protocolo != protocoloSincro) {
      dialogo(context, 'Versiones distintas', pc.protocolo < protocoloSincro ? 'La PC tiene una versión vieja (${pc.version}). Actualizá la app de la PC primero.' : 'Este celular tiene una versión vieja ($versionApp). Actualizá la app del celular primero.');
      return;
    }
    final codigo = await abrirVentana<String>(context, builder: (c) => _PedirCodigo(nombre: pc.nombre));
    if (codigo == null || !mounted) return;
    final error = await s.emparejar(pc, codigo);
    if (!mounted) return;
    if (error == null) {
      aviso(context, 'Conectado con ${pc.nombre}. Desde ahora se sincronizan solos.');
    } else {
      dialogo(context, 'No se pudo conectar', error);
    }
  }

  // ── Conectados ──
  Widget _conectado(Pal p, EstadoSincro e) {
    final otro = s.otro!;
    final ok = e == EstadoSincro.alDia;
    final String titulo, texto;
    if (s.ocupado) {
      titulo = 'Sincronizando…';
      texto = 'Con ${otro.nombre}';
    } else if (ok) {
      titulo = 'Conectado con ${otro.nombre}';
      texto = s.esServidor ? 'Todo al día · el celular habló con esta PC ${haceCuanto(s.ultimoContacto)}' : 'Todo al día · ${haceCuanto(s.ultimoContacto)}';
    } else {
      titulo = s.esServidor ? 'Esperando al celular' : 'Esperando a la PC';
      texto = s.esServidor
          ? (s.errorServidor ?? 'Cuando abras la app en el celular (en el mismo Wi-Fi) se sincronizan solos. Última vez: ${haceCuanto(s.ultimoContacto)}.')
          : (s.problema ?? 'La PC tiene que estar prendida, con Serie JB abierta, en el mismo Wi-Fi.');
    }
    final u = s.ultimo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Tarjeta(color: s.ocupado ? p.azul : colorEstado(e), titulo: titulo, texto: texto, girando: s.ocupado),
      if (u != null && u.ok) ...[
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icono(Ic.reloj, size: 16, color: p.tenue)),
          const SizedBox(width: 8),
          Expanded(child: Text('Lo último (${haceCuanto(u.hora)}): ${u.texto}', style: ts(13, c: p.suave, h: 1.4))),
        ]),
      ],
      if (!s.esServidor) ...[
        const SizedBox(height: 16),
        BotonCaja('Sincronizar ahora', tipo: 'secundario', icono: Ic.restaurar, expandir: true, enabled: !s.ocupado, onTap: () async {
          final m = await s.sincronizar(confirmar: (res) => confirmarBorradosGrandes(context, res));
          if (m != null && mounted) aviso(context, m.length > 90 ? '${m.substring(0, 90)}…' : m, s.problema != null ? 'warn' : '');
        }),
        const SizedBox(height: 6),
        Text('No hace falta tocarlo: se sincroniza solo.', textAlign: TextAlign.center, style: ts(12, c: p.tenue)),
      ],
    ]);
  }

  // ── Más opciones ──
  Widget _masOpciones(Pal p) {
    final hist = r.historial;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Pulsable(
        onTap: () => setState(() => _mas = !_mas),
        builder: (c, h) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Más opciones', style: ts(13, w: w7, c: h ? p.fuerte : p.suave)),
            const SizedBox(width: 6),
            Icono(_mas ? Ic.arriba : Ic.abajo, size: 14, color: h ? p.fuerte : p.suave),
          ]),
        ),
      ),
      if (_mas) ...[
        const SizedBox(height: 8),
        for (final par in s.pares)
          _Fila(
            titulo: par.nombre,
            sub: 'Conectado · última vez ${haceCuanto(par.ultimaSincro)}',
            boton: 'Desconectar',
            onTap: () async {
              if (await confirmar(context, 'Desconectar ${par.nombre}', 'Dejan de sincronizarse hasta que los vuelvas a conectar con el QR. NO se borra ningún dato: cada uno se queda con todo lo suyo.')) s.olvidar(par);
            },
          ),
        if (s.esServidor && s.pares.isNotEmpty) _Fila(titulo: 'Conectar otro celular', sub: 'Muestra el QR de nuevo.', boton: 'Mostrar QR', onTap: () => setState(() => _otroCelular = true)),
        if (!s.esServidor && s.pares.isEmpty) _DireccionAMano(alProbar: (ip) => _conCodigo(ipManual: ip)),
        if (hist.isNotEmpty) ...[
          const SizedBox(height: 12),
          const TituloSeccion('Versiones reemplazadas'),
          const SizedBox(height: 4),
          Text('Cuando la misma jornada se cambió en los dos aparatos, quedó la más nueva. La otra está acá por si la querés.', style: ts(12, c: p.suave, h: 1.4)),
          const SizedBox(height: 8),
          for (final h in hist.reversed.take(20)) _FilaVersion(h: h, r: r),
        ],
        const SizedBox(height: 12),
        _Fila(titulo: 'Apagar la sincronización', sub: 'No borra nada. Al volver a activarla no hace falta conectarlos de nuevo.', boton: 'Apagar', onTap: () => s.activar(false)),
        if (s.esServidor) ...[
          const SizedBox(height: 8),
          Text('Si Windows pregunta si Serie JB puede usar la red, elegí «Permitir» (redes privadas). Se sincroniza mientras las dos están abiertas (en la PC y en el celular).', style: ts(12, c: p.tenue, h: 1.4)),
        ],
      ],
    ]);
  }
}

class _Circulo extends StatelessWidget {
  const _Circulo({required this.color, required this.icono});
  final Color color;
  final List<String> icono;
  @override
  Widget build(BuildContext context) => Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Center(child: Icono(icono, size: 34, color: color)),
      );
}

/// Tarjeta de estado: puntito de color + título + explicación.
class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.color, required this.titulo, required this.texto, this.girando = false});
  final Color color;
  final String titulo, texto;
  final bool girando;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: color.withValues(alpha: p.oscuro ? 0.10 : 0.07), borderRadius: BorderRadius.circular(18), border: Border.all(color: color.withValues(alpha: 0.35))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: girando
              ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
              : Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)])),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: ts(16, w: w7, c: p.fuerte)),
            const SizedBox(height: 4),
            Text(texto, style: ts(13, c: p.medio, h: 1.45)),
          ]),
        ),
      ]),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.titulo, required this.sub, required this.boton, required this.onTap});
  final String titulo, sub, boton;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.bordeSuave)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14, w: w7, c: p.fuerte)),
            const SizedBox(height: 2),
            Text(sub, style: ts(12, c: p.suave, h: 1.35)),
          ]),
        ),
        const SizedBox(width: 8),
        BotonCaja(boton, tipo: 'secundario', tamTexto: 12, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), onTap: onTap),
      ]),
    );
  }
}

class _DireccionAMano extends StatefulWidget {
  const _DireccionAMano({required this.alProbar});
  final void Function(String ip) alProbar;
  @override
  State<_DireccionAMano> createState() => _DireccionAManoState();
}

class _DireccionAManoState extends State<_DireccionAMano> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Escribir la dirección de la PC (si no la encuentra sola)', style: ts(12, w: w6, c: p.suave)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Campo(controller: _c, hint: 'Ej. 192.168.0.10', teclado: TextInputType.number)),
          const SizedBox(width: 8),
          BotonCaja('Probar', tipo: 'secundario', onTap: () {
            if (_c.text.trim().isNotEmpty) widget.alProbar(_c.text.trim());
          }),
        ]),
      ]),
    );
  }
}

class _FilaVersion extends StatelessWidget {
  const _FilaVersion({required this.h, required this.r});
  final Map<String, dynamic> h;
  final Registro r;
  @override
  Widget build(BuildContext context) {
    final clave = '${h['clave'] ?? ''}';
    final v = h['v'];
    final que = clave.startsWith('j:') && v is Map
        ? 'Jornada del ${fechaTexto('${v['date'] ?? ''}')} · ${_lugares(v)}'
        : clave.startsWith('c:')
            ? 'Contacto ${v is Map ? v['name'] : ''}'
            : clave.startsWith('l:')
                ? 'Lugar ${v is Map ? etiquetaLugar(v) : ''}'
                : 'Ajuste';
    final hora = (h['m'] as num?)?.toInt() ?? 0;
    final puede = v is Map && (clave.startsWith('j:') || clave.startsWith('c:') || clave.startsWith('l:'));
    return _Fila(
      titulo: que,
      sub: 'Versión del ${selloGuardado(hora)}',
      boton: 'Recuperar',
      onTap: () async {
        if (!puede) return;
        if (!await confirmar(context, 'Recuperar esta versión', 'Vuelve a quedar esta versión (la actual pasa a esta lista). Llega también al otro aparato.')) return;
        r.recuperarVersion(h);
        if (context.mounted) aviso(context, 'Versión recuperada');
      },
    );
  }
}

String _lugares(Map j) => Registro.destinosDe(j).map((x) => '${x['location'] ?? ''} ${x['altura'] ?? ''}'.trim()).where((x) => x.isNotEmpty).join(' · ');

class _PedirCodigo extends StatefulWidget {
  const _PedirCodigo({required this.nombre});
  final String nombre;
  @override
  State<_PedirCodigo> createState() => _PedirCodigoState();
}

class _PedirCodigoState extends State<_PedirCodigo> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    void listo() {
      final t = _c.text.replaceAll(RegExp(r'\D'), '');
      if (t.length != 6) {
        aviso(context, 'Son 6 números', 'warn');
        return;
      }
      Navigator.of(context).pop(t);
    }

    return CajaVentana(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Código de la PC', style: ts(20, w: w7, c: p.fuerte)),
        const SizedBox(height: 4),
        Text('Son los 6 números que aparecen debajo del QR en «${widget.nombre}». Al escribir el último se conecta solo.', style: ts(14, c: p.suave, h: 1.4)),
        const SizedBox(height: 16),
        Campo(
          controller: _c,
          autofocus: true,
          hint: '000000',
          alineacion: TextAlign.center,
          teclado: TextInputType.number,
          formatos: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          estilo: ts(28, w: w8, c: p.fuerte, ls: 6),
          // con el sexto número se conecta solo (no hace falta tocar «Conectar»)
          onChanged: (v) {
            if (v.replaceAll(RegExp(r'\D'), '').length == 6) listo();
          },
          onSubmitted: (_) => listo(),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: BotonCaja('Cancelar', tipo: 'secundario', onTap: () => Navigator.of(context).pop())),
          const SizedBox(width: 12),
          Expanded(child: BotonCaja('Conectar', tipo: 'azul', onTap: listo)),
        ]),
      ]),
    );
  }
}

// =====================================================================================
//  ESCÁNER DEL QR (celular)
// =====================================================================================

/// Abre la cámara dentro de la app y devuelve el link del QR de la PC (null si se cerró).
/// Solo acepta el QR del Registro; cualquier otro avisa y sigue mirando.
Future<Uri?> escanearQR(BuildContext context) => Navigator.of(context).push<Uri>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _Escaner()));

class _Escaner extends StatefulWidget {
  const _Escaner();
  @override
  State<_Escaner> createState() => _EscanerState();
}

class _EscanerState extends State<_Escaner> {
  final _camara = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _listo = false;
  String? _aviso;

  void _leer(BarcodeCapture cap) {
    if (_listo) return;
    for (final b in cap.barcodes) {
      final v = b.rawValue;
      if (v == null) continue;
      final u = Uri.tryParse(v.trim());
      if (u != null && Sincronizador.leerLink(u) != null) {
        _listo = true;
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(u);
        return;
      }
      if (_aviso == null) setState(() => _aviso = 'Ese QR no es el del Registro. Apuntá al que muestra la PC.');
    }
  }

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lado = (MediaQuery.sizeOf(context).width * 0.7).clamp(200.0, 320.0);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(child: MobileScanner(controller: _camara, onDetect: _leer)),
        // marco donde va el QR
        Center(
          child: Container(
            width: lado,
            height: lado,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white, width: 4)),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28)),
                const SizedBox(width: 4),
                Expanded(child: Text('Escaneá el QR de la PC', style: ts(18, w: w7, c: Colors.white))),
              ]),
            ),
            const Spacer(),
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
              child: Text(
                _aviso ?? 'Apuntá al QR que aparece en la PC. Si la cámara no se abre, cerrá esto y usá «Ingresar código».',
                textAlign: TextAlign.center,
                style: ts(14, w: w6, c: _aviso != null ? const Color(0xFFFBBF24) : Colors.white, h: 1.4),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// =====================================================================================
//  PAPELERA
// =====================================================================================

Future<void> abrirPapelera(BuildContext context, Registro r) => abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _Papelera(r: r));

class _Papelera extends StatefulWidget {
  const _Papelera({required this.r});
  final Registro r;
  @override
  State<_Papelera> createState() => _PapeleraState();
}

class _PapeleraState extends State<_Papelera> {
  final _abiertas = <String>{};

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final lista = widget.r.papelera();
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop()},
      child: MarcoVentana(
        titulo: 'Papelera',
        icono: Ic.tacho,
        colorIcono: p.rojo,
        ancho: 600,
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Jornadas borradas en los últimos ${Registro.diasPapelera} días. Tocá una para ver todo lo que tenía.', style: ts(13, c: p.suave, h: 1.4)),
          const SizedBox(height: 16),
          if (lista.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Center(child: Text('La papelera está vacía.', style: ts(14, c: p.tenue))))
          else
            for (final (clave, hora, j) in lista)
              _ItemPapelera(
                jornada: j,
                hora: hora,
                abierta: _abiertas.contains(clave),
                alAlternar: () => setState(() => _abiertas.contains(clave) ? _abiertas.remove(clave) : _abiertas.add(clave)),
                alRestaurar: () {
                  widget.r.restaurarBorrado(clave);
                  setState(() {});
                  aviso(context, 'Jornada restaurada');
                },
                alBorrar: () async {
                  if (!await confirmar(context, 'Borrar definitivamente', 'La jornada del ${fechaTexto('${j['date'] ?? ''}')} se borra para siempre, también del otro aparato si están sincronizados. No se puede deshacer.')) return;
                  widget.r.borrarDefinitivo(clave);
                  if (mounted) setState(() {});
                },
              ),
        ]),
        pie: lista.isEmpty
            ? null
            : Row(children: [
                Expanded(child: Text('${lista.length} ${lista.length == 1 ? 'jornada' : 'jornadas'}', style: ts(13, w: w6, c: p.suave))),
                BotonCaja('Vaciar papelera', tipo: 'rojo', icono: Ic.tacho, onTap: () async {
                  if (!await confirmar(context, 'Vaciar la papelera', 'Se ${lista.length == 1 ? 'borra para siempre la jornada' : 'borran para siempre las ${lista.length} jornadas'} de la papelera, también del otro aparato si están sincronizados. No se puede deshacer.')) return;
                  widget.r.vaciarPapelera();
                  if (mounted) setState(() {});
                }),
              ]),
      ),
    );
  }
}

class _ItemPapelera extends StatelessWidget {
  const _ItemPapelera({required this.jornada, required this.hora, required this.abierta, required this.alAlternar, required this.alRestaurar, required this.alBorrar});
  final Map<String, dynamic> jornada;
  final int hora;
  final bool abierta;
  final VoidCallback alAlternar, alRestaurar, alBorrar;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final j = jornada;
    final chico = MediaQuery.sizeOf(context).width < 600;
    final ing = Registro.ingreso(j), gas = Registro.gasto(j);
    final cobro = j['noCharge'] == true ? 'No se cobra' : (ing > 0 ? 'Cobrado ${pesos(ing)}' : 'A cobrar');
    final botones = [
      BotonCaja('Restaurar', tipo: 'secundario', icono: Ic.restaurar, tamTexto: 13, onTap: alRestaurar),
      BotonCaja('Borrar definitivamente', tipo: 'rojo', icono: Ic.tacho, tamTexto: 13, onTap: alBorrar),
    ];
    List<String> contactos(Map d) => listaContactos(d['contact']?.toString()).where((n) => !esNA(n)).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(16), border: Border.all(color: abierta ? p.rojo.withValues(alpha: 0.4) : p.bordeSuave)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Pulsable(
          onTap: alAlternar,
          builder: (c, h) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(fechaTexto('${j['date'] ?? ''}'), style: ts(14, w: w7, c: p.fuerte)),
                  const SizedBox(height: 2),
                  Text('${entornoLimpio('${j['profile'] ?? ''}')} · ${_lugares(j)}', maxLines: abierta ? 4 : 1, overflow: TextOverflow.ellipsis, style: ts(12, c: p.suave)),
                  const SizedBox(height: 2),
                  Text('Borrada el ${selloGuardado(hora)}', style: ts(11, c: p.tenue)),
                ]),
              ),
              Icono(abierta ? Ic.arriba : Ic.abajo, size: 18, color: h ? p.fuerte : p.suave),
            ]),
          ),
        ),
        Despliegue(
          abierto: abierta,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Container(height: 1, color: p.borde),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 6, children: [
                if ('${j['status'] ?? ''}'.isNotEmpty) Pildora('${j['status']}', chica: chico),
                if ('${j['startTime'] ?? ''}'.isNotEmpty) Pildora(rangoHorario(j['startTime']?.toString(), j['endTime']?.toString()), chica: chico),
                Pildora(cobro, chica: chico),
                if (gas > 0) Pildora('Gastos ${pesos(gas)}', chica: chico),
              ]),
              for (final (i, d) in Registro.destinosDe(j).indexed) ...[
                const SizedBox(height: 12),
                Text('${i + 1}. ${'${d['location'] ?? ''} ${d['altura'] ?? ''}'.trim()}', style: ts(14, w: w7, c: p.fuerte)),
                if ('${d['startTime'] ?? ''}'.isNotEmpty) Text(rangoHorario(d['startTime']?.toString(), d['endTime']?.toString()), style: ts(12, c: p.suave)),
                if (contactos(d).isNotEmpty) Text('Contacto: ${contactos(d).join(', ')}', style: ts(12, c: p.suave)),
                if ('${d['description'] ?? ''}'.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: NotaVista(d['description']?.toString(), size: 13, color: p.medio)),
              ],
              if ('${j['description'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Nota del día', style: ts(12, w: w7, c: p.suave)),
                NotaVista(j['description']?.toString(), size: 13, color: p.medio),
              ],
              const SizedBox(height: 16),
              if (chico)
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [botones[0], const SizedBox(height: 8), botones[1]])
              else
                Row(children: [Expanded(child: botones[0]), const SizedBox(width: 10), Expanded(child: botones[1])]),
            ]),
          ),
        ]),
        ),
      ]),
    );
  }
}

// =====================================================================================
//  COPIAS AUTOMÁTICAS
// =====================================================================================

Future<void> abrirCopias(BuildContext context, Registro r) => abrirVentana<void>(context, cerrarAfuera: true, builder: (c) => _Copias(r: r));

class _Copias extends StatelessWidget {
  const _Copias({required this.r});
  final Registro r;

  @override
  Widget build(BuildContext context) {
    final p = Pal.de(context);
    final a = r.almacen;
    final mensuales = a?.copiasMensuales() ?? [];
    final diarias = a?.copiasDiarias() ?? [];
    String nombreMes(File f) {
      final m = RegExp(r'mensual-(\d{4})-(\d{2})').firstMatch(f.path);
      if (m == null) return f.uri.pathSegments.last;
      return '${mesesTitulo[int.parse(m.group(2)!) - 1]} ${m.group(1)}';
    }

    String nombreDia(File f) {
      final m = RegExp(r'(\d{4}-\d{2}-\d{2})\.json$').firstMatch(f.path);
      return m == null ? f.uri.pathSegments.last : fechaTexto(m.group(1)!);
    }

    Future<void> restaurar(File f, String cual) async {
      final ok = await confirmar(context, 'Restaurar la copia', 'Vas a volver a los datos de «$cual». En el paso siguiente elegís si reemplazar todo o sumar lo que falta.');
      if (!ok || !context.mounted) return;
      final texto = await f.readAsString();
      if (!context.mounted) return;
      await importarTexto(context, r, texto);
    }

    Widget fila(File f, String titulo) => _Fila(titulo: titulo, sub: '${(f.lengthSync() / 1024).round()} KB', boton: 'Restaurar', onTap: () => restaurar(f, titulo));

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop()},
      child: MarcoVentana(
        titulo: 'Copias automáticas',
        icono: Ic.caja,
        colorIcono: p.azul,
        ancho: 560,
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
              'La app las hace sola, por si algo sale mal: una por día (las últimas 30) y una por mes (las últimas 12, con cómo quedó cada mes). '
              '${Platform.isAndroid ? 'Están dentro de la app (si la desinstalás se van con ella; si el celular lo permite, la mensual también queda en Documentos/Registro de Trabajo). Para tener una afuera, usá «Exportar Respaldo».' : 'Están en esta PC: para tener una afuera, usá «Exportar Respaldo».'}',
              style: ts(13, c: p.suave, h: 1.45)),
          const SizedBox(height: 16),
          const TituloSeccion('Por mes'),
          const SizedBox(height: 8),
          if (mensuales.isEmpty) Text('Todavía ninguna (la primera se hace al empezar el mes que viene).', style: ts(13, c: p.tenue)),
          for (final f in mensuales) fila(f, nombreMes(f)),
          const SizedBox(height: 16),
          const TituloSeccion('Por día'),
          const SizedBox(height: 8),
          if (diarias.isEmpty) Text('Todavía ninguna.', style: ts(13, c: p.tenue)),
          for (final f in diarias) fila(f, nombreDia(f)),
        ]),
      ),
    );
  }
}
