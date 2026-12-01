import '../config/network_policy.dart';
import '../domain/teaching_exam.dart';
import 'teaching_query_session.dart';

export 'teaching_query_session.dart'
    show teachingExamVpnServiceLogin, upgradeTeachingExamVpnStudentHome;

typedef TeachingExamStatus = TeachingQueryStatus;

bool validExamTerm(String value) => validTeachingTerm(value);

class TeachingExamSession extends TeachingQuerySession<TeachingExam> {
  TeachingExamSession()
    : super(
        TeachingQueryDefinition(
          asset: TeachingExamPolicy.asset,
          queryPath: TeachingExamPolicy.queryPath,
          parseRow: TeachingExam.fromPayload,
        ),
      );
}
