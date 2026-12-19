import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/blackboard_controller.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/domain/blackboard_import.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_import_page.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_page.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

class _OfflineGuardController extends ChangeNotifier
    implements BlackboardController {
  int connectCalls = 0;

  @override
  bool get connected => false;
  @override
  bool get busy => false;
  @override
  bool get ready => false;
  @override
  BlackboardPage? get page => null;

  @override
  void connect() {
    connectCalls++;
  }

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
  void showOfficial() {}
  @override
  Future<void> read() async {}
  @override
  Future<void> open(BlackboardItem item) async {}
  @override
  void disconnect() {}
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

Future<void> _scrollTo(
  WidgetTester tester,
  Finder target, {
  Finder? scrollView,
}) async {
  final scrollable = scrollView != null
      ? find.descendant(of: scrollView, matching: find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  await tester.scrollUntilVisible(target, 200, scrollable: scrollable);
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

const _customBankJson = '''{
  "version": 1,
  "questions": [
    {"stem":"合成独立题干","options":["选项一","选项二"],"answers":[1]}
  ]
}''';

void main() {
  testWidgets(
    'pre-connect independent bank opens offline import page without connecting and configures plain non-learning input',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _OfflineGuardController();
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

      final openImport = find.byKey(const ValueKey('blackboard-open-import'));
      await _scrollTo(tester, openImport);
      await tester.tap(openImport);
      await tester.pumpAndSettle();

      expect(controller.connectCalls, 0);
      expect(
        find.byKey(const ValueKey('blackboard-import-page')),
        findsOneWidget,
      );
      expect(find.textContaining('自己有权使用的学习材料'), findsOneWidget);

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('blackboard-import-input')),
      );
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.smartDashesType, SmartDashesType.disabled);
      expect(field.smartQuotesType, SmartQuotesType.disabled);
      expect(field.maxLength, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'example overwrite confirmation, clear, controlled error without echoing input, and oversized rejection work cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapPage(const BlackboardImportPage()));
      await tester.pumpAndSettle();

      final input = find.byKey(const ValueKey('blackboard-import-input'));
      final submit = find.byKey(const ValueKey('blackboard-import-submit'));
      final exampleBtn = find.byKey(
        const ValueKey('blackboard-import-example'),
      );
      final clearBtn = find.byKey(const ValueKey('blackboard-import-clear'));

      // Empty input disables submit and fills example without confirmation.
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: submit, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNull,
      );
      await _scrollTo(tester, exampleBtn);
      await tester.tap(exampleBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-import-example-sheet')),
        findsNothing,
      );
      expect(
        tester.widget<TextField>(input).controller!.text,
        blackboardImportExample,
      );

      // Clear empties input.
      await _scrollTo(tester, clearBtn);
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);

      // Invalid input shows controlled error without echoing input or exception details.
      const secretText = '{"secret_user_text": broken}';
      await tester.enterText(input, secretText);
      await tester.pump();
      await _scrollTo(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final errorFinder = find.byKey(const ValueKey('blackboard-import-error'));
      expect(errorFinder, findsOneWidget);
      final errorText = tester.widget<Text>(errorFinder).data!;
      expect(errorText, contains('JSON 格式不正确'));
      expect(errorText, isNot(contains('secret_user_text')));
      expect(errorText, isNot(contains('FormatException')));

      // Non-empty input asks confirmation before replacing with example.
      await _scrollTo(tester, exampleBtn);
      await tester.tap(exampleBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-import-example-sheet')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('blackboard-import-example-cancel')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, secretText);

      // Oversized input is rejected whole by formatter without truncation, preserves prior text, and blocks stale import until recovered.
      await tester.enterText(input, _customBankJson);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: submit, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNotNull,
      );
      await tester.enterText(input, 'a' * (blackboardImportLimit + 1));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, _customBankJson);
      expect(find.text('题库过大，请拆分后导入'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: submit, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNull,
      );

      // A valid edit recovers import state and clears the oversized error.
      await tester.enterText(input, '$_customBankJson\n');
      await tester.pump();
      expect(errorFinder, findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: submit, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNotNull,
      );

      // Trigger oversized rejection again, then recover by confirming example replacement.
      await tester.enterText(input, 'a' * (blackboardImportLimit + 1));
      await tester.pumpAndSettle();
      expect(find.text('题库过大，请拆分后导入'), findsOneWidget);
      await _scrollTo(
        tester,
        exampleBtn,
        scrollView: find.byKey(const ValueKey('blackboard-import-scroll')),
      );
      await tester.tap(exampleBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-import-example-confirm')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(input).controller!.text,
        blackboardImportExample,
      );
      expect(errorFinder, findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(of: submit, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'successful import clears input, distinguishes example/personal自带答案 from school answers without leaking before check, and supports re-import',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapPage(const BlackboardImportPage()));
      await tester.pumpAndSettle();

      await _scrollTo(
        tester,
        find.byKey(const ValueKey('blackboard-import-example')),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-import-example')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.byKey(const ValueKey('blackboard-import-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-import-submit')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('blackboard-import-ready')),
        findsOneWidget,
      );
      expect(find.text('合成示例题库已载入'), findsOneWidget);
      expect(find.text('共 2 题'), findsOneWidget);
      expect(find.text('示例自带答案 · 非学校会话'), findsOneWidget);
      expect(find.text('本机练习 · 独立题库'), findsOneWidget);
      expect(find.text('自带答案 · 离线独立'), findsOneWidget);

      // Practice from imported bank: no answer leaked pre-check, shows 自带答案 post-check.
      final seqBtn = find.byKey(
        const ValueKey('blackboard-practice-sequential'),
      );
      await _scrollTo(tester, seqBtn);
      await tester.tap(seqBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('blackboard-practice-feedback')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-practice-correct-1')),
        findsNothing,
      );
      expect(find.text('学校答案'), findsNothing);

      // School logout does NOT disrupt independent bank practice.
      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-practice-page')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-option-1')),
      );
      await tester.pump();
      final checkBtn = find.byKey(const ValueKey('blackboard-practice-check'));
      await _scrollTo(tester, checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();
      expect(find.text('回答正确（按题库自带答案）'), findsOneWidget);
      expect(find.text('自带答案'), findsOneWidget);
      expect(find.text('学校答案'), findsNothing);

      // Exit unfinished practice and re-import custom personal bank.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-practice-exit-confirm')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('blackboard-import-reimport')),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('blackboard-import-input'));
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);

      await tester.enterText(input, _customBankJson);
      await tester.pump();
      await _scrollTo(
        tester,
        find.byKey(const ValueKey('blackboard-import-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-import-submit')));
      await tester.pumpAndSettle();
      expect(find.text('独立题库已导入'), findsOneWidget);
      expect(find.text('共 1 题'), findsOneWidget);
      expect(find.text('题库自带答案 · 非学校会话'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'independent import page lays out cleanly at 320dp 2.0x in dark high-contrast mode',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapPage(
          const BlackboardImportPage(),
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
      expect(tester.takeException(), isNull);

      final importScroll = find.byKey(
        const ValueKey('blackboard-import-scroll'),
      );
      final exampleBtn = find.byKey(
        const ValueKey('blackboard-import-example'),
      );
      await _scrollTo(tester, exampleBtn, scrollView: importScroll);
      await tester.tap(exampleBtn);
      await tester.pumpAndSettle();

      final submit = find.byKey(const ValueKey('blackboard-import-submit'));
      await _scrollTo(tester, submit, scrollView: importScroll);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-import-ready')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
