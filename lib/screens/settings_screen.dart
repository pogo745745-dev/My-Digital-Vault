import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../settings.dart';
import '../ui.dart';
import '../vault.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings get _s => Vault.I.settings;

  Future<void> _setScreenshots(bool allow) async {
    setState(() => _s.allowScreenshots = allow);
    await Vault.I.saveSettings();
    await WindowSecurity.setSecure(!allow);
  }

  Future<void> _pickAutoLock() async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Автоблокировка'),
        children: [
          for (final m in AppSettings.lockChoices)
            RadioListTile<int>(
              value: m,
              groupValue: _s.autoLockMinutes,
              title: Text('Через $m мин бездействия'),
              onChanged: (x) => Navigator.pop(ctx, x),
            ),
        ],
      ),
    );
    if (v == null) return;
    setState(() => _s.autoLockMinutes = v);
    await Vault.I.saveSettings();
  }

  Future<void> _changePassword() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (ok == true && mounted) {
      snack(context, 'Мастер-пароль изменён');
    }
  }

  String get _lastBackupText {
    final t = _s.lastBackupMs;
    return t == 0 ? 'Копий ещё не было' : 'Последняя копия: ${formatDate(t)}';
  }

  String _backupName() {
    final n = DateTime.now();
    return 'vault_backup_${n.year}${two(n.month)}${two(n.day)}.vbk';
  }

  /// Asks for a backup password and returns the encrypted file, or null.
  Future<List<int>?> _makeBackupBytes() async {
    final pw = await askPassword(context, 'Резервная копия',
        'Придумайте пароль для файла копии (от 8 символов). Он понадобится при восстановлении. Можно использовать мастер-пароль.');
    if (pw == null || !mounted) return null;
    if (pw.length < 8) {
      snack(context, 'Пароль должен быть не короче 8 символов');
      return null;
    }
    try {
      return await withBusy(context, () => Vault.I.makeBackup(pw));
    } catch (e) {
      if (mounted) snack(context, 'Не удалось создать копию: $e');
      return null;
    }
  }

  Future<void> _saveToFile() async {
    final bytes = await _makeBackupBytes();
    if (bytes == null || !mounted) return;
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Сохранить резервную копию',
        fileName: _backupName(),
        bytes: Uint8List.fromList(bytes),
      );
      if (!mounted) return;
      if (path == null) {
        snack(context, 'Сохранение отменено');
      } else {
        await Vault.I.markBackupDone();
        if (mounted) {
          setState(() {});
          snack(context, 'Копия сохранена');
        }
      }
    } catch (e) {
      if (mounted) snack(context, 'Не удалось сохранить файл: $e');
    }
  }

  Future<void> _share() async {
    final bytes = await _makeBackupBytes();
    if (bytes == null || !mounted) return;
    try {
      // The file is encrypted, so leaving it in the cache folder is safe.
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, _backupName()));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], subject: 'My Digital Vault backup');
      await Vault.I.markBackupDone();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) snack(context, 'Не удалось отправить файл: $e');
    }
  }

  Future<void> _restore() async {
    final ok = await confirm(
        context,
        'Восстановить из копии?',
        'Все текущие записи будут заменены данными из файла. '
            'Если файл повреждён или пароль неверный, ничего не изменится.',
        ok: 'Выбрать файл');
    if (!ok || !mounted) return;
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final bytes = res.files.single.bytes;
    if (bytes == null) {
      snack(context, 'Не удалось прочитать файл');
      return;
    }
    final pw = await askPassword(
        context, 'Пароль копии', 'Введите пароль, заданный при создании копии.');
    if (pw == null || !mounted) return;
    try {
      await withBusy(context, () => Vault.I.restoreBackup(bytes, pw));
      if (mounted) snack(context, 'Данные восстановлены');
    } on FormatException catch (e) {
      if (mounted) snack(context, e.message);
    } catch (e) {
      if (mounted) snack(context, 'Не удалось восстановить: $e');
    }
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        children: [
          _header('Безопасность'),
          SwitchListTile(
            title: const Text('Разрешить скриншоты'),
            subtitle: const Text(
                'Выключено: экран защищён от скриншотов и записи экрана'),
            value: _s.allowScreenshots,
            onChanged: _setScreenshots,
          ),
          ListTile(
            title: const Text('Автоблокировка'),
            subtitle: Text('Через ${_s.autoLockMinutes} мин бездействия'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickAutoLock,
          ),
          ListTile(
            title: const Text('Сменить мастер-пароль'),
            subtitle: const Text('Потребуется текущий пароль'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _changePassword,
          ),
          _header('Резервные копии'),
          ListTile(
            title: Text(_lastBackupText),
            subtitle: const Text(
                'Файл копии зашифрован, его можно хранить где угодно'),
          ),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Сохранить в файл или облако'),
            subtitle: const Text('В диалоге можно выбрать Google Drive и др.'),
            onTap: _saveToFile,
          ),
          ListTile(
            leading: const Icon(Icons.share),
            title: const Text('Отправить через…'),
            subtitle: const Text('Мессенджер, почта, облако'),
            onTap: _share,
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Восстановить из копии'),
            onTap: _restore,
          ),
          _header('О приложении'),
          const ListTile(
            title: Text('My Digital Vault'),
            subtitle: Text(
                'Данные хранятся только на этом устройстве в зашифрованном виде. '
                'Мастер-пароль восстановить невозможно.'),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _rep = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _rep.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_old.text.isEmpty) {
      setState(() => _error = 'Введите текущий пароль');
      return;
    }
    if (_new.text.length < 8) {
      setState(() => _error = 'Новый пароль: минимум 8 символов');
      return;
    }
    if (_new.text != _rep.text) {
      setState(() => _error = 'Новые пароли не совпадают');
      return;
    }
    if (_new.text == _old.text) {
      setState(() => _error = 'Новый пароль совпадает со старым');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Vault.I.changePassword(_old.text, _new.text);
      if (mounted) Navigator.pop(context, true);
    } on WrongPasswordException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Неверный текущий пароль. Осталось попыток: ${e.attemptsLeft}';
      });
    } on LockedOutException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            'Слишком много неверных попыток. Повторите через ${e.remaining.inMinutes + 1} мин';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не удалось сменить пароль: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Смена мастер-пароля'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _old,
              obscureText: true,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Текущий пароль'),
            ),
            TextField(
              controller: _new,
              obscureText: true,
              enabled: !_busy,
              decoration:
                  const InputDecoration(labelText: 'Новый пароль (от 8 символов)'),
            ),
            TextField(
              controller: _rep,
              obscureText: true,
              enabled: !_busy,
              decoration:
                  const InputDecoration(labelText: 'Повторите новый пароль'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Отмена')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Сменить'),
        ),
      ],
    );
  }
}
