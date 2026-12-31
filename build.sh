#!/bin/zsh
# Panel.app'i build/ klasöründe oluşturur (Apple Silicon + Intel).
#   ./build.sh            derle
#   ./build.sh --run      derle ve (yeniden) başlat
#   ./build.sh --install  derle, /Applications'a kur ve başlat
#   ./build.sh --zip      derle ve yayın için build/Panel.zip oluştur
#   ./build.sh --identity bir kez: bu projeye özel imza oluştur (aşağıya bak)
set -euo pipefail
cd "${0:A:h}"
mode="${1:-}"

# macOS verdiğin izinleri uygulamanın imzasına bağlar. Yerel imza her derlemede değiştiği için
# izinler de her güncellemede yeniden sorulur. .signing/ içindeki imza sabittir ve bunu önler.
# Kendi anahtar zincirin değişmesin diye ayrı bir ev klasöründe durur ve depoya eklenmez.
identity="Panel Local Signing"
signing="$PWD/.signing"
keychain="$signing/Library/Keychains/panel.keychain-db"
if [[ "$mode" == --identity ]]; then
  [[ -e "$keychain" ]] && { echo "Zaten var: $signing"; exit 0; }
  mkdir -p -m 700 "$signing"; mkdir -p "$signing/Library/Keychains" "$signing/Library/Preferences"
  work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
  cat > "$work/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $identity
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$work/cert.cnf" -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/id.p12" -passout pass:panel
  security create-keychain -p panel "$keychain"
  security set-keychain-settings "$keychain"
  security import "$work/id.p12" -k "$keychain" -P panel -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k panel "$keychain" >/dev/null 2>&1
  HOME="$signing" security list-keychains -d user -s "$keychain"
  echo "Oluşturuldu: $signing"
  exit 0
fi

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
cp -R Resources/en.lproj "$app/Contents/Resources/"

xattr -cr "$app"
if [[ -e "$keychain" ]]; then
  security unlock-keychain -p panel "$keychain"
  HOME="$signing" codesign --force --sign "$identity" "$app"
else
  codesign --force --sign - "$app"
fi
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
