import 'dart:convert';

import 'package:http/http.dart' as http;

import 'basket.dart';

/// Answer of the order e-mail service.
class OrderResult {
  const OrderResult.sent({required this.order, required this.total, required this.receipt, this.test = false})
      : ok = true,
        message = null;
  const OrderResult.failed(this.message)
      : ok = false,
        order = null,
        total = null,
        receipt = false,
        test = false;

  final bool ok;

  /// Order number, e.g. TP-261215-K7QM.
  final String? order;
  final int? total;

  /// The confirmation e-mail reached the customer's address.
  final bool receipt;

  /// The service is in test mode (DRY_RUN): nothing was e-mailed.
  final bool test;
  final String? message;
}

/// Sends the confirmed order to the e-mail service (server/order-mailer),
/// which e-mails it to the shop and a confirmation to the customer.
Future<OrderResult> submitOrder(String endpoint, Basket basket, Customer who) async {
  try {
    final r = await http
        .post(
          Uri.parse(endpoint),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(basket.orderPayload(who)),
        )
        .timeout(const Duration(seconds: 25));
    final data = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode == 200 && data is Map && data['ok'] == true) {
      return OrderResult.sent(
        order: '${data['order']}',
        total: (data['total'] as num?)?.toInt(),
        receipt: data['receipt'] == true,
        test: data['dryRun'] == true,
      );
    }
    final msg = data is Map ? data['message'] : null;
    return OrderResult.failed(msg is String && msg.isNotEmpty ? msg : 'Erreur ${r.statusCode}.');
  } catch (_) {
    return const OrderResult.failed('Le service de commande ne répond pas. Vérifiez votre connexion.');
  }
}
