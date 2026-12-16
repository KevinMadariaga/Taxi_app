/// WhatsApp pide el indicativo del país: los celulares se guardan sin él.
String whatsAppNumber(String phone) {
  final digits = phone.replaceAll(RegExp('[^0-9]'), '');
  return digits.length == 10 ? '57$digits' : digits;
}
