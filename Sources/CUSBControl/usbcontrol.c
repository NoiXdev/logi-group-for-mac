#include "usbcontrol.h"
#include <stdlib.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>

struct usbctl_device {
    IOUSBDeviceInterface **intf;
};

static int number(io_service_t svc, CFStringRef key, int *out) {
    CFTypeRef ref = IORegistryEntryCreateCFProperty(svc, key, kCFAllocatorDefault, 0);
    if (!ref) return 0;
    int ok = CFGetTypeID(ref) == CFNumberGetTypeID() && CFNumberGetValue((CFNumberRef)ref, kCFNumberIntType, out);
    CFRelease(ref);
    return ok;
}

int usbctl_open(uint16_t vendor, uint16_t product, usbctl_device **out) {
    *out = NULL;
    io_iterator_t it = 0;
    kern_return_t kr = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOUSBDeviceClassName), &it);
    if (kr != KERN_SUCCESS) return kr;

    io_service_t svc;
    int result = kIOReturnNotFound;
    while ((svc = IOIteratorNext(it))) {
        int vid = -1, pid = -1;
        number(svc, CFSTR(kUSBVendorID), &vid);
        number(svc, CFSTR(kUSBProductID), &pid);
        if (vid != vendor || pid != product) { IOObjectRelease(svc); continue; }

        IOCFPlugInInterface **plug = NULL;
        SInt32 score = 0;
        kr = IOCreatePlugInInterfaceForService(svc, kIOUSBDeviceUserClientTypeID, kIOCFPlugInInterfaceID, &plug, &score);
        IOObjectRelease(svc);
        if (kr != KERN_SUCCESS || !plug) { result = kr ? kr : kIOReturnError; continue; }

        IOUSBDeviceInterface **intf = NULL;
        HRESULT hr = (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID), (LPVOID *)&intf);
        (*plug)->Release(plug);
        if (hr || !intf) { result = kIOReturnError; continue; }

        usbctl_device *dev = calloc(1, sizeof *dev);
        dev->intf = intf;
        *out = dev;
        result = 0;
        break;
    }
    IOObjectRelease(it);
    return result;
}

int usbctl_request(usbctl_device *dev, uint8_t requestType, uint8_t request,
                   uint16_t value, uint16_t index, void *data, uint16_t length,
                   uint32_t timeoutMs, uint32_t *done) {
    if (!dev || !dev->intf) return kIOReturnNotOpen;
    IOUSBDevRequestTO req = {
        .bmRequestType = requestType, .bRequest = request,
        .wValue = value, .wIndex = index, .wLength = length, .pData = data,
        .noDataTimeout = timeoutMs, .completionTimeout = timeoutMs,
    };
    IOReturn r = (*dev->intf)->DeviceRequestTO(dev->intf, &req);
    if (done) *done = req.wLenDone;
    return r;
}

void usbctl_close(usbctl_device *dev) {
    if (!dev) return;
    if (dev->intf) (*dev->intf)->Release(dev->intf);
    free(dev);
}
