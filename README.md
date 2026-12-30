# SesliYaz

macOS'ta herhangi bir yazı alanına sesle yazmanızı sağlayan menü çubuğu uygulaması. Bir alana tıklayın, konuşun; söyledikleriniz imlecin olduğu yere yazılır.

- **Cihaz üzerinde çalışır.** Ses, Apple'ın yerleşik konuşma tanıma motoruyla Mac'inizde çözülür ve dışarı gönderilmez.
- **Hızlıdır.** Yarım saniye durakladığınızda ya da dikteyi durdurduğunuzda metin alana geçer.
- **Türkçe ve İngilizce** destekler.

## Gereksinimler

- macOS 26 veya üstü
- Hazır sürüm için Apple Silicon (M serisi) Mac
- Kaynaktan derlemek için Swift 6.2 veya üstünü içeren Xcode

## Kurulum

### Hazır sürüm

1. [SesliYaz.dmg](https://github.com/muhammedfaruk/sesliyaz/releases/latest/download/SesliYaz.dmg) dosyasını indirip açın.
2. SesliYaz'ı Applications (Uygulamalar) klasörüne sürükleyin ve oradan açın.
3. Uygulama Apple tarafından onaylanmadığı (notarize edilmediği) için macOS ilk açılışı engeller. Sistem Ayarları → Gizlilik ve Güvenlik bölümünün altındaki **Yine de Aç** düğmesine basın.

Yeni sürüme geçtiğinizde Erişilebilirlik ve Mikrofon izinlerini yeniden vermeniz gerekebilir.

### Kaynaktan derleme

```sh
git clone https://github.com/muhammedfaruk/sesliyaz.git
cd sesliyaz
./build.sh
mv build/SesliYaz.app /Applications/
open /Applications/SesliYaz.app
```

Güncellerken önce uygulamadan çıkın ve Uygulamalar klasöründeki eski kopyayı silin.

`build.sh`, varsa ilk "Apple Development" sertifikanızla imzalar. Başka bir sertifika için `SIGN_IDENTITY` değişkenini kullanın. Sertifika yoksa uygulama geçici (ad hoc) imzalanır; bu durumda her derlemeden sonra izinleri yeniden vermeniz gerekebilir.

### İzinler

| İzin | Neden gerekli | Ne zaman istenir |
|---|---|---|
| Erişilebilirlik | Kısayol tuşunu algılamak ve metni alana yapıştırmak | İlk açılışta |
| Mikrofon | Konuşmanızı dinlemek | İlk diktede |

İzinleri Sistem Ayarları → Gizlilik ve Güvenlik bölümünden yönetebilirsiniz. Seçtiğiniz dilin modeli Mac'inizde yoksa ilk diktede indirilir.

## Kullanım

Bir yazı alanına tıkladıktan sonra:

| Eylem | Sonuç |
|---|---|
| Sağ ⌘'ye dokunun | Dikte başlar, tekrar dokununca durur |
| Sağ ⌘'yi basılı tutun | Basılı tuttuğunuz sürece dinler |
| Alanın yanında beliren mikrofon düğmesine basın | Dikte başlar |

Menü çubuğundaki mikrofon simgesinden dili ve kısayolu (sağ ⌘ veya sağ ⌥) değiştirebilir, mikrofon düğmesini kapatabilir ve uygulamanın oturum açılınca başlamasını sağlayabilirsiniz.

## Bilinen sınırlamalar

- Noktalama işaretleri Türkçede gelmeyebilir.
- Mikrofon düğmesi bazı uygulamalarda, özellikle Chrome ve Electron tabanlı olanlarda görünmeyebilir. Kısayol tuşu düğmeden bağımsızdır.
- Parola alanlarında dikte kapalıdır.
- Dikte sırasında başka uygulamaya geçerseniz kayıt durur, yazılmamış metin panoya kopyalanır.
- Metin yapıştırılarak eklenir. Panonuzun önceki içeriği hemen ardından geri yüklenir.

## Geliştirme

| Dosya | Görevi |
|---|---|
| `Transcriber.swift` | Konuşma tanıma ve duraklama algılama |
| `Dictation.swift` | Mikrofondan yazı alanına dikte akışı |
| `TextInserter.swift` | Metni yapıştırma ve panoyu geri yükleme |
| `FocusedField.swift` | Odaktaki yazı alanını bulma |
| `Hotkey.swift` | Kısayol tuşu |
| `Panels.swift` | Taslak metin penceresi ve mikrofon düğmesi |
| `AppDelegate.swift` | Menü ve ayarlar |

Konuşma tanımayı mikrofon olmadan, bir ses dosyasıyla deneyebilirsiniz:

```sh
.build/release/SesliYaz --transcribe kayit.aiff tr-TR
```

`./dmg.sh` dağıtım için `build/SesliYaz.dmg` dosyasını üretir.

## Lisans

[MIT](LICENSE)
