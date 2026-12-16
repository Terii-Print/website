import 'dart:js_interop';

import 'basket.dart';

extension type _Storage._(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

@JS('localStorage')
external _Storage? get _localStorage;

/// Keeps the basket in the browser's local storage, so it is still there
/// when the customer comes back. Some browsers block it (private mode):
/// the basket then lasts for the visit only.
class LocalBasketStore implements BasketStore {
  static const key = 'teriiprint_panier';

  @override
  String? read() {
    try {
      return _localStorage?.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String data) {
    try {
      _localStorage?.setItem(key, data);
    } catch (_) {}
  }
}
