import 'dart:async';
import 'dart:js_interop';

// Link with web/index.html, which shows a plain-HTML copy of the home page
// (#tp-boot) while Flutter starts.

@JS()
external void addEventListener(String type, JSFunction listener);

@JS()
external void removeEventListener(String type, JSFunction listener);

extension type _Element._(JSObject _) implements JSObject {
  external double get scrollTop;
}

extension type _Document._(JSObject _) implements JSObject {
  external _Element? getElementById(String id);
}

extension type _Performance._(JSObject _) implements JSObject {
  external double now();
}

@JS('document')
external _Document get _document;

@JS('performance')
external _Performance get _performance;

@JS('tpBootDone')
external JSFunction? get _bootDone;

/// Completes once the browser has painted Flutter's first frame (the
/// « flutter-first-frame » event), or after 2 s at the latest. Shared by
/// the whole app, so everyone waits for the same moment.
final Future<void> firstFrame = _firstFramePainted(const Duration(seconds: 2));

Future<void> _firstFramePainted(Duration limit) {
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

/// How far the visitor has scrolled the HTML copy of the page (0 once it
/// is gone), so Flutter can show the page at the same place.
double bootScrollOffset() {
  try {
    return _document.getElementById('tp-boot-scroll')?.scrollTop ?? 0;
  } catch (_) {
    return 0;
  }
}

/// Fades out and removes the HTML copy of the page.
void hideBootPage() {
  try {
    _bootDone?.callAsFunction();
  } catch (_) {}
}

/// Milliseconds since the page started loading: the clock the HTML copy's
/// card animation runs on.
double pageClockMs() {
  try {
    return _performance.now();
  } catch (_) {
    return 0;
  }
}
