import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';

// The 3D model of the model window: a <model-viewer> element (web/vendor/),
// set up by web/vendor/tp3d.js. Customers turn it with a finger or the mouse
// and zoom with two fingers or the wheel.

extension type _Element._(JSObject _) implements JSObject {
  external void setAttribute(String name, String value);
  external _Style get style;
}

extension type _Style._(JSObject _) implements JSObject {
  external void setProperty(String name, String value);
}

@JS('tp3dSetup')
external void _setup(JSObject element);

@JS('tp3dColour')
external void _colour(JSObject element, String hex, bool silk);

class ModelViewer3D extends StatefulWidget {
  const ModelViewer3D({
    super.key,
    required this.src,
    required this.label,
    this.poster,
    this.colour,
    this.silk = false,
  });

  /// The model's modele.glb.
  final String src;

  /// What a screen reader says (« Modèle 3D : T-rex articulé »).
  final String label;

  /// Picture shown while the model downloads (the « Aperçu 3D »).
  final String? poster;

  /// Colour the customer picked ('#rrggbb'), for single-colour models.
  final String? colour;

  /// The picked colour is a silk filament (shinier).
  final bool silk;

  @override
  State<ModelViewer3D> createState() => _ModelViewer3DState();
}

class _ModelViewer3DState extends State<ModelViewer3D> {
  _Element? _element;

  void _created(Object o) {
    final el = _Element._(o as JSObject);
    final attrs = <String, String>{
      'src': widget.src,
      'alt': widget.label,
      'camera-controls': '',
      'touch-action': 'pan-y',
      'disable-pan': '',
      'auto-rotate': '',
      'auto-rotate-delay': '1500',
      'rotation-per-second': '20deg',
      'interaction-prompt': 'none',
      'camera-orbit': '28deg 54deg auto',
      'shadow-intensity': '0.8',
      'exposure': '1',
      'loading': 'eager',
      if (widget.poster != null) 'poster': widget.poster!,
    };
    attrs.forEach((name, value) => el.setAttribute(name, value));
    el.style
      ..setProperty('width', '100%')
      ..setProperty('height', '100%')
      ..setProperty('display', 'block')
      ..setProperty('background', 'linear-gradient(#f8fbfb, #ddeeef)')
      ..setProperty('--poster-color', 'transparent')
      ..setProperty('--progress-bar-color', '#cf4429');
    _setup(el);
    _element = el;
    if (widget.colour != null) _colour(el, widget.colour!, widget.silk);
  }

  @override
  void didUpdateWidget(ModelViewer3D old) {
    super.didUpdateWidget(old);
    final el = _element;
    if (el != null && widget.colour != null && (widget.colour != old.colour || widget.silk != old.silk)) {
      _colour(el, widget.colour!, widget.silk);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.label,
        child: HtmlElementView.fromTagName(tagName: 'model-viewer', onElementCreated: _created),
      );
}
