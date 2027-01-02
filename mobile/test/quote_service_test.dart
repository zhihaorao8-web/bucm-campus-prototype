import 'dart:math' as math;
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/quote_service.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/schedule/today_quote_banner.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:campus_schedule/ui/settings/appearance_page.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_schedule_repository.dart';
import 'support/memory_appearance.dart';
import 'support/sample_course.dart';

Future<ProviderContainer> _pumpQuoteHarness(
  WidgetTester tester, {
  required QuoteService service,
  required MemoryAppearanceRepository appearanceRepo,
  required ScheduleData schedule,
  required Widget home,
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
  bool reduced = false,
  DateTime? now,
}) async {
  final container = ProviderContainer(
    overrides: [
      if (now != null) schoolTimeSourceProvider.overrideWithValue(() => now),
      ambientMotionEnabledProvider.overrideWithValue(false),
      quoteServiceProvider.overrideWithValue(service),
      appearanceRepositoryProvider.overrideWithValue(appearanceRepo),
      repositoryProvider.overrideWithValue(MemoryRepository(schedule)),
    ],
  );
  addTearDown(container.dispose);
  await container.read(appearanceProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        key: ObjectKey(container),
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            highContrast: highContrast,
            disableAnimations: reduced,
          ),
          child: MiuixThemeBridge(child: child!),
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _AlternatingQuotes extends QuoteService {
  @override
  DailyQuote pickLocal({math.Random? random, String? excludeText}) =>
      DailyQuote(text: excludeText == '短句' ? '第一行\n第二行' : '短句', source: '合成语录');
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets('quote drifts and resizes both ways (reduced=$reduced)', (
      tester,
    ) async {
      await _pumpQuoteHarness(
        tester,
        service: _AlternatingQuotes(),
        appearanceRepo: MemoryAppearanceRepository(),
        schedule: const ScheduleData(),
        reduced: reduced,
        home: const Scaffold(
          body: SingleChildScrollView(child: TodayQuoteBanner()),
        ),
      );
      final strip = find.byKey(const ValueKey('today-quote-strip'));
      final size = find.descendant(
        of: strip,
        matching: find.byType(AnimatedSize),
      );
      expect(size, reduced ? findsNothing : findsOneWidget);
      double height() => tester.getSize(strip).height;
      final short = height();
      for (final incoming in ['第一行\n第二行', '短句']) {
        final start = height();
        await tester.tap(find.byKey(const ValueKey('today-quote-refresh')));
        await tester.pump();
        expect(find.text(incoming), findsOneWidget);
        if (!reduced) {
          expect(height(), start);
          final slide = find
              .ancestor(
                of: find.text(incoming),
                matching: find.byType(SlideTransition),
              )
              .first;
          Offset offset() =>
              tester.widget<SlideTransition>(slide).position.value;
          expect(offset(), const Offset(0, .08));
          // Sample early, before the shrinking text reaches the button minimum.
          await tester.pump();
          await tester.pump(AppMotion.segment ~/ 8);
          expect(offset().dy, allOf(greaterThan(0), lessThan(.08)));
          final middle = height();
          await tester.pumpAndSettle();
          expect(offset(), Offset.zero);
          expect(
            middle,
            allOf(
              greaterThan(math.min(start, height())),
              lessThan(math.max(start, height())),
            ),
          );
        }
        expect(height(), incoming == '短句' ? equals(short) : greaterThan(short));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'DailyQuote parses valid Hitokoto JSON and rejects invalid payloads',
    () {
      final parsed = DailyQuote.tryFromHitokotoJson({
        'hitokoto': '  山川异域，风月同天。  ',
        'from': ' 绣袈裟衣缘 ',
        'from_who': ' 长屋 ',
      });
      expect(parsed, isNotNull);
      expect(parsed!.text, '山川异域，风月同天。');
      expect(parsed.attribution, '绣袈裟衣缘 · 长屋');
      expect(parsed.isOnline, isTrue);

      expect(DailyQuote.tryFromHitokotoJson({'hitokoto': ''}), isNull);
      expect(DailyQuote.tryFromHitokotoJson({'hitokoto': '坏\x00控制字符'}), isNull);
      expect(DailyQuote.tryFromHitokotoJson({'hitokoto': '字' * 121}), isNull);
    },
  );

  test(
    'QuoteService stays strictly offline unless allowOnline is true',
    () async {
      var called = 0;
      final offlineFirst = QuoteService(
        fetcher: () async {
          called++;
          return const DailyQuote(text: '在线句', source: '一言', isOnline: true);
        },
      );

      final first = await offlineFirst.nextQuote(
        allowOnline: false,
        random: math.Random(1),
      );
      expect(first.isOnline, isFalse);
      expect(called, 0);

      final nextLocal = offlineFirst.pickLocal(
        random: math.Random(1),
        excludeText: first.text,
      );
      expect(nextLocal.text, isNot(first.text));

      final online = await offlineFirst.nextQuote(allowOnline: true);
      expect(called, 1);
      expect(online.isOnline, isTrue);
      expect(online.text, '在线句');

      final failing = QuoteService(
        fetcher: () async => throw StateError('offline'),
      );
      final fallback = await failing.nextQuote(
        allowOnline: true,
        random: math.Random(2),
      );
      expect(fallback.isOnline, isFalse);
      expect(
        QuoteService.localQuotes.any((q) => q.text == fallback.text),
        isTrue,
      );
    },
  );

  test(
    'AppearanceSettings keeps old JSON compatibility and validates onlineQuotes',
    () {
      final legacy = const AppearanceSettings().toJson()
        ..remove('onlineQuotes');
      final loaded = AppearanceSettings.fromJson(legacy);
      expect(loaded.onlineQuotes, isFalse);

      final enabled = AppearanceSettings.fromJson({
        ...legacy,
        'onlineQuotes': true,
      });
      expect(enabled.onlineQuotes, isTrue);

      expect(
        () => AppearanceSettings.fromJson({...legacy, 'onlineQuotes': 'yes'}),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'Today places the refreshable quote below the date and prioritizes the course on compact screens',
    (tester) async {
      var hits = 0;
      final service = QuoteService(
        fetcher: () async {
          hits++;
          return DailyQuote(
            text: '远赴人间惊鸿宴 $hits',
            source: '合成一言',
            author: '测试',
            isOnline: true,
          );
        },
      );
      final now = DateTime(2026, 10, 14, 9);
      final schedule = ScheduleData(
        courses: [sample(day: now.weekday, termStart: '2026-08-10')],
      );

      for (final (width, dark, scale, highContrast) in [
        (390.0, false, 1.0, false),
        (320.0, true, 1.5, false),
        (320.0, false, 2.0, true),
      ]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pumpQuoteHarness(
          tester,
          service: service,
          appearanceRepo: MemoryAppearanceRepository(),
          now: now,
          schedule: schedule,
          dark: dark,
          scale: scale,
          highContrast: highContrast,
          home: const AppShell(),
        );

        final strip = find.byKey(const ValueKey('today-quote-strip'));
        final list = find
            .descendant(
              of: find.byKey(const PageStorageKey('today-page')),
              matching: find.byType(Scrollable),
            )
            .first;
        final focus = find.byKey(const ValueKey('today-focus'));
        expect(focus, findsOneWidget);
        final focusTop = tester.getTopLeft(focus).dy;
        final scroll = tester.state<ScrollableState>(list).position;
        if (width == 390) {
          expect(
            tester.getBottomLeft(strip).dy,
            lessThan(tester.getTopLeft(focus).dy),
          );
          expect(
            tester.getBottomLeft(find.text('第 10 教学周')).dy,
            lessThan(tester.getTopLeft(strip).dy),
          );
        }
        await tester.scrollUntilVisible(strip, 160, scrollable: list);
        await tester.pumpAndSettle();
        expect(strip, findsOneWidget);
        if (width == 320) {
          // Large text can put the quote outside the initial list cache.
          expect(
            tester.getTopLeft(strip).dy + scroll.pixels,
            greaterThan(focusTop),
          );
        }
        final surface = tester.widget<Material>(strip);
        expect(
          surface.color,
          highContrast ? isNot(Colors.transparent) : Colors.transparent,
        );
        expect(hits, 0);

        final beforeText = tester
            .widgetList<Text>(
              find.descendant(of: strip, matching: find.byType(Text)),
            )
            .first
            .data;
        final refresh = find.byKey(const ValueKey('today-quote-refresh'));
        await Scrollable.ensureVisible(tester.element(refresh), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        final afterText = tester
            .widgetList<Text>(
              find.descendant(of: strip, matching: find.byType(Text)),
            )
            .first
            .data;
        expect(afterText, isNot(beforeText));
        expect(hits, 0);
        expect(tester.takeException(), isNull);
      }

      // Empty schedule retains compact above-the-fold CTA without quote strip.
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pumpQuoteHarness(
        tester,
        service: service,
        appearanceRepo: MemoryAppearanceRepository(),
        schedule: const ScheduleData(),
        home: const AppShell(),
      );
      expect(find.byKey(const ValueKey('today-quote-strip')), findsNothing);
      expect(find.text('先体验合成示例'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Let the externally owned container run the shell provider's disposal.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'Appearance setting onlineQuotes switch toggles and triggers online fetch',
    (tester) async {
      var onlineHits = 0;
      final service = QuoteService(
        fetcher: () async {
          onlineHits++;
          return const DailyQuote(
            text: '清风拂山岗',
            source: '测试词话',
            isOnline: true,
          );
        },
      );
      await _pumpQuoteHarness(
        tester,
        service: service,
        appearanceRepo: MemoryAppearanceRepository(
          const AppearanceSettings(onlineQuotes: true),
        ),
        schedule: ScheduleData(courses: [sample()]),
        now: DateTime(2026, 9, 7, 9),
        home: const AppShell(),
      );
      expect(onlineHits, greaterThanOrEqualTo(1));
      expect(find.text('清风拂山岗'), findsOneWidget);
      expect(find.text('一言'), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final toggleRepo = MemoryAppearanceRepository();
      await _pumpQuoteHarness(
        tester,
        service: service,
        appearanceRepo: toggleRepo,
        schedule: const ScheduleData(),
        home: const AppearancePage(),
      );
      final toggleFinder = find.text('在线一言');
      await tester.scrollUntilVisible(toggleFinder, 200);
      await tester.ensureVisible(toggleFinder);
      await tester.pumpAndSettle();
      expect(toggleFinder, findsOneWidget);
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(toggleRepo.value.onlineQuotes, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
