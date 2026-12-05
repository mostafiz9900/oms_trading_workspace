/// Lets one "open" run at a time: while it is running (e.g. a pushed screen
/// not closed yet), further calls return null at once instead of opening it
/// again. Used where fast repeated taps pushed the same screen several times.
class SingleOpenGuard {
  bool _busy = false;

  bool get isBusy => _busy;

  Future<T?> run<T>(Future<T?> Function() open) async {
    if (_busy) return null;
    _busy = true;
    try {
      return await open();
    } finally {
      _busy = false;
    }
  }
}
