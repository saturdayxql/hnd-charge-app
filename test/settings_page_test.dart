import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/app_settings.dart';
import 'package:hnd_charge_app/main.dart';
import 'package:hnd_charge_app/settings_page.dart';
import 'package:hnd_charge_app/station_config.dart';
import 'package:hnd_charge_app/station_service.dart';
import 'package:hnd_charge_app/update_controller.dart';
import 'package:hnd_charge_app/update_page.dart';
import 'package:hnd_charge_app/update_platform.dart';
import 'package:hnd_charge_app/update_service.dart';

import 'update_test_support.dart';

void main() {
  testWidgets('Settings entry returns without restarting station queries', (
    tester,
  ) async {
    final calls = <String>[];
    var openedProject = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      AppSettings.channel,
      (call) async {
        if (call.method == 'openProject') openedProject = true;
        return null;
      },
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      AndroidUpdatePlatform.channel,
      (call) async => throw PlatformException(code: 'NO_APP_INFO'),
    );
    addTearDown(() {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AppSettings.channel, null);
      messenger.setMockMethodCallHandler(AndroidUpdatePlatform.channel, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: StationPage(
          loader: (code) async {
            calls.add(code);
            return [const PortInfo(0, 1)];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    double top(String label) => tester.getTopLeft(find.text(label)).dy;
    expect(top('充电区域'), lessThan(top('项目地址')));
    expect(top('项目地址'), lessThan(top('关于应用')));
    expect(top('关于应用'), lessThan(top('检查更新')));
    await tester.tap(find.text('项目地址'));
    await tester.pumpAndSettle();
    expect(openedProject, isTrue);
    await tester.tap(find.text('关于应用'));
    await tester.pumpAndSettle();
    expect(find.textContaining('非学校官方应用'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePage), findsOneWidget);
    expect(find.textContaining('检查失败'), findsOneWidget);
    expect(calls.length, 20);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-charge')));
    await tester.pumpAndSettle();
    expect(calls.length, 20);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Region order and visibility persist and protect the last area', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? stored;
    messenger.setMockMethodCallHandler(AppSettings.channel, (call) async {
      if (call.method == 'getAreas') return stored;
      if (call.method == 'saveAreas') stored = call.arguments as String;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(AppSettings.channel, null),
    );
    final calls = <String>[];
    Widget app() => MaterialApp(
      home: StationPage(
        loader: (code) async {
          calls.add(code);
          return [const PortInfo(1, 1)];
        },
      ),
    );
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap('nav-settings');
    await tap('move-up-兰亭');
    await tap('show-area-创新大厦旁');
    expect(calls.skip(20), lantingStations.map((station) => station.code));
    await tap('nav-charge');
    expect(find.byKey(const ValueKey('area-创新大厦旁')), findsNothing);
    expect(find.byType(TabBar), findsOneWidget);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('area-兰亭'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('area-二餐'))).dx),
    );
    await tap('nav-settings');
    await tap('show-area-二餐');
    await tap('show-area-行政楼');
    expect(find.text('至少保留一个区域'), findsOneWidget);
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('show-area-兰亭')))
          .onChanged,
      isNull,
    );
    expect((jsonDecode(stored!) as List).first['name'], '兰亭');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    calls.clear();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(calls, lantingStations.map((station) => station.code));
    expect(find.byKey(const ValueKey('area-兰亭')), findsOneWidget);
    expect(find.byKey(const ValueKey('area-二餐')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings options stay reachable on a narrow screen with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        AppSettings.channel,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(AppSettings.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 700),
              textScaler: TextScaler.linear(2),
            ),
            child: StationPage(loader: (_) async => [const PortInfo(1, 1)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-settings')));
      await tester.pumpAndSettle();
      final update = find.text('检查更新');
      await tester.ensureVisible(update);
      await tester.pumpAndSettle();
      expect(update.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'Settings exposes failure, retry and new release at text scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final directory = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('henong-settings-test-'),
        ))!;
        final platform = FakeUpdatePlatform(directory);
        final service = FakeUpdateService(platform)
          ..checkError = const UpdateException('网络超时');
        final updates = UpdateController(platform: platform, service: service);
        await tester.runAsync(updates.initialize);
        addTearDown(() async {
          updates.dispose();
          await directory.delete(recursive: true);
        });
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: UpdatePage(updates: updates),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('检查失败：网络超时'), findsOneWidget);
        service.checkError = null;
        await tester.tap(find.byKey(const Key('check-update')));
        await tester.pumpAndSettle();
        expect(find.text('发现新版本 1.1.0'), findsOneWidget);
        expect(find.textContaining('APK大小'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('download-or-install-update')),
          160,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('settings-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('下载更新'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
