import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/platform/classroom_policy.dart';

void main() {
  test(
    'school VPN and general campus documents retain strict HTTPS navigation boundary',
    () {
      for (final url in [
        'https://bucm.edu.cn/',
        'https://bucm.edu.cn:443/portal',
        'https://webvpn.bucm.edu.cn/https/synthetic/cc/',
        'https://sub.qhz.bucm.edu.cn/path',
        'https://a.b.bucm.edu.cn:443/resource',
        'https://open.weixin.qq.com/',
        'https://work.weixin.qq.com/',
        'https://login.work.weixin.qq.com/',
        'https://open.work.weixin.qq.com/',
      ]) {
        expect(classroomNavigation(url), isTrue, reason: url);
      }
      for (final url in [
        'http://bucm.edu.cn/',
        'http://webvpn.bucm.edu.cn/',
        'https://evilbucm.edu.cn/',
        'https://webvpn.bucm.edu.cn.evil.test/',
        'https://user@webvpn.bucm.edu.cn/',
        'https://webvpn.bucm.edu.cn:8880/',
        'https://example.test/',
      ]) {
        expect(classroomNavigation(url), isFalse, reason: url);
      }
    },
  );
  test('classroom separates media ports from authentication navigation', () {
    expect(classroomNavigation('https://qhz.bucm.edu.cn/cc/'), isTrue);
    expect(classroomNavigation('https://cas.bucm.edu.cn/'), isTrue);
    for (var node = 1; node <= 4; node++) {
      final host = 'qxkt$node.bucm.edu.cn';
      expect(classroomNavigation('https://$host:8880/vod/'), isFalse);
      expect(classroomMedia('https://$host:8880/vod/'), isTrue);
    }
    expect(
      classroomMedia('https://qhz.bucm.edu.cn/synthetic/segment.ts'),
      isTrue,
    );
    expect(
      classroomMedia('https://qhz.bucm.edu.cn:443/synthetic/segment.ts'),
      isTrue,
    );
    for (final url in [
      'http://qxkt1.bucm.edu.cn:8880/vod/',
      'http://qxkt4.bucm.edu.cn:8880/vod/',
      'https://qxkt1.bucm.edu.cn/live/synthetic/index.m3u8',
      'https://qxkt4.bucm.edu.cn/vod/',
      'https://qxkt0.bucm.edu.cn:8880/vod/',
      'https://qxkt5.bucm.edu.cn:8880/vod/',
      'https://qxkt4.bucm.edu.cn.evil.test:8880/',
      'https://evilqxkt1.bucm.edu.cn:8880/vod/',
      'https://user@qxkt4.bucm.edu.cn:8880/',
      'https://@qxkt1.bucm.edu.cn:8880/vod/',
      'https://qxkt4.bucm.edu.cn:8881/',
      'https://qhz.bucm.edu.cn:8880/vod/',
      'https://qxkt1.bucm.edu.cn:8880/vod/#secret',
    ]) {
      expect(classroomMedia(url), isFalse, reason: url);
    }
  });
}
