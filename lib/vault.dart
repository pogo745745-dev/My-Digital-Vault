import 'dart:convert';
import 'dart:io';
import 'dart:math' show min, max;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'crypto.dart';
import 'models.dart';
import 'settings.dart';

class LockedOutException implements Exception {
  LockedOutException(this.remaining);
  final Duration remaining;
}

class WrongPasswordException implements Exception {
  WrongPasswordException(this.attemptsLeft);
  final int attemptsLeft;
}

/// The vault: key handling, the encrypted database, lockout and backups.
///
/// Key scheme: a random 256-bit key (DEK) encrypts the SQLCipher database.
/// The DEK is stored on disk only in wrapped form: Argon2id(master password)
/// -> AES-256-GCM. It is kept in memory only while the database is opened.
class Vault {
  Vault._();
  static final Vault I = Vault._();

  static const int maxFails = 5;
  static const Duration lockDuration = Duration(minutes: 15);
  static const int schemaVersion = 3;

  final ValueNotifier<bool> unlocked = ValueNotifier<bool>(false);
  bool initialized = false;
  AppSettings settings = AppSettings();

  Database? _db;
  late Directory _dir;
  DateTime _lastActivity = DateTime.now();

  File get _meta => File(p.join(_dir.path, 'vault_meta.json'));
  File get _guard => File(p.join(_dir.path, 'guard.json'));

  Database get db {
    final d = _db;
    if (d == null) throw StateError('Хранилище заблокировано');
    return d;
  }

  Future<void> init() async {
    _dir = await getApplicationSupportDirectory();
    initialized = await _meta.exists();
    settings = await AppSettings.load(_dir);
  }

  Future<void> saveSettings() => settings.save(_dir);

  // ---------- session ----------

  void touch() => _lastActivity = DateTime.now();

  bool get idleExpired =>
      unlocked.value &&
      DateTime.now().difference(_lastActivity) >=
          Duration(minutes: settings.autoLockMinutes);

  void lock() {
    final d = _db;
    _db = null;
    unlocked.value = false;
    d?.close();
  }

  // ---------- creation, unlock, password change ----------

  Future<void> create(String password) async {
    final dek = randomBytes(32);
    final sealed = await sealWithPassword(password, dek, 'vault-dek');
    await deleteDatabase(await _dbPath());
    await _open(dek);
    await _meta.writeAsString(jsonEncode(sealed), flush: true);
    await _writeGuard(0, 0);
    initialized = true;
    touch();
    unlocked.value = true;
  }

  /// Checks the password against the wrapped key, applying the lockout rules.
  Future<List<int>> _verify(String password) async {
    final left = await lockRemaining();
    if (left != null) throw LockedOutException(left);

    final meta = jsonDecode(await _meta.readAsString()) as Map<String, dynamic>;
    final dek = await openWithPassword(password, meta, 'vault-dek');

    if (dek == null) {
      final g = await _readGuard();
      final fails = ((g['fails'] as int?) ?? 0) + 1;
      if (fails >= maxFails) {
        final until = DateTime.now().add(lockDuration).millisecondsSinceEpoch;
        await _writeGuard(0, until);
        throw LockedOutException(lockDuration);
      }
      await _writeGuard(fails, 0);
      throw WrongPasswordException(maxFails - fails);
    }
    await _writeGuard(0, 0);
    return dek;
  }

  Future<void> unlock(String password) async {
    final dek = await _verify(password);
    await _open(dek);
    touch();
    unlocked.value = true;
  }

  /// Changes the master password. The current password is required and wrong
  /// attempts count towards the same lockout as on the unlock screen.
  /// Only the wrapper of the database key is replaced; data is not re-encrypted.
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final dek = await _verify(oldPassword);
    final sealed = await sealWithPassword(newPassword, dek, 'vault-dek');
    // Make sure the new wrapper really opens with the new password
    // before it replaces the old one.
    final check = await openWithPassword(newPassword, sealed, 'vault-dek');
    if (check == null || !listEquals(check, dek)) {
      throw StateError('Не удалось проверить новый пароль');
    }
    final tmp = File('${_meta.path}.tmp');
    await tmp.writeAsString(jsonEncode(sealed), flush: true);
    await tmp.rename(_meta.path);
  }

  Future<Duration?> lockRemaining() async {
    final g = await _readGuard();
    final until = (g['lockUntil'] as int?) ?? 0;
    final left = until - DateTime.now().millisecondsSinceEpoch;
    return left > 0 ? Duration(milliseconds: left) : null;
  }

  Future<Map<String, dynamic>> _readGuard() async {
    try {
      if (!await _guard.exists()) return {};
      return jsonDecode(await _guard.readAsString()) as Map<String, dynamic>;
    } on FormatException {
      return {};
    }
  }

  Future<void> _writeGuard(int fails, int lockUntil) => _guard.writeAsString(
      jsonEncode({'fails': fails, 'lockUntil': lockUntil}),
      flush: true);

  Future<String> _dbPath() async =>
      p.join(await getDatabasesPath(), 'vault.db');

  // ---------- database ----------

  Future<void> _open(List<int> dek) async {
    final hex = dek.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    _db = await openDatabase(
      await _dbPath(),
      version: schemaVersion,
      password: hex,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
CREATE TABLE items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL,
  name TEXT NOT NULL,
  subtitle TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '',
  secret TEXT NOT NULL DEFAULT '',
  notes TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''');
        await db.execute('''
CREATE TABLE relations (
  a_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  b_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  PRIMARY KEY (a_id, b_id),
  CHECK (a_id < b_id)
)''');
        await db.execute('CREATE INDEX idx_items_type ON items(type)');
        await _createCategories(db);
        await _createSecrets(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createCategories(db);
        if (oldVersion < 3) {
          await _createSecrets(db);
          // The former single "secret" column becomes a named secret.
          final rows = await db.query('items',
              columns: ['id', 'type', 'secret'], where: "secret != ''");
          for (final r in rows) {
            await db.insert('secrets', {
              'item_id': r['id'],
              'label': defaultSecretLabel(r['type'] as String),
              'value': r['secret'],
              'sort': 0,
            });
          }
          await db.update('items', {'secret': ''});
        }
      },
    );
    await loadCategories();
  }

  Future<void> _createCategories(Database db) async {
    await db.execute('''
CREATE TABLE IF NOT EXISTS categories (
  key TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  icon TEXT NOT NULL,
  sort INTEGER NOT NULL
)''');
    await _seedBuiltins(db);
  }

  Future<void> _createSecrets(Database db) async {
    await db.execute('''
CREATE TABLE IF NOT EXISTS secrets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  label TEXT NOT NULL,
  value TEXT NOT NULL,
  sort INTEGER NOT NULL DEFAULT 0
)''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_secrets_item ON secrets(item_id)');
  }

  /// Inserts the built-in sections that are missing. [only] limits the keys.
  /// [exec] is a Database or a Transaction (same insert signature).
  Future<void> _seedBuiltins(dynamic exec, {Set<String>? only}) async {
    for (var i = 0; i < kBuiltinTypes.length; i++) {
      final b = kBuiltinTypes[i];
      if (only != null && !only.contains(b.key)) continue;
      await exec.insert(
          'categories',
          {'key': b.key, 'title': b.title, 'icon': b.iconKey, 'sort': i},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ---------- sections ----------

  Future<void> loadCategories() async {
    final rows = await db.query('categories', orderBy: 'sort, key');
    final list = [
      for (final r in rows)
        infoForCategory(
            r['key'] as String, r['title'] as String, r['icon'] as String)
    ];
    kTypes
      ..clear()
      ..addAll(list);
  }

  Future<String> addCategory(String title, String iconKey) async {
    final rows = await db
        .rawQuery('SELECT COALESCE(MAX(sort), -1) AS m FROM categories');
    final next = ((rows.first['m'] as int?) ?? -1) + 1;
    final key = 'c_${DateTime.now().millisecondsSinceEpoch}';
    await db.insert('categories',
        {'key': key, 'title': title.trim(), 'icon': iconKey, 'sort': next});
    await loadCategories();
    return key;
  }

  Future<void> updateCategory(String key, String title, String iconKey) async {
    await db.update('categories', {'title': title.trim(), 'icon': iconKey},
        where: 'key = ?', whereArgs: [key]);
    await loadCategories();
  }

  /// Only an empty section can be deleted, so records are never lost by accident.
  Future<void> deleteCategory(String key) async {
    final rows = await db
        .rawQuery('SELECT COUNT(*) AS c FROM items WHERE type = ?', [key]);
    if (((rows.first['c'] as int?) ?? 0) > 0) {
      throw StateError(
          'В разделе есть записи. Сначала удалите их.');
    }
    await db.delete('categories', where: 'key = ?', whereArgs: [key]);
    await loadCategories();
  }

  /// Persists the order of sections (the in-memory list is already reordered).
  Future<void> saveCategoryOrder(List<String> keys) async {
    await db.transaction((txn) async {
      for (var i = 0; i < keys.length; i++) {
        await txn.update('categories', {'sort': i},
            where: 'key = ?', whereArgs: [keys[i]]);
      }
    });
  }

  // ---------- records ----------

  static const List<String> _liteCols = [
    'id',
    'type',
    'name',
    'subtitle',
    'url',
    'notes',
    'created_at',
    'updated_at',
  ];

  Future<Map<String, int>> counts() async {
    final rows = await db
        .rawQuery('SELECT type, COUNT(*) AS c FROM items GROUP BY type');
    return {for (final r in rows) r['type'] as String: r['c'] as int};
  }

  /// List without secrets.
  Future<List<Item>> list(String type) async {
    final rows = await db.query('items',
        columns: _liteCols,
        where: 'type = ?',
        whereArgs: [type],
        orderBy: 'name COLLATE NOCASE');
    return rows.map(Item.fromMap).toList();
  }

  Future<List<Item>> all() async {
    final rows = await db.query('items',
        columns: _liteCols, orderBy: 'type, name COLLATE NOCASE');
    return rows.map(Item.fromMap).toList();
  }

  /// A full record including its secrets.
  Future<Item?> get(int id) async {
    final rows = await db.query('items',
        columns: _liteCols, where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final item = Item.fromMap(rows.first);
    final sec = await db.query('secrets',
        where: 'item_id = ?', whereArgs: [id], orderBy: 'sort, id');
    item.secrets = [
      for (final r in sec) SecretField(r['label'] as String, r['value'] as String)
    ];
    return item;
  }

  Future<int> save(Item item) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final m = item.toMap()..remove('id');
      int id;
      if (item.id == null) {
        m['created_at'] = now;
        m['updated_at'] = now;
        id = await txn.insert('items', m);
      } else {
        m.remove('created_at');
        m['updated_at'] = now;
        id = item.id!;
        await txn.update('items', m, where: 'id = ?', whereArgs: [id]);
        await txn.delete('secrets', where: 'item_id = ?', whereArgs: [id]);
      }
      for (var i = 0; i < item.secrets.length; i++) {
        await txn.insert('secrets', {
          'item_id': id,
          'label': item.secrets[i].label,
          'value': item.secrets[i].value,
          'sort': i,
        });
      }
      return id;
    });
  }

  Future<void> delete(int id) async {
    await db.transaction((txn) async {
      await txn.delete('secrets', where: 'item_id = ?', whereArgs: [id]);
      await txn.delete('relations',
          where: 'a_id = ? OR b_id = ?', whereArgs: [id, id]);
      await txn.delete('items', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Searches non-secret fields only: name, login/username, address, notes.
  /// Filtering is done in Dart because SQLite LIKE is case-insensitive only
  /// for Latin letters. Every word of the query must occur in the record.
  Future<List<Item>> search(String query, {String? type}) async {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return [];
    final rows = await db.query('items',
        columns: _liteCols,
        where: type == null ? null : 'type = ?',
        whereArgs: type == null ? null : [type],
        orderBy: 'name COLLATE NOCASE');
    return rows.map(Item.fromMap).where((it) {
      final hay =
          '${it.name}\n${it.subtitle}\n${it.url}\n${it.notes}'.toLowerCase();
      return words.every((w) => hay.contains(w));
    }).toList();
  }

  // ---------- links ----------

  Future<List<Item>> links(int id) async {
    final rows = await db.rawQuery('''
SELECT i.id, i.type, i.name, i.subtitle, i.url, i.notes, i.created_at, i.updated_at
FROM items i JOIN relations r
  ON (r.a_id = ? AND i.id = r.b_id) OR (r.b_id = ? AND i.id = r.a_id)
ORDER BY i.type, i.name COLLATE NOCASE''', [id, id]);
    return rows.map(Item.fromMap).toList();
  }

  Future<void> addLink(int a, int b) async {
    if (a == b) return;
    await db.insert('relations', {'a_id': min(a, b), 'b_id': max(a, b)},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeLink(int a, int b) async {
    await db.delete('relations',
        where: 'a_id = ? AND b_id = ?', whereArgs: [min(a, b), max(a, b)]);
  }

  // ---------- backup ----------

  /// Encrypted export (Argon2id + AES-GCM). Independent of the database file
  /// and of SQLite journaling modes.
  Future<Uint8List> makeBackup(String password) async {
    final payload = utf8.encode(jsonEncode({
      'app': 'my_digital_vault',
      'schema': schemaVersion,
      'categories': await db.query('categories'),
      'items': await db.query('items'),
      'secrets': await db.query('secrets'),
      'relations': await db.query('relations'),
    }));
    final sealed = await sealWithPassword(password, payload, 'vault-backup');
    return Uint8List.fromList(utf8.encode(jsonEncode(sealed)));
  }

  /// Atomic restore: on any error the current data stays untouched.
  Future<void> restoreBackup(List<int> bytes, String password) async {
    Map<String, dynamic> sealed;
    try {
      sealed = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('Файл не похож на резервную копию');
    }
    final plain = await openWithPassword(password, sealed, 'vault-backup');
    if (plain == null) {
      throw const FormatException('Неверный пароль или файл повреждён');
    }
    final data = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    final schema = data['schema'];
    if (data['app'] != 'my_digital_vault' ||
        (schema != 1 && schema != 2 && schema != 3)) {
      throw const FormatException('Несовместимая версия копии');
    }
    final items = (data['items'] as List).cast<Map<String, dynamic>>();
    final rels = (data['relations'] as List).cast<Map<String, dynamic>>();
    // Backups of schema 1 contain no sections: the current ones are kept.
    final cats = data['categories'] == null
        ? null
        : (data['categories'] as List).cast<Map<String, dynamic>>();

    final catRows = <Map<String, Object?>>[
      if (cats != null)
        for (final c in cats)
          {
            'key': c['key'] as String,
            'title': c['title'] as String,
            'icon': c['icon'] as String,
            'sort': c['sort'] as int,
          }
    ];
    final available = cats != null
        ? catRows.map((c) => c['key'] as String).toSet()
        : kTypes.map((t) => t.key).toSet();

    final parsed = <Item>[];
    final used = <String>{};
    final ids = <int>{};
    for (final m in items) {
      final it = Item.fromMap(Map<String, Object?>.from(m));
      if (it.id == null ||
          !(isBuiltinType(it.type) || available.contains(it.type))) {
        throw const FormatException('Копия содержит неверные данные');
      }
      used.add(it.type);
      ids.add(it.id!);
      parsed.add(it);
    }

    // Secrets: schema 3 has its own table; older backups kept one secret
    // in the items table.
    final secretRows = <Map<String, Object?>>[];
    if (data['secrets'] != null) {
      for (final s in (data['secrets'] as List).cast<Map<String, dynamic>>()) {
        final itemId = s['item_id'] as int;
        if (!ids.contains(itemId)) {
          throw const FormatException('Копия содержит неверные данные');
        }
        secretRows.add({
          'item_id': itemId,
          'label': s['label'] as String,
          'value': s['value'] as String,
          'sort': (s['sort'] as int?) ?? 0,
        });
      }
    } else {
      for (final m in items) {
        final v = (m['secret'] as String?) ?? '';
        if (v.isNotEmpty) {
          secretRows.add({
            'item_id': m['id'] as int,
            'label': defaultSecretLabel(m['type'] as String),
            'value': v,
            'sort': 0,
          });
        }
      }
    }

    await db.transaction((txn) async {
      await txn.delete('secrets');
      await txn.delete('relations');
      await txn.delete('items');
      if (cats != null) {
        await txn.delete('categories');
        for (final c in catRows) {
          await txn.insert('categories', c);
        }
      }
      // Built-in sections needed by the records but missing in the database.
      await _seedBuiltins(txn, only: used);
      for (final it in parsed) {
        await txn.insert('items', it.toMap());
      }
      for (final s in secretRows) {
        await txn.insert('secrets', s);
      }
      for (final r in rels) {
        final a = r['a_id'] as int;
        final b = r['b_id'] as int;
        await txn.insert('relations', {'a_id': min(a, b), 'b_id': max(a, b)},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    await loadCategories();
  }

  /// Records that a backup was made (shown in Settings).
  Future<void> markBackupDone() async {
    settings.lastBackupMs = DateTime.now().millisecondsSinceEpoch;
    await saveSettings();
  }
}
