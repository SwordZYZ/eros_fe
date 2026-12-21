// Reads take their position at dispatch. Confirmed mutations take theirs at
// completion, fencing every read already in flight for the same gallery.
class FavoriteOrderClock {
  int _sequence = 0;
  final _applied = <String, int>{};

  int beginRead() => ++_sequence;
  int version(String gid) => _applied[gid] ?? 0;

  bool accept(String gid, {int? read}) {
    final stamp = read ?? ++_sequence;
    if (stamp <= version(gid)) {
      return false;
    }
    _applied[gid] = stamp;
    return true;
  }

  void clear() => _applied.clear();
}
