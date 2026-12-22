import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'status_style.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.areas,
    required this.savingAreas,
    required this.onAreasChanged,
    required this.onCheckUpdates,
  });

  final List<AreaPreference> areas;
  final bool savingAreas;
  final ValueChanged<List<AreaPreference>> onAreasChanged;
  final VoidCallback onCheckUpdates;

  void _moveArea(int from, int to) {
    final next = areas.toList();
    next.insert(to, next.removeAt(from));
    onAreasChanged(next);
  }

  void _setVisibility(int index, bool visible) => onAreasChanged([
    for (var i = 0; i < areas.length; i++)
      if (i == index) (name: areas[i].name, visible: visible) else areas[i],
  ]);

  Future<void> _openProject(BuildContext context) async {
    try {
      await const AppSettings().openProject();
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法打开浏览器，请稍后重试。')));
      }
    }
  }

  void _showAbout(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const AppGlyph(
        icon: Icons.bolt_rounded,
        background: AppPalette.yellow,
        size: 44,
      ),
      backgroundColor: AppPalette.surface,
      title: const Text('关于应用'),
      content: const Text(
        '河农随心充用于查询河南农业大学龙子湖校区的充电桩状态。'
        '\n\n本应用由个人维护，非学校官方应用。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visibleCount = areas.where((area) => area.visible).length;
    return SingleChildScrollView(
      key: const Key('settings-home-scroll'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AppGlyph(
                            icon: Icons.layers_outlined,
                            background: AppPalette.yellow,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('充电区域', style: AppText.pageTitle),
                                const SizedBox(height: 3),
                                Text(
                                  '已显示 $visibleCount/${areas.length} 个区域',
                                  style: AppText.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < areas.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: lineColor),
                        _areaRow(i, visibleCount),
                      ],
                      if (visibleCount == 1)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('至少保留一个区域', style: AppText.caption),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: const AppGlyph(icon: Icons.code_rounded),
                      title: const Text('项目地址'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => _openProject(context),
                    ),
                    const Divider(height: 1, color: lineColor, indent: 54),
                    ListTile(
                      leading: const AppGlyph(
                        icon: Icons.info_outline_rounded,
                        background: AppPalette.yellowTint,
                      ),
                      title: const Text('关于应用'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showAbout(context),
                    ),
                    const Divider(height: 1, color: lineColor, indent: 54),
                    ListTile(
                      leading: AppGlyph(
                        icon: Icons.system_update_alt_rounded,
                        background: PortStatus.available.tint,
                        foreground: PortStatus.available.color,
                      ),
                      title: const Text('检查更新'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: onCheckUpdates,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _areaRow(int index, int visibleCount) {
    final area = areas[index];
    return Row(
      key: ValueKey('setting-area-${area.name}'),
      children: [
        Expanded(
          child: Text(
            area.name,
            style: AppText.body.copyWith(
              fontWeight: area.visible ? FontWeight.w700 : FontWeight.w400,
              color: area.visible ? inkColor : subtleColor,
            ),
          ),
        ),
        IconButton(
          key: ValueKey('move-up-${area.name}'),
          tooltip: '上移${area.name}',
          onPressed: savingAreas || index == 0
              ? null
              : () => _moveArea(index, index - 1),
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
        IconButton(
          key: ValueKey('move-down-${area.name}'),
          tooltip: '下移${area.name}',
          onPressed: savingAreas || index == areas.length - 1
              ? null
              : () => _moveArea(index, index + 1),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        Semantics(
          label: '显示${area.name}',
          child: Switch(
            key: ValueKey('show-area-${area.name}'),
            value: area.visible,
            onChanged: savingAreas || (area.visible && visibleCount == 1)
                ? null
                : (visible) => _setVisibility(index, visible),
          ),
        ),
      ],
    );
  }
}
