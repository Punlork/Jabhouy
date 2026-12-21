import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy_net/jabhouy_net.dart';

class _Device extends AssistantDevice {
  _Device(this.answer);

  final AssistantSupport answer;

  @override
  Future<AssistantSupport> support() async => answer;
}

class _Connectivity extends ConnectivityService {
  _Connectivity({required this.wifi, bool? online}) : online = online ?? wifi;

  final bool wifi;
  final bool online;

  @override
  Future<bool> get isOnWifi async => wifi;

  @override
  Future<bool> get isOnline async => online;
}

void main() {
  test('an old or small phone never shows the button', () async {
    final controller = AssistantController(
      _Device(AssistantSupport.oldAndroid),
      _Connectivity(wifi: true),
      isInstalled: () async => true,
    );
    expect(controller.showButton, isFalse);
    await controller.check();
    expect(controller.status, AssistantModelStatus.unsupported);
    expect(controller.showButton, isFalse);
  });

  test(
    'a supported phone without the model shows the button for setup',
    () async {
      final controller = AssistantController(
        _Device(AssistantSupport.supported),
        _Connectivity(wifi: true),
        isInstalled: () async => false,
      );
      await controller.check();
      expect(controller.status, AssistantModelStatus.notInstalled);
      expect(controller.showButton, isTrue);
    },
  );

  test('with no internet the download does not start', () async {
    var installs = 0;
    final controller = AssistantController(
      _Device(AssistantSupport.supported),
      _Connectivity(wifi: false),
      isInstalled: () async => false,
      install: ({required onProgress}) async => installs++,
    );
    await controller.check();
    expect(await controller.network(), AssistantNetwork.offline);
    expect(await controller.download(), isFalse);
    expect(installs, 0);
    expect(controller.status, AssistantModelStatus.notInstalled);
  });

  test('on mobile data it downloads too', () async {
    var installs = 0;
    final controller = AssistantController(
      _Device(AssistantSupport.supported),
      _Connectivity(wifi: false, online: true),
      isInstalled: () async => false,
      install: ({required onProgress}) async => installs++,
    );
    await controller.check();
    expect(await controller.network(), AssistantNetwork.mobileData);
    expect(await controller.download(), isTrue);
    expect(installs, 1);
    expect(controller.status, AssistantModelStatus.ready);
  });

  test('on Wi-Fi it downloads with progress, then is ready', () async {
    final seen = <int>[];
    final controller = AssistantController(
      _Device(AssistantSupport.supported),
      _Connectivity(wifi: true),
      isInstalled: () async => false,
      install: ({required onProgress}) async {
        onProgress(40);
        onProgress(100);
      },
    )..addListener(() => seen.add(0));
    await controller.check();
    expect(await controller.download(), isTrue);
    expect(controller.status, AssistantModelStatus.ready);
    expect(controller.percent, 100);
    expect(seen, isNotEmpty);
  });

  test('a failed download can be tried again', () async {
    final controller = AssistantController(
      _Device(AssistantSupport.supported),
      _Connectivity(wifi: true),
      isInstalled: () async => false,
      install: ({required onProgress}) async => throw Exception('network'),
    );
    await controller.check();
    await controller.download();
    expect(controller.status, AssistantModelStatus.failed);
    expect(controller.showButton, isTrue);
  });
}
