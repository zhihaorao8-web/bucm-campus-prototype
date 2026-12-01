enum TeachingExamCategory { early, finalExam }

class TeachingExam {
  const TeachingExam({
    required this.course,
    required this.time,
    required this.campus,
    required this.room,
    required this.examiner,
    required this.note,
    this.category = TeachingExamCategory.finalExam,
  });

  final String course;
  final String time;
  final String campus;
  final String room;
  final String examiner;
  final String note;
  final TeachingExamCategory category;

  factory TeachingExam.fromPayload(Object? value) {
    if (value is! List || (value.length != 6 && value.length != 7)) {
      throw const FormatException('Invalid exam row');
    }
    final fields = value.whereType<String>().toList();
    if (fields.length != value.length ||
        fields.any((field) => field.length > 512) ||
        fields[0].trim().isEmpty) {
      throw const FormatException('Invalid exam fields');
    }
    return TeachingExam(
      course: fields[0],
      time: fields[1],
      campus: fields[2],
      room: fields[3],
      examiner: fields[4],
      note: fields[5],
      category: fields.length == 6 || fields[6] == 'finalExam'
          ? TeachingExamCategory.finalExam
          : fields[6] == 'early'
          ? TeachingExamCategory.early
          : throw const FormatException('Invalid exam category'),
    );
  }
}
