import 'library_seats.dart';

/// Current depth inside the 3-level library seat selection flow.
enum LibrarySelectionLevel { floors, floorMap, areaSeats }

/// Architectural template classification for a floor schematic.
enum LibraryFloorKind { floor2, standard3to5, generic }

/// Named spatial wing slots on the 2F / 3F-5F architectural schematics.
enum LibraryZoneSlot { westA, westB, westC, north, south }

/// Groups areas sharing the same floor label while preserving server ordering.
class LibraryFloorGroup {
  const LibraryFloorGroup({
    required this.floor,
    required this.areas,
    required this.kind,
  });

  final String floor;
  final List<LibraryArea> areas;
  final LibraryFloorKind kind;
}

String _normalizeLabel(String raw) => raw
    .trim()
    .toUpperCase()
    .replaceAll('Ａ', 'A')
    .replaceAll('Ｂ', 'B')
    .replaceAll('Ｃ', 'C')
    .replaceAll(RegExp(r'\s+'), '');

/// Matches a server area name onto one of the 5 architectural schematic slots.
LibraryZoneSlot? matchLibraryZoneSlot(LibraryArea area) {
  final normalized = _normalizeLabel(area.name);
  if (normalized.isEmpty) return null;
  if (normalized.contains('西A')) return LibraryZoneSlot.westA;
  if (normalized.contains('西B')) return LibraryZoneSlot.westB;
  if (normalized.contains('西C')) return LibraryZoneSlot.westC;
  if (normalized.contains('北区') || normalized.endsWith('北')) {
    return LibraryZoneSlot.north;
  }
  if (normalized.contains('南区') || normalized.endsWith('南')) {
    return LibraryZoneSlot.south;
  }
  return null;
}

/// Classifies a floor group into dedicated 2F layout, 3F-5F layout, or generic.
LibraryFloorKind classifyLibraryFloor(String floor, List<LibraryArea> areas) {
  final f = _normalizeLabel(floor);
  final combined = '$f ${_normalizeLabel(areas.map((a) => a.name).join(' '))}';
  if (f.contains('二层') ||
      f.contains('2层') ||
      f.contains('2F') ||
      f.contains('二楼')) {
    return LibraryFloorKind.floor2;
  }
  if (f.contains('三层') ||
      f.contains('四层') ||
      f.contains('五层') ||
      f.contains('3层') ||
      f.contains('4层') ||
      f.contains('5层') ||
      f.contains('3F') ||
      f.contains('4F') ||
      f.contains('5F') ||
      f.contains('三楼') ||
      f.contains('四楼') ||
      f.contains('五楼')) {
    return LibraryFloorKind.standard3to5;
  }
  if (areas.any((area) {
    final slot = matchLibraryZoneSlot(area);
    return slot == LibraryZoneSlot.westA ||
        slot == LibraryZoneSlot.westB ||
        slot == LibraryZoneSlot.westC ||
        slot == LibraryZoneSlot.south;
  })) {
    return LibraryFloorKind.standard3to5;
  }
  if (areas.isNotEmpty &&
      areas.every(
        (area) =>
            _normalizeLabel(area.name).contains('二层') ||
            _normalizeLabel(area.name).contains('2层'),
      )) {
    return LibraryFloorKind.floor2;
  }
  if (combined.contains('二层') && !combined.contains('三层')) {
    return LibraryFloorKind.floor2;
  }
  return LibraryFloorKind.generic;
}

/// Groups server seat areas by floor while preserving original ordering.
List<LibraryFloorGroup> groupLibraryFloors(List<LibraryArea> areas) {
  if (areas.isEmpty) return const [];
  final buckets = <String, List<LibraryArea>>{};
  for (final area in areas) {
    final key = area.floor.trim().isEmpty ? '座位区域' : area.floor.trim();
    buckets.putIfAbsent(key, () => <LibraryArea>[]).add(area);
  }
  return [
    for (final entry in buckets.entries)
      LibraryFloorGroup(
        floor: entry.key,
        areas: List.unmodifiable(entry.value),
        kind: classifyLibraryFloor(entry.key, entry.value),
      ),
  ];
}

/// Maps areas in [group] onto architectural schematic slots for its [kind].
({Map<LibraryZoneSlot, LibraryArea> mapped, List<LibraryArea> unmapped})
resolveFloorZones(LibraryFloorGroup group) {
  final mapped = <LibraryZoneSlot, LibraryArea>{};
  final unmapped = <LibraryArea>[];
  if (group.kind == LibraryFloorKind.generic) {
    return (mapped: mapped, unmapped: List.unmodifiable(group.areas));
  }
  final allowedSlots = group.kind == LibraryFloorKind.floor2
      ? const <LibraryZoneSlot>{LibraryZoneSlot.north}
      : const <LibraryZoneSlot>{
          LibraryZoneSlot.westA,
          LibraryZoneSlot.westB,
          LibraryZoneSlot.westC,
          LibraryZoneSlot.north,
          LibraryZoneSlot.south,
        };
  for (final area in group.areas) {
    final slot = matchLibraryZoneSlot(area);
    if (slot != null &&
        allowedSlots.contains(slot) &&
        !mapped.containsKey(slot)) {
      mapped[slot] = area;
    } else {
      unmapped.add(area);
    }
  }
  return (mapped: mapped, unmapped: List.unmodifiable(unmapped));
}

String libraryZoneShortLabel(LibraryZoneSlot slot) => switch (slot) {
  LibraryZoneSlot.westA => '西A',
  LibraryZoneSlot.westB => '西B',
  LibraryZoneSlot.westC => '西C',
  LibraryZoneSlot.north => '北区',
  LibraryZoneSlot.south => '南区',
};

String libraryZoneDirectionLabel(LibraryZoneSlot? slot) => switch (slot) {
  LibraryZoneSlot.north => '东北翼',
  LibraryZoneSlot.south => '东南翼',
  LibraryZoneSlot.westA => '西外翼',
  LibraryZoneSlot.westB => '西内翼',
  LibraryZoneSlot.westC => '中庭东南翼',
  null => '本层区域',
};
