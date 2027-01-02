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

  /// The Shop [_subscription] reads.
  String? _shopId;

  /// What the write page holds but has not saved. Kept here, not in the
  /// page, so leaving it and coming back keeps the words.
  String draft = '';

  /// The customer picked on the write page and not saved yet.
  NotebookCustomer? draftCustomer;

  /// The last note [write] saved, so its caller can undo it.
  NotebookEntry? lastWritten;

  /// Starts reading once the Current Shop is known (after sign-in), and
  /// reads again when the Current Shop has changed since.
  void start() {
    if (isClosed || !_repository.ready) return;
    final shopId = _repository.shopId;
    if (_subscription != null && shopId == _shopId) return;
    if (_subscription != null) {
      // Another Shop: its lines and its draft do not belong here.
      unawaited(_subscription!.cancel());
      _all = const [];
      draft = '';
      draftCustomer = null;
      emit(const NotebookState());
    }
    _shopId = shopId;
    _subscription = _repository.watchEntries().listen(
      (entries) {
        if (isClosed) return;
        _all = entries;
        emit(
          _derive(
            state.copyWith(
              loading: false,
              failed: false,
              canWrite: _repository.canWrite,
            ),
          ),
        );
      },
      onError: (Object _) {
        if (isClosed) return;
        emit(state.copyWith(loading: false, failed: true));
      },
    );
  }

  /// After a read failed: drops the broken stream and reads again.
  Future<void> retry() async {
    await _subscription?.cancel();
    _subscription = null;
    if (isClosed) return;
    emit(state.copyWith(loading: true, failed: false));
    start();
  }

  /// On sign-out: drops the Shop's data; [start] reads again later.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _shopId = null;
    _all = const [];
    draft = '';
    draftCustomer = null;
    if (!isClosed) emit(const NotebookState());
  }

  void search(String query) {
    if (isClosed) return;
    emit(_derive(state.copyWith(query: query)));
  }

  /// The kind chip; null is all.
  void filter(NotebookKind? kind) {
    if (isClosed) return;
    emit(_derive(state.copyWith(kind: kind)));
  }

  Future<Result<NotebookEntry>> write({
    required String body,
    required NotebookKind kind,
    bool pinned = false,
    DateTime? writtenAt,
    String? customerId,
  }) async {
    final result = await _repository.write(
      body: body,
      kind: kind,
      pinned: pinned,
      writtenAt: writtenAt,
      customerId: customerId,
    );
    if (result case Ok(:final value)) lastWritten = value;
    return result;
  }

  Future<Result<void>> edit(
    String id,
    String body, {
    bool changeCustomer = false,
    String? customerId,
  }) => _repository.edit(
    id,
    body,
    changeCustomer: changeCustomer,
    customerId: customerId,
  );

  Future<Result<void>> delete(String id) => _repository.delete(id);

  /// Undo of [delete].
  Future<Result<void>> restore(String id) => _repository.restore(id);

  /// The Try again on a "Not saved yet" entry.
  Future<Result<void>> retrySave(String id) => _repository.retry(id);

  /// Pull to refresh.
  Future<void> refresh() => _repository.pullLatest();

  NotebookState _derive(NotebookState next) {
    final query = normalizeSearch(next.query);
    final entries = [
      for (final entry in _all)
        if ((next.kind == null || entry.kind == next.kind) &&
            (query.isEmpty || _matches(entry, query)))
          entry,
    ];
    return next.copyWith(pages: paginate(entries));
  }

  /// The note's text or its customer's name, so typing a name finds every
  /// note about that customer.
  static bool _matches(NotebookEntry entry, String query) =>
      normalizeSearch(entry.body).contains(query) ||
      normalizeSearch(entry.customerName ?? '').contains(query);

  @override
  Future<void> close() async {
    await stop();
    return super.close();
  }
}
