import 'dart:io';
import 'dart:math' as math;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/shell/dock_pin_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_appearance.dart';

void main() {
  test(
    'pin survives reopening the preference file and can be removed',
    () async {
      final folder = await Directory.systemTemp.createTemp('synthetic-dock-');
      addTearDown(() => folder.delete(recursive: true));
      final repository = FileAppearanceRepository(directory: folder);
      const pinned = AppearanceSettings(
        mode: ThemeMode.dark,
        pinnedDockFeature: PinnedDockFeature.library,
      );

      await repository.save(pinned);
      final reopened = FileAppearanceRepository(directory: folder);
      final loaded = await reopened.load();
      expect(loaded.pinnedDockFeature, PinnedDockFeature.library);
      expect(
        loaded.copyWith(blur: false).pinnedDockFeature,
        PinnedDockFeature.library,
      );

      await reopened.save(
        loaded.copyWith(pinnedDockFeature: PinnedDockFeature.none),
      );
      final cleared = await repository.load();
      expect(cleared.pinnedDockFeature, PinnedDockFeature.none);
      expect(cleared.mode, ThemeMode.dark);
      expect(cleared.toJson(), isNot(contains('pinnedDockFeature')));
    },
  );

  test('missing and unsupported pins fall back without losing appearance', () {
    final preferences = const AppearanceSettings(
      mode: ThemeMode.dark,
      swipePages: true,
    ).toJson();

    for (final value in [null, 'unavailable', 'settings', 1]) {
      final loaded = AppearanceSettings.fromJson({
        ...preferences,
        'pinnedDockFeature': ?value,
      });
      expect(loaded.pinnedDockFeature, PinnedDockFeature.none);
      expect(loaded.mode, ThemeMode.dark);
      expect(loaded.swipePages, isTrue);
    }
  });

  test('each supported query shortcut round-trips as a stable feature key', () {
    for (final feature in [
      PinnedDockFeature.exam,
      PinnedDockFeature.grade,
      PinnedDockFeature.fitness,
    ]) {
      final json = AppearanceSettings(pinnedDockFeature: feature).toJson();
      expect(json['pinnedDockFeature'], feature.name);
      expect(AppearanceSettings.fromJson(json).pinnedDockFeature, feature);
    }
  });

  testWidgets(
    'dock pin rotates, pulses and settles with a zero ticker at rest',
    (tester) async {
      final repository = MemoryAppearanceRepository();
      await tester.pumpWidget(_pinHarness(repository));
      await tester.pumpAndSettle();
      expect(
        _pinAngle(tester, 'library'),
        closeTo(DockPinButton.unpinnedAngle, 1e-4),
      );
      expect(_pinScale(tester, 'library'), closeTo(1, 1e-4));
      expect(tester.binding.transientCallbackCount, 0);

      final pin = find.byKey(const ValueKey('dock-pin-library'));
      expect(tester.getSize(pin).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(pin).height, greaterThanOrEqualTo(48));
      await tester.tap(pin);
      await tester.pump();
      expect(_pinScale(tester, 'library'), closeTo(0.88, 1e-3));

      await tester.pump(const Duration(milliseconds: 60));
      final midAngle = _pinAngle(tester, 'library');
      expect(midAngle, lessThan(DockPinButton.unpinnedAngle));
      expect(midAngle, greaterThan(DockPinButton.pinnedAngle));
      final midScale = _pinScale(tester, 'library');
      expect(midScale, greaterThan(0.88));
      expect(midScale, lessThanOrEqualTo(1.0));

      await tester.pumpAndSettle();
      expect(repository.value.pinnedDockFeature, PinnedDockFeature.library);
      expect(tester.widget<IconButton>(pin).isSelected, isTrue);
      expect(tester.widget<IconButton>(pin).tooltip, '从底栏移除');
      expect(_pinAngle(tester, 'library'), closeTo(0, 1e-4));
      expect(_pinScale(tester, 'library'), closeTo(1, 1e-4));
      expect(tester.binding.transientCallbackCount, 0);

      // Toggling back mirrors the rotation direction and returns to rest.
      await tester.tap(pin);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final backAngle = _pinAngle(tester, 'library');
      expect(backAngle, greaterThan(DockPinButton.pinnedAngle));
      expect(backAngle, lessThan(DockPinButton.unpinnedAngle));
      await tester.pumpAndSettle();
      expect(repository.value.pinnedDockFeature, PinnedDockFeature.none);
      expect(
        _pinAngle(tester, 'library'),
        closeTo(DockPinButton.unpinnedAngle, 1e-4),
      );
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('dock pin jumps with reduced motion and leaves no ticker', (
    tester,
  ) async {
    final repository = MemoryAppearanceRepository();
    await tester.pumpWidget(_pinHarness(repository, reduced: true));
    await tester.pumpAndSettle();
    expect(
      _pinAngle(tester, 'library'),
      closeTo(DockPinButton.unpinnedAngle, 1e-4),
    );
    expect(tester.binding.transientCallbackCount, 0);

    final pin = find.byKey(const ValueKey('dock-pin-library'));
    await tester.tap(pin);
    await tester.pump();
    await tester.pump();
    expect(_pinAngle(tester, 'library'), closeTo(0, 1e-4));
    expect(_pinScale(tester, 'library'), 1);
    expect(tester.widget<IconButton>(pin).isSelected, isTrue);
    await tester.pumpAndSettle();
    expect(repository.value.pinnedDockFeature, PinnedDockFeature.library);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dock pin toggle emits one selection haptic per tap', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final repository = MemoryAppearanceRepository();
    await tester.pumpWidget(_pinHarness(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('dock-pin-library')));
    await tester.pumpAndSettle();
    expect(
      calls
          .where(
            (call) =>
                call.method == 'HapticFeedback.vibrate' &&
                call.arguments == 'HapticFeedbackType.selectionClick',
          )
          .length,
      1,
    );
    await tester.pumpWidget(const SizedBox());
  });
}

Widget _pinHarness(
  MemoryAppearanceRepository repository, {
  bool reduced = false,
}) => ProviderScope(
  overrides: [appearanceRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    theme: appTheme(Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: MiuixThemeBridge(child: child!),
    ),
    home: const Scaffold(
      body: Center(child: DockPinButton(PinnedDockFeature.library)),
    ),
  ),
);

double _pinAngle(WidgetTester tester, String feature) {
  final transform = tester.widget<Transform>(
    find.byKey(ValueKey('dock-pin-rotation-$feature')),
  );
  final matrix = transform.transform;
  return math.atan2(matrix.storage[1], matrix.storage[0]);
}

double _pinScale(WidgetTester tester, String feature) => tester
    .widget<Transform>(find.byKey(ValueKey('dock-pin-pulse-$feature')))
    .transform
    .storage[0];
