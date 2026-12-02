import 'dart:io';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
