// Enlaces de contacto armados con lo que escribe el admin (con espacios,
// guiones, `@` o el enlace completo).

/// `wa.me` con [number] solo en dígitos; uno colombiano de 10 dígitos
/// (celular, empieza por 3) recibe el indicativo 57. `null` si no hay
/// número usable.
Uri? whatsAppLink(String number, {String message = ''}) {
  var digits = number.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10 && digits.startsWith('3')) digits = '57$digits';
  if (digits.length < 8) return null;
  return Uri.https(
    'wa.me',
    '/$digits',
    message.isEmpty ? null : {'text': message},
  );
}

/// Perfil de Instagram desde `@usuario`, `usuario` o un enlace. `null` si no
/// queda un usuario válido.
Uri? instagramLink(String value) {
  var v = value.trim();
  final link = RegExp(
    r'instagram\.com/([A-Za-z0-9._]+)',
    caseSensitive: false,
  ).firstMatch(v);
  if (link != null) v = link.group(1)!;
  v = v.replaceFirst(RegExp(r'^@'), '');
  if (!RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(v)) return null;
  return Uri.https('www.instagram.com', '/$v/');
}
