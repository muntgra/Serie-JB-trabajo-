// Lo que usan las ventanas de contactos y lugares copiadas de Serie JB (lib/jb/frecuentes_ui.dart).
// Los contactos, lugares y direcciones están en modelo.dart con el MISMO formato que Serie JB.
export 'modelo.dart' show Contacto, Lugar, Direccion, claveLugar;

/// Texto para comparar sin mayúsculas, tildes ni espacios de más (el mismo de Serie JB).
String normalFrec(String s) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ', a = 'aaaaeeeeiiiioooouuuun';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().trim().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? a[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'[.,]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Un link que se puede abrir (si no tiene https://, se le pone).
String linkSeguro(String? u) {
  final t = (u ?? '').trim();
  if (t.isEmpty) return '';
  if (RegExp(r'^(https?:|mailto:|tel:)', caseSensitive: false).hasMatch(t)) return t;
  return 'https://${t.replaceFirst(RegExp(r'^[a-z]+:', caseSensitive: false), '')}';
}
