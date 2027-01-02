// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notebook_cubit.dart';

// **************************************************************************
// CopyWithGenerator
// **************************************************************************

abstract class _$NotebookStateCWProxy {
  NotebookState loading(bool loading);

  NotebookState entries(List<NotebookEntry> entries);

  NotebookState kind(NotebookKind? kind);

  NotebookState query(String query);

  NotebookState canWrite(bool canWrite);

  NotebookState failed(bool failed);

  /// Creates a new instance with the provided field values.
  /// Omitted fields keep their values; explicit `null` clears nullable fields.
  /// The public API rejects `null` for non-nullable fields. To update a single field use `NotebookState(...).copyWith.fieldName(value)`.
  ///
  /// Example:
  /// ```dart
  /// NotebookState(...).copyWith(id: 12, name: "My name")
  /// ```
  NotebookState call({
    bool loading,
    List<NotebookEntry> entries,
    NotebookKind? kind,
    String query,
    bool canWrite,
    bool failed,
  });
}

/// Callable proxy for `copyWith` functionality.
/// Use as `instanceOfNotebookState.copyWith(...)` or call `instanceOfNotebookState.copyWith.fieldName(value)` for a single field.
class _$NotebookStateCWProxyImpl implements _$NotebookStateCWProxy {
  const _$NotebookStateCWProxyImpl(this._value);

  final NotebookState _value;

  @override
  NotebookState loading(bool loading) => call(loading: loading);

  @override
  NotebookState entries(List<NotebookEntry> entries) => call(entries: entries);

  @override
  NotebookState kind(NotebookKind? kind) => call(kind: kind);

  @override
  NotebookState query(String query) => call(query: query);

  @override
  NotebookState canWrite(bool canWrite) => call(canWrite: canWrite);

  @override
  NotebookState failed(bool failed) => call(failed: failed);

  /// Creates a new instance with the provided field values.
  /// Omitted fields keep their values; explicit `null` clears nullable fields.
  /// The public API rejects `null` for non-nullable fields. To update a single field use `NotebookState(...).copyWith.fieldName(value)`.
  ///
  /// Example:
  /// ```dart
  /// NotebookState(...).copyWith(id: 12, name: "My name")
  /// ```
  @override
  NotebookState call({
    Object? loading = const $CopyWithPlaceholder(),
    Object? entries = const $CopyWithPlaceholder(),
    Object? kind = const $CopyWithPlaceholder(),
    Object? query = const $CopyWithPlaceholder(),
    Object? canWrite = const $CopyWithPlaceholder(),
    Object? failed = const $CopyWithPlaceholder(),
  }) {
    return NotebookState(
      loading: loading == const $CopyWithPlaceholder() || loading == null
          ? _value.loading
          // ignore: cast_nullable_to_non_nullable
          : loading as bool,
      entries: entries == const $CopyWithPlaceholder() || entries == null
          ? _value.entries
          // ignore: cast_nullable_to_non_nullable
          : entries as List<NotebookEntry>,
      kind: kind == const $CopyWithPlaceholder()
          ? _value.kind
          // ignore: cast_nullable_to_non_nullable
          : kind as NotebookKind?,
      query: query == const $CopyWithPlaceholder() || query == null
          ? _value.query
          // ignore: cast_nullable_to_non_nullable
          : query as String,
      canWrite: canWrite == const $CopyWithPlaceholder() || canWrite == null
          ? _value.canWrite
          // ignore: cast_nullable_to_non_nullable
          : canWrite as bool,
      failed: failed == const $CopyWithPlaceholder() || failed == null
          ? _value.failed
          // ignore: cast_nullable_to_non_nullable
          : failed as bool,
    );
  }
}

extension $NotebookStateCopyWith on NotebookState {
  /// Returns a callable class used to build a new instance with modified fields.
  /// Example: `instanceOfNotebookState.copyWith(...)` or `instanceOfNotebookState.copyWith.fieldName(...)`.
  // ignore: library_private_types_in_public_api
  _$NotebookStateCWProxy get copyWith => _$NotebookStateCWProxyImpl(this);
}
