import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_paper.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// What the save sheet returns; null when closed without saving.
typedef NotebookDraft = ({NotebookKind kind, bool pinned, DateTime writtenAt});

/// Capture ឃ: after ✓, ask the kind (default Note) and the time, and the
/// pin once [canPin].
///
/// [canPin] stays false until pinned pages are built: a pin nothing shows
/// would only confuse. The draft still carries `pinned` (false) for then.
Future<NotebookDraft?> showNotebookSaveSheet(
  BuildContext context, {
  required String text,
  required DateTime now,
  bool canPin = false,
}) => showFitSheet<NotebookDraft>(
  context,
  builder: (_) => _SaveSheet(text: text, now: now, canPin: canPin),
);

class _SaveSheet extends StatefulWidget {
  const _SaveSheet({
    required this.text,
    required this.now,
    required this.canPin,
  });

  final String text;
  final DateTime now;
  final bool canPin;

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  NotebookKind _kind = NotebookKind.note;
  bool _pinned = false;

  /// Null is now.
  DateTime? _at;

  Future<void> _pickTime() async {
    final base = _at ?? widget.now;
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(2020),
      lastDate: widget.now,
    );
    if (date == null || !mounted) return;
    final now = widget.now;
    final today = DateUtils.isSameDay(date, now);
    // A wheel rather than the clock dial: on today it cannot settle past
    // now, so a line can never be written in the future.
    final latest = today ? now : null;
    var initial = DateTime(
      date.year,
      date.month,
      date.day,
      base.hour,
      base.minute,
    );
    if (latest != null && initial.isAfter(latest)) initial = latest;
    final at = await showFitSheet<DateTime>(
      context,
      builder: (_) => _TimeWheelSheet(initial: initial, latest: latest),
    );
    if (at == null || !mounted) return;
    setState(() => _at = latest != null && at.isAfter(latest) ? latest : at);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final at = _at;
    return AppSheet(
      fit: true,
      title: l10n.notebookSaveTitle,
      footer: SizedBox(
        height: AppSizes.buttonHeight,
        child: FilledButton.icon(
          onPressed: () => Navigator.pop(context, (
            kind: _kind,
            pinned: _pinned,
            writtenAt: at ?? widget.now,
          )),
          icon: const Icon(Icons.check_rounded),
          label: Text(l10n.save),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              widget.text,
              style: AppTextTheme.body,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.notebookKind,
            style: AppTextTheme.label.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final kind in NotebookKind.values)
                  // A chip wider than the sheet (Khmer at large text on a
                  // small phone) shrinks to fit instead of overflowing.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: PickChip(
                        label: notebookKindLabel(l10n, kind),
                        selected: kind == _kind,
                        onTap: () => setState(() => _kind = kind),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (widget.canPin)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.push_pin_outlined),
              title: Text(l10n.notebookPinToggle, style: AppTextTheme.body),
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
            ),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 18, color: t.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  at == null
                      ? '${l10n.notebookNow} · ${l10n.formatDate(widget.now)} '
                            '${l10n.formatTime(widget.now)}'
                      : '${l10n.formatDate(at)} ${l10n.formatTime(at)}',
                  style: AppTextTheme.hint.copyWith(color: t.textMuted),
                ),
              ),
              TextButton(
                onPressed: _pickTime,
                child: Text(l10n.notebookChangeTime),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Hour and minute on a wheel. With [latest] (today), scrolling past it
/// springs back, so a later time cannot be picked.
class _TimeWheelSheet extends StatefulWidget {
  const _TimeWheelSheet({required this.initial, this.latest});

  final DateTime initial;
  final DateTime? latest;

  @override
  State<_TimeWheelSheet> createState() => _TimeWheelSheetState();
}

class _TimeWheelSheetState extends State<_TimeWheelSheet> {
  late DateTime _picked = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppSheet(
      fit: true,
      title: l10n.notebookChangeTime,
      footer: SizedBox(
        height: AppSizes.buttonHeight,
        child: FilledButton.icon(
          onPressed: () => Navigator.pop(context, _picked),
          icon: const Icon(Icons.check_rounded),
          label: Text(l10n.priceDone),
        ),
      ),
      child: SizedBox(
        height: 216,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          initialDateTime: widget.initial,
          maximumDate: widget.latest,
          use24hFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          onDateTimeChanged: (value) => _picked = value,
        ),
      ),
    );
  }
}
