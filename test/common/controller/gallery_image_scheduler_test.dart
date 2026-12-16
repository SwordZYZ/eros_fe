import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/download/gallery_image_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GalleryImageScheduler scheduler;
  late Map<String, Completer<void>> running;
  late List<String> starts;

  setUp(() {
    scheduler = GalleryImageScheduler();
    running = {};
    starts = [];
  });

  CancelToken enqueue(String name, int pages) {
    final token = CancelToken();
    for (var i = 1; i <= pages; i++) {
      final id = '$name$i';
      scheduler.schedule(token, () async {
        starts.add(id);
        final done = running[id] = Completer<void>();
        await done.future;
        running.remove(id);
      });
    }
    return token;
  }

  Future<void> finish(String page) async {
    running[page]!.complete();
    await pumpEventQueue(times: 1);
  }

  for (final limit in [1, 2, 3]) {
    test('late gallery gets the next of $limit shared slots', () async {
      scheduler.concurrency = limit;
      enqueue('A', 8);
      final b = enqueue('B', 8);
      expect(running, hasLength(limit));
      expect(scheduler.waitingForSlot(b), isTrue);
      await finish('A1');
      expect(starts.last, 'B1');
      expect(scheduler.waitingForSlot(b), isFalse);
      expect(running, hasLength(limit));
      while (running.isNotEmpty) {
        await finish(running.keys.first);
        expect(running.length, lessThanOrEqualTo(limit));
      }
      for (final name in ['A', 'B']) {
        expect(
          starts.where((id) => id.startsWith(name)),
          List.generate(8, (i) => '$name${i + 1}'),
        );
      }
    });
  }

  test('one slot rotates even when three galleries have long queues', () async {
    enqueue('A', 3);
    enqueue('B', 3);
    enqueue('C', 3);
    while (running.isNotEmpty) {
      await finish(running.keys.single);
    }
    expect(starts, ['A1', 'B1', 'C1', 'A2', 'B2', 'C2', 'A3', 'B3', 'C3']);
  });

  test('a slow gallery keeps one slot while the other uses the rest', () async {
    scheduler.concurrency = 2;
    enqueue('A', 4);
    enqueue('B', 1);
    await finish('A1');
    for (final page in ['A2', 'A3', 'A4']) {
      expect(running.keys, unorderedEquals([page, 'B1']));
      await finish(page);
    }
    await finish('B1');
    expect(running, isEmpty);
  });

  test(
    'cancellation discards the old queue but counts in-flight work',
    () async {
      scheduler.concurrency = 2;
      final old = enqueue('A', 100);
      enqueue('B', 2);
      old.cancel();
      enqueue('new', 1);
      expect(starts, ['A1', 'A2']);
      await finish('A2');
      await finish('A1');
      expect(running.keys, unorderedEquals(['B1', 'new1']));
      await finish('new1');
      await finish('B1');
      await finish('B2');
      expect(starts, hasLength(5));
    },
  );

  test(
    'resizing preserves work and drains excess slots before refilling',
    () async {
      enqueue('A', 3);
      enqueue('B', 2);
      scheduler.concurrency = 3;
      expect(starts, ['A1', 'B1', 'A2']);
      scheduler.concurrency = 1;
      await finish('A1');
      await finish('B1');
      expect(starts, hasLength(3));
      await finish('A2');
      expect(running.keys, ['B2']);
      await finish('B2');
      await finish('A3');
      expect(running, isEmpty);
    },
  );
}
