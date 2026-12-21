/// What a tool may do. Only [read] tools run without the seller;
/// [write] tools only ever propose a change for the Confirm card.
enum ToolKind { read, write, control }

/// One action the model may call. [parameters] is a JSON Schema object,
/// the same shape the OpenAI-style APIs and flutter_edge_ai take.
class AssistantTool {
  const AssistantTool({
    required this.name,
    required this.kind,
    required this.description,
    required this.parameters,
  });

  final String name;
  final ToolKind kind;
  final String description;
  final Map<String, Object?> parameters;

  Map<String, Object?> toOpenAi() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': parameters,
    },
  };
}

abstract final class ToolNames {
  static const itemPrice = 'item_price';
  static const customerBalance = 'customer_balance';
  static const listUnpaid = 'list_unpaid';
  static const addCredit = 'add_credit';
  static const markPaid = 'mark_paid';
  static const addNote = 'add_note';
  static const askUser = 'ask_user';
}

/// Every tool, in the order the prompt lists them. Kept in step with
/// `my_self/jabhouy/ai_assistant_eval/tools.json`.
const assistantTools = <AssistantTool>[
  AssistantTool(
    name: ToolNames.itemPrice,
    kind: ToolKind.read,
    description: "Price of one item from the shop's price list.",
    parameters: {
      'type': 'object',
      'properties': {
        'item': {'type': 'string', 'description': 'Item name or nickname as the seller said it'},
        'tier': {
          'type': 'string',
          'enum': ['selling', 'wholesale', 'cost'],
          'default': 'selling',
        },
        'unit': {'type': 'string', 'description': 'Unit as said, e.g. ដប, កេស, គីឡូ. Omit if not said.'},
      },
      'required': ['item'],
    },
  ),
  AssistantTool(
    name: ToolNames.customerBalance,
    kind: ToolKind.read,
    description: 'What one customer still owes: total, open credits and oldest date.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer': {'type': 'string', 'description': 'Name or nickname, plus any detail said (e.g. ហាងកាហ្វេ)'},
      },
      'required': ['customer'],
    },
  ),
  AssistantTool(
    name: ToolNames.listUnpaid,
    kind: ToolKind.read,
    description: 'Customers with unpaid credits, optionally filtered.',
    parameters: {
      'type': 'object',
      'properties': {
        'older_than_days': {'type': 'integer'},
        'min_amount': {'type': 'number'},
        'currency': {
          'type': 'string',
          'enum': ['KHR', 'USD'],
        },
      },
    },
  ),
  AssistantTool(
    name: ToolNames.addCredit,
    kind: ToolKind.write,
    description: 'Propose a new credit. The app shows a confirm card; nothing is saved until the seller taps Confirm.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer': {'type': 'string'},
        'lines': {
          'type': 'array',
          'items': {
            'type': 'object',
            'properties': {
              'item': {'type': 'string'},
              'qty': {'type': 'number'},
              'unit': {'type': 'string'},
            },
            'required': ['item', 'qty'],
          },
        },
        'amount': {'type': 'number', 'description': 'Only when no items were said'},
        'currency': {
          'type': 'string',
          'enum': ['KHR', 'USD'],
        },
        'due_date': {'type': 'string', 'description': 'YYYY-MM-DD if a pay date was said'},
        'note': {'type': 'string'},
      },
      'required': ['customer'],
    },
  ),
  AssistantTool(
    name: ToolNames.markPaid,
    kind: ToolKind.write,
    description: 'Propose marking credits paid. The app shows a confirm card first.',
    parameters: {
      'type': 'object',
      'properties': {
        'customer': {'type': 'string'},
        'which': {'type': 'string', 'description': 'all, or a hint such as an item or amount'},
      },
      'required': ['customer'],
    },
  ),
  AssistantTool(
    name: ToolNames.addNote,
    kind: ToolKind.write,
    description: "Propose a notebook note with the seller's own words.",
    parameters: {
      'type': 'object',
      'properties': {
        'text': {'type': 'string'},
        'customer': {'type': 'string'},
      },
      'required': ['text'],
    },
  ),
  AssistantTool(
    name: ToolNames.askUser,
    kind: ToolKind.control,
    description: 'Ask one short question when the request is unclear, e.g. two customers match or a customer is new.',
    parameters: {
      'type': 'object',
      'properties': {
        'reason': {
          'type': 'string',
          'enum': ['two_match', 'new_customer', 'missing_amount', 'other'],
        },
      },
      'required': ['reason'],
    },
  ),
];

/// The tools a member may be offered: a viewer never gets a write tool,
/// so the model cannot even propose one.
List<AssistantTool> toolsFor({required bool canWrite}) => [
  for (final tool in assistantTools)
    if (canWrite || tool.kind != ToolKind.write) tool,
];

AssistantTool? toolNamed(String name) {
  for (final tool in assistantTools) {
    if (tool.name == name) return tool;
  }
  return null;
}
