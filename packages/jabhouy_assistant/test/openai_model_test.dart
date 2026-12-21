import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:test/test.dart';

void main() {
  test('reads the first tool call', () {
    final reply = parseOpenAiReply(
      r'{"choices":[{"message":{"tool_calls":[{"function":{"name":"customer_balance","arguments":"{\"customer\":\"Dara\"}"}}]}}]}',
    );
    expect(reply, isA<ToolCallReply>());
    expect((reply as ToolCallReply).args, {'customer': 'Dara'});
  });

  test('reads a text answer when there is no call', () {
    final reply = parseOpenAiReply('{"choices":[{"message":{"content":" Not offered. "}}]}');
    expect((reply as TextReply).text, 'Not offered.');
  });

  test('broken arguments are a ModelException', () {
    expect(
      () => parseOpenAiReply('{"choices":[{"message":{"tool_calls":[{"function":{"name":"x","arguments":"{oops"}}]}}]}'),
      throwsA(isA<ModelException>()),
    );
  });
}
