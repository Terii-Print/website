import 'package:material_ui/material_ui.dart';

import '../data/basket.dart';
import '../data/catalogue.dart';
import 'detail.dart';
import 'pics.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class BasketScope extends InheritedNotifier<Basket> {
  const BasketScope({super.key, required Basket basket, required super.child}) : super(notifier: basket);

  static Basket of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BasketScope>()!.notifier!;
}

/// Opens the basket over the catalogue, closing any model page first.
void openBasket(NavigatorState nav) {
  nav.popUntil((r) => r.isFirst);
  nav.pushNamed('/panier');
}

/// Sends the order: opens the messaging app with the message written, or
/// shows the message to copy when no contact channel is set.
void sendOrder(BuildContext context, Settings s, String msg) {
  final href = s.contactSet ? contactLink(s, msg) : '';
  if (href.startsWith('https:')) {
    if (s.contactType == 'instagram') copyText(context, msg);
    openUrl(href);
  } else {
    showOrderDialog(context, s, msg);
  }
}

/// « Panier » button of the header, with the number of items.
class BasketButton extends StatelessWidget {
  const BasketButton({super.key});

  @override
  Widget build(BuildContext context) {
    final n = BasketScope.of(context).count;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    const shape = StadiumBorder(side: BorderSide(color: Colors.white, width: 2));
    return Semantics(
      button: true,
      label: n == 0 ? 'Panier, vide' : 'Panier, $n article${n > 1 ? 's' : ''}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          hoverColor: Colors.white.withValues(alpha: .1),
          onTap: () => openBasket(Navigator.of(context)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: EdgeInsets.only(left: 12, right: n > 0 ? 6 : 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shopping_basket_outlined, color: Colors.white, size: 22),
                  if (!narrow) ...[
                    const SizedBox(width: 7),
                    Text(
                      'Panier',
                      style: body(15, weight: FontWeight.w800, color: Colors.white, height: 1.2),
                    ),
                  ],
                  if (n > 0) ...[
                    const SizedBox(width: 7),
                    Container(
                      constraints: const BoxConstraints(minWidth: 26),
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: TP.sun, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        '$n',
                        style: body(14, weight: FontWeight.w800, color: const Color(0xFF10252C), height: 1),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// − 2 + control.
class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged, this.min = 1, this.label = ''});
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    Widget btn(String t, String semantic, bool enabled, int to) => Semantics(
      button: true,
      enabled: enabled,
      label: semantic,
      excludeSemantics: true,
      child: Material(
        color: p.tint,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? () => onChanged(to) : null,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Text(
                t,
                style: body(
                  24,
                  weight: FontWeight.w700,
                  color: enabled ? p.ink : p.muted.withValues(alpha: .4),
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn('−', 'Un de moins$label', value > min, value - 1),
        SizedBox(
          width: 40,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            semanticsLabel: 'Quantité : $value',
            style: title(20, weight: FontWeight.w700, color: p.ink, height: 1),
          ),
        ),
        btn('+', 'Un de plus$label', value < Basket.maxQty, value + 1),
      ],
    );
  }
}

/// The basket, over the catalogue (#/panier).
class BasketSheet extends StatelessWidget {
  const BasketSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final cat = CatalogueScope.of(context).catalogue;
    final basket = BasketScope.of(context);
    if (cat == null) {
      return DialogShell(
        heading: 'Votre panier',
        child: SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator(color: p.sea)),
        ),
      );
    }
    final note = body(14, color: p.muted);
    final lines = basket.lines.where((l) => cat.byId(l.modelId) != null).toList();
    final children = <Widget>[];

    if (lines.isEmpty) {
      children.addAll([
        Text('Votre panier est vide.', style: body(16, color: p.ink)),
        const SizedBox(height: 6),
        Text('Ouvrez un modèle, choisissez sa couleur, puis « Ajouter au panier ».', style: note),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: TpButton('Voir les modèles', onTap: () => Navigator.of(context).maybePop()),
        ),
      ]);
    } else {
      for (final l in lines) {
        children.add(_LineTile(line: l, catalogue: cat, basket: basket));
      }
      children.add(
        Container(
          padding: const EdgeInsets.only(top: 14),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Total (${basket.count} article${basket.count > 1 ? 's' : ''})',
                  style: body(17, weight: FontWeight.w800, color: p.ink),
                ),
              ),
              Text(
                formatPrice(basket.total(cat)),
                style: title(28, weight: FontWeight.w700, color: p.coral, height: 1.1),
              ),
            ],
          ),
        ),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            'Pas de paiement en ligne : après votre message, on vous confirme le délai, '
            'puis on convient du retrait ou de la livraison.',
            style: note,
          ),
        ),
      );
      if (lines.any((l) => cat.byId(l.modelId)!.toy)) {
        children.add(
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: p.warnBg, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'Certains objets ne conviennent pas aux enfants de moins de 3 ans',
              style: body(14, weight: FontWeight.w800, color: p.warn),
            ),
          ),
        );
      }
      final s = cat.settings;
      final direct = s.contactSet && contactLink(s, '').startsWith('https:');
      children.add(
        TpButton('Envoyer la commande', wide: true, onTap: () => sendOrder(context, s, basket.message(cat))),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (direct) Text('Ouvre ${contactTypes[s.contactType]} avec votre commande déjà écrite.', style: note),
              if (direct) TextLink('Copier le message', size: 14, onTap: () => copyText(context, basket.message(cat))),
              TextLink(
                'Vider le panier',
                size: 14,
                onTap: () {
                  final saved = basket.lines.map((l) => BasketLine(l.modelId, l.colourId, l.qty)).toList();
                  basket.clear();
                  toast(
                    context,
                    'Panier vidé',
                    action: 'Annuler',
                    onAction: () {
                      for (final l in saved) {
                        basket.add(l.modelId, l.colourId, l.qty);
                      }
                    },
                  );
                },
              ),
            ],
          ),
        ),
      );
    }

    return Title(
      title: 'Panier – Terii Print',
      color: p.sea,
      child: DialogShell(
        heading: 'Votre panier',
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.catalogue, required this.basket});
  final BasketLine line;
  final Catalogue catalogue;
  final Basket basket;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final m = catalogue.byId(line.modelId)!;
    final colourIds = line.colourId != null ? [line.colourId!] : m.required.map((c) => c.colourId).toList();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 64,
              height: 64,
              child: PhotoTile(model: m, catalogue: catalogue, compact: true),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  m.name,
                  style: body(16, weight: FontWeight.w800, color: p.ink, height: 1.3),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final id in colourIds) Swatch(catalogue.colour(id), size: 16),
                    Text(Basket.colourText(catalogue, m, line.colourId), style: body(14, color: p.muted, height: 1.3)),
                    Text('· ${formatPrice(m.price)} l’unité', style: body(14, color: p.muted, height: 1.3)),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QtyStepper(value: line.qty, label: ', ${m.name}', onChanged: (v) => basket.setQty(line, v)),
                        const SizedBox(width: 10),
                        TextLink('Retirer', size: 14, onTap: () => basket.remove(line)),
                      ],
                    ),
                    Text(
                      formatPrice(m.price * line.qty),
                      style: title(18, weight: FontWeight.w700, color: p.coral, height: 1.2),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
