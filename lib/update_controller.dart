import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'update_platform.dart';
import 'update_service.dart';

enum UpdatePhase {
  idle,
  initializing,
  checking,
  current,
  available,
  downloading,
  cancelling,
  cancelled,
  ready,
  permissionNeeded,
  openingInstaller,
  installerOpened,
  failed,
}

class UpdateController extends ChangeNotifier {
  UpdateController({required this.platform, UpdateService? service})
    : service = service ?? GitHubUpdateService(platform: platform);
  final UpdatePlatform platform;
  final UpdateService service;
  InstalledAppInfo? installed;
  UpdateRelease? release;
  UpdatePhase phase = UpdatePhase.idle;
  String? error;
  String? failureStage;
  String? downloadedPath;
  int received = 0;
  bool _closed = false;
  bool _awaitingPermission = false;
  UpdateCancellation? _cancellation;

  bool get busy => const {
    UpdatePhase.initializing,
    UpdatePhase.checking,
    UpdatePhase.downloading,
    UpdatePhase.cancelling,
    UpdatePhase.openingInstaller,
  }.contains(phase);
  bool get canInstall => downloadedPath != null && !busy;

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void _fail(Object exception, String stage) {
    if (_closed) return;
    if (exception is PlatformException &&
        exception.code == 'APK_VERIFY_FAILED') {
      downloadedPath = null;
    }
    error = exception is PlatformException
        ? (exception.message ?? '无法完成系统操作，请重试')
        : updateErrorMessage(exception);
    failureStage = stage;
    phase = UpdatePhase.failed;
    _notify();
  }

  Future<void> initialize() async {
    if (busy || _closed || installed != null) return;
    phase = UpdatePhase.initializing;
    error = null;
    _notify();
    try {
      final info = await platform.getInstalledApp();
      if (_closed) return;
      installed = info;
      // Keep a completed, verified download across a process restart. Failed or
      // interrupted downloads never get a persisted completion record.
      try {
        final path = await platform.getDownloadPath();
        final metadata = File('$path.json');
        if (await metadata.exists() && await metadata.length() <= 1048576) {
          final saved = UpdateRelease.fromJson(
            jsonDecode(await metadata.readAsString()) as Map<String, dynamic>,
          );
          if (saved.versionCode > info.versionCode &&
              saved.minSdk <= info.sdkInt &&
              info.supportedAbis.contains('arm64-v8a') &&
              await File(path).exists()) {
            await platform.verifyApk(path, saved.verification);
            if (_closed) return;
            release = saved;
            downloadedPath = path;
            phase = UpdatePhase.ready;
          }
        }
      } catch (_) {
        // A missing/stale cache must not prevent checking for a fresh release.
      }
      if (phase == UpdatePhase.initializing) phase = UpdatePhase.idle;
      _notify();
    } catch (exception) {
      _fail(exception, 'initialize');
    }
  }

  Future<void> check() async {
    if (busy || _closed) return;
    if (installed == null) {
      await initialize();
      if (installed == null || _closed) return;
    }
    _awaitingPermission = false;
    phase = UpdatePhase.checking;
    error = null;
    failureStage = null;
    _notify();
    try {
      final result = await service.check(installed!);
      if (_closed) return;
      final keepDownload = result != null && release?.sha256 == result.sha256;
      release = result;
      if (!keepDownload) downloadedPath = null;
      phase = result == null
          ? UpdatePhase.current
          : downloadedPath != null
          ? UpdatePhase.ready
          : UpdatePhase.available;
      _notify();
    } catch (exception) {
      _fail(exception, 'check');
    }
  }

  Future<void> download() async {
    if (busy || release == null || _closed) return;
    final candidate = release!;
    final cancellation = UpdateCancellation();
    _cancellation = cancellation;
    _awaitingPermission = false;
    downloadedPath = null;
    phase = UpdatePhase.downloading;
    error = null;
    failureStage = null;
    received = 0;
    _notify();
    try {
      final path = await service.download(candidate, cancellation, (count, _) {
        if (_closed || cancellation.cancelled) return;
        received = count;
        _notify();
      });
      if (_closed) return;
      if (cancellation.cancelled) {
        phase = UpdatePhase.cancelled;
        _notify();
        return;
      }
      final metadata = File('$path.json');
      await metadata.writeAsString(jsonEncode(candidate.toJson()), flush: true);
      if (cancellation.cancelled) {
        await metadata.delete();
        throw const DownloadCancelled();
      }
      if (_closed) return;
      downloadedPath = path;
      phase = UpdatePhase.ready;
      _notify();
    } on DownloadCancelled {
      if (!_closed) {
        phase = UpdatePhase.cancelled;
        _notify();
      }
    } catch (exception) {
      _fail(exception, 'download');
    } finally {
      _cancellation = null;
    }
  }

  void cancelDownload() {
    if (phase != UpdatePhase.downloading) return;
    phase = UpdatePhase.cancelling;
    _notify();
    _cancellation?.cancel();
  }

  Future<void> install() async {
    if (!canInstall || release == null || _closed) return;
    phase = UpdatePhase.openingInstaller;
    error = null;
    failureStage = null;
    _notify();
    try {
      if (!await platform.canInstallPackages()) {
        if (_closed) return;
        _awaitingPermission = true;
        phase = UpdatePhase.permissionNeeded;
        _notify();
        await platform.openInstallPermission();
        return;
      }
      await _openInstaller();
    } catch (exception) {
      _awaitingPermission = false;
      _fail(exception, 'install');
    }
  }

  Future<void> resumeAfterPermission() async {
    if (!_awaitingPermission || _closed) return;
    _awaitingPermission = false;
    phase = UpdatePhase.openingInstaller;
    _notify();
    try {
      if (await platform.canInstallPackages()) {
        await _openInstaller();
      } else if (!_closed) {
        phase = UpdatePhase.permissionNeeded;
        _notify();
      }
    } catch (exception) {
      _fail(exception, 'install');
    }
  }

  Future<void> _openInstaller() async {
    if (_closed) return;
    // Native code repeats every verification immediately before granting a
    // read-only content URI to the Android installer.
    await platform.openInstaller(downloadedPath!, release!.verification);
    if (_closed) return;
    phase = UpdatePhase.installerOpened;
    _notify();
  }

  Future<void> openFallbackDownload() async {
    if (release == null || busy || _closed) return;
    try {
      await platform.openBrowser(release!.downloadUri);
    } catch (exception) {
      _fail(exception, 'browser');
    }
  }

  @override
  void dispose() {
    _closed = true;
    _cancellation?.cancel();
    super.dispose();
  }
}
