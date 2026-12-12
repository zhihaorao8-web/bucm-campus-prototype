import 'package:campus_schedule/domain/teaching_exam.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'legacy WebVPN student-home redirect stays in the selected HTTPS tunnel',
    () {
      final prefix = '/https/${'ab' * 16}';
      final legacy = 'https://webvpn.bucm.edu.cn/http/${'cd' * 16}';
      const page = '/jsxsd/framework/xsMain_bzy.html';
      final corrected = upgradeTeachingExamVpnStudentHome(
        '$legacy$page?extra=1',
        prefix,
      );
      expect(corrected.toString(), 'https://webvpn.bucm.edu.cn$prefix$page');
      expect(upgradeTeachingExamVpnStudentHome('$legacy$page', ''), isNull);
      expect(
        upgradeTeachingExamVpnStudentHome('$legacy/jsxsd/other', prefix),
        isNull,
      );
      expect(
        upgradeTeachingExamVpnStudentHome(
          '$legacy$page'.replaceFirst('https:', 'http:'),
          prefix,
        ),
        isNull,
      );
      expect(
        upgradeTeachingExamVpnStudentHome(
          '$legacy$page'.replaceFirst('.edu.cn', '.edu.cn.example'),
          prefix,
        ),
        isNull,
      );
    },
  );

  test('WebVPN CAS relay accepts only the undergraduate HTTPS service', () {
    final route = 'https://webvpn.bucm.edu.cn/https/${'ab' * 16}/cas/login';
    String url(String service) =>
        '$route?service=${Uri.encodeComponent(service)}';
    expect(teachingExamVpnServiceLogin(url('https://jw.bucm.edu.cn/')), isTrue);
    expect(
      teachingExamVpnServiceLogin(url('https://jw.bucm.edu.cn/jsxsd/')),
      isTrue,
    );
    for (final service in [
      'http://jw.bucm.edu.cn/',
      'https://jw.bucm.edu.cn.other.example/',
      'https://qhz.bucm.edu.cn/',
      'https://jw.bucm.edu.cn/other',
      'https://jw.bucm.edu.cn/?other=1',
    ]) {
      expect(teachingExamVpnServiceLogin(url(service)), isFalse);
    }
    expect(
      teachingExamVpnServiceLogin(
        '${url('https://jw.bucm.edu.cn/')}&service=other',
      ),
      isFalse,
    );
    final inactive = TeachingExamSession();
    addTearDown(inactive.dispose);
    expect(inactive.allowsNavigation(url('https://jw.bucm.edu.cn/')), isFalse);
  });

  test('exam values preserve school time and optional fields', () {
    final row = TeachingExam.fromPayload([
      '合成课程',
      '2099-12-02 09:00-10:30',
      '示例校区',
      '',
      '',
      '',
    ]);
    expect(row.course, '合成课程');
    expect(row.time, '2099-12-02 09:00-10:30');
    expect(row.room, isEmpty);
    expect(row.category, TeachingExamCategory.finalExam);
    final early = TeachingExam.fromPayload([
      '提前考试合成课',
      '2099-12-02 08:00-09:30',
      '',
      '示例教室',
      '',
      '',
      'early',
    ]);
    expect(early.category, TeachingExamCategory.early);
    expect(early.time, '2099-12-02 08:00-09:30');
    expect(
      () => TeachingExam.fromPayload(['合成课程', '', '', '', '', '', 'other']),
      throwsFormatException,
    );
    expect(
      () => TeachingExam.fromPayload(['', '', '', '', '', '']),
      throwsFormatException,
    );
    expect(
      () => TeachingExam.fromPayload(['合成课程', 123, '', '', '', '']),
      throwsFormatException,
    );
    expect(validExamTerm('2099-2100-3'), isTrue);
    expect(validExamTerm('2099-2101-1'), isFalse);
    expect(validExamTerm('2099-2100-4'), isFalse);
  });

  test(
    'cancelling while the asset loads drops the outstanding connection',
    () async {
      final session = TeachingExamSession();
      addTearDown(session.dispose);
      final states = <TeachingExamStatus>[];
      session.addListener(() => states.add(session.status));
      final request = Object();
      final pending = session.connect(
        CampusLoginTarget.vpn,
        requestId: request,
      );
      expect(session.requestId, same(request));
      session.cancel();
      expect(session.requestId, isNull);
      await pending;
      expect(session.requestId, isNull);
      expect(states, [TeachingExamStatus.loading, TeachingExamStatus.idle]);
      expect(session.terms, isEmpty);
      expect(session.records, isEmpty);
      expect(session.sourceStatuses, isEmpty);
      expect(session.selectedTerm, isNull);
      expect(
        session.allowsNavigation('https://webvpn.bucm.edu.cn/login'),
        isTrue,
      );
      expect(session.allowsNavigation('https://jw.bucm.edu.cn/'), isFalse);
      expect(
        session.allowsNavigation('https://webvpn.bucm.edu.cn.evil.example/'),
        isFalse,
      );
      expect(session.allowsNavigation('http://webvpn.bucm.edu.cn/'), isFalse);
      await session.query('2099-2100-1');
      expect(states, hasLength(2));
    },
  );
}
