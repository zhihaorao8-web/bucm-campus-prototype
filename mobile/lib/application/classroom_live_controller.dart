import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../domain/classroom.dart' show classroomName;
import '../domain/classroom_live.dart';
import '../domain/schedule.dart';
import '../platform/classroom_live_reader.dart';
import '../platform/classroom_player.dart';
import '../platform/session_epoch_guard.dart';

export '../domain/classroom_live.dart' show ClassroomLivePhase;

/// Owns the selection and pending reads for a single course detail.
///
/// Query or retry with [refresh] and use [watch] to recheck permission and
/// prepare the selected live slot. The caller may supply a visible, manual
/// `signIn` callback with saved-credential auto-submit disabled. Offer
/// `SchoolEndpoints.classroomCourses` as the official course center fallback.
/// Call [cancel] on close or [dispose] when the controller is no longer needed.
/// The caller owns and must release the native session in any
/// [ClassroomPlayerState] returned by [watch].
class ClassroomLiveController extends ChangeNotifier
    with WidgetsBindingObserver {
  ClassroomLiveController({
    required this.course,
    this.date,
    ClassroomLiveReader? reader,
    DateTime Function()? now,
    this.channel = classroomPlaybackChannel,
  }) : _reader = reader ?? ClassroomLiveReader(),
       _now = now ?? schoolNow {
    WidgetsBinding.instance.addObserver(this);
    _unlistenSession = schoolSessionEpoch.listen(cancel);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  final Course course;
  final DateTime? date;
  final MethodChannel channel;
  final ClassroomLiveReader _reader;
  final DateTime Function() _now;
  late final VoidCallback _unlistenSession;

  ClassroomLiveSlot? _slot;

  /// The current matched slot, while ready or preparing to watch.
  ClassroomLiveSlot? get currentSlot => _slot;

  int _generation = 0;
  bool _disposed = false, _foreground = true;

  ClassroomLivePhase _phase = ClassroomLivePhase.idle;
  ClassroomLivePhase get phase => _phase;

  void _setPhase(ClassroomLivePhase next) {
    if (_phase == next) return;
    _phase = next;
    notifyListeners();
  }

  bool _current(int ticket) =>
      !_disposed && _foreground && ticket == _generation;

  DateTime? _serviceDate() {
    final now = _now();
    final requested = date ?? now;
    if (course.dataSource == 'synthetic' ||
        calendarDays(requested, now) != 0 ||
        !course.occursOn(requested)) {
      return null;
    }
    return dateOnly(requested);
  }

  Future<Map<String, dynamic>> _query(
    int ticket,
    Future<Map<String, dynamic>> Function() call,
    Future<bool> Function()? signIn,
  ) async {
    var result = await call();
    if (_current(ticket) &&
        result['state'] == 'authentication' &&
        signIn != null &&
        await signIn() &&
        _current(ticket)) {
      result = await call();
    }
    return result;
  }

  Future<void> refresh({Future<bool> Function()? signIn}) async {
    if (_disposed || !_foreground) return;
    final ticket = ++_generation;
    _reader.cancel();
    _slot = null;
    final today = _serviceDate();
    if (today == null) {
      _setPhase(ClassroomLivePhase.noMatch);
      return;
    }
    _setPhase(ClassroomLivePhase.loading);
    try {
      final data = await _query(
        ticket,
        () => _reader.list(isoDate(today)),
        signIn,
      );
      if (!_current(ticket)) return;
      if (data['state'] != 'slots') {
        _setPhase(_failure(data['state']));
        return;
      }
      final invalidNames = data['invalidNames'] as List? ?? const [];
      if (invalidNames.any(
        (name) => classroomName(name as String) == classroomName(course.name),
      )) {
        _reader.cancel();
        _setPhase(ClassroomLivePhase.scheduleFailure);
        return;
      }
      final rows = (data['slots'] as List)
          .map(
            (row) => ClassroomLiveSlot.fromJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList(growable: false);
      final (next, slot) = matchClassroomLive(course, today, _now(), rows);
      if (slot == null) _reader.cancel();
      _slot = slot;
      _setPhase(next);
    } catch (_) {
      if (_current(ticket)) {
        _reader.cancel();
        _setPhase(ClassroomLivePhase.scheduleFailure);
      }
    }
  }

  Future<ClassroomPlayerState?> watch({Future<bool> Function()? signIn}) async {
    final slot = _slot;
    if (_disposed ||
        !_foreground ||
        slot == null ||
        phase != ClassroomLivePhase.ready) {
      return null;
    }
    final ticket = ++_generation;
    final today = _serviceDate();
    if (today == null) {
      _reader.cancel();
      _slot = null;
      _setPhase(ClassroomLivePhase.noMatch);
      return null;
    }
    _setPhase(ClassroomLivePhase.preparing);
    try {
      bool stillCurrent() =>
          matchClassroomLive(course, today, _now(), [slot]).$1 ==
          ClassroomLivePhase.ready;
      final data = await _query(ticket, () async {
        if (!stillCurrent()) {
          _reader.cancel();
          return {'state': 'changed'};
        }
        return _reader.prepare(isoDate(today), slot);
      }, signIn);
      if (!_current(ticket)) return null;
      if (data['state'] != 'ready') {
        _slot = null;
        _setPhase(_failure(data['state']));
        return null;
      }
      // The original period may end while the school client is responding.
      if (!stillCurrent()) {
        _slot = null;
        _setPhase(ClassroomLivePhase.changed);
        return null;
      }
      final playback = await channel.invokeMapMethod<Object?, Object?>(
        'prepareLive',
        {'sources': data['sources'], 'watermark': data['watermark']},
      );
      // A successful prepare owns a native session even if the route has
      // already disappeared. Release it before discarding the response.
      final session = playback?['session'];
      var handedOff = false;
      try {
        if (_current(ticket)) {
          final player = ClassroomPlayerState(playback!);
          if (!player.live) throw const FormatException();
          _setPhase(ClassroomLivePhase.ready);
          if (_current(ticket)) {
            handedOff = true;
            return player;
          }
        }
      } finally {
        if (!handedOff && session is String) {
          await channel.invokeMethod<void>('dispose', {'session': session});
        }
      }
      return null;
    } catch (_) {
      if (_current(ticket)) {
        _slot = null;
        _setPhase(ClassroomLivePhase.mediaFailure);
      }
      return null;
    }
  }

  static ClassroomLivePhase _failure(Object? state) => switch (state) {
    'authentication' => ClassroomLivePhase.authentication,
    'forbidden' => ClassroomLivePhase.forbidden,
    'ended' => ClassroomLivePhase.ended,
    'center' ||
    'unsupported' ||
    'untrusted' => ClassroomLivePhase.centerFailure,
    'permission' => ClassroomLivePhase.permissionFailure,
    'schedule' => ClassroomLivePhase.scheduleFailure,
    'changed' => ClassroomLivePhase.changed,
    'media' || 'missing' => ClassroomLivePhase.mediaFailure,
    'watermark' => ClassroomLivePhase.watermarkFailure,
    _ => ClassroomLivePhase.unavailable,
  };

  void requireLogin() {
    if (_disposed || !_foreground) return;
    _generation++;
    _reader.cancel();
    _slot = null;
    _setPhase(ClassroomLivePhase.authentication);
  }

  void cancel() {
    _generation++;
    _reader.cancel();
    _slot = null;
    if (!_disposed) _setPhase(ClassroomLivePhase.idle);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _unlistenSession();
    cancel();
    super.dispose();
  }
}
