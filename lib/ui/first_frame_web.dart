import 'dart:async';
import 'dart:js_interop';

@JS()
external void addEventListener(String type, JSFunction listener);

@JS()
external void removeEventListener(String type, JSFunction listener);

/// Completes once the browser has painted the first frame of the page
/// (the « flutter-first-frame » event, the same one that removes the
/// loading screen in web/index.html), or after [limit] at the latest.
Future<void> firstFramePainted({Duration limit = const Duration(seconds: 2)}) {
  final done = Completer<void>();
  late final JSFunction listener;
  void finish() {
    if (done.isCompleted) return;
    removeEventListener('flutter-first-frame', listener);
    done.complete();
  }

  listener = ((JSAny? _) => finish()).toJS;
  addEventListener('flutter-first-frame', listener);
  Timer(limit, finish);
  return done.future;
}
