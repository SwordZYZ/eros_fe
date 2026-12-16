import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';

/// 每轮下载有独立的图片队列，所有画廊共享图片并发上限。
class GalleryImageScheduler {
  final _queues = <CancelToken, _GalleryQueue>{};
  int _limit = 1;
  int _running = 0;
  int _sequence = 0;

  set concurrency(int value) {
    if (value < 1) {
      throw ArgumentError.value(value, 'concurrency');
    }
    _limit = value;
    _dispatch();
  }

  bool waitingForSlot(CancelToken token) {
    final queue = _queues[token];
    return queue != null && queue.running == 0 && queue.pending.isNotEmpty;
  }

  void schedule(CancelToken token, Future<void> Function() download) {
    if (token.isCancelled) {
      return;
    }
    final queue = _queues.putIfAbsent(token, () {
      token.whenCancel.then((_) => _queues.remove(token)?.pending.clear());
      return _GalleryQueue(token);
    });
    queue.pending.add(download);
    _dispatch();
  }

  void _dispatch() {
    while (_running < _limit) {
      // 优先补齐占用数较少的画廊，相同时轮流分配。单本可用满所有空位。
      _GalleryQueue? next;
      for (final queue in _queues.values) {
        if (queue.token.isCancelled || queue.pending.isEmpty) {
          continue;
        }
        if (next == null ||
            queue.running < next.running ||
            (queue.running == next.running &&
                queue.lastStart < next.lastStart)) {
          next = queue;
        }
      }
      if (next == null) {
        return;
      }
      next.lastStart = ++_sequence;
      next.running++;
      _running++;
      unawaited(_run(next, next.pending.removeFirst()));
    }
  }

  Future<void> _run(
    _GalleryQueue queue,
    Future<void> Function() download,
  ) async {
    try {
      if (!queue.token.isCancelled) {
        await download();
      }
    } finally {
      queue.running--;
      _running--;
      if (queue.running == 0 && queue.pending.isEmpty) {
        _queues.remove(queue.token);
      }
      _dispatch();
    }
  }
}

class _GalleryQueue {
  _GalleryQueue(this.token);

  final CancelToken token;
  final pending = Queue<Future<void> Function()>();
  int running = 0;
  int lastStart = 0;
}
