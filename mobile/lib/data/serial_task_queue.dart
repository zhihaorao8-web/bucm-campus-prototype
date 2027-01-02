/// Run writes in call order. An operation's failure reaches its caller, and
/// the next operation still runs.
class SerialTaskQueue {
  Future<void> _tail = Future.value();

  /// Wait for the operations queued at the time this future is obtained.
  Future<void> get pending => _tail;

  Future<void> run(Future<void> Function() task) {
    final operation = _tail.then((_) => task());
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }
}
