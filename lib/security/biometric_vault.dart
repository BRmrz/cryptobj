import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Guarda la DEK de la nota en el almacén seguro del sistema (Keystore / Credential Locker).
/// El archivo `.enote` robado no incluye esta clave.
class BiometricVault {
  BiometricVault({
    LocalAuthentication? auth,
    FlutterSecureStorage? storage,
  })  : _auth = auth ?? LocalAuthentication(),
        _store = storage ?? const FlutterSecureStorage();

  final LocalAuthentication _auth;
  final FlutterSecureStorage _store;

  static String _key(String noteId) => 'cryptobj_dek_$noteId';

  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabled(String noteId) async {
    try {
      return await _store.containsKey(key: _key(noteId));
    } catch (_) {
      return false;
    }
  }

  Future<bool> _authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> enable(String noteId, Uint8List dek) async {
    if (!await _authenticate(
        'Confirme su identidad para activar desbloqueo rápido en Cryptobj')) {
      return false;
    }
    await _store.write(key: _key(noteId), value: base64Encode(dek));
    return true;
  }

  Future<Uint8List?> unlock(String noteId) async {
    if (!await _authenticate('Desbloquee su nota en Cryptobj')) return null;
    final v = await _store.read(key: _key(noteId));
    if (v == null) return null;
    return Uint8List.fromList(base64Decode(v));
  }

  Future<void> disable(String noteId) async {
    try {
      await _store.delete(key: _key(noteId));
    } catch (_) {}
  }
}