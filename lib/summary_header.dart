import 'package:flutter/material.dart';

import 'area_controller.dart';
import 'status_style.dart';

// 大号数字只汇总本轮成功的设备；没有成功结果时显示未知而不是0。
class SummaryHeader extends StatelessWidget {
  const SummaryHeader({super.key, required this.controller});
  final AreaController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final total = c.results.length;
    final succeeded = c.succeeded;
    final failed = c.failed;
    final known = succeeded > 0;
    DateTime? last;
    for (final r in c.results) {
      final time = r.receivedAt;
      if (r.phase == QueryPhase.success && time != null) {
        if (last == null || time.isAfter(last)) last = time;
      }
    }
    final status = [
      if (c.busy) '已完成 ${c.completed}/$total',
      if (!c.busy || known) '$succeeded/$total 台查询成功',
      if (failed > 0) '$failed 台失败',
      if (!c.busy && last != null)
        '${receivedLabel(last).substring(11)} 接收（北京时间）',
    ].join(' · ');
    final count = known ? '${c.available}' : '—';
    final title = known ? '个可用插口' : '本轮空闲数量未知';
    final headline = MergeSemantics(
      child: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            count,
            semanticsLabel: known ? null : '未知',
            style: AppText.hero.copyWith(
              color: known && c.available > 0
                  ? AppPalette.yellow
                  : Colors.white,
            ),
          ),
          Text(title, style: AppText.title.copyWith(color: Colors.white)),
        ],
      ),
    );
    const refreshLabel = '刷新';
    final refreshStyle = Theme.of(context).textTheme.labelLarge!
        .merge(AppText.label);
    final action = FilledButton.tonalIcon(
      key: const Key('refresh-all'),
      style: FilledButton.styleFrom(
        textStyle: refreshStyle,
        backgroundColor: AppPalette.yellow,
        foregroundColor: inkColor,
        disabledBackgroundColor: const Color(0xFF6B68A9),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      onPressed: c.busy ? null : c.refresh,
      icon: const Icon(Icons.refresh, size: 18),
      label: const Text(refreshLabel),
    );
    final statusLine = Text(
      status,
      style: AppText.caption.copyWith(color: AppPalette.lavender),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final inherited = DefaultTextStyle.of(context).style;
    final headingWidth =
        measureTextWidth(count, inherited.merge(AppText.hero), scaler) +
        10 +
        measureTextWidth(title, inherited.merge(AppText.title), scaler);
    // 左右内边距、图标及图文间距，加上按钮与标题之间的间距。
    final actionWidth =
        measureTextWidth(refreshLabel, refreshStyle, scaler) + 58;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppPalette.primaryDark, AppPalette.primary],
          ),
        ),
        child: CustomPaint(
          painter: const _EnergyLines(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final inline =
                    headingWidth + actionWidth <= constraints.maxWidth;
                final actionRow = Row(
                  children: [
                    Expanded(child: inline ? headline : statusLine),
                    const SizedBox(width: 8),
                    action,
                  ],
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    inline ? actionRow : headline,
                    if (c.busy) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : c.completed / total,
                          minHeight: 4,
                          color: AppPalette.yellow,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    inline ? statusLine : actionRow,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _EnergyLines extends CustomPainter {
  const _EnergyLines();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white.withValues(alpha: .14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final center = Offset(size.width - 24, size.height * .32);
    canvas.drawCircle(center, 46, stroke);
    canvas.drawCircle(center, 59, stroke);
    final shine = Paint()
      ..color = AppPalette.pink.withValues(alpha: .35)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final spark = Offset(size.width - 52, 19);
    canvas.drawLine(spark.translate(-4, 0), spark.translate(4, 0), shine);
    canvas.drawLine(spark.translate(0, -4), spark.translate(0, 4), shine);
  }

  @override
  bool shouldRepaint(_EnergyLines oldDelegate) => false;
}
