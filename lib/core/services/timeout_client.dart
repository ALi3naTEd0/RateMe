import 'dart:async';

import 'package:http/http.dart' as http;

/// Gives up on servers that stop answering, instead of waiting forever.
class TimeoutClient extends http.BaseClient {
  TimeoutClient(this._inner, [this.limit = const Duration(seconds: 15)]);

  final http.Client _inner;

  /// The longest silence allowed, before the answer and during it.
  final Duration limit;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request).timeout(limit);
    return http.StreamedResponse(
      response.stream.timeout(limit),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}
