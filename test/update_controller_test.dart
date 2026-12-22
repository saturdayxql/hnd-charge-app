import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/update_controller.dart';
import 'package:hnd_charge_app/update_service.dart';

import 'update_test_support.dart';

void main() {
  late Directory directory;
  late FakeUpdatePlatform platform;
  late FakeUpdateService service;
  late UpdateController controller;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'henong-controller-test-',
    );
    platform = FakeUpdatePlatform(directory);
    service = FakeUpdateService(platform);
    controller = UpdateController(platform: platform, service: service);
    await controller.initialize();
  });
  tearDown(() async {
    controller.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'Current, available and failed checks remain distinct and can retry',
    () async {
      service.available = null;
      await controller.check();
      expect(controller.phase, UpdatePhase.current);
      service.checkError = const UpdateException('访问失败');
      await controller.check();
      expect(controller.phase, UpdatePhase.failed);
      expect(controller.failureStage, 'check');
      service.checkError = null;
      service.available = testRelease();
      await controller.check();
      expect(controller.phase, UpdatePhase.available);
      expect(controller.installed!.versionCode, 2);
    },
  );

  test(
    'Cancel leaves a retryable state and cannot open an installer',
    () async {
      await controller.check();
      service.downloadGate = Completer<void>();
      final download = controller.download();
      expect(controller.phase, UpdatePhase.downloading);
      expect(controller.received, 2);
      controller.cancelDownload();
      await download;
      expect(controller.phase, UpdatePhase.cancelled);
      expect(controller.canInstall, isFalse);
      await controller.install();
      expect(platform.installerOpened, 0);
      service.downloadGate = null;
      await controller.download();
      expect(controller.phase, UpdatePhase.ready);
    },
  );

  test(
    'Cancellation wins over a late successful download completion',
    () async {
      await controller.check();
      service.downloadGate = Completer<void>();
      service.finishDespiteCancellation = true;
      final pending = controller.download();
      controller.cancelDownload();
      service.downloadGate!.complete();
      await pending;
      expect(controller.phase, UpdatePhase.cancelled);
      expect(controller.canInstall, isFalse);
      expect(platform.installerOpened, 0);
    },
  );

  test(
    'Failed download enables direct APK fallback and successful retry',
    () async {
      await controller.check();
      service.downloadError = const UpdateException('下载失败');
      await controller.download();
      expect(controller.phase, UpdatePhase.failed);
      await controller.openFallbackDownload();
      expect(platform.browserUrl, testRelease().downloadUri);
      expect(platform.browserUrl!.path, endsWith('app-arm64.apk'));
      service.downloadError = null;
      await controller.download();
      expect(controller.phase, UpdatePhase.ready);
      expect(await File('${controller.downloadedPath}.json').exists(), isTrue);
    },
  );

  test('Permission is requested only on install and resuming opens system confirmation', () async {
    platform.allowed = false;
    await controller.check();
    await controller.download();
    expect(platform.permissionOpened, 0);
    await controller.install();
    expect(controller.phase, UpdatePhase.permissionNeeded);
    expect(platform.permissionOpened, 1);
    expect(platform.installerOpened, 0);
    platform.allowed = true;
    await controller.resumeAfterPermission();
    expect(controller.phase, UpdatePhase.installerOpened);
    expect(platform.installerOpened, 1);
    expect(platform.verified, 2); // download + immediately before installer
    await controller.resumeAfterPermission();
    expect(platform.installerOpened, 1);
  });

  test('Permission denial keeps a verified APK without repeatedly reopening settings', () async {
    await controller.check();
    await controller.download();
    platform.allowed = false;
    await controller.install();
    await controller.resumeAfterPermission();
    expect(controller.phase, UpdatePhase.permissionNeeded);
    expect(controller.canInstall, isTrue);
    expect(platform.permissionOpened, 1);
    expect(platform.installerOpened, 0);
  });

  test('Install-time integrity rejection blocks the installer', () async {
    await controller.check();
    await controller.download();
    platform.rejectVerification = true;
    await controller.install();
    expect(controller.phase, UpdatePhase.failed);
    expect(controller.failureStage, 'install');
    expect(controller.canInstall, isFalse);
    expect(platform.installerOpened, 0);
  });

  test('Verified completed download survives process restart and is verified again', () async {
    await controller.check();
    await controller.download();
    final restored = UpdateController(platform: platform, service: service);
    await restored.initialize();
    expect(restored.phase, UpdatePhase.ready);
    expect(restored.release!.versionCode, 3);
    expect(platform.verified, 2);
    restored.dispose();
  });
}
