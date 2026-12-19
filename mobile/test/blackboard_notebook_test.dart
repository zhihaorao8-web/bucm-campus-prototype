import 'dart:io';

import 'package:campus_schedule/application/blackboard_notebook.dart';
import 'package:campus_schedule/config/storage_policy.dart';
import 'package:campus_schedule/data/blackboard_records.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a cancelled write and an invalid key never persist', () async {
    final folder = await Directory.systemTemp.createTemp('marks_');
    addTearDown(() => folder.delete(recursive: true));
    final store = PracticeStore(directory: folder);
    const mark = (favorite: true, attempts: 0, successes: 0, missed: false);
    await expectLater(
      store.update('invalid', (_) => mark, store.generation),
      throwsArgumentError,
    );
    await expectLater(
      store.update(
        'a' * 64,
        (_) => mark,
        store.generation,
        canCommit: () => false,
      ),
      throwsStateError,
    );
    expect(folder.listSync(), isEmpty);
  });
  late Directory dir;
  final question = BlackboardChoice(
    1,
    'demo secret stem',
    'demo score',
    BlackboardQuestionType.unknown,
    ['demo option', 'demo second'],
    {1},
    {0},
  );
  BlackboardNotebook book({
    String? attempt = 'demo-id',
    bool independent = false,
  }) {
    final b = BlackboardNotebook(
      review: BlackboardReview([question], attempt: attempt),
      independent: independent,
      directory: dir,
    );
    addTearDown(b.dispose);
    return b;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('practice_');
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test(
    'explicit opt-in, no material on disk, separate attempts and imports',
    () async {
      final b = book();
      await b.record(question, false);
      expect(dir.listSync(), isEmpty);
      await b.load();
      await b.toggleFavorite(question);
      await b.record(question, false);
      expect(b.mistakes.questions, [question]);
      final saved = await dir
          .listSync()
          .whereType<File>()
          .single
          .readAsString();
      expect(saved, isNot(contains('demo')));
      for (final other in [
        book(attempt: 'different'),
        book(independent: true),
      ]) {
        await other.load();
        expect(other.attempts(question), 0);
        expect(other.favorite(question), isFalse);
      }
      final again = book();
      await again.load();
      expect(again.favorites.questions, [question]);
      await again.record(question, true);
      expect(again.successes(question), 1);
      expect(again.attempts(question), 2);
      expect(again.mistakes.questions, isEmpty);
      await again.clear();
      expect(b.enabled, isFalse);
      expect(dir.listSync(), isEmpty);
    },
  );

  test(
    'logout cancels pending load and missing identity cannot enable',
    () async {
      final b = book();
      final pending = b.load();
      invalidateSchoolSession();
      await pending;
      expect(b.enabled, isFalse);
      final unknown = book(attempt: null);
      await unknown.load();
      expect(unknown.failed, isTrue);
      expect(unknown.enabled, isFalse);
    },
  );

  test('corrupt file is preserved until explicit clear', () async {
    final file = File('${dir.path}/${StoragePolicy.practiceFile}');
    await file.writeAsString('{"bad":true}');
    final b = book();
    await b.load();
    expect(b.failed, isTrue);
    expect(await file.readAsString(), '{"bad":true}');
    await b.clear();
    await b.load();
    expect(b.enabled, isTrue);
  });

  test('serialized writers merge, clear invalidates late writes', () async {
    final store = PracticeStore(directory: dir);
    final token = store.generation;
    final id = questionKey(question, 'demo');
    PracticeMark add(PracticeMark m) =>
        (favorite: false, attempts: m.attempts + 1, successes: 0, missed: true);
    await Future.wait([
      store.update(id, add, token),
      store.update(id, add, token),
    ]);
    expect((await store.read())[id]?.attempts, 2);
    final write = store.update(id, add, token);
    final clear = store.clear();
    await expectLater(write, throwsStateError);
    await clear;
    expect(await store.read(), isEmpty);
  });
}
