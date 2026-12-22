import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'area_bar.dart';
import 'area_controller.dart';
import 'settings_page.dart';
import 'station_card.dart';
import 'station_map.dart';
import 'station_service.dart';
import 'status_style.dart';
import 'summary_header.dart';
import 'update_controller.dart';
import 'update_page.dart';
import 'update_platform.dart';

void main() => runApp(const ChargeApp());

class ChargeApp extends StatelessWidget {
  const ChargeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '河农随心充',
    theme: chargeTheme(),
    home: const StationPage(),
  );
}

class StationPage extends StatefulWidget {
  const StationPage({super.key, this.loader = fetchStation});
  final Future<List<PortInfo>> Function(String) loader;

  @override
  State<StationPage> createState() => _StationPageState();
}

class _StationPageState extends State<StationPage>
    with TickerProviderStateMixin {
  static const _settings = AppSettings();

  late final _controller = AreaController(loader: widget.loader);
  final _selectedDetailsKey = GlobalKey();
  List<AreaPreference> _preferences = const [];
  List<String> _visibleAreas = const [];
  TabController? _tabs;
  UpdateController? _updates;
  int _destination = 0;
  int? _selectedStation;
  bool _savingAreas = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreAreas());
  }

  Future<void> _restoreAreas() async {
    final preferences = await _settings.loadAreas();
    if (!mounted) return;
    final visible = _shownAreas(preferences);
    setState(() {
      _preferences = preferences;
      _replaceTabs(visible, visible.first);
    });
    if (visible.first == _controller.area) {
      unawaited(_controller.refresh());
    } else {
      unawaited(_controller.selectArea(visible.first));
    }
  }

  List<String> _shownAreas(List<AreaPreference> preferences) => [
    for (final preference in preferences)
      if (preference.visible) preference.name,
  ];

  void _replaceTabs(List<String> visible, String activeArea) {
    _tabs?.dispose();
    _visibleAreas = visible;
    _tabs = TabController(
      length: visible.length,
      initialIndex: visible.indexOf(activeArea),
      vsync: this,
    )..addListener(_onAreaChanged);
  }

  void _onAreaChanged() {
    final area = _visibleAreas[_tabs!.index];
    if (area == _controller.area) return;
    setState(() => _selectedStation = null);
    unawaited(_controller.selectArea(area));
  }

  void _selectStation(int number) {
    final area = _controller.area;
    setState(() => _selectedStation = number);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _destination != 0 ||
          area != _controller.area ||
          number != _selectedStation) {
        return;
      }
      final details = _selectedDetailsKey.currentContext;
      final target = details?.findRenderObject();
      if (details == null || target is! RenderBox || !target.attached) return;
      final position = Scrollable.of(details, axis: Axis.vertical).position;
      unawaited(
        position.ensureVisible(
          target,
          alignmentPolicy: target.size.height <= position.viewportDimension
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.explicit,
          duration: MediaQuery.disableAnimationsOf(details)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  Future<void> _saveAreas(List<AreaPreference> preferences) async {
    if (_savingAreas) return;
    setState(() => _savingAreas = true);
    try {
      await _settings.saveAreas(preferences);
      if (!mounted) return;
      final visible = _shownAreas(preferences);
      final activeArea = visible.contains(_controller.area)
          ? _controller.area
          : visible.first;
      setState(() {
        _preferences = preferences;
        if (!listEquals(_visibleAreas, visible)) {
          _replaceTabs(visible, activeArea);
        }
        if (activeArea != _controller.area) _selectedStation = null;
      });
      if (activeArea != _controller.area) {
        unawaited(_controller.selectArea(activeArea));
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('区域设置保存失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _savingAreas = false);
    }
  }

  void _openUpdates() {
    final updates = _updates ??= UpdateController(
      platform: AndroidUpdatePlatform(),
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => UpdatePage(updates: updates)),
    );
  }

  @override
  void dispose() {
    _tabs?.dispose();
    _controller.dispose();
    _updates?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    if (tabs == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return PopScope<void>(
      canPop: _destination == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _destination != 0) setState(() => _destination = 0);
      },
      child: Scaffold(
        appBar: _destination == 1 ? AppBar(title: const Text('设置')) : null,
        body: SafeArea(
          top: _destination == 0,
          bottom: false,
          child: IndexedStack(
            index: _destination,
            children: [
              _chargePage(tabs),
              SettingsPage(
                areas: _preferences,
                savingAreas: _savingAreas,
                onAreasChanged: _saveAreas,
                onCheckUpdates: _openUpdates,
              ),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: lineColor)),
          ),
          child: NavigationBar(
            key: const Key('bottom-bar'),
            selectedIndex: _destination,
            onDestinationSelected: (index) =>
                setState(() => _destination = index),
            destinations: const [
              NavigationDestination(
                key: Key('nav-charge'),
                icon: Icon(Icons.ev_station_outlined),
                selectedIcon: Icon(Icons.ev_station),
                label: '充电',
              ),
              NavigationDestination(
                key: Key('nav-settings'),
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: '设置',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chargePage(TabController tabs) => Column(
    children: [
      if (MediaQuery.sizeOf(context).height >= 520)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: [
              AppGlyph(icon: Icons.bolt_rounded, background: AppPalette.yellow),
              SizedBox(width: 9),
              Flexible(child: Text('河农随心充', style: AppText.pageTitle)),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: AreaBar(areas: _visibleAreas, tabs: tabs),
        ),
      ),
      Expanded(
        child: TabBarView(
          key: ValueKey(_visibleAreas.join('|')),
          controller: tabs,
          physics: _visibleAreas.length == 1
              ? const NeverScrollableScrollPhysics()
              : null,
          children: [
            for (final area in _visibleAreas)
              ListenableBuilder(
                key: ValueKey('content-$area'),
                listenable: _controller,
                builder: (context, _) => area == _controller.area
                    ? _areaContent()
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(area, style: AppText.title),
                            const Text('停稳后开始查询', style: AppText.caption),
                          ],
                        ),
                      ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _areaContent() {
    final area = _controller.area;
    final selected = _selectedStation;
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      color: AppPalette.primary,
      semanticsLabel: '刷新当前区域',
      notificationPredicate: (notification) =>
          notification.depth == 0 && notification.metrics.axis == Axis.vertical,
      child: SingleChildScrollView(
        key: const Key('station-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SummaryHeader(controller: _controller),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionTitle('位置图', Icons.map_outlined),
                        const SizedBox(height: 8),
                        if (StationMap.supportsArea(area))
                          StationMap(
                            key: ValueKey('station-map-$area'),
                            area: area,
                            results: _controller.results,
                            selected: selected,
                            onSelected: _selectStation,
                          )
                        else
                          const Text('位置图待补充', style: AppText.caption),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: PortStatusLegend(),
                  ),
                ),
                if (selected != null)
                  Column(
                    key: _selectedDetailsKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SectionTitle('所选桩', Icons.my_location_rounded),
                      const SizedBox(height: 6),
                      StationCard(
                        key: ValueKey('map-detail-$selected'),
                        showAvailablePortNumbers: true,
                        result: _controller.results.firstWhere(
                          (result) => result.station.number == selected,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                const _SectionTitle('各桩具体情况', Icons.view_agenda_outlined),
                const SizedBox(height: 6),
                for (final result in _controller.results)
                  StationCard(
                    key: ValueKey('station-${result.station.code}'),
                    result: result,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.icon);
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        AppGlyph(icon: icon, size: 28),
        const SizedBox(width: 8),
        Flexible(child: Text(title, style: AppText.title)),
      ],
    ),
  );
}
