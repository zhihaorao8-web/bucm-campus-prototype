import 'package:flutter/material.dart';

abstract final class AppShape {
  static BorderRadius _corners(double radius, bool topOnly) => topOnly
      ? BorderRadius.vertical(top: Radius.circular(radius))
      : BorderRadius.circular(radius);

  static OutlinedBorder rounded(
    double radius, {
    BorderSide side = BorderSide.none,
    bool continuous = true,
    bool topOnly = false,
  }) {
    final corners = _corners(radius, topOnly);
    return continuous
        ? RoundedSuperellipseBorder(borderRadius: corners, side: side)
        : RoundedRectangleBorder(borderRadius: corners, side: side);
  }

  static Widget clip({
    required double radius,
    required Widget child,
    bool continuous = true,
    bool topOnly = false,
    Clip clipBehavior = Clip.antiAlias,
  }) {
    final corners = _corners(radius, topOnly);
    return continuous
        ? ClipRSuperellipse(
            borderRadius: corners,
            clipBehavior: clipBehavior,
            child: child,
          )
        : ClipRRect(
            borderRadius: corners,
            clipBehavior: clipBehavior,
            child: child,
          );
  }
}
