import '../config/network_policy.dart';
import 'campus_login_navigation.dart';

const host = SchoolEndpoints.blackboardHost;
const entry = 'https://$host/webapps/bb-sso-BBLEARN/index.jsp';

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
            r'^(?:start|begin|resume|continue|take|submit|save|launch)(?:(?:test|attempt|assessment|answer)s?)?$',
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
