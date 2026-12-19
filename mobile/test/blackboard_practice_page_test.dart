import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/blackboard_controller.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_page.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_practice.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_review_view.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

class _PracticeTestController extends ChangeNotifier
    implements BlackboardController {
  _PracticeTestController(this.page);

  @override
  bool connected = true;
  @override
  bool busy = false;
  @override
  bool ready = true;
  @override
  BlackboardPage? page;

  int showOfficialCalls = 0;
  int readCalls = 0;
  int openCalls = 0;
  int disconnectCalls = 0;

  @override
  void connect() {}

  @override
  void attach(BlackboardSession session, Future<void> Function(Uri) navigate) {}

  @override
  bool owns(BlackboardSession session) => false;

  @override
  void loading(BlackboardSession session) {}

  @override
  void loaded(BlackboardSession session) {}

  @override
  void historyChanged(BlackboardSession session) {}

  @override
  void failed(BlackboardSession session, BlackboardIssue issue) {}

  @override
  void foreground(bool value) {}

  @override
  void showOfficial() {
    if (!connected || busy || page == null) {
      return;
    }
    showOfficialCalls++;
    page = null;
    notifyListeners();
  }

  @override
  Future<void> read() async {
    readCalls++;
  }

  @override
  Future<void> open(BlackboardItem item) async {
    openCalls++;
  }

  @override
  void disconnect() {
    if (!connected) {
      return;
    }
    disconnectCalls++;
    connected = false;
    ready = false;
    page = null;
    notifyListeners();
  }
}

Widget _wrapPage(
  Widget home, {
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
  bool reduceMotion = false,
  AppearanceSettings settings = const AppearanceSettings(),
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(settings),
    ),
    currentAppearanceProvider.overrideWithValue(settings),
  ],
  child: MaterialApp(
    theme: appTheme(
      dark ? Brightness.dark : Brightness.light,
      settings: settings,
    ),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        padding: const EdgeInsets.only(top: 24, bottom: 20),
        textScaler: TextScaler.linear(scale),
        highContrast: highContrast,
        disableAnimations: reduceMotion,
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: home,
  ),
);

BlackboardReview _mixedReview() => BlackboardReview([
  BlackboardChoice(
    1,
    '合成练习题一（未明示题型）',
    '原成绩 0.5 分 / 满分 2.5 分',
    BlackboardQuestionType.unknown,
    const ['选项甲', '选项乙', '选项丙'],
    const {0, 2},
    const {1},
  ),
  BlackboardChoice(
    2,
    '合成练习题二（明确单选）',
    '原成绩 2 分 / 满分 2 分',
    BlackboardQuestionType.singleChoice,
    const ['干扰一', '正确项', '干扰二'],
    const {1},
    const {0},
  ),
  const BlackboardStem(3, '合成仅题干不可练题目', '1 分 / 满分 1 分'),
  const OfficialOnly(4),
]);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'launcher hides when no eligible questions exist and shows skipped count when eligible',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ineligibleOnly = BlackboardReview(const [
        BlackboardStem(1, '仅题干', '1/1'),
        OfficialOnly(2),
      ]);
      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardReviewView(
                review: ineligibleOnly,
                busy: false,
                onShowOfficial: () {},
                onDisconnect: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-launcher')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-random')),
        findsNothing,
      );

      // Mixed review reveals local practice launcher with skipped count.
      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardReviewView(
                review: _mixedReview(),
                busy: false,
                onShowOfficial: () {},
                onDisconnect: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-launcher')),
        findsOneWidget,
      );
      expect(find.text('可练 2 题，已跳过 2 题（仅本机练习，不回传）'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-random')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'sequential local practice hides original score, supports unknown multi-select, locks after check, summarizes, retries wrong, and triggers zero school actions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var officialCalls = 0;
      var disconnectCalls = 0;

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardReviewView(
                review: _mixedReview(),
                busy: false,
                onShowOfficial: () => officialCalls++,
                onDisconnect: () => disconnectCalls++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );
      expect(find.text('第 1 / 2 题'), findsOneWidget);
      expect(find.text('题型未明示'), findsOneWidget);
      expect(find.text('合成练习题一（未明示题型）'), findsOneWidget);
      // Original score and prior selection are hidden during practice.
      expect(find.textContaining('原成绩'), findsNothing);
      expect(
        find.byKey(const ValueKey('blackboard-practice-feedback')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-correct-0')),
        findsNothing,
      );

      // Confirm button is disabled until at least one option is chosen.
      final checkBtn = find.byKey(const ValueKey('blackboard-practice-check'));
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: checkBtn,
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      // Unknown type permits selecting multiple options without guessing.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-0')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-1')),
      );
      await tester.pump();

      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();

      // Feedback and correct answer appear only after checking.
      expect(
        find.byKey(const ValueKey('blackboard-practice-feedback')),
        findsOneWidget,
      );
      expect(find.text('回答有误（本机核对）'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-practice-correct-0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-correct-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-selected-1')),
        findsOneWidget,
      );

      // Next advances to Q2 (singleChoice replaces selection).
      final nextBtn = find.byKey(const ValueKey('blackboard-practice-next'));
      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      expect(find.text('第 2 / 2 题'), findsOneWidget);
      expect(find.text('单选'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-practice-feedback')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-0')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-1')),
      );
      await tester.pump();

      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();
      expect(find.text('回答正确（本机核对）'), findsOneWidget);

      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      // Finished summary displays counts and wrong-question retry button.
      expect(
        find.byKey(const ValueKey('blackboard-practice-summary')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('blackboard-practice-correct-count')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('blackboard-practice-wrong-count')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Retry wrong replays only the missed Q1.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-retry-wrong')),
      );
      await tester.pumpAndSettle();
      expect(find.text('第 1 / 1 题'), findsOneWidget);
      expect(find.text('合成练习题一（未明示题型）'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-0')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-2')),
      );
      await tester.pump();
      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();
      expect(find.text('回答正确（本机核对）'), findsOneWidget);

      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-retry-wrong')),
        findsNothing,
      );

      // Exiting finished round closes immediately without confirmation dialog.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-done-exit')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-exit-sheet')),
        findsNothing,
      );
      expect(officialCalls, 0);
      expect(disconnectCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'random practice starts cleanly and unfinished exit prompts confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(review: _mixedReview()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-random')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );

      // Back while unfinished opens confirmation sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-exit-sheet')),
        findsOneWidget,
      );

      // Cancel stays in practice.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-exit-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );

      // Confirm exits and clears practice.
      final exitBtn = find.byKey(const ValueKey('blackboard-practice-exit'));
      await _scrollTo(tester, exitBtn);
      await tester.tap(exitBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-exit-confirm')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'review disposal and school session invalidation clear school practice while independent bank ignores school logout',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Disposing parent BlackboardReviewView (via disconnect) closes practice.
      final controller = _PracticeTestController(_mixedReview());
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );

      controller.disconnect();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsNothing,
      );
      expect(controller.showOfficialCalls, 0);
      expect(controller.readCalls, 0);
      expect(controller.openCalls, 0);

      // 2. School logout invalidates non-independent practice (even with exit sheet open).
      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(review: _mixedReview()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-exit-sheet')),
        findsOneWidget,
      );

      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-exit-sheet')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsNothing,
      );

      // 3. Independent launcher survives school logout but still closes if launcher unmounts.
      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(
                review: _mixedReview(),
                independent: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('本机练习 · 独立题库'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();

      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'practice layout holds cleanly at 320dp 2.0x text scale in dark and high-contrast modes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final scenario in [
        (dark: false, highContrast: false),
        (dark: true, highContrast: false),
        (dark: true, highContrast: true),
      ]) {
        final settings = AppearanceSettings(
          glass: !scenario.highContrast,
          blur: !scenario.highContrast,
          contrast: scenario.highContrast ? 1 : 0,
        );
        await tester.pumpWidget(
          _wrapPage(
            Scaffold(
              body: SingleChildScrollView(
                child: BlackboardPracticeLauncher(review: _mixedReview()),
              ),
            ),
            dark: scenario.dark,
            scale: 2.0,
            highContrast: scenario.highContrast,
            reduceMotion: true,
            settings: settings,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('blackboard-practice-sequential')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final opt0 = find.byKey(const ValueKey('blackboard-practice-option-0'));
        await _scrollTo(tester, opt0);
        await tester.tap(opt0);
        await tester.pump();
        final checkBtn = find.byKey(
          const ValueKey('blackboard-practice-check'),
        );
        await _scrollTo(tester, checkBtn);
        await tester.tap(checkBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-practice-feedback')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Open unfinished exit sheet at 320dp 2.0x to verify stacked actions.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-practice-exit-sheet')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('blackboard-practice-exit-confirm')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
}
