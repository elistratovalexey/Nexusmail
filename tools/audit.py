#!/usr/bin/env python3
"""Аудит NexusMail. Комментарии и строковые литералы исключаются из анализа.
Код выхода 1 — только при CRITICAL (то, что не ловит компилятор)."""
import re, sys, pathlib, collections

ROOT = pathlib.Path('.')
LIB = ROOT / 'lib'
crit, warn, info = [], [], []

def add(b, p, ln, msg): b.append(f'{p}:{ln}: {msg}')

def strip_dart(src: str) -> str:
    """Убирает комментарии и строковые литералы (в т.ч. raw и triple), сохраняя код."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c == '/' and i + 1 < n and src[i+1] == '/':
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if c == '/' and i + 1 < n and src[i+1] == '*':
            j = src.find('*/', i + 2); i = n if j < 0 else j + 2; out.append(' '); continue
        if c in '\'"':
            raw = i > 0 and src[i-1] == 'r'
            q = c * 3 if src[i:i+3] == c * 3 else c
            j = i + len(q)
            while j < n:
                if not raw and src[j] == '\\': j += 2; continue
                if not raw and src.startswith('${', j):
                    depth, j = 1, j + 2
                    while j < n and depth:
                        if src[j] == '{': depth += 1
                        elif src[j] == '}': depth -= 1
                        j += 1
                    continue
                if src.startswith(q, j): j += len(q); break
                j += 1
            out.append('S'); i = j; continue
        out.append(c); i += 1
    return ''.join(out)

def line_of(text, pos): return text.count('\n', 0, pos) + 1

# --- секреты в дереве ---
for pat in ['**/*.jks', '**/*.keystore', '**/key.properties', '**/*.p12', '**/*.pem']:
    for f in ROOT.glob(pat):
        if '.git' in f.parts or 'build' in f.parts: continue
        add(crit, f, 0, 'СЕКРЕТ В РЕПОЗИТОРИИ')

for f in sorted(LIB.rglob('*.dart')):
    src = f.read_text(encoding='utf-8')
    code = strip_dart(src)
    lines = src.split('\n')

    for op, cl, name in [('{','}','фигурные'), ('(',')','круглые'), ('[',']','квадратные')]:
        d = code.count(op) - code.count(cl)
        if d:
            depth, bad = 0, 0
            for k, ch in enumerate(code):
                if ch == op: depth += 1
                elif ch == cl:
                    depth -= 1
                    if depth < 0 and not bad: bad = k; depth = 0
            add(crit, f, line_of(code, bad) if bad else 0,
                f'несбалансированные {name}: {d:+d}' + (' — отрицательная вложенность здесь' if bad else ''))

    # ternary внутри const — предупреждение (реальные ошибки ловит dart analyze)
    for m in re.finditer(r'\bconst\s+[A-Z]\w*\s*(?:<[^>]*>)?\s*\(', code):
        op = code.index('(', m.end() - 1)
        depth, j = 0, op
        while j < len(code):
            if code[j] == '(': depth += 1
            elif code[j] == ')':
                depth -= 1
                if depth == 0: break
            j += 1
        inner = code[op+1:j]
        if re.search(r'\?(?![.?])[^?:]{0,200}:', inner):
            add(warn, f, line_of(code, m.start()), 'ternary внутри const — проверь, что операнды константны')

    for i, ln in enumerate(lines, 1):
        if 'withOpacity(' in ln: add(info, f, i, 'withOpacity → withValues(alpha:)')
        if re.search(r'\bprint\(', ln): add(warn, f, i, 'print в продакшн-коде')
        if 'TODO' in ln or 'FIXME' in ln: add(info, f, i, 'незакрытая метка')

    if len(lines) > 500: add(info, f, 0, f'файл {len(lines)} строк — модуль велик — держите UI-файлы до 500 строк')
    if '.list(recursive: true' in code and 'Isolate.run' not in code:
        add(warn, f, 0, 'рекурсивный обход ФС в UI-изоляте')
    if 'SharedPreferences' in code and "'password'" in src:
        add(warn, f, 0, 'пароль в открытом SharedPreferences')

# --- дубликаты провайдеров ---
names, where = collections.Counter(), {}
for f in LIB.rglob('*.dart'):
    for m in re.finditer(r'^final\s+(\w+Provider)\s*=', f.read_text(encoding='utf-8'), re.M):
        names[m.group(1)] += 1; where.setdefault(m.group(1), []).append(str(f))
for nm, c in names.items():
    if c > 1: add(crit, 'lib', 0, f'дубликат провайдера {nm}: {", ".join(where[nm])}')

# --- использование необъявленных локальных имён ---
ui = LIB / 'ui' / 'mail_list_view.dart'
if ui.exists():
    code = strip_dart(ui.read_text(encoding='utf-8'))
    for nm in ['unreadOnly', 'answeredOnly', 'colorCoding', 'starredOnly']:
        if re.search(r'(?<![A-Za-z_])' + nm + r'(?![A-Za-z_])', code) and not re.search(r'final\s+' + nm + r'\s*=', code):
            add(crit, ui, 0, f'{nm} используется, но не объявлен')

# --- целостность CI ---
wf = ROOT / '.github/workflows/build.yml'
if wf.exists():
    w = wf.read_text(encoding='utf-8')
    if '[skip ci]' not in w: add(crit, wf, 0, 'бамп версии без [skip ci] → цикл сборок')
    if 'flutter test' not in w: add(warn, wf, 0, 'CI не запускает тесты')
g, gk = ROOT / 'android/app/build.gradle', ROOT / 'android/app/build.gradle.kts'
if g.exists() and gk.exists(): add(crit, g, 0, 'одновременно build.gradle и build.gradle.kts')

def dump(t, b):
    print(f'\n=== {t} ({len(b)}) ===')
    for x in b[:60]: print('  ' + x)
    if not b: print('  нет')

dump('CRITICAL', crit); dump('WARNING', warn); dump('INFO', info)
print(f'\nИТОГ: critical={len(crit)} warning={len(warn)} info={len(info)}')
sys.exit(1 if crit else 0)
