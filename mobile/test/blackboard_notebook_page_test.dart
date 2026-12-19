import 'dart:async';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/blackboard_notebook.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_page.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_practice.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

typedef _Mark = ({bool favorite, int attempts, int successes, bool missed});

class _MemoryNotebook extends ChangeNotifier implements BlackboardNotebook {
  _MemoryNotebook(this.review, {this.independent = false}) {
    _unsubscribe = independent ? () {} : schoolSessionEpoch.listen(_reset);
  }

  @override
  final BlackboardReview review;
  @override
  final bool independent;

  late final VoidCallback _unsubscribe;
  final _marks = <BlackboardChoice, _Mark>{};

  @override
  bool enabled = false;
  @override
  bool busy = false;
  @override
  bool failed = false;

  int loadCalls = 0;
  int recordCalls = 0;
  int clearCalls = 0;
  bool failNextLoad = false;
  bool failNextFavorite = false;
  bool failNextRecord = false;
  Completer<void>? gate;

  void _reset() {
    enabled = false;
    busy = false;
    failed = false;
    _marks.clear();
    notifyListeners();
  }

  _Mark _mark(BlackboardChoice q) => enabled
      ? (_marks[q] ??
            (favorite: false, attempts: 0, successes: 0, missed: false))
      : (favorite: false, attempts: 0, successes: 0, missed: false);

  @override
  bool favorite(BlackboardChoice q) => _mark(q).favorite;

  @override
  int attempts(BlackboardChoice q) => _mark(q).attempts;

  @override
  int successes(BlackboardChoice q) => _mark(q).successes;

  @override
  BlackboardReview get favorites => BlackboardReview(
    enabled
        ? review.questions
              .whereType<BlackboardChoice>()
              .where(favorite)
              .toList()
        : const [],
    attempt: review.attempt,
  );

  @override
  BlackboardReview get mistakes => BlackboardReview(
    enabled
        ? review.questions
              .whereType<BlackboardChoice>()
              .where((q) => _mark(q).missed)
              .toList()
        : const [],
    attempt: review.attempt,
  );

  @override
  Future<void> load() async {
    if (busy) {
      return;
    }
    loadCalls++;
    busy = true;
    failed = false;
    notifyListeners();
    await gate?.future;
    busy = false;
    if (failNextLoad || (!independent && review.attempt == null)) {
      failed = true;
    } else {
      enabled = true;
    }
    notifyListeners();
  }

  @override
  Future<void> toggleFavorite(BlackboardChoice q) async {
    if (busy || !enabled) {
      return;
    }
    busy = true;
    failed = false;
    notifyListeners();
    await gate?.future;
    busy = false;
    if (failNextFavorite) {
      failed = true;
    } else {
      final m = _mark(q);
      _marks[q] = (
        favorite: !m.favorite,
        attempts: m.attempts,
        successes: m.successes,
        missed: m.missed,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> record(BlackboardChoice q, bool correct) async {
    if (busy || !enabled) {
      return;
    }
    recordCalls++;
    busy = true;
    failed = false;
    notifyListeners();
    await gate?.future;
    busy = false;
    if (failNextRecord) {
      failed = true;
    } else {
      final m = _mark(q);
      _marks[q] = (
        favorite: m.favorite,
        attempts: m.attempts + 1,
        successes: m.successes + (correct ? 1 : 0),
        missed: !correct,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> clear() async {
    if (busy) {
      return;
    }
    clearCalls++;
    busy = true;
    failed = false;
    notifyListeners();
    await gate?.future;
    failNextLoad = false;
    _reset();
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }
}

Widget _wrapPage(
  Widget home, {
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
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
        disableAnimations: true,
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: home,
  ),
);

BlackboardChoice _q1() => BlackboardChoice(
  1,
  '合成记录题一',
  '1 分 / 满分 2 分',
  BlackboardQuestionType.unknown,
  const ['选项甲', '选项乙', '选项丙'],
  const {0, 2},
  const {1},
);

BlackboardChoice _q2() => BlackboardChoice(
  2,
  '合成记录题二',
  '2 分 / 满分 2 分',
  BlackboardQuestionType.singleChoice,
  const ['干扰一', '正确项', '干扰二'],
  const {1},
  const {0},
);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'review without attempt hides opt-in records while preserving normal practice',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final review = BlackboardReview([_q1(), _q2()]);
      final notebook = _MemoryNotebook(review);
      addTearDown(notebook.dispose);

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(
                review: review,
                currentQuestion: review.questions.first,
                notebook: notebook,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(notebook.loadCalls, 0);
      expect(
        find.byKey(const ValueKey('blackboard-records-unavailable')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-records-enable')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-favorite')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'opt-in notebook performs zero initial load, supports favorite, auto-record, favorites/mistakes practice, and confirmed clear',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final q1 = _q1();
      final q2 = _q2();
      final review = BlackboardReview([q1, q2], attempt: 'synthetic');
      final notebook = _MemoryNotebook(review);
      addTearDown(notebook.dispose);

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(
                review: review,
                currentQuestion: q1,
                notebook: notebook,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(notebook.enabled, isFalse);
      expect(notebook.loadCalls, 0);
      expect(
        find.byKey(const ValueKey('blackboard-records-disclosure')),
        findsOneWidget,
      );

      // Explicitly enable local records.
      await tester.tap(find.byKey(const ValueKey('blackboard-records-enable')));
      await tester.pumpAndSettle();
      expect(notebook.loadCalls, 1);
      expect(notebook.enabled, isTrue);
      expect(find.text('收藏 0 · 近期错题 0'), findsOneWidget);
      expect(find.text('当前题记录：已练 0 次 · 对 0 次'), findsOneWidget);

      // Favorite current question on review launcher.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-review-favorite')),
      );
      await tester.pumpAndSettle();
      expect(notebook.favorite(q1), isTrue);
      expect(find.text('已收藏本题'), findsOneWidget);
      expect(find.text('收藏 1 · 近期错题 0'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-practice-favorites')),
        findsOneWidget,
      );

      // Enter sequential practice: auto-record on check and toggle favorite in-page.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      expect(find.text('已收藏本题'), findsOneWidget);
      expect(find.text('本机记录：已练 0 次 · 对 0 次'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-1')),
      );
      await tester.pump();
      final checkBtn = find.byKey(const ValueKey('blackboard-practice-check'));
      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();
      expect(notebook.attempts(q1), 1);
      expect(notebook.successes(q1), 0);
      expect(notebook.mistakes.questions, [q1]);

      final nextBtn = find.byKey(const ValueKey('blackboard-practice-next'));
      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-favorite')),
      );
      await tester.pumpAndSettle();
      expect(notebook.favorite(q2), isTrue);

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-1')),
      );
      await tester.pump();
      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();
      expect(notebook.attempts(q2), 1);
      expect(notebook.successes(q2), 1);

      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-done-exit')),
      );
      await tester.pumpAndSettle();

      expect(find.text('收藏 2 · 近期错题 1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-practice-mistakes')),
        findsOneWidget,
      );

      // Practice recent mistakes replays only Q1 and clears mistake once right.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-mistakes')),
      );
      await tester.pumpAndSettle();
      expect(find.text('第 1 / 1 题'), findsOneWidget);
      expect(find.text('合成记录题一'), findsOneWidget);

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
      expect(notebook.attempts(q1), 2);
      expect(notebook.successes(q1), 1);
      expect(notebook.mistakes.questions, isEmpty);

      await _scrollTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-done-exit')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-mistakes')),
        findsNothing,
      );

      // Clear requires confirmation; cancel preserves records, confirm wipes all.
      final clearBtn = find.byKey(const ValueKey('blackboard-records-clear'));
      await _scrollTo(tester, clearBtn);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-cancel')),
      );
      await tester.pumpAndSettle();
      expect(notebook.clearCalls, 0);
      expect(notebook.enabled, isTrue);

      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-confirm')),
      );
      await tester.pumpAndSettle();
      expect(notebook.clearCalls, 1);
      expect(notebook.enabled, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'load failure does not block in-memory practice and busy/retry guards prevent duplicate records',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final q1 = _q1();
      final review = BlackboardReview([q1, _q2()], attempt: 'synthetic');
      final notebook = _MemoryNotebook(review)..failNextLoad = true;
      addTearDown(notebook.dispose);

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(
                review: review,
                currentQuestion: q1,
                notebook: notebook,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Failed load displays error and clear option without blocking practice.
      await tester.tap(find.byKey(const ValueKey('blackboard-records-enable')));
      await tester.pumpAndSettle();
      expect(notebook.failed, isTrue);
      expect(
        find.byKey(const ValueKey('blackboard-records-error')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-exit-confirm')),
      );
      await tester.pumpAndSettle();

      // Clear resets failure, and in-flight load disables practice launch.
      await tester.tap(find.byKey(const ValueKey('blackboard-records-clear')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-confirm')),
      );
      await tester.pumpAndSettle();

      final loadGate = Completer<void>();
      notebook.gate = loadGate;
      await tester.tap(find.byKey(const ValueKey('blackboard-records-enable')));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(
                  const ValueKey('blackboard-practice-sequential'),
                ),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      loadGate.complete();
      notebook.gate = null;
      await tester.pumpAndSettle();
      expect(notebook.enabled, isTrue);

      // Inside practice: busy favorite disables check, busy record disables next.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-sequential')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-0')),
      );
      await tester.pump();

      final favGate = Completer<void>();
      notebook.gate = favGate;
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-favorite')),
      );
      await tester.pump();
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
      favGate.complete();
      notebook.gate = null;
      await tester.pumpAndSettle();

      final recordGate = Completer<void>();
      notebook.gate = recordGate;
      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pump();
      final nextBtn = find.byKey(const ValueKey('blackboard-practice-next'));
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: nextBtn, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNull,
      );
      recordGate.complete();
      notebook.gate = null;
      await tester.pumpAndSettle();
      expect(notebook.recordCalls, 1);

      // Favorite failure after succeeded record must NOT show retry-record button.
      notebook.failNextFavorite = true;
      final favBtn = find.byKey(const ValueKey('blackboard-practice-favorite'));
      await _scrollTo(tester, favBtn);
      await tester.tap(favBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-record-error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-record-retry')),
        findsNothing,
      );
      expect(notebook.recordCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'pre-connect clear all confirms and recovers from errors, independent notebook survives logout, and 320dp 2.0x dark/high-contrast holds cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var clearCalls = 0;
      var shouldFail = true;

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            clearAllRecords: () async {
              clearCalls++;
              if (shouldFail) {
                throw StateError('synthetic clear failure');
              }
            },
          ),
          dark: true,
          scale: 2.0,
          highContrast: true,
          settings: const AppearanceSettings(
            glass: false,
            blur: false,
            contrast: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final clearBtn = find.byKey(
        const ValueKey('blackboard-preconnect-clear-records'),
      );
      await _scrollTo(tester, clearBtn);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-cancel')),
      );
      await tester.pumpAndSettle();
      expect(clearCalls, 0);

      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-confirm')),
      );
      await tester.pumpAndSettle();
      expect(clearCalls, 1);
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-clear-error')),
        findsOneWidget,
      );

      shouldFail = false;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await _scrollTo(tester, clearBtn);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-clear-records-confirm')),
      );
      await tester.pumpAndSettle();
      expect(clearCalls, 2);
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-clear-error')),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Independent notebook allows opt-in without attempt and survives school logout at 320dp 2.0x.
      final q1 = _q1();
      final bankReview = BlackboardReview([q1]);
      final independentBook = _MemoryNotebook(bankReview, independent: true);
      addTearDown(independentBook.dispose);

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: SingleChildScrollView(
              child: BlackboardPracticeLauncher(
                review: bankReview,
                independent: true,
                currentQuestion: q1,
                notebook: independentBook,
              ),
            ),
          ),
          dark: true,
          scale: 2.0,
          highContrast: true,
          settings: const AppearanceSettings(
            glass: false,
            blur: false,
            contrast: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final enableBtn = find.byKey(const ValueKey('blackboard-records-enable'));
      await _scrollTo(tester, enableBtn);
      await tester.tap(enableBtn);
      await tester.pumpAndSettle();
      expect(independentBook.enabled, isTrue);

      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(independentBook.enabled, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
