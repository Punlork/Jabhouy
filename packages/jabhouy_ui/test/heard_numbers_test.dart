import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_ui/src/voice/heard_numbers.dart';

void main() {
  void all(Map<String, String> lines) {
    for (final MapEntry(key: heard, value: written) in lines.entries) {
      expect(writeHeardNumbers(heard), written, reason: heard);
    }
  }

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
      'មួយ': 'មួយ',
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
