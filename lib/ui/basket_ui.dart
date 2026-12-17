import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/basket.dart';
import '../data/catalogue.dart';
import '../data/order_api.dart';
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
class BasketSheet extends StatefulWidget {
  const BasketSheet({super.key});

  @override
  State<BasketSheet> createState() => _BasketSheetState();
}

class _BasketSheetState extends State<BasketSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _emailFocus = FocusNode();
  bool _init = false;

  /// Errors show once the customer has tried to send.
  bool _tried = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      final c = BasketScope.of(context).customer;
      _name.text = c.name;
      _phone.text = c.phone;
      _email.text = c.email;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email]) {
      c.dispose();
    }
    for (final f in [_nameFocus, _phoneFocus, _emailFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  /// The order message with the contact details, or null (and the errors
  /// shown) while a detail is missing or wrong.
  String? _checkedMessage(Catalogue cat, Basket basket) {
    final c = basket.customer
      ..name = _name.text
      ..phone = _phone.text
      ..email = _email.text;
    if (!c.isComplete) {
      setState(() => _tried = true);
      (Customer.nameError(c.name) != null
              ? _nameFocus
              : Customer.phoneError(c.phone) != null
                  ? _phoneFocus
                  : _emailFocus)
          .requestFocus();
      toast(context, 'Complétez vos coordonnées pour envoyer la commande.');
      return null;
    }
    TextInput.finishAutofillContext();
    return basket.message(cat, c);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final cat = CatalogueScope.of(context).catalogue;
    final basket = BasketScope.of(context);
    if (cat == null) {
      return DialogShell(
        heading: 'Votre panier',
        child: SizedBox(height: 200, child: Center(child: CircularProgressIndicator(color: p.sea))),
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
      children.add(Container(
        padding: const EdgeInsets.only(top: 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
        child: Row(children: [
          Expanded(
            child: Text('Total (${basket.count} article${basket.count > 1 ? 's' : ''})',
                style: body(17, weight: FontWeight.w800, color: p.ink)),
          ),
          Text(formatPrice(basket.total(cat)), style: title(28, weight: FontWeight.w700, color: p.coral, height: 1.1)),
        ]),
      ));
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Text(
          'Pas de paiement en ligne : après votre message, on vous confirme le délai, '
          'puis on convient du retrait ou de la livraison.',
          style: note,
        ),
      ));
      if (lines.any((l) => cat.byId(l.modelId)!.toy)) {
        children.add(Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.warnBg, borderRadius: BorderRadius.circular(12)),
          child: Text('Certains objets ne conviennent pas aux enfants de moins de 3\u00A0ans',
              style: body(14, weight: FontWeight.w800, color: p.warn)),
        ));
      }
      children.add(_contactForm(context, basket.customer));

      final s = cat.settings;
      final byEmail = s.ordersByEmail;
      final direct = !byEmail && s.contactSet && contactLink(s, '').startsWith('https:');
      children.add(TpButton(byEmail ? 'Valider la commande' : 'Envoyer la commande', wide: true, onTap: () {
        final msg = _checkedMessage(cat, basket);
        if (msg == null) return;
        if (byEmail) {
          Navigator.of(context).push(dialogRoute(const RouteSettings(), (_) => const OrderConfirmSheet()));
        } else {
          sendOrder(context, s, msg);
        }
      }));
      children.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (direct) Text('Ouvre ${contactTypes[s.contactType]} avec votre commande déjà écrite.', style: note),
          if (direct)
            TextLink('Copier le message', size: 14, onTap: () {
              final msg = _checkedMessage(cat, basket);
              if (msg != null) copyText(context, msg);
            }),
          TextLink('Vider le panier', size: 14, onTap: () {
            final saved = basket.lines.map((l) => BasketLine(l.modelId, l.colourId, l.qty)).toList();
            basket.clear();
            toast(context, 'Panier vidé', action: 'Annuler', onAction: () {
              for (final l in saved) {
                basket.add(l.modelId, l.colourId, l.qty);
              }
            });
          }),
        ]),
      ));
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

  /// Full name, phone and e-mail: required before the order can be sent.
  Widget _contactForm(BuildContext context, Customer c) {
    final p = context.tp;
    Widget field({
      required String label,
      required TextEditingController controller,
      required FocusNode focus,
      required String? Function(String) check,
      required void Function(String) save,
      required TextInputType type,
      required List<String> autofill,
      required String hint,
      FocusNode? next,
      TextCapitalization caps = TextCapitalization.none,
    }) {
      OutlineInputBorder line(Color c, double w) =>
          OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c, width: w));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(label, style: body(14, weight: FontWeight.w800, color: p.muted)),
        ),
        TextField(
          controller: controller,
          focusNode: focus,
          keyboardType: type,
          autofillHints: autofill,
          textCapitalization: caps,
          autocorrect: false,
          textInputAction: next == null ? TextInputAction.done : TextInputAction.next,
          onSubmitted: (_) => next?.requestFocus(),
          onChanged: (v) {
            save(v);
            if (_tried) setState(() {});
          },
          style: body(16, color: p.ink, height: 1.3),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: p.bg,
            hintText: hint,
            hintStyle: body(16, color: p.muted.withValues(alpha: .7), height: 1.3),
            errorText: _tried ? check(controller.text) : null,
            errorMaxLines: 3,
            errorStyle: body(13, weight: FontWeight.w700, color: p.bad, height: 1.3),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: line(p.line, 2),
            enabledBorder: line(p.line, 2),
            focusedBorder: line(TP.sun, 3),
            errorBorder: line(p.bad, 2),
            focusedErrorBorder: line(p.bad, 3),
          ),
        ),
      ]);
    }

    final phone = field(
      label: 'Téléphone',
      controller: _phone,
      focus: _phoneFocus,
      next: _emailFocus,
      check: Customer.phoneError,
      save: (v) => c.phone = v,
      type: TextInputType.phone,
      autofill: const [AutofillHints.telephoneNumber],
      hint: '87 12 34 56',
    );
    final email = field(
      label: 'E-mail',
      controller: _email,
      focus: _emailFocus,
      check: Customer.emailError,
      save: (v) => c.email = v,
      type: TextInputType.emailAddress,
      autofill: const [AutofillHints.email],
      hint: 'nom@exemple.pf',
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(14)),
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Vos coordonnées', style: body(17, weight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 2),
          Text(
            'Obligatoires, pour que l’on puisse vous recontacter. Elles servent uniquement à traiter '
            'votre commande et ne sont pas enregistrées sur ce site.',
            style: body(14, color: p.muted),
          ),
          const SizedBox(height: 12),
          field(
            label: 'Prénom et nom',
            controller: _name,
            focus: _nameFocus,
            next: _phoneFocus,
            check: Customer.nameError,
            save: (v) => c.name = v,
            type: TextInputType.name,
            autofill: const [AutofillHints.name],
            hint: 'Prénom Nom',
            caps: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth < 460
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [phone, const SizedBox(height: 10), email])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: phone),
                    const SizedBox(width: 12),
                    Expanded(child: email),
                  ]),
          ),
        ]),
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

/// Last step when orders are e-mailed: the customer checks the order and
/// sends it. The service e-mails it to the shop, then sends the customer an
/// acknowledgement of receipt; the shop confirms the order itself later.
/// If it fails, the order can still go by message.
class OrderConfirmSheet extends StatefulWidget {
  const OrderConfirmSheet({super.key});

  @override
  State<OrderConfirmSheet> createState() => _OrderConfirmSheetState();
}

class _OrderConfirmSheetState extends State<OrderConfirmSheet> {
  bool _sending = false;
  OrderResult? _result;

  Future<void> _confirm(Catalogue cat, Basket basket) async {
    setState(() {
      _sending = true;
      _result = null;
    });
    final r = await submitOrder(cat.settings.orderEndpoint, basket, basket.customer);
    if (!mounted) return;
    if (r.ok) basket.clear();
    setState(() {
      _sending = false;
      _result = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final cat = CatalogueScope.of(context).catalogue;
    final basket = BasketScope.of(context);
    if (cat == null) {
      return DialogShell(
        heading: 'Vérifier la commande',
        child: SizedBox(height: 200, child: Center(child: CircularProgressIndicator(color: p.sea))),
      );
    }
    final who = basket.customer;
    final note = body(14, color: p.muted);
    final r = _result;

    if (r != null && r.ok) {
      final first = who.name.trim().split(RegExp(r'\s+')).first;
      return DialogShell(
        heading: 'Commande envoyée',
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Māuruuru $first !', style: title(26, weight: FontWeight.w700, color: p.sea)),
            const SizedBox(height: 10),
            Text.rich(TextSpan(style: body(16, color: p.ink), children: [
              const TextSpan(text: 'Votre commande n° '),
              TextSpan(text: r.order, style: const TextStyle(fontWeight: FontWeight.w800)),
              const TextSpan(text: ' est bien arrivée chez Terii Print.'),
            ])),
            const SizedBox(height: 10),
            Text(
              r.test
                  ? 'Mode test : aucun e-mail n’a été envoyé (le service de commande est en test).'
                  : r.receipt
                  ? 'Un accusé de réception vient de partir à ${who.email.trim()}. '
                      'Pensez à regarder dans les courriers indésirables.'
                  : 'L’accusé de réception n’a pas pu partir : notez votre numéro de commande.',
              style: note,
            ),
            const SizedBox(height: 8),
            Text('Ce n’est pas encore une confirmation : Terii Print vérifie votre commande, puis vous la '
                'confirme avec le délai, et on convient du retrait ou de la livraison. Pas de paiement en ligne.',
                style: note),
            const SizedBox(height: 18),
            TpButton('Fermer', wide: true, onTap: () => Navigator.of(context).popUntil((route) => route.isFirst)),
          ]),
        ),
      );
    }

    final lines = basket.lines.where((l) => cat.byId(l.modelId) != null).toList();
    final children = <Widget>[
      Text('Vérifiez votre commande avant de l’envoyer.', style: body(16, color: p.ink)),
      const SizedBox(height: 8),
    ];
    for (final l in lines) {
      final m = cat.byId(l.modelId)!;
      final c = Basket.colourText(cat, m, l.colourId);
      children.add(Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${l.qty} × ${m.name}', style: body(15, weight: FontWeight.w700, color: p.ink, height: 1.35)),
              if (c.isNotEmpty) TextSpan(text: '  $c', style: body(14, color: p.muted, height: 1.35)),
            ])),
          ),
          const SizedBox(width: 10),
          Text(formatPrice(m.price * l.qty), style: body(15, weight: FontWeight.w700, color: p.ink, height: 1.35)),
        ]),
      ));
    }
    children.addAll([
      Container(
        padding: const EdgeInsets.only(top: 10),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.ink, width: 2))),
        child: Row(children: [
          Expanded(child: Text('Total', style: body(17, weight: FontWeight.w800, color: p.ink))),
          Text(formatPrice(basket.total(cat)), style: title(24, weight: FontWeight.w700, color: p.coral, height: 1.1)),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(who.name.trim(), style: body(16, weight: FontWeight.w800, color: p.ink, height: 1.4)),
          Text(who.phone.trim(), style: body(15, color: p.ink, height: 1.4)),
          Text(who.email.trim(), style: body(15, color: p.ink, height: 1.4)),
        ]),
      ),
      const SizedBox(height: 12),
      if (r != null && !r.ok)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.badBg, borderRadius: BorderRadius.circular(12)),
          child: Text('${r.message} Réessayez, ou envoyez votre commande par message.',
              style: body(14, weight: FontWeight.w700, color: p.bad)),
        ),
      Text(
        'Votre commande part chez Terii Print, puis vous recevez un accusé de réception à '
        '${who.email.trim()}. Terii Print vous confirme ensuite la commande. Pas de paiement en ligne.',
        style: note,
      ),
      const SizedBox(height: 12),
      TpButton(
        _sending ? 'Envoi en cours…' : 'Envoyer la commande',
        wide: true,
        onTap: _sending || lines.isEmpty ? null : () => _confirm(cat, basket),
      ),
      if (r != null && !r.ok) ...[
        const SizedBox(height: 8),
        TpButton('Envoyer par message',
            kind: BtnKind.soft, wide: true, onTap: () => sendOrder(context, cat.settings, basket.message(cat, who))),
      ],
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: TextLink('Modifier ma commande', size: 14, onTap: () => Navigator.of(context).maybePop()),
      ),
    ]);

    return DialogShell(
      heading: 'Vérifier la commande',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}
