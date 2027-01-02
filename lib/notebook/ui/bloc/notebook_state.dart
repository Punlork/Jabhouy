part of 'notebook_cubit.dart';

@CopyWith()
class NotebookState extends Equatable {
  const NotebookState({
    this.loading = true,
    this.entries = const [],
    this.kind,
    this.query = '',
    this.canWrite = false,
    this.failed = false,
  });

  final bool loading;

  /// The entries could not be read; the tab offers to try again.
  final bool failed;

  /// The notes to lay out on pages, narrowed by [kind] and [query]. How many
  /// fit on a page depends on the phone, so the view turns them into pages.
  final List<NotebookEntry> entries;

  /// The chip; null is all.
  final NotebookKind? kind;
  final String query;

  /// False for a viewer, who reads only.
  final bool canWrite;

  /// A chip or a search is on: [entries] holds only what matches.
  bool get narrowed => kind != null || query.isNotEmpty;

  @override
  List<Object?> get props => [loading, failed, entries, kind, query, canWrite];
}
