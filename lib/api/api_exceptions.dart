import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message; // viktig: ikke teknisk støy
}

String recipeRequestMessage(Object error, String fallback) {
  if (error is ApiException) return error.message;
  if (error is TimeoutException) {
    return 'Mise brukte for lang tid på å svare. Prøv igjen om litt.';
  }
  if (error is SocketException || error is http.ClientException) {
    return 'Ingen kontakt med Mise. Sjekk internettforbindelsen og prøv igjen.';
  }
  return fallback;
}
