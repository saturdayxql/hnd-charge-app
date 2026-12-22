import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'area_controller.dart';
import 'status_style.dart';

// 各区域相对位置示意图：内部水平滚动，尺寸随系统字号调整。
// 地图拖动优先由内部滚动区域处理，避免与区域页面的横滑手势竞争。
class StationMap extends StatefulWidget {
  const StationMap({
    super.key,
    required this.results,
    required this.selected,
    required this.onSelected,
    this.area = '创新大厦旁',
  });
  final String area;
  final List<StationResult> results;
  final int? selected;
  final ValueChanged<int> onSelected;

  static bool supportsArea(String area) =>
      const {'创新大厦旁', '兰亭', '二餐'}.contains(area);

  @override
  State<StationMap> createState() => _StationMapState();
}

class _StationMapState extends State<StationMap> {
  static const _numberStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );
  static const _tagStyle = TextStyle(fontSize: 10, height: 1.1);
  static const _roadStyle = TextStyle(
    fontSize: 10,
    height: 1.1,
    color: subtleColor,
  );

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(int number, double centerX) {
    widget.onSelected(number);
    if (!_scroll.hasClients) return;
    final vp = _scroll.position.viewportDimension;
    final target = (centerX - vp / 2).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  // 按实际字体和字号测量，保留最小触控尺寸，不缩小系统文字。
  _MapLayout _layoutFor(BuildContext context) {
    Size measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final number = measure('88号', _numberStyle);
    var tagWidth = 0.0;
    var tagHeight = 0.0;
    // 所有加载状态预留同样的空间，避免查询结果更新时地图来回跳动。
    for (final tag in [
      '空10',
      '待查',
      '查询',
      '失败',
      '未知',
      ...widget.results.map((r) => stationTagsOf(r).compact),
    ]) {
      final size = measure(tag, _tagStyle);
      tagWidth = math.max(tagWidth, size.width);
      tagHeight = math.max(tagHeight, size.height);
    }
    final road = measure('← 北侧主路 →', _roadStyle);
    final building = measure('创新\n大厦', _roadStyle);
    return _MapLayout(
      area: widget.area,
      buttonWidth: math
          .max(52.0, math.max(number.width, tagWidth) + 8)
          .ceilToDouble(),
      buttonHeight: math
          .max(48.0, number.height + tagHeight + 8)
          .ceilToDouble(),
      roadHeight: math.max(18.0, road.height + 4).ceilToDouble(),
      buildingWidth: math.max(64.0, building.width + 8).ceilToDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layoutFor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('北↑ 左西右东 · 示意图', style: AppText.caption),
              Text('← 拖动查看全图 →', style: AppText.caption),
            ],
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: RawScrollbar(
            controller: _scroll,
            interactive: false,
            thickness: 3,
            thumbColor: AppPalette.primary.withValues(alpha: .65),
            radius: const Radius.circular(3),
            child: SingleChildScrollView(
              key: const Key('map-scroll'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              physics: const AlwaysScrollableScrollPhysics(),
              child: SizedBox(
                width: layout.mapWidth,
                height: layout.mapHeight,
                child: ColoredBox(
                  color: AppPalette.mapGround,
                  child: Stack(children: _buildMap(layout)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        // 整桩图例；插口状态的图例由列表提供。
        Wrap(
          spacing: 10,
          runSpacing: 2,
          children: [
            const Text('整桩：', style: AppText.caption),
            for (final level in const [
              StationLevel.free,
              StationLevel.full,
              StationLevel.uncertain,
              StationLevel.pending,
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: level.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(level.label, style: AppText.caption),
                ],
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildMap(_MapLayout layout) => switch (widget.area) {
    '兰亭' => _buildLantingMap(layout),
    '二餐' => _buildDiningMap(layout),
    _ => _buildInnovationMap(layout),
  };

  Widget _rect(
    double l,
    double t,
    double w,
    double h,
    Color c, {
    String label = '',
    Key? key,
    Alignment alignment = Alignment.center,
  }) => Positioned(
    left: l,
    top: t,
    width: w,
    height: h,
    child: Container(
      key: key,
      alignment: alignment,
      padding: alignment == Alignment.centerLeft
          ? const EdgeInsets.only(left: 8)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(3),
      ),
      child: label.isEmpty
          ? null
          : Text(label, textAlign: TextAlign.center, style: _roadStyle),
    ),
  );

  List<Widget> _buildInnovationMap(_MapLayout layout) {
    const road = AppPalette.mapRoad;
    const grass = AppPalette.mapGrass;
    const building = AppPalette.mapBuilding;

    final widgets = <Widget>[
      _rect(0, 0, layout.beltEnd, layout.northRoadY, grass),
      // 草坪中的南北小路（依据现场草图近似）。
      _rect(140, 0, 14, layout.northRoadY, road),
      _rect(
        0,
        layout.northRoadY,
        layout.eastRoadX + _MapLayout.eastRoadWidth,
        layout.roadHeight,
        road,
        label: '← 北侧主路 →',
        key: const Key('map-north-road'),
      ),
      _rect(
        0,
        layout.southRoadY,
        layout.mapWidth,
        layout.roadHeight,
        road,
        label: '← 南侧主路 →',
        key: const Key('map-south-road'),
      ),
      // 设施带在两条主路之间，同组两排桩中间不是道路。
      _rect(
        0,
        layout.beltTopY,
        layout.beltEnd,
        layout.southRoadY - layout.beltTopY,
        AppPalette.mapGround,
        key: const Key('map-belt'),
      ),
      _rect(
        layout.eastRoadX,
        0,
        _MapLayout.eastRoadWidth,
        layout.mapHeight,
        road,
        key: const Key('map-east-road'),
      ),
      _rect(
        layout.buildingX,
        4,
        layout.buildingWidth,
        layout.southRoadY - 8,
        building,
        label: '创新\n大厦',
      ),
    ];

    // 4条组间通道与南北主路首尾相接，不侵入相邻按钮。
    for (var g = 0; g < 4; g++) {
      widgets.add(
        _rect(
          layout.groupWidth * g + layout.groupBodyWidth,
          layout.northRoadY + layout.roadHeight,
          _MapLayout.aisle,
          layout.southRoadY - layout.northRoadY - layout.roadHeight,
          road,
          key: ValueKey('map-aisle-$g'),
        ),
      );
    }

    for (var g = 0; g < 5; g++) {
      final groupX = layout.groupWidth * g;
      for (var i = 0; i < 2; i++) {
        final x = groupX + i * (layout.buttonWidth + _MapLayout.gap);
        widgets.add(_btn(g * 2 + i + 1, x, layout.buttonNorthY, layout));
        widgets.add(_btn(20 - g * 2 - i, x, layout.buttonSouthY, layout));
      }
    }
    return widgets;
  }

  List<Widget> _buildLantingMap(_MapLayout layout) {
    const road = AppPalette.mapRoad;
    const building = AppPalette.mapBuilding;
    final buildingX = layout.lantingCrossX + layout.crossWidth + _MapLayout.gap;
    final widgets = <Widget>[
      // 一餐与门前空地保留足够范围；仅表达相对关系，不按影像比例测绘。
      _rect(
        0,
        0,
        layout.lantingCrossX,
        layout.lantingStationY,
        AppPalette.mapGround,
        key: const Key('map-lanting-forecourt'),
      ),
      _rect(
        buildingX,
        0,
        layout.mapWidth - buildingX,
        layout.hallHeight,
        building,
        label: '一餐',
        key: const Key('map-lanting-building'),
        alignment: Alignment.centerLeft,
      ),
      _rect(
        0,
        layout.lantingStationY - _MapLayout.gap,
        layout.mapWidth,
        layout.buttonHeight + _MapLayout.gap * 2,
        AppPalette.mapGround,
        key: const Key('map-lanting-belt'),
      ),
      _rect(
        0,
        layout.lantingRoadY,
        layout.mapWidth,
        layout.roadHeight,
        road,
        label: '← 窄路 →',
        key: const Key('map-lanting-road'),
        alignment: Alignment.centerLeft,
      ),
      // 2、3号之间的南北通道向北接门前空地，向南接窄路。
      _rect(
        layout.lantingCrossX,
        0,
        layout.crossWidth,
        layout.lantingRoadY + layout.roadHeight,
        road,
        key: const Key('map-lanting-cross-road'),
      ),
      _rect(
        0,
        layout.lantingLandmarkY,
        layout.mapWidth,
        layout.lantingLandmarkHeight,
        AppPalette.mapGrass,
        label: '兰亭园',
        key: const Key('map-lanting-landmark'),
        alignment: Alignment.centerLeft,
      ),
      for (var number = 1; number <= 12; number++)
        _btn(
          number,
          layout.lantingStationX(number),
          layout.lantingStationY,
          layout,
        ),
    ];
    return widgets;
  }

  List<Widget> _buildDiningMap(_MapLayout layout) {
    const road = AppPalette.mapRoad;
    final widgets = <Widget>[
      _rect(
        0,
        0,
        layout.mapWidth,
        layout.hallHeight,
        AppPalette.mapBuilding,
        label: '二餐',
        key: const Key('map-dining-building'),
      ),
      // 道路在二餐建筑与整排设施之间，不在设施两面之间。
      _rect(
        0,
        layout.diningRoadY,
        layout.mapWidth,
        layout.roadHeight,
        road,
        label: '← 道路 →',
        key: const Key('map-dining-road'),
      ),
      _rect(
        layout.diningStartX - _MapLayout.gap,
        layout.diningNorthY - _MapLayout.gap,
        layout.diningBodyWidth + _MapLayout.gap * 2,
        layout.buttonHeight * 2 + _MapLayout.gap * 2,
        AppPalette.mapGround,
        key: const Key('map-dining-belt'),
      ),
      _rect(
        0,
        layout.diningNorthY,
        layout.buildingWidth,
        layout.buttonHeight,
        AppPalette.mapGround,
        label: '北面',
      ),
      _rect(
        0,
        layout.diningNorthY + layout.buttonHeight,
        layout.buildingWidth,
        layout.buttonHeight,
        AppPalette.mapGround,
        label: '南面',
      ),
    ];
    for (var column = 0; column < 3; column++) {
      final x =
          layout.diningStartX + column * (layout.buttonWidth + _MapLayout.gap);
      widgets.add(_btn(column + 4, x, layout.diningNorthY, layout));
      // 与北面相接，没有中间通道。保留原APP序号，不套用草图临时序号。
      widgets.add(
        _btn(3 - column, x, layout.diningNorthY + layout.buttonHeight, layout),
      );
    }
    return widgets;
  }

  Widget _btn(int number, double left, double top, _MapLayout layout) {
    final r = widget.results.firstWhere((r) => r.station.number == number);
    final level = stationLevelOf(r);
    final tags = stationTagsOf(r);
    final selected = widget.selected == number;
    final centerX = left + layout.buttonWidth / 2;
    return Positioned(
      left: left,
      top: top,
      width: layout.buttonWidth,
      height: layout.buttonHeight,
      child: Semantics(
        label: '$number 号桩，${tags.spoken}',
        button: true,
        selected: selected,
        excludeSemantics: true,
        onTap: () => _select(number, centerX),
        child: Material(
          key: ValueKey('map-station-$number'),
          color: level.tint,
          clipBehavior: Clip.antiAlias,
          elevation: selected ? 1.5 : 0,
          shadowColor: AppPalette.primary.withValues(alpha: .28),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: selected
                  ? AppPalette.primary
                  : level.color.withValues(alpha: .40),
              width: selected ? 2.5 : 1,
            ),
          ),
          child: InkWell(
            excludeFromSemantics: true,
            onTap: () => _select(number, centerX),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$number号',
                    style: _numberStyle.copyWith(color: inkColor),
                  ),
                  Text(
                    tags.compact,
                    style: _tagStyle.copyWith(color: level.color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// 从按钮尺寸统一推导地图坐标；任何字号下两排桩和设施带都不覆盖主路。
class _MapLayout {
  const _MapLayout({
    required this.area,
    required this.buttonWidth,
    required this.buttonHeight,
    required this.roadHeight,
    required this.buildingWidth,
  });

  static const gap = 4.0;
  static const aisle = 16.0;
  static const eastRoadWidth = 20.0;
  final String area;
  final double buttonWidth;
  final double buttonHeight;
  final double roadHeight;
  final double buildingWidth;

  double get groupBodyWidth => buttonWidth * 2 + gap;
  double get groupWidth => groupBodyWidth + aisle;
  double get beltEnd => groupWidth * 4 + groupBodyWidth;
  double get northRoadY => 50.0;
  double get beltTopY => northRoadY + roadHeight + gap;
  double get buttonNorthY => beltTopY + gap;
  double get buttonSouthY => buttonNorthY + buttonHeight + gap * 2;
  double get southRoadY => buttonSouthY + buttonHeight + gap;
  double get eastRoadX => beltEnd + gap;
  double get buildingX => eastRoadX + eastRoadWidth + gap;
  double get mapWidth => switch (area) {
    '兰亭' => lantingStationX(12) + buttonWidth + gap,
    '二餐' => math.max(360.0, diningBodyWidth + buildingWidth * 2 + gap * 4),
    _ => math.max(660.0, buildingX + buildingWidth + gap),
  };
  double get mapHeight => switch (area) {
    '兰亭' => lantingLandmarkY + lantingLandmarkHeight,
    '二餐' => diningNorthY + buttonHeight * 2 + gap,
    _ => southRoadY + roadHeight,
  };

  double get hallHeight => math.max(48, roadHeight + gap * 2);
  double get crossWidth => math.max(24, roadHeight);
  double get lantingCrossX => gap + (buttonWidth + gap) * 2;
  double lantingStationX(int number) =>
      gap +
      (number - 1) * (buttonWidth + gap) +
      (number > 2 ? crossWidth + gap : 0);
  double get lantingStationY => hallHeight + gap * 2;
  double get lantingRoadY => lantingStationY + buttonHeight + gap;
  double get lantingLandmarkY => lantingRoadY + roadHeight + gap * 2;
  double get lantingLandmarkHeight => math.max(32, roadHeight + gap * 2);

  double get diningBodyWidth => buttonWidth * 3 + gap * 2;
  double get diningStartX => (mapWidth - diningBodyWidth) / 2;
  double get diningRoadY => hallHeight + gap;
  double get diningNorthY => diningRoadY + roadHeight + gap * 2;
}
