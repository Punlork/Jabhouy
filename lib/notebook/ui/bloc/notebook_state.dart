part of 'notebook_cubit.dart';

@CopyWith()
class NotebookState extends Equatable {
  const NotebookState({
    this.loading = true,
    this.pages = const [],
    this.kind,
    this.query = '',
    this.canWrite = false,
  });

  final bool loading;

  /// Never empty once loaded; the last is the newest.
  final List<NotebookPage> pages;

  /// The chip; null is all.
  final NotebookKind? kind;
  final String query;

  /// False for a viewer, who reads only.
  final bool canWrite;

  /// A chip or a search is on: the pages hold only what matches.
  bool get narrowed => kind != null || query.isNotEmpty;

  @override
  List<Object?> get props => [loading, pages, kind, query, canWrite];
}
