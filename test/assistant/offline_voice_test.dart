import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/data/offline_voice.dart';

void main() {
  test('TinyASR gets at most 64 names, in Khmer, each once', () {
    expect(
      namesToHear([
        'ពូសំ',
        'Dara',
        'ទឹក\u200Bសុទ្ធ  500ml',
        'ពូសំ',
        '012 345',
        '',
      ]),
      ['ពូសំ', 'ទឹកសុទ្ធ 500ml'],
    );
    final many = [for (var i = 0; i < 100; i++) 'ពូ$i'];
    expect(namesToHear(many), many.take(64));
  });
}
