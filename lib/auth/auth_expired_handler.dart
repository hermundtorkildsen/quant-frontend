import 'package:flutter/material.dart';

import '../auth/auth_gate.dart';

import '../api/auth_exceptions.dart';
import '../backend/quant_backend.dart'; // for global tokenStore

/// Call this when an API call fails with AuthExpiredException.
/// The backend has already cleared the expired session.
Future<void> handleAuthExpired(BuildContext context, {String? message}) async {
  if (await tokenStore.getToken() != null) return;
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(content: Text(message ?? 'Økten din er utløpt. Logg inn på nytt.')),
  );

  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AuthGate()),
        (_) => false,
  );
}

/// Utility: returns true if it handled the error (AuthExpiredException).
Future<bool> maybeHandleAuthExpired(BuildContext context, Object error) async {
  if (error is AuthExpiredException) {
    await handleAuthExpired(context, message: error.message);
    return true;
  }
  return false;
}
