// ÍCONOS — dibujos de trazo de 2 px (24×24): los Heroicons del Registro de Trabajo (Ic) y los del
// HTML de gastos (IcG, que traen sus propios elementos <path>, <circle>, <rect>).

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

class Ic {
  static const menu = <String>['M4 6h16M4 12h16M4 18h16'];
  static const escudo = <String>['M12 3l7 3v5c0 4.5-3 8.3-7 10-4-1.7-7-5.5-7-10V6l7-3z', 'M12 8v6m0 0l-2.5-2.5M12 14l2.5-2.5'];
  static const lupa = <String>['M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z'];
  static const luna = <String>['M20.354 15.354A9 9 0 018.646 3.646 9.003 9.003 0 0012 21a9.003 9.003 0 008.354-5.646z'];
  static const sol = <String>['M12 3v1m0 16v1m9-9h-1M4 12H3m15.364 6.364l-.707-.707M6.343 6.343l-.707-.707m12.728 0l-.707.707M6.343 17.657l-.707.707M16 12a4 4 0 11-8 0 4 4 0 018 0z'];
  static const monitor = <String>['M9.75 17L9 20l-1 1h8l-1-1-.75-3M3 13h18M5 17h14a2 2 0 002-2V5a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z'];
  static const mas = <String>['M12 4v16m8-8H4'];
  static const reloj = <String>['M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z'];
  static const cruz = <String>['M6 18L18 6M6 6l12 12'];
  static const restaurar = <String>['M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15'];
  static const moneda = <String>['M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z'];
  static const caja = <String>['M19 11H5m14 0a2 2 0 012 2v6a2 2 0 01-2 2H5a2 2 0 01-2-2v-6a2 2 0 012-2m14 0V9a2 2 0 00-2-2M5 11V9a2 2 0 012-2m0 0V5a2 2 0 012-2h6a2 2 0 012 2v2M7 7h10'];
  static const grupo = <String>['M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0zm6 3a2 2 0 11-4 0 2 2 0 014 0zM7 10a2 2 0 11-4 0 2 2 0 014 0z'];
  static const chispas = <String>['M5 3v4M3 5h4M6 17v4m-2-2h4m5-16l2.286 6.857L21 12l-5.714 2.143L13 21l-2.286-6.857L5 12l5.714-2.143L13 3z'];
  static const guardar = <String>['M8 7H5a2 2 0 00-2 2v9a2 2 0 002 2h14a2 2 0 002-2V9a2 2 0 00-2-2h-3m-1 4l-3 3m0 0l-3-3m3 3V4'];
  static const copiar = <String>['M8 16H6a2 2 0 01-2-2V6a2 2 0 012-2h8a2 2 0 012 2v2m-6 12h8a2 2 0 002-2v-8a2 2 0 00-2-2h-8a2 2 0 00-2 2v8a2 2 0 002 2z'];
  static const descargar = <String>['M4 16v1a3 3 0 003 3h10a3 3 0 003-3v-1m-4-4l-4 4m0 0l-4-4m4 4V4'];
  static const subir = <String>['M4 16v1a3 3 0 003 3h10a3 3 0 003-3v-1m-4-8l-4-4m0 0L8 8m4-4v12'];
  static const impresora = <String>['M17 17h2a2 2 0 002-2v-4a2 2 0 00-2-2H5a2 2 0 00-2 2v4a2 2 0 002 2h2m2 4h6a2 2 0 002-2v-4a2 2 0 00-2-2H9a2 2 0 00-2 2v4a2 2 0 002 2zm8-12V5a2 2 0 00-2-2H9a2 2 0 00-2 2v4h10z'];
  static const mapa = <String>['M9 20l-5.447-2.724A1 1 0 013 16.382V5.618a1 1 0 011.447-.894L9 7m0 13l6-3m-6 3V7m6 10l4.553 2.276A1 1 0 0021 18.382V7.618a1 1 0 00-.553-.894L15 4m0 13V4m0 0L9 7'];
  static const borrarTecla = <String>['M12 14l2-2m0 0l2-2m-2 2l-2-2m2 2l2 2M3 12l6.414 6.414a2 2 0 001.414.586H19a2 2 0 002-2V7a2 2 0 00-2-2h-8.172a2 2 0 00-1.414.586L3 12z'];
  static const alinearIzq = <String>['M4 6h16M4 12h10M4 18h16'];
  static const centrar = <String>['M4 6h16M7 12h10M4 18h16'];
  static const lapiz = <String>['M15.232 5.232l3.536 3.536m-2.036-5.036a2.5 2.5 0 113.536 3.536L6.5 21.036H3v-3.572L16.732 3.732z'];
  static const enlace = <String>['M13.828 10.172a4 4 0 00-5.656 0l-4 4a4 4 0 105.656 5.656l1.102-1.101m-.758-4.899a4 4 0 005.656 0l4-4a4 4 0 00-5.656-5.656l-1.1 1.1'];
  static const tacho = <String>['M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16'];
  static const portapapeles = <String>['M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2'];
  static const alerta = <String>['M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z'];
  static const info = <String>['M13 16h-1v-4h-1m1-4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z'];
  static const nota = <String>['M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z'];
  static const editar = <String>['M11 5H6a2 2 0 00-2 2v11a2 2 0 002 2h11a2 2 0 002-2v-5m-1.414-9.414a2 2 0 112.828 2.828L11.828 15H9v-2.828l8.586-8.586z'];
  static const telefono = <String>['M3 5a2 2 0 012-2h3.28a1 1 0 01.948.684l1.498 4.493a1 1 0 01-.502 1.21l-2.257 1.13a11.042 11.042 0 005.516 5.516l1.13-2.257a1 1 0 011.21-.502l4.493 1.498a1 1 0 01.684.949V19a2 2 0 01-2 2h-1C9.716 21 3 14.284 3 6V5z'];
  static const pin = <String>['M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z', 'M15 11a3 3 0 11-6 0 3 3 0 016 0z'];
  static const persona = <String>['M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z'];
  static const abajo = <String>['M19 9l-7 7-7-7'];
  static const arriba = <String>['M5 15l7-7 7 7'];
  static const camara = <String>['M3 9a2 2 0 012-2h.93a2 2 0 001.664-.89l.812-1.22A2 2 0 0110.07 4h3.86a2 2 0 011.664.89l.812 1.22A2 2 0 0018.07 7H19a2 2 0 012 2v9a2 2 0 01-2 2H5a2 2 0 01-2-2V9z', 'M15 13a3 3 0 11-6 0 3 3 0 016 0z'];
  static const wifi = <String>['M8.111 16.404a5.5 5.5 0 017.778 0M12 20h.01m-7.08-7.071c3.904-3.905 10.236-3.905 14.141 0M1.394 9.393c5.857-5.857 15.355-5.857 21.213 0'];
  static const pregunta = <String>['M8.228 9c.549-1.165 2.03-2 3.772-2 2.21 0 4 1.343 4 3 0 1.4-1.278 2.575-3.006 2.907-.542.104-.994.54-.994 1.093m0 3h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z'];
}

final _cache = <String, String>{};

/// Ícono de trazo con el color y tamaño indicados.
class Icono extends StatelessWidget {
  const Icono(this.trazos, {super.key, this.size = 20, this.color, this.grosor = 2});
  final List<String> trazos;
  final double size;
  final Color? color;
  final double grosor;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF71717A);
    final key = '${trazos.join('|')}#$grosor';
    final svg = _cache[key] ??= '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="$grosor" stroke-linecap="round" stroke-linejoin="round">${trazos.map((d) => d.startsWith('<') ? d : '<path d="$d"/>').join()}</svg>';
    return SvgPicture.string(svg, width: size, height: size, colorFilter: ColorFilter.mode(c, BlendMode.srcIn));
  }
}

/// Íconos del HTML de gastos (tabla ICON): elementos SVG completos.
class IcG {
  static const plus = ['<path d="M12 5v14M5 12h14"/>'];
  static const x = ['<path d="M18 6 6 18M6 6l12 12"/>'];
  static const trash = ['<path d="M3 6h18M8 6V4h8v2m-9 0 1 14h8l1-14"/>'];
  static const pencil = ['<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>'];
  static const up = ['<path d="m7 14 5-5 5 5"/>'];
  static const down = ['<path d="m7 10 5 5 5-5"/>'];
  static const copy = ['<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V6a2 2 0 0 1 2-2h9"/>'];
  static const link = ['<path d="M10 13a5 5 0 0 0 7.07 0l3-3a5 5 0 0 0-7.07-7.07l-1.5 1.5"/><path d="M14 11a5 5 0 0 0-7.07 0l-3 3a5 5 0 0 0 7.07 7.07l1.5-1.5"/>'];
  static const pin = ['<path d="M12 21s7-6.2 7-11a7 7 0 0 0-14 0c0 4.8 7 11 7 11z"/><circle cx="12" cy="10" r="2.5"/>'];
  static const braces = ['<path d="M8 3H7a2 2 0 0 0-2 2v4a2 2 0 0 1-2 2 2 2 0 0 1 2 2v4a2 2 0 0 0 2 2h1M16 3h1a2 2 0 0 1 2 2v4a2 2 0 0 0 2 2 2 2 0 0 0-2 2v4a2 2 0 0 1-2 2h-1"/>'];
  static const inbox = ['<path d="M12 3v12m0 0-4-4m4 4 4-4"/><path d="M8 6H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-3"/>'];
  static const doc = ['<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>'];
  static const save = ['<path d="M12 3v12m0 0-4-4m4 4 4-4"/><path d="M4 15v3a3 3 0 0 0 3 3h10a3 3 0 0 0 3-3v-3"/>'];
  static const search = ['<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>'];
  static const sun = ['<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.9 4.9l1.4 1.4m11.4 11.4 1.4 1.4M2 12h2m16 0h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>'];
  static const moon = ['<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/>'];
  static const auto = ['<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>'];
  static const max = ['<path d="M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7"/>'];
  static const min = ['<path d="M4 14h6v6M20 10h-6V4M14 10l7-7M3 21l7-7"/>'];
  static const clock = ['<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'];
  static const tag = ['<path d="M3 12V4h8l10 10-8 8z"/><circle cx="7.5" cy="8.5" r="1"/>'];
  static const calendar = ['<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4m8-4v4"/>'];
  static const check = ['<path d="m5 12 5 5L20 7"/>'];
  static const left = ['<path d="m15 18-6-6 6-6"/>'];
  static const right = ['<path d="m9 18 6-6-6-6"/>'];
  static const lista = ['<path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4.5" cy="6" r="1" fill="#000"/><circle cx="4.5" cy="12" r="1" fill="#000"/><circle cx="4.5" cy="18" r="1" fill="#000"/>'];
  static const numerada = ['<path d="M10 6h10M10 12h10M10 18h10M4 5l1.2-.7V9M4 14h2.2L4 17h2.4"/>'];
  static const sinFormato = ['<path d="M4 7V4h12v3M9 20h4M11 4 9 20"/><path d="m15 14 6 6m0-6-6 6"/>'];
  static const caja = ['<path d="M12 3 5 6v5c0 4.5 3 7.7 7 9 4-1.3 7-4.5 7-9V6z"/><path d="M12 8v6m0 0-2.5-2.5M12 14l2.5-2.5"/>'];
}

/// Dibujo del logo (billetera azul con dos billetes grises asomando y el broche gris), en partes
/// para poder animarlas en la intro. Es el MISMO dibujo que assets/icono.png (Windows), el ícono
/// de Android (mipmap-*/ic_launcher*.png) y el de la bandeja; si se cambia, regenerar esos también.
const logoBilletes = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="9 7 48 48"><defs><linearGradient id="bill1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D4D4D8"/><stop offset="1" stop-color="#9CA3AF"/></linearGradient><linearGradient id="bill2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9CA3AF"/><stop offset="1" stop-color="#6B7280"/></linearGradient><linearGradient id="strap" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#A1A1AA"/><stop offset="1" stop-color="#52525B"/></linearGradient><linearGradient id="bodyB" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#1E3A8A"/><stop offset="1" stop-color="#0B1736"/></linearGradient><linearGradient id="edge" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#93C5FD"/><stop offset=".45" stop-color="#3B82F6"/><stop offset="1" stop-color="#2563EB"/></linearGradient></defs><g transform="rotate(-14 30 22)"><rect x="17" y="12" width="28" height="18" rx="3" fill="url(#bill2)"/><circle cx="31" cy="19.5" r="3.2" fill="none" stroke="#3f3f46" stroke-opacity=".55" stroke-width="1.6"/></g><g transform="rotate(-5 34 22)"><rect x="21" y="14.5" width="28" height="18" rx="3" fill="url(#bill1)"/><circle cx="35" cy="22" r="3.2" fill="none" stroke="#3f3f46" stroke-opacity=".5" stroke-width="1.6"/></g></svg>';
const logoCuerpo = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="9 7 48 48"><defs><linearGradient id="bill1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#D4D4D8"/><stop offset="1" stop-color="#9CA3AF"/></linearGradient><linearGradient id="bill2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9CA3AF"/><stop offset="1" stop-color="#6B7280"/></linearGradient><linearGradient id="strap" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#A1A1AA"/><stop offset="1" stop-color="#52525B"/></linearGradient><linearGradient id="bodyB" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#1E3A8A"/><stop offset="1" stop-color="#0B1736"/></linearGradient><linearGradient id="edge" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#93C5FD"/><stop offset=".45" stop-color="#3B82F6"/><stop offset="1" stop-color="#2563EB"/></linearGradient></defs><rect x="10" y="24" width="44" height="30" rx="7" fill="url(#bodyB)"/><rect x="11.5" y="25.5" width="41" height="27" rx="5.5" fill="none" stroke="url(#edge)" stroke-width="3"/><rect x="38" y="33" width="19" height="12" rx="6" fill="url(#strap)"/><rect x="38" y="33" width="19" height="12" rx="6" fill="none" stroke="#D4D4D8" stroke-opacity=".6" stroke-width="1"/><circle cx="44.5" cy="39" r="2.6" fill="#E4E4E7"/><circle cx="44.5" cy="39" r="1.1" fill="#71717A"/></svg>';

/// Logo de la app (las dos partes una encima de la otra).
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(children: [
          SvgPicture.string(logoBilletes, width: size, height: size),
          SvgPicture.string(logoCuerpo, width: size, height: size),
        ]),
      );
}
