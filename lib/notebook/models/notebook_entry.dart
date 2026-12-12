import 'package:equatable/equatable.dart';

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

/// A customer as the write page picks one: the id to save, the name to show.
typedef NotebookCustomer = ({String id, String name});

/// One line written in the shop's Notebook. The words stay as typed.
///
/// Equal by value, so a re-read that changed nothing rebuilds nothing.
class NotebookEntry extends Equatable {
  const NotebookEntry({
    required this.id,
    required this.kind,
    required this.body,
    required this.writtenAt,
    this.createdBy,
    this.authorName,
    this.pinned = false,
    this.creditId,
    this.customerId,
    this.customerName,
    this.updatedBy,
    this.updatedAt,
    this.editorName,
    this.failed = false,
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

  /// The customer the note is about, if any.
  final String? customerId;

  /// [customerId]'s name, when the phone has the customer.
  final String? customerName;

  /// Who changed it last (wrote, deleted or restored it): the Member's
  /// user id, as the server stamps it.
  final String? updatedBy;

  /// When it was changed last.
  final DateTime? updatedAt;

  /// [updatedBy]'s display name, when the phone knows the Member.
  final String? editorName;

  /// The server refused or has not taken its last change: shown as
  /// "Not saved yet", with Retry.
  final bool failed;

  /// Someone other than the writer changed it last.
  bool get changedByOther =>
      updatedBy != null && createdBy != null && updatedBy != createdBy;

  NotebookEntry copyWith({
    NotebookKind? kind,
    String? body,
    DateTime? writtenAt,
    bool? pinned,
    bool? failed,
  }) => NotebookEntry(
    id: id,
    kind: kind ?? this.kind,
    body: body ?? this.body,
    writtenAt: writtenAt ?? this.writtenAt,
    createdBy: createdBy,
    authorName: authorName,
    pinned: pinned ?? this.pinned,
    creditId: creditId,
    customerId: customerId,
    customerName: customerName,
    updatedBy: updatedBy,
    updatedAt: updatedAt,
    editorName: editorName,
    failed: failed ?? this.failed,
  );

  @override
  List<Object?> get props => [
    id,
    kind,
    body,
    writtenAt,
    createdBy,
    authorName,
    pinned,
    creditId,
    customerId,
    customerName,
    updatedBy,
    updatedAt,
    editorName,
    failed,
  ];
}
