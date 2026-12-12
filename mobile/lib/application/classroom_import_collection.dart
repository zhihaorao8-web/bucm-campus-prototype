import '../config/classroom_limits.dart';
import '../data/classroom_library.dart';
import '../domain/classroom.dart';

/// In-memory collection only. The coordinator owns guarded save; the page owns
/// navigation and visible authentication.
class ClassroomImportCollection {
  List<ClassroomCourse>? _matches;
  final _pages = <RecordingPage>[];
  final _sources = <ClassroomArchive>[];
  final _completed = <String, ClassroomArchive>{};
  int _index = 0;
  List<ClassroomCourse>? get matches => _matches;
  List<RecordingPage> get pages => List.unmodifiable(_pages);
  Map<String, ClassroomArchive> get completed => Map.unmodifiable(_completed);
  int get sourceIndex => _index;
  bool get complete => _matches != null && _index == _matches!.length;
  ClassroomCourse get nextSource => _matches![_index];

  void clearPages() => _pages.clear();
  void reset() {
    _pages.clear();
    _matches = null;
    _sources.clear();
    _index = 0;
  }

  void prepare(List<ClassroomCourse> matches) {
    if (_matches == null) {
      _matches = List.unmodifiable(matches);
      _index = 0;
      _sources.clear();
    } else if (matches.length != _matches!.length ||
        matches.indexed.any(
          (entry) => !_sameSource(entry.$2, _matches![entry.$1]),
        )) {
      throw const FormatException('同名课程目录已变化');
    }
    _reuseCompleted();
  }

  bool _sameSource(ClassroomCourse a, ClassroomCourse b) =>
      a.id == b.id &&
      a.semester == b.semester &&
      classroomName(a.name) == classroomName(b.name);

  void _reuseCompleted() {
    while (!complete) {
      final saved = _completed[nextSource.id];
      if (saved == null || !_sameSource(saved.course, nextSource)) return;
      _sources.add(saved);
      _index++;
    }
  }

  Set<String> get reusableSourceIds => {
    for (final source in _matches ?? const <ClassroomCourse>[])
      if (_completed[source.id] case final saved?
          when _sameSource(saved.course, source))
        source.id,
  };

  /// Return a page to navigate to, or null when this source is complete.
  int? addPage(RecordingPage page, DateTime now) {
    if (_matches == null || complete || !_sameSource(page.course, nextSource)) {
      throw const FormatException('录播来源已变化');
    }
    if (page.page != _pages.length + 1) return _pages.length + 1;
    if (page.total > ClassroomLimits.records ||
        _pages.length >= ClassroomLimits.pages) {
      throw const FormatException();
    }
    _pages.add(page);
    if (page.hasNext) return page.page + 1;
    final saved = ClassroomArchive(List.unmodifiable(_pages), now);
    _completed[page.course.id] = saved;
    _sources.add(saved);
    _index++;
    _pages.clear();
    _reuseCompleted();
    return null;
  }

  ClassroomArchive merge(DateTime now) {
    if (!complete) throw const FormatException('同名课程目录不完整');
    return ClassroomArchive.merge([..._sources], now);
  }
}
