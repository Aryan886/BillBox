/// Runs save flows one after another.
///
/// A share can arrive while the user is still choosing a month for another
/// batch, or while one is saving. Queued here, its Save to month sheet opens
/// once that flow ends, instead of on top of it.
class SaveQueue {
  /// The end of the last flow queued.
  Future<void> _last = Future.value();

  /// Runs [flow] once every flow queued before it has finished.
  Future<void> run(Future<void> Function() flow) {
    final next = _last.then((_) => flow());
    // A failed flow must not stop the ones queued behind it.
    _last = next.catchError((Object _) {});
    return next;
  }
}
