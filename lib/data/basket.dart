import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'catalogue.dart';

/// One line of the basket: a model, the colour the customer chose (for
/// single-colour prints), and how many.
class BasketLine {
  BasketLine(this.modelId, this.colourId, this.qty);
  final String modelId;

  /// Chosen colour; null for multicolour prints, whose colours are fixed.
  final String? colourId;
  int qty;

  Map<String, Object?> toJson() => {'id': modelId, if (colourId != null) 'c': colourId, 'q': qty};
}

/// Where the basket is kept between visits (the browser's local storage).
abstract class BasketStore {
  String? read();
  void write(String data);
}

/// The customer's basket. It lives in their browser only: the order is sent
/// as one message, there is no payment and nothing is stored on a server.
class Basket extends ChangeNotifier {
  Basket({this.store}) {
    _load();
  }

  static const maxQty = 20;
  final BasketStore? store;
  final List<BasketLine> _lines = [];

  /// Contact details typed at checkout, kept for this visit only.
  final customer = Customer();

  List<BasketLine> get lines => List.unmodifiable(_lines);
  bool get isEmpty => _lines.isEmpty;

  /// Number of items, quantities included.
  int get count => _lines.fold(0, (s, l) => s + l.qty);

  BasketLine? _find(String modelId, String? colourId) {
    for (final l in _lines) {
      if (l.modelId == modelId && l.colourId == colourId) return l;
    }
    return null;
  }

  int quantityOf(String modelId) => _lines.where((l) => l.modelId == modelId).fold(0, (s, l) => s + l.qty);

  /// Adds [qty] items; the same model in the same colour goes on one line.
  void add(String modelId, String? colourId, [int qty = 1]) {
    final line = _find(modelId, colourId);
    if (line == null) {
      _lines.add(BasketLine(modelId, colourId, qty.clamp(1, maxQty)));
    } else {
      line.qty = (line.qty + qty).clamp(1, maxQty);
    }
    _changed();
  }

  void setQty(BasketLine line, int qty) {
    if (!_lines.contains(line)) return;
    if (qty <= 0) {
      _lines.remove(line);
    } else {
      line.qty = qty.clamp(1, maxQty);
    }
    _changed();
  }

  void remove(BasketLine line) {
    _lines.remove(line);
    _changed();
  }

  void clear() {
    _lines.clear();
    _changed();
  }

  /// Drops lines whose model is no longer online, or whose colour is no
  /// longer offered, after the catalogue changed.
  void prune(Catalogue cat) {
    final before = _lines.length;
    _lines.removeWhere((l) {
      final m = cat.byId(l.modelId);
      if (m == null || !m.live) return true;
      return l.colourId == null ? m.choice.isNotEmpty : !m.choice.contains(l.colourId);
    });
    if (_lines.length != before) _changed();
  }

  /// Total in frs, from today's prices in the catalogue.
  int total(Catalogue cat) => _lines.fold(0, (s, l) => s + (cat.byId(l.modelId)?.price ?? 0) * l.qty);

  /// The colour as the customer will read it: the chosen one, or the
  /// colours of a multicolour print.
  static String colourText(Catalogue cat, Model m, String? colourId) {
    if (colourId != null) return cat.colour(colourId).name;
    return m.required.map((c) => cat.colour(c.colourId).name).join(' + ');
  }

  /// The order, ready to send by WhatsApp, Messenger, SMS or e-mail, with
  /// the customer's contact details when given.
  String message(Catalogue cat, [Customer? who]) {
    String price(int n) => formatPrice(n).replaceAll('\u00A0', ' ');
    final b = StringBuffer('Ia ora na Terii Print ! Je voudrais commander :\n');
    for (final l in _lines) {
      final m = cat.byId(l.modelId);
      if (m == null) continue;
      final c = colourText(cat, m, l.colourId);
      b.write('- ${l.qty} × ${m.name}${c.isEmpty ? '' : ' (couleur : $c)'} : ${price(m.price * l.qty)}\n');
    }
    if (who == null) {
      b.write('Total : ${price(total(cat))}. Merci !');
    } else {
      b.write('Total : ${price(total(cat))}.\n\n');
      b.write('Nom : ${who.name.trim()}\n');
      b.write('Téléphone : ${who.phone.trim()}\n');
      b.write('E-mail : ${who.email.trim()}\n\n');
      b.write('Merci !');
    }
    return b.toString();
  }

  /// What the site sends to the order e-mail service. Prices aren't sent:
  /// the service reads them from the published catalogue.
  Map<String, Object?> orderPayload(Customer who) => {
        'version': 1,
        'website': '',
        'customer': {'name': who.name.trim(), 'phone': who.phone.trim(), 'email': who.email.trim()},
        'items': [
          for (final l in _lines) {'id': l.modelId, 'colour': l.colourId, 'qty': l.qty},
        ],
      };

  void _changed() {
    try {
      store?.write(jsonEncode(_lines.map((l) => l.toJson()).toList()));
    } catch (_) {
      // Storage full or blocked: the basket still works for this visit.
    }
    notifyListeners();
  }

  void _load() {
    try {
      final raw = store?.read();
      if (raw == null || raw.isEmpty) return;
      for (final e in jsonDecode(raw) as List) {
        final m = e as Map<String, dynamic>;
        final id = m['id'];
        final q = m['q'];
        if (id is String && q is int && q > 0) {
          _lines.add(BasketLine(id, m['c'] as String?, q.clamp(1, maxQty)));
        }
      }
    } catch (_) {
      _lines.clear();
    }
  }
}

/// The customer's contact details, required at checkout. They only go into
/// the message the customer sends: the site never stores or sends them.
class Customer {
  String name = '';
  String phone = '';
  String email = '';

  bool get isComplete => nameError(name) == null && phoneError(phone) == null && emailError(email) == null;

  /// First name and last name, in letters (no digits or links).
  static String? nameError(String v) {
    final t = v.trim();
    final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length < 2 || t.length < 3) return 'Indiquez votre prénom et votre nom.';
    final letters = RegExp(r"^[\p{L}][\p{L}\p{M}'’.\-]*(\s+[\p{L}][\p{L}\p{M}'’.\-]*)+$", unicode: true);
    return letters.hasMatch(t) ? null : 'Votre nom ne doit contenir que des lettres.';
  }

  /// 8 digits in French Polynesia (87 12 34 56, 40 12 34 56), or an
  /// international number starting with + or 00.
  static String? phoneError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Indiquez votre numéro de téléphone.';
    if (!RegExp(r'^[+0-9][0-9 .()-]*$').hasMatch(t)) return 'Numéro invalide : chiffres uniquement.';
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
    final intl = t.startsWith('+') || t.startsWith('00');
    final ok = intl ? digits.length >= 8 && digits.length <= 15 : digits.length == 8;
    return ok ? null : 'Numéro incomplet : 8 chiffres (87\u00A012\u00A034\u00A056), ou +33… depuis l’étranger.';
  }

  static String? emailError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Indiquez votre adresse e-mail.';
    return RegExp(r'^[^\s@]+@[^\s@]+\.[A-Za-z]{2,}$').hasMatch(t) ? null : 'Adresse e-mail invalide (ex. nom@exemple.pf).';
  }
}
