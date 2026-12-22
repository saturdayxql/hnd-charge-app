import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'update_platform.dart';

const updateRepository = 'saturdayxql/hnd-charge-app';
final latestReleaseUri = Uri.https(
  'api.github.com',
  '/repos/$updateRepository/releases/latest',
);

class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

class UpdateCancellation {
  bool _cancelled = false;
  final _callbacks = <void Function()>[];
  bool get cancelled => _cancelled;
  void throwIfCancelled() {
    if (_cancelled) throw const DownloadCancelled();
  }

  void Function() onCancel(void Function() callback) {
    if (_cancelled) {
      callback();
    } else {
      _callbacks.add(callback);
    }
    return () => _callbacks.remove(callback);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final callback in List.of(_callbacks)) {
      callback();
    }
    _callbacks.clear();
  }
}

bool isTrustedUpdateUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    const {
      'api.github.com',
      'github.com',
      'release-assets.githubusercontent.com',
      'objects.githubusercontent.com',
      'github-releases.githubusercontent.com',
    }.contains(uri.host);

class UpdateResponse {
  UpdateResponse(this.body, {required this.length, required this.close});
  final Stream<List<int>> body;
  final int length;
  final void Function() close;
}

abstract interface class UpdateTransport {
  Future<UpdateResponse> open(Uri uri, UpdateCancellation cancellation);
}

class GitHubUpdateTransport implements UpdateTransport {
  @override
  Future<UpdateResponse> open(Uri uri, UpdateCancellation cancellation) async {
    var current = uri;
    for (var redirect = 0; redirect < 6; redirect++) {
      cancellation.throwIfCancelled();
      if (!isTrustedUpdateUri(current)) {
        throw const UpdateException('更新地址无效，请稍后重试');
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..autoUncompress = false;
      final unregister = cancellation.onCancel(() => client.close(force: true));
      void close() {
        unregister();
        client.close(force: true);
      }

      try {
        final request = await client
            .getUrl(current)
            .timeout(const Duration(seconds: 20));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, 'HenongCharge-App');
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/vnd.github+json, application/octet-stream',
        );
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        cancellation.throwIfCancelled();
        if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          if (location == null) throw const UpdateException('下载地址跳转异常');
          current = current.resolve(location);
          close();
          continue;
        }
        if (response.statusCode != HttpStatus.ok) {
          throw UpdateException(switch (response.statusCode) {
            403 || 429 => 'GitHub访问受限，请稍后重试',
            404 => '未找到正式发布版本或更新资源',
            _ => '服务器返回HTTP ${response.statusCode}，请稍后重试',
          });
        }
        return UpdateResponse(
          response,
          length: response.contentLength,
          close: close,
        );
      } catch (_) {
        close();
        cancellation.throwIfCancelled();
        rethrow;
      }
    }
    throw const UpdateException('更新地址跳转次数过多');
  }
}

class UpdateRelease {
  const UpdateRelease({
    required this.versionName,
    required this.versionCode,
    required this.notes,
    required this.apkName,
    required this.sizeBytes,
    required this.sha256,
    required this.downloadUri,
    required this.tag,
    required this.minSdk,
  });
  final String versionName;
  final int versionCode;
  final String notes;
  final String apkName;
  final int sizeBytes;
  final String sha256;
  final Uri downloadUri;
  final String tag;
  final int minSdk;

  Map<String, Object> get verification => {
    'sha256': sha256,
    'sizeBytes': sizeBytes,
    'versionCode': versionCode,
    'versionName': versionName,
  };

  Map<String, Object> toJson() => {
    'schemaVersion': 1,
    'packageName': updatePackageName,
    'versionName': versionName,
    'versionCode': versionCode,
    'notes': notes,
    'apkName': apkName,
    'sizeBytes': sizeBytes,
    'sha256': sha256,
    'downloadUrl': downloadUri.toString(),
    'releaseTag': tag,
    'minSdk': minSdk,
    'abi': 'arm64-v8a',
  };

  static UpdateRelease fromJson(Map<String, dynamic> data) {
    final version = data['versionName'];
    final code = data['versionCode'];
    final size = data['sizeBytes'];
    final hash = data['sha256'];
    final name = data['apkName'];
    final tag = data['releaseTag'];
    final minSdk = data['minSdk'];
    final url = Uri.tryParse(
      data['downloadUrl'] is String ? data['downloadUrl'] as String : '',
    );
    if (data['schemaVersion'] != 1 ||
        data['packageName'] != updatePackageName ||
        data['abi'] != 'arm64-v8a' ||
        version is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        code is! int ||
        code <= 0 ||
        size is! int ||
        size <= 0 ||
        size > 150000000 ||
        hash is! String ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash) ||
        name is! String ||
        !name.endsWith('.apk') ||
        name.contains('/') ||
        name.contains('\\') ||
        tag != 'v$version' ||
        minSdk is! int ||
        minSdk < 24 ||
        url == null ||
        !isReleaseAssetUri(url, tag as String, name)) {
      throw const UpdateException('更新校验信息无效，请联系维护者');
    }
    return UpdateRelease(
      versionName: version,
      versionCode: code,
      notes: data['notes'] is String ? data['notes'] as String : '',
      apkName: name,
      sizeBytes: size,
      sha256: hash.toLowerCase(),
      downloadUri: url,
      tag: tag,
      minSdk: minSdk,
    );
  }
}

bool isReleaseAssetUri(Uri uri, String tag, String name) =>
    isTrustedUpdateUri(uri) &&
    uri.host == 'github.com' &&
    uri.pathSegments.join('/') ==
        '$updateRepository/releases/download/$tag/$name' &&
    uri.query.isEmpty &&
    uri.fragment.isEmpty;

int compareVersionNames(String a, String b) {
  List<int> parts(String value) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(value);
    if (match == null) throw const UpdateException('版本号格式异常');
    return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  final left = parts(a), right = parts(b);
  for (var i = 0; i < 3; i++) {
    final order = left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return 0;
}

abstract interface class UpdateService {
  Future<UpdateRelease?> check(InstalledAppInfo installed);
  Future<String> download(
    UpdateRelease release,
    UpdateCancellation cancellation,
    void Function(int received, int total) onProgress,
  );
}

class GitHubUpdateService implements UpdateService {
  GitHubUpdateService({required this.platform, UpdateTransport? transport})
    : transport = transport ?? GitHubUpdateTransport();
  final UpdatePlatform platform;
  final UpdateTransport transport;

  Future<Map<String, dynamic>> _json(Uri uri) async {
    final cancellation = UpdateCancellation();
    UpdateResponse? response;
    try {
      return await (() async {
        response = await transport.open(uri, cancellation);
        final bytes = <int>[];
        await for (final chunk in response!.body.timeout(
          const Duration(seconds: 15),
        )) {
          bytes.addAll(chunk);
          if (bytes.length > 1048576) throw const UpdateException('更新信息过大');
        }
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map<String, dynamic>) {
          throw const UpdateException('更新信息格式异常');
        }
        return decoded;
      })().timeout(const Duration(seconds: 30));
    } finally {
      cancellation.cancel();
      response?.close();
    }
  }

  Map<String, dynamic>? _asset(Map<String, dynamic> release, String name) {
    final assets = release['assets'];
    if (assets is! List) throw const UpdateException('发布资源列表异常');
    final matches = assets
        .whereType<Map<String, dynamic>>()
        .where((a) => a['name'] == name)
        .toList();
    if (matches.length > 1) throw const UpdateException('发布资源名称重复');
    return matches.isEmpty ? null : matches.single;
  }

  Uri _assetUrl(Map<String, dynamic> asset, String tag) {
    final uri = Uri.tryParse(asset['browser_download_url']?.toString() ?? '');
    if (uri == null ||
        asset['name'] is! String ||
        !isReleaseAssetUri(uri, tag, asset['name'] as String)) {
      throw const UpdateException('发布资源地址异常');
    }
    return uri;
  }

  @override
  Future<UpdateRelease?> check(InstalledAppInfo installed) async {
    final release = await _json(latestReleaseUri);
    if (release['draft'] != false ||
        release['prerelease'] != false ||
        release['tag_name'] is! String) {
      throw const UpdateException('未找到有效的正式发布版本');
    }
    final tag = release['tag_name'] as String;
    final asset = _asset(release, 'update.json');
    if (asset == null) {
      // The original v1.0.0 Release predates the update manifest. It cannot be
      // downloaded in-app; an equal/older version can still be reported correctly.
      if (compareVersionNames(tag, installed.versionName) <= 0) return null;
      throw const UpdateException('新版本尚未提供完整性校验信息，请联系维护者');
    }
    final data = await _json(_assetUrl(asset, tag));
    final candidate = UpdateRelease.fromJson({
      ...data,
      'downloadUrl': _assetUrl(
        _asset(release, data['apkName']?.toString() ?? '') ??
            (throw const UpdateException('未找到对应的APK资源')),
        tag,
      ).toString(),
      'notes': release['body'] is String ? release['body'] : '',
    });
    if (candidate.tag != tag) throw const UpdateException('发布标签与更新信息不一致');
    final apk = _asset(release, candidate.apkName)!;
    if (apk['size'] != candidate.sizeBytes) {
      throw const UpdateException('APK大小与校验信息不一致');
    }
    if (candidate.versionCode <= installed.versionCode) return null;
    if (installed.packageName != updatePackageName ||
        installed.sdkInt < candidate.minSdk ||
        !installed.supportedAbis.contains('arm64-v8a')) {
      throw const UpdateException('新版本不支持当前设备或Android版本');
    }
    return candidate;
  }

  @override
  Future<String> download(
    UpdateRelease release,
    UpdateCancellation cancellation,
    void Function(int received, int total) onProgress,
  ) async {
    final finalPath = await platform.getDownloadPath();
    final file = File('$finalPath.download.apk');
    UpdateResponse? response;
    IOSink? sink;
    var completed = false;
    try {
      return await (() async {
        cancellation.throwIfCancelled();
        await file.parent.create(recursive: true);
        response = await transport.open(release.downloadUri, cancellation);
        cancellation.throwIfCancelled();
        if (response!.length >= 0 && response!.length != release.sizeBytes) {
          throw const UpdateException('下载文件大小与发布信息不一致');
        }
        sink = file.openWrite();
        var received = 0;
        var lastReported = DateTime.fromMillisecondsSinceEpoch(0);
        await for (final chunk in response!.body.timeout(
          const Duration(seconds: 30),
        )) {
          cancellation.throwIfCancelled();
          received += chunk.length;
          if (received > release.sizeBytes) {
            throw const UpdateException('下载文件超过预期大小');
          }
          sink!.add(chunk);
          // Bound buffering while keeping progress updates below frame frequency.
          await sink!.flush();
          final now = DateTime.now();
          if (received == release.sizeBytes ||
              now.difference(lastReported).inMilliseconds >= 100) {
            onProgress(received, release.sizeBytes);
            lastReported = now;
          }
        }
        await sink!.close();
        sink = null;
        cancellation.throwIfCancelled();
        if (received != release.sizeBytes) {
          throw const UpdateException('下载未完成，请重试');
        }
        // Android verifies SHA256, package, newer version, and the signing key.
        await platform.verifyApk(file.path, release.verification);
        cancellation.throwIfCancelled();
        final target = File(finalPath);
        if (await target.exists()) await target.delete();
        await file.rename(finalPath);
        completed = true;
        return finalPath;
      })().timeout(const Duration(minutes: 10));
    } catch (_) {
      cancellation.throwIfCancelled();
      rethrow;
    } finally {
      if (!completed) cancellation.cancel();
      response?.close();
      await sink?.close();
      if (await file.exists()) await file.delete();
    }
  }
}

String updateErrorMessage(Object error) => switch (error) {
  UpdateException() => error.message,
  TimeoutException() => '连接超时，请检查网络后重试',
  HandshakeException() => '安全连接验证失败，请检查网络或稍后重试',
  SocketException() || HttpException() => '无法连接下载服务，请检查网络后重试',
  FileSystemException() => '无法保存更新文件，请检查可用空间后重试',
  FormatException() => '更新信息无法解析，请稍后重试',
  _ => '操作失败，请稍后重试',
};
