import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/link.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/catalogue.dart';
import 'pics.dart';
import 'theme.dart';

enum BtnKind { primary, ghost, soft }

/// Pill button: coral (primary), outlined (ghost) or pale (soft).
class TpButton extends StatelessWidget {
  const TpButton(
    this.label, {
    super.key,
    this.onTap,
    this.kind = BtnKind.primary,
    this.small = false,
    this.wide = false,
    this.ghostColor,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool small;
  final bool wide;
  final Color? ghostColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final (Color bg, Color fg, Color side) = switch (kind) {
      BtnKind.primary => (TP.btn, Colors.white, Colors.transparent),
      BtnKind.ghost => (Colors.transparent, ghostColor ?? p.ink, ghostColor ?? p.ink),
      BtnKind.soft => (p.tint, p.ink, Colors.transparent),
    };
    final shape = StadiumBorder(side: BorderSide(color: side, width: 2));
    Widget b = Material(
      color: bg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        hoverColor: fg.withValues(alpha: .08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18, vertical: 8),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  textAlign: TextAlign.center,
                  semanticsLabel: semanticLabel,
                  style: body(small ? 15 : 16, weight: FontWeight.w800, color: fg, height: 1.2)),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) b = Opacity(opacity: .5, child: b);
    return wide ? SizedBox(width: double.infinity, child: b) : b;
  }
}

/// Underlined text button, like the prototype's « Effacer les filtres ».
class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap, this.size = 16});
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.tp.link;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(label,
            style: body(size, weight: FontWeight.w800, color: c, height: 1.3)
                .copyWith(decoration: TextDecoration.underline, decorationColor: c)),
      ),
    );
  }
}

/// A link that opens a web page in a new tab (a real <a> for the browser).
Widget webLink(BuildContext context, String url, String label, {double size = 14}) {
  final c = context.tp.link;
  return Link(
    uri: Uri.parse(url),
    target: LinkTarget.blank,
    builder: (context, follow) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: follow,
        child: Text(label,
            style: body(size, weight: FontWeight.w700, color: c, height: 1.55)
                .copyWith(decoration: TextDecoration.underline, decorationColor: c)),
      ),
    ),
  );
}

/// Filter chip: white pill, lagoon when pressed.
class TpChip extends StatelessWidget {
  const TpChip(this.label, {super.key, required this.pressed, required this.onTap});
  final String label;
  final bool pressed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final shape = StadiumBorder(side: BorderSide(color: pressed ? p.sea : p.line, width: 2));
    return Semantics(
      selected: pressed,
      button: true,
      child: Material(
        color: pressed ? p.sea : p.card,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15),
              child: Center(
                widthFactor: 1,
                child: Text(label,
                    style: body(16, weight: FontWeight.w700, color: pressed ? Colors.white : p.ink, height: 1.2)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Colour button: a filament dot and its name. Without onTap it is a plain label.
class DotButton extends StatelessWidget {
  const DotButton(this.colour, {super.key, this.label, this.pressed = false, this.onTap});
  final TpColour colour;
  final String? label;
  final bool pressed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final w = pressed ? 4.0 : 2.0;
    final shape = StadiumBorder(side: BorderSide(color: pressed ? p.sea : p.line, width: w));
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: 44 - 2 * (w - 2)),
      child: Padding(
        padding: EdgeInsets.only(left: 8 - (w - 2), right: 13 - (w - 2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Swatch(colour),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label ?? colour.name, style: body(16, weight: FontWeight.w700, color: p.ink, height: 1.25)),
          ),
        ]),
      ),
    );
    return Semantics(
      selected: onTap != null ? pressed : null,
      button: onTap != null,
      child: Material(
        color: p.card,
        shape: shape,
        child: onTap == null ? content : InkWell(onTap: onTap, customBorder: shape, child: content),
      ),
    );
  }
}

/// « Sur commande » / « Disponible » label.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.available});
  final bool available;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: available ? TP.okBg : p.card, borderRadius: BorderRadius.circular(999)),
      child: Text(available ? 'Disponible' : 'Sur commande',
          style: body(13, weight: FontWeight.w800, color: available ? Colors.white : p.muted, height: 1.5)),
    );
  }
}

/// Content band: page padding, centred, at most 1240 px wide.
class Band extends StatelessWidget {
  const Band({super.key, required this.child, this.color, this.top, this.bottom, this.border});
  final Widget child;
  final Color? color;
  final double? top, bottom;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    final v = bandPad(context);
    return Container(
      decoration: BoxDecoration(color: color, border: border),
      padding: EdgeInsets.fromLTRB(sidePad(context), top ?? v, sidePad(context), bottom ?? v),
      child: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: child),
      ),
    );
  }
}

/// Square (or 4:3) photo tile: the first photo of the model, with the
/// designer's credit; or a « Photo bientôt » tile with a line drawing.
class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.model,
    required this.catalogue,
    this.photo,
    this.overlay,
    this.galleryStyle = false,
    this.compact = false,
  });

  final Model model;
  final Catalogue catalogue;

  /// The photo to show; null means the model's first photo, if any.
  final Photo? photo;
  final Widget? overlay;
  final bool galleryStyle;

  /// Small thumbnail (basket): no credit, no « Photo bientôt » label.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final ph = photo ?? (model.photos.isEmpty ? null : model.photos.first);
    return LayoutBuilder(builder: (context, box) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final children = <Widget>[];
      if (ph != null) {
        final fit = model.photoFit == PhotoFit.contain ? BoxFit.contain : BoxFit.cover;
        final target = (math.max(box.maxWidth, box.maxHeight) * dpr * 1.4).round().clamp(200, 1600);
        children.add(NearViewport(
          child: Image(
            image: ResizeImage.resizeIfNeeded(target, null, NetworkImage(ph.url)),
            fit: fit,
            semanticLabel: model.name,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 250), child: child),
            errorBuilder: (context, e, s) => _blank(context, box, small: !galleryStyle),
          ),
        ));
        if (ph.preview && !compact) {
          children.add(Positioned(right: 6, bottom: 6, child: _credit('Aperçu 3D')));
        } else if (ph.fromDesigner && model.author.isNotEmpty && !compact) {
          children.add(Positioned(right: 6, bottom: 6, child: _credit('Photo : ${model.author}')));
        }
      } else {
        children.add(_blank(context, box, small: !galleryStyle));
      }
      if (overlay != null) children.add(Positioned(top: 8, left: 8, child: overlay!));
      return ColoredBox(color: p.tint, child: Stack(fit: StackFit.expand, children: children));
    });
  }

  Widget _credit(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .6), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: body(12, color: Colors.white, height: 1.5)),
      );

  Widget _blank(BuildContext context, BoxConstraints box, {required bool small}) {
    final p = context.tp;
    final w = box.maxWidth, h = box.maxHeight;
    final tone = toneOf(model, catalogue);
    final r = .34 * math.sqrt(math.pow(w / 2, 2) + math.pow(.54 * h, 2));
    final picSize = compact ? .64 * w : galleryStyle ? .38 * h : .46 * w;
    return Stack(fit: StackFit.expand, children: [
      CustomPaint(painter: _CirclePainter(Offset(w / 2, .46 * h), r, tone.withValues(alpha: .22))),
      Positioned(
        left: (w - picSize) / 2,
        top: (h - picSize) / 2 - (compact ? 0 : .04 * w),
        width: picSize,
        height: picSize,
        child: modelPic(context, model, catalogue, size: picSize),
      ),
      if (!compact)
        Positioned(
          bottom: 9,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(999)),
              child: Text('Photo bientôt', style: body(13, weight: FontWeight.w800, color: p.muted, height: 1.5)),
            ),
          ),
        ),
    ]);
  }
}

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.c, this.r, this.color);
  final Offset c;
  final double r;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(c, r, Paint()..color = color);

  @override
  bool shouldRepaint(_CirclePainter old) => old.c != c || old.r != r || old.color != color;
}

/// Builds [child] only once this spot comes near the screen, so photos
/// further down the page download when the customer scrolls to them.
class NearViewport extends StatefulWidget {
  const NearViewport({super.key, required this.child, this.margin = 500});
  final Widget child;

  /// How far below (or above) the screen to start loading, in pixels.
  final double margin;

  @override
  State<NearViewport> createState() => _NearViewportState();
}

class _NearViewportState extends State<NearViewport> {
  bool _near = false;
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_near) return;
    _position?.removeListener(_check);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(NearViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The page was rebuilt (filters, search…): this spot may have moved
    // onto the screen without any scrolling.
    if (!_near) WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_near || !mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.sizeOf(context).height;
    if (top < screen + widget.margin && top + box.size.height > -widget.margin) {
      _position?.removeListener(_check);
      _position = null;
      setState(() => _near = true);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _near ? widget.child : const SizedBox.expand();
}

/// Rounded dashed border, for the « no result » box.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, required this.color});
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _DashPainter(color), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(TP.radius)).deflate(1));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

OverlayEntry? _toastEntry;
Timer? _toastTimer;

void _hideToast() {
  _toastTimer?.cancel();
  _toastTimer = null;
  _toastEntry?.remove();
  _toastEntry = null;
}

/// Short message at the bottom of the screen, above any open sheet, with an
/// optional action (« Annuler », « Voir le panier »).
void toast(BuildContext context, String text, {String? action, VoidCallback? onAction}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final p = context.tp;
  _hideToast();
  final entry = OverlayEntry(builder: (ctx) {
    return Positioned(
      left: 12,
      right: 12,
      bottom: 18 + MediaQuery.paddingOf(ctx).bottom,
      child: Center(
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: p.ink,
            elevation: 6,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, action == null ? 20 : 10, 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(text,
                      textAlign: TextAlign.center, style: body(16, weight: FontWeight.w800, color: p.bg, height: 1.3)),
                ),
                if (action != null) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      _hideToast();
                      onAction?.call();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text(action,
                          style: body(16, weight: FontWeight.w800, color: TP.sun, height: 1.3)
                              .copyWith(decoration: TextDecoration.underline, decorationColor: TP.sun)),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  });
  _toastEntry = entry;
  overlay.insert(entry);
  _toastTimer = Timer(Duration(milliseconds: action == null ? 3500 : 6000), _hideToast);
}

Future<void> copyText(BuildContext context, String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) toast(context, 'Copié !');
  } catch (_) {
    if (context.mounted) toast(context, 'Copie impossible : sélectionnez le texte et copiez-le.');
  }
}

Future<void> openUrl(String url) async {
  final uri = Uri.parse(url);
  final sameTab = uri.scheme == 'sms' || uri.scheme == 'mailto';
  await launchUrl(uri, webOnlyWindowName: sameTab ? '_self' : '_blank');
}
