import 'dart:async';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_navigation.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';

export 'package:campus_schedule/platform/blackboard_navigation.dart';

const _sso = '/webapps/bb-sso-BBLEARN/';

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

Object? anonymousPage(BlackboardPage? page) {
  if (page is BlackboardReview) {
    final questions = page.questions;
    final choices = questions.whereType<BlackboardChoice>();
    final one = choices.where((q) => q.correct.length == 1).length;
    final stems = questions.whereType<BlackboardStem>().length - choices.length;
    return [
      'structured',
      questions.length,
      one,
      choices.length - one,
      stems,
      choices.where((q) => q.selected != null).length,
      choices.where((q) => q.type != BlackboardQuestionType.unknown).length,
      choices.where((q) => q.selectedMultiple).length,
    ];
  }
  if (page is BlackboardList) {
    final count = page.items.where((i) => i.destination != null).length;
    return ['directory', page.kind.index, page.items.length, count];
  }
  if (page is BlackboardFailure) return ['issue', page.issue.index];
  return null;
}

const unknown = '未识别或尚未加载';
String summary(Object? value) {
  if (value is! List ||
      value.isEmpty ||
      value.skip(1).any((n) => n is! int || n < 0 || n > 10000)) {
    return unknown;
  }
  return switch (value) {
    [
      'structured',
      int n,
      int one,
      int many,
      int stems,
      int selected,
      int typed,
      int previousMulti,
    ]
        when n > 0 &&
            one + many + stems <= n &&
            selected <= one + many &&
            previousMulti <= selected &&
            typed <= one + many =>
      '共$n 单标$one 多标$many 仅题干$stems 待核${n - one - many - stems} 原选$selected 曾多选$previousMulti 明确题型$typed',
    ['directory', int kind, int total, int links]
        when kind < BlackboardListKind.values.length &&
            total > 0 &&
            links <= total =>
      '${const ['课程', '已评分', '复查入口', '测验目录'][kind]} $total 可定位 $links',
    ['issue', int i] when i < BlackboardIssue.values.length =>
      switch (BlackboardIssue.values[i]) {
        BlackboardIssue.authentication => '请本人认证',
        BlackboardIssue.restricted => '已限制读取',
        BlackboardIssue.unsupported => '页面暂不支持',
        BlackboardIssue.timeout => '读取超时',
        BlackboardIssue.gateway => '学校网关超时',
        BlackboardIssue.network => '读取失败',
      },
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
