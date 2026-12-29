// Did the restore finish? restored_external runs /sbin/reboot after restored exits whether or not it succeeded.
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef mach_port_t io_object_t;
extern const mach_port_t kIOMasterPortDefault;
io_object_t IORegistryEntryFromPath(mach_port_t, const char *);
CFTypeRef IORegistryEntryCreateCFProperty(io_object_t, CFStringRef, CFAllocatorRef, uint32_t);
kern_return_t IOObjectRelease(io_object_t);

static int nvram_get(io_object_t options, CFStringRef key, char *buf, size_t size) {
    CFTypeRef value = IORegistryEntryCreateCFProperty(options, key, NULL, 0);
    buf[0] = 0;
    if (!value)
        return 0;
    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        CFStringGetCString(value, buf, size, kCFStringEncodingUTF8);
    } else if (CFGetTypeID(value) == CFDataGetTypeID()) {
        size_t len = CFDataGetLength(value);
        if (len > size - 1)
            len = size - 1;
        memcpy(buf, CFDataGetBytePtr(value), len);
        buf[len] = 0;
    } else if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
        snprintf(buf, size, "%s", CFBooleanGetValue(value) ? "true" : "false");
    } else if (CFGetTypeID(value) == CFNumberGetTypeID()) {
        int n = 0;
        CFNumberGetValue(value, kCFNumberIntType, &n);
        snprintf(buf, size, "%d", n);
    }
    CFRelease(value);
    return 1;
}

// restored sets auto-boot=true only when it finishes and leaves its exit status in nvram
static int restore_succeeded(void) {
    char autoboot[32], status[32];
    io_object_t options = IORegistryEntryFromPath(kIOMasterPortDefault, "IODeviceTree:/options");
    if (!options) {
        printf("  no IODeviceTree:/options, assuming the restore finished\n");
        return 1;
    }
    int has_autoboot = nvram_get(options, CFSTR("auto-boot"), autoboot, sizeof(autoboot));
    int has_status = nvram_get(options, CFSTR("restored-exit-status"), status, sizeof(status));
    IOObjectRelease(options);
    printf("  auto-boot=%s restored-exit-status=%s\n", has_autoboot ? autoboot : "(unset)",
           has_status ? status : "(unset)");
    if (has_status && status[0] && strtol(status, NULL, 0) != 0)
        return 0;
    if (has_autoboot && strcmp(autoboot, "true"))
        return 0;
    return 1;
}
