import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/network_policy.dart';
import '../domain/teaching_exam.dart';
import 'campus_login_navigation.dart';
import 'school_adapter.dart';

enum TeachingExamStatus {
  idle,
  loading,
  ready,
  login,
  empty,
  results,
  unavailable,
  unsupported,
}

bool validExamTerm(String value) {
  final match = RegExp(r'^(\d{4})-(\d{4})-[1-3]$').firstMatch(value);
  return match != null && int.parse(match[2]!) == int.parse(match[1]!) + 1;
}

final _resourcePrefix = RegExp(r'^/https/[a-f0-9]{24,128}$');
final _vpnCasPath = RegExp(r'^/https/[a-f0-9]{24,128}/cas/login$');
const _studentHome = '/jsxsd/framework/xsMain_bzy.html';
final _vpnLegacyStudentHome = RegExp(
  r'^/http/[a-f0-9]{24,128}/jsxsd/framework/xsMain_bzy\.html$',
);

/// Replace the observed legacy student-home redirect with the HTTPS teaching
/// resource already selected from the portal. Never follow the HTTP tunnel.
Uri? upgradeTeachingExamVpnStudentHome(String? address, String resourcePrefix) {
  if (!_resourcePrefix.hasMatch(resourcePrefix) ||
      !CampusLoginTarget.vpn.allows(address)) {
    return null;
  }
  final uri = Uri.parse(address!);
  if (uri.host != SchoolEndpoints.vpnHost ||
      !_vpnLegacyStudentHome.hasMatch(uri.path)) {
    return null;
  }
  return Uri.https(SchoolEndpoints.vpnHost, '$resourcePrefix$_studentHome');
}

/// WebVPN can send the selected undergraduate service through its CAS relay.
/// A relay for any other service does not belong to the exam session.
bool teachingExamVpnServiceLogin(String? address) {
  if (!CampusLoginTarget.vpn.allows(address)) return false;
  final uri = Uri.parse(address!);
  if (uri.host != SchoolEndpoints.vpnHost || !_vpnCasPath.hasMatch(uri.path)) {
    return false;
  }
  final services = uri.queryParametersAll['service'];
  if (services == null ||
      services.length != 1 ||
      !CampusLoginTarget.teaching.allows(services.single)) {
    return false;
  }
  final service = Uri.parse(services.single);
  return service.host == SchoolEndpoints.teachingHost &&
      !service.hasQuery &&
      !service.hasFragment &&
      const {'', '/', '/jsxsd/', _studentHome}.contains(service.path);
}

/// Foreground view ownership and official school form session for one exam page.
/// It returns only business fields. Login always stays in the caller's visible route.
class TeachingExamSession extends ChangeNotifier {
  TeachingExamSession() {
    SchoolAdapter.sessionChanges.addListener(_sessionChanged);
  }

  TeachingExamStatus get status => _status;
  CampusLoginTarget get target => _target;
  List<String> get terms => _terms;
  String? get selectedTerm => _selectedTerm;
  List<TeachingExam> get records => _records;
  String get officialEntry =>
      _queryAddress?.toString() ??
      (_prefix.isEmpty ? _target.entry : 'https://${_target.host}$_prefix/');

  TeachingExamStatus _status = TeachingExamStatus.idle;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  List<String> _terms = const [];
  String? _selectedTerm;
  List<TeachingExam> _records = const [];
  HeadlessInAppWebView? _view;
  InAppWebViewController? _web;
  Uri? _queryAddress;
  String _prefix = '';
  String? _script;
  int _generation = 0;
  bool _disposed = false;

  bool _active(int generation) => !_disposed && generation == _generation;

  void _set(TeachingExamStatus value) {
    _status = value;
    notifyListeners();
  }

  void _stop() {
    _generation++;
    final view = _view;
    _view = null;
    _web = null;
    if (view != null) unawaited(view.dispose().catchError((Object _) {}));
  }

  void _clear() {
    _stop();
    _terms = const [];
    _selectedTerm = null;
    _records = const [];
    _queryAddress = null;
    _prefix = '';
  }

  void _sessionChanged() {
    _clear();
    _set(TeachingExamStatus.idle);
  }

  void cancel() {
    if (_disposed) return;
    _clear();
    _set(TeachingExamStatus.idle);
  }

  /// Used by the visible official-page fallback, with the same source boundary.
  bool allowsNavigation(String? address) {
    if (!_target.allows(address)) return false;
    final uri = Uri.parse(address!);
    if (uri.host != SchoolEndpoints.vpnHost) return true;
    if (_target.isDestination(address) || campusLoginDocument(address)) {
      return true;
    }
    return _prefix.isNotEmpty &&
        (uri.path == _prefix ||
            uri.path.startsWith('$_prefix/') ||
            teachingExamVpnServiceLogin(address));
  }

  Future<void> connect(CampusLoginTarget target) async {
    if (_disposed ||
        (target != CampusLoginTarget.teaching &&
            target != CampusLoginTarget.vpn)) {
      return;
    }
    _clear();
    _target = target;
    final generation = _generation;
    _set(TeachingExamStatus.loading);
    try {
      _script ??= await rootBundle.loadString(TeachingExamPolicy.asset);
      if (!_active(generation)) return;
      final created = Completer<InAppWebViewController>();
      final failure = Completer<TeachingExamStatus>();
      var httpsUpgrades = 0;
      String? committedAddress;
      void fail(TeachingExamStatus status) {
        if (_active(generation) && !failure.isCompleted) {
          failure.complete(status);
        }
      }

      final view = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(target.entry)),
        initialSettings: InAppWebViewSettings(
          preferredContentMode: UserPreferredContentMode.DESKTOP,
          javaScriptEnabled: true,
          domStorageEnabled: true,
          useShouldOverrideUrlLoading: true,
          allowFileAccess: false,
          allowContentAccess: false,
          thirdPartyCookiesEnabled: false,
          saveFormData: false,
          isInspectable: false,
          javaScriptCanOpenWindowsAutomatically: false,
          supportMultipleWindows: true,
          mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
        ),
        onWebViewCreated: (web) {
          if (!created.isCompleted) created.complete(web);
        },
        onLoadStart: (_, _) => committedAddress = null,
        onPageCommitVisible: (_, url) => committedAddress = url?.toString(),
        onLoadStop: (_, url) {
          final address = url?.toString();
          committedAddress = address;
          if (target == CampusLoginTarget.vpn &&
              url?.host == target.host &&
              campusLoginDocument(address)) {
            fail(TeachingExamStatus.login);
          }
        },
        shouldOverrideUrlLoading: (web, action) async {
          if (!_active(generation)) return NavigationActionPolicy.CANCEL;
          final address = action.request.url?.toString();
          final upgraded = target == CampusLoginTarget.vpn
              ? upgradeTeachingExamVpnStudentHome(address, _prefix)
              : target.upgradeSameHostHttps(address);
          if (upgraded != null && action.isForMainFrame) {
            if (++httpsUpgrades <= CampusLoginPolicy.maxHttpsUpgrades) {
              await web.loadUrl(
                urlRequest: URLRequest(url: WebUri.uri(upgraded)),
              );
            } else {
              fail(TeachingExamStatus.unsupported);
            }
            return NavigationActionPolicy.CANCEL;
          }
          if (allowsNavigation(address)) return NavigationActionPolicy.ALLOW;
          if (action.isForMainFrame) fail(TeachingExamStatus.unsupported);
          return NavigationActionPolicy.CANCEL;
        },
        onCreateWindow: (_, _) async => false,
        onReceivedError: (_, request, _) {
          final address = request.url.toString();
          final replaced =
              target.upgradeSameHostHttps(address) != null ||
              (target == CampusLoginTarget.vpn &&
                  upgradeTeachingExamVpnStudentHome(address, _prefix) != null);
          if (request.isForMainFrame == true && !replaced) {
            fail(TeachingExamStatus.unavailable);
          }
        },
        onReceivedHttpError: (_, request, _) {
          if (request.isForMainFrame == true) {
            fail(TeachingExamStatus.unavailable);
          }
        },
        onReceivedServerTrustAuthRequest: (_, _) async {
          fail(TeachingExamStatus.unavailable);
          return ServerTrustAuthResponse(
            action: ServerTrustAuthResponseAction.CANCEL,
          );
        },
        onPermissionRequest: (_, request) async => PermissionResponse(
          resources: request.resources,
          action: PermissionResponseAction.DENY,
        ),
      );
      _view = view;
      Future<TeachingExamStatus> start() async {
        await view.run();
        final web = await created.future;
        if (!_active(generation)) {
          await view.dispose();
          return TeachingExamStatus.idle;
        }
        _web = web;
        return _discover(
          web,
          generation,
          target,
          failure,
          () => committedAddress,
        );
      }

      final result = await Future.any([
        start(),
        failure.future,
      ]).timeout(TeachingExamPolicy.timeout);
      if (!_active(generation)) return;
      if (result != TeachingExamStatus.ready) _stop();
      _set(result);
    } catch (_) {
      if (_active(generation)) {
        _stop();
        _set(TeachingExamStatus.unavailable);
      }
    }
  }

  Future<TeachingExamStatus> _discover(
    InAppWebViewController web,
    int generation,
    CampusLoginTarget target,
    Completer<TeachingExamStatus> failure,
    String? Function() committedAddress,
  ) async {
    while (_active(generation) && !failure.isCompleted) {
      final uri = await web.getUrl();
      if (!_active(generation) || failure.isCompleted) break;
      final address = uri?.toString();
      // Android can expose the next URL while the previous page still owns the DOM.
      if (address != null &&
          address == committedAddress() &&
          target.allows(address)) {
        final current = Uri.parse(address);
        final query = _queryAddress;
        if (query != null &&
            current.origin == query.origin &&
            current.path == query.path) {
          final result = await _evaluate(web, current.origin, 'terms');
          if (!_active(generation) || failure.isCompleted) break;
          if (result['status'] == 'ready') {
            final terms = (result['terms'] as List).cast<String>();
            if (terms.isEmpty ||
                terms.length > 128 ||
                !terms.every(validExamTerm)) {
              return TeachingExamStatus.unsupported;
            }
            _terms = List.unmodifiable(terms);
            _selectedTerm = terms.contains(result['selected'])
                ? result['selected'] as String
                : null;
            return TeachingExamStatus.ready;
          }
          if (result['status'] == 'unsupported') {
            return TeachingExamStatus.unsupported;
          }
          if (result['status'] == 'login') return TeachingExamStatus.login;
        } else if (query == null &&
            _prefix.isEmpty &&
            target == CampusLoginTarget.vpn &&
            target.isDestination(address)) {
          final response = await _evaluate(web, current.origin, 'portal');
          if (!_active(generation) || failure.isCompleted) break;
          if (response['status'] == 'resource') {
            final prefix = response['prefix'];
            if (prefix is! String || !_resourcePrefix.hasMatch(prefix)) {
              return TeachingExamStatus.unsupported;
            }
            _prefix = prefix;
            await web.loadUrl(
              urlRequest: URLRequest(url: WebUri('${current.origin}$prefix/')),
            );
          } else if (response['status'] == 'login') {
            return TeachingExamStatus.login;
          } else if (response['status'] == 'unsupported') {
            return TeachingExamStatus.unsupported;
          }
        } else if (query == null &&
            current.host == target.host &&
            current.path == '$_prefix$_studentHome') {
          await _loadQuery(web, current.origin);
        } else if (campusLoginDocument(address) ||
            (_prefix.isNotEmpty && teachingExamVpnServiceLogin(address)) ||
            (current.host == target.host && current.path == '/jsxsd/')) {
          // Wait for actual DOM evidence, so a CAS redirect with a valid session can finish.
          final isLogin = await web.evaluateJavascript(
            source: '''
            (() => document.readyState !== 'loading' &&
              (/新教务系统|用户登录|扫码登录|统一认证扫码|CAS统一身份认证登录/.test(document.body?.innerText ?? '') ||
                !!document.querySelector('input[type=password], #qrcode')))()
          ''',
          );
          if (isLogin == true) {
            // The gateway is already authenticated. The resource's own form
            // stays available through the visible official-page fallback.
            return teachingExamVpnServiceLogin(address)
                ? TeachingExamStatus.unsupported
                : TeachingExamStatus.login;
          }
        }
      }
      await Future<void>.delayed(TeachingExamPolicy.pollInterval);
    }
    return TeachingExamStatus.unavailable;
  }

  Future<void> _loadQuery(InAppWebViewController web, String origin) async {
    final address = Uri.parse('$origin$_prefix${TeachingExamPolicy.queryPath}');
    _queryAddress = address;
    await web.loadUrl(urlRequest: URLRequest(url: WebUri.uri(address)));
  }

  Future<Map<String, dynamic>> _evaluate(
    InAppWebViewController web,
    String origin,
    String command, [
    String? term,
  ]) async {
    final result = await web.callAsyncJavaScript(
      functionBody: _script!,
      arguments: {
        'origin': origin,
        'prefix': _prefix,
        'command': command,
        'term': term,
      },
    );
    if (result?.error != null) return const {'status': 'unsupported'};
    final value = result?.value;
    return value is Map
        ? Map<String, dynamic>.from(value)
        : const {'status': 'waiting'};
  }

  Future<void> query(String term) async {
    final web = _web;
    final address = _queryAddress;
    if (_disposed ||
        _status == TeachingExamStatus.loading ||
        web == null ||
        address == null ||
        !_terms.contains(term)) {
      return;
    }
    final generation = _generation;
    _selectedTerm = term;
    _records = const [];
    _set(TeachingExamStatus.loading);
    try {
      final result = await _evaluate(
        web,
        address.origin,
        'query',
        term,
      ).timeout(TeachingExamPolicy.timeout);
      if (!_active(generation)) return;
      switch (result['status']) {
        case 'empty':
          _set(TeachingExamStatus.empty);
        case 'results':
          final rows = result['records'] as List;
          if (rows.isEmpty || rows.length > 512) {
            throw const FormatException('Invalid exam list');
          }
          _records = List.unmodifiable(rows.map(TeachingExam.fromPayload));
          _set(TeachingExamStatus.results);
        case 'login':
          _stop();
          _set(TeachingExamStatus.login);
        case 'unavailable':
          _set(TeachingExamStatus.unavailable);
        default:
          _set(TeachingExamStatus.unsupported);
      }
    } on TimeoutException {
      if (_active(generation)) {
        _clear();
        _set(TeachingExamStatus.unavailable);
      }
    } catch (_) {
      if (_active(generation)) _set(TeachingExamStatus.unsupported);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    SchoolAdapter.sessionChanges.removeListener(_sessionChanged);
    _clear();
    super.dispose();
  }
}
