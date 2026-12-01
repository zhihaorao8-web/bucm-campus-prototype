class TeachingGrade {
  const TeachingGrade({
    required this.term,
    required this.course,
    required this.score,
    required this.originalScore,
    required this.credit,
    required this.gradePoint,
    required this.examNature,
    required this.mark,
    required this.retakeTerm,
  });

  final String term;
  final String course;
  final String score;
  final String originalScore;
  final String credit;
  final String gradePoint;
  final String examNature;
  final String mark;
  final String retakeTerm;

  factory TeachingGrade.fromPayload(Object? value) {
    if (value is! List || value.length != 9) {
      throw const FormatException('Invalid course grade row');
    }
    final fields = value.whereType<String>().toList();
    if (fields.length != 9 ||
        fields[0].isEmpty ||
        fields[1].trim().isEmpty ||
        fields.any((field) => field.length > 512)) {
      throw const FormatException('Invalid course grade fields');
    }
    return TeachingGrade(
      term: fields[0],
      course: fields[1],
      score: fields[2],
      originalScore: fields[3],
      credit: fields[4],
      gradePoint: fields[5],
      examNature: fields[6],
      mark: fields[7],
      retakeTerm: fields[8],
    );
  }
}
