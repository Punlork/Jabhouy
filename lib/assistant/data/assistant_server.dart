import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:jabhouy/assistant/models/assistant_answer.dart';

enum AssistantFailure {
  unreachable,
  signedOut,
  tooMany,

  /// It answered, but not with something this app can use.
  failed,
}

class AssistantServerException implements Exception {
  const AssistantServerException(this.failure);

  final AssistantFailure failure;

  @override
  String toString() => 'AssistantServerException: ${failure.name}';
}

/// Asks the assistant server: the seller's own computer, reached over
/// Tailscale. It checks the sign-in itself and never saves.
class AssistantServer {
  AssistantServer({
    required this.url,
    required this._shopId,
    required this._cookie,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final Uri url;
  final String? Function() _shopId;

  /// The app's sign-in, sent so the server can read this shop.
  final String? Function() _cookie;
  final http.Client _client;

  /// The first question may wait while the computer loads its model.
  static const _timeout = Duration(seconds: 75);

  /// `ASSISTANT_URL` from the flavor's .env file; null leaves the server
  /// version off.
  static Uri? configuredUrl() => dotenv.isInitialized
      ? parseUrl(dotenv.get('ASSISTANT_URL', fallback: ''))
      : null;

  /// The sign-in travels with every question, so only https, or http to
  /// this device or a Tailscale address (Tailscale encrypts it).
  static Uri? parseUrl(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.isScheme('https')) return uri;
    return uri.isScheme('http') && _isPrivate(uri.host) ? uri : null;
  }

  static bool _isPrivate(String host) {
    if (host == 'localhost' || host == '127.0.0.1') return true;
    if (host.endsWith('.ts.net')) return true;
    // Tailscale's own range, 100.64.0.0/10.
    final parts = host.split('.').map(int.tryParse).toList();
    return parts.length == 4 &&
        parts.every((p) => p != null && p >= 0 && p <= 255) &&
        parts[0] == 100 &&
        parts[1]! >= 64 &&
        parts[1]! <= 127;
  }

  /// [customerId] and [itemId] are what the seller tapped after the server
  /// asked which one. [history] is the chat so far, oldest first.
  Future<AssistantAnswer> ask(
    String text, {
    String? customerId,
    String? itemId,
    List<Map<String, String>> history = const [],
  }) async {
    final json = await _post(
      'assistant',
      'application/json',
      utf8.encode(
        jsonEncode({
          'v': 2,
          'text': text,
          'history': history,
          'customerId': ?customerId,
          'itemId': ?itemId,
        }),
      ),
    );
    try {
      return AssistantAnswer.fromJson(json);
    } on FormatException {
      throw const AssistantServerException(AssistantFailure.failed);
    }
  }

  /// Writes down a 16 kHz mono WAV. The computer does not keep it.
  Future<String> transcribe(Uint8List wav) async {
    final json = await _post('transcribe', 'audio/wav', wav);
    final text = json['text'];
    if (text is String) return text.trim();
    throw const AssistantServerException(AssistantFailure.failed);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    String type,
    List<int> body,
  ) async {
    final shopId = _shopId();
    final cookie = _cookie();
    if (shopId == null || cookie == null) {
      throw const AssistantServerException(AssistantFailure.signedOut);
    }
    final http.Response response;
    try {
      final request = http.Request('POST', url.resolve('/shops/$shopId/$path'))
        // A redirect could carry the sign-in somewhere else.
        ..followRedirects = false
        ..headers.addAll({'Content-Type': type, 'Cookie': cookie})
        ..bodyBytes = body;
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const AssistantServerException(AssistantFailure.unreachable);
    }
    switch (response.statusCode) {
      case 200:
        break;
      case 401:
        throw const AssistantServerException(AssistantFailure.signedOut);
      case 429:
        throw const AssistantServerException(AssistantFailure.tooMany);
      case 502 || 503:
        throw const AssistantServerException(AssistantFailure.unreachable);
      default:
        throw const AssistantServerException(AssistantFailure.failed);
    }
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is Map<String, dynamic>) return json;
    } on FormatException {
      // Falls through.
    }
    throw const AssistantServerException(AssistantFailure.failed);
  }
}
