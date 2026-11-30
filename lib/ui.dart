import 'package:flutter/material.dart';

import 'models.dart';

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirm(BuildContext context, String title, String text,
    {String ok = 'Да'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> askPassword(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hint),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Пароль'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('OK')),
      ],
    ),
  );
}

/// Shows a progress indicator while a long operation (Argon2id etc.) runs.
Future<T> withBusy<T>(BuildContext context, Future<T> Function() task) async {
  final nav = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    return await task();
  } finally {
    nav.pop();
  }
}

String two(int n) => n.toString().padLeft(2, '0');

String formatDate(int ms) {
  if (ms <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class SectionDraft {
  SectionDraft(this.title, this.iconKey);
  final String title;
  final String iconKey;
}

/// Create/edit dialog for a section: a name and an icon from the standard set.
Future<SectionDraft?> editSectionDialog(
  BuildContext context, {
  required String heading,
  String title = '',
  String iconKey = 'folder',
}) {
  final c = TextEditingController(text: title);
  var icon = iconKey;
  return showDialog<SectionDraft>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final primary = Theme.of(ctx).colorScheme.primary;
        return AlertDialog(
          title: Text(heading),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: c,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration:
                        const InputDecoration(labelText: 'Название раздела'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Иконка'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in kIcons.entries)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setS(() => icon = e.key),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: icon == e.key
                                  ? Theme.of(ctx).colorScheme.primaryContainer
                                  : null,
                              border: Border.all(
                                  color: icon == e.key
                                      ? primary
                                      : Colors.transparent),
                            ),
                            child: Icon(e.value),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена')),
            FilledButton(
              onPressed: () {
                final t = c.text.trim();
                if (t.isEmpty) return;
                Navigator.pop(ctx, SectionDraft(t, icon));
              },
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    ),
  );
}
