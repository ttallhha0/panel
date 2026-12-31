# Panel

**Türkçe** · [English](README.en.md)

MacBook trackpad'inin kenarlarını ve köşelerini kısayola çevirir. Parmağını kenardan kaydırır ya da bir köşede kısa süre tutarsın; ses değişir, video sarılır, uygulama açılır, Mac kilitlenir. Hangi hareketin ne yapacağını sen seçersin. Yanında bir arama çubuğu, son kopyaladıklarının listesi, istediğin işe bağladığın klavye kısayolları, ekran görüntüsünü doğrudan yapıştırma ve Mac'i uyanık tutma da gelir. Türkçe ve İngilizce çalışır.

Kurulduğunda hareketler şöyle gelir:

| Nereden | Nasıl | Ne olur |
| --- | --- | --- |
| Sol şerit | Yukarı / aşağı | Ekran parlaklığı |
| Sağ şerit | Yukarı / aşağı | Ses |
| Üst şerit | Sağa / sola | Çalan video veya müzik ileri / geri sarılır |
| Alt şerit | Soldan sağa | Açık uygulamaların hepsi kapanır |
| Alt şerit | Sağdan sola | Mac kapanır |
| Sol üst köşe | Basılı tut | Mac kilitlenir |
| Sağ üst köşe | Basılı tut | Ekran görüntüsü aracı fotoğraf kipinde açılır |

![Çentikten açılan göstergeler](docs/gosterge.png)

## Kurulum

macOS 14 veya üstü gerekir. Apple ve Intel işlemcili Mac'lerde çalışır.

1. **Terminal**'i aç: ⌘ + boşluk tuşlarına bas, "Terminal" yaz, Enter'a bas.
2. Şu satırı yapıştır ve Enter'a bas:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/ttallhha0/panel/main/install.sh | bash
   ```

3. Panel açılınca macOS, Panel'in **loginwindow**'u denetlemesine izin verip vermediğini sorar. Mac'i kapatan veya yeniden başlatan bir hareket kullanacaksan izin ver. Ekran görüntüsü klasörü için de bir kez izin isteyebilir.

Zip'i tarayıcıdan indirirsen macOS uygulamayı açmayabilir, çünkü uygulama Apple'a onaylatılmadı. Yukarıdaki komutla kurunca bu sorun çıkmaz.

## Kullanım

- Tek parmak kullan ve hareketi trackpad'in **en kenarından** başlat.
- **Sararken** gideceğin yeri ekranda görürsün. Parmağını durdurunca ya da kaldırınca oraya atlar. Uzun videoda aynı hareket daha çok sarar.
- **Kaydırarak işlem yaparken** parmağını şeridin bir ucundan başlatıp yarısından fazlasını geç. Ekrandaki çubuk dolunca parmağını kaldır; işlem o anda çalışır.
- **Köşede** parmağını koyup yarım saniye bekle. Çubuk dolunca işlem kendiliğinden çalışır. Bastırıp tıklaman gerekmez.
- **Vazgeçmek için** çubuk dolmadan parmağını kaldır.

Uygulamalar zorla kapatılmaz. Kaydedilmemiş belgen varsa o uygulama sana sorar ve yanıtlayana kadar açık kalır; bu durumda Mac'in kapanması da bekler. Tüm uygulamaları kapatınca Finder açık kalır.

## Kendine göre ayarla

Menü çubuğundaki el simgesine tıkla, sonra değiştirmek istediğin harekete tıkla. Dili sağ üstteki listeden değiştirirsin.

<img src="docs/ayarlar.png" width="900" alt="Hareketler, köşeler ve araçlar">

Açılan ekranda **Hareketler** seçili gelir. Her şerit üç şekilde çalışabilir:

- **Kaydırarak ayarla:** ekran parlaklığı, ses, klavye ışığı veya ileri / geri sarma. Hassasiyeti her şerit için ayrıdır.
- **İşlem yap:** iki yöne iki ayrı işlem.
- **Kapalı**

Dört köşenin her birine ayrı bir işlem seçebilirsin. Alt köşeler, avuç içi değebildiği için boş gelir. Basma süresini de buradan değiştirirsin; Mac'i veya tüm uygulamaları kapatan işler yanlışlıkla çalışmasın diye köşede en az 1,5 saniye ister.

Seçebileceğin işlemler:

| | |
| --- | --- |
| Aç | Uygulama, web sitesi, dosya veya klasör, Kestirmeler'deki bir kestirme |
| Panel | Arama çubuğu, son kopyalananlar |
| Kapat | Seçtiğin uygulama, öndeki uygulama, tüm uygulamalar |
| Ses ve müzik | Oynat / duraklat, sonraki, önceki, sesi veya mikrofonu aç / kapat, sesi bir değere getir |
| Ekran | Parlaklığı bir değere getir, koyu / açık görünüm, Night Shift, True Tone, ekran koruyucu, ekranı kapat |
| Mac | Kilitle, ekran görüntüsü, Mission Control, masaüstünü göster, uyanık tut, uyut, yeniden başlat, kapat |

Listede olmayan bir şey için, örneğin Wi-Fi, Bluetooth veya Odak, Kestirmeler uygulamasında bir kestirme hazırlayıp onu seç.

Her hareketi "Varsayılana dön" ile, hepsini birden "Sıfırla" ile ilk hâline getirebilirsin.

Simgeyi göremiyorsan menü çubuğu dolmuş olabilir. Uygulamalar klasöründen Panel'i yeniden aç, ayarlar pencerede gelir.

## Araçlar

Ayarların üstündeki **Araçlar** bölümünden açıp kapatırsın.

<img src="docs/arama.png" width="640" alt="Arama çubuğu ve son kopyalananlar">

### Arama çubuğu

⌘ Boşluk ile açılır. Yazdığına göre:

- **İşlem** yazarsan sonucu gösterir: `1.250*%18`, `200+%18`, `2(3+4)^2`, `karekök 81`. Enter sonucu kopyalar.
- **Uygulama adı** yazarsan uygulamayı açar.
- **Site adresi** yazarsan siteyi açar.
- Kalanını web'de arar. Google, DuckDuckGo, Bing veya Yandex seçebilirsin. Enter'a basana kadar yazdıkların internete gitmez.

⌘ Boşluk'u Mac'inde büyük ihtimalle Spotlight kullanıyor. Sistem Ayarları → Klavye → Klavye Kısayolları → Spotlight'tan kapatınca Panel'e geçer. İstersen Panel'e başka bir kısayol da verebilirsin.

### Son kopyalananlar

Önce Araçlar'dan bir kısayol seç; kayıt o zaman başlar. Kısayola basınca son 200 kopyan en yeniden eskiye sıralanır: metinler, bağlantılar, görseller ve dosyalar. Yazarak ara, ok tuşlarıyla gez, Enter'a bas, ⌘V ile yapıştır.

- ⌘1 – ⌘9 ilk dokuz öğeyi doğrudan seçer, ⌥⌫ seçili öğeyi siler.
- "Seçince doğrudan yapıştır" açıksa ⌘V'ye gerek kalmaz. macOS bunun için Erişilebilirlik izni ister.
- Liste yalnızca senin Mac'inde, şifrelenmeden durur. Parola yöneticilerinin gizli diye işaretlediği kopyalar kaydedilmez, ama bir parolayı başka bir yerden kopyalarsan listeye girer. Oradan silebilirsin.

### Klavye kısayolları

"Ekle"ye bas, tuşları seç, ne yapacağını seç. Uygulama, site, dosya veya kestirme açabilir, yukarıdaki işlemlerden herhangi birini yapabilir. Örneğin ⌃⌥M Müzik'i, ⌃⌥Y YouTube'u açsın.

Eklediklerin kapalı durur, yanında yalnızca sayısı görünür. Listeyi açmak için "Klavye kısayolları" başlığına tıkla.

- Kısayol hangi uygulamada olursan ol çalışır ve o tuşları uygulamalardan alır. ⌃⌥ ile başlayan tuşları uygulamalar pek kullanmaz.
- macOS'in kendi tuşları seçilemez. Tuş seçerken basınca bir şey değişmiyorsa o tuşları macOS veya başka bir uygulama kullanıyordur.
- Mac'i kapatan, yeniden başlatan veya tüm uygulamaları kapatan kısayola arka arkaya iki kez basman gerekir.

### Uyanık kal

Açıkken Mac kendiliğinden uyumaz. Süreyi seçebilirsin: kapatana kadar, 30 dakika, 1, 2 veya 4 saat. "Ekran kapanabilsin"i işaretlersen yalnızca ekran kapanır, Mac çalışmayı sürdürür; indirme gibi uzun işler için uygundur.

Açık olduğunu unutma diye menü çubuğundaki el simgesi fincana döner. Kapağı kapatırsan Mac yine uyur. Panel'den çıkınca uyanık kalma da biter. Bir kenara veya köşeye "Uyanık tut / bırak" işlemini de bağlayabilirsin.

### Ekran görüntüsü

Aldığın ekran görüntüsü dosyaya kaydedildiği anda panoya da kopyalanır; ⌘V ile istediğin yere yapıştırırsın. macOS bir kez klasör izni sorar.

Panel'in panoya koyduğu fotoğraf bir kez yapışır: ilk ⌘V'den sonra panodan kalkar, ikinci ⌘V onu tekrarlamaz. Yeniden gerekirse son kopyalananlardan seç; dosyası da klasöründe durur. Aynı fotoğrafı birkaç yere yapıştıracaksan Araçlar'dan "Fotoğraf yapışınca panodan kalksın"ı kapat. Menüden (Düzen → Yapıştır) yapıştırınca ve başka uygulamalardan kopyaladığın görsellerde bu kural işlemez.

macOS, sağ alttaki küçük önizleme kaybolana kadar dosyayı kaydetmez. Hemen yapıştırabilmek için Araçlar'dan "Sağ alttaki önizlemeyi gösterme"yi işaretle.

## Güncelleme ve kaldırma

Güncellemek için kurulum komutunu yeniden çalıştır. Ayarların korunur. 1.3 veya daha eskisinden geliyorsan macOS izinleri bir kez daha sorabilir.

Kaldırmak için önce ayarlardan "Mac açılınca başlat"ı kapat, sonra:

```bash
pkill -f '/Panel.app/Contents/MacOS/Panel'; rm -rf /Applications/Panel.app; defaults delete local.panel.trackpad; rm -rf ~/Library/Application\ Support/local.panel.trackpad
```

## Pil

Panel sürekli açık kalabilir. Trackpad'e dokunmadığında neredeyse hiç çalışmaz, dokunurken de yaklaşık 1 miliwatt harcar (M4 MacBook Pro'da ölçüldü; bilgisayarın tamamı aynı anda 4-5 watt harcıyordu). "Uyanık kal" açıkken ekran kendiliğinden kapanmaz, bu da pili belirgin biçimde tüketir. "Ekran kapanabilsin" bunu azaltır.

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
