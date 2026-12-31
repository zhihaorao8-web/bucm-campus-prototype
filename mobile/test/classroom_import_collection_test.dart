import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/classroom_import_collection.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'classroom_name_merge_test.dart' show source, single;

void main() {
  final now = DateTime.utc(2026, 1, 1);
  test('only the expected semester and source can complete a page', () {
    final collection = ClassroomImportCollection();
    collection.prepare([source('a'), source('b')]);
    for (final wrong in [
      single('b'),
      single('a', semester: '2033-2034-1'),
      single('a', name: '另一门合成课程'),
    ]) {
      expect(
        () => collection.addPage(wrong.pages.single, now),
        throwsFormatException,
      );
      expect(collection.pages, isEmpty);
      expect(collection.completed, isEmpty);
      expect(collection.nextSource.id, 'a');
    }
  });

  test(
    'authentication discards incomplete pages but preserves complete sources',
    () {
      final collection = ClassroomImportCollection();
      final sources = [source('a'), source('b')];
      collection.prepare(sources);
      collection.addPage(single('a').pages.single, now);
      final page = single('b').pages.single;
      final partial = RecordingPage.fromJson(
        page.toJson()..['total'] = page.pageSize + 1,
      );
      expect(collection.addPage(partial, now), 2);
      collection.clearPages();
      collection.prepare(sources);
      expect(collection.nextSource.id, 'b');
      expect(collection.addPage(page, now), isNull);
      expect(collection.merge(now).courses.map((c) => c.id), ['a', 'b']);
    },
  );

  test('a newly inserted source does not displace a completed source', () {
    final collection = ClassroomImportCollection();
    collection.prepare([source('b')]);
    collection.addPage(single('b').pages.single, now);
    collection.reset();
    collection.prepare([source('a'), source('b'), source('c')]);
    collection.addPage(single('a').pages.single, now);
    expect(collection.nextSource.id, 'c');
    collection.addPage(single('c').pages.single, now);
    expect(collection.merge(now).courses.map((c) => c.id), ['a', 'b', 'c']);
  });

  test('partial group cannot merge; retry reuses only complete sources', () {
    final collection = ClassroomImportCollection();
    collection.prepare([source('a'), source('b')]);
    collection.addPage(single('a').pages.single, now);
    expect(collection.complete, isFalse);
    expect(() => collection.merge(now), throwsFormatException);
    collection.reset();
    collection.prepare([source('a'), source('b')]);
    expect(collection.sourceIndex, 1);
    expect(collection.nextSource.id, 'b');
    collection.addPage(single('b').pages.single, now);
    expect(collection.merge(now).courses.map((c) => c.id), ['a', 'b']);
  });
  test(
    'changed source order rejects reuse; out of order page requests missing page',
    () {
      final collection = ClassroomImportCollection();
      collection.prepare([source('a'), source('b')]);
      expect(
        () => collection.prepare([source('b'), source('a')]),
        throwsFormatException,
      );
      final wrong = RecordingPage.fromJson(
        single('a').pages.single.toJson()..['page'] = 2,
      );
      expect(collection.addPage(wrong, now), 1);
      expect(collection.pages, isEmpty);
      expect(collection.completed, isEmpty);
    },
  );
}
