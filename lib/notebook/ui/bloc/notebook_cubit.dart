import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:copy_with_extension/copy_with_extension.dart';
import 'package:equatable/equatable.dart';
import 'package:jabhouy/notebook/data/notebook_repository.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart' show normalizeSearch;

part 'notebook_state.dart';
part 'notebook_cubit.g.dart';

/// The Notebook tab (layout ច): every entry read once, narrowed in memory
/// by the kind chip and the search, then laid out on paper pages.
class NotebookCubit extends Cubit<NotebookState> {
  NotebookCubit(this._repository) : super(const NotebookState());

  final NotebookRepository _repository;

  StreamSubscription<List<NotebookEntry>>? _subscription;
  List<NotebookEntry> _all = const [];

  /// Starts reading once the Current Shop is known (after sign-in).
  void start() {
    if (!_repository.ready || _subscription != null) return;
    _subscription = _repository.watchEntries().listen((entries) {
      _all = entries;
      emit(
        _derive(state.copyWith(loading: false, canWrite: _repository.canWrite)),
      );
    });
  }

  /// On sign-out: drops the Shop's data; [start] reads again later.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _all = const [];
    emit(const NotebookState());
  }

  void search(String query) => emit(_derive(state.copyWith(query: query)));

  /// The kind chip; null is all.
  void filter(NotebookKind? kind) => emit(_derive(state.copyWith(kind: kind)));

  Future<Result<NotebookEntry>> write({
    required String body,
    required NotebookKind kind,
    bool pinned = false,
    DateTime? writtenAt,
  }) => _repository.write(
    body: body,
    kind: kind,
    pinned: pinned,
    writtenAt: writtenAt,
  );

  Future<Result<void>> delete(String id) => _repository.delete(id);

  /// Pull to refresh.
  Future<void> refresh() => _repository.pullLatest();

  NotebookState _derive(NotebookState next) {
    final query = normalizeSearch(next.query);
    final entries = [
      for (final entry in _all)
        if ((next.kind == null || entry.kind == next.kind) &&
            (query.isEmpty || normalizeSearch(entry.body).contains(query)))
          entry,
    ];
    return next.copyWith(pages: paginate(entries));
  }

  @override
  Future<void> close() async {
    await stop();
    return super.close();
  }
}
