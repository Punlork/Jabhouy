import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/assistant/data/assistant_server.dart';
import 'package:jabhouy/assistant/models/assistant_answer.dart';
import 'package:jabhouy/assistant/ui/assistant_actions.dart';

/// Where a proposed change stands.
enum ChangeStep { none, cancelled, notOnPhone, saved, undone, undoTooLate }

/// One question and what came back.
class ChatEntry {
  const ChatEntry({
    required this.question,
    this.answer,
    this.failure,
    this.step = ChangeStep.none,
    this.saved,
  });

  final String question;
  final AssistantAnswer? answer;
  final AssistantFailure? failure;
  final ChangeStep step;
  final SavedChange? saved;

  bool get waiting => answer == null && failure == null;

  ChatEntry moved(ChangeStep step, {SavedChange? saved}) => ChatEntry(
    question: question,
    answer: answer,
    step: step,
    saved: saved ?? this.saved,
  );
}

/// The chat with the assistant server, kept only while the page is open.
class AssistantChatCubit extends Cubit<List<ChatEntry>> {
  AssistantChatCubit(this._server) : super(const []);

  final AssistantServer _server;

  bool get busy => state.isNotEmpty && state.last.waiting;

  Future<void> ask(String text, {String? customerId, String? itemId}) async {
    final question = text.trim();
    if (question.isEmpty || busy) return;
    final at = state.length;
    emit([...state, ChatEntry(question: question)]);
    ChatEntry entry;
    try {
      final answer = await _server.ask(
        question,
        customerId: customerId,
        itemId: itemId,
      );
      entry = ChatEntry(question: question, answer: answer);
    } on AssistantServerException catch (e) {
      entry = ChatEntry(question: question, failure: e.failure);
    }
    _replace(at, entry);
  }

  /// What the form for entry [at] ended with.
  void finished(int at, ActionResult result) => _replace(at, switch (result) {
    ActionSaved(:final change) => state[at].moved(
      ChangeStep.saved,
      saved: change,
    ),
    ActionCancelled() => state[at].moved(ChangeStep.cancelled),
    ActionNotOnPhone() => state[at].moved(ChangeStep.notOnPhone),
  });

  Future<void> undo(int at) async {
    final entry = state[at];
    if (entry.step != ChangeStep.saved) return;
    // Moved first, so a second tap does nothing.
    _replace(at, entry.moved(ChangeStep.undone));
    if (!await entry.saved!.undo()) {
      _replace(at, entry.moved(ChangeStep.undoTooLate));
    }
  }

  void _replace(int at, ChatEntry entry) {
    if (isClosed) return;
    emit([
      for (final (i, e) in state.indexed)
        if (i == at) entry else e,
    ]);
  }
}
