#pragma once
#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

// macOS'in belgelenmemiş çerçevelerine açılan kapı. Her fonksiyon, aranan
// sembol sistemde yoksa çökmek yerine false döner.

typedef struct {
    int32_t identifier;
    float x, y;          // 0...1, orijin sol ÜST
    float major, minor;  // yaklaşık milimetre
    float angle;         // radyan
} PBTouch;

typedef void (*PBFrameCallback)(int32_t device, const PBTouch *touches, int32_t count);
typedef void (*PBVoidCallback)(void);

/// Bağlı trackpad'leri dinlemeye başlar, bulunan cihaz sayısını döner.
int32_t PBTrackpadStart(PBFrameCallback callback);
void PBTrackpadStop(void);
/// Trackpad takılıp çıkarıldığında haber verir (ana iş parçacığında).
void PBTrackpadWatch(PBVoidCallback callback);

bool PBBrightnessGet(CGDirectDisplayID display, float *value);
bool PBBrightnessSet(CGDirectDisplayID display, float value);

bool PBKeyboardLightGet(float *value);
bool PBKeyboardLightSet(float value);

bool PBDarkModeGet(void);
bool PBDarkModeSet(bool on);
bool PBNightShiftGet(bool *on);
bool PBNightShiftSet(bool on);
bool PBTrueToneGet(bool *on);
bool PBTrueToneSet(bool on);
bool PBLockScreen(void);

/// Çalan medyanın süresi ve o anki konumu (saniye). macOS 15.4'ten beri normal
/// uygulamalara boş döner; o zaman false. Yanıtı beklediği için ana iş parçacığında çağırma.
bool PBNowPlayingGet(double *duration, double *position);
/// Çalan medyayı verilen saniyeye sarar. Bu yol yeni sürümlerde de açık.
bool PBNowPlayingSeek(double seconds);
/// 2: oynat/duraklat, 4: sonraki, 5: önceki.
bool PBNowPlayingCommand(int32_t command);

/// Uygulama arka plandayken de imleci yerinde tutabilmek için.
void PBAllowBackgroundCursorControl(void);
