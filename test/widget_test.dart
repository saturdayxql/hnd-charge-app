import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/main.dart';
import 'package:hnd_charge_app/station_card.dart';
import 'package:hnd_charge_app/area_controller.dart';
import 'package:hnd_charge_app/station_config.dart';
import 'package:hnd_charge_app/station_service.dart';
import 'package:hnd_charge_app/summary_header.dart';

import 'app_test_support.dart';

void main() {
  mockDefaultAreaSettings();
  test('Parser retains actual numbers and rejects invalid data', () {
    expect(
      parsePorts({
        'code': 200,
        'data': [
          {'num': 8, 'state': 3},
          {'num': 2, 'state': 99},
        ],
      }).map((p) => p.number),
      [2, 8],
    );
    expect(
      () => parsePorts({'code': 200, 'data': []}),
      throwsA(isA<StationException>()),
    );
    expect(
      () => parsePorts({'code': 500, 'msg': '设备不在线'}),
      throwsA(isA<StationException>()),
    );
  });
  testWidgets('Charge page loads 20 devices and scrolls to the last card', (
    tester,
  ) async {
    final calls = <String>[];
    final ready = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: StationPage(
          loader: (code) async {
            calls.add(code);
            await ready.future;
            return List.generate(10, (i) => PortInfo(i + 1, i == 0 ? 1 : 2));
          },
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('refresh-all')))
          .onPressed,
      isNull,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    ready.complete();
    await tester.pumpAndSettle();
    expect(calls.length, 20);
    expect(find.textContaining('20/20 台查询成功 · '), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.scrollUntilVisible(
      find.text('20号桩'),
      600,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('station-list')),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 30,
    );
    await tester.tap(find.text('20号桩'));
    await tester.pumpAndSettle();
    expect(find.text('设备编号：2TH00016905'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pull and button refresh only the current area', (tester) async {
    final calls = <String>[];
    Completer<void>? pending;
    await tester.pumpWidget(
      MaterialApp(
        home: StationPage(
          loader: (code) async {
            calls.add(code);
            await pending?.future;
            return [const PortInfo(1, 1)];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area-行政楼')));
    await tester.pumpAndSettle();
    calls.clear();
    pending = Completer<void>();
    final button = find.byKey(const Key('refresh-all'));
    expect(
      find.descendant(of: button, matching: find.text('刷新')),
      findsOneWidget,
    );
    final start = tester.getCenter(find.byType(SummaryHeader));
    await tester.dragFrom(start, const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final expected = administrationStations.map((station) => station.code);
    expect(calls, expected);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.dragFrom(start, const Offset(0, 300));
    await tester.pump();
    expect(calls, expected);
    pending.complete();
    await tester.pumpAndSettle();
    calls.clear();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, expected);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Narrow large-text stale failure card stays readable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final r = StationResult(knownStations.first)
      ..phase = QueryPhase.failed
      ..error = '设备不在线'
      ..ports = List.generate(10, (i) => PortInfo(i + 1, 3))
      ..receivedAt = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(child: StationCard(result: r)),
          ),
        ),
      ),
    );
    expect(find.textContaining('以下为上次结果'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
