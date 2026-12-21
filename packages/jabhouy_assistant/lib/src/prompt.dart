import 'package:jabhouy_assistant/src/model.dart';
import 'package:jabhouy_assistant/src/shop_data.dart';
import 'package:jabhouy_assistant/src/tools.dart';

/// At most this many names of each kind go into the prompt, so a big shop
/// still fits a small on-phone model.
const maxNamesInPrompt = 60;

/// The rules every model gets, the same for the app and the test set, so a
/// test score means the same thing as the app's behaviour.
Future<AssistantPrompt> buildPrompt(
  AssistantShopData data,
  String userText, {
  required bool canWrite,
}) async {
  final items = [for (final i in (await data.items()).take(maxNamesInPrompt)) i.name];
  final customers = [
    for (final c in (await data.customers()).take(maxNamesInPrompt))
      if (c.note == null || c.note!.trim().isEmpty) c.name else '${c.name} (${c.note})',
  ];
  final today = data.today.toIso8601String().substring(0, 10);
  final system = StringBuffer()
    ..writeln("You are Ask Jabhouy, the assistant inside a small Cambodian shop's app. Today is $today.")
    ..writeln('The seller speaks Khmer or English. Call exactly ONE tool for each request.')
    ..writeln('- Pass names as the seller said them; the app finds the item or customer.')
    ..writeln('- Never invent prices, names or amounts.')
    ..writeln('- If two customers could match, or the customer is not in the list, call ask_user.')
    ..writeln('- A promise to pay later is a note, not a new debt.')
    ..writeln('- Deleting anything and changing prices are not offered: answer in one short sentence and call no tool.')
    ..writeln('- Currency is riel (KHR) unless the seller says dollars (USD).')
    ..writeln('- Units: ដប, កេស, គីឡូ, កំប៉ុង, កញ្ចប់, ប្រអប់, គ្រាប់.');
  if (!canWrite) {
    system.writeln('- This member can only look things up: say so in one short sentence for any change.');
  }
  system
    ..writeln('Items: ${items.join(', ')}')
    ..write('Customers: ${customers.join(', ')}');
  return AssistantPrompt(
    system: system.toString(),
    userText: userText.trim(),
    tools: toolsFor(canWrite: canWrite),
  );
}
