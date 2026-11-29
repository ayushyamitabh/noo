import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noo/services/nextcloud_service.dart';

void main() {
  final service = NextcloudService(
    serverUrl: 'https://cloud.example.com',
    username: 'alex',
    password: 'app-password',
  );

  Future<(CreateFileResult, http.Request?)> create(
    int status, {
    String parent = '/Docs',
    String name = 'Notes.md',
    String? mime,
  }) async {
    http.Request? seen;
    final result = await http.runWithClient(
      () => service.createFile(
        parent,
        name,
        Uint8List.fromList([1, 2, 3]),
        mimeType: mime,
      ),
      () => MockClient((request) async {
        seen = request;
        return http.Response('', status);
      }),
    );
    return (result, seen);
  }

  test('PUTs the bytes without ever overwriting', () async {
    final (result, request) = await create(201, mime: 'text/markdown');
    expect(result, CreateFileResult.created);
    expect(request!.method, 'PUT');
    expect(
      request.url.toString(),
      'https://cloud.example.com/remote.php/dav/files/alex/Docs/Notes.md',
    );
    // The guard that makes a PUT refuse to replace an existing file.
    expect(request.headers['If-None-Match'], '*');
    expect(request.headers['Content-Type'], 'text/markdown');
    expect(request.bodyBytes, [1, 2, 3]);
  });

  test('encodes the file name, and joins the folder either way', () async {
    final (_, request) = await create(
      201,
      parent: '/Docs/',
      name: 'Q3 #1 100%.txt',
    );
    expect(
      request!.url.toString(),
      'https://cloud.example.com/remote.php/dav/files/alex/Docs/'
      'Q3%20%231%20100%25.txt',
    );
    final (_, root) = await create(201, parent: '/');
    expect(root!.url.path, '/remote.php/dav/files/alex/Notes.md');
  });

  test('sends no Content-Type when there is no template type', () async {
    final (_, request) = await create(201);
    expect(request!.headers.containsKey('Content-Type'), isFalse);
  });

  test('204 also counts as created', () async {
    expect((await create(204)).$1, CreateFileResult.created);
  });

  test('an existing file or folder is reported, not an error', () async {
    expect((await create(412)).$1, CreateFileResult.exists);
    expect((await create(405)).$1, CreateFileResult.exists);
    expect((await create(409)).$1, CreateFileResult.exists);
  });

  test('anything else fails', () async {
    expect((await create(500)).$1, CreateFileResult.failed);
    expect((await create(403)).$1, CreateFileResult.failed);
    expect((await create(507)).$1, CreateFileResult.failed);
  });
}
