import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/assistant/models/assistant_answer.dart';
import 'package:jabhouy/assistant/ui/mark_paid_sheet.dart';
import 'package:jabhouy/assistant/ui/notes_sheet.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// A change the seller saved from a form the assistant filled in.
class SavedChange {
  const SavedChange(this.what, this.undo, {this.deleted = false});

  /// In short, e.g. `ដារា · 40,000 ៛`.
  final String what;
  final bool deleted;

  /// Reverses it with a new change. False when the record was changed again
  /// since: then it is left alone. Null when this member may not reverse it:
  /// a viewer adds but never deletes.
  final Future<bool> Function()? undo;
}

sealed class ActionResult {
  const ActionResult();
}

final class ActionSaved extends ActionResult {
  const ActionSaved(this.change);

  final SavedChange change;
}

final class ActionCancelled extends ActionResult {
  const ActionCancelled();
}

/// The phone has not synced the record, or it changed since the answer.
final class ActionNotOnPhone extends ActionResult {
  const ActionNotOnPhone();
}

/// No note on this phone fits what was said.
final class ActionNoNote extends ActionResult {
  const ActionNoNote();
}

/// Notes were shown; nothing to save.
final class ActionLooked extends ActionResult {
  const ActionLooked();
}

/// Opens each proposed change in the app's own form. The assistant never
/// saves: the form does, with its usual checks, offline and sync included.
/// A delete is always confirmed first, and Undo brings the record back.
class AssistantActions {
  AssistantActions({
    required this._credits,
    required this._items,
    required this._notebook,
    this._noteKinds = false,
  });

  final CreditRepository _credits;
  final ItemRepository _items;
  final NotebookRepository _notebook;

  /// `Feature.notebookKinds`.
  final bool _noteKinds;

  Future<ActionResult> open(BuildContext context, ProposedAction action) =>
      switch (action) {
        AddCreditAction() => _addCredit(context, action),
        MarkPaidAction() => _markPaid(context, action),
        AddNoteAction() => _addNote(context, action),
        CreateItemAction() => _createItem(context, action),
        CreateCustomerAction() => _createCustomer(context, action),
        UpdateItemAction() => _updateItem(context, action),
        DeleteItemAction() => _deleteItem(context, action),
        RenameCustomerAction() => _renameCustomer(context, action),
        DeleteCustomerAction() => _deleteCustomer(context, action),
        EditCreditAction() => _editCredit(context, action),
        DeleteCreditsAction() => _deleteCredits(context, action),
        FindNotesAction() => _notes(context, action),
      };

  /// What the seller will most likely name: who owes, items opened lately,
  /// then everyone and everything else.
  Future<List<String>> names() async {
    final customers = await _credits.watchCustomers().first;
    final recent = await _items.watchRecentItems().first;
    final items = await _items.watchItems().first;
    bool owes(CustomerBalance b) => b.owed != null || b.unknownCount > 0;
    return [
      for (final b in customers)
        if (owes(b)) b.customer.name,
      for (final item in recent) item.name,
      for (final b in customers)
        if (!owes(b)) b.customer.name,
      for (final item in items) item.name,
    ];
  }

  Future<CreditCustomer?> _customer(NamedRef? ref) async {
    if (ref == null) return null;
    for (final b in await _credits.watchCustomers().first) {
      if (b.customer.id == ref.id) return b.customer;
    }
    return null;
  }

  Future<ActionResult> _addCredit(
    BuildContext context,
    AddCreditAction action,
  ) async {
    final l10n = context.l10n;
    final customer = await _customer(action.customer);
    // Names and prices come from this phone's own price list.
    final prices = {
      for (final item in await _items.watchItems().first)
        for (final option in item.prices) option.id: (item, option),
    };
    final lines = <CreditLine>[];
    final missing = <String>[];
    for (final l in action.lines) {
      if (prices[l.priceId] case (
        final item,
        PriceOption(price: final int price) && final option,
      )) {
        lines.add(
          CreditLine(
            id: newId(),
            priceId: option.id,
            name: item.name,
            unit: option.label,
            qty: l.qty,
            currency: option.currency,
            unitPrice: price,
          ),
        );
      } else {
        missing.add([l.name, '×${l.qty}', l.unit].join(' ').trim());
      }
    }
    if (!context.mounted) return const ActionCancelled();
    final cubit = CreditFormCubit(
      _credits,
      start: CreditStart(
        customer: customer,
        lines: lines,
        amount: action.amount,
        currency: action.currency,
        dueDate: action.dueDate,
        note: action.note,
        notices: [
          l10n.assistantFilledIn,
          if (customer == null)
            l10n.assistantChooseCustomer(
              action.customer?.name ?? action.customerSaid,
            ),
          if (missing.isNotEmpty) l10n.assistantNotAdded(missing.join(', ')),
        ],
      ),
    );
    await _creditForm(context, cubit);
    final saved = cubit.saved;
    if (saved == null) return const ActionCancelled();
    final stored = await _credits.credit(saved.id);
    return ActionSaved(
      SavedChange(
        [
          stored?.customerName ?? '',
          if (saved.amount case final amount?)
            Money(amount, saved.currency).format(),
        ].where((s) => s.isNotEmpty).join(' · '),
        !_credits.canDelete
            ? null
            : () async {
                final now = await _credits.credit(saved.id);
                if (now == null) return true;
                if (_creditText(now) != _creditText(stored ?? saved)) {
                  return false;
                }
                return await _credits.deleteCredit(saved.id) is Ok;
              },
      ),
    );
  }

  Future<void> _creditForm(BuildContext context, CreditFormCubit cubit) async {
    unawaited(cubit.load());
    await _slideUp(
      context,
      BlocProvider(
        create: (_) => cubit,
        child: CreditFormPage(
          pickCustomer: (context, selectedId) =>
              showCustomerPicker(context, _credits, selectedId: selectedId),
          pickItems:
              (
                context, {
                required currency,
                required khrPerUsd,
                required initial,
              }) => showItemPicker(
                context,
                _items,
                currency: currency,
                khrPerUsd: khrPerUsd,
                initial: initial,
              ),
        ),
      ),
    );
  }

  Future<ActionResult> _markPaid(
    BuildContext context,
    MarkPaidAction action,
  ) async {
    final credits = <Credit>[];
    for (final id in action.creditIds) {
      final credit = await _credits.credit(id);
      // All or none: the seller must not confirm a shorter list unawares.
      if (credit == null || credit.isPaid) return const ActionNotOnPhone();
      credits.add(credit);
    }
    if (credits.isEmpty) return const ActionNotOnPhone();
    if (!context.mounted) return const ActionCancelled();
    final confirmed = await showMarkPaidSheet(
      context,
      customerName: credits.first.customerName,
      credits: credits,
    );
    if (confirmed != true) return const ActionCancelled();
    for (final credit in credits) {
      await _credits.markPaid(credit.id);
    }
    return ActionSaved(
      SavedChange(
        [
          credits.first.customerName,
          totalsOf(credits),
        ].where((s) => s.isNotEmpty).join(' · '),
        () async {
          var all = true;
          for (final credit in credits) {
            final now = await _credits.credit(credit.id);
            if (now == null || !now.isPaid) {
              all = false;
              continue;
            }
            await _credits.saveCredit(
              now.copyWith(status: CreditStatus.unpaid, clearPaidAt: true),
            );
          }
          return all;
        },
      ),
    );
  }

  Future<ActionResult> _addNote(
    BuildContext context,
    AddNoteAction action,
  ) async {
    final customer = await _customer(action.customer);
    if (!context.mounted) return const ActionCancelled();
    // Its own cubit, so a draft on the Notebook tab stays as it is.
    final cubit = NotebookCubit(_notebook)
      ..draft = action.text
      ..draftCustomer = customer == null
          ? null
          : (id: customer.id, name: customer.name);
    await _slideUp(
      context,
      BlocProvider(
        create: (_) => cubit,
        child: NoteWritePage(
          kinds: _noteKinds,
          pickCustomer: _pickNoteCustomer,
        ),
      ),
    );
    final saved = cubit.lastWritten;
    if (saved == null) return const ActionCancelled();
    return ActionSaved(
      SavedChange(saved.body, () async {
        final now = (await _notebook.watchEntries().first).where(
          (e) => e.id == saved.id,
        );
        if (now.isEmpty) return true;
        if (now.first.body != saved.body) return false;
        return await _notebook.delete(saved.id) is Ok;
      }),
    );
  }

  Future<ActionResult> _createItem(
    BuildContext context,
    CreateItemAction action,
  ) async {
    final saved = await _itemForm(
      context,
      name: action.name,
      rows: [for (final p in action.prices) _row(newId(), p)],
      notices: [context.l10n.assistantFilledIn],
    );
    if (saved == null) return const ActionCancelled();
    return ActionSaved(
      SavedChange(saved.name, () async {
        final now = await _item(saved.id);
        if (now == null) return true;
        if (!_sameItem(now, saved)) return false;
        return await _items.deleteItem(saved.id) is Ok;
      }),
    );
  }

  Future<ActionResult> _createCustomer(
    BuildContext context,
    CreateCustomerAction action,
  ) async {
    final name = await showAddCustomerDialog(context, name: action.name);
    if (name == null) return const ActionCancelled();
    final result = await _credits.saveCustomer(
      CreditCustomer(id: newId(), name: name),
    );
    if (result case Ok(value: final saved)) {
      return ActionSaved(
        SavedChange(
          saved.name,
          !_credits.canDelete
              ? null
              : () async {
                  final now = (await _credits.watchCustomers().first).where(
                    (b) => b.customer.id == saved.id,
                  );
                  if (now.isEmpty) return true;
                  if (now.first.customer.name != saved.name) return false;
                  return await _credits.deleteCustomer(saved.id) is Ok;
                },
        ),
      );
    }
    return const ActionCancelled();
  }

  Future<ActionResult> _updateItem(
    BuildContext context,
    UpdateItemAction action,
  ) async {
    final l10n = context.l10n;
    final before = await _item(action.item.id);
    final old = before?.prices.where((p) => p.id == action.priceId).firstOrNull;
    if (before == null || (action.priceId != null && old == null)) {
      return const ActionNotOnPhone();
    }
    if (!context.mounted) return const ActionCancelled();
    final after = action.after;
    final label = after == null ? null : unitLabel(after.unit, after.packQty);
    final changed = after == null
        ? null
        : _row(old?.id ?? newId(), after, barcode: old?.barcode);
    final newName = action.newName;
    String text(int? amount, Currency currency) =>
        amount == null ? '—' : Money(amount, currency).format();
    final saved = await _itemForm(
      context,
      existing: before,
      name: newName,
      rows: [
        for (final p in before.prices)
          if (changed != null && p.id == old?.id)
            changed
          else
            PriceRowDraft.from(p),
        if (changed != null && old == null) changed,
      ],
      notices: [
        l10n.assistantFilledIn,
        if (newName != null)
          l10n.assistantPriceChange(l10n.itemName, before.name, newName),
        if (after != null) ...[
          if (old == null) l10n.assistantNewUnit(label!),
          for (final (name, was, now) in [
            (l10n.priceSelling, old?.price, after.selling),
            (l10n.priceWholesale, old?.wholesale, after.wholesale),
            (l10n.priceCost, old?.cost, after.cost),
          ])
            if (old == null && now != null)
              '$name: ${text(now, after.currency)}'
            else if (old != null &&
                (was != now || (now != null && old.currency != after.currency)))
              l10n.assistantPriceChange(
                '$label · $name',
                text(was, old.currency),
                text(now, after.currency),
              ),
        ],
      ],
    );
    if (saved == null) return const ActionCancelled();
    return ActionSaved(
      SavedChange([saved.name, ?label].join(' · '), () async {
        final now = await _item(saved.id);
        if (now == null || !_sameItem(now, saved)) return false;
        return await _items.saveItem(before) is Ok;
      }),
    );
  }

  Future<ActionResult> _deleteItem(
    BuildContext context,
    DeleteItemAction action,
  ) async {
    final before = await _item(action.item.id);
    if (before == null) return const ActionNotOnPhone();
    if (!context.mounted ||
        !await _confirmDelete(
          context,
          context.l10n.confirmDeleteMessage(before.name),
        )) {
      return const ActionCancelled();
    }
    if (await _items.deleteItem(before.id) is! Ok) {
      return const ActionCancelled();
    }
    return ActionSaved(
      SavedChange(
        before.name,
        () async => await _items.saveItem(before) is Ok,
        deleted: true,
      ),
    );
  }

  Future<ActionResult> _renameCustomer(
    BuildContext context,
    RenameCustomerAction action,
  ) async {
    final before = await _customer(action.customer);
    if (before == null) return const ActionNotOnPhone();
    if (!context.mounted) return const ActionCancelled();
    final name = await showAddCustomerDialog(
      context,
      existing: before,
      name: action.newName,
    );
    if (name == null || name == before.name) return const ActionCancelled();
    final result = await _credits.saveCustomer(
      CreditCustomer(
        id: before.id,
        name: name,
        phone: before.phone,
        note: before.note,
      ),
    );
    if (result is! Ok) return const ActionCancelled();
    return ActionSaved(
      SavedChange('${before.name} → $name', () async {
        final now = await _customer(action.customer);
        if (now == null || now.name != name) return false;
        return await _credits.saveCustomer(before) is Ok;
      }),
    );
  }

  Future<ActionResult> _deleteCustomer(
    BuildContext context,
    DeleteCustomerAction action,
  ) async {
    final before = await _customer(action.customer);
    if (before == null) return const ActionNotOnPhone();
    if (!context.mounted) return const ActionCancelled();
    final l10n = context.l10n;
    if (!await _confirmDelete(
      context,
      l10n.confirmDeleteMessage(before.name),
    )) {
      return const ActionCancelled();
    }
    // Refused for a customer with any credit, paid ones included.
    if (await _credits.deleteCustomer(before.id) is! Ok) {
      if (context.mounted) showErrorSnackBar(context, l10n.customerHasCredits);
      return const ActionCancelled();
    }
    return ActionSaved(
      SavedChange(
        before.name,
        () async => await _credits.saveCustomer(before) is Ok,
        deleted: true,
      ),
    );
  }

  Future<ActionResult> _editCredit(
    BuildContext context,
    EditCreditAction action,
  ) async {
    final l10n = context.l10n;
    final before = await _credits.credit(action.creditId);
    if (before == null || before.isPaid) return const ActionNotOnPhone();
    if (!context.mounted) return const ActionCancelled();
    final (:amount, :dueDate, :note) = action.change;
    final old = before.amount == null
        ? '—'
        : Money(before.amount!, before.currency).format();
    final cubit = CreditFormCubit(
      _credits,
      existing: before,
      start: CreditStart(
        amount: amount?.amount,
        currency: amount?.currency,
        dueDate: dueDate,
        note: note,
        notices: [
          l10n.assistantFilledIn,
          if (amount != null)
            if (before.lines.isEmpty)
              '$old → ${amount.format()}'
            else
              l10n.assistantAmountFromItems(amount.format()),
        ],
      ),
    );
    await _creditForm(context, cubit);
    final saved = cubit.saved;
    if (saved == null) return const ActionCancelled();
    return ActionSaved(
      SavedChange(
        [
          before.customerName,
          if (saved.amount case final amount?)
            Money(amount, saved.currency).format(),
        ].join(' · '),
        () async {
          final now = await _credits.credit(saved.id);
          if (now == null || _creditText(now) != _creditText(saved)) {
            return false;
          }
          return await _credits.saveCredit(before) is Ok;
        },
      ),
    );
  }

  Future<ActionResult> _deleteCredits(
    BuildContext context,
    DeleteCreditsAction action,
  ) async {
    final credits = <Credit>[];
    for (final id in action.creditIds) {
      final credit = await _credits.credit(id);
      // All or none, as for paid.
      if (credit == null || credit.isPaid) return const ActionNotOnPhone();
      credits.add(credit);
    }
    if (credits.isEmpty) return const ActionNotOnPhone();
    if (!context.mounted) return const ActionCancelled();
    final confirmed = await showMarkPaidSheet(
      context,
      customerName: credits.first.customerName,
      credits: credits,
      delete: true,
    );
    if (confirmed != true) return const ActionCancelled();
    final deleted = <Credit>[];
    for (final credit in credits) {
      if (await _credits.deleteCredit(credit.id) is Ok) deleted.add(credit);
    }
    if (deleted.isEmpty) return const ActionCancelled();
    return ActionSaved(
      SavedChange(
        [
          deleted.first.customerName,
          totalsOf(deleted),
        ].where((s) => s.isNotEmpty).join(' · '),
        () async {
          var all = true;
          for (final credit in deleted) {
            all = await _credits.saveCredit(credit) is Ok && all;
          }
          return all;
        },
        deleted: true,
      ),
    );
  }

  Future<ActionResult> _notes(
    BuildContext context,
    FindNotesAction action,
  ) async {
    final all = await _notebook.watchEntries().first;
    final found = findNotes(all, action.find, customerId: action.customer?.id);
    if (found.isEmpty) return const ActionNoNote();
    if (!context.mounted) return const ActionCancelled();
    final l10n = context.l10n;
    if (action.use == NoteUse.read) {
      await showNotesSheet(context, title: l10n.notebook, notes: found);
      return const ActionLooked();
    }
    final before = found.length == 1
        ? found.single
        : await showNotesSheet(
            context,
            title: l10n.assistantWhichNote,
            notes: found,
            choose: true,
          );
    if (before == null || !context.mounted) return const ActionCancelled();
    return action.use == NoteUse.delete
        ? _deleteNote(context, before)
        : _editNote(context, before, action.text);
  }

  Future<NotebookEntry?> _note(String id) async =>
      (await _notebook.watchEntries().first)
          .where((e) => e.id == id)
          .firstOrNull;

  Future<ActionResult> _deleteNote(
    BuildContext context,
    NotebookEntry before,
  ) async {
    if (!await _confirmDelete(
      context,
      before.body,
      title: context.l10n.notebookDeleteConfirm,
    )) {
      return const ActionCancelled();
    }
    if (await _notebook.delete(before.id) is! Ok) {
      return const ActionCancelled();
    }
    return ActionSaved(
      SavedChange(
        before.body,
        () async => await _notebook.restore(before.id) is Ok,
        deleted: true,
      ),
    );
  }

  Future<ActionResult> _editNote(
    BuildContext context,
    NotebookEntry before,
    String? words,
  ) async {
    await _slideUp(
      context,
      BlocProvider(
        create: (_) => NotebookCubit(_notebook),
        child: NoteWritePage(
          kinds: _noteKinds,
          editing: before,
          words: words,
          pickCustomer: _pickNoteCustomer,
        ),
      ),
    );
    final saved = await _note(before.id);
    if (saved == null ||
        (saved.body == before.body && saved.customerId == before.customerId)) {
      return const ActionCancelled();
    }
    return ActionSaved(
      SavedChange(saved.body, () async {
        final now = await _note(before.id);
        if (now?.body != saved.body || now?.customerId != saved.customerId) {
          return false;
        }
        return await _notebook.edit(
          before.id,
          before.body,
          changeCustomer: true,
          customerId: before.customerId,
        ) is Ok;
      }),
    );
  }

  Future<NotebookCustomer?> _pickNoteCustomer(
    BuildContext context,
    String? selectedId,
  ) async {
    final picked = await showCustomerPicker(
      context,
      _credits,
      selectedId: selectedId,
    );
    return picked == null ? null : (id: picked.id, name: picked.name);
  }

  Future<Item?> _itemForm(
    BuildContext context, {
    required List<PriceRowDraft> rows,
    required List<String> notices,
    Item? existing,
    String? name,
  }) async {
    final cubit = ItemFormCubit(_items, existing: existing);
    unawaited(cubit.load());
    await _slideUp(
      context,
      BlocProvider(
        create: (_) => cubit,
        child: ItemFormPage(name: name, startRows: rows, notices: notices),
      ),
    );
    return cubit.saved;
  }

  Future<Item?> _item(String id) async => (await _items.watchItems().first)
      .where((item) => item.id == id)
      .firstOrNull;

  static PriceRowDraft _row(String id, PriceSet p, {String? barcode}) {
    String text(int? amount) =>
        amount == null ? '' : Money(amount, p.currency).formatNumber();
    return PriceRowDraft(
      id: id,
      currency: p.currency,
      unit: p.unit,
      packQty: p.packQty?.toString() ?? '',
      price: text(p.selling),
      wholesale: text(p.wholesale),
      cost: text(p.cost),
      barcode: barcode,
    );
  }

  /// Everything a Credit says. The lines have no order of their own.
  static String _creditText(Credit c) => [
    c.customerId, c.amount, c.currency.name, c.status.name, c.dueDate, //
    c.note, c.takenAt.toUtc(),
    ...[
      for (final l in c.lines)
        '${[l.priceId, l.name, l.unit, l.qty, l.unitPrice]}',
    ]..sort(),
  ].toString();

  /// Everything the form can change, so an undo never drops a later edit.
  static bool _sameItem(Item a, Item b) => _itemText(a) == _itemText(b);

  static String _itemText(Item i) => [
    i.name,
    i.nicknames,
    i.categoryId,
    i.note,
    for (final p in i.prices)
      [
        p.id, p.unit, p.packQty, p.barcode, p.currency.name, //
        p.price, p.wholesale, p.cost,
      ],
  ].toString();
}

/// The app's usual question before a delete. True once confirmed.
Future<bool> _confirmDelete(
  BuildContext context,
  String message, {
  String? title,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        return AlertDialog(
          title: Text(title ?? l10n.confirmDelete),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                l10n.delete,
                style: TextStyle(color: context.tokens.dangerText),
              ),
            ),
          ],
        );
      },
    ) ??
    false;

/// A full screen that slides up over the chat.
Future<void> _slideUp(BuildContext context, Widget page) =>
    Navigator.of(context).push<void>(
      PageRouteBuilder(
        fullscreenDialog: true,
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
    );
