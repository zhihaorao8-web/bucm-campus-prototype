class TeachingExam {
  const TeachingExam({
    required this.course,
    required this.time,
    required this.campus,
    required this.room,
    required this.examiner,
    required this.note,
  });

  final String course;
  final String time;
  final String campus;
  final String room;
  final String examiner;
  final String note;

  factory TeachingExam.fromPayload(Object? value) {
    if (value is! List || value.length != 6) {
      throw const FormatException('Invalid exam row');
    }
    final fields = value.whereType<String>().toList();
    if (fields.length != 6 ||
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
    );
  }
}
