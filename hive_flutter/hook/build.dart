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
    await _buildZlib(input, output, targetOS);
    await _buildAes(input, output, targetOS);
  });
}

Future<void> _buildZlib(
  BuildInput input,
  BuildOutputBuilder output,
  OS targetOS,
) async {
  if (targetOS == OS.windows) {
    if (input.config.code.cCompiler == null) {
      stderr.writeln(
        'Warning: hive_ce_flutter is using Dart CRC32 on $targetOS '
        'because no C compiler is configured. Configure the target C '
        'toolchain to enable native acceleration.',
      );
      return;
    }
    await CBuilder.library(
      name: 'hive_ce_zlib',
      assetName: _zlibAssetName,
      sources: ['src/zlib/crc32.c'],
      defines: {'ZLIB_DLL': null},
    ).run(input: input, output: output);
    return;
  }

  final library = switch (targetOS) {
    OS.iOS || OS.macOS => '/usr/lib/libz.1.dylib',
    OS.android => 'libz.so',
    OS.linux => 'libz.so.1',
    _ => null,
  };
  if (library == null) return;

  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: _zlibAssetName,
      linkMode: DynamicLoadingSystem(Uri.file(library)),
    ),
  );
}

Future<void> _buildAes(
  BuildInput input,
  BuildOutputBuilder output,
  OS targetOS,
) async {
  if ({OS.iOS, OS.macOS}.contains(targetOS)) {
    output.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: _aesAssetName,
        linkMode: DynamicLoadingSystem(Uri.file('/usr/lib/libSystem.B.dylib')),
      ),
    );
  } else if ({OS.android, OS.linux, OS.windows}.contains(targetOS)) {
    if (input.config.code.cCompiler == null) {
      stderr.writeln(
        'Warning: hive_ce_flutter is using Dart AES-256-CBC on $targetOS '
        'because no C compiler is configured. Configure the target C '
        'toolchain to enable native acceleration.',
      );
    } else {
      await CBuilder.library(
        name: 'hive_ce_aes',
        assetName: _aesAssetName,
        sources: ['src/aes/aes256_cbc.c'],
      ).run(input: input, output: output);
    }
  }
}
