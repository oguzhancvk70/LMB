#ifndef LMB_SMC_H
#define LMB_SMC_H
#include <IOKit/IOKitLib.h>
#include <stdint.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } SMCVers;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } SMCPLimit;
typedef struct { uint32_t dataSize; uint32_t dataType; uint8_t dataAttributes; } SMCKeyInfo;
typedef struct {
    uint32_t key; SMCVers vers; SMCPLimit pLimitData; SMCKeyInfo keyInfo;
    uint8_t result; uint8_t status; uint8_t data8; uint32_t data32; uint8_t bytes[32];
} SMCParam;

enum { SMC_CMD_READ_BYTES = 5, SMC_CMD_WRITE_BYTES = 6,
       SMC_CMD_READ_INDEX = 8, SMC_CMD_READ_KEYINFO = 9, SMC_SELECTOR = 2 };

kern_return_t smc_open(io_connect_t *conn);
void          smc_close(io_connect_t conn);
kern_return_t smc_key_info(io_connect_t c, const char key[4], SMCKeyInfo *out);
kern_return_t smc_read(io_connect_t c, const char key[4], uint8_t *buf, uint32_t *size, uint32_t *type);
kern_return_t smc_write(io_connect_t c, const char key[4], const uint8_t *buf, uint32_t size);
kern_return_t smc_write_raw(io_connect_t c, const char key[4], const uint8_t *buf, uint32_t size);
kern_return_t smc_key_count(io_connect_t c, uint32_t *count);
kern_return_t smc_key_at(io_connect_t c, uint32_t index, char out[5]);
uint8_t       smc_last_result(void);

#endif
