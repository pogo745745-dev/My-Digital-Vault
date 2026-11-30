import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_digital_vault/crypto.dart';
import 'package:my_digital_vault/models.dart';

void main() {
  // Light Argon2id parameters keep the tests fast.
  const m = 1024;
  const t = 1;

  test('encrypt and decrypt return the original data', () async {
    final data = utf8.encode('secret data');
    final sealed =
        await sealWithPassword('correct horse', data, 'aad', m: m, t: t);
    expect(await openWithPassword('correct horse', sealed, 'aad'), data);
  });

  test('wrong password does not open the data', () async {
    final sealed = await sealWithPassword(
        'correct horse', utf8.encode('x'), 'aad', m: m, t: t);
    expect(await openWithPassword('wrong horse', sealed, 'aad'), isNull);
  });

  test('a different purpose (aad) is rejected', () async {
    final sealed = await sealWithPassword(
        'pw-12345678', utf8.encode('x'), 'vault-dek', m: m, t: t);
    expect(
        await openWithPassword('pw-12345678', sealed, 'vault-backup'), isNull);
  });

  test('modified ciphertext is rejected (GCM integrity)', () async {
    final sealed = await sealWithPassword(
        'pw-12345678', utf8.encode('hello world'), 'aad', m: m, t: t);
    final ct = base64Decode(sealed['ct'] as String);
    ct[0] = ct[0] ^ 0x01;
    sealed['ct'] = base64Encode(ct);
    expect(await openWithPassword('pw-12345678', sealed, 'aad'), isNull);
  });

  test('absurd KDF parameters in a file are rejected', () async {
    final sealed = await sealWithPassword(
        'pw-12345678', utf8.encode('x'), 'aad', m: m, t: t);
    sealed['m'] = 999999999;
    expect(await openWithPassword('pw-12345678', sealed, 'aad'), isNull);
  });

  test('Item converts to a map and back', () {
    final it = Item(
        id: 3, type: 'bot', name: 'N', subtitle: '@n', createdAt: 1, updatedAt: 2);
    final back = Item.fromMap(it.toMap());
    expect(back.id, 3);
    expect(back.type, 'bot');
    expect(back.subtitle, '@n');
    expect(back.updatedAt, 2);
    expect(back.secrets, isEmpty);
  });

  test('built-in sections have unique keys', () {
    final keys = kBuiltinTypes.map((t) => t.key).toSet();
    expect(keys.length, kBuiltinTypes.length);
  });
}
