import 'package:flutter/material.dart';

import '../../design/app_palette.dart';
import '../../domain/library_seats.dart';
import '../common/visual_policy.dart';

@immutable
class LibrarySeatTone {
  const LibrarySeatTone({
    required this.foreground,
    required this.background,
    required this.border,
    required this.dot,
  });

  final Color foreground;
  final Color background;
  final Color border;
  final Color dot;
}

abstract final class LibrarySeatPalette {
  static String statusLabel(LibrarySeatStatus status) => switch (status) {
    LibrarySeatStatus.available => '空闲',
    LibrarySeatStatus.partial => '半空闲',
    LibrarySeatStatus.occupied => '使用中',
    LibrarySeatStatus.closed => '不开放',
    LibrarySeatStatus.viewOnly => '仅查看',
  };

  static LibrarySeatTone toneOf(
    BuildContext context,
    LibrarySeatStatus status, {
    bool selected = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = AppVisualPolicy.highContrastOf(context);

    if (selected) {
      return LibrarySeatTone(
        foreground: colors.onPrimary,
        background: colors.primary,
        border: highContrast ? colors.onPrimary : colors.primary,
        dot: colors.onPrimary,
      );
    }

    if (highContrast) {
      final dot = switch (status) {
        LibrarySeatStatus.available =>
          dark ? AppPalette.librarySeatAvailableDark : AppPalette.success,
        LibrarySeatStatus.partial =>
          dark
              ? AppPalette.librarySeatPartialDark
              : AppPalette.librarySeatPartialLight,
        LibrarySeatStatus.occupied => colors.error,
        LibrarySeatStatus.closed ||
        LibrarySeatStatus.viewOnly => colors.onSurfaceVariant,
      };
      return LibrarySeatTone(
        foreground: colors.onSurface,
        background: colors.surface,
        border: colors.outline,
        dot: dot,
      );
    }

    return switch (status) {
      LibrarySeatStatus.available => LibrarySeatTone(
        foreground: dark
            ? AppPalette.librarySeatAvailableDark
            : AppPalette.success,
        background: dark
            ? AppPalette.librarySeatAvailableSurfaceDark
            : AppPalette.librarySeatAvailableSurfaceLight,
        border:
            (dark ? AppPalette.librarySeatAvailableDark : AppPalette.success)
                .withValues(alpha: dark ? .35 : .28),
        dot: dark ? AppPalette.librarySeatAvailableDark : AppPalette.success,
      ),
      LibrarySeatStatus.partial => LibrarySeatTone(
        foreground: dark
            ? AppPalette.librarySeatPartialDark
            : AppPalette.librarySeatPartialLight,
        background: dark
            ? AppPalette.librarySeatPartialSurfaceDark
            : AppPalette.librarySeatPartialSurfaceLight,
        border:
            (dark
                    ? AppPalette.librarySeatPartialDark
                    : AppPalette.librarySeatPartialLight)
                .withValues(alpha: dark ? .38 : .32),
        dot: dark
            ? AppPalette.librarySeatPartialDark
            : AppPalette.librarySeatPartialLight,
      ),
      LibrarySeatStatus.occupied => LibrarySeatTone(
        foreground: colors.onSurfaceVariant,
        background: dark
            ? AppPalette.librarySeatOccupiedSurfaceDark
            : colors.surfaceContainerHighest.withValues(alpha: .65),
        border: dark
            ? Colors.white.withValues(alpha: .12)
            : colors.outlineVariant,
        dot: colors.error,
      ),
      LibrarySeatStatus.closed || LibrarySeatStatus.viewOnly => LibrarySeatTone(
        foreground: colors.onSurfaceVariant,
        background: dark
            ? AppPalette.librarySeatInactiveSurfaceDark
            : colors.surfaceContainerLow.withValues(alpha: .70),
        border: dark
            ? Colors.white.withValues(alpha: .08)
            : colors.outlineVariant.withValues(alpha: .75),
        dot: colors.outline,
      ),
    };
  }
}
