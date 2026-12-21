import 'dart:async';

import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';

/// Gemma 4 E2B on the phone through flutter_edge_ai's LiteRT-LM engine:
/// free and offline once downloaded (about 2 to 2.6 GB, once).
class OnDeviceModel implements AssistantModel {
  OnDeviceModel({this.maxTokens = 4096});

  final int maxTokens;
  static Future<void>? _initializing;

  /// Registers the engine once per app run, and restores an installed
  /// model from an earlier run.
  static Future<void> ensureInitialized() => _initializing ??=
      FlutterEdgeAi.initialize(inferenceEngines: const [LiteRtLmEngine()]);

  /// True once the model was downloaded and checked on this phone.
  static Future<bool> isInstalled() async {
    await ensureInitialized();
    return FlutterEdgeAi.hasActiveModel();
  }

  /// Downloads and activates the model; [onProgress] gets 0 to 100.
  static Future<void> install({
    required void Function(int percent) onProgress,
    CancelToken? cancelToken,
  }) async {
    await ensureInitialized();
    var builder = FlutterEdgeAi.installModelFromCatalog(
      LiteRtLmModels.gemma4E2bIt.generic,
    ).withProgress(onProgress);
    if (cancelToken != null) builder = builder.withCancelToken(cancelToken);
    await builder.install();
  }

  @override
  Future<ModelReply> ask(AssistantPrompt prompt) async {
    await ensureInitialized();
    if (!FlutterEdgeAi.hasActiveModel()) {
      throw const ModelException('the model is not installed');
    }
    final model = await FlutterEdgeAi.getActiveModel(maxTokens: maxTokens);
    final chat = await model.openChat(
      topK: 1,
      temperature: 0,
      systemInstruction: prompt.system,
      tools: [
        for (final t in prompt.tools)
          Tool(
            name: t.name,
            description: t.description,
            parameters: t.parameters,
          ),
      ],
      supportsFunctionCalls: true,
      maxOutputTokens: 256,
    );
    try {
      await chat.addQueryChunk(
        Message.text(text: prompt.userText, isUser: true),
      );
      final text = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        switch (response) {
          case FunctionCallResponse(:final name, :final args):
            return ToolCallReply(name, Map<String, Object?>.from(args));
          case TextResponse(:final token):
            text.write(token);
          default:
            break;
        }
      }
      return TextReply(text.toString().trim());
    } on Exception catch (e) {
      throw ModelException('the on-phone model failed: $e');
    } finally {
      await chat.close();
    }
  }
}
