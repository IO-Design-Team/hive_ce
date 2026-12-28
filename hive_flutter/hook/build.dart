import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

const _zlibAssetName = 'src/zlib/zlib.dart';
const _aesAssetName = 'src/aes/aes.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;

    final targetOS = input.config.code.targetOS;

    void addSystemLibrary(String assetName, String library) {
      output.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: assetName,
          linkMode: DynamicLoadingSystem(Uri.file(library)),
        ),
      );
    }

    if ({OS.iOS, OS.macOS}.contains(targetOS)) {
      if (input.config.code.cCompiler != null) {
        await CBuilder.library(
          name: 'hive_ce_key_finalizer',
          assetName: 'src/aes/release_key.c',
          sources: ['src/aes/release_key.c'],
        ).run(input: input, output: output);
      }
      addSystemLibrary(_zlibAssetName, '/usr/lib/libz.1.dylib');
      addSystemLibrary(_aesAssetName, '/usr/lib/libSystem.B.dylib');
    } else if ({OS.android, OS.linux, OS.windows}.contains(targetOS)) {
      if (targetOS != OS.windows) {
        addSystemLibrary(
          _zlibAssetName,
          targetOS == OS.android ? 'libz.so' : 'libz.so.1',
        );
      }

      if (input.config.code.cCompiler == null) {
        final algorithms = targetOS == OS.windows
            ? 'CRC32 and AES-256-CBC'
            : 'AES-256-CBC';
        stderr.writeln(
          'Warning: hive_ce_flutter is using Dart $algorithms on $targetOS '
          'because no C compiler is configured. Configure the target C '
          'toolchain to enable native acceleration.',
        );
      } else {
        if (targetOS == OS.windows) {
          await CBuilder.library(
            name: 'hive_ce_zlib',
            assetName: _zlibAssetName,
            sources: ['src/zlib/crc32.c'],
            defines: {'ZLIB_DLL': null},
          ).run(input: input, output: output);
        }
        await CBuilder.library(
          name: 'hive_ce_aes',
          assetName: _aesAssetName,
          sources: ['src/aes/aes256_cbc.c'],
        ).run(input: input, output: output);
      }
    }
  });
}
