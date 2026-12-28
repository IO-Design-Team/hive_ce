import 'dart:isolate';

import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/crypto/crc32.dart';
import 'package:hive_ce/src/crypto/hive_aes_cipher.dart';
import 'package:hive_ce/src/io/file_io.dart';
import 'package:hive_ce/src/isolate/handler/isolated_box_handler.dart';
import 'package:hive_ce/src/isolate/handler/isolated_hive_handler.dart';
import 'package:isolate_channel/isolate_channel.dart';

/// Creates an entry point that carries native crypto accelerators into the
/// Hive isolate
IsolateEntryPoint createIsolateEntryPoint() {
  final nativeCompute = Crc32.nativeCompute;
  final nativeCrypt = AesCbcPkcs7.nativeCrypt;
  final nativeRandom = HiveAesCipher.nativeFillRandomBytes;
  return (send) {
    Crc32.nativeCompute = nativeCompute;
    AesCbcPkcs7.nativeCrypt = nativeCrypt;
    HiveAesCipher.nativeFillRandomBytes = nativeRandom;
    isolateEntryPoint(send);
  };
}

/// The entry point for the Hive isolate
void isolateEntryPoint(SendPort? send) {
  fileIo = FileIo.sync;
  final connection = setupIsolate(send);

  final hiveChannel = IsolateMethodChannel('hive', connection);
  final boxChannel = IsolateMethodChannel('box', connection);

  final boxHandlers = <String, IsolatedBoxHandler>{};

  hiveChannel.setMethodCallHandler(
    (call) => handleHiveMethodCall(call, connection, boxHandlers),
  );
  boxChannel.setMethodCallHandler((call) {
    final name = call.arguments['name'];
    final handler = switch (call.method) {
      'close' || 'deleteFromDisk' => boxHandlers.remove(name),
      _ => boxHandlers[name],
    };
    if (handler == null) {
      return IsolateException(
        code: 'no_box_handler',
        message: 'No box handler found for box: $name',
        details: 'Box may have been closed',
      );
    }
    return handler(call);
  });
}
