import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/assistant/data/assistant_server.dart';
import 'package:jabhouy/assistant/models/assistant_answer.dart';
import 'package:jabhouy/assistant/ui/assistant_actions.dart';

/// Where a proposed change stands.
enum ChangeStep {
  none,
  cancelled,
  notOnPhone,
  noNote,
  saved,
  undone,
  undoTooLate,
}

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

  /// This turn for the server, in short: what was said and what came of it.
  Map<String, String> get turn {
    final done = switch (step) {
      ChangeStep.saved || ChangeStep.undone || ChangeStep.undoTooLate => true,
      _ => false,
    };
    final (type, reason, tool, name) = switch (answer!) {
      PriceAnswer(:final item) => ('price', '', '', item.name),
      BalanceAnswer(:final customer) => ('balance', '', '', customer.name),
      UnpaidAnswer() => ('unpaid', '', '', ''),
      ChooseCustomer(:final said) => ('ask', 'which_customer', '', said),
      ChooseItem() => ('ask', 'which_item', '', ''),
      ChooseUnit(:final item) => ('ask', 'which_unit', '', item.name),
      // One was picked and the change went through: no open question.
      final ChooseCredit it when done => (
        'proposal',
        '',
        it.key,
        it.customer.name,
      ),
      ChooseCredit(:final customer) => (
        'ask',
        'which_credit',
        '',
        customer.name,
      ),
      SayMore(:final reason) => (
        'ask',
        switch (reason) {
          SayMoreReason.newCustomer => 'new_customer',
          SayMoreReason.missingItem => 'missing_item',
          SayMoreReason.missingCustomer => 'missing_customer',
          SayMoreReason.missingAmount => 'missing_amount',
          SayMoreReason.missingPrice => 'missing_price',
          SayMoreReason.missingNote => 'missing_note',
          SayMoreReason.unclear => 'other',
        },
        '',
        '',
      ),
      NotFoundAnswer(:final said) => ('not_found', '', '', said),
      ChatAnswer() => ('chat', '', '', ''),
      HasCredits(:final customer) => ('has_credits', '', '', customer.name),
      OtherShop() => ('other_shop', '', '', ''),
      NotOffered() => ('not_offered', '', '', ''),
      NotAllowed() => ('not_allowed', '', '', ''),
      ProposalAnswer(:final action) => (
        'proposal',
        '',
        action.key,
        action.about,
      ),
    };
    return {
      'said': question,
      'type': type,
      if (reason.isNotEmpty) 'reason': reason,
      if (tool.isNotEmpty) 'tool': tool,
      if (name.isNotEmpty) 'name': name,
      if (type == 'proposal')
        'step': switch (step) {
          ChangeStep.saved || ChangeStep.undoTooLate => 'saved',
          _ => 'cancelled',
        },
    };
  }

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

  /// Turns sent along, so that "him" or "with a note too" makes sense.
  static const _remembered = 5;

  bool get busy => state.isNotEmpty && state.last.waiting;

  Future<void> ask(String text, {String? customerId, String? itemId}) async {
    final question = text.trim();
    if (question.isEmpty || busy) return;
    final at = state.length;
    final history = _history(question);
    emit([...state, ChatEntry(question: question)]);
    ChatEntry entry;
    try {
      final answer = await _server.ask(
        question,
        customerId: customerId,
        itemId: itemId,
        history: history,
      );
      entry = ChatEntry(question: question, answer: answer);
    } on AssistantServerException catch (e) {
      entry = ChatEntry(question: question, failure: e.failure);
    }
    _replace(at, entry);
  }

  List<Map<String, String>> _history(String question) {
    final turns = [
      for (final e in state)
        if (e.answer != null) e,
    ];
    // Asked again after a tap on "which one?": not its own history.
    while (turns.isNotEmpty && question.startsWith(turns.last.question)) {
      turns.removeLast();
    }
    return [
      for (final e in turns.skip(
        turns.length > _remembered ? turns.length - _remembered : 0,
      ))
        e.turn,
    ];
  }

  Future<String> transcribe(Uint8List wav) => _server.transcribe(wav);

  /// What the form for entry [at] ended with.
  void finished(int at, ActionResult result) => _replace(at, switch (result) {
    ActionSaved(:final change) => state[at].moved(
      ChangeStep.saved,
      saved: change,
    ),
    ActionCancelled() => state[at].moved(ChangeStep.cancelled),
    ActionNotOnPhone() => state[at].moved(ChangeStep.notOnPhone),
    ActionNoNote() => state[at].moved(ChangeStep.noNote),
    ActionLooked() => state[at].moved(ChangeStep.none),
  });

  Future<void> undo(int at) async {
    final entry = state[at];
    final undo = entry.saved?.undo;
    if (entry.step != ChangeStep.saved || undo == null) return;
    // Moved first, so a second tap does nothing.
    _replace(at, entry.moved(ChangeStep.undone));
    if (!await undo()) {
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
