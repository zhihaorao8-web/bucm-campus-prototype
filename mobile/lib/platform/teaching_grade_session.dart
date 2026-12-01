import '../config/network_policy.dart';
import '../domain/teaching_grade.dart';
import 'teaching_query_session.dart';

export 'teaching_query_session.dart' show TeachingQueryStatus;

class TeachingGradeSession extends TeachingQuerySession<TeachingGrade> {
  TeachingGradeSession()
    : super(
        TeachingQueryDefinition(
          asset: TeachingGradePolicy.asset,
          queryPath: TeachingGradePolicy.queryPath,
          officialPath: TeachingGradePolicy.officialPath,
          allowAllTerms: true,
          parseRow: TeachingGrade.fromPayload,
        ),
      );
}
