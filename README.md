# Panel

MacBook trackpad'inin kenarlarını ve köşelerini kısayola çevirir. Parmağını kenardan kaydırır ya da köşeden bir daire çizersin; ses değişir, video sarılır, uygulama açılır, Mac kilitlenir. Hangi hareketin ne yapacağını sen seçersin.

Kurulduğunda hareketler şöyle gelir:

| Nereden | Nasıl | Ne olur |
| --- | --- | --- |
| Sol şerit | Yukarı / aşağı | Ekran parlaklığı |
| Sağ şerit | Yukarı / aşağı | Ses |
| Üst şerit | Sağa / sola | Çalan video veya müzik ileri / geri sarılır |
| Alt şerit | Soldan sağa | Açık uygulamaların hepsi kapanır |
| Alt şerit | Sağdan sola | Mac kapanır |
| Bir köşe | Saat yönünde daire | Mac kilitlenir |
| Bir köşe | Saat yönünün tersine daire | Ekran görüntüsü aracı açılır |

![Çentikten açılan göstergeler](docs/gosterge.png)

## Kurulum

macOS 14 veya üstü gerekir. Apple ve Intel işlemcili Mac'lerde çalışır.

1. **Terminal**'i aç: ⌘ + boşluk tuşlarına bas, "Terminal" yaz, Enter'a bas.
2. Şu satırı yapıştır ve Enter'a bas:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/ttallhha0/panel/main/install.sh | bash
   ```

3. Panel açılınca macOS, Panel'in **loginwindow**'u denetlemesine izin verip vermediğini sorar. Mac'i kapatan veya yeniden başlatan bir hareket kullanacaksan izin ver. Diğerleri izin istemez.

Zip'i tarayıcıdan indirirsen macOS uygulamayı açmayabilir, çünkü uygulama Apple'a onaylatılmadı. Yukarıdaki komutla kurunca bu sorun çıkmaz.

## Kullanım

- Tek parmak kullan ve hareketi trackpad'in **en kenarından** başlat.
- **Sararken** gideceğin yeri ekranda görürsün. Parmağını durdurunca ya da kaldırınca oraya atlar. Uzun videoda aynı hareket daha çok sarar.
- **Kaydırarak işlem yaparken** parmağını şeridin bir ucundan başlatıp yarısından fazlasını geç.
- **Daire çizerken** parmağını bir köşeden başlatıp tam bir tur çiz. Dört köşe de olur.
- İşlemler, ekrandaki çubuk dolduktan sonra parmağını kaldırınca çalışır. **Vazgeçmek için** çubuk dolmadan parmağını kaldır ya da geri dön.

Uygulamalar zorla kapatılmaz. Kaydedilmemiş belgen varsa o uygulama sana sorar ve yanıtlayana kadar açık kalır; bu durumda Mac'in kapanması da bekler. Tüm uygulamaları kapatınca Finder açık kalır.

## Kendine göre ayarla

Menü çubuğundaki el simgesine tıkla, sonra değiştirmek istediğin harekete tıkla.

<img src="docs/ayarlar.png" width="640" alt="Ayar paneli ve daire hareketinin ayarları">

Her şerit üç şekilde çalışabilir:

- **Kaydırarak ayarla:** ekran parlaklığı, ses, klavye ışığı veya ileri / geri sarma. Hassasiyeti her şerit için ayrıdır.
- **İşlem yap:** iki yöne iki ayrı işlem.
- **Kapalı**

Dairenin iki yönüne de birer işlem seçersin. Seçebileceğin işlemler:

| | |
| --- | --- |
| Aç | Uygulama, web sitesi, dosya veya klasör, Kestirmeler'deki bir kestirme |
| Kapat | Seçtiğin uygulama, öndeki uygulama, tüm uygulamalar |
| Ses ve müzik | Oynat / duraklat, sonraki, önceki, sesi veya mikrofonu aç / kapat, sesi bir değere getir |
| Ekran | Parlaklığı bir değere getir, koyu / açık görünüm, Night Shift, True Tone, ekran koruyucu, ekranı kapat |
| Mac | Kilitle, ekran görüntüsü, Mission Control, masaüstünü göster, uyanık tut, uyut, yeniden başlat, kapat |

Listede olmayan bir şey için, örneğin Wi-Fi, Bluetooth veya Odak, Kestirmeler uygulamasında bir kestirme hazırlayıp onu seç.

Her hareketi "Varsayılana dön" ile, hepsini birden "Sıfırla" ile ilk hâline getirebilirsin.

Simgeyi göremiyorsan menü çubuğu dolmuş olabilir. Uygulamalar klasöründen Panel'i yeniden aç, ayarlar pencerede gelir.

## Güncelleme ve kaldırma

Güncellemek için kurulum komutunu yeniden çalıştır. Ayarların korunur, ama macOS kapatma iznini yeniden sorabilir.

Kaldırmak için önce ayarlardan "Mac açılınca başlat"ı kapat, sonra:

```bash
pkill -f '/Panel.app/Contents/MacOS/Panel'; rm -rf /Applications/Panel.app; defaults delete local.panel.trackpad
```

## Bilinen sınırlar

- Parlaklık yalnızca MacBook'un kendi ekranında değişir, harici monitörde değişmez.
- Sarma, macOS Denetim Merkezi'nde "Şu An Çalınan" olarak görünen içerikte çalışır. Canlı yayınlar ve bazı siteler sarmaya izin vermez.
- Trackpad, parlaklık, klavye ışığı, sarma, kilitleme ve görünüm ayarları için Apple'ın belgelemediği arayüzler kullanılıyor. Büyük bir macOS güncellemesi bunları bozabilir.

## Kaynaktan derleme

Xcode gerekir.

```bash
git clone https://github.com/ttallhha0/panel.git && cd panel
./build.sh --install   # derle, kur, başlat
swift test             # hareket kurallarının testleri
```

Hareket kuralları [GestureEngine.swift](Sources/PanelCore/GestureEngine.swift) içinde, işlemler [Actions.swift](Sources/Panel/Actions.swift) içinde.
