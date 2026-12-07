class TeachingFitnessResult {
  TeachingFitnessResult({
    required this.term,
    required this.plan,
    required this.score,
    required this.level,
    required Map<String, String> items,
  }) : items = Map.unmodifiable(items);

  final String term;
  final String plan;
  final String score;
  final String level;
  final Map<String, String> items;

  factory TeachingFitnessResult.fromPayload(Object? value) {
    if (value is! List || value.length != 5 || value[4] is! Map) {
      throw const FormatException('Invalid fitness result row');
    }
    final fields = value.take(4).whereType<String>().toList();
    final rawItems = value[4] as Map;
    if (fields.length != 4 ||
        fields[0].trim().isEmpty ||
        fields[1].trim().isEmpty ||
        fields.any((field) => field.length > 512) ||
        rawItems.length > 32) {
      throw const FormatException('Invalid fitness result fields');
    }
    final items = <String, String>{};
    for (final entry in rawItems.entries) {
      final label = entry.key;
      final measurement = entry.value;
      if (label is! String ||
          label.trim().isEmpty ||
          label.length > 80 ||
          measurement is! String ||
          measurement.trim().isEmpty ||
          measurement.length > 512) {
        throw const FormatException('Invalid fitness item');
      }
      items[label] = measurement;
    }
    return TeachingFitnessResult(
      term: fields[0],
      plan: fields[1],
      score: fields[2],
      level: fields[3],
      items: items,
    );
  }
}
