import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/auth.dart';
import 'screens/home.dart';
import 'settings.dart';
import 'vault.dart';

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Vault.I.init();
  await WindowSecurity.setSecure(!Vault.I.settings.allowScreenshots);
  runApp(const VaultApp());
}

class VaultApp extends StatelessWidget {
  const VaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Digital Vault',
      navigatorKey: navKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      builder: (context, child) =>
          ActivityWatcher(child: child ?? const SizedBox()),
      home: const Gate(),
    );
  }
}

/// Shows the setup, unlock or home screen depending on the vault state.
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Vault.I.unlocked,
      builder: (context, open, child) {
        if (open) return const HomeScreen();
        return Vault.I.initialized ? const UnlockScreen() : const SetupScreen();
      },
    );
  }
}

/// Watches user activity and locks the vault after the configured idle time.
class ActivityWatcher extends StatefulWidget {
  const ActivityWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<ActivityWatcher> createState() => _ActivityWatcherState();
}

class _ActivityWatcherState extends State<ActivityWatcher>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  void _check() {
    if (Vault.I.idleExpired) {
      navKey.currentState?.popUntil((r) => r.isFirst);
      Vault.I.lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => Vault.I.touch(),
      onPointerMove: (_) => Vault.I.touch(),
      child: widget.child,
    );
  }
}
