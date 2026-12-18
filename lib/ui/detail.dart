import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/catalogue.dart';
import 'basket_ui.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Rounded white sheet over a dimmed page, like the prototype's `<dialog>`.
class DialogShell extends StatelessWidget {
  const DialogShell({super.key, required this.heading, required this.child, this.maxWidth = 720, this.onBack});
  final String heading;
  final Widget child;
  final double maxWidth;

  /// Shows a « Retour » arrow before the heading (a step back inside the sheet).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final size = MediaQuery.sizeOf(context);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(maxWidth, size.width - 20),
            maxHeight: size.height - 20,
          ),
          child: Material(
            color: p.card,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 12, 12, 12, 8),
                child: Row(children: [
                  if (onBack != null) ...[
                    _RoundButton(label: 'Retour', onTap: onBack!, child: Icon(Icons.arrow_back, size: 22, color: p.ink)),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(heading, style: title(24, color: p.ink)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _RoundButton(
                    label: 'Fermer',
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Text('×', style: body(26, color: p.ink, height: 1)),
                  ),
                ]),
              ),
              Flexible(child: child),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 44px round button of the sheet's top bar (« Fermer », « Retour »).
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.label, required this.onTap, required this.child});
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: p.tint,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Route that shows a dialog page and keeps its own URL (#/modele/id).
PageRouteBuilder<void> dialogRoute(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<void>(
      settings: settings,
      opaque: false,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: const Color(0x99061E24),
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (context, a, b) => builder(context),
      transitionsBuilder: (context, a, b, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(a), child: child),
      ),
    );

// ------------------------------------------------------------------ detail

class DetailSheet extends StatefulWidget {
  const DetailSheet({super.key, required this.id});
  final String id;

  @override
  State<DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<DetailSheet> {
  final _gallery = PageController();
  String? _chosen;
  int _qty = 1;
  bool _init = false;

  @override
  void dispose() {
    _gallery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogueScope.of(context);
    final cat = state.catalogue;
    final p = context.tp;
    if (cat == null) {
      return DialogShell(
        heading: 'Terii Print',
        child: SizedBox(height: 200, child: Center(child: CircularProgressIndicator(color: p.sea))),
      );
    }
    final m = cat.byId(widget.id);
    if (m == null || !m.live) {
      return DialogShell(
        heading: 'Modèle introuvable',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Text('Ce modèle n’est plus en ligne. Découvrez les autres modèles du catalogue.',
              style: body(16, color: p.ink)),
        ),
      );
    }
    if (!_init) {
      _init = true;
      if (m.required.isEmpty && m.choice.length == 1) _chosen = m.choice.first;
    }
    return Title(
      title: '${m.name} – Terii Print',
      color: p.sea,
      child: DialogShell(
        heading: m.name,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: _content(context, cat, m),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Catalogue cat, Model m) {
    final p = context.tp;
    final photos = m.photos;
    final children = <Widget>[];

    // Gallery
    children.add(ClipRRect(
      borderRadius: BorderRadius.circular(TP.radius),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: photos.length <= 1
            ? PhotoTile(model: m, catalogue: cat, galleryStyle: true)
            : PageView(
                controller: _gallery,
                children: [
                  for (final ph in photos) PhotoTile(model: m, catalogue: cat, photo: ph, galleryStyle: true),
                ],
              ),
      ),
    ));
    if (photos.length > 1) {
      void go(int d) => _gallery.animateToPage(
            ((_gallery.page ?? 0).round() + d).clamp(0, photos.length - 1),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TpButton('‹', kind: BtnKind.soft, small: true, semanticLabel: 'Photo précédente', onTap: () => go(-1)),
          const SizedBox(width: 8),
          TpButton('›', kind: BtnKind.soft, small: true, semanticLabel: 'Photo suivante', onTap: () => go(1)),
        ]),
      ));
    }
    if (photos.any((ph) => ph.fromDesigner)) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('Photo du créateur du modèle. Votre objet est imprimé dans la couleur que vous choisissez.',
            style: body(14, color: p.muted)),
      ));
    }

    // Price and status
    children.add(Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Text(formatPrice(m.price), style: title(30, weight: FontWeight.w700, color: p.coral, height: 1.1)),
          StatusBadge(available: m.available),
        ],
      ),
    ));
    children.add(Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(m.description, style: body(16, color: p.ink)),
    ));

    // Colours
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(t, style: body(16, weight: FontWeight.w800, color: p.ink)),
        );
    if (m.required.isNotEmpty) {
      children.add(label(m.required.length > 1 ? '${m.required.length} couleurs :' : 'Couleur :'));
      children.add(Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in m.required)
            DotButton(cat.colour(c.colourId),
                label: cat.colour(c.colourId).name + (c.use == null ? '' : ' (${c.use})')),
        ]),
      ));
    }
    if (m.choice.isNotEmpty) {
      children.add(label(m.choice.length > 1
          ? (m.required.isNotEmpty ? 'Et une couleur au choix :' : 'Couleur au choix :')
          : 'Couleur :'));
      children.add(Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final id in m.choice)
            DotButton(
              cat.colour(id),
              pressed: m.choice.length > 1 && _chosen == id,
              onTap: m.choice.length > 1 ? () => setState(() => _chosen = id) : null,
            ),
        ]),
      ));
    }

    // Category (size and material are not shown to customers)
    TableRow row(String k, String v) => TableRow(children: [
          Padding(
            padding: const EdgeInsets.only(right: 14, bottom: 4),
            child: Text(k, style: body(15, weight: FontWeight.w700, color: p.muted)),
          ),
          Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(v, style: body(15, color: p.ink))),
        ]);
    children.add(Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Table(
        columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
        children: [
          row('Catégorie', cat.categoryLabel(m.category)),
        ],
      ),
    ));

    if (m.toy) {
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: p.warnBg, borderRadius: BorderRadius.circular(12)),
        child: Text('Ne convient pas aux enfants de moins de 3\u00A0ans',
            style: body(14, weight: FontWeight.w800, color: p.warn)),
      ));
    }

    children.add(_orderArea(context, cat, m));
    children.add(_credit(context, m));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  Widget _orderArea(BuildContext context, Catalogue cat, Model m) {
    final p = context.tp;
    final note = body(14, color: p.muted);
    final basket = BasketScope.of(context);
    final nav = Navigator.of(context);
    final needColour = m.choice.length > 1 && _chosen == null;
    final inBasket = basket.quantityOf(m.id);

    void add() {
      if (needColour) {
        toast(context, 'Choisissez d’abord une couleur.');
        return;
      }
      basket.add(m.id, m.choice.isEmpty ? null : _chosen, _qty);
      final n = _qty;
      setState(() => _qty = 1);
      toast(context, n > 1 ? '$n ajoutés au panier' : 'Ajouté au panier',
          action: 'Voir le panier', onAction: () => openBasket(nav));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        QtyStepper(value: _qty, onChanged: (v) => setState(() => _qty = v)),
        const SizedBox(width: 12),
        Expanded(child: TpButton('Ajouter au panier', wide: true, onTap: add)),
      ]),
      if (needColour)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Choisissez d’abord une couleur ci-dessus.', style: note),
        ),
      if (inBasket > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Déjà dans votre panier : $inBasket', style: body(14, weight: FontWeight.w700, color: p.ink)),
            TextLink('Voir le panier', size: 14, onTap: () => openBasket(nav)),
          ]),
        ),
    ]);
  }

  Widget _credit(BuildContext context, Model m) {
    final p = context.tp;
    final st = body(14, color: p.muted);
    final url = safeUrl(m.url);
    final lic = safeUrl(m.licenceUrl);
    final attr = m.attribution.trim();
    final attrUrl = safeUrl(attr);
    // Links sit inside the sentence, so lines wrap like normal text.
    InlineSpan link(String u, String label) =>
        WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: webLink(context, u, label));
    Widget line(List<InlineSpan> parts) => Text.rich(TextSpan(style: st, children: parts));
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        line([
          TextSpan(text: 'Modèle original : « ${m.originalTitle} » par ${m.author}'),
          if (url != null) ...[
            const TextSpan(text: ', '),
            link(url, 'voir sur ${m.site.isEmpty ? 'le site de l’auteur' : m.site}'),
          ],
        ]),
        line([
          const TextSpan(text: 'Licence : '),
          if (lic != null) link(lic, m.licenceName) else TextSpan(text: m.licenceName),
        ]),
        if (attr.isNotEmpty)
          line([
            if (attrUrl != null) ...[
              const TextSpan(text: 'Attribution : '),
              link(attrUrl, attrUrl.replaceFirst('https://', '')),
            ] else
              TextSpan(text: attr),
          ]),
        line([
          TextSpan(
            text: 'Modifications : ${m.changes.isEmpty ? 'aucune' : m.changes + (m.licence == 'cc-by-sa' ? ' (même licence CC BY-SA)' : '')}',
          ),
        ]),
      ]),
    );
  }
}

/// Link that opens the shop's messaging app with the order already written.
String contactLink(Settings s, String msg) {
  final v = s.contactValue.trim();
  final e = Uri.encodeComponent(msg);
  if (v.isEmpty) return '';
  switch (s.contactType) {
    case 'whatsapp':
      return 'https://wa.me/${v.replaceAll(RegExp(r'[^0-9]'), '')}?text=$e';
    case 'messenger':
      final id = v.replaceFirst(RegExp(r'^@'), '').replaceFirst(RegExp(r'^https?://(www\.)?(m\.me|facebook\.com)/', caseSensitive: false), '');
      return 'https://m.me/${Uri.encodeComponent(id)}?text=$e';
    case 'instagram':
      return 'https://ig.me/m/${Uri.encodeComponent(v.replaceFirst(RegExp(r'^@'), ''))}';
    case 'phone':
      return 'sms:${v.replaceAll(RegExp(r'[^0-9+]'), '')}?&body=$e';
    case 'email':
      return 'mailto:$v?subject=${Uri.encodeComponent('Commande Terii Print')}&body=$e';
  }
  return '';
}

/// Order message to copy or send, when « Commander » can't open an app directly.
Future<void> showOrderDialog(BuildContext context, Settings s, String msg) {
  return Navigator.of(context).push(dialogRoute(
    const RouteSettings(),
    (context) => _OrderSheet(settings: s, message: msg),
  ));
}

class _OrderSheet extends StatefulWidget {
  const _OrderSheet({required this.settings, required this.message});
  final Settings settings;
  final String message;

  @override
  State<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends State<_OrderSheet> {
  late final _text = TextEditingController(text: widget.message);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final s = widget.settings;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: p.line, width: 2),
    );
    return DialogShell(
      heading: 'Commander',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Votre message est prêt, vous pouvez le modifier :', style: body(16, color: p.ink)),
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 14,
            style: body(16, color: p.ink, height: 1.4),
            decoration: InputDecoration(
              filled: true,
              fillColor: p.bg,
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(borderSide: const BorderSide(color: TP.sun, width: 3)),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.spaceBetween, children: [
            TpButton('Copier le message', kind: BtnKind.soft, onTap: () => copyText(context, _text.text)),
            if (s.contactSet && contactLink(s, '').isNotEmpty)
              TpButton('Envoyer par ${contactTypes[s.contactType]}',
                  onTap: () => openUrl(contactLink(s, _text.text))),
          ]),
          const SizedBox(height: 12),
          Text(
            s.contactSet
                ? 'Envoyez-le à Terii Print, ${contactTypes[s.contactType]} : ${s.contactValue}.'
                : 'Envoyez-le à Terii Print : [coordonnées à compléter].',
            style: body(14, color: p.muted),
          ),
        ]),
      ),
    );
  }
}
