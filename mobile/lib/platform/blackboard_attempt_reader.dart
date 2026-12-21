import '../domain/blackboard_attempt.dart';

const attemptRowLimit = 500;
const attemptOptionLimit = 40;
const attemptFieldLimit = 16000;
const attemptPayloadLimit = 1000000;

/// A malformed envelope is different from a recognized page with no usable
/// questions. An invalid row never shifts any of the following rows.
BlackboardAttempt? decodeBlackboardAttempt(Object? input) {
  if (input case ['attempt', List rows]) {
    if (rows.isEmpty || rows.length > attemptRowLimit) return null;
    final numbers = [
      for (final row in rows)
        if (row case [int n, ...] when n > 0 && n <= 999999) n else null,
    ];
    // A later page need not start at one. Reject both sides of an inversion
    // or duplicate, without renumbering or filling any gaps.
    final conflicts = <int>{};
    var highest = 0;
    var lowest = 1000000;
    for (var i = 0; i < numbers.length; i++) {
      final n = numbers[i];
      if (n == null) continue;
      if (n <= highest) conflicts.add(i);
      if (n > highest) highest = n;
    }
    for (var i = numbers.length - 1; i >= 0; i--) {
      final n = numbers[i];
      if (n == null) continue;
      if (n >= lowest) conflicts.add(i);
      if (n < lowest) lowest = n;
    }
    final items = <AttemptItem>[];
    var remaining = attemptPayloadLimit;
    for (var i = 0; i < rows.length; i++) {
      final n = numbers[i];
      if (n == null || conflicts.contains(i)) {
        items.add(AttemptSkipped(n, AttemptSkip.numbering));
        continue;
      }
      final item = _read(n, rows[i]);
      if (item is AttemptSingleChoice) {
        remaining -= item.stem.length;
        for (final option in item.options) {
          remaining -= option.length;
        }
        if (remaining < 0) return null;
      }
      items.add(item);
    }
    return BlackboardAttempt(items);
  }
  return null;
}

final _controls = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]');
final _space = RegExp(r'\s+');

String? _field(Object? value) {
  if (value is! String ||
      value.length > attemptFieldLimit ||
      _controls.hasMatch(value)) {
    return null;
  }
  final text = value.trim();
  return text.isEmpty ? null : text;
}

AttemptItem _read(int number, Object? row) {
  AttemptSkipped skip(AttemptSkip reason) => AttemptSkipped(number, reason);
  if (row case [_, String reason]) {
    return skip(switch (reason) {
      'media' => AttemptSkip.media,
      'ambiguous' => AttemptSkip.ambiguous,
      'incomplete' => AttemptSkip.incomplete,
      _ => AttemptSkip.unsupported,
    });
  }
  if (row case [_, 'radio', String rawStem, List labels]) {
    final stem = _field(rawStem);
    if (stem == null ||
        labels.length < 2 ||
        labels.length > attemptOptionLimit) {
      return skip(AttemptSkip.incomplete);
    }
    final options = <String>[];
    final seen = <String>{};
    for (final label in labels) {
      final text = _field(label);
      if (text == null) return skip(AttemptSkip.incomplete);
      if (!seen.add(text.replaceAll(_space, ' '))) {
        return skip(AttemptSkip.ambiguous);
      }
      options.add(text);
    }
    return AttemptSingleChoice(number, stem, options);
  }
  return skip(AttemptSkip.unsupported);
}
