import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/area_controller.dart';
import 'package:hnd_charge_app/main.dart';
import 'package:hnd_charge_app/station_config.dart';
import 'package:hnd_charge_app/station_map.dart';
import 'package:hnd_charge_app/station_service.dart';

import 'app_test_support.dart';

void main() {
  mockDefaultAreaSettings();
  test(
    'Lanting uses verified replacements and dining retains its numbering',
    () {
      expect(lantingStations.map((s) => s.code), [
        '4GR00007971',
        '4GR00008013',
        '4GR00007975',
        '2TH00018600',
        '2TH00018601',
        '4GR00008016',
        '4GR00007974',
        '4GR00007996',
        '4GR00008014',
        '4GR00007994',
        '2TH00020905',
        '4GR00007973',
      ]);
      expect(diningStations.map((s) => s.code), [
        '4GR00009820',
        '4GR00009377',
        '4GR00009460',
        '4GR00009456',
        '4GR00009381',
        '4GR00009366',
      ]);
    },
  );

  for (final area in ['兰亭', '二餐']) {
    testWidgets(
      '$area map shares results, selects details and isolates gestures',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final calls = <String>[];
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
        await tester.tap(find.byKey(ValueKey('area-$area')));
        await tester.pumpAndSettle();
        final devices = stationAreas[area]!;
        expect(calls.skip(20), devices.map((s) => s.code));
        expect(find.text('位置图待补充'), findsNothing);
        final count = calls.length;
        expect(tester.widget<StationMap>(find.byType(StationMap)).area, area);

        final target = area == '兰亭' ? 11 : 6;
        final button = find.byKey(ValueKey('map-station-$target'));
        final horizontal = find.descendant(
          of: find.byKey(const Key('map-scroll')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(button, 160, scrollable: horizontal);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('0 号口可用'), findsOneWidget);
        final code = devices.singleWhere((s) => s.number == target).code;
        final details = find.byKey(ValueKey('map-detail-$target'));
        await tester.ensureVisible(details);
        await tester.tap(details);
        await tester.pumpAndSettle();
        expect(find.text('设备编号：$code'), findsOneWidget);
        expect(calls.length, count);

        // The map's horizontal gesture must not navigate to a different area.
        await tester.ensureVisible(find.byKey(const Key('map-scroll')));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('map-scroll')),
          const Offset(-260, 0),
        );
        await tester.pumpAndSettle();
        expect(calls.length, count);
        expect(tester.widget<StationMap>(find.byType(StationMap)).area, area);
        // Moving to the uncharted area clears the previous selection.
        await tester.tap(find.byKey(const ValueKey('area-行政楼')));
        await tester.pumpAndSettle();
        expect(find.byType(StationMap), findsNothing);
        expect(find.text('位置图待补充'), findsOneWidget);
        expect(find.text('所选桩'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [const Size(360, 780), const Size(780, 360)]) {
    for (final scale in [1.0, 2.0]) {
      for (final area in ['兰亭', '二餐']) {
        testWidgets('$area field geometry at $size and text scale $scale', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final results = stationAreas[area]!
              .map(
                (station) => StationResult(station)
                  ..phase = QueryPhase.success
                  ..ports = [const PortInfo(0, 1)],
              )
              .toList();
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: StationMap(
                      area: area,
                      results: results,
                      selected: 1,
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
          Rect station(int number) => rect('map-station-$number');
          for (var number = 1; number <= results.length; number++) {
            expect(station(number).width, greaterThanOrEqualTo(48));
            expect(station(number).height, greaterThanOrEqualTo(48));
          }
          for (var number = 1; number <= results.length; number++) {
            expect(station(number).width, greaterThanOrEqualTo(48));
            expect(station(number).height, greaterThanOrEqualTo(48));
          }
          if (area == '兰亭') {
            final road = rect('map-lanting-road');
            final cross = rect('map-lanting-cross-road');
            final forecourt = rect('map-lanting-forecourt');
            final building = rect('map-lanting-building');
            final landmark = rect('map-lanting-landmark');
            for (var number = 1; number <= 12; number++) {
              expect(station(number).top, station(1).top);
              expect(station(number).bottom, lessThanOrEqualTo(road.top));
              expect(station(number).overlaps(cross), isFalse);
              if (number > 1) {
                expect(
                  station(number).left,
                  greaterThan(station(number - 1).right),
                );
              }
            }
            expect(station(2).right, lessThanOrEqualTo(cross.left));
            expect(cross.right, lessThanOrEqualTo(station(3).left));
            expect(cross.bottom, road.bottom);
            expect(forecourt.bottom, lessThanOrEqualTo(station(1).top));
            expect(forecourt.right, cross.left);
            expect(building.bottom, lessThan(station(3).top));
            expect(landmark.top, greaterThan(road.bottom));
          } else {
            final building = rect('map-dining-building');
            final road = rect('map-dining-road');
            final belt = rect('map-dining-belt');
            expect(building.bottom, lessThanOrEqualTo(road.top));
            expect(road.bottom, lessThan(belt.top));
            for (var column = 0; column < 3; column++) {
              final north = station(4 + column);
              final south = station(3 - column);
              expect(north.left, south.left);
              expect(north.bottom, south.top); // one facility, no central gap
              expect(belt.contains(north.center), isTrue);
              expect(belt.contains(south.center), isTrue);
              expect(north.overlaps(road), isFalse);
              expect(south.overlaps(road), isFalse);
              if (column > 0) {
                expect(north.left, greaterThan(station(3 + column).right));
              }
            }
          }
          expect(find.text('有空口'), findsOneWidget);
          expect(find.text('状态不全'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Map semantics exposes one selected actionable station', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      int? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StationMap(
              area: '二餐',
              results: diningStations.map(StationResult.new).toList(),
              selected: 4,
              onSelected: (number) => selected = number,
            ),
          ),
        ),
      );
      final semantics = find.bySemanticsLabel('4 号桩，等待查询');
      expect(semantics, findsOneWidget);
      final node = tester.getSemantics(semantics);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(
        node.getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(selected, 4);
      expect(tester.takeException(), isNull);
    } finally {
      handle.dispose();
    }
  });
}
