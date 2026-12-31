#!/bin/zsh
# Panel.app'i build/ klasöründe oluşturur (Apple Silicon + Intel).
#   ./build.sh            derle
#   ./build.sh --run      derle ve (yeniden) başlat
#   ./build.sh --install  derle, /Applications'a kur ve başlat
#   ./build.sh --zip      derle ve yayın için build/Panel.zip oluştur
set -euo pipefail
cd "${0:A:h}"
mode="${1:-}"

swift build -c release --product Panel --arch arm64 --arch x86_64 --scratch-path .build/app
binary=$(swift build -c release --arch arm64 --arch x86_64 --scratch-path .build/app --show-bin-path)/Panel

# Paket geçici klasörde kurulup imzalanır: Masaüstü gibi yerlerde Finder'ın eklediği
# etiketler imzayı bozabiliyor.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/Panel.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Panel"
strip -S -x "$app/Contents/MacOS/Panel"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

# Varsayılan yerel imza hiçbir onay istemez. Mac'i kapatma izni her derlemede yeniden
# sorulmasın istersen geliştirici sertifikanla imzala (anahtar zinciri onay isteyebilir):
#   PANEL_SIGN="Apple Development" ./build.sh --run
xattr -cr "$app"
codesign --force --sign "${PANEL_SIGN:--}" "$app"
codesign --verify --strict "$app"

target="$PWD/build"
[[ "$mode" == --install ]] && target=/Applications
mkdir -p "$target"
if [[ "$mode" == --run || "$mode" == --install ]]; then
  pkill -f '/Panel.app/Contents/MacOS/Panel' || true
  sleep 0.5
fi
rm -rf "$target/Panel.app"
ditto "$app" "$target/Panel.app"
[[ "$mode" == --zip ]] && ditto -c -k --keepParent "$app" build/Panel.zip
[[ "$mode" == --run || "$mode" == --install ]] && open "$target/Panel.app"
echo "Hazır: $target/Panel.app"
