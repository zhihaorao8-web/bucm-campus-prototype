import 'dart:async';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';

const host = 'bb.bucm.edu.cn';
const entry = 'https://$host/webapps/bb-sso-BBLEARN/index.jsp';
const _sso = '/webapps/bb-sso-BBLEARN/';
const _review = '/webapps/assessment/review/review.jsp';

// Navigation is site-scoped. Page interpretation remains limited to BB readers.
bool permitsInspection(String? address) {
  if (!permitted(address)) return false;
  final uri = Uri.parse(address!);
  return uri.host == host &&
      const {
        '/webapps/bb-social-learning-BBLEARN/execute/mybb',
        '/webapps/portal/execute/tabs/tabAction',
        '/webapps/portal/execute/defaultTab',
        '/webapps/blackboard/content/listContent.jsp',
        '/webapps/streamViewer/streamViewer',
        '/webapps/bb-mygrades-BBLEARN/myGrades',
        '/webapps/gradebook/do/student/viewGrades',
        '/webapps/gradebook/do/student/viewAttempts',
        _review,
      }.contains(uri.path);
}

// Also apply to subframes and resources, where navigation callbacks may not run.
bool blocksAssessment(Uri uri) {
  if (uri.host != host) return false;
  final path = uri.path.toLowerCase();
  if (path.contains(RegExp(r'%(?:2f|5c|25|00)'))) return true;
  if (path.contains('launchassessment')) return true;
  if (path.contains('/assessment/') && uri.path != _review) return true;
  return uri.queryParametersAll.entries.any(
    (param) =>
        const {
          'action',
          'operation',
          'cmd',
          'method',
        }.contains(param.key.toLowerCase()) &&
        param.value.any(
          (v) => RegExp(
            r'^(?:start|begin|resume|continue|take|submit|save|launch)(?:test|attempt|assessment|answer)s?$',
            caseSensitive: false,
          ).hasMatch(v),
        ),
  );
}

bool permitted(String? address) {
  if (address == null) return false;
  final uri = Uri.tryParse(address);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      address.contains(r'\')) {
    return false;
  }
  final authority = RegExp(r'^https://([^/?#]+)').firstMatch(address)?.group(1);
  if (authority != uri.host && authority != '${uri.host}:443') return false;
  if (uri.host == host) return !blocksAssessment(uri);
  if (uri.host != SchoolEndpoints.casHost) return false;
  final services = uri.queryParametersAll['service'];
  if (services == null) return !campusCasForm(address);
  return services.length == 1 && services.single == entry;
}

/// Diagnostic labels only. Never return arbitrary URL parts, even on failure.
String navigationKind(String? address) {
  final uri = address == null ? null : Uri.tryParse(address);
  if (uri == null) return 'invalid';
  final site = switch (uri.host) {
    host => 'bb',
    SchoolEndpoints.casHost => 'cas',
    _ => 'other',
  };
  if (site == 'other') return 'other';
  final transport = uri.scheme == 'https' && uri.port == 443
      ? 'tls'
      : 'nonstandard';
  if (site == 'cas') {
    if (!campusCasForm(address)) {
      return switch (uri.path) {
        '/cas/qrCodeLogin' || '/cas/qyQrLogin' => 'cas-qr',
        _ => 'cas-other',
      };
    }
    final services = uri.queryParametersAll['service'];
    if (services == null) return 'cas-missing-service';
    if (services.length != 1) return 'cas-ambiguous-service';
    return services.single == entry ? 'cas-bb' : 'cas-other-service';
  }
  final kind = switch (uri.path) {
    '/webapps/bb-sso-BBLEARN/index.jsp' =>
      uri.queryParametersAll.containsKey('ticket') ? 'return' : 'entry',
    '' || '/' => 'home',
    '/webapps/login/' || '/webapps/login' => 'login',
    '/webapps/portal/execute/defaultTab' => 'default-tab',
    '/webapps/portal/execute/tabs/tabAction' => 'tab',
    '/webapps/portal/frameset.jsp' => 'frameset',
    '/webapps/blackboard/content/launchAssessment.jsp' => 'launch',
    '/webapps/assessment/review/review.jsp' => 'review',
    final path when path.startsWith('/webapps/assessment/') => 'assessment',
    final path when path.startsWith('/webapps/bb-silkV-BBLEARN/') => 'silk',
    final path when path.startsWith('/webapps/portal/') => 'portal',
    final path when path.startsWith(_sso) => 'sso',
    _ => 'other',
  };
  return 'bb-$transport-$kind';
}

const unknown = '未识别或尚未加载';
String summary(Object? value) {
  if (value is! List ||
      value.isEmpty ||
      value.skip(1).any((n) => n is! int || n < 0 || n > 10000)) {
    return unknown;
  }
  return switch (value) {
    ['courses', int n] when n > 0 => '课程 $n',
    ['catalog', int n] when n > 0 => '测验入口 $n',
    ['graded', int n] when n > 0 => '已评分 $n',
    ['attempts', int n] when n > 0 => '复查入口 $n',
    ['review', int n, int one, int many, int stems]
        when n > 0 && one + many + stems <= n =>
      '共$n 单标$one 多标$many 仅题干$stems 待核${n - one - many - stems}',
    _ => unknown,
  };
}

class Observation {
  Observation({this.timeout = CampusLoginPolicy.asyncReadinessTimeout});
  final Duration timeout;
  int _generation = 0;
  bool _busy = false;

  void cancel() {
    _generation++;
    _busy = false;
  }

  Future<String?> inspect(Future<Object?> Function() read) async {
    if (_busy) return null;
    _busy = true;
    final request = ++_generation;
    final epoch = schoolSessionEpoch.capture();
    String result;
    try {
      result = summary(await read().timeout(timeout));
    } on TimeoutException {
      result = '读取超时';
    } catch (_) {
      result = '读取失败';
    } finally {
      if (request == _generation) _busy = false;
    }
    return request == _generation && schoolSessionEpoch.isCurrent(epoch)
        ? result
        : null;
  }
}
