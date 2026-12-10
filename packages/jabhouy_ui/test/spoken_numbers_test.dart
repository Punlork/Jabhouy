import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_ui/src/voice/spoken_numbers.dart';

void main() {
  test('Khmer digits become Arabic', () {
    expect(normalizeSpokenNumbers('១២៣'), '123');
    expect(normalizeSpokenNumbers('លុយ ៥០០០ រៀល'), 'លុយ 5000 រៀល');
  });

  test('Khmer number words become digits', () {
    expect(normalizeSpokenNumbers('ពីររយ'), '200');
    expect(normalizeSpokenNumbers('ពីរ រយ'), '200');
    expect(normalizeSpokenNumbers('ប្រាំ ពាន់'), '5000');
    expect(normalizeSpokenNumbers('ម្ភៃប្រាំ'), '25');
    expect(normalizeSpokenNumbers('មួយម៉ឺនពីរពាន់ប្រាំរយ'), '12500');
    expect(normalizeSpokenNumbers('ដប់មួយ'), '11');
  });

  test('English number words become digits', () {
    expect(normalizeSpokenNumbers('twenty five'), '25');
    expect(normalizeSpokenNumbers('two hundred'), '200');
    expect(normalizeSpokenNumbers('Coca two thousand'), 'Coca 2000');
  });

  test('ordinary words and a lone one stay', () {
    expect(normalizeSpokenNumbers('ពីរនាក់'), 'ពីរនាក់');
    expect(normalizeSpokenNumbers('គោលការណ៍ មួយ'), 'គោលការណ៍ មួយ');
    expect(normalizeSpokenNumbers('one'), 'one');
    expect(normalizeSpokenNumbers('Pa Ah Pnug'), 'Pa Ah Pnug');
  });

  test('written digits keep their leading zero', () {
    expect(normalizeSpokenNumbers('០១២៣៤៥'), '012345');
    expect(normalizeSpokenNumbers('012345'), '012345');
  });

  group('what the engine mixes (device test, 10 Dec)', () {
    test('written digits then a size word', () {
      expect(normalizeSpokenNumbers('២ ម៉ឺន'), '20000');
      expect(normalizeSpokenNumbers('២ម៉ឺន'), '20000');
      expect(normalizeSpokenNumbers('60 ពាន់'), '60000');
      expect(normalizeSpokenNumbers('1.5 ម៉ឺន'), '15000');
      expect(normalizeSpokenNumbers('25 thousand'), '25000');
      expect(normalizeSpokenNumbers('ទឹក 2 ម៉ឺន រៀល'), 'ទឹក 20000 រៀល');
    });

    test('written digits not before a size stay as they were', () {
      expect(normalizeSpokenNumbers('012 345 678'), '012 345 678');
      expect(normalizeSpokenNumbers('5 ប្រាំ'), '5 5');
      expect(normalizeSpokenNumbers('60,000 រៀល'), '60,000 រៀល');
      expect(normalizeSpokenNumbers('ទឹក ២ កេស'), 'ទឹក 2 កេស');
    });

    test('a unit stuck to the number words', () {
      expect(normalizeSpokenNumbers('ពីរម៉ឺនរៀល'), '20000 រៀល');
      expect(normalizeSpokenNumbers('ទឹក ពីរកេស'), 'ទឹក 2 កេស');
      expect(normalizeSpokenNumbers('ប្រាំដុល្លារ'), '5 ដុល្លារ');
      expect(normalizeSpokenNumbers('ពីរនាក់'), 'ពីរនាក់');
      expect(normalizeSpokenNumbers('មួយរៀល'), '1 រៀល');
      expect(normalizeSpokenNumbers('មួយកេស'), '1 កេស');
    });

    test('zero-width spaces between Khmer words', () {
      expect(normalizeSpokenNumbers('ពីរ\u200Bម៉ឺន'), '20000');
      expect(
        normalizeSpokenNumbers('ទឹក\u200Bពីរ\u200Bម៉ឺន\u200Bរៀល'),
        'ទឹក\u200B20000\u200Bរៀល',
      );
      expect(normalizeSpokenNumbers('សួស្តី\u200Bបង'), 'សួស្តី\u200Bបង');
    });

    test('shop speech: the last digit counts in the next size down', () {
      expect(normalizeSpokenNumbers('ពីរម៉ឺនប្រាំ'), '25000');
      expect(normalizeSpokenNumbers('ពីរ ម៉ឺន ប្រាំ'), '25000');
      expect(normalizeSpokenNumbers('បីម៉ឺនប្រាំមួយ'), '36000');
      expect(normalizeSpokenNumbers('ពាន់ប្រាំ'), '1500');
      expect(normalizeSpokenNumbers('មួយលានប្រាំ'), '1500000');
      expect(normalizeSpokenNumbers('ពីររយប្រាំ'), '205');
      expect(normalizeSpokenNumbers('two thousand five'), '2005');
    });

    test('half: កន្លះ', () {
      expect(normalizeSpokenNumbers('ពីរម៉ឺនកន្លះ'), '25000');
      expect(normalizeSpokenNumbers('ពាន់កន្លះ'), '1500');
      expect(normalizeSpokenNumbers('កន្លះ'), 'កន្លះ');
    });

    test('short tens', () {
      expect(normalizeSpokenNumbers('សាមប្រាំ'), '35');
      expect(normalizeSpokenNumbers('ហាប្រាំពាន់'), '55000');
      expect(normalizeSpokenNumbers('ហា'), 'ហា');
    });

    test('English "and" inside a number', () {
      expect(normalizeSpokenNumbers('two thousand and five'), '2005');
      expect(normalizeSpokenNumbers('rice and sugar'), 'rice and sugar');
      expect(normalizeSpokenNumbers('two and rice'), '2 and rice');
    });
  });

  group('forms from the research (THA paper, Wikipedia)', () {
    test('ប្រាំពិល is 7', () {
      expect(normalizeSpokenNumbers('ប្រាំពិល'), '7');
      expect(normalizeSpokenNumbers('ដប់ប្រាំពិល'), '17');
      expect(normalizeSpokenNumbers('ប្រាំពីរ'), '7');
    });

    test('spoken teens with ដណ្ដប់', () {
      expect(normalizeSpokenNumbers('ប្រាំដណ្ដប់'), '15');
      expect(normalizeSpokenNumbers('មួយដណ្តប់'), '11');
      expect(normalizeSpokenNumbers('ប្រាំដណ្ដប់ពាន់'), '15000');
      expect(normalizeSpokenNumbers('ដណ្ដប់'), 'ដណ្ដប់');
    });

    test('ចុច is the decimal point', () {
      expect(normalizeSpokenNumbers('មួយចុចប្រាំ'), '1.5');
      expect(normalizeSpokenNumbers('មួយចុចប្រាំម៉ឺន'), '15000');
      expect(normalizeSpokenNumbers('ពីរចុចប្រាំដុល្លារ'), '2.5 ដុល្លារ');
      expect(normalizeSpokenNumbers('ចុច'), 'ចុច');
      expect(normalizeSpokenNumbers('ពីរចុច'), 'ពីរចុច');
    });

    test('a bigger size multiplies what came before', () {
      expect(normalizeSpokenNumbers('មួយពាន់លាន'), '1000000000');
      expect(normalizeSpokenNumbers('មួយរយពាន់'), '100000');
      expect(normalizeSpokenNumbers('ដប់ម៉ឺន'), '100000');
      expect(normalizeSpokenNumbers('មួយម៉ឺនប្រាំពាន់'), '15000');
    });

    test('words that start like numbers stay words', () {
      expect(normalizeSpokenNumbers('ពីរោះ'), 'ពីរោះ');
      expect(normalizeSpokenNumbers('រយៈពេល'), 'រយៈពេល');
      expect(normalizeSpokenNumbers('មួយរយៈ'), 'មួយរយៈ');
      expect(normalizeSpokenNumbers('ដប់ភាគរយ'), '10 ភាគរយ');
    });
  });
}
