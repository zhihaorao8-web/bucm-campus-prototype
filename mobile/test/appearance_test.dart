import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/main.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/design/app_palette.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/settings/appearance_page.dart';
import 'package:campus_schedule/ui/common/interface_scale.dart';
import 'support/memory_schedule_repository.dart';
import 'support/memory_appearance.dart';

void main() {
  test(
    'appearance survives a new repository and rejects invalid files without deleting them',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'campus-appearance-synthetic-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final repo = FileAppearanceRepository(directory: folder);
      expect((await repo.load()).mode, ThemeMode.system);
      const settings = AppearanceSettings(
        mode: ThemeMode.dark,
        monet: true,
        accent: 0xff00897b,
        variant: DynamicSchemeVariant.fidelity,
        blur: false,
        floating: false,
        predictiveBack: false,
        swipeBack: false,
        swipePages: true,
        scale: 1.2,
        aurora: false,
        backdropTheme: BackdropTheme.grainGradient,
        lightBackdropTheme: BackdropTheme.peachSorbet,
        darkBackdropTheme: BackdropTheme.inkOrbit,
        paperTexture: false,
        softCards: true,
        showWeekend: true,
      );
      await repo.save(settings);
      final reopened = await FileAppearanceRepository(directory: folder).load();
      expect(reopened.toJson(), settings.toJson());
      expect(reopened.backdropForBrightness(false), BackdropTheme.peachSorbet);
      expect(reopened.backdropForBrightness(true), BackdropTheme.inkOrbit);
      final file = File('${folder.path}/appearance-v1.json');
      await file.writeAsString(
        jsonEncode({...settings.toJson(), 'contrast': 1}),
      );
      final legacy = await repo.load();
      expect(legacy.toJson(), settings.toJson());
      await repo.save(legacy);
      expect(
        jsonDecode(await file.readAsString()),
        isNot(contains('contrast')),
      );
      await file.writeAsString(jsonEncode({...settings.toJson(), 'scale': 7}));
      await expectLater(repo.load(), throwsFormatException);
      expect(await file.exists(), isTrue);
      expect((jsonDecode(await file.readAsString()) as Map)['scale'], 7);
    },
  );
  test(
    'old appearance files gain optional quiet-depth defaults without losing choices',
    () {
      final old = const AppearanceSettings(accent: 0xff00897b).toJson()
        ..remove('aurora')
        ..remove('backdropTheme')
        ..remove('paperTexture')
        ..remove('softCards')
        ..remove('showWeekend');
      final loaded = AppearanceSettings.fromJson(old);
      expect(loaded.accent, 0xff00897b);
      expect(loaded.aurora, isTrue);
      expect(loaded.backdropTheme, BackdropTheme.diffusion);
      expect(loaded.lightBackdropTheme, isNull);
      expect(loaded.darkBackdropTheme, isNull);
      expect(loaded.paperTexture, isTrue);
      expect(loaded.softCards, isFalse);
      expect(loaded.showWeekend, isFalse);
      expect(
        () => AppearanceSettings.fromJson({...old, 'aurora': 'true'}),
        throwsFormatException,
      );
      expect(
        () => AppearanceSettings.fromJson({...old, 'backdropTheme': 'invalid'}),
        throwsFormatException,
      );
    },
  );
  test('saved Ink rings selections carry over to Emerald night', () {
    final settings = const AppearanceSettings(
      lightBackdropTheme: BackdropTheme.lagoon,
    ).toJson();
    for (final key in ['backdropTheme', 'darkBackdropTheme']) {
      final loaded = AppearanceSettings.fromJson({
        ...settings,
        key: 'inkRings',
      });
      expect(loaded.backdropForBrightness(true), BackdropTheme.emeraldNight);
      expect(loaded.backdropForBrightness(false), BackdropTheme.lagoon);
      expect(loaded.toJson()[key], 'emeraldNight');
    }
  });
  test(
    'queued changes retain previous updates; failed writes retain published settings',
    () async {
      final repo = MemoryAppearanceRepository();
      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appearanceProvider.future);
      final controller = container.read(appearanceProvider.notifier);
      await Future.wait([
        controller.change((v) => v.copyWith(mode: ThemeMode.dark)),
        controller.change((v) => v.copyWith(blur: false)),
      ]);
      expect(repo.value.mode, ThemeMode.dark);
      expect(repo.value.blur, isFalse);
      repo.fail = true;
      await expectLater(
        controller.change((v) => v.copyWith(scale: 1.2)),
        throwsStateError,
      );
      expect(container.read(appearanceProvider).requireValue.scale, 1);
      repo.fail = false;
      await controller.change((v) => v.copyWith(glass: false));
      expect(repo.value.glass, isFalse);
    },
  );
  test(
    'accent, variant and predictive animation apply while retired contrast is ignored',
    () {
      final base = appTheme(Brightness.light);
      final custom = appTheme(
        Brightness.light,
        settings: const AppearanceSettings(accent: 0xffc05072),
      );
      expect(custom.colorScheme.primary, isNot(base.colorScheme.primary));
      final fidelity = appTheme(
        Brightness.light,
        settings: const AppearanceSettings(
          accent: 0xffc05072,
          variant: DynamicSchemeVariant.fidelity,
        ),
      );
      expect(
        fidelity.colorScheme.primaryContainer,
        isNot(custom.colorScheme.primaryContainer),
      );
      expect(
        appTheme(
          Brightness.light,
          settings: AppearanceSettings.fromJson({
            'schema': 1,
            'accent': 0xffc05072,
            'contrast': 1,
          }),
        ).colorScheme,
        custom.colorScheme,
      );
      expect(
        appTheme(
          Brightness.light,
          settings: const AppearanceSettings(predictiveBack: false),
        ).pageTransitionsTheme.builders[TargetPlatform.android],
        isA<ZoomPageTransitionsBuilder>(),
      );
      expect(
        base.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<PredictiveBackPageTransitionsBuilder>(),
      );
    },
  );
  testWidgets(
    'root applies theme, system Monet, blur, flat dock and scale with working hit testing',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MemoryAppearanceRepository();
      var systemInfoReads = 0;
      var systemAccent = 0xff00897b;
      var systemVersion = '1';
      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(repo),
          repositoryProvider.overrideWithValue(
            MemoryRepository(const ScheduleData()),
          ),
          appInfoProvider.overrideWith((ref) async {
            systemInfoReads++;
            return AppPlatformInfo(
              version: systemVersion,
              sdk: 36,
              systemAccent: systemAccent,
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appearanceProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CampusApp(),
        ),
      );
      await tester.pumpAndSettle();
      final controller = container.read(appearanceProvider.notifier);
      Color primary() => Theme.of(
        tester.element(find.byKey(const ValueKey('tab-0'))),
      ).colorScheme.primary;
      await controller.change(
        (v) => v.copyWith(mode: ThemeMode.light, accent: 0xffc05072),
      );
      await tester.pumpAndSettle();
      SystemUiOverlayStyle systemBars() => tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byKey(const ValueKey('app-system-bars')),
          )
          .value;
      expect(systemBars().statusBarIconBrightness, Brightness.dark);
      expect(systemBars().systemNavigationBarIconBrightness, Brightness.dark);
      final manual = primary();
      expect(systemInfoReads, 0);
      await controller.change((v) => v.copyWith(monet: true));
      await tester.pumpAndSettle();
      final system = primary();
      expect(system, isNot(manual));
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      systemVersion = '2';
      container.invalidate(appInfoProvider);
      await tester.pumpAndSettle();
      expect(systemInfoReads, 2);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)),
        same(materialApp),
      );
      systemAccent = 0xffc05072;
      container.invalidate(appInfoProvider);
      await tester.pumpAndSettle();
      final newSystem = primary();
      expect(newSystem, isNot(system));
      await controller.change((v) => v.copyWith(accent: 0xff7e57c2));
      await tester.pumpAndSettle();
      expect(primary(), newSystem);
      await controller.change(
        (v) => v.copyWith(mode: ThemeMode.dark, blur: false, floating: false),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(
          tester.element(find.byKey(const ValueKey('tab-0'))),
        ).brightness,
        Brightness.dark,
      );
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('dock-blur')))
            .enabled,
        isFalse,
      );
      expect(
        tester.widget<MiuixTopAppBar>(find.byType(MiuixTopAppBar)).blurred,
        isFalse,
      );
      expect(systemBars().statusBarIconBrightness, Brightness.light);
      expect(systemBars().systemNavigationBarIconBrightness, Brightness.light);
      final dock = tester.getRect(find.byKey(const ValueKey('dock-blur')));
      expect(dock.left, 0);
      expect(dock.right, 390);
      await controller.change((v) => v.copyWith(scale: 1.2));
      await tester.pumpAndSettle();
      expect(
        tester.widget<InterfaceScale>(find.byType(InterfaceScale)).scale,
        1.2,
      );
      expect(
        tester.getSize(find.byType(Scaffold).first).width,
        closeTo(325, .1),
      );
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .selected,
        isTrue,
      );
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'appearance controls save and disabled glass requires floating blur',
    (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MemoryAppearanceRepository();
      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(repo),
          repositoryProvider.overrideWithValue(
            MemoryRepository(const ScheduleData()),
          ),
          appInfoProvider.overrideWith(
            (ref) async =>
                const AppPlatformInfo(sdk: 36, systemAccent: 0xff00897b),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(appearanceProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CampusApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('外观设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();
      expect(repo.value.mode, ThemeMode.dark);
      for (final title in ['课表显示', '主题与背景', '底栏与手势']) {
        expect(find.text(title), findsOneWidget);
      }
      await tester.tap(find.byTooltip('定位设置分组'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jump-底栏与手势')));
      await tester.pumpAndSettle();
      final blur = find.byKey(const ValueKey('appearance-模糊'));
      expect(blur.hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        blur,
        220,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('settings-route-外观设置')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await Scrollable.ensureVisible(tester.element(blur), alignment: .5);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(blur),
        matchesSemantics(
          label: '模糊\n顶栏与底栏',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(blur);
      await tester.pumpAndSettle();
      expect(repo.value.blur, isFalse);
      expect(
        tester.getSemantics(blur),
        matchesSemantics(
          label: '模糊\n顶栏与底栏',
          hasToggledState: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      final node = tester.getSemantics(blur);
      node.owner!.performAction(node.id, ui.SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(repo.value.blur, isTrue);
      await tester.tap(blur);
      await tester.pumpAndSettle();
      expect(repo.value.blur, isFalse);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('appearance-液态玻璃'))),
        matchesSemantics(
          label: '液态玻璃\n需要开启模糊与悬浮底栏',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
        ),
      );
      expect(
        tester
            .widget<MiuixSwitchPreference>(
              find.byKey(const ValueKey('appearance-液态玻璃')),
            )
            .enabled,
        isFalse,
      );
      await tester.drag(
        find.byKey(const ValueKey('edge-back-gesture')),
        const Offset(140, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-route-应用设置')), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('edge-back-gesture')),
        const Offset(140, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('dock-blur')))
            .enabled,
        isFalse,
      );
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(swipeBack: false, swipePages: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('edge-back-gesture')), findsNothing);
      await tester.tap(find.text('外观设置'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('edge-back-gesture')), findsNothing);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey('more-page')),
        const Offset(260, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-1')))
            .properties
            .selected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    },
  );

  testWidgets(
    'appearance toggles the background, restores the theme, updates preview dock, and fits 320dp 2.0x text',
    (tester) async {
      for (final (size, textScale, dark) in [
        (const Size(390, 844), 1.0, false),
        (const Size(320, 720), 2.0, true),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final repo = MemoryAppearanceRepository();
        repo.value = AppearanceSettings(
          mode: dark ? ThemeMode.dark : ThemeMode.light,
          backdropTheme: dark ? BackdropTheme.lagoon : BackdropTheme.diffusion,
          lightBackdropTheme: dark ? BackdropTheme.lagoon : null,
          darkBackdropTheme: dark ? null : BackdropTheme.inkOrbit,
        );
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            appearanceRepositoryProvider.overrideWithValue(repo),
            repositoryProvider.overrideWithValue(
              MemoryRepository(const ScheduleData()),
            ),
            appInfoProvider.overrideWith(
              (ref) async => const AppPlatformInfo(sdk: 36, systemAccent: null),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(appearanceProvider.future);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CampusApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
          '小杏er',
        );

        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('more-settings-button')));
        await tester.pumpAndSettle();
        final entry = find.text('外观设置');
        if (entry.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            entry,
            180,
            scrollable: find
                .descendant(
                  of: find.byKey(const ValueKey('settings-route-应用设置')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ThemePhonePreview),
            matching: find.text('小杏er'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ThemePhonePreview),
            matching: find.text('校园课表'),
          ),
          findsNothing,
        );
        List<AppIconData> previewDockIcons() => tester
            .widgetList<AppIcon>(
              find.descendant(
                of: find.byType(ThemePhonePreview),
                matching: find.byType(AppIcon),
              ),
            )
            .map((icon) => icon.icon)
            .toList();
        expect(previewDockIcons(), [
          AppIcons.sun,
          AppIcons.calendarWeek,
          AppIcons.grid,
        ]);
        await container
            .read(appearanceProvider.notifier)
            .change(
              (v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.library),
            );
        await tester.pumpAndSettle();
        expect(previewDockIcons(), [
          AppIcons.sun,
          AppIcons.calendarWeek,
          AppIcons.book,
          AppIcons.grid,
        ]);
        for (final (feature, expectedIcon) in [
          (PinnedDockFeature.exam, AppIcons.calendar),
          (PinnedDockFeature.grade, AppIcons.grade),
          (PinnedDockFeature.fitness, AppIcons.fitness),
        ]) {
          await container
              .read(appearanceProvider.notifier)
              .change((v) => v.copyWith(pinnedDockFeature: feature));
          await tester.pumpAndSettle();
          expect(previewDockIcons(), [
            AppIcons.sun,
            AppIcons.calendarWeek,
            expectedIcon,
            AppIcons.grid,
          ]);
        }

        final themeRow = find.byKey(
          const ValueKey('appearance-backdrop-theme'),
        );
        final scrollable = find
            .descendant(
              of: find.byKey(const ValueKey('settings-route-外观设置')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(themeRow, 180, scrollable: scrollable);
        await Scrollable.ensureVisible(tester.element(themeRow), alignment: .5);
        await tester.pumpAndSettle();

        expect(tester.widget<AppArrowPreference>(themeRow).enabled, isTrue);
        expect(
          find.descendant(of: themeRow, matching: find.text('柔和弥散')),
          findsOneWidget,
        );

        await tester.tap(themeRow);
        await tester.pumpAndSettle();
        for (final theme in BackdropTheme.values) {
          expect(
            find.text(theme.label),
            theme.supportsBrightness(dark) ? findsWidgets : findsNothing,
          );
        }
        if (dark) {
          expect(repo.value.backdropTheme, BackdropTheme.lagoon);
        }
        final other = repo.value.backdropForBrightness(!dark);
        final selected = dark
            ? BackdropTheme.emeraldNight
            : BackdropTheme.blueSky;
        await tester.ensureVisible(find.text(selected.label).last);
        await tester.tap(find.text(selected.label).last);
        await tester.pumpAndSettle();

        expect(repo.value.backdropForBrightness(dark), selected);
        expect(repo.value.backdropForBrightness(!dark), other);
        expect(
          find.descendant(of: themeRow, matching: find.text(selected.label)),
          findsOneWidget,
        );

        expect(find.text('色彩对比度'), findsNothing);
        expect(find.text('左上角极光'), findsNothing);
        expect(find.text('高对比度时关闭'), findsNothing);
        final background = find.byKey(const ValueKey('appearance-背景'));
        final texture = find.byKey(const ValueKey('appearance-宣纸微纹理'));
        expect(
          tester.widget<MiuixSwitchPreference>(background).summary,
          isNull,
        );
        await Scrollable.ensureVisible(
          tester.element(background),
          alignment: .5,
        );
        await tester.pumpAndSettle();
        await tester.tap(background);
        await tester.pumpAndSettle();

        expect(repo.value.aurora, isFalse);
        expect(repo.value.paperTexture, isTrue);
        expect(find.byKey(const ValueKey('paper-grain')), findsNothing);
        expect(find.byKey(const ValueKey('aurora-3')), findsNothing);
        expect(tester.widget<MiuixSwitchPreference>(texture).enabled, isFalse);
        expect(tester.widget<AppArrowPreference>(themeRow).enabled, isFalse);
        expect(
          find.descendant(of: themeRow, matching: find.text('背景已关闭')),
          findsOneWidget,
        );

        await tester.tap(background);
        await tester.pumpAndSettle();
        expect(repo.value.aurora, isTrue);
        expect(repo.value.backdropForBrightness(dark), selected);
        expect(repo.value.backdropForBrightness(!dark), other);
        expect(tester.widget<MiuixSwitchPreference>(texture).enabled, isTrue);
        expect(tester.widget<MiuixSwitchPreference>(texture).value, isTrue);
        expect(find.byKey(const ValueKey('aurora-3')), findsWidgets);
        expect(tester.widget<AppArrowPreference>(themeRow).enabled, isTrue);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
}
