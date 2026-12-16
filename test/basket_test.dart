import 'package:flutter_test/flutter_test.dart';
import 'package:teriiprint_site/data/basket.dart';
import 'package:teriiprint_site/data/catalogue.dart';

class MemoryStore implements BasketStore {
  String? data;
  @override
  String? read() => data;
  @override
  void write(String d) => data = d;
}

Catalogue catalogue({String rexVisible = 'yes'}) {
  const head = 'id,visible,name,description,category,price,colours_required,colours_choice,'
      'original_title,author,site,url,licence,makes\n';
  return Catalogue.parse(
    modelsCsv: '${head}rex,$rexVisible,T-rex articulé,T,animaux,1000,,vert; orange,Rex,DrLex,P,https://x.org/1,cc-by,9\n'
        'ananas,yes,Porte-clés ananas,T,animaux,800,jaune (fruit); vert (couronne),,A,Stef,P,https://x.org/2,cc-by,7\n',
    coloursCsv: 'id,name,hex\nvert,Vert,#2f9e57\norange,Orange,#f57c1f\njaune,Jaune,#f7c51e\n',
    categoriesCsv: 'id,label\nanimaux,Animaux\n',
  );
}

void main() {
  test('same model and colour go on one line; other colours on their own', () {
    final b = Basket();
    b.add('rex', 'vert');
    b.add('rex', 'vert', 2);
    b.add('rex', 'orange');
    expect(b.lines.length, 2);
    expect(b.count, 4);
    expect(b.quantityOf('rex'), 4);
  });

  test('quantities stay between 1 and 20; 0 removes the line', () {
    final b = Basket();
    b.add('rex', 'vert', 50);
    expect(b.lines.single.qty, Basket.maxQty);
    b.setQty(b.lines.single, 0);
    expect(b.isEmpty, isTrue);
  });

  test('total and message use the catalogue prices and colours', () {
    final cat = catalogue();
    final b = Basket()
      ..add('rex', 'orange', 2)
      ..add('ananas', null);
    expect(b.total(cat), 2800);
    final msg = b.message(cat);
    expect(msg, contains('- 2 × T-rex articulé (couleur : Orange) : 2 000 frs'));
    expect(msg, contains('- 1 × Porte-clés ananas (couleur : Jaune + Vert) : 800 frs'));
    expect(msg, contains('Total : 2 800 frs'));
  });

  test('saved in the browser and read back', () {
    final store = MemoryStore();
    Basket(store: store)
      ..add('rex', 'vert', 3)
      ..add('ananas', null);
    final again = Basket(store: store);
    expect(again.count, 4);
    expect(again.lines.first.colourId, 'vert');
  });

  test('a damaged saved basket is ignored', () {
    final store = MemoryStore()..data = '{oops';
    expect(Basket(store: store).isEmpty, isTrue);
  });

  test('models taken off the site, or colours no longer offered, leave the basket', () {
    final b = Basket()
      ..add('rex', 'vert')
      ..add('rex', 'rose')
      ..add('ananas', null)
      ..add('gone', null);
    b.prune(catalogue());
    expect(b.lines.map((l) => '${l.modelId}/${l.colourId}'), ['rex/vert', 'ananas/null']);
    b.prune(catalogue(rexVisible: 'no'));
    expect(b.lines.map((l) => l.modelId), ['ananas']);
  });

  test('contact details: full name, phone and e-mail are required', () {
    expect(Customer.nameError(''), isNotNull);
    expect(Customer.nameError('Teva'), isNotNull);
    expect(Customer.nameError('Teva Tetuanui'), isNull);
    expect(Customer.phoneError(''), isNotNull);
    expect(Customer.phoneError('87 12 34'), isNotNull);
    expect(Customer.phoneError('87 12 34 56'), isNull);
    expect(Customer.phoneError('40.12.34.56'), isNull);
    expect(Customer.phoneError('+689 87 12 34 56'), isNull);
    expect(Customer.phoneError('+33 6 12 34 56 78'), isNull);
    expect(Customer.phoneError('87 12 ab 56'), isNotNull);
    expect(Customer.emailError(''), isNotNull);
    expect(Customer.emailError('teva@mail'), isNotNull);
    expect(Customer.emailError('teva@mail.pf'), isNull);
  });

  test('the message carries the contact details', () {
    final b = Basket()..add('rex', 'vert');
    final c = Customer()
      ..name = ' Teva Tetuanui '
      ..phone = '87 12 34 56'
      ..email = 'teva@mail.pf';
    expect(c.isComplete, isTrue);
    final msg = b.message(catalogue(), c);
    expect(msg, contains('Total : 1 000 frs.\n\nNom : Teva Tetuanui\nTéléphone : 87 12 34 56\nE-mail : teva@mail.pf\n\nMerci !'));
  });

  test('names are letters only (no links or digits in e-mails)', () {
    expect(Customer.nameError('Hinano Teriierooiterai'), isNull);
    expect(Customer.nameError("Marie-Ève O’Neil"), isNull);
    expect(Customer.nameError('Buy http://spam.example'), isNotNull);
    expect(Customer.nameError('Teva 2000'), isNotNull);
  });

  test('order sent to the e-mail service: ids, colours and quantities, no prices', () {
    final b = Basket()
      ..add('rex', 'orange', 2)
      ..add('ananas', null);
    final c = Customer()
      ..name = 'Teva Tetuanui '
      ..phone = '87 12 34 56'
      ..email = 'teva@mail.pf';
    final p = b.orderPayload(c);
    expect(p['customer'], {'name': 'Teva Tetuanui', 'phone': '87 12 34 56', 'email': 'teva@mail.pf'});
    expect(p['items'], [
      {'id': 'rex', 'colour': 'orange', 'qty': 2},
      {'id': 'ananas', 'colour': null, 'qty': 1},
    ]);
    expect(p['website'], '');
  });

  test('e-mail ordering is on only when the service address is set', () {
    const off = Settings(contactType: '', contactValue: '', tahitiNumber: '', shopPlace: '');
    const on = Settings(
        contactType: '', contactValue: '', tahitiNumber: '', shopPlace: '', orderEndpoint: 'https://x.workers.dev/');
    expect(off.ordersByEmail, isFalse);
    expect(on.ordersByEmail, isTrue);
  });
}
