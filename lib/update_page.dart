import 'dart:async';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'status_style.dart';
import 'update_controller.dart';

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key, required this.updates});
  final UpdateController updates;
  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.updates.check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.updates.resumeAfterPermission());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _size(int bytes) => '${(bytes / 1000000).toStringAsFixed(2)} MB';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('应用更新')),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: widget.updates,
        builder: (context, _) {
          final updates = widget.updates;
          final release = updates.release;
          final phase = updates.phase;
          return SingleChildScrollView(
            key: const Key('settings-scroll'),
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      color: AppPalette.lavender,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const AppGlyph(
                                  icon: Icons.system_update_alt_rounded,
                                  background: AppPalette.yellow,
                                  size: 40,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    updates.installed == null
                                        ? phase == UpdatePhase.failed
                                              ? '无法读取当前安装版本'
                                              : '正在读取安装版本…'
                                        : '当前版本：${updates.installed!.versionName}（${updates.installed!.versionCode}）',
                                    style: AppText.title,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              key: const Key('check-update'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: updates.busy ? null : updates.check,
                              icon:
                                  phase == UpdatePhase.checking ||
                                      phase == UpdatePhase.initializing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.system_update_alt),
                              label: Text(
                                phase == UpdatePhase.checking
                                    ? '正在检查…'
                                    : '检查更新',
                              ),
                            ),
                            if (phase == UpdatePhase.current) ...[
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: const Text(
                                  '已是最新版本',
                                  style: AppText.body,
                                ),
                              ),
                            ],
                            if (phase == UpdatePhase.failed) ...[
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  '${updates.failureStage == 'check' || updates.failureStage == 'initialize' ? '检查失败' : '操作失败'}：${updates.error}',
                                  style: AppText.body.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (release != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  AppGlyph(
                                    icon: Icons.download_rounded,
                                    background: PortStatus.available.tint,
                                    foreground: PortStatus.available.color,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '发现新版本 ${release.versionName}',
                                      style: AppText.title,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'APK大小：${_size(release.sizeBytes)}',
                                style: AppText.body,
                              ),
                              const SizedBox(height: 12),
                              const Text('更新说明', style: AppText.label),
                              const SizedBox(height: 6),
                              SelectableText(
                                release.notes.trim().isEmpty
                                    ? '此版本未提供更新说明。'
                                    : release.notes,
                                style: AppText.body,
                              ),
                              const SizedBox(height: 16),
                              if (phase == UpdatePhase.downloading ||
                                  phase == UpdatePhase.cancelling) ...[
                                LinearProgressIndicator(
                                  value: updates.received / release.sizeBytes,
                                  semanticsLabel: 'APK下载进度',
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  phase == UpdatePhase.cancelling
                                      ? '正在取消…'
                                      : updates.received == release.sizeBytes
                                      ? '下载完成，正在核验完整性…'
                                      : '${(updates.received / release.sizeBytes * 100).floor()}% · ${_size(updates.received)} / ${_size(release.sizeBytes)}',
                                  style: AppText.body,
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton(
                                  key: const Key('cancel-update-download'),
                                  onPressed: phase == UpdatePhase.cancelling
                                      ? null
                                      : updates.cancelDownload,
                                  child: const Text('取消下载'),
                                ),
                              ] else if (phase ==
                                  UpdatePhase.openingInstaller) ...[
                                const LinearProgressIndicator(),
                                const SizedBox(height: 8),
                                const Text('正在准备安装…', style: AppText.body),
                              ] else ...[
                                if (phase == UpdatePhase.cancelled)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '下载已取消，可重新下载。',
                                      style: AppText.body,
                                    ),
                                  ),
                                if (updates.canInstall)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '完整性与签名核验通过',
                                      style: AppText.body,
                                    ),
                                  ),
                                if (phase == UpdatePhase.permissionNeeded)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      (updates.installed?.sdkInt ?? 26) < 26
                                          ? '请在系统安全设置中允许安装未知来源应用，返回后继续安装。'
                                          : '请在系统设置中允许本应用安装未知来源应用，返回后继续安装。',
                                      style: AppText.body,
                                    ),
                                  ),
                                if (phase == UpdatePhase.installerOpened)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '安装界面已打开，请在安卓系统界面确认。',
                                      style: AppText.body,
                                    ),
                                  ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.icon(
                                      key: const Key(
                                        'download-or-install-update',
                                      ),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: updates.busy
                                          ? null
                                          : updates.canInstall
                                          ? updates.install
                                          : updates.download,
                                      icon: Icon(
                                        updates.canInstall
                                            ? Icons.install_mobile
                                            : Icons.download,
                                      ),
                                      label: Text(
                                        updates.canInstall
                                            ? '安装更新'
                                            : phase == UpdatePhase.failed ||
                                                  phase == UpdatePhase.cancelled
                                            ? '重新下载'
                                            : '下载更新',
                                      ),
                                    ),
                                    if (updates.failureStage == 'download' ||
                                        updates.failureStage == 'browser')
                                      TextButton.icon(
                                        key: const Key('fallback-apk-download'),
                                        onPressed: updates.openFallbackDownload,
                                        icon: const Icon(Icons.open_in_browser),
                                        label: const Text('浏览器下载APK'),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      '通过GitHub获取正式版本。下载后核验完整性，安装由安卓系统确认。',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
