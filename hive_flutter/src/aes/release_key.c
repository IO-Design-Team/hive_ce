// NativeFinalizer requires a void callback. CCCryptorRelease returns a status.
#include <CommonCrypto/CommonCryptor.h>

__attribute__((visibility("default"))) void hive_release_key(void* key) {
  CCCryptorRelease(key);
}
