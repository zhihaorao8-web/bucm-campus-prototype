import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../design/app_tokens.dart';
import '../../platform/classroom_access.dart';
import '../../platform/classroom_session_cache.dart';
import '../../platform/restricted_webview.dart';
import '../common/app_icons.dart';

enum ClassroomTabPurpose { browse, records, playback }

class ClassroomSchoolTab {
  ClassroomSchoolTab({
    this.windowId,
    required this.purpose,
    InAppWebViewKeepAlive? retained,
  }) : retained = retained ?? InAppWebViewKeepAlive();
  final InAppWebViewKeepAlive retained;
  final int? windowId;
  ClassroomTabPurpose purpose;
  InAppWebViewController? controller;
  bool routed = false;
  bool advancing = false, navigationStopped = false;
  int entryHops = 0;
  Timer? loadTimer;
  Timer? redirectTimer;
  int ccLoads = 0;
  int loadCycles = 0;
  String? dedicatedTarget;
  bool dedicatedRecovered = false, loadTimedOut = false, gateFailed = false;
  bool readsStopped = false;

  void cancelTimers() {
    loadTimer?.cancel();
    loadTimer = null;
    redirectTimer?.cancel();
    redirectTimer = null;
  }
}

// Dispose only after the old platform widgets have detached.
void releaseClassroomTabs(
  Iterable<ClassroomSchoolTab> removed,
  ClassroomSessionCache cache,
) {
  for (final tab in removed) {
    tab.cancelTimers();
  }
  final handles = removed.map((tab) => tab.retained).toList();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final handle in handles) {
      cache.release(handle);
    }
  });
}

extension ClassroomTabLifecycle on List<ClassroomSchoolTab> {
  void clearTabs(ClassroomSessionCache cache) {
    releaseClassroomTabs(this, cache);
    clear();
  }

  void trimTabs(int keep, ClassroomSessionCache cache) {
    releaseClassroomTabs(skip(keep), cache);
    removeRange(keep, length);
  }
}

class ClassroomWebViewShell extends StatelessWidget {
  const ClassroomWebViewShell({
    super.key,
    required this.tabs,
    required this.active,
    required this.entry,
    required this.loading,
    required this.busy,
    required this.message,
    this.courseCenterOnly = false,
    required this.webBack,
    required this.retryCurrent,
    this.retryLabel = '继续导入',
    required this.closeWeb,
    required this.connect,
    required this.onWebViewCreated,
    required this.shouldOverrideUrlLoading,
    required this.onLoadStart,
    required this.onPageCommitVisible,
    required this.onLoadStop,
    required this.onUpdateVisitedHistory,
    required this.onTitleChanged,
    required this.onCreateWindow,
    required this.onCloseWindow,
    required this.onTrustFailure,
    required this.onDownloadBlocked,
    required this.onReceivedError,
    this.onGateError,
  });

  final List<ClassroomSchoolTab> tabs;
  final int active;
  final String? entry;
  final bool loading;
  final bool busy;
  final String? message;
  final bool courseCenterOnly;
  final VoidCallback webBack;
  final VoidCallback retryCurrent;
  final String retryLabel;
  final VoidCallback closeWeb;
  final ValueChanged<ClassroomAccess> connect;
  final Future<void> Function(ClassroomSchoolTab, InAppWebViewController)
  onWebViewCreated;
  final Future<NavigationActionPolicy> Function(
    ClassroomSchoolTab,
    NavigationAction,
  )
  shouldOverrideUrlLoading;
  final void Function(ClassroomSchoolTab, WebUri?) onLoadStart;
  final void Function(ClassroomSchoolTab) onPageCommitVisible;
  final void Function(ClassroomSchoolTab) onLoadStop;
  final void Function(ClassroomSchoolTab) onUpdateVisitedHistory;
  final void Function(ClassroomSchoolTab) onTitleChanged;
  final Future<bool> Function(ClassroomSchoolTab, CreateWindowAction)
  onCreateWindow;
  final void Function(ClassroomSchoolTab) onCloseWindow;
  final void Function(ClassroomSchoolTab) onTrustFailure;
  final void Function(String) onDownloadBlocked;
  final void Function(ClassroomSchoolTab, WebResourceRequest, WebResourceError)
  onReceivedError;
  final void Function(ClassroomSchoolTab, Object)? onGateError;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('学校官方页面'),
      leading: IconButton(
        onPressed: webBack,
        icon: const AppIcon(AppIcons.arrowBack),
      ),
      actions: [
        if (!courseCenterOnly)
          PopupMenuButton<ClassroomAccess>(
            icon: const AppIcon(AppIcons.moreVertical),
            tooltip: '学校访问方式',
            onSelected: (mode) => connect(mode),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: ClassroomAccess.automatic,
                child: Text('自动选择（重新检测）'),
              ),
              PopupMenuItem(
                value: ClassroomAccess.vpn,
                child: Text('校外访问（学校 WebVPN）'),
              ),
              PopupMenuItem(
                value: ClassroomAccess.direct,
                child: Text('数字北中医（直接访问）'),
              ),
            ],
          ),
        if (!courseCenterOnly)
          IconButton(
            tooltip: retryLabel,
            onPressed:
                busy || tabs[active].purpose == ClassroomTabPurpose.playback
                ? null
                : retryCurrent,
            icon: const AppIcon(AppIcons.refresh),
          ),
        IconButton(
          tooltip: '返回课程',
          onPressed: closeWeb,
          icon: const AppIcon(AppIcons.close),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (loading || busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Text(
              message ??
                  '请在官方页面完成认证并进入课程平台。WebVPN 中可打开“智慧教学平台”；也可从数字北中医应用中心进入。',
            ),
          ),
          if (!courseCenterOnly &&
              !busy &&
              tabs[active].purpose != ClassroomTabPurpose.playback)
            TextButton.icon(
              onPressed: retryCurrent,
              icon: const AppIcon(AppIcons.refresh),
              label: Text(retryLabel),
            ),
          Expanded(
            child: Stack(
              children: [
                for (final tab in tabs)
                  Positioned.fill(
                    key: ObjectKey(tab),
                    child: Offstage(
                      offstage: tabs[active] != tab,
                      child: RestrictedWebViewGate(
                        errorBuilder: (_, error) {
                          if (onGateError != null && !tab.gateFailed) {
                            tab.gateFailed = true;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              onGateError!(tab, error);
                            });
                          }
                          return const Center(
                            child: Text('学校网页组件初始化失败，请返回重试。'),
                          );
                        },
                        builder: (_) => InAppWebView(
                          keepAlive: tab.retained,
                          windowId: tab.windowId,
                          initialUrlRequest: tab.windowId == null
                              ? URLRequest(url: WebUri(entry!))
                              : null,
                          initialSettings: restrictedWebViewSettings(
                            preferredContentMode:
                                UserPreferredContentMode.DESKTOP,
                            supportMultipleWindows: true,
                            useOnDownloadStart: true,
                          ),
                          onWebViewCreated: (web) => onWebViewCreated(tab, web),
                          shouldOverrideUrlLoading: (_, action) =>
                              shouldOverrideUrlLoading(tab, action),
                          onLoadStart: (_, url) => onLoadStart(tab, url),
                          onPageCommitVisible: (_, _) =>
                              onPageCommitVisible(tab),
                          onLoadStop: (_, _) => onLoadStop(tab),
                          onUpdateVisitedHistory: (_, _, _) =>
                              onUpdateVisitedHistory(tab),
                          onTitleChanged: (_, _) => onTitleChanged(tab),
                          onCreateWindow: (_, action) =>
                              onCreateWindow(tab, action),
                          onCloseWindow: (_) => onCloseWindow(tab),
                          onReceivedServerTrustAuthRequest:
                              (web, challenge) async {
                                onTrustFailure(tab);
                                return cancelWebViewServerTrust(web, challenge);
                              },
                          onPermissionRequest: denyWebViewPermission,
                          onDownloadStartRequest: (_, _) =>
                              onDownloadBlocked('这里只支持在线观看，不下载课程资料。'),
                          onReceivedError: (_, request, error) =>
                              onReceivedError(tab, request, error),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
