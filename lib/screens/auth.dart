import 'dart:async';

import 'package:flutter/material.dart';

import '../vault.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _busy = false;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final a = _pw.text;
    if (a.length < 8) {
      setState(() => _error = 'Минимум 8 символов');
      return;
    }
    if (a != _pw2.text) {
      setState(() => _error = 'Пароли не совпадают');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Vault.I.create(a);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Не удалось создать хранилище: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_outline, size: 64),
                  const SizedBox(height: 12),
                  Text('Создайте мастер-пароль',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Мастер-пароль восстановить нельзя. Если вы его забудете, '
                      'доступ к данным будет потерян навсегда. Делайте '
                      'резервные копии.',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _pw,
                    obscureText: !_show,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      labelText: 'Мастер-пароль (от 8 символов)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                            _show ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pw2,
                    obscureText: !_show,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Повторите пароль',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: scheme.error)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _create,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Создать хранилище'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _pw = TextEditingController();
  bool _busy = false;
  bool _show = false;
  String? _error;
  Duration? _left;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshLock();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _refreshLock() async {
    final r = await Vault.I.lockRemaining();
    if (!mounted) return;
    _setLeft(r);
  }

  void _setLeft(Duration? r) {
    _timer?.cancel();
    setState(() => _left = r);
    if (r == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final cur = _left;
      if (!mounted || cur == null) {
        t.cancel();
        return;
      }
      final next = cur - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        t.cancel();
        setState(() {
          _left = null;
          _error = null;
        });
      } else {
        setState(() => _left = next);
      }
    });
  }

  Future<void> _unlock() async {
    if (_pw.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Vault.I.unlock(_pw.text);
    } on LockedOutException catch (e) {
      if (!mounted) return;
      _pw.clear();
      setState(() => _busy = false);
      _setLeft(e.remaining);
    } on WrongPasswordException catch (e) {
      if (!mounted) return;
      _pw.clear();
      setState(() {
        _busy = false;
        _error = 'Неверный пароль. Осталось попыток: ${e.attemptsLeft}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Ошибка открытия хранилища: $e';
      });
    }
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locked = _left != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock, size: 64),
                  const SizedBox(height: 12),
                  Text('My Digital Vault',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _pw,
                    obscureText: !_show,
                    enabled: !_busy && !locked,
                    onSubmitted: (_) => _unlock(),
                    decoration: InputDecoration(
                      labelText: 'Мастер-пароль',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                            _show ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Слишком много неверных попыток. '
                      'Повторите через ${_fmt(_left!)}',
                      style: TextStyle(color: scheme.error),
                    ),
                  ] else if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: scheme.error)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: (_busy || locked) ? null : _unlock,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Открыть'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
