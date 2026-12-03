/*
 * Read-only CPU sensor approach adapted from macmade/IOHIDKit
 * revision 41906c3b9802ce896b8fc61030a9ce8e608f4667 and
 * macmade/Hot ThermalLog at 9405e2a9d7e5d07c50f5e17be81eaa290f2c442a.
 *
 * The MIT License (MIT)
 * Copyright (c) 2023, Jean-David Gadina - www.xs-labs.com
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the Software), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED AS IS, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */
#include "CPUTemperature.h"
#include <math.h>

#if defined(__arm64__)
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/sysctl.h>
#include <time.h>

// Use IOHID where CPU readings are available. The Mac mini M6 fallback below
// is limited to read-only AppleSMC temperature requests.
static CFTypeRef (*createClient)(CFAllocatorRef);
static void (*setMatching)(CFTypeRef, CFDictionaryRef);
static CFArrayRef (*copyServices)(CFTypeRef);
static CFTypeRef (*copyProperty)(CFTypeRef, CFStringRef);
static CFTypeRef (*copyEvent)(CFTypeRef, int64_t, int64_t, int64_t);
static double (*floatValue)(CFTypeRef, int64_t);
static CFTypeRef client;
static CFArrayRef sensors;
static double nextDiscovery;

static int resolveSymbols(void) {
    static int attempted;
    if (attempted) return createClient && setMatching && copyServices &&
        copyProperty && copyEvent && floatValue;
    attempted = 1;
    // The system framework remains loaded for the process lifetime.
    void *library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit",
                           RTLD_LAZY | RTLD_LOCAL);
    if (!library) return 0;
    createClient = (CFTypeRef (*)(CFAllocatorRef))dlsym(library, "IOHIDEventSystemClientCreate");
    setMatching = (void (*)(CFTypeRef, CFDictionaryRef))dlsym(library, "IOHIDEventSystemClientSetMatching");
    copyServices = (CFArrayRef (*)(CFTypeRef))dlsym(library, "IOHIDEventSystemClientCopyServices");
    copyProperty = (CFTypeRef (*)(CFTypeRef, CFStringRef))dlsym(library, "IOHIDServiceClientCopyProperty");
    copyEvent = (CFTypeRef (*)(CFTypeRef, int64_t, int64_t, int64_t))dlsym(library, "IOHIDServiceClientCopyEvent");
    floatValue = (double (*)(CFTypeRef, int64_t))dlsym(library, "IOHIDEventGetFloatValue");
    return createClient && setMatching && copyServices &&
        copyProperty && copyEvent && floatValue;
}

static void discover(void) {
    nextDiscovery = (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9 + 60;
    if (sensors) { CFRelease(sensors); sensors = NULL; }
    if (client) { CFRelease(client); client = NULL; }
    client = createClient(kCFAllocatorDefault);
    if (!client) return;
    int64_t page = 0xFF00, usage = 0x05;
    CFNumberRef pageNumber = CFNumberCreate(NULL, kCFNumberSInt64Type, &page);
    CFNumberRef usageNumber = CFNumberCreate(NULL, kCFNumberSInt64Type, &usage);
    if (!pageNumber || !usageNumber) {
        if (pageNumber) CFRelease(pageNumber);
        if (usageNumber) CFRelease(usageNumber);
        return;
    }
    const void *keys[] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") };
    const void *values[] = { pageNumber, usageNumber };
    CFDictionaryRef match = CFDictionaryCreate(NULL, keys, values, 2,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(pageNumber);
    CFRelease(usageNumber);
    if (!match) return;
    setMatching(client, match);
    CFRelease(match);
    CFArrayRef all = copyServices(client);
    if (!all) return;
    CFMutableArrayRef cpu = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    if (cpu) {
        for (CFIndex i = 0; i < CFArrayGetCount(all); ++i) {
            CFTypeRef service = CFArrayGetValueAtIndex(all, i);
            CFTypeRef name = copyProperty(service, CFSTR("Product"));
            if (name && CFGetTypeID(name) == CFStringGetTypeID() &&
                (CFStringHasPrefix((CFStringRef)name, CFSTR("pACC")) ||
                 CFStringHasPrefix((CFStringRef)name, CFSTR("eACC")))) {
                CFArrayAppendValue(cpu, service);
            }
            if (name) CFRelease(name);
        }
        sensors = cpu;
    }
    CFRelease(all);
}
static double readIOHIDTemperature(void) {
    if (!resolveSymbols()) return NAN;
    double now = (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9;
    if (!sensors && now >= nextDiscovery) discover();
    if (!sensors) return NAN;
    double hottest = NAN;
    for (CFIndex i = 0; i < CFArrayGetCount(sensors); ++i) {
        CFTypeRef event = copyEvent(CFArrayGetValueAtIndex(sensors, i), 0x0F, 0, 0);
        if (!event) continue;
        double value = floatValue(event, 0x0F << 16);
        CFRelease(event);
        if (isfinite(value) && value > 0 && value < 120 &&
            (isnan(hottest) || value > hottest)) hottest = value;
    }
    // Retry failed discovery no more than once per minute.
    if (isnan(hottest)) { CFRelease(sensors); sensors = NULL; }
    return hottest;
}

// AppleSMC user-client request layout. Only temperature key info and data
// fields are used here.
typedef struct {
    uint32_t key;
    uint8_t reserved[24];
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t attributesAndPadding[4];
    uint8_t result;
    uint8_t status;
    uint8_t command;
    uint8_t reservedAfterCommand[5];
    uint8_t bytes[32];
} SMCRequest;

_Static_assert(sizeof(SMCRequest) == 80 && offsetof(SMCRequest, command) == 42 &&
               offsetof(SMCRequest, bytes) == 48, "Unexpected AppleSMC request layout");

enum { smcMethod = 2, smcReadBytes = 5, smcReadKeyInfo = 9 };

static uint32_t fourCC(const char *key) {
    return (uint32_t)(uint8_t)key[0] << 24 | (uint32_t)(uint8_t)key[1] << 16 |
           (uint32_t)(uint8_t)key[2] << 8 | (uint8_t)key[3];
}

static int readSMC(io_connect_t connection, const SMCRequest *request, SMCRequest *response) {
    // Do not let a previous reply satisfy validation for a subsequent request.
    memset(response, 0, sizeof(*response));
    size_t size = sizeof(*response);
    return IOConnectCallStructMethod(connection, smcMethod, request, sizeof(*request), response, &size) ==
        kIOReturnSuccess && size == sizeof(*response) && response->result == 0;
}

static double readMacMiniM6Temperature(void) {
    static int supported = -1;
    if (supported == -1) {
        char model[32] = {0};
        size_t size = sizeof(model);
        supported = sysctlbyname("hw.model", model, &size, NULL, 0) == 0 &&
                    size == sizeof("Mac18,5") && memcmp(model, "Mac18,5", size) == 0;
    }
    if (!supported) return NAN;

    // Community load tests identify these as super/performance probes and
    // efficiency-cluster probes; this is not an Apple sensor specification.
    // https://github.com/exelban/stats/issues/3668#issuecomment-6039026219
    // https://github.com/exelban/stats/issues/3668#issuecomment-6881008829
    static const char keys[][5] = {
        "Tp07", "Tp09", "Tp0g", "Tp0j", "Tp0E", "Tp0I", "Tp0G", "Tp0L",
        "Tp0d", "Tp05", "Tp0m", "Tp0b", "Te07", "Te08", "Te09"
    };
    // The temperature worker is serial. Cache only the validated flt/4-byte
    // metadata (one bit per fixed key), never temperature data or connections.
    enum { keyCount = sizeof(keys) / sizeof(keys[0]) };
    _Static_assert(keyCount <= 32, "SMC metadata mask capacity exceeded");
    static uint32_t validatedKeys;
    static double nextProbe;
    double now = (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9;
    int probe = now >= nextProbe;
    if (probe) nextProbe = now + 60;
    if (!validatedKeys && !probe) return NAN;

    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) {
        validatedKeys = 0;
        nextProbe = now + 60;
        return NAN;
    }
    io_connect_t connection = IO_OBJECT_NULL;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (result != kIOReturnSuccess) {
        validatedKeys = 0;
        nextProbe = now + 60;
        return NAN;
    }

    double hottest = NAN;
    for (size_t i = 0; i < keyCount; ++i) {
        uint32_t bit = UINT32_C(1) << i;
        SMCRequest request = {.key = fourCC(keys[i])};
        SMCRequest response;
        if (!(validatedKeys & bit)) {
            if (!probe) continue;
            request.command = smcReadKeyInfo;
            if (!readSMC(connection, &request, &response) ||
                response.dataSize != sizeof(float) || response.dataType != fourCC("flt ")) continue;
            validatedKeys |= bit;
        }
        request.dataSize = sizeof(float);
        request.command = smcReadBytes;
        if (!readSMC(connection, &request, &response)) {
            // Retry invalidated metadata on the next bounded discovery cycle.
            validatedKeys &= ~bit;
            continue;
        }
        float value;
        memcpy(&value, response.bytes, sizeof(value)); // Apple silicon float payload is little-endian.
        if (isfinite(value) && value > 0 && value < 120 &&
            (isnan(hottest) || value > hottest)) hottest = value;
    }
    IOServiceClose(connection);
    return hottest;
}
#endif

double winmacnav_cpu_temperature(void) {
#if defined(__arm64__)
    double temperature = readIOHIDTemperature();
    return isfinite(temperature) ? temperature : readMacMiniM6Temperature();
#else
    return NAN;
#endif
}
