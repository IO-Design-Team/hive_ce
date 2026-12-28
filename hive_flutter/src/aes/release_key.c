// NativeFinalizer requires a void callback. Both platform APIs return a status.
#ifdef _WIN32
#include <windows.h>
#include <bcrypt.h>

__declspec(dllexport) void hive_release_key(void* key) {
  BCryptDestroyKey(key);
}
#else
#include <CommonCrypto/CommonCryptor.h>

__attribute__((visibility("default"))) void hive_release_key(void* key) {
  CCCryptorRelease(key);
}
#endif
