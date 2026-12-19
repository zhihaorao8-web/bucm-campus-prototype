import '../domain/blackboard.dart';

/// Preserve positions even when a question cannot be represented safely.
BlackboardPage decodeReview(List rows) {
  BlackboardFailure invalid() => BlackboardFailure(BlackboardIssue.unsupported);
  if (rows.isEmpty || rows.length > 500) return invalid();
  final questions = <BlackboardQuestion>[];
  for (final row in rows) {
    if (row is! List ||
        row.isEmpty ||
        row.first is! int ||
        row.first != questions.length + 1) {
      return invalid();
    }
    final number = questions.length + 1;
    questions.add(_decode(number, row) ?? OfficialOnly(number));
  }
  return BlackboardReview(questions);
}

bool _text(Object? value) =>
    value is String &&
    value.trim().isNotEmpty &&
    value.length <= 16000 &&
    !value.contains('\u0000');

final _score = RegExp(r'^-?\d+(?:\.\d+)?\s*分\s*[，,]\s*满分\s*\d+(?:\.\d+)?\s*分$');

BlackboardQuestion? _decode(int number, List row) {
  if (row case [_, String mode, String stem, String score, ...]) {
    if (!_text(stem) || score.length > 96 || !_score.hasMatch(score)) {
      return null;
    }
    if (mode == 'stem' && row.length == 4) {
      return BlackboardStem(number, stem, score);
    }
    if (row case [
      _,
      'choice',
      _,
      _,
      String kind,
      List values,
      final previous,
    ]) {
      final type = switch (kind) {
        'single' => BlackboardQuestionType.singleChoice,
        'multiple' => BlackboardQuestionType.multipleChoice,
        'unknown' => BlackboardQuestionType.unknown,
        _ => null,
      };
      if (type == null || values.length < 2 || values.length > 40) return null;
      final options = <String>[];
      final indices = <String, int>{};
      final correct = <int>{};
      for (final entry in values) {
        if (entry case [String text, bool marked]) {
          if (!_text(text)) return null;
          final key = text.trim();
          // A repeated distractor keeps both positions. Never choose an
          // arbitrary index for ambiguous original or marked answers.
          if (indices.containsKey(key)) {
            if (marked || correct.contains(indices[key])) return null;
            indices[key] = -1;
          } else {
            indices[key] = options.length;
          }
          if (marked) correct.add(options.length);
          options.add(text);
        } else {
          return null;
        }
      }
      if (correct.isEmpty ||
          (type == BlackboardQuestionType.singleChoice &&
              correct.length != 1)) {
        return null;
      }
      final selected = _selection(previous, indices);
      return BlackboardChoice(
        number,
        stem,
        score,
        type,
        options,
        correct,
        type == BlackboardQuestionType.singleChoice &&
                (selected?.length ?? 0) > 1
            ? null
            : selected,
      );
    }
  }
  return null;
}

Set<int>? _selection(Object? previous, Map<String, int> indices) {
  if (previous is! List ||
      previous.isEmpty ||
      previous.length > indices.length) {
    return null;
  }
  final result = <int>{};
  for (final item in previous) {
    if (item is! String) return null;
    final id = indices[item.trim()];
    if (id == null || id < 0 || !result.add(id)) return null;
  }
  return result;
}
