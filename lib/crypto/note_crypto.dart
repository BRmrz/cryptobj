import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// La contraseña no coincide con la usada al cifrar la nota.
class WrongKeyException implements Exception {
  @override
  String toString() => 'Clave incorrecta';
}

/// El archivo no tiene el formato esperado o fue alterado.
class CorruptNoteException implements Exception {
  CorruptNoteException([this.detail = '']);
  final String detail;
  @override
  String toString() => 'Archivo de nota dañado o alterado. $detail'.trim();
}

/// Parámetros Argon2id guardados en el archivo (único por nota).
class KdfParams {
  const KdfParams({
    required this.memory,
    required this.iterations,
    required this.parallelism,
    required this.salt,
  });

  /// Bloques de 1 KiB (según paquete cryptography).
  final int memory;
  final int iterations;
  final int parallelism;
  final Uint8List salt;

  static const int defaultMemory = 19456;
  static const int defaultIterations = 2;
  static const int defaultParallelism = 1;

  factory KdfParams.fresh() => KdfParams(
        memory: defaultMemory,
        iterations: defaultIterations,
        parallelism: defaultParallelism,
        salt: NoteCrypto.randomBytes(16),
      );

  Map<String, dynamic> toJson() => {
        'alg': 'argon2id',
        'm': memory,
        't': iterations,
        'p': parallelism,
        'salt': base64Encode(salt),
      };

  factory KdfParams.fromJson(Map<String, dynamic> j) {
    if (j['alg'] != 'argon2id') {
      throw CorruptNoteException('Algoritmo KDF no soportado.');
    }
    final m = j['m'], t = j['t'], p = j['p'];
    if (m is! int || t is! int || p is! int) {
      throw CorruptNoteException('Parámetros KDF inválidos.');
    }
    if (m < 8 * p || m > 262144 || t < 1 || t > 10 || p < 1 || p > 8) {
      throw CorruptNoteException('Parámetros KDF fuera de rango.');
    }
    final salt = base64Decode(j['salt'] as String);
    if (salt.length < 16) throw CorruptNoteException('Salt demasiado corto.');
    return KdfParams(
      memory: m,
      iterations: t,
      parallelism: p,
      salt: Uint8List.fromList(salt),
    );
  }
}

class SealedBlob {
  const SealedBlob({
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final Uint8List nonce;
  final Uint8List cipherText;
  final Uint8List mac;

  Map<String, dynamic> toJson() => {
        'n': base64Encode(nonce),
        'c': base64Encode(cipherText),
        't': base64Encode(mac),
      };

  factory SealedBlob.fromJson(Map<String, dynamic> j) => SealedBlob(
        nonce: Uint8List.fromList(base64Decode(j['n'] as String)),
        cipherText: Uint8List.fromList(base64Decode(j['c'] as String)),
        mac: Uint8List.fromList(base64Decode(j['t'] as String)),
      );
}

/// Formato `.enote` versión 1 (JSON en disco).
class NoteFile {
  const NoteFile({
    required this.id,
    required this.name,
    required this.updatedAt,
    required this.kdf,
    required this.wrappedKey,
    required this.data,
    this.version = 1,
  });

  final int version;
  final String id;
  final String name;
  final DateTime updatedAt;
  final KdfParams kdf;
  final SealedBlob wrappedKey;
  final SealedBlob data;

  static final RegExp _idPattern = RegExp(r'^[a-f0-9]{32}$');

  NoteFile copyWith({
    String? name,
    DateTime? updatedAt,
    KdfParams? kdf,
    SealedBlob? wrappedKey,
    SealedBlob? data,
  }) =>
      NoteFile(
        id: id,
        name: name ?? this.name,
        updatedAt: updatedAt ?? this.updatedAt,
        kdf: kdf ?? this.kdf,
        wrappedKey: wrappedKey ?? this.wrappedKey,
        data: data ?? this.data,
        version: version,
      );

  String encode() => const JsonEncoder.withIndent('  ').convert({
        'format': 'enote',
        'v': version,
        'id': id,
        'name': name,
        'updated': updatedAt.toUtc().toIso8601String(),
        'kdf': kdf.toJson(),
        'wrap': wrappedKey.toJson(),
        'data': data.toJson(),
      });

  static NoteFile decode(String source) {
    try {
      final j = jsonDecode(source) as Map<String, dynamic>;
      if (j['format'] != 'enote' || j['v'] != 1) {
        throw CorruptNoteException('Formato o versión desconocidos.');
      }
      final id = j['id'] as String;
      if (!_idPattern.hasMatch(id)) {
        throw CorruptNoteException('Identificador inválido.');
      }
      return NoteFile(
        id: id,
        name: j['name'] as String,
        updatedAt: DateTime.parse(j['updated'] as String),
        kdf: KdfParams.fromJson(j['kdf'] as Map<String, dynamic>),
        wrappedKey: SealedBlob.fromJson(j['wrap'] as Map<String, dynamic>),
        data: SealedBlob.fromJson(j['data'] as Map<String, dynamic>),
      );
    } on CorruptNoteException {
      rethrow;
    } catch (e) {
      throw CorruptNoteException('$e');
    }
  }
}

class UnlockedNote {
  const UnlockedNote({
    required this.file,
    required this.dek,
    required this.text,
  });

  final NoteFile file;
  final Uint8List dek;
  final String text;
}

/// Cifrado: DEK aleatoria por nota; KEK desde contraseña (Argon2id); AES-256-GCM.
class NoteCrypto {
  NoteCrypto._();

  static final AesGcm _aes = AesGcm.with256bits();
  static final Random _rng = Random.secure();

  static Uint8List randomBytes(int length) =>
      Uint8List.fromList(List<int>.generate(length, (_) => _rng.nextInt(256)));

  static String _newId() => randomBytes(16)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  static List<int> _wrapAad(String id) => utf8.encode('enote/v1/wrap/$id');
  static List<int> _dataAad(String id, String name) =>
      utf8.encode('enote/v1/data/$id/$name');

  static Future<UnlockedNote> create({
    required String name,
    required String text,
    required String password,
  }) async {
    final id = _newId();
    final dek = randomBytes(32);
    final kdf = KdfParams.fresh();
    final kek = await _deriveKek(password, kdf);
    final wrapped = await _seal(kek, dek, _wrapAad(id));
    final data = await _seal(dek, _encodePayload(text), _dataAad(id, name));
    return UnlockedNote(
      file: NoteFile(
        id: id,
        name: name,
        updatedAt: DateTime.now(),
        kdf: kdf,
        wrappedKey: wrapped,
        data: data,
      ),
      dek: dek,
      text: text,
    );
  }

  static Future<UnlockedNote> openWithPassword(
    NoteFile file,
    String password,
  ) async {
    final kek = await _deriveKek(password, file.kdf);
    final Uint8List dek;
    try {
      dek = await _open(kek, file.wrappedKey, _wrapAad(file.id));
    } on SecretBoxAuthenticationError {
      throw WrongKeyException();
    }
    return openWithDek(file, dek);
  }

  static Future<UnlockedNote> openWithDek(NoteFile file, Uint8List dek) async {
    final Uint8List clear;
    try {
      clear = await _open(dek, file.data, _dataAad(file.id, file.name));
    } on SecretBoxAuthenticationError {
      throw WrongKeyException();
    }
    return UnlockedNote(file: file, dek: dek, text: _decodePayload(clear));
  }

  static Future<UnlockedNote> save(
    UnlockedNote note, {
    required String text,
    String? name,
  }) async {
    final newName = name ?? note.file.name;
    final data = await _seal(
      note.dek,
      _encodePayload(text),
      _dataAad(note.file.id, newName),
    );
    return UnlockedNote(
      file: note.file.copyWith(
        name: newName,
        updatedAt: DateTime.now(),
        data: data,
      ),
      dek: note.dek,
      text: text,
    );
  }

  /// Solo reenvuelve la DEK con una nueva contraseña y salt.
  static Future<UnlockedNote> changePassword(
    UnlockedNote note,
    String newPassword,
  ) async {
    final kdf = KdfParams.fresh();
    final kek = await _deriveKek(newPassword, kdf);
    final wrapped = await _seal(kek, note.dek, _wrapAad(note.file.id));
    return UnlockedNote(
      file: note.file.copyWith(
        updatedAt: DateTime.now(),
        kdf: kdf,
        wrappedKey: wrapped,
      ),
      dek: note.dek,
      text: note.text,
    );
  }

  static Future<Uint8List> _deriveKek(String password, KdfParams p) {
    final pwd = utf8.encode(password);
    final memory = p.memory;
    final iterations = p.iterations;
    final parallelism = p.parallelism;
    final salt = p.salt;
    return Isolate.run(() async {
      final kdf = Argon2id(
        parallelism: parallelism,
        memory: memory,
        iterations: iterations,
        hashLength: 32,
      );
      final key = await kdf.deriveKey(
        secretKey: SecretKey(pwd),
        nonce: salt,
      );
      return Uint8List.fromList(await key.extractBytes());
    });
  }

  static Future<SealedBlob> _seal(
    List<int> key,
    List<int> clear,
    List<int> aad,
  ) async {
    final box = await _aes.encrypt(
      clear,
      secretKey: SecretKey(key),
      aad: aad,
    );
    return SealedBlob(
      nonce: Uint8List.fromList(box.nonce),
      cipherText: Uint8List.fromList(box.cipherText),
      mac: Uint8List.fromList(box.mac.bytes),
    );
  }

  static Future<Uint8List> _open(
    List<int> key,
    SealedBlob blob,
    List<int> aad,
  ) async {
    final clear = await _aes.decrypt(
      SecretBox(blob.cipherText, nonce: blob.nonce, mac: Mac(blob.mac)),
      secretKey: SecretKey(key),
      aad: aad,
    );
    return Uint8List.fromList(clear);
  }

  static List<int> _encodePayload(String text) {
    final bytes = utf8.encode(jsonEncode({'text': text}));
    final pad = (256 - bytes.length % 256) % 256;
    return [...bytes, ...List<int>.filled(pad, 0x20)];
  }

  static String _decodePayload(Uint8List clear) {
    try {
      final j = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      return j['text'] as String;
    } catch (_) {
      throw CorruptNoteException('Contenido ilegible.');
    }
  }
}