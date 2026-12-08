#!/usr/bin/env python3
"""Глубокий аудит NexusMail. Код выхода 1 — есть CRITICAL."""
import re, sys, pathlib, collections

ROOT = pathlib.Path('.')
LIB = ROOT / 'lib'
crit, warn, info = [], [], []

def add(bucket, path, line, msg):
    bucket.append(f'{path}:{line}: {msg}')

# --- 1. Секреты в репозитории ---
for pat in ['**/*.jks', '**/*.keystore', '**/key.properties', '**/*.p12', '**/*.pem']:
    for f in ROOT.glob(pat):
        if '.git' in f.parts or 'build' in f.parts:
            continue
        add(crit, f, 0, 'СЕКРЕТ В РЕПОЗИТОРИИ — удалить из индекса и перевыпустить ключ')

# --- 2. Баланс разделителей и структурные дефекты ---
for f in sorted(LIB.rglob('*.dart')):
    src = f.read_text(encoding='utf-8')
    lines = src.split('\n')

    for op, cl, name in [('{', '}', 'фигурные'), ('(', ')', 'круглые'), ('[', ']', 'квадратные')]:
        d = src.count(op) - src.count(cl)
        if d != 0:
            add(crit, f, 0, f'несбалансированные {name}: {d:+d}')

    for i, ln in enumerate(lines, 1):
        if re.search(r'\bconst\s+[A-Z]\w*\(', ln) and '?' in ln and ':' in ln:
            add(crit, f, i, 'const с runtime-условием (ternary) — не скомпилируется')
        if 'withOpacity(' in ln:
            add(info, f, i, 'withOpacity устарел → withValues(alpha:)')
        if re.search(r'\bprint\(', ln):
            add(warn, f, i, 'print в продакшн-коде')
        if 'TODO' in ln or 'FIXME' in ln:
            add(info, f, i, 'незакрытая метка')
        if re.search(r'setState\(\(\)\s*=>', ln) and 'initState' in '\n'.join(lines[max(0,i-6):i]):
            add(warn, f, i, 'setState внутри initState')

    # ref.watch внутри вложенных builder — частая причина пустого экрана
    for m in re.finditer(r'builder:\s*\([^)]*\)\s*\{', src):
        seg = src[m.end():m.end()+2500]
        if 'ref.watch(' in seg:
            add(warn, f, src[:m.start()].count('\n')+1, 'ref.watch внутри вложенного builder')

    # Row с фиксированной шириной без Wrap/ClipRect — риск наложения панелей
    if re.search(r'SizedBox\(\s*width:\s*\d+', src) and 'Row(children:' in src and 'ClipRect' not in src:
        add(warn, f, 0, 'фиксированные панели без ClipRect — возможен выход за границы')

    if len(lines) > 800:
        add(info, f, 0, f'файл {len(lines)} строк — кандидат на декомпозицию')

    if 'Directory(' in src and '.list(recursive: true' in src and 'Isolate.run' not in src:
        add(warn, f, 0, 'рекурсивный обход ФС в UI-изоляте')

    if "SharedPreferences" in src and re.search(r"'password'", src):
        add(warn, f, 0, 'пароль хранится в открытом SharedPreferences')

# --- 3. Дубликаты провайдеров ---
names = collections.Counter()
where = {}
for f in LIB.rglob('*.dart'):
    for m in re.finditer(r'^final\s+(\w+Provider)\s*=', f.read_text(encoding='utf-8'), re.M):
        names[m.group(1)] += 1
        where.setdefault(m.group(1), []).append(str(f))
for n, c in names.items():
    if c > 1:
        add(crit, 'lib', 0, f'дубликат провайдера {n}: {", ".join(where[n])}')

# --- 4. Использование необъявленных локальных имён в чипах/условиях ---
ui = LIB / 'ui' / 'mail_list_view.dart'
if ui.exists():
    s = ui.read_text(encoding='utf-8')
    for name in ['unreadOnly', 'answeredOnly', 'colorCoding', 'starredOnly', 'collect', 'purge']:
        used = re.search(r'(?<![A-Za-z_])' + name + r'(?![A-Za-z_])', s)
        declared = re.search(r'final\s+' + name + r'\s*=', s)
        if used and not declared:
            add(crit, ui, 0, f'идентификатор {name} используется, но не объявлен')

# --- 5. Целостность сборки ---
wf = ROOT / '.github/workflows/build.yml'
if wf.exists():
    w = wf.read_text(encoding='utf-8')
    if '[skip ci]' not in w:
        add(crit, wf, 0, 'бамп версии без [skip ci] → бесконечный цикл сборок')
    if 'flutter test' not in w:
        add(warn, wf, 0, 'CI не запускает тесты')
gradle = ROOT / 'android/app/build.gradle'
if gradle.exists() and (ROOT / 'android/app/build.gradle.kts').exists():
    add(crit, gradle, 0, 'одновременно build.gradle и build.gradle.kts')

def dump(title, bucket):
    print(f'\n=== {title} ({len(bucket)}) ===')
    for x in bucket[:80]:
        print('  ' + x)
    if not bucket:
        print('  нет')

dump('CRITICAL', crit); dump('WARNING', warn); dump('INFO', info)
print(f'\nИТОГ: critical={len(crit)} warning={len(warn)} info={len(info)}')
sys.exit(1 if crit else 0)
