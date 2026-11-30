import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Non-secret application settings, stored in a small JSON file.
class AppSettings {
  AppSettings({
    this.allowScreenshots = false,
    this.autoLockMinutes = 5,
    this.lastBackupMs = 0,
  });

  static const List<int> lockChoices = [1, 2, 5, 10, 30];

  bool allowScreenshots;
  int autoLockMinutes;
  int lastBackupMs;

  static File _file(Directory dir) => File(p.join(dir.path, 'settings.json'));

  static Future<AppSettings> load(Directory dir) async {
    try {
      final f = _file(dir);
      if (!await f.exists()) return AppSettings();
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final minutes = m['autoLockMinutes'];
      return AppSettings(
        allowScreenshots: m['allowScreenshots'] == true,
        autoLockMinutes: lockChoices.contains(minutes) ? minutes as int : 5,
        lastBackupMs: (m['lastBackupMs'] as int?) ?? 0,
      );
    } on FormatException {
      return AppSettings();
    }
  }

  Future<void> save(Directory dir) => _file(dir).writeAsString(
        jsonEncode({
          'allowScreenshots': allowScreenshots,
          'autoLockMinutes': autoLockMinutes,
          'lastBackupMs': lastBackupMs,
        }),
        flush: true,
      );
}

/// Bridge to the Android window flags (FLAG_SECURE blocks screenshots).
class WindowSecurity {
  static const MethodChannel _channel = MethodChannel('vault/window');

  static Future<void> setSecure(bool on) async {
    try {
      await _channel.invokeMethod<void>('setSecure', on);
    } on MissingPluginException {
      // Not running on Android (for example in unit tests).
    }
  }
}
