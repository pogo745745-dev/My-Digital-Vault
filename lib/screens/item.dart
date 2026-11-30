import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../ui.dart';
import '../vault.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.id});
  final int id;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  Item? _item;
  List<Item> _links = [];
  final Set<int> _shown = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Vault.I.unlocked.value) return;
    final it = await Vault.I.get(widget.id);
    final l = await Vault.I.links(widget.id);
    if (!mounted) return;
    if (it == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _item = it;
      _links = l;
    });
  }

  Future<void> _edit() async {
    final it = _item!;
    await Navigator.push(
        context,
        MaterialPageRoute<bool>(
            builder: (_) => EditScreen(type: it.type, item: it)));
    _shown.clear();
    _load();
  }

  Future<void> _delete() async {
    final it = _item!;
    final ok = await confirm(context, 'Удалить запись?',
        '«${it.name}» будет удалена вместе со связями. Другие записи не пострадают.',
        ok: 'Удалить');
    if (!ok || !mounted) return;
    try {
      await Vault.I.delete(widget.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) snack(context, 'Не удалось удалить: $e');
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) snack(context, 'Скопировано');
  }

  Future<void> _openUrl(String raw) async {
    var u = raw.trim();
    if (!u.contains('://')) u = 'https://$u';
    try {
      final uri = Uri.parse(u);
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) snack(context, 'Не удалось открыть ссылку');
    } catch (_) {
      if (mounted) snack(context, 'Не удалось открыть ссылку');
    }
  }

  Future<void> _addLink() async {
    final all = await Vault.I.all();
    final linked = _links.map((e) => e.id).toSet();
    final cands =
        all.where((e) => e.id != widget.id && !linked.contains(e.id)).toList();
    if (!mounted) return;
    if (cands.isEmpty) {
      snack(context, 'Нет записей, с которыми можно связать');
      return;
    }
    final picked = await showDialog<Item>(
      context: context,
      builder: (ctx) => _LinkPicker(cands: cands),
    );
    if (picked == null) return;
    await Vault.I.addLink(widget.id, picked.id!);
    _load();
  }

  Future<void> _removeLink(Item other) async {
    await Vault.I.removeLink(widget.id, other.id!);
    _load();
  }

  Widget _field(String label, String value, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary)),
                const SizedBox(height: 2),
                SelectableText(value),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final it = _item;
    if (it == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()));
    }
    final info = typeInfo(it.type);
    return Scaffold(
      appBar: AppBar(
        title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Редактировать',
              onPressed: _edit),
          IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Удалить',
              onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(info.single, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (info.subtitleLabel != null && it.subtitle.isNotEmpty)
            _field(info.subtitleLabel!, it.subtitle,
                trailing: IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Копировать',
                    onPressed: () => _copy(it.subtitle))),
          if (info.urlLabel != null && it.url.isNotEmpty)
            _field(info.urlLabel!, it.url,
                trailing: IconButton(
                    icon: const Icon(Icons.open_in_new),
                    tooltip: 'Открыть',
                    onPressed: () => _openUrl(it.url))),
          for (var i = 0; i < it.secrets.length; i++)
            _field(
              it.secrets[i].label,
              _shown.contains(i) ? it.secrets[i].value : '••••••••••',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(_shown.contains(i)
                        ? Icons.visibility_off
                        : Icons.visibility),
                    tooltip: _shown.contains(i) ? 'Скрыть' : 'Показать',
                    onPressed: () => setState(() {
                      if (!_shown.remove(i)) _shown.add(i);
                    }),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Копировать',
                    onPressed: () => _copy(it.secrets[i].value),
                  ),
                ],
              ),
            ),
          if (it.notes.isNotEmpty) _field(info.notesLabel, it.notes),
          const SizedBox(height: 4),
          Text(
            'Создано: ${formatDate(it.createdAt)}\nИзменено: ${formatDate(it.updatedAt)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(
                  child: Text('Связи',
                      style: Theme.of(context).textTheme.titleMedium)),
              TextButton.icon(
                  onPressed: _addLink,
                  icon: const Icon(Icons.add_link),
                  label: const Text('Добавить')),
            ],
          ),
          if (_links.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Связанных записей нет'),
            ),
          for (final l in _links)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(typeInfo(l.type).icon),
              title: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(l.description,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.link_off),
                tooltip: 'Убрать связь',
                onPressed: () => _removeLink(l),
              ),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => DetailScreen(id: l.id!))).then((_) => _load()),
            ),
        ],
      ),
    );
  }
}

class _SecretRow {
  _SecretRow(String label, String value)
      : label = TextEditingController(text: label),
        value = TextEditingController(text: value);
  final TextEditingController label;
  final TextEditingController value;
  bool hidden = true;

  void dispose() {
    label.dispose();
    value.dispose();
  }
}

class EditScreen extends StatefulWidget {
  const EditScreen({super.key, required this.type, this.item});
  final String type;
  final Item? item;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sub;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  final List<_SecretRow> _secrets = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    _name = TextEditingController(text: it?.name ?? '');
    _sub = TextEditingController(text: it?.subtitle ?? '');
    _url = TextEditingController(text: it?.url ?? '');
    _notes = TextEditingController(text: it?.notes ?? '');
    if (it != null) {
      for (final s in it.secrets) {
        _secrets.add(_SecretRow(s.label, s.value));
      }
    } else if (typeInfo(widget.type).secretLabel != null) {
      // New record: start with the usual secret of this section.
      _secrets.add(_SecretRow(defaultSecretLabel(widget.type), ''));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _sub.dispose();
    _url.dispose();
    _notes.dispose();
    for (final r in _secrets) {
      r.dispose();
    }
    super.dispose();
  }

  void _addSecret() {
    setState(() => _secrets.add(_SecretRow('', '')));
  }

  void _removeSecret(int i) {
    setState(() => _secrets.removeAt(i).dispose());
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final secrets = <SecretField>[];
    for (final r in _secrets) {
      final v = r.value.text.trim();
      final l = r.label.text.trim();
      if (v.isEmpty && l.isEmpty) continue;
      secrets.add(SecretField(l.isEmpty ? 'Секрет' : l, v));
    }
    final item = Item(
      id: widget.item?.id,
      type: widget.type,
      name: _name.text.trim(),
      subtitle: _sub.text.trim(),
      url: _url.text.trim(),
      notes: _notes.text.trim(),
      createdAt: widget.item?.createdAt ?? 0,
      secrets: secrets,
    );
    try {
      await Vault.I.save(item);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        snack(context, 'Не удалось сохранить: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = typeInfo(widget.type);
    final isNew = widget.item == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'Новая запись: ${info.single}' : 'Редактирование'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                  labelText: '${info.nameLabel} *',
                  border: const OutlineInputBorder()),
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Обязательное поле' : null,
            ),
            if (info.subtitleLabel != null) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _sub,
                decoration: InputDecoration(
                    labelText: info.subtitleLabel,
                    border: const OutlineInputBorder()),
                keyboardType: widget.type == 'email'
                    ? TextInputType.emailAddress
                    : TextInputType.text,
                textInputAction: TextInputAction.next,
                validator: (v) {
                  final s = v?.trim() ?? '';
                  if (widget.type == 'email' &&
                      s.isNotEmpty &&
                      !s.contains('@')) {
                    return 'Введите корректный адрес почты';
                  }
                  return null;
                },
              ),
            ],
            if (info.urlLabel != null) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _url,
                decoration: InputDecoration(
                    labelText: info.urlLabel,
                    border: const OutlineInputBorder()),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                    child: Text('Секреты',
                        style: Theme.of(context).textTheme.titleMedium)),
                TextButton.icon(
                    onPressed: _addSecret,
                    icon: const Icon(Icons.add),
                    label: const Text('Добавить секрет')),
              ],
            ),
            if (_secrets.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                    'Секретов нет. Нажмите «Добавить секрет», чтобы сохранить пароль, токен или ключ.'),
              ),
            for (var i = 0; i < _secrets.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _secrets[i].label,
                            decoration: const InputDecoration(
                                labelText: 'Название секрета',
                                border: OutlineInputBorder()),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Удалить секрет',
                          onPressed: () => _removeSecret(i),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _secrets[i].value,
                      obscureText: _secrets[i].hidden,
                      maxLines: 1,
                      decoration: InputDecoration(
                        labelText: 'Секрет',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_secrets[i].hidden
                              ? Icons.visibility
                              : Icons.visibility_off),
                          onPressed: () => setState(
                              () => _secrets[i].hidden = !_secrets[i].hidden),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _notes,
              minLines: 2,
              maxLines: 6,
              decoration: InputDecoration(
                  labelText: info.notesLabel,
                  helperText: 'Заметки видны в списках и поиске. Секреты храните выше.',
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-step link picker: first a section, then a record inside it.
class _LinkPicker extends StatefulWidget {
  const _LinkPicker({required this.cands});
  final List<Item> cands;

  @override
  State<_LinkPicker> createState() => _LinkPickerState();
}

class _LinkPickerState extends State<_LinkPicker> {
  TypeInfo? _sel;

  @override
  Widget build(BuildContext context) {
    final sel = _sel;
    Widget content;
    if (sel == null) {
      content = ListView(
        children: [
          for (final t in kTypes)
            ListTile(
              leading: Icon(t.icon),
              title: Text(t.title),
              trailing: Text(
                  '${widget.cands.where((e) => e.type == t.key).length}'),
              enabled: widget.cands.any((e) => e.type == t.key),
              onTap: () => setState(() => _sel = t),
            ),
        ],
      );
    } else {
      final inSel = widget.cands.where((e) => e.type == sel.key).toList();
      content = inSel.isEmpty
          ? const Center(child: Text('В этом разделе нет записей'))
          : ListView(
              children: [
                for (final e in inSel)
                  ListTile(
                    leading: Icon(sel.icon),
                    title: Text(e.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(e.description,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(context, e),
                  ),
              ],
            );
    }
    return AlertDialog(
      title: Row(
        children: [
          if (sel != null)
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() => _sel = null),
            ),
          Expanded(
            child: Text(sel == null ? 'Связать с…' : sel.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      content: SizedBox(width: double.maxFinite, height: 400, child: content),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена')),
      ],
    );
  }
}
