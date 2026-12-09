# Сборка в Codemagic и отправка в TestFlight

Сборки описаны в [`codemagic.yaml`](codemagic.yaml):

- **`ios-ci`** — «FOLIO — сборка и тесты». Запускается на каждый push и pull request: компиляция всех targets без подписи и unit-тесты. Ключи Apple не нужны.
- **`ios-testflight`** — «FOLIO → TestFlight». Запускается вручную (Start new build или API): поиск существующего приложения → номер сборки → тесты → сертификат и профили → IPA → загрузка в TestFlight.

## Состояние

| Что | Значение | Статус |
| --- | --- | --- |
| Название в App Store | **FOLIO — PDF & Scan** («FOLIO» занято). На главном экране iPhone — «FOLIO» | ✅ |
| Приложение (Bundle ID) | `com.neverlandplayworks.folio` | ✅ App ID создан, App Groups включены |
| Расширение «Поделиться» | `com.neverlandplayworks.folio.share` | ✅ App ID создан, App Groups включены |
| App Group | `group.com.neverlandplayworks.folio` | ✅ создана и привязана к обоим App ID |
| Карточка App Store Connect | SKU `folio-ios`, основной язык English (U.S.) | ✅ |
| Codemagic | приложение **folio**, workflows `ios-ci` и `ios-testflight` | Кандидат 1.0.0 подготовлен к сборке |
| Политика конфиденциальности | <https://github.com/sardorcos/folio/blob/main/PRIVACY.md> | ✅ |
| Поддержка (Support URL) | <https://github.com/sardorcos/folio/issues> | ✅ |
| Ключ App Store Connect | интеграция команды Codemagic **`monetniy-mir-asc`** | ✅ |
| Сертификат Distribution | Подбирается в Codemagic Code signing identities по профилям App Store | Проверить совпадение для обоих профилей |
| Профили App Store | `com.neverlandplayworks.folio` и `com.neverlandplayworks.folio.share` | Оба профиля включают App Group |
| TestFlight | внутренняя группа **FOLIO Internal** (доступ ко всем сборкам), владелец аккаунта добавлен | ✅ |
| История TestFlight | Бета 0.6.0 (15) обработана и доступна группе FOLIO Internal | ✅ |

Bundle ID задан в Build Settings проекта (`FOLIO_APP_BUNDLE_ID`); из него получаются идентификаторы расширения, тестов и App Group. Менять его больше нельзя — он уже зарегистрирован в App Store Connect.

Скрипт `scripts/asc_testflight.py` находит приложение (Apple ID `6837688523`). Codemagic запрашивает последнюю сборку TestFlight для версии из проекта и берёт следующий номер, начиная с 16. Если для 1.0.0 сборок ещё нет, используется 16. Ошибка API останавливает workflow.

---

## Как устроена подпись

- **Ключ App Store Connect API** берётся из интеграции команды `monetniy-mir-asc` (`integrations: app_store_connect` в `codemagic.yaml`). Codemagic передаёт его ссылкой `@file:…` на `~/.appstoreconnect/private_keys/AuthKey_<ID>.p8` — этот файл нельзя перезаписывать (скрипты FOLIO кладут свою копию в `~/folio_asc_key`).
- **Подпись App Store** использует загруженные в Codemagic профили и сертификат Apple Distribution, которому они соответствуют. `environment.ios_signing` подбирает их по Bundle ID и типу `app_store`.
- **Профили** для приложения и расширения содержат группу `group.com.neverlandplayworks.folio`. После подстановки Bundle ID команда `xcode-project use-profiles` применяет оба профиля в проекте.
- **Development-сертификат не нужен**: `xcode-project use-profiles` + `build-ipa` подписывают сразу профилями App Store.
- **Облачная подпись Xcode** (`-allowProvisioningUpdates`) не используется: у ключа `monetniy-mir-asc` нет роли Admin.

## Запустить новую сборку

Codemagic → приложение **folio** → **Start new build** → ветка `main` → workflow **FOLIO → TestFlight**. Для повторного запуска без тестов (если код не менялся) можно передать переменную `SKIP_TESTS=1`.

## После сборки

- В разделе **Artifacts** будут IPA, dSYM и результаты тестов. Логи xcodebuild — в `/tmp/xcodebuild_logs`.
- После загрузки Apple обрабатывает сборку 5–30 минут, затем она появляется в App Store Connect → **TestFlight**.
- **Внутреннее тестирование:** доступ к обработанным сборкам определяется настройками существующей группы **FOLIO Internal**. Workflow загружает IPA и не меняет группы или тестировщиков.
- При первой сборке App Store Connect может спросить про шифрование. Ответ уже указан в проекте (`ITSAppUsesNonExemptEncryption = NO`), вопрос появиться не должен.

## Если сборка упала

| Шаг | Частая причина | Что сделать |
| --- | --- | --- |
| Подпись | Профиль не содержит App Group | Проверить в Identifiers, что у обоих App ID в App Groups отмечена `group.com.neverlandplayworks.folio`, и запустить сборку снова |
| Подпись | Не найден совместимый сертификат | Проверить соответствие сертификата и обоих профилей в Codemagic Code signing identities |
| Unit-тесты | Ошибка компиляции или упавший тест | Открыть лог шага; ошибки компиляции нужно исправить в коде |
| Загрузка | «No suitable application records» | Проверить, что карточка «FOLIO — PDF & Scan» создана с Bundle ID `com.neverlandplayworks.folio` |
| Загрузка | «The bundle version must be higher» | Дождаться обработки предыдущей загрузки и повторить workflow. Если номер всё ещё занят, поднять минимальный номер в проекте |

## Что увидят тестировщики

Текст «What to Test» для TestFlight берётся из [`release_notes.txt`](release_notes.txt) (на английском — основной язык карточки). Интерфейс приложения пока на русском.
