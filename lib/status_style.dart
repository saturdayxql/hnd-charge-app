import 'package:flutter/material.dart';

import 'area_controller.dart';

const inkColor = Color(0xFF222547);
const subtleColor = Color(0xFF545976);
const lineColor = Color(0xFFDDDDF0);
const pageColor = Color(0xFFF5F4FC);
const warnBackground = Color(0xFFFFF4E5);
const warnColor = Color(0xFF8A4B00);

abstract final class AppPalette {
  static const primary = Color(0xFF4947C6);
  static const primaryDark = Color(0xFF31318B);
  static const lavender = Color(0xFFE9E7FF);
  static const surface = Colors.white;
  static const yellow = Color(0xFFFFE477);
  static const yellowTint = Color(0xFFFFF3CD);
  static const pink = Color(0xFFFFB9CC);
  static const mapRoad = Color(0xFFDCDDF2);
  static const mapGrass = Color(0xFFDFF1DD);
  static const mapBuilding = Color(0xFFC9CDF6);
  static const mapGround = Color(0xFFF2EDF9);
}

// 文字层级：主数字 > 桩号/区域 > 状态标签 > 灰色说明；数字等宽，刷新时不跳动。
abstract final class AppText {
  static const _tabular = [FontFeature.tabularFigures()];
  static const hero = TextStyle(
    fontSize: 42,
    height: 1.02,
    fontWeight: FontWeight.w800,
    fontFeatures: _tabular,
  );
  static const title = TextStyle(
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: inkColor,
  );
  static const pageTitle = TextStyle(
    fontSize: 20,
    height: 1.15,
    fontWeight: FontWeight.w800,
    color: inkColor,
  );
  static const label = TextStyle(
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w600,
    fontFeatures: _tabular,
  );
  static const body = TextStyle(fontSize: 13, height: 1.4, color: inkColor);
  static const caption = TextStyle(
    fontSize: 12,
    height: 1.35,
    color: subtleColor,
    fontFeatures: _tabular,
  );
}

// 单插口状态：格子只显示编号，用颜色和语义标签表达状态。
enum PortStatus {
  available('可用', Color(0xFF176B61), Color(0xFFD8F2E8)),
  charging('充电中', Color(0xFF9E3028), Color(0xFFFFE3DE)),
  unavailable('不可用', Color(0xFF805400), Color(0xFFFFEDC4)),
  unknown('未知', Color(0xFF505A72), Color(0xFFE9EDF6));

  const PortStatus(this.label, this.color, this.tint);
  final String label;
  final Color color;
  final Color tint;
}

PortStatus statusOf(int? code) => switch (code) {
  1 => PortStatus.available,
  2 => PortStatus.charging,
  3 => PortStatus.unavailable,
  _ => PortStatus.unknown,
};

// 整桩汇总只看本轮成功结果；full 表示无空口，不代表每个口都在充电。
enum StationLevel {
  pending('未更新', PortStatus.unknown),
  free('有空口', PortStatus.available),
  uncertain('状态不全', PortStatus.unavailable),
  full('无空口', PortStatus.charging);

  const StationLevel(this.label, this._palette);
  final String label;
  final PortStatus _palette;
  Color get color => _palette.color;
  Color get tint => _palette.tint;
}

StationLevel stationLevelOf(StationResult r) {
  if (r.phase != QueryPhase.success) return StationLevel.pending;
  final ports = r.ports ?? [];
  if (ports.any((p) => p.state == 1)) return StationLevel.free;
  if (ports.any((p) => p.state != 1 && p.state != 2 && p.state != 3)) {
    return StationLevel.uncertain;
  }
  return StationLevel.full;
}

// 位置图按钮的显示和读屏标签。
({String compact, String spoken}) stationTagsOf(StationResult r) {
  switch (stationLevelOf(r)) {
    case StationLevel.uncertain:
      return (compact: '未知', spoken: '插口状态不全');
    case StationLevel.free:
    case StationLevel.full:
      final free = r.ports!.where((p) => p.state == 1).length;
      return (compact: '空$free', spoken: '$free 个空口');
    case StationLevel.pending:
      return switch (r.phase) {
        QueryPhase.waiting => (compact: '待查', spoken: '等待查询'),
        QueryPhase.loading => (compact: '查询', spoken: '查询中'),
        _ => (compact: '失败', spoken: '查询失败'),
      };
  }
}

// 实测文字在当前字号缩放下的宽度，用来判断格子放不放得下，不按字号粗估。
double measureTextWidth(String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

// 优先排满 maxColumns 列；放不下时逐列减少，宁可换行也不缩小文字。
int fitColumns(
  double available,
  double gap,
  double minCellWidth, {
  int maxColumns = 10,
}) {
  for (var columns = maxColumns; columns > 1; columns--) {
    if ((available - gap * (columns - 1)) / columns >= minCellWidth) {
      return columns;
    }
  }
  return 1;
}

String receivedLabel(DateTime time) => time
    .toUtc()
    .add(const Duration(hours: 8))
    .toIso8601String()
    .substring(0, 19)
    .replaceFirst('T', ' ');
