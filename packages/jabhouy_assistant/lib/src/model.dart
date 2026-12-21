import 'package:jabhouy_assistant/src/tools.dart';

/// What one turn sends: the shop rules, the tools this member may use and
/// the seller's words (after speech to text and number clean-up).
class AssistantPrompt {
  const AssistantPrompt({
    required this.system,
    required this.userText,
    required this.tools,
  });

  final String system;
  final String userText;
  final List<AssistantTool> tools;
}

/// What the model answered: one tool call, or a short text when it calls
/// none (for example to say a request is not offered).
sealed class ModelReply {
  const ModelReply();
}

final class ToolCallReply extends ModelReply {
  const ToolCallReply(this.name, this.args);

  final String name;
  final Map<String, Object?> args;

  @override
  String toString() => 'ToolCallReply($name, $args)';
}

final class TextReply extends ModelReply {
  const TextReply(this.text);

  final String text;

  @override
  String toString() => 'TextReply($text)';
}

/// Why a model could not answer.
class ModelException implements Exception {
  const ModelException(this.message);

  final String message;

  @override
  String toString() => 'ModelException: $message';
}

/// One model behind one interface: on the phone, the home PC or a cloud
/// API. The app and the test set use the same calls for each.
// ignore: one_member_abstracts — the seam is the point, not the member count.
abstract interface class AssistantModel {
  /// One turn, no history. Throws [ModelException] when the model cannot
  /// be reached or its answer cannot be read.
  Future<ModelReply> ask(AssistantPrompt prompt);
}
