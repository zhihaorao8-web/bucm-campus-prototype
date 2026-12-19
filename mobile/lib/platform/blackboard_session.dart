import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/network_policy.dart';
import '../domain/blackboard.dart';
import 'blackboard_navigation.dart' as bb;
import 'blackboard_reader.dart';
import 'blackboard_script.dart';
import 'session_epoch_guard.dart';

/// One instance per visible restricted WebView. The owner invalidates it on
/// navigation or backgrounding. A read never initiates an HTTP request.
class BlackboardSession {
  BlackboardSession({
    required this._address,
    required this._evaluate,
    this.timeout = CampusLoginPolicy.asyncReadinessTimeout,
  });

  factory BlackboardSession.web(InAppWebViewController web) =>
      BlackboardSession(
        address: () async => (await web.getUrl())?.toString(),
        evaluate: () => web.evaluateJavascript(source: blackboardScript),
      );

  final Future<String?> Function() _address;
  final Future<Object?> Function() _evaluate;
  final Duration timeout;
  int _revision = 0;
  bool _busy = false;
  BlackboardIssue? _problem;

  void invalidate({BlackboardIssue? problem}) {
    ++_revision;
    _busy = false;
    _problem = problem;
  }

  /// Null means superseded or duplicate; never replace a newer result with it.
  Future<BlackboardPage?> read() async {
    if (_busy) return null;
    if (_problem case final issue?) return BlackboardFailure(issue);
    _busy = true;
    final revision = ++_revision;
    final epoch = schoolSessionEpoch.capture();
    bool current() =>
        revision == _revision && schoolSessionEpoch.isCurrent(epoch);
    final clock = Stopwatch()..start();
    Future<T> bounded<T>(Future<T> future) =>
        future.timeout(timeout - clock.elapsed);
    try {
      final original = await bounded(_address());
      if (!current()) return null;
      if (!bb.permitted(original)) {
        return BlackboardFailure(BlackboardIssue.restricted);
      }
      final uri = Uri.parse(original!);
      if (uri.host == SchoolEndpoints.casHost ||
          uri.path.startsWith('/webapps/login/')) {
        return BlackboardFailure(BlackboardIssue.authentication);
      }
      if (!bb.permitsInspection(original)) {
        return BlackboardFailure(BlackboardIssue.unsupported);
      }
      while (current()) {
        final value = await bounded(_evaluate());
        if (!current() || await bounded(_address()) != original || !current()) {
          return null;
        }
        if (value case ['pending']) {
          await bounded(
            Future<void>.delayed(const Duration(milliseconds: 200)),
          );
          if (!current() ||
              await bounded(_address()) != original ||
              !current()) {
            return null;
          }
          continue;
        }
        final page = decodeBlackboardPage(value);
        if (page is BlackboardReview &&
            uri.path == '/webapps/assessment/review/review.jsp') {
          final attempts = [
            ...?uri.queryParametersAll['attempt_id'],
            ...?uri.queryParametersAll['attemptId'],
          ];
          if (attempts.length == 1 &&
              RegExp(r'^[A-Za-z0-9_.-]{1,120}$').hasMatch(attempts.single)) {
            return BlackboardReview(page.questions, attempt: attempts.single);
          }
        }
        return page;
      }
      return null;
    } on TimeoutException {
      return current() ? BlackboardFailure(BlackboardIssue.timeout) : null;
    } catch (_) {
      return current() ? BlackboardFailure(BlackboardIssue.network) : null;
    } finally {
      if (revision == _revision) _busy = false;
    }
  }
}
