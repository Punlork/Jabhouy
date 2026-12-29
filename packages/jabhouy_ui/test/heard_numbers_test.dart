import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_ui/src/voice/heard_numbers.dart';

void main() {
  void all(Map<String, String> lines) {
    for (final MapEntry(key: heard, value: written) in lines.entries) {
      expect(writeHeardNumbers(heard), written, reason: heard);
    }
  }

  const ones = [
    '',
    'មួយ',
    'ពីរ',
    'បី',
    'បួន',
    'ប្រាំ',
    'ប្រាំមួយ',
    'ប្រាំពីរ',
    'ប្រាំបី',
    'ប្រាំបួន',
  ];
  const tens = [
    '',
    'ដប់',
    'ម្ភៃ',
    'សាមសិប',
    'សែសិប',
    'ហាសិប',
    'ហុកសិប',
    'ចិតសិប',
    'ប៉ែតសិប',
    'កៅសិប',
  ];
  const sizes = {10000: 'ម៉ឺន', 1000: 'ពាន់', 100: 'រយ'};

  /// The words of [n], one by one.
  List<String> say(int n) {
    final words = <String>[];
    var rest = n;
    for (final MapEntry(key: size, value: word) in sizes.entries) {
      if (rest < size) continue;
      words
        ..addAll(say(rest ~/ size))
        ..add(word);
      rest %= size;
    }
    if (rest >= 10) words.add(tens[rest ~/ 10]);
    if (rest % 10 > 0) words.add(ones[rest % 10]);
    return words;
  }

  test('every number up to 200000, with and without spaces', () {
    for (var n = 1; n <= 200000; n++) {
      // Shop speech: `មួយពាន់ប្រាំ` is 1500, not 1005.
      if (n > 1000 && n % 1000 < 10 && n % 1000 > 0) continue;
      final words = say(n);
      for (final line in [words.join(' '), words.join()]) {
        final written = writeHeardNumbers('$line រៀល');
        if (written != '$n រៀល') fail('$n: $line became $written');
      }
      if (n <= 1000) expect(writeHeardNumbers(words.join()), '$n');
    }
  });

  test('ten, hundred, thousand and ten thousand by themselves', () {
    all({
      'ដប់': '10',
      'រយ': '100',
      'ពាន់': '1000',
      'ម៉ឺន': '10000',
      'មុឺន': '10000',
      'តម្លៃ ម៉ឺន': 'តម្លៃ 10000',
      'រយ ដប់ ពាន់ ម៉ឺន': '100 10 1000 10000',
      'ដប់, រយ, ពាន់, ម៉ឺន': '10, 100, 1000, 10000',
      'មួយ ពីរ បី': '1 2 3',
      'ប្រាំ ភាគ រយ': '5 ភាគ រយ',
      'រាប់ ពាន់ នាក់': 'រាប់ ពាន់ នាក់',
      'រាប់ពាន់ នាក់': 'រាប់ពាន់ នាក់',
    });
  });

  test('ten thousand in each spelling', () {
    for (final word in ['ម៉ឺន', 'មុឺន', 'មឺុន', 'មឺន']) {
      all({
        'មួយ $word': '10000',
        'ពីរ$word ប្រាំពាន់ រៀល': '25000 រៀល',
        '2 $word 5 ពាន់': '25000',
      });
    }
  });

  test('one number after another', () {
    all({
      'មួយ ពាន់ ពីរ ពាន់': '1000 2000',
      'មួយ រយ ពីរ រយ': '100 200',
      'ប្រាំ ពាន់ មួយ ម៉ឺន': '5000 10000',
      'មួយ លាន ពីរ សែន': '1200000',
      'ពីរ រយ លាន': '200000000',
      '2 ម៉ឺន 5 គីឡូ': '20000 5 គីឡូ',
      '25 000 រៀល': '25000 រៀល',
      '012 345 000': '012 345 000',
    });
  });

  test('amounts, with and without spaces', () {
    all({
      'ពីរ ម៉ឺន រៀល': '20000 រៀល',
      'ពីរម៉ឺនរៀល': '20000 រៀល',
      'មួយ ម៉ឺន ពីរ ពាន់ ប្រាំ រយ': '12500',
      'មួយម៉ឺនពីរពាន់ប្រាំរយ': '12500',
      'ប្រាំ មួយ ពាន់ រៀល': '6000 រៀល',
      'ពីរ\u200Bម៉ឺន\u200Bរៀល': '20000 រៀល',
      'ម្ភៃ ប្រាំ ដុល្លារ': '25 ដុល្លារ',
      'ពីរម៉ឺនប្រាំ': '25000',
      'ពីរ កេស': '2 កេស',
      '២ ម៉ឺន': '20000',
      '60,000 រៀល': '60,000 រៀល',
    });
  });

  test('a size word finds the number inside unspaced words', () {
    all({'ជំពាក់ពីរម៉ឺនរៀល': 'ជំពាក់ 20000 រៀល'});
  });

  test('what the model mishears is repaired', () {
    all({
      'មួយ មិន ប្រាំ ពាន់ រៀល': '15000 រៀល',
      'បួន មាន់ ពីរ ពាន់ រៀល': '42000 រៀល',
      'ពីរ មិន មួយ ពាន់ រៀល': '21000 រៀល',
      'ពីរ ពាន់ ប្រាំបី យ រៀល': '2800 រៀល',
      'មួសែន ប្រាំបួន ម៉ឺន រៀល': '190000 រៀល',
      'ប្រាំរយ ប៉ែត សិប រៀល': '580 រៀល',
      'មួយ ដប់ ទៅ': 'មួយ ដប ទៅ',
      'ផាសិប ប្រាំ រៀល': '55 រៀល',
      'ហប់ សិប បី រៀល': '63 រៀល',
      'ជិត សិប មួយ រៀល': '71 រៀល',
      'តម្លៃ ផប់ សិប ប្រាំ បី រៀល': 'តម្លៃ 68 រៀល',
      'កប់ សិប ពីរ': '62',
      'ហាប់ សិប មួយ រៀល': '61 រៀល',
      'ខប់ សិប ប្រាំ រៀល': '65 រៀល',
      'ទឹក សិប បី': '73',
      'ចិត្ត សិប ប្រាំ ពីរ រៀល': '77 រៀល',
      'តម្លៃថាសិប ប្រាំ បួន រៀល': 'តម្លៃ 59 រៀល',
      'ចិត្ត ល្អ': 'ចិត្ត ល្អ',
      'ថា សិប ប្រាំ បួន រៀល': '59 រៀល',
      '៧ ប្រាំ ពីរ': '77',
      '7 ប្រាំបី រៀល': '78 រៀល',
      // A 7 that is a 7.
      '7 ប្រាំ ពាន់ រៀល': '7 5000 រៀល',
      '17 ប្រាំ': '17 5',
      '7 ប្រាំ កេស': '7 5 កេស',
      // Another ten after the word.
      'ទឹក សាមសិប': 'ទឹក 30',
      'ថា សែសិប': 'ថា 40',
      'ការសិប ប្រាំ បួន': '99',
    });
  });

  test('an amount that can be read in two ways stays as words', () {
    for (final line in [
      'ពី ម៉ឺន រៀល',
      'ពី ម៉ឺន ដុល្លារ កន្លះ',
      'ពី មុន ប្រាំ មួយ ពាន់ ប្រាំ រយ រៀល',
      'ពី មិន ប្រាំ ពាន់ រៀល',
      'ពី មាន់ ប្រាំ ពាន់ រៀល',
    ]) {
      expect(writeHeardNumbers(line), line);
    }
    // Nothing is missing here.
    all({'ពី ប្រាំ ពាន់ រៀល': 'ពី 5000 រៀល'});
  });

  test('a written ten and the one after it', () {
    all({
      '២០ ប្រាំបី ដុល្លារ កន្លះ': '28.5 ដុល្លារ',
      '20 ប្រាំបី រៀល': '28 រៀល',
      '90 មួយ រៀល': '91 រៀល',
      '20 ប្រាំ ពីរ រៀល': '27 រៀល',
      // The one has its own size.
      '20 ប្រាំពាន់': '20 5000',
      '20 ប្រាំ ពីរ ពាន់': '20 7000',
      // No ten.
      '10 ប្រាំ រៀល': '10 5 រៀល',
      '25 ប្រាំ រៀល': '25 5 រៀល',
      '120 ប្រាំ រៀល': '120 5 រៀល',
    });
  });

  test('halves, cents and the decimal point', () {
    all({
      'ដប់បី ដុល្លារ កន្លះ': '13.5 ដុល្លារ',
      'មួយ ដុល្លារ កន្លះ': '1.5 ដុល្លារ',
      'ប្រាំ កន្លះ ដុល្លារ': '5.5 ដុល្លារ',
      'ពីរម៉ឺន កន្លះ': '25000',
      'បួន ដុល្លារ ម្ភៃប្រាំ សេន': '4.25 ដុល្លារ',
      'មួយ ចុច ប្រាំ ដុល្លារ': '1.5 ដុល្លារ',
      'មួយ ចុច ប្រាំ ម៉ឺន': '15000',
    });
  });

  test('a price, then a count', () {
    all({'ពីរម៉ឺន ប្រាំ គីឡូ': '20000 5 គីឡូ'});
  });

  test('ordinary words that only start like numbers stay', () {
    for (final line in [
      'ពីរនាក់',
      'ពីរោះ',
      'រយៈពេល',
      'មួយរយៈ',
      'ដណ្ដប់',
      'ហា',
      'កន្លះ',
      'ចុច',
      'ប្រាំង',
      'Pa Ah Pnug',
    ]) {
      expect(writeHeardNumbers(line), line);
    }
  });

  test('a lone មួយ stays a word, except before money', () {
    all({
      'សុំ មួយ': 'សុំ មួយ',
      'គោលការណ៍ មួយ': 'គោលការណ៍ មួយ',
      'មួយ កេស': 'មួយ កេស',
      'មួយ រៀល': '1 រៀល',
    });
  });

  test('written digits stay as written', () {
    all({
      '012 345 678': '012 345 678',
      '០១២ ៣៤៥ ៦៧៨': '012 345 678',
      '1.50 ដុល្លារ': '1.50 ដុល្លារ',
    });
  });
}
