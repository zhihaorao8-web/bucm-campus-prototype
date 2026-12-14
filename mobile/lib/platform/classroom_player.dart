import '../config/runtime_config.dart';
import '../config/playback_policy.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const classroomPlaybackChannel = MethodChannel(AppChannels.playback);

String classroomViewName(String kind) => switch (kind) {
  'ppt' => 'PPT',
  'teacher' => '教师',
  'student' => '学生',
  _ => '课堂画面',
};

/// Only display/control metadata crosses the channel. No URLs or credentials.
class ClassroomPlayerState {
  // A native group can exist even when the rest of its snapshot is invalid.
  static String sessionOf(Map<Object?, Object?> value) {
    final id = value['session'];
    if (id is! String || id.isEmpty || id.length > 100) {
      throw const FormatException('无效播放状态');
    }
    return id;
  }

  ClassroomPlayerState(Map<Object?, Object?> value)
    : session = sessionOf(value),
      main = value['main'] as String,
      small = value['small'] as String?,
      available = List<String>.from(value['available'] as List),
      textures = (value['textures'] as List)
          .map((v) => Map<String, Object?>.from(v as Map))
          .toList(),
      playing = value['playing'] == true,
      wanted = value['wanted'] == true,
      buffering = value['buffering'] == true,
      liveRevision = value['liveUpdates'] == true
          ? value['liveRevision'] as int?
          : null,
      _recording = value['live'] == true
          ? null
          : (
              position: (value['position'] as num).toInt(),
              duration: (value['duration'] as num).toInt(),
            ),
      ended = value['ended'] == true,
      recovering = value['recovering'] == true,
      speed = (value['speed'] as num).toDouble(),
      watermark = value['watermark'] as String,
      error = value['error'] as String? {
    const kinds = {'ppt', 'teacher', 'student'};
    if ((value['liveUpdates'] == true && (!live || (liveRevision ?? 0) < 1)) ||
        available.isEmpty ||
        available.length > 3 ||
        available.toSet().length != available.length ||
        !kinds.containsAll(available) ||
        !available.contains(main) ||
        (small != null && (!available.contains(small) || main == small)) ||
        watermark.length > 500 ||
        position < 0 ||
        duration < 0 ||
        !speed.isFinite ||
        speed < .5 ||
        speed > 3 ||
        textures.length > 2) {
      throw const FormatException('无效播放状态');
    }
    for (final item in textures) {
      final id = item['texture'];
      final ratio = item['ratio'];
      if (!available.contains(item['kind']) ||
          id is! int ||
          id < 0 ||
          ratio is! num ||
          !ratio.isFinite ||
          ratio <= 0 ||
          ratio > 10) {
        throw const FormatException('无效视频画面');
      }
    }
  }
  final String session, main, watermark;
  final String? small, error;
  final List<String> available;
  final List<Map<String, Object?>> textures;
  final bool playing, wanted, buffering, ended, recovering;
  // Only native live groups advertising watchLive have a revision.
  final int? liveRevision;

  // Media3 positions are relative to a moving live window and can be negative.
  // Only recordings expose a seekable timeline. Native live sync uses its own clock.
  final ({int position, int duration})? _recording;
  bool get live => _recording == null;
  int get position => _recording?.position ?? 0;
  int get duration => _recording?.duration ?? 0;

  final double speed;
  Map<String, Object?>? texture(String kind) {
    for (final item in textures) {
      if (item['kind'] == kind) return item;
    }
    return null;
  }
}

class ClassroomPlayerController extends ChangeNotifier {
  ClassroomPlayerController(
    this.state, {
    this.channel = classroomPlaybackChannel,
  });
  final MethodChannel channel;
  ClassroomPlayerState state;
  String? failure;
  Timer? _timer;
  bool _disposed = false, _reading = false, _sessionDisposed = false;
  bool _watching = false;
  int _generation = 0;
  int _commands = 0;

  void start() {
    if (_disposed || _sessionDisposed) return;
    if (state.liveRevision != null) {
      if (!_watching) unawaited(_watchLive());
      return;
    }
    _timer ??= Timer.periodic(PlaybackPolicy.statePoll, (_) => refresh());
  }

  bool get _watchStopped =>
      _disposed || _sessionDisposed || state.ended || state.error != null;

  // The wait is independent of the command generation. Pause, layout and
  // liveEdge may complete while the same native wait remains outstanding.
  Future<void> _watchLive() async {
    _watching = true;
    try {
      while (!_watchStopped) {
        final before = state.liveRevision!;
        final data = await channel.invokeMapMethod<Object?, Object?>(
          'watchLive',
          {'session': state.session},
        );
        if (_watchStopped) return;
        final next = _decode(data);
        if (next.liveRevision! <= before) throw const FormatException();
        if (_accept(next)) notifyListeners();
      }
    } catch (error) {
      if (_watchStopped) return;
      // Android onPause can precede Flutter's lifecycle notification.
      if (error is PlatformException && error.code == 'BACKGROUND') {
        stopLiveForBackground();
        return;
      }
      failure = '直播连接已中断，请返回课堂重试。';
      _disposeSession();
      notifyListeners();
    } finally {
      _watching = false;
    }
  }

  ClassroomPlayerState _decode(Map<Object?, Object?>? data) {
    final next = ClassroomPlayerState(data!);
    if (next.session != state.session ||
        next.live != state.live ||
        (next.liveRevision == null) != (state.liveRevision == null)) {
      throw const FormatException();
    }
    return next;
  }

  bool _accept(ClassroomPlayerState next) {
    final current = state.liveRevision;
    if (current != null) {
      if (next.liveRevision! < current) return false;
      if (next.liveRevision == current && failure == null) return false;
    }
    state = next;
    failure = null;
    return true;
  }

  Future<void> refresh() async {
    if (_disposed || _reading || _commands > 0) return;
    _reading = true;
    try {
      await command('state');
    } finally {
      _reading = false;
    }
  }

  Future<void> command(
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    if (_disposed || _sessionDisposed) return;
    final ticket = ++_generation;
    final issuedAt = state.liveRevision;
    if (action != 'state') _commands++;
    try {
      final data = await channel.invokeMapMethod<Object?, Object?>(action, {
        'session': state.session,
        ...args,
      });
      if (_disposed || _sessionDisposed || ticket != _generation) return;
      if (!_accept(_decode(data))) return;
    } catch (_) {
      if (_disposed ||
          _sessionDisposed ||
          ticket != _generation ||
          issuedAt != state.liveRevision) {
        return;
      }
      failure = state.live ? '直播连接已中断，请返回课堂重试。' : '播放连接已中断，请返回录播列表重试。';
    } finally {
      if (action != 'state') _commands--;
    }
    if (!_disposed) notifyListeners();
  }

  /// Android releases live playback in the background. Stop observing and keep
  /// late responses from replacing the message shown on return.
  void stopLiveForBackground() {
    if (!state.live || _disposed || _sessionDisposed) return;
    _timer?.cancel();
    _generation++;
    failure = '已退到后台，直播已停止，请返回课堂重新进入。';
    _disposeSession();
    notifyListeners();
  }

  void _disposeSession() {
    if (_sessionDisposed) return;
    _sessionDisposed = true;
    unawaited(
      channel
          .invokeMethod<void>('dispose', {'session': state.session})
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    _disposeSession();
    super.dispose();
  }
}
