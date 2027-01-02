import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/app/voice/app_voice_scope.dart';
import 'package:jabhouy/app/voice/field_speech_service.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Credits extends Mock implements CreditRepository {}

class _Items extends Mock implements ItemRepository {}

class _Phone implements SpeechService {
  final locales = <String>[];
  int stops = 0;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) async {
    locales.add(localeId);
    return true;
  }

  @override
  Future<void> stop({bool discard = false}) async => stops++;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const voice = MethodChannel('jabhouy/voice');
  const models = MethodChannel('jabhouy/offline_voice');
  final calls = <String>[];
  var onPhone = false;

  setUp(() {
    calls.clear();
    onPhone = false;
    binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(voice, (call) async {
        calls.add(call.method);
        return call.method == 'start' ? true : null;
      })
      ..setMockMethodCallHandler(models, (call) async {
        calls.add('model ${call.method}');
        return switch (call.method) {
          'runs' => true,
          'ready' => onPhone,
          'download' => onPhone = true,
          _ => null,
        };
      });
  });

  tearDown(() async {
    binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(voice, null)
      ..setMockMethodCallHandler(models, null);
    await getIt.reset();
  });

  Future<void> start(SpeechService service, String locale) => service.start(
    localeId: locale,
    onText: (_) {},
    onLevel: (_) {},
    onStopped: () {},
  );

  test('TinyASR for Khmer once it is there; else the phone', () async {
    final phone = _Phone();
    final language = VoiceLanguage();
    var ready = false;
    var learned = 0;
    final service = FieldSpeechService(
      phone: phone,
      tiny: LiveSpeechService(
        hear: (_, {required first}) async => '',
        finish: () async => '',
        forget: () async {},
      ),
      language: language,
      tinyReady: () => ready,
      learnNames: () async => learned++,
    )..touch();
    await start(service, VoiceLanguage.khmer);
    expect(phone.locales, [VoiceLanguage.khmer]);
    expect(calls, isEmpty, reason: 'not its microphone');
    expect(service.hasSound, isFalse);
    await service.stop();
    expect(phone.stops, 1);

    ready = true;
    service.touch();
    await start(service, VoiceLanguage.khmer);
    expect(calls, ['touch', 'start']);
    expect(service.hasSound, isTrue);
    expect(learned, 1);
    await service.stop(discard: true);
    expect(calls.last, 'cancel');

    await start(service, VoiceLanguage.english);
    expect(phone.locales.last, VoiceLanguage.english);
    expect(service.hasSound, isFalse);
  });

  test('numbers of both engines', () {
    expect(writeFieldNumbers('ពូសំ 15,00 រៀល'), contains('15,000'));
    expect(writeFieldNumbers('15,00'), contains('15,000'));
    expect(writeFieldNumbers('Coca 15,00'), 'Coca 15,00');
  });

  testWidgets('a model on the phone is loaded before the first tap', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    onPhone = true;
    getIt
      ..registerSingleton<FeatureFlags>(
        const FixedFeatureFlags({Feature.voiceInput, Feature.tinyMic}),
      )
      ..registerSingleton(VoiceLanguage());
    await tester.pumpWidget(const AppVoiceScope(child: SizedBox()));
    await tester.pump();
    expect(calls, isNot(contains('model load')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(calls, contains('model load'));
    await OfflineVoice.instance.remove(OfflineModel.tiny);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the first tap offers the model, once; then TinyASR listens', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    final credits = _Credits();
    final items = _Items();
    when(credits.watchCustomers).thenAnswer((_) => Stream.value(const []));
    when(items.watchRecentItems).thenAnswer((_) => Stream.value(const []));
    when(items.watchItems).thenAnswer((_) => Stream.value(const []));
    getIt
      ..registerSingleton<CreditRepository>(credits)
      ..registerSingleton<ItemRepository>(items)
      ..registerSingleton<FeatureFlags>(
        const FixedFeatureFlags({Feature.voiceInput, Feature.tinyMic}),
      )
      ..registerSingleton(VoiceLanguage())
      ..registerSingleton(await SharedPreferences.getInstance());
    final field = TextEditingController();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => AppVoiceScope(child: child!),
        home: Scaffold(
          body: TextField(
            controller: field,
            decoration: InputDecoration(
              suffixIcon: MicButton(fieldLabel: 'Name', controller: field),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Khmer voice typing'), findsOneWidget);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);
    await tester.tap(find.text('Download 32 MB'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Remove TinyASR'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('start')), reason: 'not by surprise');

    await tester.tap(find.byIcon(Icons.mic_none_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.text('Khmer voice typing'), findsNothing);
    expect(calls, containsAllInOrder(['touch', 'start']));
    expect(find.text('Hear myself'), findsOneWidget, reason: 'the bar');

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  });
}
