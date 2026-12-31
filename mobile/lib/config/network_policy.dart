/// Fixed public entries are separate from navigation/download/media allowlists.
/// Keep the purpose-specific TLS, host, port and path checks at each boundary.
abstract final class SchoolEndpoints {
  static const portal = 'https://i.bucm.edu.cn/tp_nup/';
  static const portalHost = 'i.bucm.edu.cn';
  static const casHost = 'cas.bucm.edu.cn';
  static const vpnHost = 'webvpn.bucm.edu.cn';
  static const teachingHost = 'jw.bucm.edu.cn';
  static const vpn = 'https://webvpn.bucm.edu.cn/';
  static const classroomHost = 'qhz.bucm.edu.cn';
  static const classroom = 'https://$classroomHost/cc/';
  static const classroomLiveCas =
      'https://$casHost/cas/login?service=https%3A%2F%2F$classroomHost%2Fbd%2Fauth%2FauthLogin';
  static const teaching = 'https://jw.bucm.edu.cn/';
  static const teachingCasLogin =
      'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F';
  static const librarySeatHost = 'kjyy.bucm.edu.cn';
  static const librarySeatHome = 'https://$librarySeatHost/#/ic/home';
  static const classroomVpnPrefix =
      '/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/';
  static const courseRoute =
      'coursePlatform/#/courseCenter/index?firstMenuId=11';
  static const classroomCourses = 'https://$classroomHost/$courseRoute';
}

abstract final class CampusLoginPolicy {
  static const casPath = '/cas/login';
  static const pageTimeout = Duration(seconds: 25);
  static const readinessPoll = Duration(milliseconds: 750);
  static const asyncReadinessTimeout = Duration(seconds: 4);
  static const maxHttpsUpgrades = 4;
}

abstract final class ProbePolicy {
  static const connectTimeout = Duration(seconds: 3);
  static const totalTimeout = Duration(seconds: 4);
  static const maxBytes = 65536;
  static const redirectHops = 3;
}

abstract final class ImportPolicy {
  static const maxNavigationSteps = 120;
  static const exportWait = Duration(seconds: 20);
  static const navigationPoll = Duration(milliseconds: 1500);
  static const viewportTimeout = Duration(seconds: 3);
}

abstract final class TeachingQueryPolicy {
  static const portalAsset = 'assets/teaching-portal.js';
  static const timeout = Duration(seconds: 20);
  static const pollInterval = Duration(milliseconds: 300);
}

abstract final class TeachingExamPolicy {
  static const asset = 'assets/teaching-exam.js';
  static const queryPath = '/jsxsd/xsks/xsksap_query';
}

abstract final class TeachingGradePolicy {
  static const asset = 'assets/teaching-grade.js';
  static const queryPath = '/jsxsd/kscj/cjcx_query';
  static const officialPath = '/jsxsd/kscj/cjcx_frm';
}

abstract final class TeachingFitnessPolicy {
  static const asset = 'assets/teaching-fitness.js';
  static const queryPath = '/jsxsd/tncs/findTccj.do';
}

abstract final class LibrarySeatPolicy {
  static const _host = SchoolEndpoints.librarySeatHost;
  static const origin = 'https://$_host';
  static const document = '/config/config.js';
  static const readAsset = 'assets/library-seat-read.js';
  static const writeAsset = 'assets/library-seat-write.js';
  static const bookingPageSize = 10;
  static const bookingStatusFilter = '8582';
  static const timeout = Duration(seconds: 12);
  static const sessionReuseTimeout = Duration(seconds: 6);
  static const idleViewTimeout = Duration(minutes: 2);
  static const maxRows = 2048;
  static const maxBodyBytes = 4 * 1024 * 1024;
}

abstract final class QuotePolicy {
  static const endpoint = 'https://v1.hitokoto.cn/?encode=json';
  static const responseBytes = 16 * 1024;
  static const timeout = Duration(seconds: 4);
}
