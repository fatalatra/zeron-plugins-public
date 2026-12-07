# fataL Claude

## Что это

Шаблон Zeron в стиле Claude Code. Сделан по мотивам T3 Clawd (https://github.com/rohit3a/t3-clawd, MIT — только вдохновение, без кода) и по замерам с настоящего Claude Code. Построен поверх `nested`, поэтому вложенные чаты сохранены.

## Что внутри

```
template/
├── zeron-template.json        — id, имя, описание
├── theme.luau                 — палитра (тёмная и светлая, clay-акцент)
├── ds/
│   ├── palettes.luau          — clay-токены, плоские карточки, page = card
│   ├── tokens.luau            — объявления токенов, зазор списка 4
│   ├── sidebar.luau           — словомарка, поле поиска, Projects / Add project,
│   │                            глиняная New chat, однострочные ряды,
│   │                            плитка проекта выкл, таймер работы
│   ├── session_row.luau       — таймер и искра в рядах сессий
│   ├── working.luau           — строка спиннера в стиле Claude Code
│   ├── button.luau            — глиняный disabled без затухания
│   ├── dropdown.luau          — ряды 30, чип тега, clay-подчёрк поиска
│   ├── look.luau              — шрифт интерфейса по шаблону
│   └── themes/
│       ├── zeron-dark.json    — шрифты `.SF NS` / `.SF NS Mono`
│       └── zeron-light.json   — то же
└── screens/
    ├── shell/sidebar.luau     — compact-ключ шаблона, строки меню, зазор 0
    ├── shell/page.luau        — nested + плоские края страницы
    ├── shell/route.luau       — nested (вложенные чаты)
    ├── chat/where.luau        — чип устройства в рядах проектов
    └── settings/prefs.luau    — ширина беседы по шаблону (760 по умолчанию)
```

## Как восстановить

**A. Файл пакета:** Zeron → Settings → Templates → выбрать `package/fatal-claude.zeron-template` (или попросить агента вызвать `import_template`). Пакет подписан ключом этого мака: здесь ставится сразу, на другом устройстве Zeron попросит подтвердить.

**B. Скрипт:** `scripts/install.sh` — сделает бэкап текущей живой копии в `backups/`, развернёт `template/` и активирует шаблон.

В обоих случаях после — нажать **Keep** в Zeron. Если цвета не подхватились: Settings → Themes → «fataL Claude».

## Как сохранить изменения

`scripts/save.sh "сообщение"` — rsync живого шаблона в `template/` и коммит, если что-то изменилось. Пакет пересобрать через агента: `export_template fatal-claude`.

## Важно

- Пока не нажат Keep, шаблон работает как превью и отправка сообщений из окна заблокирована; любая правка файла снова возвращает превью.
- Настройки живут под своими ключами (`clawd_interface_font`, `clawd_conversation_width`, `clawd_sidebar_show_project_icon`, `clawd_working_since`) — значения Zeron'а у других шаблонов не трогаются.
- Шаблон собран под Zeron 0.3.4: после обновления Zeron проверь `zeron template status fatal-claude`; файлы `out_of_date` сверяй с `~/.zeron/templates/.zeron`.

## Цвета и шрифты

Тёмная тема: фон `#1F1F1F`, карточка `#191919`, clay `#D97757`. Светлая: `#F5F4ED` / `#FAF9F5`, clay `#C96442`. Интерфейс — `.SF NS`, код — `.SF NS Mono` (Claude Code использует SF Pro и SF Mono; Anthropic Sans проприетарен и не используется).

## Откат

Кнопка Revert на плашке предпросмотра (справа внизу; вернёт штатный интерфейс Zeron), или Settings → Templates, или из терминала: `zeron template use nested` / `zeron template use zeron`.
