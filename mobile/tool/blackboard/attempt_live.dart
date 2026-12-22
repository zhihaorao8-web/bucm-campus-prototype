import 'dart:async';
import 'dart:convert';

import 'package:campus_schedule/platform/blackboard_attempt_script.dart';
import 'package:campus_schedule/platform/blackboard_attempt_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'attempt_live_frame.dart';

void main() {
  if (!kDebugMode || defaultTargetPlatform != TargetPlatform.android) return;
  WidgetsFlutterBinding.ensureInitialized();
  final probe = _Probe();
  WidgetsBinding.instance.addObserver(probe);
  final view = AndroidView(
    viewType: 'bb63',
    onPlatformViewCreated: probe.attach,
  );
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ValueListenableBuilder<bool>(
        valueListenable: probe.enabled,
        child: view,
        builder: (_, enabled, child) => AttemptLiveFrame(
          status: probe.status,
          onInspect: enabled ? probe.inspect : null,
          onExit: probe.exit,
          child: child!,
        ),
      ),
    ),
  );
}

const _deadline = Duration(seconds: 5);

final class _Probe with WidgetsBindingObserver {
  final status = ValueNotifier('正在连接');
  final enabled = ValueNotifier(false);
  MethodChannel? _channel;
  int _generation = -1;
  String _kind = '';
  bool _done = false;
  bool _busy = false;
  BlackboardAttemptSession? _session;
  LiveSource? _source;

  bool get _foreground =>
      !_done &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> attach(int id) async {
    if (_done) return;
    final channel = _channel = MethodChannel('bb63/$id');
    channel.setMethodCallHandler((call) async {
      if (_done) return;
      if (call.method == 'cancelled') {
        _stop(call.arguments == true);
      } else if (_busy) {
        await _cancel();
      } else if (call.method == 'loading') {
        enabled.value = false;
        status.value = '正在加载';
      } else if (call.method == 'ready') {
        _generation = call.arguments['generation'] as int;
        _kind = call.arguments['kind'] as String;
        status.value = switch (_kind) {
          'AUTH' => '请在学校页面认证',
          'FIXTURE' => '离线样本',
          'RULES' => '测验说明页',
          'CATALOG' => '课程目录',
          _ => '学校页面',
        };
        enabled.value = _kind != 'AUTH';
      }
    });
    try {
      await channel.invokeMethod<void>('start').timeout(_deadline);
    } catch (_) {
      await _cancel();
    }
  }

  Future<void> inspect() async {
    if (!enabled.value || _busy || !_foreground) return;
    _busy = true;
    enabled.value = false;
    status.value = '核验中';
    final source = _source = LiveSource(_channel!, _generation, _kind);
    final session = _session = BlackboardAttemptSession(
      source: source,
      isForeground: () => _foreground,
    );
    try {
      await source.verify();
      if (!_foreground) return await _cancel();
      final attempt = await session.read();
      // Rejected reads start teardown asynchronously. Always await its receipt.
      final valid = await source.destroy();
      if (_done) return;
      final delivered = attempt?.playable.length ?? 0;
      final success =
          valid &&
          (_kind != 'RULES' || source.rulesObserved) &&
          (_kind == 'FIXTURE'
              ? delivered == 1 && session.failure == null
              : delivered == 0 && session.failure == AttemptFailure.restricted);
      debugPrint(
        'BB_P63 kind=$_kind resume=${source.resume} multiple=${source.multiple} '
        'valid=$valid delivered=$delivered pass=$success',
      );
      _stop(
        source.destroyed,
        success ? (_kind == 'FIXTURE' ? '合成读取通过' : '未读题') : '核验失败',
      );
    } catch (_) {
      await _cancel();
    }
  }

  void _stop(bool closed, [String label = '已停止']) {
    if (_done) return;
    _done = true;
    enabled.value = false;
    _session?.invalidate();
    _session = null;
    _source = null;
    _channel?.setMethodCallHandler(null);
    _channel = null;
    status.value = closed ? '$label · 已销毁' : '未确认销毁';
  }

  Future<void> _cancel() async {
    if (_done) return;
    _busy = true;
    enabled.value = false;
    _session?.invalidate();
    final channel = _channel;
    if (channel == null) return _stop(false);
    final source = _source ??= LiveSource(channel, _generation, _kind);
    await source.destroy();
    _stop(source.destroyed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached ||
        (_busy && state != AppLifecycleState.resumed)) {
      unawaited(_cancel());
    }
  }

  Future<void> exit() async {
    await _cancel();
    await SystemNavigator.pop();
  }
}

final class LiveSource implements AttemptSource {
  LiveSource(this.channel, int generation, this.kind)
    : _args = {'generation': generation};
  final MethodChannel channel;
  final Map<String, Object> _args;
  final String kind;
  @override
  final Object document = Object();
  bool destroyed = false;
  bool resume = false;
  bool multiple = false;
  bool rulesObserved = false;
  Future<bool>? _receipt;

  Future<void> verify() async {
    if (kind != 'RULES' || _receipt != null) return;
    final raw = await channel
        .invokeMethod<String>('rules', _args)
        .timeout(_deadline);
    final flags = jsonDecode(raw ?? 'null');
    if (flags is! List || flags.length != 2 || !flags.every((v) => v is bool)) {
      return;
    }
    rulesObserved = true;
    resume = flags.first == true;
    multiple = flags.last == true;
  }

  @override
  Set<AttemptRequirement>? get confirmed {
    if (_receipt != null) return null;
    if (kind == 'FIXTURE') return AttemptRequirement.values.toSet();
    return {
      if (resume) AttemptRequirement.resumeAllowed,
      if (resume) AttemptRequirement.noForcedCompletion,
    };
  }

  @override
  Future<Object?> readVisible() async {
    if (kind != 'FIXTURE' || _receipt != null) return null;
    final raw = await channel
        .invokeMethod<String>('read', {
          ..._args,
          'script':
              'location.href === "https://practice.invalid/catalog" ? ($attemptReader)(document) : null',
        })
        .timeout(_deadline);
    return jsonDecode(raw ?? 'null');
  }

  @override
  Future<bool> destroy() => _receipt ??= _retire();

  Future<bool> _retire() async {
    try {
      final receipt = await channel
          .invokeMapMethod<String, bool>('destroy', _args)
          .timeout(_deadline);
      destroyed = receipt?['destroyed'] == true;
      return destroyed && receipt?['valid'] == true;
    } catch (_) {
      return false;
    }
  }
}
