import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hnd_charge_app/update_platform.dart';
import 'package:hnd_charge_app/update_service.dart';

const installedApp = InstalledAppInfo(
  versionName: '1.0.0',
  versionCode: 2,
  sdkInt: 34,
  supportedAbis: ['arm64-v8a'],
);

Map<String, dynamic> updateManifest({int code = 3, int size = 4}) => {
  'schemaVersion': 1,
  'packageName': updatePackageName,
  'versionName': '1.1.0',
  'versionCode': code,
  'releaseTag': 'v1.1.0',
  'abi': 'arm64-v8a',
  'minSdk': 24,
  'apkName': 'app-arm64.apk',
  'sizeBytes': size,
  'sha256': 'a' * 64,
  'downloadUrl':
      'https://github.com/$updateRepository/releases/download/v1.1.0/app-arm64.apk',
  'notes': '修复地图，新增设置。',
};

UpdateRelease testRelease() => UpdateRelease.fromJson(updateManifest());

Map<String, dynamic> latestRelease({
  String tag = 'v1.1.0',
  bool manifest = true,
  int size = 4,
  bool prerelease = false,
}) => {
  'tag_name': tag,
  'draft': false,
  'prerelease': prerelease,
  'body': '新增设置与更新功能',
  'assets': [
    if (manifest)
      {
        'name': 'update.json',
        'size': 600,
        'browser_download_url':
            'https://github.com/$updateRepository/releases/download/$tag/update.json',
      },
    {
      'name': 'app-arm64.apk',
      'size': size,
      'browser_download_url':
          'https://github.com/$updateRepository/releases/download/$tag/app-arm64.apk',
    },
  ],
};

class FakeUpdatePlatform implements UpdatePlatform {
  FakeUpdatePlatform(this.directory);
  final Directory directory;
  InstalledAppInfo info = installedApp;
  bool allowed = true;
  bool rejectVerification = false;
  int verified = 0, installerOpened = 0, permissionOpened = 0;
  Uri? browserUrl;
  Map<String, Object>? lastVerification;
  @override
  Future<InstalledAppInfo> getInstalledApp() async => info;
  @override
  Future<String> getDownloadPath() async => '${directory.path}/update.apk';
  @override
  Future<void> verifyApk(String path, Map<String, Object> expected) async {
    verified++;
    lastVerification = expected;
    if (rejectVerification) {
      throw PlatformException(code: 'APK_VERIFY_FAILED', message: '完整性核验失败');
    }
    if (!await File(path).exists()) throw StateError('No downloaded APK');
  }

  @override
  Future<bool> canInstallPackages() async => allowed;
  @override
  Future<void> openInstallPermission() async {
    permissionOpened++;
  }

  @override
  Future<void> openInstaller(String path, Map<String, Object> expected) async {
    await verifyApk(path, expected);
    installerOpened++;
  }

  @override
  Future<void> openBrowser(Uri url) async {
    browserUrl = url;
  }
}

class FakeUpdateTransport implements UpdateTransport {
  FakeUpdateTransport(this.handler);
  final Future<UpdateResponse> Function(
    Uri uri,
    UpdateCancellation cancellation,
  )
  handler;
  final calls = <Uri>[];
  @override
  Future<UpdateResponse> open(Uri uri, UpdateCancellation cancellation) {
    calls.add(uri);
    return handler(uri, cancellation);
  }
}

class FakeUpdateService implements UpdateService {
  FakeUpdateService(this.platform);
  final FakeUpdatePlatform platform;
  UpdateRelease? available = testRelease();
  Object? checkError;
  Object? downloadError;
  Completer<void>? downloadGate;
  bool finishDespiteCancellation = false;
  int downloads = 0;
  @override
  Future<UpdateRelease?> check(InstalledAppInfo installed) async {
    if (checkError != null) throw checkError!;
    return available;
  }

  @override
  Future<String> download(
    UpdateRelease release,
    UpdateCancellation cancellation,
    void Function(int, int) onProgress,
  ) async {
    downloads++;
    onProgress(2, 4);
    if (downloadGate != null) {
      final remove = cancellation.onCancel(() {
        if (!finishDespiteCancellation && !downloadGate!.isCompleted) {
          downloadGate!.completeError(const DownloadCancelled());
        }
      });
      try {
        await downloadGate!.future;
      } finally {
        remove();
      }
    }
    if (!finishDespiteCancellation) cancellation.throwIfCancelled();
    if (downloadError != null) throw downloadError!;
    final path = await platform.getDownloadPath();
    await File(path).writeAsBytes([1, 2, 3, 4]);
    await platform.verifyApk(path, release.verification);
    return path;
  }
}
