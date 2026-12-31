import '../../design/app_tokens.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_key_value_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../platform/test_diagnostics.dart';
import 'settings_scaffold.dart';

class TestDiagnosticsPage extends StatelessWidget {
  const TestDiagnosticsPage({super.key, this.diagnostics});
  final TestDiagnostics? diagnostics;
  @override
  Widget build(BuildContext context) {
    final log = diagnostics ?? TestDiagnostics.shared;
    if (!log.enabled) {
      return const Scaffold(body: Center(child: Text('此构建未启用测试诊断')));
    }
    return ListenableBuilder(
      listenable: log,
      builder: (context, _) {
        final events = log.events;
        final latest = events.lastOrNull;
        return SettingsScaffold(
          title: '测试诊断',
          actions: [
            AppInfoDisclosure(
              label: '诊断记录说明',
              content:
                  '仅记录导入和播放准备阶段、路径、数量、耗时和错误类别，不读取系统日志或认证信息。保留最近${log.capacity}条，清空记录、退出学校会话或结束进程后清除。',
            ),
          ],
          children: [
            settingsGroup([
              Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: latest == null
                    ? const Text('暂无记录')
                    : AppKeyValueGroup(
                        rows: [
                          AppKeyValueRow(
                            label: '最近阶段',
                            value: _stageLabel(
                              TestEvent.values.byName(
                                latest['event'] as String,
                              ),
                            ),
                          ),
                          if (latest['count'] case final int count)
                            AppKeyValueRow(
                              label: '数量',
                              value: '$count',
                              tabular: true,
                            ),
                          if (latest['elapsedMs'] case final int ms)
                            AppKeyValueRow(
                              label: '耗时',
                              value: '$ms ms',
                              tabular: true,
                            ),
                        ],
                      ),
              ),
            ]),
            Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    var copied = false;
                    try {
                      await Clipboard.setData(
                        ClipboardData(text: log.export()),
                      );
                      copied = true;
                    } catch (_) {
                      /* Only a generic UI message; never log export data. */
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(copied ? '诊断记录已复制' : '复制失败，请重试'),
                        ),
                      );
                    }
                  },
                  icon: const AppIcon(AppIcons.copy),
                  label: const Text('复制诊断记录'),
                ),
                TextButton(onPressed: log.clear, child: const Text('清空记录')),
              ],
            ),
            if (latest != null) ...[
              const SizedBox(height: AppSpace.lg),
              settingsGroup([
                Material(
                  type: MaterialType.transparency,
                  child: AppExpansionTile(
                    title: Text('脱敏记录 · ${events.length} 条'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: SelectableText(log.export()),
                      ),
                    ],
                  ),
                ),
              ]),
            ],
          ],
        );
      },
    );
  }
}

String _stageLabel(TestEvent event) => switch (event) {
  TestEvent.directoryStart => '开始导入目录',
  TestEvent.catalogRequest => '请求目录',
  TestEvent.catalogReady => '目录就绪',
  TestEvent.pageRequest => '请求页面',
  TestEvent.pageReady => '页面就绪',
  TestEvent.directReady => '直连就绪',
  TestEvent.fallbackUnsupported => '不支持备用路径',
  TestEvent.authenticationNeeded => '需要认证',
  TestEvent.permissionDenied => '权限不足',
  TestEvent.invalidResponse => '响应无效',
  TestEvent.requestFailed => '请求失败',
  TestEvent.requestTimeout => '请求超时',
  TestEvent.cancelled => '已取消',
  TestEvent.bridgeFailed => '页面通信失败',
  TestEvent.importSaved => '导入已保存',
  TestEvent.importSaveFailed => '导入保存失败',
  TestEvent.unmatched => '未匹配课程',
  TestEvent.mediaPrepare => '准备播放',
  TestEvent.mediaReady => '播放就绪',
  TestEvent.mediaFailed => '播放准备失败',
  TestEvent.mediaNetwork => '播放网络异常',
  TestEvent.mediaBoundary => '播放来源受限',
  TestEvent.mediaWatermark => '水印或播放策略限制',
  TestEvent.accessAutomatic => '自动选择线路',
  TestEvent.accessDirect => '直连访问',
  TestEvent.accessWebVpn => 'WebVPN 访问',
  TestEvent.selectedDirect => '已选直连',
  TestEvent.selectedWebVpn => '已选 WebVPN',
  TestEvent.officialContextDirect => '官方页面直连',
  TestEvent.officialContextWebVpn => '官方页面 WebVPN',
  TestEvent.officialContextUnknown => '官方页面线路未知',
  TestEvent.upstreamConnectionFailed => '上游连接失败',
  TestEvent.inspectionFinished => '检查结束',
  TestEvent.scriptTimeout => '脚本超时',
  TestEvent.readBudgetExhausted => '达到读取上限',
};
