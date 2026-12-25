import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/assistant/models/assistant_answer.dart';
import 'package:jabhouy/assistant/ui/mark_paid_sheet.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';

/// A change the seller saved from a form the assistant filled in.
class SavedChange {
  const SavedChange(this.what, this.undo);

  /// In short, e.g. `ដារា · 40,000 ៛`.
  final String what;

  /// Reverses it with a new change. False when the record was changed again
  /// since: then it is left alone.
  final Future<bool> Function() undo;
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

/// Opens each proposed change in the app's own form. The assistant never
/// saves: the form does, with its usual checks, offline and sync included.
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
        UpdatePriceAction() => _updatePrice(context, action),
      };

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
        () async {
          final now = await _credits.credit(saved.id);
          if (now == null) return true;
          if (now.status != saved.status ||
              now.amount != saved.amount ||
              now.currency != saved.currency) {
            return false;
          }
          return await _credits.deleteCredit(saved.id) is Ok;
        },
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
          pickCustomer: (context, selectedId) async {
            final picked = await showCustomerPicker(
              context,
              _credits,
              selectedId: selectedId,
            );
            return picked == null ? null : (id: picked.id, name: picked.name);
          },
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
        SavedChange(saved.name, () async {
          final now = (await _credits.watchCustomers().first).where(
            (b) => b.customer.id == saved.id,
          );
          if (now.isEmpty) return true;
          if (now.first.customer.name != saved.name) return false;
          return await _credits.deleteCustomer(saved.id) is Ok;
        }),
      );
    }
    return const ActionCancelled();
  }

  Future<ActionResult> _updatePrice(
    BuildContext context,
    UpdatePriceAction action,
  ) async {
    final l10n = context.l10n;
    final before = await _item(action.item.id);
    final old = before?.prices.where((p) => p.id == action.priceId).firstOrNull;
    if (before == null || (action.priceId != null && old == null)) {
      return const ActionNotOnPhone();
    }
    if (!context.mounted) return const ActionCancelled();
    final after = action.after;
    final label = unitLabel(after.unit, after.packQty);
    final changed = _row(old?.id ?? newId(), after, barcode: old?.barcode);
    String text(int? amount, Currency currency) =>
        amount == null ? '—' : Money(amount, currency).format();
    final saved = await _itemForm(
      context,
      existing: before,
      rows: [
        for (final p in before.prices)
          if (p.id == old?.id) changed else PriceRowDraft.from(p),
        if (old == null) changed,
      ],
      notices: [
        l10n.assistantFilledIn,
        if (old == null) l10n.assistantNewUnit(label),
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
    );
    if (saved == null) return const ActionCancelled();
    return ActionSaved(
      SavedChange('${saved.name} · $label', () async {
        final now = await _item(saved.id);
        if (now == null || !_sameItem(now, saved)) return false;
        return await _items.saveItem(before) is Ok;
      }),
    );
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
