import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/data/schedule_repository.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_exam.dart';
import 'package:campus_schedule/domain/teaching_fitness_result.dart';
import 'package:campus_schedule/domain/teaching_grade.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:campus_schedule/platform/teaching_fitness_session.dart';
import 'package:campus_schedule/platform/teaching_grade_session.dart';
import 'package:campus_schedule/ui/app_shell.dart';
import 'package:campus_schedule/ui/app_theme.dart';
import 'package:campus_schedule/ui/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _MemoryScheduleRepository implements ScheduleRepository {
  const _MemoryScheduleRepository();

  @override
  Future<ScheduleData> load() async => const ScheduleData();

  @override
  Future<void> save(ScheduleData next) async {}
}

class _MemoryAppearanceRepository implements AppearanceRepository {
  _MemoryAppearanceRepository([this.value = const AppearanceSettings()]);

  AppearanceSettings value;

  @override
  Future<AppearanceSettings> load() async => value;

  @override
  Future<void> save(AppearanceSettings next) async {
    value = next;
  }
}

class _SyntheticTeachingSession<T> extends ChangeNotifier {
  _SyntheticTeachingSession({
    required this.termsByTarget,
    required this.recordsByTerm,
    this.metadata = const {},
  });

  final Map<CampusLoginTarget, List<String>> termsByTarget;
  final Map<String, List<T>> recordsByTerm;
  final Map<String, Object?> metadata;

  final List<CampusLoginTarget> connectCalls = <CampusLoginTarget>[];
  final List<String> queryCalls = <String>[];
  bool disposed = false;

  TeachingQueryStatus _status = TeachingQueryStatus.idle;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  List<String> _terms = const [];
  String? _selectedTerm;
  List<T> _records = const [];
  Map<String, Object?> _queryMetadata = const {};

  TeachingQueryStatus get status => _status;
  CampusLoginTarget get target => _target;
  List<String> get terms => _terms;
  String? get selectedTerm => _selectedTerm;
  List<T> get records => _records;
  Map<String, Object?> get queryMetadata => _queryMetadata;
  String get officialEntry => _target.entry;
  bool allowsNavigation(String? address) => _target.allows(address);

  void requireLogin() {
    _terms = const [];
    _selectedTerm = null;
    _status = TeachingQueryStatus.login;
    notifyListeners();
  }

  Future<void> connect(CampusLoginTarget target) async {
    if (disposed) return;
    connectCalls.add(target);
    _target = target;
    _records = const [];
    _queryMetadata = const {};
    _terms = List.unmodifiable(termsByTarget[target] ?? const ['2026-2027-1']);
    _selectedTerm = _terms.isNotEmpty ? _terms.first : null;
    _status = TeachingQueryStatus.ready;
    notifyListeners();
  }

  Future<void> query(String term) async {
    if (disposed) return;
    queryCalls.add(term);
    _selectedTerm = term;
    final found = recordsByTerm[term] ?? const [];
    _records = List.unmodifiable(found);
    _queryMetadata = metadata;
    _status = found.isEmpty
        ? TeachingQueryStatus.empty
        : TeachingQueryStatus.results;
    notifyListeners();
  }

  void cancel() {
    if (disposed) return;
    _terms = const [];
    _selectedTerm = null;
    _records = const [];
    _queryMetadata = const {};
    _status = TeachingQueryStatus.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _SyntheticExamSession extends _SyntheticTeachingSession<TeachingExam>
    implements TeachingExamSession {
  _SyntheticExamSession()
    : super(
        termsByTarget: const {
          CampusLoginTarget.teaching: ['2026-2027-1', '2025-2026-2'],
          CampusLoginTarget.vpn: ['2026-2027-1', '2025-2026-2'],
        },
        recordsByTerm: const {
          '2026-2027-1': [
            TeachingExam(
              course: '合成中医基础理论',
              time: '2099-01-08 09:00-11:00',
              campus: '示例校区',
              room: '示例考场A101',
              examiner: '示例主考',
              note: '',
              category: TeachingExamCategory.early,
            ),
          ],
        },
        metadata: {
          TeachingExamCategory.early.name: TeachingExamStatus.results.name,
          TeachingExamCategory.finalExam.name: TeachingExamStatus.empty.name,
        },
      );

  @override
  Map<TeachingExamCategory, TeachingExamStatus> get sourceStatuses => {
    for (final category in TeachingExamCategory.values)
      for (final status in TeachingExamStatus.values)
        if (queryMetadata[category.name] == status.name) category: status,
  };
}

class _SyntheticGradeSession extends _SyntheticTeachingSession<TeachingGrade>
    implements TeachingGradeSession {
  _SyntheticGradeSession()
    : super(
        termsByTarget: const {
          CampusLoginTarget.teaching: ['', '2026-2027-1'],
          CampusLoginTarget.vpn: ['', '2026-2027-1'],
        },
        recordsByTerm: const {
          '': [
            TeachingGrade(
              term: '2026-2027-1',
              course: '合成方剂学',
              score: '89',
              originalScore: '89',
              credit: '4.0',
              gradePoint: '3.8',
              examNature: '正常考试',
              mark: '',
              retakeTerm: '',
            ),
          ],
        },
      );
}

class _SyntheticFitnessSession
    extends _SyntheticTeachingSession<TeachingFitnessResult>
    implements TeachingFitnessSession {
  _SyntheticFitnessSession()
    : super(
        termsByTarget: const {
          CampusLoginTarget.teaching: ['2025-2026-1'],
          CampusLoginTarget.vpn: ['2025-2026-1'],
        },
        recordsByTerm: {
          '2025-2026-1': [
            TeachingFitnessResult(
              term: '2025-2026-1',
              plan: '2025年合成体质健康测试',
              score: '86.0',
              level: '良好',
              items: const {'50m跑': '7.6秒'},
            ),
          ],
        },
      );
}

Future<void> _revealIn(
  WidgetTester tester,
  Finder container,
  Finder target,
) async {
  final scrollable = find
      .descendant(of: container, matching: find.byType(Scrollable))
      .first;
  if (target.evaluate().isEmpty) {
    final position = tester.state<ScrollableState>(scrollable).position;
    if (position.pixels > position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
      await tester.pump();
    }
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, 160, scrollable: scrollable);
    }
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final scenario in [
    (name: 'light-1.5x', dark: false, scale: 1.5),
    (name: 'dark-2.0x', dark: true, scale: 2.0),
  ]) {
    testWidgets(
      '320dp pinned teaching dock stays manual and invalidates cleanly: ${scenario.name}',
      (tester) async {
        final appearanceRepo = _MemoryAppearanceRepository(
          const AppearanceSettings(pinnedDockFeature: PinnedDockFeature.none),
        );
        final examSessions = <_SyntheticExamSession>[];
        final gradeSessions = <_SyntheticGradeSession>[];
        final fitnessSessions = <_SyntheticFitnessSession>[];
        var loginCalls = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ambientMotionEnabledProvider.overrideWithValue(false),
              repositoryProvider.overrideWithValue(
                const _MemoryScheduleRepository(),
              ),
              appearanceRepositoryProvider.overrideWithValue(appearanceRepo),
              appInfoProvider.overrideWith(
                (ref) async => const AppPlatformInfo(
                  version: 'test',
                  build: '7',
                  sdk: 36,
                  systemAccent: 0xff00897b,
                ),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(
                scenario.dark ? Brightness.dark : Brightness.light,
              ),
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 320,
                  height: 720,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      size: const Size(320, 720),
                      padding: const EdgeInsets.only(top: 24, bottom: 20),
                      textScaler: TextScaler.linear(scenario.scale),
                    ),
                    child: MiuixThemeBridge(child: child!),
                  ),
                ),
              ),
              home: AppShell(
                teachingExamSessionFactory: () {
                  final session = _SyntheticExamSession();
                  examSessions.add(session);
                  return session;
                },
                teachingGradeSessionFactory: () {
                  final session = _SyntheticGradeSession();
                  gradeSessions.add(session);
                  return session;
                },
                teachingFitnessSessionFactory: () {
                  final session = _SyntheticFitnessSession();
                  fitnessSessions.add(session);
                  return session;
                },
                teachingLoginOpener:
                    (context, {required target, required reason}) async {
                      loginCalls++;
                      return false;
                    },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(examSessions, isEmpty);
        expect(gradeSessions, isEmpty);
        expect(fitnessSessions, isEmpty);
        expect(loginCalls, 0);

        Future<void> pinFromMore(
          String feature,
          List<_SyntheticTeachingSession<Object?>> sessions,
        ) async {
          final entry = find.byKey(ValueKey('settings-teaching-$feature'));
          await _revealIn(
            tester,
            find.byKey(const PageStorageKey('more-page')),
            entry,
          );
          await tester.tap(entry);
          await tester.pumpAndSettle();
          final standalone = sessions.single;
          final connectsBeforePin = List.of(standalone.connectCalls);
          final pin = find.byKey(ValueKey('dock-pin-$feature'));
          await tester.tap(pin);
          await tester.pumpAndSettle();
          expect(tester.widget<IconButton>(pin).isSelected, isTrue);
          expect(standalone.connectCalls, connectsBeforePin);
          expect(standalone.queryCalls, isEmpty);
          expect(loginCalls, 0);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(standalone.disposed, isTrue);
          sessions.clear();
        }

        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        await pinFromMore('exam', examSessions);

        expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.exam);
        expect(examSessions, isEmpty);
        for (var i = 0; i < 4; i++) {
          final size = tester.getSize(find.byKey(ValueKey('tab-$i')));
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
        }

        // Select 考试 tab -> remains idle (0 calls), then explicit connect + query.
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(examSessions, isEmpty);
        expect(
          find.byKey(const ValueKey('teaching-exam-idle-card')),
          findsOneWidget,
        );

        final examPage = find.byKey(
          const ValueKey('embedded-teaching-exam-page'),
        );
        await _revealIn(
          tester,
          examPage,
          find.byKey(const ValueKey('teaching-exam-connect-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-connect-button')),
        );
        await tester.pumpAndSettle();
        expect(examSessions, hasLength(1));
        expect(examSessions.single.connectCalls, [CampusLoginTarget.teaching]);
        expect(examSessions.single.queryCalls, isEmpty);

        examSessions.single.requireLogin();
        await tester.pumpAndSettle();
        final routeMenu = find.byKey(
          const ValueKey('teaching-exam-route-menu'),
        );
        final loginCard = find.byKey(
          const ValueKey('teaching-exam-login-card'),
        );
        expect(routeMenu, findsOneWidget);
        expect(
          find.descendant(of: loginCard, matching: routeMenu),
          findsOneWidget,
        );
        await _revealIn(tester, examPage, routeMenu);
        await tester.tap(routeMenu);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-target-vpn')),
        );
        await tester.pumpAndSettle();
        expect(examSessions.single.connectCalls, [
          CampusLoginTarget.teaching,
          CampusLoginTarget.vpn,
        ]);
        expect(examSessions.single.queryCalls, isEmpty);
        expect(loginCalls, 0);

        await _revealIn(
          tester,
          examPage,
          find.byKey(const ValueKey('teaching-exam-query-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-query-button')),
        );
        await tester.pumpAndSettle();
        expect(examSessions.single.queryCalls, ['2026-2027-1']);
        expect(find.text('合成中医基础理论'), findsOneWidget);

        // Leaving to 更多 disposes session; re-entering starts idle without stale data.
        await tester.tap(find.byKey(const ValueKey('tab-3')));
        await tester.pumpAndSettle();
        expect(examSessions.single.disposed, isTrue);

        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(examSessions, hasLength(1));
        expect(find.text('合成中医基础理论'), findsNothing);
        expect(
          find.byKey(const ValueKey('teaching-exam-idle-card')),
          findsOneWidget,
        );

        // Replace with 成绩 and 体测 from 更多, verify 0 auto calls and explicit connect + query.
        for (final (feature, tabId, connectKey, queryKey, expectedText) in [
          (
            'grade',
            'dock-tab-grade',
            'teaching-grade-connect-button',
            'teaching-grade-query-button',
            '合成方剂学',
          ),
          (
            'fitness',
            'dock-tab-fitness',
            'teaching-fitness-connect-button',
            'teaching-fitness-query-button',
            '2025年合成体质健康测试',
          ),
        ]) {
          await tester.tap(find.byKey(const ValueKey('tab-3')));
          await tester.pumpAndSettle();
          await pinFromMore(
            feature,
            feature == 'grade' ? gradeSessions : fitnessSessions,
          );
          expect(find.byKey(ValueKey(tabId)), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('tab-2')));
          await tester.pumpAndSettle();
          expect(
            tabId == 'dock-tab-grade' ? gradeSessions : fitnessSessions,
            isEmpty,
          );
          final connectBtn = find.byKey(ValueKey(connectKey));
          await _revealIn(
            tester,
            find.byKey(
              ValueKey('embedded-teaching-${tabId.split('-').last}-page'),
            ),
            connectBtn,
          );
          await tester.tap(connectBtn);
          await tester.pumpAndSettle();
          final queryBtn = find.byKey(ValueKey(queryKey));
          await _revealIn(
            tester,
            find.byKey(
              ValueKey('embedded-teaching-${tabId.split('-').last}-page'),
            ),
            queryBtn,
          );
          await tester.tap(queryBtn);
          await tester.pumpAndSettle();
          expect(find.text(expectedText), findsOneWidget);
        }

        // Removing the active shortcut takes the user back to More.
        await tester.tap(find.byKey(const ValueKey('dock-pin-fitness')));
        await tester.pumpAndSettle();
        expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);

        expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.none);
        expect(find.byKey(const ValueKey('tab-3')), findsNothing);
        expect(loginCalls, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
