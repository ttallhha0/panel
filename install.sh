#!/bin/bash
# Panel'in son sürümünü indirir, Uygulamalar klasörüne kurar ve açar.
#   curl -fsSL https://raw.githubusercontent.com/ttallhha0/panel/main/install.sh | bash
# Güncellemek için aynı komutu yeniden çalıştır.
# Başka bir klasöre kurmak için: ... | PANEL_DIR="$HOME/Applications" bash
set -euo pipefail

# Bütün iş bir fonksiyonun içinde: indirme yarıda kesilirse yarım betik çalışmaz.
main() {
  local url="https://github.com/ttallhha0/panel/releases/latest/download/Panel.zip"
  local dir="${PANEL_DIR:-/Applications}"
  fail() { echo "Kurulamadı: $1" >&2; exit 1; }

  [[ "$(uname)" == Darwin ]] || fail "Panel yalnızca Mac'te çalışır."
  local version; version=$(sw_vers -productVersion)
  (( ${version%%.*} >= 14 )) || fail "macOS 14 veya üstü gerekiyor, sende $version var."
  mkdir -p "$dir" 2>/dev/null || true
  [[ -w "$dir" ]] || fail "$dir klasörüne yazma iznin yok. Yönetici hesabıyla dene."

  if [[ -e "$dir/Panel.app" ]]; then
    local existing; existing=$(defaults read "$dir/Panel.app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)
    [[ "$existing" == local.panel.trackpad ]] || fail "$dir içinde Panel adlı başka bir uygulama var. Üzerine yazmadım."
  fi

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  echo "Panel indiriliyor…"
  curl -fsSL --retry 2 -o "$tmp/Panel.zip" "$url" || fail "indirilemedi. İnternet bağlantını kontrol et."
  ditto -x -k "$tmp/Panel.zip" "$tmp"
  codesign --verify --strict "$tmp/Panel.app" 2>/dev/null || fail "indirilen dosya bozuk görünüyor. Yeniden dene."

  pkill -f '/Panel.app/Contents/MacOS/Panel' 2>/dev/null || true
  sleep 0.5
  rm -rf "$dir/Panel.app"
  ditto "$tmp/Panel.app" "$dir/Panel.app"
  open "$dir/Panel.app"
  echo "Kuruldu: $dir/Panel.app"
  echo "Ayarlar menü çubuğundaki el simgesinde."
}

main
