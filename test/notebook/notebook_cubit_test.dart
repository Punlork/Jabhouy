import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements NotebookRepository {}

void main() {
  late _Repo repo;

  setUp(() {
    repo = _Repo();
    when(() => repo.ready).thenReturn(true);
    when(() => repo.shopId).thenReturn('s1');
    when(() => repo.canWrite).thenReturn(true);
  });

  test('a failing read gives an error state, and retry reads again', () async {
    when(() => repo.watchEntries())
        .thenAnswer((_) => Stream.error(Exception('disk')));
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpEventQueue();
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.failed, isTrue);

    when(() => repo.watchEntries()).thenAnswer((_) => Stream.value(const []));
    await cubit.retry();
    await pumpEventQueue();
    expect(cubit.state.failed, isFalse);
    expect(cubit.state.loading, isFalse);
  });

  test(
    'start() after a Shop switch reads the new Shop and drops the draft',
    () async {
      final first = StreamController<List<NotebookEntry>>();
      final second = StreamController<List<NotebookEntry>>();
      addTearDown(first.close);
      addTearDown(second.close);
      when(() => repo.watchEntries()).thenAnswer((_) => first.stream);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      cubit
        ..draft = 'for shop one'
        ..start(); // Same Shop: nothing new.
      verify(() => repo.watchEntries()).called(1);

      when(() => repo.shopId).thenReturn('s2');
      when(() => repo.watchEntries()).thenAnswer((_) => second.stream);
      cubit.start();
      verify(() => repo.watchEntries()).called(1);
      expect(cubit.draft, isEmpty);
      expect(first.hasListener, isFalse);
      expect(second.hasListener, isTrue);
    },
  );

  test('stop() clears the draft', () async {
    when(() => repo.watchEntries()).thenAnswer((_) => const Stream.empty());
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    cubit.draft = 'x';
    await cubit.stop();
    expect(cubit.draft, isEmpty);
  });
}
