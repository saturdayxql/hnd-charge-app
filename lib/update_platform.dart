import 'package:flutter/services.dart';

const updatePackageName = 'io.github.saturdayxql.henongcharge';

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    required this.sdkInt,
    required this.supportedAbis,
    this.packageName = updatePackageName,
  });
  final String packageName;
  final String versionName;
  final int versionCode;
  final int sdkInt;
  final List<String> supportedAbis;
}

abstract interface class UpdatePlatform {
  Future<InstalledAppInfo> getInstalledApp();
  Future<String> getDownloadPath();
  Future<void> verifyApk(String path, Map<String, Object> expected);
  Future<bool> canInstallPackages();
  Future<void> openInstallPermission();
  Future<void> openInstaller(String path, Map<String, Object> expected);
  Future<void> openBrowser(Uri url);
}

class AndroidUpdatePlatform implements UpdatePlatform {
  static const channel = MethodChannel('henongcharge/app_update');

  @override
  Future<InstalledAppInfo> getInstalledApp() async {
    final info = (await channel.invokeMapMethod<String, dynamic>(
      'getAppInfo',
    ))!;
    return InstalledAppInfo(
      packageName: info['packageName'] as String,
      versionName: info['versionName'] as String,
      versionCode: info['versionCode'] as int,
      sdkInt: info['sdkInt'] as int,
      supportedAbis: (info['supportedAbis'] as List).cast<String>(),
    );
  }

  @override
  Future<String> getDownloadPath() async =>
      (await channel.invokeMethod<String>('getDownloadPath'))!;

  @override
  Future<void> verifyApk(String path, Map<String, Object> expected) =>
      channel.invokeMethod<void>('verifyApk', {...expected, 'path': path});

  @override
  Future<bool> canInstallPackages() async =>
      (await channel.invokeMethod<bool>('canInstallPackages'))!;

  @override
  Future<void> openInstallPermission() =>
      channel.invokeMethod<void>('openInstallPermission');

  @override
  Future<void> openInstaller(String path, Map<String, Object> expected) =>
      channel.invokeMethod<void>('openInstaller', {...expected, 'path': path});

  @override
  Future<void> openBrowser(Uri url) =>
      channel.invokeMethod<void>('openBrowser', {'url': url.toString()});
}
