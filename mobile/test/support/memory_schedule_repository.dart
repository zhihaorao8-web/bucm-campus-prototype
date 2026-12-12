import 'dart:io';

import 'package:campus_schedule/data/schedule_repository.dart';
import 'package:campus_schedule/domain/schedule.dart';

class MemoryRepository implements ScheduleRepository {
  MemoryRepository(this.value);
  ScheduleData value;
  bool fail = false;
  @override
  Future<ScheduleData> load() async => value;
  @override
  Future<void> save(ScheduleData next) async {
    if (fail) throw const FileSystemException('Synthetic write failure');
    value = next;
  }
}
