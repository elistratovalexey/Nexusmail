#!/usr/bin/env bash
# Установка NexusMail в систему Ubuntu: иконка, .desktop, mailto, закрепление в доке.
set -euo pipefail

APP_ID="com.nexusmail.nexusmail"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PREFIX="$HOME/.local"
PIN=0
AUTOSTART=0
BUNDLE=""

for a in "$@"; do
  case "$a" in
    --system) PREFIX="/usr" ;;
    --pin) PIN=1 ;;
    --autostart) AUTOSTART=1 ;;
    --bundle=*) BUNDLE="${a#--bundle=}" ;;
  esac
done

if [ -z "$BUNDLE" ]; then
  for c in "$ROOT/build/linux/x64/release/bundle" "$ROOT/build/linux/release/bundle" "/opt/nexusmail"; do
    [ -x "$c/nexusmail" ] && BUNDLE="$c" && break
  done
fi
if [ -z "$BUNDLE" ]; then
  echo "Сначала соберите: flutter build linux --release" >&2
  exit 1
fi

TARGET="$PREFIX/share/nexusmail"
SUDO=""
[ "$PREFIX" = "/usr" ] && SUDO="sudo"

echo "→ Копирую приложение в $TARGET"
$SUDO mkdir -p "$TARGET"
$SUDO cp -a "$BUNDLE/." "$TARGET/"
$SUDO mkdir -p "$PREFIX/bin"
$SUDO ln -sf "$TARGET/nexusmail" "$PREFIX/bin/nexusmail"

echo "→ Устанавливаю иконку"
$SUDO mkdir -p "$PREFIX/share/icons/hicolor/scalable/apps"
$SUDO install -m644 "$HERE/nexusmail.svg" "$PREFIX/share/icons/hicolor/scalable/apps/nexusmail.svg"

echo "→ Создаю запись приложения"
$SUDO mkdir -p "$PREFIX/share/applications"
sed "s|@EXEC@|$TARGET/nexusmail|g" "$HERE/$APP_ID.desktop" \
  | $SUDO tee "$PREFIX/share/applications/$APP_ID.desktop" >/dev/null
$SUDO chmod 644 "$PREFIX/share/applications/$APP_ID.desktop"

command -v update-desktop-database >/dev/null && $SUDO update-desktop-database "$PREFIX/share/applications" || true
command -v gtk-update-icon-cache >/dev/null && $SUDO gtk-update-icon-cache -f -t "$PREFIX/share/icons/hicolor" || true
command -v xdg-mime >/dev/null && xdg-mime default "$APP_ID.desktop" x-scheme-handler/mailto || true

if [ "$AUTOSTART" = "1" ]; then
  mkdir -p "$HOME/.config/autostart"
  cp "$PREFIX/share/applications/$APP_ID.desktop" "$HOME/.config/autostart/$APP_ID.desktop"
  echo "→ Автозапуск включён"
fi

if [ "$PIN" = "1" ] && command -v gsettings >/dev/null; then
  python3 - <<'PY'
import ast, subprocess
key = ['gsettings', 'get', 'org.gnome.shell', 'favorite-apps']
raw = subprocess.run(key, capture_output=True, text=True).stdout.strip()
try:
    apps = ast.literal_eval(raw) if raw.startswith('[') else []
except Exception:
    apps = []
if raw.startswith('@as'):
    apps = ast.literal_eval(raw.split(' ', 1)[1])
app = 'com.nexusmail.nexusmail.desktop'
if app not in apps:
    apps.append(app)
subprocess.run(['gsettings', 'set', 'org.gnome.shell', 'favorite-apps', str(apps)], check=False)
print('→ Закреплено в доке GNOME')
PY
fi

echo
echo "Готово. Приложение «NexusMail» появилось в меню."
echo "Если значок в доке всё ещё безымянный — выйдите из сеанса и войдите заново (обновляется кэш GNOME)."
