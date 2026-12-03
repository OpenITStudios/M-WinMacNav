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
#include <dlfcn.h>
#include <stdint.h>
#include <time.h>

// This isolated adapter is the only approved undocumented API exception.
// Resolve optional symbols at runtime; never open AppleSMC, write hardware
// state, request extra privileges, or subscribe to input events.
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
#endif

double winmacnav_cpu_temperature(void) {
#if defined(__arm64__)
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
#else
    return NAN;
#endif
}
