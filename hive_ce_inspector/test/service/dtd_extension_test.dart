import 'package:dtd/dtd.dart';
import 'package:hive_ce_inspector/service/dtd_extension.dart';
import 'package:test/test.dart';

void main() {
  group('DtdExtension.listDirectoryContentsRecursive', () {
    test('traverses nested directories and skips recursing on files', () async {
      final root = Uri.parse('file:///workspace/lib/');
      final file1 = Uri.parse('file:///workspace/lib/main.dart');
      final subDir = Uri.parse('file:///workspace/lib/hive/');
      final subFile = Uri.parse('file:///workspace/lib/hive/adapters.dart');
      final deepDir = Uri.parse('file:///workspace/lib/hive/nested/');
      final schemaFile = Uri.parse(
        'file:///workspace/lib/hive/nested/hive_adapters.g.yaml',
      );

      final dtd = _FakeDtd({
        root: [file1, subDir],
        subDir: [subFile, deepDir],
        deepDir: [schemaFile],
      });

      final results = await dtd.listDirectoryContentsRecursive(root);

      expect(results, [file1, subDir, subFile, deepDir, schemaFile]);
      expect(dtd.queriedUris, [root, subDir, deepDir]);
    });

    test('swallows errors on missing or unreadable directories', () async {
      final root = Uri.parse('file:///workspace/lib/');
      final badDir = Uri.parse('file:///workspace/lib/unreadable/');
      final okDir = Uri.parse('file:///workspace/lib/ok/');
      final okFile = Uri.parse('file:///workspace/lib/ok/file.dart');

      final dtd = _FakeDtd(
        {
          root: [badDir, okDir],
          okDir: [okFile],
        },
        errorUris: {badDir},
      );

      final results = await dtd.listDirectoryContentsRecursive(root);
      expect(results, [badDir, okDir, okFile]);

      final missingRoot = Uri.parse('file:///workspace/missing/');
      expect(await dtd.listDirectoryContentsRecursive(missingRoot), isEmpty);
    });
  });
}

class _FakeDtd implements DartToolingDaemon {
  final Map<Uri, List<Uri>> _directories;
  final Set<Uri> _errorUris;
  final queriedUris = <Uri>[];

  _FakeDtd(this._directories, {Set<Uri> errorUris = const {}})
    : _errorUris = errorUris;

  @override
  Future<DTDResponse> call(
    String? serviceName,
    String methodName, {
    Map<String, Object?>? params,
  }) async {
    expect(serviceName, 'FileSystem');
    expect(methodName, 'listDirectoryContents');
    final uri = Uri.parse(params?['uri'] as String);
    queriedUris.add(uri);
    if (_errorUris.contains(uri) || !_directories.containsKey(uri)) {
      throw Exception('Directory unreadable: $uri');
    }
    return DTDResponse(
      '1',
      UriList.type,
      UriList(uris: _directories[uri]).toJson(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
