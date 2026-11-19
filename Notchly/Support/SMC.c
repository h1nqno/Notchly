// SMC(시스템 관리 컨트롤러) 키를 읽기 전용으로 조회한다. 쓰기 기능은 없다.
#include "SMC.h"

#include <IOKit/IOKitLib.h>
#include <math.h>
#include <string.h>

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    UInt16 release;
} SMCVersion;

typedef struct {
    UInt16 version;
    UInt16 length;
    UInt32 cpuPLimit;
    UInt32 gpuPLimit;
    UInt32 memPLimit;
} SMCPLimitData;

typedef struct {
    UInt32 dataSize;
    UInt32 dataType;
    char dataAttributes;
} SMCKeyInfo;

typedef struct {
    UInt32 key;
    SMCVersion vers;
    SMCPLimitData pLimitData;
    SMCKeyInfo keyInfo;
    char result;
    char status;
    char data8;
    UInt32 data32;
    unsigned char bytes[32];
} SMCKeyData;

enum {
    kSMCUserClientIndex = 2,
    kSMCReadKey = 5,
    kSMCGetKeyInfo = 9,
};

static io_connect_t connection = 0;

static int smc_open(void) {
    if (connection) return 1;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (result != KERN_SUCCESS) {
        connection = 0;
        return 0;
    }
    return 1;
}

static int smc_call(SMCKeyData *input, SMCKeyData *output) {
    size_t outputSize = sizeof(SMCKeyData);
    kern_return_t result = IOConnectCallStructMethod(connection, kSMCUserClientIndex,
                                                     input, sizeof(SMCKeyData), output, &outputSize);
    return result == KERN_SUCCESS && output->result == 0;
}

static UInt32 fourcc(const char *s) {
    return ((UInt32)s[0] << 24) | ((UInt32)s[1] << 16) | ((UInt32)s[2] << 8) | (UInt32)s[3];
}

double notchly_smc_read_double(const char *key) {
    if (!key || strlen(key) != 4 || !smc_open()) return NAN;

    SMCKeyData input;
    SMCKeyData output;
    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = fourcc(key);
    input.data8 = kSMCGetKeyInfo;
    if (!smc_call(&input, &output)) return NAN;

    UInt32 size = output.keyInfo.dataSize;
    UInt32 type = output.keyInfo.dataType;

    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = fourcc(key);
    input.keyInfo.dataSize = size;
    input.data8 = kSMCReadKey;
    if (!smc_call(&input, &output)) return NAN;

    if (type == fourcc("flt ") && size == 4) {
        float value;
        memcpy(&value, output.bytes, sizeof(value));
        return value;
    }
    if (type == fourcc("ui32") && size == 4) {
        return (double)(((UInt32)output.bytes[0] << 24) | ((UInt32)output.bytes[1] << 16) |
                        ((UInt32)output.bytes[2] << 8) | (UInt32)output.bytes[3]);
    }
    if (type == fourcc("ui16") && size == 2) {
        return (double)(((UInt16)output.bytes[0] << 8) | (UInt16)output.bytes[1]);
    }
    return NAN;
}
