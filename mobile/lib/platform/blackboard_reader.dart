import '../domain/blackboard.dart';
import 'blackboard_navigation.dart' as bb;
import 'blackboard_review.dart';

const _paths = {
  BlackboardListKind.courses: '/webapps/blackboard/execute/launcher',
  BlackboardListKind.graded: '/webapps/gradebook/do/student/viewAttempts',
  BlackboardListKind.attempts: '/webapps/assessment/review/review.jsp',
};

// Only known list/review destinations. No session tokens, fragments, action
// commands or arbitrary return URLs are carried into the native model.
Uri? blackboardDestination(BlackboardListKind kind, Object? value) {
  if (kind == BlackboardListKind.catalog) return null;
  if (value is! String || value.length > 4096 || !bb.permitted(value)) {
    return null;
  }
  final uri = Uri.parse(value);
  if (uri.host != bb.host || uri.path != _paths[kind] || uri.hasFragment) {
    return null;
  }
  final params = uri.queryParametersAll;
  if (params.isEmpty) return null;
  if (params.containsKey('url')) {
    // The official course launcher sends a single empty placeholder.
    // Preserve its spelling but never allow a redirect target.
    if (kind != BlackboardListKind.courses ||
        params.length != 3 ||
        params['url']?.length != 1 ||
        params['url']?.single != '' ||
        params['type']?.length != 1 ||
        params['type']?.single.toLowerCase() != 'course' ||
        !params.containsKey('id')) {
      return null;
    }
  }
  for (final MapEntry(:key, :value) in params.entries) {
    if (key == 'url') continue;
    if (key == 'method') {
      if (kind != BlackboardListKind.graded ||
          params.length != 4 ||
          value.length != 1 ||
          value.single != 'list' ||
          !params.keys.toSet().containsAll({
            'course_id',
            'outcome_id',
            'outcome_definition_id',
          })) {
        return null;
      }
      continue;
    }
    if (!const {
          'id',
          'course_id',
          'content_id',
          'assessment_id',
          'attempt_id',
          'course_assessment_id',
          'outcome_definition_id',
          'outcome_id',
          'courseAssessmentId',
          'attemptId',
          'courseId',
          'source',
          'mode',
          'type',
          'tab_tab_group_id',
          'gradebook_item_id',
          'gradebookItemId',
          'column_id',
        }.contains(key) ||
        value.length != 1 ||
        !RegExp(r'^[A-Za-z0-9_.-]{1,120}$').hasMatch(value.single)) {
      return null;
    }
  }
  return uri;
}

BlackboardPage decodeBlackboardPage(Object? input) {
  BlackboardFailure invalid() => BlackboardFailure(BlackboardIssue.unsupported);
  if (input case ['restricted']) {
    return BlackboardFailure(BlackboardIssue.restricted);
  }
  if (input case ['empty', String tag]) {
    for (final kind in BlackboardListKind.values) {
      if (tag == kind.name) return BlackboardList(kind, const []);
    }
    return invalid();
  }
  if (input case [String tag, List rows]) {
    if (tag == 'review') return decodeReview(rows);
    final kind = switch (tag) {
      'courses' => BlackboardListKind.courses,
      'graded' => BlackboardListKind.graded,
      'attempts' => BlackboardListKind.attempts,
      'catalog' => BlackboardListKind.catalog,
      _ => null,
    };
    if (kind == null || rows.isEmpty || rows.length > 1000) return invalid();
    final items = <BlackboardItem>[];
    for (final row in rows) {
      if (row case [String title, final detail, final url]) {
        if (kind == BlackboardListKind.catalog &&
            (detail != null || url != null)) {
          return invalid();
        }
        if (title.trim().isEmpty ||
            title.length > 1024 ||
            (detail != null && (detail is! String || detail.length > 2048)) ||
            (url != null && url is! String)) {
          return invalid();
        }
        items.add(
          BlackboardItem(
            title.trim(),
            detail as String?,
            blackboardDestination(kind, url),
          ),
        );
      } else {
        return invalid();
      }
    }
    return BlackboardList(kind, items);
  }
  return invalid();
}
