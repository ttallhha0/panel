#import "Bridge.h"
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <dlfcn.h>
#import <stdatomic.h>

static void *framework(NSString *name) {
    NSString *path = [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", name, name];
    return dlopen(path.UTF8String, RTLD_LAZY);
}

// Sembolü ilk kullanımda bir kez bulur.
#define SYMBOL(fw, name, type)                                   \
    static __typeof__(type) name;                                \
    {                                                            \
        static dispatch_once_t once;                             \
        dispatch_once(&once, ^{                                  \
            void *handle = framework(fw);                        \
            if (handle) name = (__typeof__(type))dlsym(handle, #name); \
        });                                                      \
    }

#pragma mark - Trackpad

typedef void *MTDeviceRef;

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;
typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;
    int32_t fingerID;
    int32_t handID;
    MTVector normalized;
    float total;
    float pressure;
    float angle, majorAxis, minorAxis;
    MTVector absolute;
    int32_t reserved1, reserved2;
    float density;
} MTTouch;

_Static_assert(sizeof(MTTouch) == 96, "MultitouchSupport dokunuş kaydı 96 bayt olmalı");

typedef int (*MTFrameCallback)(MTDeviceRef, MTTouch *, int32_t, double, int32_t);

enum { kMaxDevices = 4, kMaxTouches = 16 };
static MTDeviceRef gDevices[kMaxDevices];
static int32_t gDeviceCount = 0;
static _Atomic(PBFrameCallback) gCallback = NULL;

static int onFrame(MTDeviceRef device, MTTouch *touches, int32_t count, double timestamp, int32_t frame) {
    PBFrameCallback callback = atomic_load(&gCallback);
    if (!callback) return 0;

    int32_t index = 0;
    while (index < gDeviceCount && gDevices[index] != device) index++;
    if (index == gDeviceCount) return 0;

    PBTouch out[kMaxTouches];
    int32_t n = 0;
    for (int32_t i = 0; i < count && n < kMaxTouches; i++) {
        // 3: yüzeye değdi, 4: dokunuyor. Diğerleri havada gezinme veya kalkış.
        if (touches[i].state != 3 && touches[i].state != 4) continue;
        out[n++] = (PBTouch){
            .identifier = touches[i].identifier,
            .x = touches[i].normalized.position.x,
            .y = 1.0f - touches[i].normalized.position.y,
            .major = touches[i].majorAxis,
            .minor = touches[i].minorAxis,
            .angle = touches[i].angle,
        };
    }
    callback(index, out, n);
    return 0;
}

int32_t PBTrackpadStart(PBFrameCallback callback) {
    SYMBOL(@"MultitouchSupport", MTDeviceCreateList, CFArrayRef (*)(void));
    SYMBOL(@"MultitouchSupport", MTDeviceStart, int (*)(MTDeviceRef, int));
    SYMBOL(@"MultitouchSupport", MTRegisterContactFrameCallback, void (*)(MTDeviceRef, MTFrameCallback));
    SYMBOL(@"MultitouchSupport", MTDeviceGetSensorSurfaceDimensions, int (*)(MTDeviceRef, int *, int *));
    if (!MTDeviceCreateList || !MTDeviceStart || !MTRegisterContactFrameCallback) return 0;

    PBTrackpadStop();

    // Liste bilerek bırakılmıyor: durdurulan cihazın iş parçacığı kısa süre daha
    // cihaza dokunabiliyor ve erken bırakmak çökmeye yol açıyor.
    CFArrayRef list = MTDeviceCreateList();
    if (!list) return 0;

    int32_t found = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(list) && found < kMaxDevices; i++) {
        MTDeviceRef device = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        int width = 0, height = 0;
        if (MTDeviceGetSensorSurfaceDimensions) MTDeviceGetSensorSurfaceDimensions(device, &width, &height);
        if (width <= height) continue; // Magic Mouse dikey bir yüzey, onu atla.

        gDevices[found] = device;
        found++;
    }
    gDeviceCount = found;
    atomic_store(&gCallback, callback);
    for (int32_t i = 0; i < found; i++) {
        MTRegisterContactFrameCallback(gDevices[i], onFrame);
        MTDeviceStart(gDevices[i], 0);
    }
    return found;
}

void PBTrackpadStop(void) {
    SYMBOL(@"MultitouchSupport", MTDeviceStop, int (*)(MTDeviceRef));
    SYMBOL(@"MultitouchSupport", MTUnregisterContactFrameCallback, void (*)(MTDeviceRef, MTFrameCallback));
    atomic_store(&gCallback, NULL);
    for (int32_t i = 0; i < gDeviceCount; i++) {
        if (MTUnregisterContactFrameCallback) MTUnregisterContactFrameCallback(gDevices[i], onFrame);
        if (MTDeviceStop) MTDeviceStop(gDevices[i]);
    }
    gDeviceCount = 0;
}

static PBVoidCallback gWatchCallback = NULL;

static void onDevicesChanged(void *context, io_iterator_t iterator) {
    io_object_t object;
    while ((object = IOIteratorNext(iterator))) IOObjectRelease(object);
    if (gWatchCallback) gWatchCallback();
}

void PBTrackpadWatch(PBVoidCallback callback) {
    static IONotificationPortRef port = NULL;
    if (port) return;
    port = IONotificationPortCreate(kIOMainPortDefault);
    IONotificationPortSetDispatchQueue(port, dispatch_get_main_queue());
    const char *kinds[] = {kIOMatchedNotification, kIOTerminatedNotification};
    for (int i = 0; i < 2; i++) {
        io_iterator_t iterator = 0;
        if (IOServiceAddMatchingNotification(port, kinds[i], IOServiceMatching("AppleMultitouchDevice"),
                                             onDevicesChanged, NULL, &iterator) == KERN_SUCCESS) {
            onDevicesChanged(NULL, iterator); // İlk liste okunmadan bildirim gelmez.
        }
    }
    gWatchCallback = callback;
}

#pragma mark - Ekran parlaklığı

bool PBBrightnessGet(CGDirectDisplayID display, float *value) {
    SYMBOL(@"DisplayServices", DisplayServicesGetBrightness, int (*)(CGDirectDisplayID, float *));
    return DisplayServicesGetBrightness && DisplayServicesGetBrightness(display, value) == 0;
}

bool PBBrightnessSet(CGDirectDisplayID display, float value) {
    SYMBOL(@"DisplayServices", DisplayServicesSetBrightness, int (*)(CGDirectDisplayID, float));
    return DisplayServicesSetBrightness && DisplayServicesSetBrightness(display, value) == 0;
}

#pragma mark - İmleç

void PBAllowBackgroundCursorControl(void) {
    SYMBOL(@"SkyLight", SLSMainConnectionID, int (*)(void));
    SYMBOL(@"SkyLight", SLSSetConnectionProperty, int (*)(int, int, CFStringRef, CFTypeRef));
    if (!SLSMainConnectionID || !SLSSetConnectionProperty) return;
    int connection = SLSMainConnectionID();
    SLSSetConnectionProperty(connection, connection, CFSTR("SetsCursorInBackground"), kCFBooleanTrue);
}
