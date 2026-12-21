import 'dart:io';
import 'dart:typed_data';

import 'offline_region.dart';

Uri? regionUri(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment)
    return null;
  return uri;
}

class RegionDownload {
  HttpClient? _client;
  bool cancelled = false;
  void cancel() {
    cancelled = true;
    _client?.close(force: true);
  }

  Future<Uint8List> fetch(Uri uri, void Function(int, int) progress) async {
    if (regionUri(uri.toString()) == null)
      throw const FormatException('Use a direct HTTPS link.');
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'Meshbase (+https://github.com/driftywinds/meshbase)';
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200)
        throw const FormatException(
          'Could not download. Check the direct HTTPS link.',
        );
      return await collect(
        response.timeout(const Duration(seconds: 30)),
        response.contentLength,
        progress,
      );
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  Future<Uint8List> collect(
    Stream<List<int>> input,
    int total,
    void Function(int, int) progress,
  ) async {
    const limit = FormatException('Use a file up to 8 MiB.');
    if (total > regionLimit) throw limit;
    final bytes = BytesBuilder();
    await for (final chunk in input) {
      if (cancelled) throw StateError('Cancelled');
      if (bytes.length + chunk.length > regionLimit) throw limit;
      bytes.add(chunk);
      progress(bytes.length, total);
    }
    if (cancelled) throw StateError('Cancelled');
    return bytes.takeBytes();
  }
}
