import 'dart:io';

import 'package:hive_ce/hive_ce.dart';

/// Opens the box `box` in the directory given as the first argument and keeps
/// it open until stdin receives data or closes
Future<void> main(List<String> args) async {
  Hive.init(args.first);
  final box = await Hive.openBox('box');
  stdout.writeln('open');
  await stdin.isEmpty;
  await box.close();
}
