/// Cursor over grouped course tasks, or a snapshot of failed task indices.
class ClassroomBulkImportQueue {
  ClassroomBulkImportQueue(this.length);
  final int length;
  int index = 0;
  bool finished = false;
  Iterator<int>? _retry;

  bool advance() {
    final retry = _retry;
    if (retry != null && retry.moveNext()) {
      index = retry.current;
      return true;
    }
    if (retry == null && index + 1 < length) {
      index++;
      return true;
    }
    finished = true;
    return false;
  }

  void retry(List<int> failures) {
    if (failures.isEmpty) return;
    _retry = List.of(failures).iterator;
    finished = false;
    advance();
  }
}
