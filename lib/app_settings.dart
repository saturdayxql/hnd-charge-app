import 'dart:convert';

import 'package:flutter/services.dart';

import 'station_config.dart';

typedef AreaPreference = ({String name, bool visible});

class AppSettings {
  const AppSettings();

  static const channel = MethodChannel('henongcharge/app_settings');

  Future<List<AreaPreference>> loadAreas() async {
    final entries = <AreaPreference>[];
    final seen = <String>{};
    try {
      final stored = await channel.invokeMethod<String>('getAreas');
      final decoded = stored == null ? null : jsonDecode(stored);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry
              case {'name': final String name, 'visible': final bool visible}
              when stationAreas.containsKey(name) && seen.add(name)) {
            entries.add((name: name, visible: visible));
          }
        }
      }
    } on Exception {
      // 未保存设置、旧数据损坏或本地存储不可用时使用默认区域。
    }
    entries.addAll([
      for (final name in stationAreas.keys)
        if (!seen.contains(name)) (name: name, visible: true),
    ]);
    if (!entries.any((area) => area.visible)) {
      entries[0] = (name: entries.first.name, visible: true);
    }
    return entries;
  }

  Future<void> saveAreas(List<AreaPreference> areas) =>
      channel.invokeMethod<void>(
        'saveAreas',
        jsonEncode([
          for (final area in areas)
            {'name': area.name, 'visible': area.visible},
        ]),
      );

  Future<void> openProject() => channel.invokeMethod<void>('openProject');
}
