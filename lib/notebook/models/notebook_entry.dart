/// The one tap at saving (capture ឃ). Default [note].
enum NotebookKind {
  note,
  debt,
  receipt,
  supplier;

  /// The stored name back to a kind; unknown or null reads as [note].
  static NotebookKind fromName(String? name) =>
      NotebookKind.values.asNameMap()[name] ?? NotebookKind.note;
}

/// One line written in the shop's Notebook. The words stay as typed.
class NotebookEntry {
  const NotebookEntry({
    required this.id,
    required this.kind,
    required this.body,
    required this.writtenAt,
    this.createdBy,
    this.authorName,
    this.pinned = false,
    this.creditId,
  });

  final String id;
  final NotebookKind kind;
  final String body;

  /// Local time it was written; the Notebook's order.
  final DateTime writtenAt;

  /// The Member's user id.
  final String? createdBy;

  /// The Member's display name, when the phone knows it.
  final String? authorName;

  /// Shown on the pinned pages as well as its own page.
  final bool pinned;

  /// The Credit this Debt entry became, once tracked.
  final String? creditId;

  NotebookEntry copyWith({
    NotebookKind? kind,
    String? body,
    DateTime? writtenAt,
    bool? pinned,
  }) => NotebookEntry(
    id: id,
    kind: kind ?? this.kind,
    body: body ?? this.body,
    writtenAt: writtenAt ?? this.writtenAt,
    createdBy: createdBy,
    authorName: authorName,
    pinned: pinned ?? this.pinned,
    creditId: creditId,
  );
}
