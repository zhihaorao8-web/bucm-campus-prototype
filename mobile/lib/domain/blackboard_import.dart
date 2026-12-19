import 'dart:convert';

import 'blackboard.dart';

const blackboardImportLimit = 256 * 1024;
const blackboardImportExample = '''{
  "version": 1,
  "questions": [
    {"stem":"一周有几天？","options":["五天","七天"],"answers":[2]},
    {"stem":"请选择偶数。","options":["2","3","4"],"answers":[1,3]}
  ]
}''';

/// Answer positions are one-based. Never echo imported text on error.
BlackboardReview importBlackboardBank(String text) {
  if (text.length > blackboardImportLimit) {
    throw const FormatException('题库过大，请拆分后导入');
  }
  Object? data;
  try {
    data = jsonDecode(text);
  } on FormatException {
    throw const FormatException('JSON 格式不正确，请参照示例');
  }
  if (data is! Map ||
      data.length != 2 ||
      data['version'] is! int ||
      data['version'] != 1) {
    throw const FormatException('请使用版本 1 的题库格式');
  }
  final rows = data['questions'];
  if (rows is! List || rows.isEmpty || rows.length > 500) {
    throw const FormatException('每次请导入 1 至 500 道题');
  }
  final questions = <BlackboardChoice>[];
  final seen = <String>{};
  final controls = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]');
  for (final row in rows) {
    final n = questions.length + 1;
    Never invalid(String message) => throw FormatException('第 $n 题$message');
    String field(Object? value) {
      if (value is! String ||
          value.trim().isEmpty ||
          value.length > 4000 ||
          controls.hasMatch(value)) {
        invalid('的题干或选项为空、过长或包含控制字符');
      }
      return value.trim();
    }

    if (row is! Map || row.length != 3) invalid('的字段不符合示例');
    final stem = field(row['stem']);
    final values = row['options'];
    if (values is! List || values.length < 2 || values.length > 40) {
      invalid('需要 2 至 40 个选项');
    }
    final options = values.map<String>(field).toList();
    if (options.toSet().length != options.length) invalid('有重复的选项');
    if (!seen.add(jsonEncode([stem, options]))) invalid('与前面的题目重复');
    final answers = row['answers'];
    if (answers is! List ||
        answers.isEmpty ||
        answers.length > options.length) {
      invalid('请提供正确选项序号');
    }
    final key = <int>{};
    for (final index in answers) {
      if (index is! int ||
          index < 1 ||
          index > options.length ||
          !key.add(index - 1)) {
        invalid('的答案序号须从 1 开始且不能重复或越界');
      }
    }
    // The local version 1 format explicitly defines one answer as single choice.
    questions.add(
      BlackboardChoice(
        n,
        stem,
        '',
        key.length == 1
            ? BlackboardQuestionType.singleChoice
            : BlackboardQuestionType.multipleChoice,
        options,
        key,
        null,
      ),
    );
  }
  return BlackboardReview(questions);
}
