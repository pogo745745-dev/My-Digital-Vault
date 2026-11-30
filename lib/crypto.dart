import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Default Argon2id parameters (memory is in KiB).
class Kdf {
  static const int m = 19456;
  static const int t = 2;
  static const int p = 1;
}

List<int> randomBytes(int n) {
  final r = Random.secure();
  return List<int>.generate(n, (_) => r.nextInt(256));
}

Future<List<int>> _derive(
    String password, List<int> salt, int m, int t, int p) {
  // Runs in a separate isolate so the UI does not freeze.
  return Isolate.run<List<int>>(() async {
    final algo =
        Argon2id(parallelism: p, memory: m, iterations: t, hashLength: 32);
    final key =
        await algo.deriveKeyFromPassword(password: password, nonce: salt);
    return await key.extractBytes();
  });
}

/// Encrypts [plain] with a key derived from [password] (Argon2id + AES-256-GCM).
/// [aad] binds the ciphertext to its purpose (vault key / backup file).
Future<Map<String, dynamic>> sealWithPassword(
  String password,
  List<int> plain,
  String aad, {
  int m = Kdf.m,
  int t = Kdf.t,
}) async {
  final salt = randomBytes(16);
  final keyBytes = await _derive(password, salt, m, t, Kdf.p);
  final box = await AesGcm.with256bits().encrypt(
    plain,
    secretKey: SecretKey(keyBytes),
    aad: utf8.encode(aad),
  );
  return {
    'v': 1,
    'kdf': 'argon2id',
    'm': m,
    't': t,
    'p': Kdf.p,
    'salt': base64Encode(salt),
    'nonce': base64Encode(box.nonce),
    'ct': base64Encode(box.cipherText),
    'mac': base64Encode(box.mac.bytes),
  };
}

/// Returns the decrypted data, or null if the password is wrong or the data
/// was modified or corrupted (GCM verifies integrity).
Future<List<int>?> openWithPassword(
  String password,
  Map<String, dynamic> d,
  String aad,
) async {
  try {
    if (d['v'] != 1 || d['kdf'] != 'argon2id') return null;
    final m = d['m'] as int;
    final t = d['t'] as int;
    final p = d['p'] as int;
    // Reject absurd parameters from untrusted files (denial of service).
    if (m < 1024 || m > 262144 || t < 1 || t > 10 || p < 1 || p > 4) {
      return null;
    }
    final keyBytes =
        await _derive(password, base64Decode(d['salt'] as String), m, t, p);
    final box = SecretBox(
      base64Decode(d['ct'] as String),
      nonce: base64Decode(d['nonce'] as String),
      mac: Mac(base64Decode(d['mac'] as String)),
    );
    return await AesGcm.with256bits().decrypt(
      box,
      secretKey: SecretKey(keyBytes),
      aad: utf8.encode(aad),
    );
  } catch (_) {
    // Wrong password, corrupted data or unknown format.
    return null;
  }
}
