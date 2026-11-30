import 'package:flutter/material.dart';

/// Standard icons available for sections (the key is stored in the database).
const Map<String, IconData> kIcons = {
  'folder': Icons.folder_outlined,
  'mail': Icons.mail_outline,
  'key': Icons.vpn_key_outlined,
  'person': Icons.person_outline,
  'bot': Icons.smart_toy_outlined,
  'lock': Icons.lock_outline,
  'shield': Icons.shield,
  'cloud': Icons.cloud,
  'public': Icons.public,
  'language': Icons.language,
  'wifi': Icons.wifi,
  'dns': Icons.dns,
  'code': Icons.code,
  'computer': Icons.computer,
  'phone': Icons.phone_android,
  'card': Icons.credit_card,
  'bank': Icons.account_balance,
  'wallet': Icons.account_balance_wallet,
  'savings': Icons.savings,
  'receipt': Icons.receipt_long,
  'cart': Icons.shopping_cart,
  'work': Icons.work,
  'school': Icons.school,
  'home': Icons.home,
  'car': Icons.directions_car,
  'flight': Icons.flight,
  'medical': Icons.local_hospital,
  'games': Icons.sports_esports,
  'music': Icons.music_note,
  'photo': Icons.photo_camera,
  'video': Icons.movie,
  'book': Icons.menu_book,
  'article': Icons.article,
  'group': Icons.group,
  'map': Icons.map,
  'pets': Icons.pets,
  'food': Icons.restaurant,
  'fitness': Icons.fitness_center,
  'build': Icons.build,
  'settings': Icons.settings,
  'star': Icons.star,
  'favorite': Icons.favorite,
};

class TypeInfo {
  const TypeInfo({
    required this.key,
    required this.title,
    required this.single,
    required this.iconKey,
    required this.nameLabel,
    required this.notesLabel,
    this.subtitleLabel,
    this.urlLabel,
    this.secretLabel,
  });

  /// A user-created section: all fields are available.
  factory TypeInfo.generic(String key, String title, String iconKey) =>
      TypeInfo(
        key: key,
        title: title,
        single: title,
        iconKey: iconKey,
        nameLabel: 'Название',
        subtitleLabel: 'Логин / доп. поле',
        urlLabel: 'Ссылка / адрес',
        secretLabel: 'Пароль / ключ',
        notesLabel: 'Заметки',
      );

  final String key;
  final String title;
  final String single;
  final String iconKey;
  final String nameLabel;
  final String notesLabel;
  final String? subtitleLabel;
  final String? urlLabel;
  final String? secretLabel;

  IconData get icon => kIcons[iconKey] ?? Icons.folder_outlined;

  TypeInfo withTitleAndIcon(String newTitle, String newIconKey) => TypeInfo(
        key: key,
        title: newTitle,
        single: single,
        iconKey: newIconKey,
        nameLabel: nameLabel,
        notesLabel: notesLabel,
        subtitleLabel: subtitleLabel,
        urlLabel: urlLabel,
        secretLabel: secretLabel,
      );
}

/// The five built-in sections (their keys are stored in the database).
const List<TypeInfo> kBuiltinTypes = [
  TypeInfo(
    key: 'project',
    title: 'Проекты',
    single: 'Проект',
    iconKey: 'folder',
    nameLabel: 'Название',
    urlLabel: 'Ссылка (репозиторий, сайт)',
    notesLabel: 'Описание',
  ),
  TypeInfo(
    key: 'email',
    title: 'Email',
    single: 'Почта',
    iconKey: 'mail',
    nameLabel: 'Название (например, рабочая)',
    subtitleLabel: 'Адрес почты',
    secretLabel: 'Пароль',
    notesLabel: 'Заметки',
  ),
  TypeInfo(
    key: 'api_key',
    title: 'API Keys',
    single: 'API-ключ',
    iconKey: 'key',
    nameLabel: 'Название ключа',
    subtitleLabel: 'Сервис / провайдер',
    secretLabel: 'Ключ / токен',
    notesLabel: 'Назначение, заметки',
  ),
  TypeInfo(
    key: 'account',
    title: 'Accounts',
    single: 'Аккаунт',
    iconKey: 'person',
    nameLabel: 'Сервис',
    subtitleLabel: 'Логин',
    urlLabel: 'Адрес сервиса',
    secretLabel: 'Пароль',
    notesLabel: 'Заметки',
  ),
  TypeInfo(
    key: 'bot',
    title: 'Telegram Bots',
    single: 'Telegram-бот',
    iconKey: 'bot',
    nameLabel: 'Название бота',
    subtitleLabel: 'Username (@...)',
    secretLabel: 'Bot Token',
    notesLabel: 'Описание, заметки',
  ),
];

/// Current list of sections (refreshed from the database after unlock and on changes).
final List<TypeInfo> kTypes = List<TypeInfo>.of(kBuiltinTypes);

TypeInfo infoForCategory(String key, String title, String iconKey) {
  for (final b in kBuiltinTypes) {
    if (b.key == key) return b.withTitleAndIcon(title, iconKey);
  }
  return TypeInfo.generic(key, title, iconKey);
}

TypeInfo typeInfo(String key) => kTypes.firstWhere(
      (t) => t.key == key,
      orElse: () => TypeInfo.generic(key, 'Раздел', 'folder'),
    );

bool isBuiltinType(String key) => kBuiltinTypes.any((t) => t.key == key);

/// Label suggested for the first secret of a record in the given section.
String defaultSecretLabel(String type) {
  for (final b in kBuiltinTypes) {
    if (b.key == type) return b.secretLabel ?? 'Секрет';
  }
  return 'Пароль / ключ';
}

/// A named secret value (password, token, recovery code, ...).
class SecretField {
  SecretField(this.label, this.value);
  String label;
  String value;
}

class Item {
  Item({
    this.id,
    required this.type,
    this.name = '',
    this.subtitle = '',
    this.url = '',
    this.notes = '',
    this.createdAt = 0,
    this.updatedAt = 0,
    List<SecretField>? secrets,
  }) : secrets = secrets ?? <SecretField>[];

  int? id;
  String type;
  String name;
  String subtitle;
  String url;
  String notes;
  int createdAt;
  int updatedAt;

  /// Loaded only for a single record (never for lists or search).
  List<SecretField> secrets;

  factory Item.fromMap(Map<String, Object?> m) => Item(
        id: m['id'] as int?,
        type: m['type'] as String,
        name: (m['name'] as String?) ?? '',
        subtitle: (m['subtitle'] as String?) ?? '',
        url: (m['url'] as String?) ?? '',
        notes: (m['notes'] as String?) ?? '',
        createdAt: (m['created_at'] as int?) ?? 0,
        updatedAt: (m['updated_at'] as int?) ?? 0,
      );

  /// e.g. "Account · login": helps to tell apart records with the same name.
  String get description =>
      '${typeInfo(type).single}${subtitle.isEmpty ? '' : ' · $subtitle'}';

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type,
        'name': name,
        'subtitle': subtitle,
        'url': url,
        'notes': notes,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}
