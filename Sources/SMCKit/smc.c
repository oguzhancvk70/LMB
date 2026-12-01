#include "smc.h"
#include <string.h>

_Static_assert(sizeof(SMCParam) == 80, "SMCParam must be 80 bytes");

static _Thread_local uint8_t last_result = 0;
uint8_t smc_last_result(void) { return last_result; }

static uint32_t fourcc(const char k[4]) {
    return ((uint32_t)(uint8_t)k[0] << 24) | ((uint32_t)(uint8_t)k[1] << 16) |
           ((uint32_t)(uint8_t)k[2] << 8) | (uint32_t)(uint8_t)k[3];
}

static kern_return_t call(io_connect_t c, SMCParam *in, SMCParam *out) {
    size_t outSize = sizeof(SMCParam);
    kern_return_t kr = IOConnectCallStructMethod(c, SMC_SELECTOR, in, sizeof(SMCParam), out, &outSize);
    last_result = out->result;
    if (kr != KERN_SUCCESS) return kr;
    return out->result == 0 ? KERN_SUCCESS : kIOReturnError;
}

kern_return_t smc_open(io_connect_t *conn) {
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return kIOReturnNotFound;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, conn);
    IOObjectRelease(svc);
    return kr;
}

void smc_close(io_connect_t conn) { IOServiceClose(conn); }

kern_return_t smc_key_info(io_connect_t c, const char key[4], SMCKeyInfo *outInfo) {
    SMCParam in = {0}, out = {0};
    in.key = fourcc(key);
    in.data8 = SMC_CMD_READ_KEYINFO;
    kern_return_t kr = call(c, &in, &out);
    if (kr == KERN_SUCCESS) *outInfo = out.keyInfo;
    return kr;
}

kern_return_t smc_read(io_connect_t c, const char key[4], uint8_t *buf, uint32_t *size, uint32_t *type) {
    SMCKeyInfo info;
    kern_return_t kr = smc_key_info(c, key, &info);
    if (kr != KERN_SUCCESS) return kr;
    if (info.dataSize == 0 || info.dataSize > 32) { *size = info.dataSize; *type = info.dataType; return kIOReturnNoResources; }
    SMCParam in = {0}, out = {0};
    in.key = fourcc(key);
    in.keyInfo.dataSize = info.dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    kr = call(c, &in, &out);
    if (kr != KERN_SUCCESS) return kr;
    memcpy(buf, out.bytes, info.dataSize);
    *size = info.dataSize;
    *type = info.dataType;
    return KERN_SUCCESS;
}

kern_return_t smc_write(io_connect_t c, const char key[4], const uint8_t *buf, uint32_t size) {
    SMCKeyInfo info;
    kern_return_t kr = smc_key_info(c, key, &info);
    if (kr != KERN_SUCCESS) return kr;
    if (info.dataSize == 0 || info.dataSize != size) return kIOReturnBadArgument;
    SMCParam in = {0}, out = {0};
    in.key = fourcc(key);
    in.keyInfo.dataSize = size;
    in.data8 = SMC_CMD_WRITE_BYTES;
    memcpy(in.bytes, buf, size);
    kr = call(c, &in, &out);
    if (kr != KERN_SUCCESS) return kr;
    uint8_t back[32]; uint32_t bs, bt;
    kr = smc_read(c, key, back, &bs, &bt);
    if (kr != KERN_SUCCESS) return kr;
    return memcmp(back, buf, size) == 0 ? KERN_SUCCESS : kIOReturnNotWritable;
}

kern_return_t smc_write_raw(io_connect_t c, const char key[4], const uint8_t *buf, uint32_t size) {
    SMCKeyInfo info;
    kern_return_t kr = smc_key_info(c, key, &info);
    if (kr != KERN_SUCCESS) return kr;
    if (info.dataSize == 0 || info.dataSize != size) return kIOReturnBadArgument;
    SMCParam in = {0}, out = {0};
    in.key = fourcc(key);
    in.keyInfo.dataSize = size;
    in.data8 = SMC_CMD_WRITE_BYTES;
    memcpy(in.bytes, buf, size);
    return call(c, &in, &out);
}

kern_return_t smc_key_count(io_connect_t c, uint32_t *count) {
    uint8_t b[32]; uint32_t s, t;
    kern_return_t kr = smc_read(c, "#KEY", b, &s, &t);
    if (kr != KERN_SUCCESS) return kr;
    *count = ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3];
    return KERN_SUCCESS;
}

kern_return_t smc_key_at(io_connect_t c, uint32_t index, char out[5]) {
    SMCParam in = {0}, o = {0};
    in.data8 = SMC_CMD_READ_INDEX;
    in.data32 = index;
    kern_return_t kr = call(c, &in, &o);
    if (kr != KERN_SUCCESS) return kr;
    out[0] = (char)(o.key >> 24); out[1] = (char)(o.key >> 16);
    out[2] = (char)(o.key >> 8);  out[3] = (char)o.key; out[4] = 0;
    return KERN_SUCCESS;
}
