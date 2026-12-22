import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hnd_charge_app/area_controller.dart';
import 'package:hnd_charge_app/main.dart';
import 'package:hnd_charge_app/station_config.dart';
import 'package:hnd_charge_app/station_map.dart';
import 'package:hnd_charge_app/station_service.dart';

import 'app_test_support.dart';

void main() {
  mockDefaultAreaSettings();
  testWidgets(
    'Charge sections are ordered and a map selection adds details without querying',
    (tester) async {
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StationPage(
            loader: (_) async {
              calls++;
              return List.generate(10, (i) => PortInfo(i + 1, i == 0 ? 1 : 2));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 20);
      expect(find.byType(StationMap), findsOneWidget);
      expect(find.text('所选桩'), findsNothing);
      double top(String label) => tester.getTopLeft(find.text(label)).dy;
      expect(top('个可用插口'), lessThan(top('位置图')));
      expect(top('位置图'), lessThan(top('插口状态')));
      expect(top('插口状态'), lessThan(top('各桩具体情况')));
      final a = tester.getTopLeft(find.byKey(const ValueKey('map-station-1')));
      final b = tester.getTopLeft(find.byKey(const ValueKey('map-station-20')));
      final c = tester.getTopLeft(find.byKey(const ValueKey('map-station-2')));
      expect(a.dx, b.dx);
      expect(a.dy, lessThan(b.dy));
      expect(a.dx, lessThan(c.dx));
      await tester.tap(find.byKey(const ValueKey('map-station-20')));
      await tester.pumpAndSettle();
      // Selected station usage must be on the same screen as the map.
      expect(find.text('设备编号：2TH00016905'), findsNothing);
      final available = find.text('1 号口可用');
      expect(available, findsOneWidget);
      expect(top('插口状态'), lessThan(top('所选桩')));
      expect(top('所选桩'), lessThan(tester.getTopLeft(available).dy));
      expect(tester.getBottomLeft(available).dy, lessThan(top('各桩具体情况')));
      expect(
        tester.getRect(find.byKey(const ValueKey('map-station-20'))).top,
        greaterThanOrEqualTo(0),
      );
      final detail = find.byKey(const ValueKey('map-detail-20'));
      await tester.ensureVisible(detail);
      await tester.tap(detail);
      await tester.pumpAndSettle();
      expect(find.text('设备编号：2TH00016905'), findsOneWidget);
      // Dragging the map never switches area.
      await tester.ensureVisible(find.byKey(const Key('map-scroll')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('map-scroll')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0);
      expect(calls, 20);
      await tester.tap(find.byKey(const Key('nav-settings')));
      await tester.pumpAndSettle();
      expect(find.byType(StationMap), findsNothing);
      await tester.tap(find.byKey(const Key('nav-charge')));
      await tester.pumpAndSettle();
      expect(available, findsOneWidget);
      expect(calls, 20);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Selecting a Lanting station brings its details into view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StationPage(
          loader: (_) async {
            calls++;
            return List.generate(10, (i) => PortInfo(i + 1, i == 2 ? 1 : 2));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area-兰亭')));
    await tester.pumpAndSettle();
    final map = find.byKey(const Key('map-scroll'));
    expect(tester.getSize(map).height, lessThan(180));
    final vertical = find
        .descendant(
          of: find.byKey(const Key('station-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(vertical).position;
    expect(position.pixels, 0);
    await tester.tap(find.byKey(const ValueKey('map-station-2')));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(find.text('所选桩').hitTestable(), findsOneWidget);
    expect(find.text('3 号口可用').hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('map-detail-2'))).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const Key('bottom-bar'))).dy + 1,
      ),
    );
    expect(calls, 32);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Map roads remain connected and clear at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(660, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final results = knownStations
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
              size: const Size(660, 900),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: StationMap(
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
      final northRoad = rect('map-north-road');
      final southRoad = rect('map-south-road');
      final eastRoad = rect('map-east-road');
      final belt = rect('map-belt');
      expect(belt.bottom, lessThanOrEqualTo(southRoad.top));
      expect(belt.overlaps(southRoad), isFalse);
      expect(northRoad.right, greaterThanOrEqualTo(eastRoad.right));
      expect(southRoad.right, greaterThanOrEqualTo(eastRoad.right));
      for (var number = 1; number <= 10; number++) {
        final north = rect('map-station-$number');
        final south = rect('map-station-${21 - number}');
        expect(north.left, south.left);
        expect(north.top, greaterThanOrEqualTo(northRoad.bottom));
        expect(north.bottom, lessThan(south.top));
        expect(south.bottom, lessThanOrEqualTo(southRoad.top));
      }
      for (var group = 0; group < 4; group++) {
        final aisle = rect('map-aisle-$group');
        expect(aisle.top, closeTo(northRoad.bottom, 0.01));
        expect(aisle.bottom, closeTo(southRoad.top, 0.01));
        final leftStation = rect('map-station-${group * 2 + 2}');
        final rightStation = rect('map-station-${group * 2 + 3}');
        expect(leftStation.right, lessThanOrEqualTo(aisle.left));
        expect(aisle.right, lessThanOrEqualTo(rightStation.left));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Large-text map stays readable and selected details can scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            textScaler: TextScaler.linear(2),
          ),
          child: StationPage(
            loader: (_) async {
              calls++;
              return List.generate(10, (i) => PortInfo(i, 1));
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 20);
    expect(tester.takeException(), isNull);
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(StationMap)))
          .scale(12),
      24,
    );
    final mapScrollable = find
        .descendant(
          of: find.byKey(const Key('station-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('map-station-20')),
      150,
      scrollable: mapScrollable,
    );
    await tester.tap(find.byKey(const ValueKey('map-station-20')));
    await tester.pumpAndSettle();
    final detail = find.text('0、1、2、3、4、5、6、7、8、9 号口可用');
    await tester.scrollUntilVisible(
      detail,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('station-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      tester.getRect(detail).bottom,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const Key('bottom-bar'))).dy,
      ),
    );
    expect(calls, 20);
    expect(tester.takeException(), isNull);
  });
}
