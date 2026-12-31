import '../../config/runtime_config.dart';
import '../../config/network_policy.dart';
import '../../design/app_tokens.dart';
import '../common/app_icons.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/schedule_controller.dart';
import '../../application/schedule_import_coordinator.dart';
import '../../domain/schedule.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/restricted_webview.dart';
import '../../platform/school_adapter.dart';
import '../../platform/school_urls.dart';
import '../../platform/session_epoch_guard.dart';
import '../../platform/classroom_session_cache.dart';
import '../../platform/webview_identity.dart';
import '../common/app_controls.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_route_selector.dart';
import '../auth/campus_login_page.dart';
import '../common/school_loading_view.dart';

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key, this.recoverUnreadable = false});
  final bool recoverUnreadable;
  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  InAppWebViewController? controller;
  late final ScheduleImportCoordinator _import;
  bool get running => _import.running;
  bool get busy => _import.busy;
  bool get waitingFile => _import.waitingFile;
  Timer? _returnTimer;
  CampusLoginTarget _entry = CampusLoginTarget.vpn;
  CampusLoginTarget? _authTarget;
  CampusLoginTarget? _waitingForSchool;
  bool _loginOpen = false;
  bool _pageLoading = true;
  bool _showSchoolPage = false;
  int _document = 0;

  bool get _connecting => _loginOpen || _waitingForSchool != null;

  late final VoidCallback _stopSessionListener;

  @override
  void initState() {
    super.initState();
    ClassroomSessionCache.shared.clear();
    _import =
        ScheduleImportCoordinator(
            adapter: SchoolAdapter(),
            schedule: () => ref.read(scheduleProvider.notifier),
            inspect: _inspect,
            setPopups: (enabled) async {
              await setImportWebViewPopups(controller, enabled);
            },
            authenticate: (address) =>
                _authenticate(campusLoginTargetFor(address, _entry)),
            chooseTable: _chooseTable,
            configureTerm: configureTerm,
            onImported: (term) => Navigator.pop(context, term),
            recoverUnreadable: widget.recoverUnreadable,
          )
          ..report('')
          ..addListener(_changed);
    _stopSessionListener = schoolSessionEpoch.listen(_sessionCleared);
  }

  @override
  void dispose() {
    _stopSessionListener();
    _returnTimer?.cancel();
    _import.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void update(String text) => _import.report(text);

  Future<void> stop() {
    _returnTimer?.cancel();
    _waitingForSchool = null;
    return _import.cancel();
  }

  void _sessionCleared() {
    _document++;
    unawaited(stop());
    update('学校会话已清除，离线课表保留。');
  }

  Future<void> _openEntryMenu(BuildContext anchor) async {
    final selected = await showAppRouteMenu<CampusLoginTarget>(
      context: context,
      anchorContext: anchor,
      headerTitle: '学校入口',
      selected: _entry,
      options: const [
        AppMenuOption(value: CampusLoginTarget.vpn, label: '学校 WebVPN'),
        AppMenuOption(value: CampusLoginTarget.portal, label: '数字北中医'),
        AppMenuOption(value: CampusLoginTarget.teaching, label: '教务系统（校内）'),
      ],
    );
    if (!mounted || busy || _connecting || selected == null) return;
    await _selectEntry(selected);
  }

  Future<void> _selectEntry(CampusLoginTarget entry) async {
    _entry = entry;
    _authTarget = null;
    _pageLoading = true;
    final stopping = stop();
    final operation = _import.operation;
    await stopping;
    if (!mounted || operation != _import.operation) return;
    update('');
    await controller?.loadUrl(urlRequest: URLRequest(url: WebUri(entry.entry)));
  }

  Future<void> _authenticate(CampusLoginTarget target) async {
    if (!mounted ||
        busy ||
        _connecting ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _authTarget = target;
    _loginOpen = true;
    final revision = schoolSessionEpoch.capture();
    try {
      final stopping = stop();
      final loginGeneration = _import.operation;
      await stopping;
      if (loginGeneration != _import.operation) return;
      if (!mounted || !schoolSessionEpoch.isCurrent(revision)) return;
      final available = await openCampusLogin(
        context,
        target: target,
        reason: '登录后返回课表导入',
      );
      if (!mounted ||
          !schoolSessionEpoch.isCurrent(revision) ||
          loginGeneration != _import.operation) {
        return;
      }
      if (!available) {
        update('已取消登录，离线课表保留。');
        return;
      }
      _waitingForSchool = target;
      _pageLoading = true;
      showAppNotice(context, '校园账号登录成功，正在返回${target.label}', success: true);
      update('校园账号登录成功，正在返回${target.label}。');
      _returnTimer = Timer(CampusLoginPolicy.pageTimeout, () {
        _waitingForSchool = null;
        update('学校页面暂未恢复，请先打开学期理论课表，再重试导入。');
      });
      await controller?.loadUrl(
        urlRequest: URLRequest(url: WebUri(target.entry)),
      );
    } catch (_) {
      if (!mounted || !schoolSessionEpoch.isCurrent(revision)) return;
      _returnTimer?.cancel();
      _waitingForSchool = null;
      update('学校登录暂未完成，请重试。离线课表保留。');
    } finally {
      if (mounted) setState(() => _loginOpen = false);
    }
  }

  void _authenticationNeeded(CampusLoginTarget target) {
    _authTarget = target;
    if (!running || waitingFile) {
      unawaited(stop());
      update('需要登录');
    } else {
      unawaited(_authenticate(target));
    }
  }

  Future<bool> _isAuthentication(
    InAppWebViewController web,
    String? address,
  ) async {
    if (campusLoginDocument(address)) return true;
    if (!CampusLoginTarget.vpn.isDestination(address)) return false;
    try {
      return await web.evaluateJavascript(source: campusVpnLoginScript) == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _pageLoaded(
    InAppWebViewController web,
    WebUri? url, {
    required bool complete,
  }) async {
    if (!mounted || !sameWebViewController(web, controller)) return;
    final document = ++_document;
    final address = url?.toString();
    final authentication = await _isAuthentication(web, address);
    if (!mounted ||
        !sameWebViewController(web, controller) ||
        document != _document) {
      return;
    }
    final queued = _waitingForSchool;
    if (queued != null) {
      if (authentication) {
        _returnTimer?.cancel();
        _waitingForSchool = null;
        _authTarget = campusLoginTargetFor(address, _entry);
        update('学校页面仍需登录，请重试。离线课表保留。');
      } else if (complete && queued.isDestination(address)) {
        _returnTimer?.cancel();
        _waitingForSchool = null;
        _authTarget = null;
        update('已登录 · 请再次点击导入');
      }
    } else if (authentication && !_loginOpen) {
      _authenticationNeeded(campusLoginTargetFor(address, _entry));
    } else if (_authTarget != null &&
        schoolUrl(address ?? '') &&
        !authentication) {
      setState(() => _authTarget = null);
    }
    if (complete || authentication) {
      if (_pageLoading && mounted) setState(() => _pageLoading = false);
    }
    if (!authentication && complete) {
      unawaited(resizeWeb(web, report: false));
    }
  }

  void _pageFailed(String message) {
    _pageLoading = false;
    if (running) unawaited(_import.cancel());
    if (_waitingForSchool != null) {
      _returnTimer?.cancel();
      _waitingForSchool = null;
    }
    update(message);
  }

  Future<ImportDocument> _inspect({required bool pageRead}) async {
    final web = controller!;
    final document = _document;
    final operation = _import.operation;
    void checkDocument() {
      if (!mounted ||
          operation != _import.operation ||
          !sameWebViewController(web, controller) ||
          document != _document) {
        throw const ImportDocumentChanged();
      }
    }

    final address = (await web.getUrl())?.toString() ?? '';
    checkDocument();
    final authentication = await _isAuthentication(web, address);
    checkDocument();
    return (
      address: address,
      authentication: authentication,
      evaluate: () async {
        final String source;
        if (pageRead) {
          final coverage = await rootBundle.loadString(AppAssets.coverage);
          final extraction = await rootBundle.loadString(AppAssets.extract);
          source = '($coverage)($extraction)';
        } else {
          source = await rootBundle.loadString(AppAssets.exportNavigation);
        }
        checkDocument();
        final result = await web.evaluateJavascript(source: source);
        // Navigation may itself have opened a new document.
        if (pageRead) checkDocument();
        if (result is String) return jsonDecode(result) as Map<String, dynamic>;
        return Map<String, dynamic>.from(result as Map);
      },
    );
  }

  Future<void> _requestImport({bool pageRead = false}) async {
    if (busy || _connecting || controller == null) return;
    final target = _authTarget;
    if (target != null) {
      await _authenticate(target);
      return;
    }
    await (pageRead ? _import.extract() : _import.start());
  }

  Future<void> _download(DownloadStartRequest request) async {
    if (!mounted || _connecting || _authTarget != null) return;
    await _import.download(request.url.toString(), request.userAgent ?? '');
  }

  Future<int?> _chooseTable(List<int> counts) => showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('选择要导入的课表'),
      children: [
        for (var i = 0; i < counts.length; i++)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, i),
            child: Text('表格 ${i + 1}，${counts[i]} 个源单元格'),
          ),
      ],
    ),
  );

  Future<ImportTerm?> configureTerm(String detected) async {
    final term = TextEditingController(text: detected);
    final monday = GlobalKey<FormFieldState<DateTime>>();
    final form = GlobalKey<FormState>();
    try {
      return await showDialog<(String, DateTime)>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('首次设置学期起点'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: term,
                    enabled: detected.isEmpty,
                    decoration: const InputDecoration(
                      labelText: '学期',
                      hintText: '2027-2028-1',
                    ),
                    validator: (v) =>
                        RegExp(r'^20\d{2}-20\d{2}-[12]$').hasMatch(v ?? '')
                        ? null
                        : '请填写有效学期',
                  ),
                  const SizedBox(height: 16),
                  ImportMondayField(fieldKey: monday),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, (
                    term.text,
                    monday.currentState!.value!,
                  ));
                }
              },
              child: const Text('设置并导入'),
            ),
          ],
        ),
      );
    } finally {
      term.dispose();
    }
  }

  Future<void> resizeWeb(
    InAppWebViewController? web, {
    double? factor,
    bool report = true,
  }) async {
    if (web == null) return;
    try {
      if (factor == null) {
        // Only layout dimensions, never form fields or authentication state.
        final source = await rootBundle.loadString(AppAssets.viewport);
        final result = await web
            .callAsyncJavaScript(functionBody: source)
            .timeout(ImportPolicy.viewportTimeout);
        final raw = result?.value;
        if (raw is! String || raw.length > 256) return;
        final sizes = jsonDecode(raw) as Map;
        final viewport = (sizes['viewport'] as num).toDouble();
        final content = (sizes['content'] as num).toDouble();
        if (!viewport.isFinite ||
            !content.isFinite ||
            viewport <= 0 ||
            content <= 0) {
          return;
        }
        factor = (viewport / content).clamp(.1, 3.0).toDouble();
      }
      await web.zoomBy(zoomFactor: factor);
    } catch (_) {
      if (mounted && report) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('页面缩放暂不可用，请尝试双指缩放。')));
      }
    }
  }

  Widget webTools(InAppWebViewController? Function() web) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        tooltip: '缩小网页',
        onPressed: () => resizeWeb(web(), factor: .8),
        icon: const AppIcon(AppIcons.zoomOut),
      ),
      TextButton.icon(
        onPressed: () => resizeWeb(web()),
        icon: const AppIcon(AppIcons.zoomFit),
        label: const Text('适应宽度'),
      ),
      IconButton(
        tooltip: '放大网页',
        onPressed: () => resizeWeb(web(), factor: 1.25),
        icon: const AppIcon(AppIcons.zoomIn),
      ),
    ],
  );

  Future<void> popup(int id) async {
    final operation = _import.operation;
    InAppWebViewController? popupController;
    final target = await Navigator.of(context).push<CampusLoginTarget>(
      MaterialPageRoute<CampusLoginTarget>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('学校页面'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: webTools(() => popupController),
            ),
          ),
          body: SafeArea(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                if (operation == _import.operation) {
                  _import.manualExportGesture();
                }
              },
              child: RestrictedWebViewGate(
                builder: (_) => InAppWebView(
                  windowId: id,
                  initialSettings: settings(),
                  onWebViewCreated: (web) => popupController = web,
                  onLoadStop: (web, url) {
                    final address = url?.toString();
                    if (campusLoginDocument(address) &&
                        context.mounted &&
                        ModalRoute.of(context)?.isCurrent == true) {
                      Navigator.pop(
                        context,
                        campusLoginTargetFor(address, _entry),
                      );
                    } else {
                      unawaited(resizeWeb(web, report: false));
                    }
                  },
                  shouldOverrideUrlLoading: (_, action) async =>
                      authenticationUrl(action.request.url?.toString() ?? '')
                      ? NavigationActionPolicy.ALLOW
                      : NavigationActionPolicy.CANCEL,
                  onDownloadStartRequest: (web, request) async {
                    if (!context.mounted ||
                        !sameWebViewController(web, popupController) ||
                        ModalRoute.of(context)?.isCurrent != true) {
                      return;
                    }
                    Navigator.pop(context);
                    if (operation == _import.operation) {
                      await _download(request);
                    }
                  },
                  onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
                  onPermissionRequest: denyWebViewPermission,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && operation == _import.operation && target != null) {
      _authenticationNeeded(target);
    }
  }

  InAppWebViewSettings settings() => restrictedWebViewSettings(
    preferredContentMode: UserPreferredContentMode.DESKTOP,
    useOnDownloadStart: true,
    supportMultipleWindows: true,
    javaScriptCanOpenWindowsAutomatically: running,
  );
  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return Scaffold(
        appBar: AppBar(title: const Text('导入课表')),
        body: const Center(child: Text('当前仅 Android 已接入官方 XLS 解析。')),
      );
    }
    final separateRoute =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(AppType.body) > AppType.body ||
        _showSchoolPage;
    final route = AppRouteSelector(
      label: _entry.label,
      buttonKey: const ValueKey('import-route'),
      preferLabel: separateRoute,
      maxWidth: separateRoute
          ? MediaQuery.sizeOf(context).width - AppSpace.xl * 2
          : AppHeader.routeMenuMaxWidth,
      onOpen: busy || _connecting ? null : _openEntryMenu,
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_showSchoolPage ? '学校官方页面' : '导入课表'),
          bottom: _authTarget == null && _showSchoolPage
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: webTools(() => controller),
                )
              : null,
          actions: [
            if (_authTarget == null && _showSchoolPage)
              IconButton(
                key: const ValueKey('import-hide-school-page'),
                onPressed: () => setState(() => _showSchoolPage = false),
                tooltip: '隐藏网页',
                icon: const AppIcon(AppIcons.close),
              ),
            if (!separateRoute)
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.md),
                child: route,
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (separateRoute)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                    ),
                    child: route,
                  ),
                ),
              if (_import.status.isNotEmpty)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Text(_import.status),
                ),
              if (_authTarget == null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: busy || _connecting
                            ? null
                            : running
                            ? () {
                                unawaited(_import.cancel('自动导入已暂停。'));
                              }
                            : _requestImport,
                        icon: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : AppIcon(
                                running ? AppIcons.pause : AppIcons.download,
                              ),
                        label: Text(
                          running
                              ? '暂停导入'
                              : busy
                              ? '正在校验'
                              : '自动导入',
                        ),
                      ),
                      if (!running && !busy && !_connecting)
                        TextButton(
                          onPressed: () => _requestImport(pageRead: true),
                          child: const Text('页面读取（备用）'),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final covered = _authTarget != null || !_showSchoolPage;
                    final waitingTitle = busy
                        ? '正在读取并校验课表'
                        : waitingFile
                        ? '正在等待学校导出课表'
                        : running
                        ? '正在导航至学期理论课表'
                        : _pageLoading || _connecting
                        ? '正在连接学校课表页面'
                        : '课表页面已就绪';
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        ExcludeSemantics(
                          excluding: covered,
                          child: ExcludeFocus(
                            excluding: covered,
                            child: IgnorePointer(
                              ignoring: covered,
                              child: Listener(
                                behavior: HitTestBehavior.translucent,
                                onPointerDown: (_) =>
                                    _import.manualExportGesture(),
                                child: RestrictedWebViewGate(
                                  builder: (_) => InAppWebView(
                                    initialUrlRequest: URLRequest(
                                      url: WebUri(_entry.entry),
                                    ),
                                    initialSettings: settings(),
                                    onWebViewCreated: (value) =>
                                        controller = value,
                                    onLoadStart: (_, _) => setState(() {
                                      _document++;
                                      _pageLoading = true;
                                    }),
                                    onPageCommitVisible: (web, url) =>
                                        _pageLoaded(web, url, complete: false),
                                    onLoadStop: (web, url) =>
                                        _pageLoaded(web, url, complete: true),
                                    shouldOverrideUrlLoading:
                                        (_, action) async {
                                          if (authenticationUrl(
                                            action.request.url?.toString() ??
                                                '',
                                          )) {
                                            return NavigationActionPolicy.ALLOW;
                                          }
                                          update('已阻止学校及指定认证域名以外的跳转。');
                                          return NavigationActionPolicy.CANCEL;
                                        },
                                    onCreateWindow: (_, action) async {
                                      if (busy ||
                                          _connecting ||
                                          (!running &&
                                              action.hasGesture != true)) {
                                        return false;
                                      }
                                      if (action.hasGesture == true) {
                                        _import.manualExportGesture();
                                      }
                                      unawaited(popup(action.windowId));
                                      return true;
                                    },
                                    onDownloadStartRequest: (web, request) {
                                      if (sameWebViewController(
                                        web,
                                        controller,
                                      )) {
                                        unawaited(_download(request));
                                      }
                                    },
                                    onReceivedServerTrustAuthRequest:
                                        (web, challenge) async {
                                          _pageFailed('学校连接的证书未通过校验，已停止加载。');
                                          return cancelWebViewServerTrust(
                                            web,
                                            challenge,
                                          );
                                        },
                                    onReceivedError: (web, request, error) {
                                      if (request.isForMainFrame == true) {
                                        _pageFailed(
                                          '网页未能加载，请检查网络或切换学校入口。旧课表不受影响。',
                                        );
                                      }
                                    },
                                    onReceivedHttpError: (web, request, _) {
                                      if (request.isForMainFrame == true) {
                                        _pageFailed('学校服务暂时无法打开，请稍后重试。离线课表保留。');
                                      }
                                    },
                                    onPermissionRequest: denyWebViewPermission,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (covered)
                          Positioned.fill(
                            child: ColoredBox(
                              color: Theme.of(context).colorScheme.surface,
                              child: _authTarget != null
                                  ? Center(
                                      child: AppActionButton(
                                        label: '登录校园账号',
                                        prominent: true,
                                        icon: AppIcons.globe,
                                        onPressed:
                                            _authTarget == null ||
                                                busy ||
                                                _connecting ||
                                                running
                                            ? null
                                            : () => _authenticate(_authTarget!),
                                      ),
                                    )
                                  : SchoolPageLoadingView(
                                      animate:
                                          _pageLoading ||
                                          _connecting ||
                                          running ||
                                          busy,
                                      icon: AppIcons.calendar,
                                      title: waitingTitle,
                                      openSchoolButtonKey: const ValueKey(
                                        'import-open-school-page',
                                      ),
                                      onOpenSchoolPage: () => setState(
                                        () => _showSchoolPage = true,
                                      ),
                                    ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An empty value stays empty until the user explicitly selects a Monday.
class ImportMondayField extends StatelessWidget {
  const ImportMondayField({super.key, required this.fieldKey});
  final GlobalKey<FormFieldState<DateTime>> fieldKey;

  @override
  Widget build(BuildContext context) => FormField<DateTime>(
    key: fieldKey,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (value) => value?.weekday == DateTime.monday ? null : '请选择周一',
    builder: (field) {
      Future<void> chooseMonday() async {
        final picked = await showDatePicker(
          context: context,
          initialDate: field.value,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
          initialEntryMode: DatePickerEntryMode.calendarOnly,
          selectableDayPredicate: (date) => date.weekday == DateTime.monday,
          helpText: '第1周周一',
          confirmText: '选择',
          cancelText: '取消',
        );
        if (field.mounted && picked != null) field.didChange(picked);
      }

      final value = field.value == null ? '选择日期' : isoDate(field.value!);
      return Semantics(
        button: true,
        label: '第1周周一',
        value: value,
        hint: field.errorText,
        excludeSemantics: true,
        onTap: chooseMonday,
        child: InkWell(
          onTap: chooseMonday,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '第1周周一',
              errorText: field.errorText,
              suffixIcon: const AppIcon(AppIcons.calendar),
            ),
            child: Text(value),
          ),
        ),
      );
    },
  );
}
