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
  # Panel'in ilk açılışta seçtiği dille aynı kural: bölge Türkiye ya da diller arasında Türkçe.
  local turkish=""
  [[ "$(defaults read -g AppleLocale 2>/dev/null)" == *_TR* || "$(defaults read -g AppleLanguages 2>/dev/null)" == *'"tr'* || "$(defaults read -g AppleLanguages 2>/dev/null)" == *' tr'* ]] && turkish=1
  t() { if [[ -n "$turkish" ]]; then echo "$1"; else echo "$2"; fi; }
  fail() { echo "$(t "Kurulamadı" "Couldn't install"): $1" >&2; exit 1; }

  [[ "$(uname)" == Darwin ]] || fail "$(t "Panel yalnızca Mac'te çalışır." "Panel only runs on a Mac.")"
  local version; version=$(sw_vers -productVersion)
  (( ${version%%.*} >= 14 )) || fail "$(t "macOS 14 veya üstü gerekiyor, sende $version var." "Panel needs macOS 14 or later. You have $version.")"
  mkdir -p "$dir" 2>/dev/null || true
  [[ -w "$dir" ]] || fail "$(t "$dir klasörüne yazma iznin yok. Yönetici hesabıyla dene." "You can't write to $dir. Try an administrator account.")"

  if [[ -e "$dir/Panel.app" ]]; then
    local existing; existing=$(defaults read "$dir/Panel.app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)
    [[ "$existing" == local.panel.trackpad ]] || fail "$(t "$dir içinde Panel adlı başka bir uygulama var. Üzerine yazmadım." "$dir already has a different app called Panel. It was left untouched.")"
  fi

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  t "Panel indiriliyor…" "Downloading Panel…"
  curl -fsSL --retry 2 -o "$tmp/Panel.zip" "$url" || fail "$(t "indirilemedi. İnternet bağlantını kontrol et." "the download failed. Check your internet connection.")"
  ditto -x -k "$tmp/Panel.zip" "$tmp"
  codesign --verify --strict "$tmp/Panel.app" 2>/dev/null || fail "$(t "indirilen dosya bozuk görünüyor. Yeniden dene." "the downloaded file looks damaged. Try again.")"

  pkill -f '/Panel.app/Contents/MacOS/Panel' 2>/dev/null || true
  sleep 0.5
  rm -rf "$dir/Panel.app"
  ditto "$tmp/Panel.app" "$dir/Panel.app"
  open "$dir/Panel.app"
  echo "$(t "Kuruldu" "Installed"): $dir/Panel.app"
  t "Ayarlar menü çubuğundaki el simgesinde." "Open the settings from the hand icon in the menu bar."
}

main
