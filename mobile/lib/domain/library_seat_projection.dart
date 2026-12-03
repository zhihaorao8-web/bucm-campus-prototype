import 'library_seats.dart';

const _focusStatusMask = 2 | 4 | 64 | 256 | 1024 | 2048;
const _endedStatusMask = 16 | 128 | 512 | 4096;

/// Returns whether [row] is an active or upcoming reservation that belongs
/// in the focus ticket section rather than recent history.
bool isFocusLibraryBooking(LibraryBooking row, DateTime now) {
  if (row.canRequestCancellation(now)) return true;
  final status = row.status;
  if (status == null) return false;
  return (status & _focusStatusMask) != 0 && (status & _endedStatusMask) == 0;
}

({List<LibraryBooking> focus, List<LibraryBooking> history})
partitionLibraryBookings(Iterable<LibraryBooking> rows, DateTime now) {
  final focus = <LibraryBooking>[];
  final history = <LibraryBooking>[];
  for (final row in rows) {
    (isFocusLibraryBooking(row, now) ? focus : history).add(row);
  }
  return (focus: List.unmodifiable(focus), history: List.unmodifiable(history));
}

typedef LibrarySeatEntry = (LibrarySeat, LibrarySeatStatus);

class LibrarySeatListProjection {
  LibrarySeatListProjection._(
    this.entries,
    this.statusMatches,
    this.searchMatches,
    this.selectedSeat,
    this.available,
    this.partial,
    this.occupied,
    this.inactive,
  );

  final List<LibrarySeatEntry> entries, statusMatches, searchMatches;
  final LibrarySeat? selectedSeat;
  LibrarySeatStatus? get selectedStatus =>
      selectedSeat == null ? null : LibrarySeatStatus.available;
  final int available, partial, occupied, inactive;
  int get total => entries.length;

  factory LibrarySeatListProjection({
    required Iterable<LibrarySeat> seats,
    required DateTime date,
    required int? startMinutes,
    required int? endMinutes,
    LibrarySeatStatus? filter,
    String query = '',
    String? selectedId,
  }) {
    final entries = <LibrarySeatEntry>[];
    final matches = <LibrarySeatEntry>[];
    final search = query.trim().toLowerCase();
    final valid =
        startMinutes != null && endMinutes != null && startMinutes < endMinutes;
    var available = 0, partial = 0, occupied = 0, inactive = 0;
    LibrarySeat? selected;
    for (final seat in seats) {
      final status = valid
          ? seat.statusOn(date, startMinutes, endMinutes)
          : seat.viewOnly
          ? LibrarySeatStatus.viewOnly
          : LibrarySeatStatus.closed;
      switch (status) {
        case LibrarySeatStatus.available:
          available++;
        case LibrarySeatStatus.partial:
          partial++;
        case LibrarySeatStatus.occupied:
          occupied++;
        case LibrarySeatStatus.viewOnly:
        case LibrarySeatStatus.closed:
          inactive++;
      }
      if (seat.id == selectedId && status == LibrarySeatStatus.available) {
        selected = seat;
      }
      final entry = (seat, status);
      entries.add(entry);
      if (filter == null || status == filter) matches.add(entry);
    }
    final statusMatches = List<LibrarySeatEntry>.unmodifiable(matches);
    return LibrarySeatListProjection._(
      List.unmodifiable(entries),
      statusMatches,
      search.isEmpty
          ? statusMatches
          : List.unmodifiable(
              matches.where((e) => e.$1.label.toLowerCase().contains(search)),
            ),
      selected,
      available,
      partial,
      occupied,
      inactive,
    );
  }
}
