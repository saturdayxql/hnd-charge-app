import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/update_service.dart';

import 'update_test_support.dart';

void main() {
  late Directory directory;
  late FakeUpdatePlatform platform;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('henong-update-test-');
    platform = FakeUpdatePlatform(directory);
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  FakeUpdateTransport metadataTransport(
    Map<String, dynamic> latest, [
    Map<String, dynamic>? manifest,
  ]) => FakeUpdateTransport((uri, _) async {
    final json = uri == latestReleaseUri
        ? latest
        : (manifest ?? updateManifest());
    final bytes = utf8.encode(jsonEncode(json));
    return UpdateResponse(
      Stream.value(bytes),
      length: bytes.length,
      close: () {},
    );
  });

  test(
    'Stable release binds version code, asset size, checksum and download URL',
    () async {
      final transport = metadataTransport(latestRelease());
      final result = await GitHubUpdateService(
        platform: platform,
        transport: transport,
      ).check(installedApp);
      expect(result!.versionCode, 3);
      expect(result.notes, '新增设置与更新功能');
      expect(result.sizeBytes, 4);
      expect(result.downloadUri, testRelease().downloadUri);
      expect(result.sha256, 'a' * 64);
      expect(transport.calls.length, 2);
    },
  );

  test('Internal build number takes priority over display version', () async {
    final service = GitHubUpdateService(
      platform: platform,
      transport: metadataTransport(latestRelease(), updateManifest(code: 2)),
    );
    expect(await service.check(installedApp), isNull);
  });

  test(
    'Original published version without update.json reports current',
    () async {
      final service = GitHubUpdateService(
        platform: platform,
        transport: metadataTransport(
          latestRelease(tag: 'v1.0.0', manifest: false),
        ),
      );
      expect(await service.check(installedApp), isNull);
    },
  );

  test('Newer release missing integrity data cannot be downloaded', () async {
    final service = GitHubUpdateService(
      platform: platform,
      transport: metadataTransport(latestRelease(manifest: false)),
    );
    await expectLater(
      service.check(installedApp),
      throwsA(isA<UpdateException>()),
    );
  });

  for (final entry in <String, Map<String, dynamic>>{
    'invalid checksum': {...updateManifest(), 'sha256': 'invalid'},
    'wrong package': {...updateManifest(), 'packageName': 'com.example.other'},
    'wrong ABI': {...updateManifest(), 'abi': 'x86'},
    'wrong tag': {...updateManifest(), 'releaseTag': 'v2.0.0'},
  }.entries) {
    test('Reject ${entry.key}', () async {
      final service = GitHubUpdateService(
        platform: platform,
        transport: metadataTransport(latestRelease(), entry.value),
      );
      await expectLater(
        service.check(installedApp),
        throwsA(isA<UpdateException>()),
      );
    });
  }

  test(
    'Reject prerelease, mismatched asset size and external resource URL',
    () async {
      for (final latest in [
        latestRelease(prerelease: true),
        latestRelease(size: 9),
        {
          ...latestRelease(),
          'assets': [
            {
              'name': 'update.json',
              'browser_download_url': 'https://example.com/update.json',
            },
          ],
        },
      ]) {
        await expectLater(
          GitHubUpdateService(
            platform: platform,
            transport: metadataTransport(latest),
          ).check(installedApp),
          throwsA(isA<UpdateException>()),
        );
      }
      expect(
        isTrustedUpdateUri(Uri.parse('http://github.com/update.apk')),
        isFalse,
      );
      expect(
        isTrustedUpdateUri(
          Uri.parse('https://github.com.evil.test/update.apk'),
        ),
        isFalse,
      );
      expect(
        isTrustedUpdateUri(Uri.parse('https://user@github.com/update.apk')),
        isFalse,
      );
    },
  );

  test('Version comparison uses numeric components', () {
    expect(compareVersionNames('v1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersionNames('v1.1.0', '1.1.0'), 0);
    expect(
      () => compareVersionNames('latest', '1.0.0'),
      throwsA(isA<UpdateException>()),
    );
  });

  test(
    'Downloaded bytes are verified before promotion to installable APK',
    () async {
      final transport = FakeUpdateTransport(
        (_, _) async => UpdateResponse(
          Stream.fromIterable([
            [1, 2],
            [3, 4],
          ]),
          length: 4,
          close: () {},
        ),
      );
      final progress = <int>[];
      final token = UpdateCancellation();
      final path = await GitHubUpdateService(
        platform: platform,
        transport: transport,
      ).download(testRelease(), token, (received, _) => progress.add(received));
      expect(await File(path).readAsBytes(), [1, 2, 3, 4]);
      expect(platform.verified, 1);
      expect(platform.lastVerification!['sha256'], 'a' * 64);
      expect(progress.last, 4);
      expect(token.cancelled, isFalse);
      expect(await File('$path.download.apk').exists(), isFalse);
    },
  );

  test(
    'Checksum/signature rejection removes temporary APK and never promotes it',
    () async {
      platform.rejectVerification = true;
      final transport = FakeUpdateTransport(
        (_, _) async =>
            UpdateResponse(Stream.value([1, 2, 3, 4]), length: 4, close: () {}),
      );
      await expectLater(
        GitHubUpdateService(
          platform: platform,
          transport: transport,
        ).download(testRelease(), UpdateCancellation(), (_, _) {}),
        throwsA(isA<PlatformException>()),
      );
      expect(await directory.list().isEmpty, isTrue);
      expect(platform.installerOpened, 0);
    },
  );

  test('Truncated downloads and failed requests are retryable with no partial file', () async {
    for (final transport in [
      FakeUpdateTransport(
        (_, _) async =>
            UpdateResponse(Stream.value([1, 2]), length: -1, close: () {}),
      ),
      FakeUpdateTransport((_, _) async => throw TimeoutException('offline')),
    ]) {
      await expectLater(
        GitHubUpdateService(
          platform: platform,
          transport: transport,
        ).download(testRelease(), UpdateCancellation(), (_, _) {}),
        throwsA(anyOf(isA<UpdateException>(), isA<TimeoutException>())),
      );
      expect(await directory.list().isEmpty, isTrue);
    }
    expect(platform.verified, 0);
  });

  test('Cancellation terminates transfer, removes partial bytes, and skips verification', () async {
    final stream = StreamController<List<int>>();
    final firstProgress = Completer<void>();
    final transport = FakeUpdateTransport((_, cancellation) async {
      cancellation.onCancel(() {
        unawaited(stream.close());
      });
      return UpdateResponse(stream.stream, length: 4, close: () {});
    });
    final token = UpdateCancellation();
    final future = GitHubUpdateService(platform: platform, transport: transport)
        .download(testRelease(), token, (_, _) {
          if (!firstProgress.isCompleted) firstProgress.complete();
        });
    final assertion = expectLater(future, throwsA(isA<DownloadCancelled>()));
    stream.add([1, 2]);
    await firstProgress.future;
    token.cancel();
    await assertion;
    expect(await directory.list().isEmpty, isTrue);
    expect(platform.verified, 0);
  });
}
