import 'dart:io';

class LocalMediaServer {
  HttpServer? _server;
  String? _filePath;
  String? _mimeType;
  String? _fileName;

  bool get isRunning => _server != null;
  int? get port => _server?.port;
  String? get currentFileName => _fileName;

  Future<String> startServing({
    required String localIp,
    required String filePath,
    required String fileName,
    required String mimeType,
  }) async {
    await stop();
    _filePath = filePath;
    _fileName = fileName;
    _mimeType = mimeType;

    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    _server!.listen(_handleRequest);

    final encodedName = Uri.encodeComponent(fileName);
    return 'http://$localIp:${_server!.port}/media/$encodedName';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final path = _filePath;
    if (path == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final file = File(path);
    if (!await file.exists()) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final totalLength = await file.length();
    request.response.headers.set(HttpHeaders.contentTypeHeader, _mimeType ?? 'application/octet-stream');
    request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    request.response.headers.set('Access-Control-Allow-Origin', '*');

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final parts = rangeHeader.substring(6).split('-');
      final start = int.tryParse(parts[0]) ?? 0;
      final end = (parts.length > 1 && parts[1].isNotEmpty)
          ? (int.tryParse(parts[1]) ?? (totalLength - 1))
          : (totalLength - 1);
      final clampedEnd = end.clamp(start, totalLength - 1);
      final chunkLength = clampedEnd - start + 1;

      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$clampedEnd/$totalLength');
      request.response.headers.set(HttpHeaders.contentLengthHeader, chunkLength);
      await request.response.addStream(file.openRead(start, clampedEnd + 1));
    } else {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(HttpHeaders.contentLengthHeader, totalLength);
      await request.response.addStream(file.openRead());
    }
    await request.response.close();
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _filePath = null;
    _fileName = null;
    _mimeType = null;
  }
}
