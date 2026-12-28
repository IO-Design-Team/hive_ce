import 'package:dtd/dtd.dart';

extension DtdExtension on DartToolingDaemon {
  Future<List<Uri>> listDirectoryContentsRecursive(Uri uri) async {
    final result = <Uri>[];
    try {
      final contents = await listDirectoryContents(uri);
      final uris = contents.uris ?? const <Uri>[];
      final subdirs = <Future<List<Uri>>>[];
      for (final entry in uris) {
        result.add(entry);
        if (entry.path.endsWith('/')) {
          subdirs.add(listDirectoryContentsRecursive(entry));
        }
      }
      if (subdirs.isNotEmpty) {
        final nested = await Future.wait(subdirs);
        for (final list in nested) {
          result.addAll(list);
        }
      }
    } catch (_) {
      // Directory does not exist or is not readable
    }
    return result;
  }
}
