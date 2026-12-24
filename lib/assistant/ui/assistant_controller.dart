import 'package:flutter/foundation.dart';
import 'package:jabhouy/assistant/data/assistant_device.dart';
import 'package:jabhouy/assistant/data/on_device_model.dart';
import 'package:jabhouy_net/jabhouy_net.dart';

enum AssistantModelStatus {
  checking,
  unsupported,
  notInstalled,
  downloading,
  ready,
  failed,
}

/// How the phone is online now: the setup sheet asks first on mobile data.
enum AssistantNetwork { wifi, mobileData, offline }

/// Whether the on-phone model can run, is downloaded, or is downloading.
/// One per app, so the centre button and the setup sheet agree.
class AssistantController extends ChangeNotifier {
  AssistantController(
    this._device,
    this._connectivity, {
    Future<bool> Function()? isInstalled,
    Future<void> Function({required void Function(int) onProgress})? install,
    this.serverUrl,
  }) : _isInstalled = isInstalled ?? OnDeviceModel.isInstalled,
       _install = install ?? _defaultInstall;

  /// The assistant server to use instead of an on-phone model; null when
  /// `ASSISTANT_URL` is not set.
  final Uri? serverUrl;

  final AssistantDevice _device;
  final ConnectivityService _connectivity;
  final Future<bool> Function() _isInstalled;
  final Future<void> Function({required void Function(int) onProgress})
  _install;

  static Future<void> _defaultInstall({
    required void Function(int) onProgress,
  }) => OnDeviceModel.install(onProgress: onProgress);

  AssistantModelStatus _status = AssistantModelStatus.checking;
  AssistantSupport? _support;
  int _percent = 0;

  AssistantModelStatus get status => _status;
  AssistantSupport? get support => _support;
  int get percent => _percent;

  /// Hidden until known, and on phones that cannot run the model.
  bool get showButton =>
      _status != AssistantModelStatus.checking &&
      _status != AssistantModelStatus.unsupported;

  Future<void> check() async {
    if (serverUrl != null) {
      _set(AssistantModelStatus.ready);
      return;
    }
    _support = await _device.support();
    if (_support != AssistantSupport.supported) {
      _set(AssistantModelStatus.unsupported);
      return;
    }
    if (_status == AssistantModelStatus.downloading) return;
    try {
      _set(
        await _isInstalled()
            ? AssistantModelStatus.ready
            : AssistantModelStatus.notInstalled,
      );
    } on Exception {
      _set(AssistantModelStatus.notInstalled);
    }
  }

  Future<AssistantNetwork> network() async {
    if (await _connectivity.isOnWifi) return AssistantNetwork.wifi;
    return await _connectivity.isOnline
        ? AssistantNetwork.mobileData
        : AssistantNetwork.offline;
  }

  /// Starts the download on any connection; the setup sheet warns about the
  /// size first on mobile data. False when there is no internet.
  Future<bool> download() async {
    if (_status == AssistantModelStatus.downloading) return true;
    if (await network() == AssistantNetwork.offline) return false;
    _percent = 0;
    _set(AssistantModelStatus.downloading);
    try {
      await _install(
        onProgress: (p) {
          _percent = p;
          notifyListeners();
        },
      );
      _set(AssistantModelStatus.ready);
    } on Exception {
      _set(AssistantModelStatus.failed);
    }
    return true;
  }

  void _set(AssistantModelStatus status) {
    _status = status;
    notifyListeners();
  }
}
