import 'dart:convert';

import 'package:flutter/services.dart';

import '../config/network_policy.dart';
import '../config/runtime_config.dart';
import 'blackboard_attempt_session.dart';

const _deadline = CampusLoginPolicy.asyncReadinessTimeout;

/// A private channel per AndroidView. No caller-supplied URLs or JavaScript.
class BlackboardRulesBridge {
  BlackboardRulesBridge(int id)
    : _channel = MethodChannel('${AppChannels.blackboardAttempt}/$id');

  final MethodChannel _channel;

  Future<void> start(void Function(String, Object?) event) {
    _channel.setMethodCallHandler(
      (call) async => event(call.method, call.arguments),
    );
    return _channel.invokeMethod<void>('start').timeout(_deadline);
  }

  BlackboardRulesSource document(int generation) =>
      BlackboardRulesSource(_channel, generation);

  void detach() => _channel.setMethodCallHandler(null);
}

/// Only rule markers may leave the instruction page. A positive marker for
/// multiple attempts is not proof of unlimited attempts.
class BlackboardRulesSource implements AttemptSource {
  BlackboardRulesSource(this.channel, this.generation);
  final MethodChannel channel;
  final int generation;
  Map<String, Object> get _args => {'generation': generation};

  @override
  final Object document = Object();
  bool destroyed = false;
  bool resume = false;
  bool multiple = false;
  bool rulesObserved = false;
  Future<bool>? _receipt;
  bool get retired => _receipt != null;

  Future<void> verify() async {
    if (retired) return;
    final raw = await channel
        .invokeMethod<String>('rules', _args)
        .timeout(_deadline);
    if (retired || raw == null || raw.length > 32) return;
    if (jsonDecode(raw) case [bool canResume, bool several]) {
      rulesObserved = true;
      resume = canResume;
      multiple = several;
    }
  }

  @override
  Set<AttemptRequirement>? get confirmed => retired
      ? null
      : {
          if (resume) AttemptRequirement.resumeAllowed,
          if (resume) AttemptRequirement.noForcedCompletion,
        };

  @override
  Future<Object?> readVisible() async => null;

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
