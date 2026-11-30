# My Digital Vault

**English** · [Русский](#русский)

An offline, encrypted vault for Android that keeps your digital inventory in one place: projects, e-mail accounts, API keys and tokens, service accounts, Telegram bots, or any custom section you create. Records can be linked to each other (for example: *this API key belongs to that project and was created with that account*).

Everything is stored locally on your device. There is no server, no account, no analytics and no network access in the app itself.

## Features

- **Sections** with icons. Five come built in (Projects, Email, API Keys, Accounts, Telegram Bots); you can add your own, rename them, change the icon, and reorder them by dragging.
- **Records** with a name, an optional login/username, an address (link), notes and **any number of named secrets** (password, token, recovery codes, ...). Links can be opened from the record.
- **Links between records**, shown on both sides. Deleting a link never deletes the records.
- **Search** across names, logins, addresses and notes, with filtering by section. Secrets are never searched or shown in lists.
- **Secrets are hidden** by default and revealed or copied only by an explicit tap.
- **Master password** with lockout after 5 wrong attempts (15 minutes), configurable **auto-lock** (1–30 min of inactivity), and **screenshot protection** that can be switched off in Settings.
- **Change master password** (requires the current one).
- **Encrypted backups** you can save to a file or cloud storage chosen in the system dialog, or send through any app. Restoring is atomic: a damaged file or a wrong password changes nothing.

## How it protects your data

| Layer | Details |
| --- | --- |
| Database | [SQLCipher](https://www.zetetic.net/sqlcipher/) (AES-256). Names, notes and secrets are all inside the encrypted database. |
| Database key | A random 256-bit key generated on first start. It is stored on disk only in wrapped form. |
| Key wrapping | AES-256-GCM with a key derived from your master password by **Argon2id** (19 MiB, 2 iterations, random salt). Wrong password or tampering is detected by GCM. |
| Master password | Never stored. **It cannot be recovered**: if you forget it, the data is lost. |
| Brute-force | 5 wrong attempts lock the unlock screen for 15 minutes. The counter lives in a file on the device. |
| Auto-lock | The database is closed and screens are discarded after the chosen idle time. |
| Screenshots | Android `FLAG_SECURE` blocks screenshots, screen recording and the recent-apps preview. Can be disabled in Settings. |
| Android backup | Disabled for the app, so the encrypted files are not copied to cloud backup by the system. |
| Backup files | `.vbk` files: JSON encrypted with AES-256-GCM, key from Argon2id and a separate password you choose at export. |

### Limitations and honest notes

- This project has **not been independently audited**. Use it at your own risk and keep backups.
- The lockout counter protects the unlock screen. It cannot stop an attacker who copies the app's files and attacks them offline; there the strength of your master password and Argon2id is what matters. Use a long, unique password.
- Malware or a rooted/compromised device is out of scope: anything that can read the app's memory or screen can read your data while the vault is open.
- Copying a secret puts it into the system clipboard, which other apps may be able to read. The clipboard is not cleared automatically.
- Notes, names and addresses are encrypted at rest, but they are shown in lists and are searchable. Keep passwords and tokens in **secrets**, not in notes.
- There is no biometric unlock by design: only the master password opens the vault.
- Because the app's files are excluded from Android backup, **uninstalling the app deletes the data**. Make a backup first.
- The interface is currently in Russian.

## Backups

Settings → Backups:

1. **Save to file or cloud** opens the system "save" dialog. Choose Google Drive or any other location offered there.
2. **Send via…** opens the system share sheet (messengers, e-mail, cloud apps).
3. **Restore from backup** replaces all current data after confirmation.

You choose a password for each backup file (it can be the same as your master password). Without it the file cannot be opened. Backups include sections, records, secrets and links. Backups made by older versions can still be restored.

## Building

The project is a Flutter app (Android only). The `android/` folder is generated at build time by `flutter create` and configured by `tool/patch_android.sh`, so it is not stored in the repository.

### With GitHub Actions (no local setup)

1. Fork or upload this repository to GitHub.
2. *(Recommended)* create a signing key once and store it as a repository secret named `KEYSTORE_BASE64`. With the same key, new versions install over old ones and keep your data.

   ```bash
   keytool -genkeypair -keystore my.keystore -storepass android -keypass android \
     -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
     -dname "CN=Android Debug,O=Android,C=US"
   base64 -w0 my.keystore      # paste the output into the secret
   ```

   **Never commit the keystore.** Anyone who has it can sign an APK that Android will accept as an update of your app. If the secret is missing, every build uses a new random key and you must uninstall before installing the next build (back up first).
3. Open **Actions → Build APK → Run workflow**.
4. Download the `my-digital-vault-apk` artifact when the run is green and install `app-release.apk`.

### Locally

```bash
flutter create --platforms=android --org com.vault --project-name my_digital_vault .
rm -f test/widget_test.dart
KEYSTORE_BASE64="" bash tool/patch_android.sh     # or export your own base64 key first
flutter pub get
flutter test
flutter build apk --release
```

Requirements: Flutter (stable), JDK 17, Android SDK.

## Project layout

```
lib/
  main.dart            app shell, lock gate, idle timer
  vault.dart           keys, database, lockout, backup and restore
  crypto.dart          Argon2id + AES-256-GCM helpers
  models.dart          sections, icons, records, secrets
  settings.dart        non-secret settings, screenshot-protection bridge
  ui.dart              shared dialogs
  screens/             setup/unlock, home, lists, search, record card, settings
tool/patch_android.sh  Android configuration used by the build
test/                  unit tests for the crypto helpers and models
```

## License

MIT, see [LICENSE](LICENSE).

---

## Русский

[English](#my-digital-vault) · **Русский**

Офлайн-хранилище для Android с шифрованием: проекты, почтовые ящики, API-ключи и токены, аккаунты сервисов, Telegram-боты и любые разделы, которые вы создадите сами. Записи можно связывать между собой (например: *этот API-ключ относится к такому-то проекту и создан в таком-то аккаунте*).

Все данные хранятся только на вашем устройстве. В приложении нет сервера, регистрации, аналитики и обращений в сеть.

### Возможности

- **Разделы** с иконками. Пять встроенных (Проекты, Email, API Keys, Accounts, Telegram Bots). Можно добавлять свои, переименовывать, менять иконку и менять порядок перетаскиванием.
- **Записи**: название, логин, адрес (ссылка), заметки и **любое количество именованных секретов** (пароль, токен, коды восстановления и т. д.). Ссылку можно открыть из карточки.
- **Связи между записями** видны с обеих сторон. Удаление связи не удаляет записи.
- **Поиск** по названиям, логинам, адресам и заметкам с фильтром по разделу. Секреты не ищутся и не показываются в списках.
- **Секреты скрыты**, пока вы явно не нажмёте «показать» или «копировать».
- **Мастер-пароль**, блокировка на 15 минут после 5 неверных попыток, настраиваемая **автоблокировка** (1–30 минут бездействия) и **защита от скриншотов**, которую можно выключить в настройках.
- **Смена мастер-пароля** (нужен текущий).
- **Зашифрованные резервные копии**: сохранение в файл или облако через системный диалог, либо отправка через любое приложение. Восстановление атомарное: повреждённый файл или неверный пароль ничего не меняют.

### Как защищены данные

| Уровень | Описание |
| --- | --- |
| База данных | [SQLCipher](https://www.zetetic.net/sqlcipher/) (AES-256). Названия, заметки и секреты находятся внутри зашифрованной базы. |
| Ключ базы | Случайный 256-битный ключ, создаётся при первом запуске. На диске хранится только в «обёрнутом» виде. |
| Обёртка ключа | AES-256-GCM, ключ получается из мастер-пароля через **Argon2id** (19 МиБ, 2 прохода, случайная соль). Неверный пароль и подмена данных обнаруживаются. |
| Мастер-пароль | Нигде не хранится. **Восстановить его невозможно**: если забыли, данные потеряны. |
| Подбор пароля | 5 неверных попыток блокируют вход на 15 минут. Счётчик хранится в файле на устройстве. |
| Автоблокировка | После выбранного времени бездействия база закрывается, экраны сбрасываются. |
| Скриншоты | `FLAG_SECURE` блокирует скриншоты, запись экрана и превью в списке недавних приложений. Отключается в настройках. |
| Резервное копирование Android | Для приложения отключено, система не копирует зашифрованные файлы в облако. |
| Файлы копий | `.vbk`: JSON, зашифрованный AES-256-GCM, ключ из Argon2id и отдельного пароля, который вы задаёте при создании копии. |

#### Ограничения

- Проект **не проходил независимый аудит**. Используйте на свой риск и делайте резервные копии.
- Блокировка по числу попыток защищает экран входа. Если злоумышленник скопирует файлы приложения и будет подбирать пароль офлайн, защитой остаются только стойкость вашего пароля и Argon2id. Используйте длинный уникальный пароль.
- Вредоносное ПО и взломанное устройство вне модели защиты: всё, что может читать память или экран приложения, прочитает данные, пока хранилище открыто.
- Скопированный секрет попадает в буфер обмена, который могут читать другие приложения. Буфер автоматически не очищается.
- Заметки, названия и адреса зашифрованы на диске, но видны в списках и участвуют в поиске. Пароли и токены храните в **секретах**, а не в заметках.
- Биометрии нет намеренно: хранилище открывается только мастер-паролем.
- Файлы приложения исключены из резервного копирования Android, поэтому **при удалении приложения данные удаляются**. Сначала сделайте копию.
- Сейчас интерфейс на русском языке.

### Резервные копии

Настройки → Резервные копии:

1. **Сохранить в файл или облако** открывает системный диалог сохранения. Выберите Google Drive или другое место из списка.
2. **Отправить через…** открывает системное меню (мессенджеры, почта, облачные приложения).
3. **Восстановить из копии** после подтверждения заменяет все текущие данные.

Для каждого файла копии вы задаёте пароль (можно тот же, что мастер-пароль). Без него файл не открыть. В копию входят разделы, записи, секреты и связи. Копии, сделанные старыми версиями, восстанавливаются.

### Сборка

Это Flutter-приложение (только Android). Папка `android/` создаётся при сборке командой `flutter create` и настраивается скриптом `tool/patch_android.sh`, поэтому в репозитории её нет.

#### Через GitHub Actions (без установки Flutter)

1. Сделайте форк или загрузите репозиторий на GitHub.
2. *(Рекомендуется)* один раз создайте ключ подписи и сохраните его как секрет репозитория `KEYSTORE_BASE64` (команды выше, раздел English → Building). С одним и тем же ключом новые версии устанавливаются поверх старых, данные сохраняются.

   **Никогда не добавляйте keystore в репозиторий.** Тот, у кого он есть, может подписать APK, который Android примет за обновление вашего приложения. Если секрета нет, каждая сборка получает новый случайный ключ, и перед установкой следующей сборки приложение придётся удалить (сначала сделайте копию).
3. Откройте **Actions → Build APK → Run workflow**.
4. Когда сборка зелёная, скачайте артефакт `my-digital-vault-apk` и установите `app-release.apk`.

#### Локально

Команды те же, что в English → Building → Locally. Нужны Flutter (stable), JDK 17 и Android SDK.

### Лицензия

MIT, см. [LICENSE](LICENSE).
