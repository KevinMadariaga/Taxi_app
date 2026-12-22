import 'package:cloud_firestore/cloud_firestore.dart';

// Lectores de campos de Firestore que pueden faltar o venir con otro tipo.

int? intField(Object? v) => v is num ? v.toInt() : null;

/// `null` si no es texto o está vacío.
String? stringField(Object? v) => v is String && v.isNotEmpty ? v : null;

DateTime? dateField(Object? v) => v is Timestamp ? v.toDate() : null;
