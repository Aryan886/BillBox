/// Runs batches of work on bills one after another: save flows (from "+" or
/// a share) and bulk move / delete.
///
/// A share can arrive while the user is still choosing a month for another
/// batch, or while one is running. Queued here, its Save to month sheet
/// opens once that batch ends, instead of on top of it.
class BatchQueue {
  /// The end of the last batch queued.
  Future<void> _last = Future.value();

  /// Runs [batch] once every batch queued before it has finished, and
  /// returns its result.
  Future<T> run<T>(Future<T> Function() batch) {
    final next = _last.then((_) => batch());
    // A failed batch must not stop the ones queued behind it.
    _last = next.then((_) {}, onError: (Object _) {});
    return next;
  }
}
