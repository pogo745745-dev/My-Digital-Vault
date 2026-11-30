import 'package:flutter/material.dart';

import '../models.dart';
import '../ui.dart';
import '../vault.dart';
import 'item.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, int> _counts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Vault.I.unlocked.value) return;
    final c = await Vault.I.counts();
    if (!mounted) return;
    setState(() => _counts = c);
  }

  Future<void> _addSection() async {
    final d = await editSectionDialog(context, heading: 'Новый раздел');
    if (d == null || !mounted) return;
    try {
      await Vault.I.addCategory(d.title, d.iconKey);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) snack(context, 'Не удалось создать раздел: $e');
    }
  }

  Future<void> _sectionMenu(TypeInfo t) async {
    final act = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: Icon(t.icon), title: Text(t.title)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Изменить название и иконку'),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Удалить раздел'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (act == null || !mounted) return;
    try {
      if (act == 'edit') {
        final d = await editSectionDialog(context,
            heading: 'Изменить раздел', title: t.title, iconKey: t.iconKey);
        if (d == null) return;
        await Vault.I.updateCategory(t.key, d.title, d.iconKey);
      } else {
        final ok = await confirm(context, 'Удалить раздел?',
            'Раздел «${t.title}» будет удалён. Удалить можно только пустой раздел.',
            ok: 'Удалить');
        if (!ok) return;
        await Vault.I.deleteCategory(t.key);
      }
      if (mounted) setState(() {});
    } on StateError catch (e) {
      if (mounted) snack(context, e.message);
    } catch (e) {
      if (mounted) snack(context, 'Ошибка: $e');
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() {
      final t = kTypes.removeAt(oldIndex);
      kTypes.insert(newIndex, t);
    });
    try {
      await Vault.I.saveCategoryOrder(kTypes.map((t) => t.key).toList());
    } catch (e) {
      if (mounted) snack(context, 'Не удалось сохранить порядок: $e');
    }
  }

  void _openSettings() {
    Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()))
        .then((_) {
      if (mounted) {
        setState(() {});
        _load();
      }
    });
  }

  void _lock() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    Vault.I.lock();
  }

  bool get _backupStale {
    final last = Vault.I.settings.lastBackupMs;
    if (last == 0) return true;
    final age = DateTime.now().millisecondsSinceEpoch - last;
    return age > const Duration(days: 30).inMilliseconds;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Digital Vault'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Поиск',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const SearchScreen())).then((_) => _load()),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'settings') _openSettings();
              if (v == 'lock') _lock();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'settings', child: Text('Настройки')),
              PopupMenuItem(value: 'lock', child: Text('Заблокировать')),
            ],
          ),
        ],
      ),
      body: ReorderableListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        buildDefaultDragHandles: false,
        onReorder: _reorder,
        header: _backupStale
            ? Card(
                color: scheme.tertiaryContainer,
                child: ListTile(
                  leading: Icon(Icons.warning_amber_rounded,
                      color: scheme.onTertiaryContainer),
                  title: Text('Нет свежей резервной копии',
                      style: TextStyle(color: scheme.onTertiaryContainer)),
                  subtitle: Text('Сделайте копию в настройках',
                      style: TextStyle(color: scheme.onTertiaryContainer)),
                  onTap: _openSettings,
                ),
              )
            : null,
        footer: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Потяните за значок справа, чтобы изменить порядок. '
            'Нажмите и удерживайте раздел, чтобы изменить или удалить его.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        children: [
          for (var i = 0; i < kTypes.length; i++)
            Card(
              key: ValueKey(kTypes[i].key),
              child: ListTile(
                leading: Icon(kTypes[i].icon),
                title: Text(kTypes[i].title),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${_counts[kTypes[i].key] ?? 0}',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 8),
                    ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ],
                ),
                onTap: () {
                  final t = kTypes[i];
                  Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => ListScreen(info: t))).then((_) => _load());
                },
                onLongPress: () => _sectionMenu(kTypes[i]),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addSection,
        icon: const Icon(Icons.add),
        label: const Text('Новый раздел'),
      ),
    );
  }
}

class ListScreen extends StatefulWidget {
  const ListScreen({super.key, required this.info});
  final TypeInfo info;

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  List<Item>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Vault.I.unlocked.value) return;
    final r = await Vault.I.list(widget.info.key);
    if (!mounted) return;
    setState(() => _items = r);
  }

  Future<void> _add() async {
    await Navigator.push(context,
        MaterialPageRoute<bool>(builder: (_) => EditScreen(type: widget.info.key)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    Widget body;
    if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      body = const Center(
          child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Пока пусто. Нажмите «+», чтобы добавить запись.',
            textAlign: TextAlign.center),
      ));
    } else {
      body = ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final it = items[i];
          return ListTile(
            leading: Icon(widget.info.icon),
            title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: it.subtitle.isEmpty
                ? null
                : Text(it.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => DetailScreen(id: it.id!))).then((_) => _load()),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.info.title)),
      body: body,
      floatingActionButton: FloatingActionButton(
        onPressed: _add,
        tooltip: 'Добавить',
        child: const Icon(Icons.add),
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _c = TextEditingController();
  String? _type;
  String _q = '';
  List<Item> _res = [];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _c.text;
    if (q.trim().isEmpty) {
      setState(() {
        _q = '';
        _res = [];
      });
      return;
    }
    if (!Vault.I.unlocked.value) return;
    final r = await Vault.I.search(q, type: _type);
    if (!mounted || _c.text != q) return;
    setState(() {
      _q = q.trim();
      _res = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_q.isEmpty) {
      body = const Center(
          child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
            'Введите запрос. Поиск идёт по названиям, логинам, адресам и заметкам. '
            'Пароли и ключи не ищутся.',
            textAlign: TextAlign.center),
      ));
    } else if (_res.isEmpty) {
      body = const Center(child: Text('Ничего не найдено'));
    } else {
      body = ListView.separated(
        itemCount: _res.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final it = _res[i];
          final info = typeInfo(it.type);
          return ListTile(
            leading: Icon(info.icon),
            title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                it.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => DetailScreen(id: it.id!))).then((_) => _run()),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _c,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'Поиск', border: InputBorder.none),
          onChanged: (_) => _run(),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Все'),
                    selected: _type == null,
                    onSelected: (_) {
                      setState(() => _type = null);
                      _run();
                    },
                  ),
                ),
                for (final t in kTypes)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.title),
                      selected: _type == t.key,
                      onSelected: (_) {
                        setState(() => _type = t.key);
                        _run();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
