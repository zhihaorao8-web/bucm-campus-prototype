import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/platform/classroom_access.dart';

void main() {
  test('白屏恢复只接受已验证的cc入口，不转移查询参数或接受其他隧道', () {
    final target = dedicatedClassroomEntry(
      'https://qhz.bucm.edu.cn/cc/?synthetic=NEVER_EXPORT',
    );
    expect(
      target,
      'https://qhz.bucm.edu.cn/coursePlatform/#/courseCenter/index?firstMenuId=11',
    );
    expect(target, isNot(contains('NEVER_EXPORT')));
    expect(
      dedicatedClassroomEntry(
        'https://webvpn.bucm.edu.cn/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/cc/',
      ),
      'https://webvpn.bucm.edu.cn/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/coursePlatform/#/courseCenter/index?firstMenuId=11',
    );
    for (final invalid in [
      'http://qhz.bucm.edu.cn/cc/',
      'https://qhz.bucm.edu.cn.evil.test/cc/',
      'https://user@qhz.bucm.edu.cn/cc/',
      'https://webvpn.bucm.edu.cn/https/other/cc/',
      'https://webvpn.bucm.edu.cn/',
      'https://qhz.bucm.edu.cn/coursePlatform/',
      'https://qhz.bucm.edu.cn/unknown/',
      'https://i.bucm.edu.cn/tp_nup/',
      'https://i.bucm.edu.cn/cc/',
    ]) {
      expect(dedicatedClassroomEntry(invalid), isNull);
    }
  });
  test('manual and automatic direct share the verified /cc/ entry', () {
    const direct = AccessDecision(ClassroomAccess.direct, 'synthetic');
    const vpn = AccessDecision(ClassroomAccess.vpn, 'synthetic');
    const unavailable = AccessDecision(null, 'synthetic');
    expect(classroomProbe, 'https://qhz.bucm.edu.cn/cc/');
    expect(vpnEntry, 'https://webvpn.bucm.edu.cn/');
    expect(direct.url, 'https://qhz.bucm.edu.cn/cc/');
    expect(direct.url, isNot('https://i.bucm.edu.cn/tp_nup/'));
    expect(vpn.url, 'https://webvpn.bucm.edu.cn/');
    expect(unavailable.url, isNull);
  });
  test('requires platform branding and script, not just status 200', () {
    expect(
      classifyProbe(
        classroomProbe,
        200,
        '<title>智慧教学平台</title><script src="app.js"></script>',
        null,
      ).reachable,
      isTrue,
    );
    expect(
      classifyProbe(
        vpnEntry,
        200,
        '<title>WebVPN</title><script></script>',
        null,
      ).reachable,
      isTrue,
    );
    for (final body in [
      '<title>酒店上网认证</title><script></script>',
      '<title>岐黄智</title>',
      '<h1>OK</h1>',
    ]) {
      expect(classifyProbe(classroomProbe, 200, body, null).reachable, isFalse);
    }
    expect(
      classifyProbe(
        classroomProbe,
        503,
        '<title>岐黄智</title><script></script>',
        null,
      ).reachable,
      isFalse,
    );
  });
  test(
    'CAS authentication redirect is reachable but not an authenticated session',
    () {
      expect(
        classifyProbe(
          classroomProbe,
          302,
          '',
          'https://cas.bucm.edu.cn/login',
        ).state,
        ProbeState.authentication,
      );
      for (final location in [
        'http://cas.bucm.edu.cn/',
        'https://cas.bucm.edu.cn/status',
        'https://cas.bucm.edu.cn/maintenance?next=/cas/login',
        'https://cas.bucm.edu.cn.evil.test/',
        'https://user@cas.bucm.edu.cn/',
        'https://cas.bucm.edu.cn:8880/',
        '/unknown',
        null,
      ]) {
        expect(
          classifyProbe(classroomProbe, 302, '', location).reachable,
          isFalse,
        );
      }
    },
  );
  test(
    'direct succeeds without requesting VPN; fallback requires verified VPN',
    () async {
      final requested = <String>[];
      var result = await chooseClassroomAccess((url) async {
        requested.add(url);
        return const AccessProbe(ProbeState.available);
      });
      expect(result.mode, ClassroomAccess.direct);
      expect(result.url, 'https://qhz.bucm.edu.cn/cc/');
      expect(result.url, isNot('https://i.bucm.edu.cn/tp_nup/'));
      expect(requested, ['https://qhz.bucm.edu.cn/cc/']);
      requested.clear();
      result = await chooseClassroomAccess((url) async {
        requested.add(url);
        return AccessProbe(
          url == vpnEntry ? ProbeState.authentication : ProbeState.unavailable,
        );
      });
      expect(result.mode, ClassroomAccess.vpn);
      expect(result.url, 'https://webvpn.bucm.edu.cn/');
      expect(requested, [
        'https://qhz.bucm.edu.cn/cc/',
        'https://webvpn.bucm.edu.cn/',
      ]);
      result = await chooseClassroomAccess(
        (_) async => const AccessProbe(ProbeState.unexpected),
      );
      expect(result.url, isNull);
      expect(result.message, contains('暂未确认'));
      result = await chooseClassroomAccess(
        (_) async => const AccessProbe(ProbeState.certificateError),
      );
      expect(result.url, isNull);
      expect(result.message, contains('证书'));
    },
  );
  test('probe refuses arbitrary destinations before networking', () async {
    expect(
      (await probeClassroomEndpoint('https://example.com/')).state,
      ProbeState.unexpected,
    );
  });
  test('portal and unknown classroom paths stay unsupported', () async {
    for (final address in [
      'https://i.bucm.edu.cn/',
      'https://i.bucm.edu.cn/tp_nup/',
      'https://i.bucm.edu.cn/cc/',
      'https://qhz.bucm.edu.cn/unknown/',
      'https://qhz.bucm.edu.cn/coursePlatform/',
      'https://webvpn.bucm.edu.cn/https/other/cc/',
    ]) {
      expect(
        classifyProbe(
          address,
          200,
          '<title>智慧教学平台</title><script></script>',
          null,
        ).state,
        ProbeState.unexpected,
      );
      expect(
        (await probeClassroomEndpoint(address)).state,
        ProbeState.unexpected,
      );
    }
  });
}
