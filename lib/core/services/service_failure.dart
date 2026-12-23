import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

enum FailureKind { noKeys, rejected, busy, offline, unavailable }

/// Why a music service could not answer, in words for the user.
class ServiceFailure implements Exception {
  final String service;
  final FailureKind kind;

  /// The reason the service itself gave, if any.
  final String? detail;

  const ServiceFailure(this.service, this.kind, [this.detail]);

  factory ServiceFailure.from(String service, Object error) => switch (error) {
        ServiceFailure() => error,
        SocketException() ||
        http.ClientException() ||
        HandshakeException() ||
        TimeoutException() =>
          ServiceFailure(service, FailureKind.offline),
        _ => ServiceFailure(service, FailureKind.unavailable),
      };

  /// Throws unless [response] is a good answer.
  static void check(String service, http.Response response) {
    if (response.statusCode == 200) return;
    throw ServiceFailure(
      service,
      switch (response.statusCode) {
        401 || 403 => FailureKind.rejected,
        429 => FailureKind.busy,
        _ => FailureKind.unavailable,
      },
      _reason(response.body),
    );
  }

  static String? _reason(String body) {
    Object? reason = body;
    try {
      final data = jsonDecode(body);
      if (data is Map) {
        final error = data['error'];
        reason = error is Map ? error['message'] : data['message'] ?? error;
      }
    } on FormatException {
      // Some answers are plain text.
    }
    if (reason is! String) return null;
    final text = reason.trim();
    // Not a whole web page.
    return text.isEmpty || text.length > 200 || text.startsWith('<')
        ? null
        : text;
  }

  bool get aboutKeys =>
      kind == FailureKind.noKeys || kind == FailureKind.rejected;

  String get message => switch (kind) {
        FailureKind.noKeys => '$service needs your own keys to search.',
        FailureKind.rejected => detail == null
            ? '$service rejected your keys.'
            : '$service rejected your keys. Its answer: “$detail”',
        FailureKind.busy =>
          '$service is getting too many requests. Wait a moment and try again.',
        FailureKind.offline =>
          'Could not reach $service. Check your connection.',
        FailureKind.unavailable =>
          '$service is not working right now. Try again later or use another '
              'service.',
      };

  @override
  String toString() => 'ServiceFailure($service, ${kind.name}, $detail)';
}
