import '../config/network_policy.dart';
import '../domain/teaching_fitness_result.dart';
import 'teaching_query_session.dart';

export 'teaching_query_session.dart' show TeachingQueryStatus;

class TeachingFitnessSession
    extends TeachingQuerySession<TeachingFitnessResult> {
  TeachingFitnessSession()
    : super(
        TeachingQueryDefinition(
          asset: TeachingFitnessPolicy.asset,
          queryPath: TeachingFitnessPolicy.queryPath,
          parseRow: TeachingFitnessResult.fromPayload,
        ),
      );
}
