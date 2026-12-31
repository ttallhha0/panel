# Panel

MacBook trackpad'inin kenarlarını kısayola çevirir. Parmağını kenardan kaydırırsın; parlaklık ya da ses değişir, uygulamalar veya Mac kapanır.

| Nereden | Nasıl | Ne olur |
| --- | --- | --- |
| Sol şerit | Yukarı / aşağı | Ekran parlaklığı |
| Sağ şerit | Yukarı / aşağı | Ses |
| Alt şerit | Soldan sağa | Açık uygulamaların hepsi kapanır |
| Alt şerit | Sağdan sola | Mac kapanır |

![Çentikten açılan göstergeler](docs/gosterge.png)

## Kurulum

macOS 14 veya üstü gerekir. Apple ve Intel işlemcili Mac'lerde çalışır.

1. **Terminal**'i aç: ⌘ + boşluk tuşlarına bas, "Terminal" yaz, Enter'a bas.
2. Şu satırı yapıştır ve Enter'a bas:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/ttallhha0/panel/main/install.sh | bash
   ```

3. Panel açılınca macOS, Panel'in **loginwindow**'u denetlemesine izin verip vermediğini sorar. Mac'i kapatma hareketini kullanacaksan izin ver. Diğer hareketler izin istemez.

Zip'i tarayıcıdan indirirsen macOS uygulamayı açmayabilir, çünkü uygulama Apple'a onaylatılmadı. Yukarıdaki komutla kurunca bu sorun çıkmaz.

## Kullanım

- Tek parmak kullan ve hareketi trackpad'in **en kenarından** başlat.
- Alt şeritte parmağını bir uçtan başlatıp trackpad'in yarısından fazlasını geç. Ekrandaki çubuk dolunca parmağını kaldır; eylem o anda çalışır.
- **Vazgeçmek için** çubuk dolmadan parmağını kaldır, geri kaydır ya da yukarı çek.

Uygulamalar zorla kapatılmaz. Kaydedilmemiş belgen varsa o uygulama sana sorar ve yanıtlayana kadar açık kalır; bu durumda Mac'in kapanması da bekler. Finder açık kalır.

## Ayarlar

Menü çubuğundaki el simgesine tıkla. Parlaklık ve sesin hassasiyetini ayrı ayrı ayarlayabilir, istemediğin hareketi kapatabilir, Panel'in Mac'le birlikte açılmasını seçebilirsin. Üstteki haritada parmaklarını canlı görürsün.

<img src="docs/ayarlar.png" width="340" alt="Ayar paneli">

Simgeyi göremiyorsan menü çubuğu dolmuş olabilir. Uygulamalar klasöründen Panel'i yeniden aç, ayarlar pencerede gelir.

## Güncelleme ve kaldırma

Güncellemek için kurulum komutunu yeniden çalıştır. macOS kapatma iznini yeniden sorabilir.

Kaldırmak için önce ayarlardan "Mac açılınca başlat"ı kapat, sonra:

```bash
pkill -f '/Panel.app/Contents/MacOS/Panel'; rm -rf /Applications/Panel.app; defaults delete local.panel.trackpad
```

## Bilinen sınırlar

- Parlaklık yalnızca MacBook'un kendi ekranında değişir, harici monitörde değişmez.
- Trackpad ve parlaklık için Apple'ın belgelemediği arayüzler kullanılıyor. Büyük bir macOS güncellemesi bunları bozabilir.

## Kaynaktan derleme

Xcode gerekir.

```bash
git clone https://github.com/ttallhha0/panel.git && cd panel
./build.sh --install   # derle, kur, başlat
swift test             # hareket kurallarının testleri
```

Hareket kuralları [GestureEngine.swift](Sources/PanelCore/GestureEngine.swift) içinde, alt şeridin yaptığı işler [Actions.swift](Sources/Panel/Actions.swift) içinde.
