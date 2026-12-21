import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';

class AssistantState {
  const AssistantState({
    this.question = '',
    this.busy = false,
    this.outcome,
    this.failed = false,
  });

  final String question;
  final bool busy;
  final AssistantOutcome? outcome;

  /// The model could not answer at all (not loaded, crashed, timed out).
  final bool failed;
}

/// One question at a time: the seller's words to one model call, then the
/// tool run on the phone's own data.
class AssistantCubit extends Cubit<AssistantState> {
  AssistantCubit({
    required this._model,
    required this._data,
    required this._canWrite,
  }) : super(const AssistantState());

  final AssistantModel _model;
  final AssistantShopData _data;
  final bool _canWrite;

  Future<void> ask(String text) async {
    final question = text.trim();
    if (question.isEmpty || state.busy) return;
    emit(AssistantState(question: question, busy: true));
    try {
      final prompt = await buildPrompt(_data, question, canWrite: _canWrite);
      final reply = await _model.ask(prompt);
      final outcome = await ToolRunner(_data, canWrite: _canWrite).run(reply);
      if (!isClosed) emit(AssistantState(question: question, outcome: outcome));
    } on ModelException {
      if (!isClosed) emit(AssistantState(question: question, failed: true));
    }
  }
}
