#ifndef NOTCHLY_SMC_H
#define NOTCHLY_SMC_H

/// 4글자 SMC 키 값을 읽는다(flt, ui32, ui16). 읽을 수 없으면 NAN.
double notchly_smc_read_double(const char *key);

#endif
