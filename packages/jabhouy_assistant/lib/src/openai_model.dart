import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jabhouy_assistant/src/model.dart';

/// A model behind an OpenAI-style `/v1/chat/completions` API, such as
/// llama-swap on the home PC. For development and the test set only: the
/// home server stays on LAN and Tailscale, never in a shop's app.
class OpenAiCompatibleModel implements AssistantModel {
  OpenAiCompatibleModel({
    required this.endpoint,
    required this.model,
    http.Client? client,
    this.timeout = const Duration(minutes: 5),
  }) : _client = client ?? http.Client();

  final Uri endpoint;
  final String model;
  final Duration timeout;
  final http.Client _client;

  @override
  Future<ModelReply> ask(AssistantPrompt prompt) async {
    final body = jsonEncode({
      'model': model,
      'temperature': 0,
      'max_tokens': 400,
      'tool_choice': 'auto',
      'tools': [for (final t in prompt.tools) t.toOpenAi()],
      'messages': [
        {'role': 'system', 'content': prompt.system},
        {'role': 'user', 'content': prompt.userText},
      ],
    });
    final http.Response response;
    try {
      response = await _client
          .post(endpoint, headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(timeout);
    } on Exception catch (e) {
      throw ModelException('could not reach $endpoint: $e');
    }
    if (response.statusCode != 200) {
      throw ModelException('HTTP ${response.statusCode} from $endpoint');
    }
    return parseOpenAiReply(utf8.decode(response.bodyBytes));
  }
}

/// The first tool call of an OpenAI-style answer, else its text.
ModelReply parseOpenAiReply(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    throw const ModelException('the answer is not JSON');
  }
  if (decoded case {'choices': [{'message': final Map<String, Object?> message}, ...]}) {
    if (message['tool_calls'] case [{'function': final Map<String, Object?> f}, ...]) {
      final raw = f['arguments'];
      final args = switch (raw) {
        final String s when s.trim().isNotEmpty => _decodeArgs(s),
        final Map<String, Object?> m => m,
        _ => <String, Object?>{},
      };
      return ToolCallReply('${f['name']}', args);
    }
    return TextReply('${message['content'] ?? ''}'.trim());
  }
  throw const ModelException('the answer has no message');
}

Map<String, Object?> _decodeArgs(String s) {
  try {
    final value = jsonDecode(s);
    if (value is Map<String, Object?>) return value;
  } on FormatException {
    // Falls through to the error below.
  }
  throw ModelException('tool arguments are not a JSON object: $s');
}
