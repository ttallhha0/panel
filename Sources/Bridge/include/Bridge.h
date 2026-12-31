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

/// Uygulama arka plandayken de imleci yerinde tutabilmek için.
void PBAllowBackgroundCursorControl(void);
