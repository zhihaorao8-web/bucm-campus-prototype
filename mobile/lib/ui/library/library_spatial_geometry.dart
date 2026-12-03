import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/library_floor_layout.dart';

const libraryCourtyardRect = Rect.fromLTRB(0.27, 0.185, 0.56, 0.815);
const libraryNorthNonSeatStrip = Rect.fromLTRB(0.27, 0.04, 0.56, 0.175);
const libraryCompassRect = Rect.fromLTRB(0.915, 0.04, 0.99, 0.21);
const libraryWestARect = Rect.fromLTRB(0.02, 0.185, 0.135, 0.865);
const libraryWestBRect = Rect.fromLTRB(0.145, 0.185, 0.26, 0.865);
const libraryNorthZoneRect = Rect.fromLTRB(0.69, 0.04, 0.905, 0.21);
const librarySouthZoneRect = Rect.fromLTRB(0.69, 0.785, 0.905, 0.955);
const libraryWestCEastArmRect = Rect.fromLTRB(0.57, 0.185, 0.675, 0.955);
const libraryWestCSouthArmRect = Rect.fromLTRB(0.27, 0.825, 0.57, 0.955);

const libraryFloor2WestWingContour = Rect.fromLTRB(0.02, 0.185, 0.26, 0.865);

const List<Offset> _westCPolygonNormalized = <Offset>[
  Offset(0.57, 0.185),
  Offset(0.675, 0.185),
  Offset(0.675, 0.955),
  Offset(0.27, 0.955),
  Offset(0.27, 0.825),
  Offset(0.57, 0.825),
];

/// Returns the bounding schematic rect for [slot] on a floor of [kind].
/// Note: 2F north wing intentionally shares [libraryNorthZoneRect] with 3F-5F.
Rect? libraryZoneRect(
  LibraryZoneSlot slot, {
  LibraryFloorKind kind = LibraryFloorKind.standard3to5,
}) {
  if (kind == LibraryFloorKind.generic) return null;
  if (kind == LibraryFloorKind.floor2) {
    return slot == LibraryZoneSlot.north ? libraryNorthZoneRect : null;
  }
  return switch (slot) {
    LibraryZoneSlot.westA => libraryWestARect,
    LibraryZoneSlot.westB => libraryWestBRect,
    LibraryZoneSlot.westC => const Rect.fromLTRB(0.27, 0.185, 0.675, 0.955),
    LibraryZoneSlot.north => libraryNorthZoneRect,
    LibraryZoneSlot.south => librarySouthZoneRect,
  };
}

/// Normalized alignment focal anchor used for camera zoom-in/pull-out across Level 2 <-> 3.
Alignment libraryZoneAnchor(
  LibraryZoneSlot? slot, {
  bool westCSouthArm = false,
}) => switch (slot) {
  LibraryZoneSlot.westA => const Alignment(-0.84, 0.04),
  LibraryZoneSlot.westB => const Alignment(-0.58, 0.04),
  LibraryZoneSlot.westC =>
    westCSouthArm ? const Alignment(-0.08, 0.77) : const Alignment(0.24, 0.08),
  LibraryZoneSlot.north => const Alignment(0.60, -0.75),
  LibraryZoneSlot.south => const Alignment(0.60, 0.73),
  null => Alignment.center,
};

Rect scaleLibraryRect(Rect norm, Size size) => Rect.fromLTRB(
  norm.left * size.width,
  norm.top * size.height,
  norm.right * size.width,
  norm.bottom * size.height,
);

Path _roundedPolygonPath(List<Offset> points, double radius) {
  final path = Path();
  final count = points.length;
  for (var i = 0; i < count; i++) {
    final prev = points[(i - 1 + count) % count];
    final curr = points[i];
    final next = points[(i + 1) % count];
    final v1 = prev - curr;
    final v2 = next - curr;
    final d1 = v1.distance;
    final d2 = v2.distance;
    final r = math.min(radius, math.min(d1, d2) * 0.44);
    final start = d1 <= 0 ? curr : curr + v1 * (r / d1);
    final end = d2 <= 0 ? curr : curr + v2 * (r / d2);
    if (i == 0) {
      path.moveTo(start.dx, start.dy);
    } else {
      path.lineTo(start.dx, start.dy);
    }
    path.quadraticBezierTo(curr.dx, curr.dy, end.dx, end.dy);
  }
  path.close();
  return path;
}

Path libraryWestCPath(Size size, double cornerRadius) => _roundedPolygonPath([
  for (final pt in _westCPolygonNormalized)
    Offset(pt.dx * size.width, pt.dy * size.height),
], cornerRadius);

void drawLibraryDashedRRect(Canvas canvas, RRect rrect, Paint paint) {
  final metricPath = Path()..addRRect(rrect);
  const dash = 4.0;
  const gap = 3.5;
  for (final metric in metricPath.computeMetrics()) {
    var dist = 0.0;
    while (dist < metric.length) {
      final len = math.min(dash, metric.length - dist);
      canvas.drawPath(metric.extractPath(dist, dist + len), paint);
      dist += dash + gap;
    }
  }
}
