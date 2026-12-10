#pragma once
#include <stdint.h>

/// Opaque handle to a USB device's IOUSBDeviceInterface.
typedef struct usbctl_device usbctl_device;

/// Finds the first device with the given vendor/product id. The device is NOT opened
/// (no USBDeviceOpen), so kernel/driver clients such as the UVC video driver keep it;
/// control requests on endpoint 0 still work. Returns 0 on success, an IOReturn otherwise.
int usbctl_open(uint16_t vendor, uint16_t product, usbctl_device **out);

/// Sends a control request on endpoint 0. `done` receives the transferred byte count.
int usbctl_request(usbctl_device *dev, uint8_t requestType, uint8_t request,
                   uint16_t value, uint16_t index, void *data, uint16_t length,
                   uint32_t timeoutMs, uint32_t *done);

void usbctl_close(usbctl_device *dev);
