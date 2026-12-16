import 'package:material_ui/material_ui.dart';

import 'data/basket.dart';
import 'data/basket_store_web.dart';
import 'data/loader.dart';
import 'ui/basket_ui.dart';
import 'ui/detail.dart';
import 'ui/first_frame_web.dart';
import 'ui/home_page.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';
import 'ui/verif_page.dart';

void main() => runApp(const TeriiPrintApp());

/// Pages:
///   #/                  the catalogue
///   #/modele/ID        one model, over the catalogue (shareable link)
///   #/panier           the basket
///   #/verif             owner's check page (not linked from the site)
class TeriiPrintApp extends StatefulWidget {
  const TeriiPrintApp({super.key});

  @override
  State<TeriiPrintApp> createState() => _TeriiPrintAppState();
}

class _TeriiPrintAppState extends State<TeriiPrintApp> {
  CatalogueState _state = const CatalogueState();
  final _basket = Basket(store: LocalBasketStore());

  @override
  void initState() {
    super.initState();
    // Draw the page first (header, banner, « Comment commander », footer),
    // then fetch the models, so the static page never waits for them.
    firstFrame.then((_) {
      _loadCatalogue();
      // One more frame, so the home page can move to where the visitor had
      // scrolled the HTML copy (web/index.html); then remove that copy.
      WidgetsBinding.instance.endOfFrame.then((_) => hideBootPage());
    });
  }

  void _loadCatalogue() {
    loadCatalogue().then(
      (c) {
        _basket.prune(c);
        setState(() => _state = CatalogueState(catalogue: c));
      },
      onError: (Object e) => setState(() => _state = CatalogueState(error: e)),
    );
  }

  @override
  void dispose() {
    _basket.dispose();
    super.dispose();
  }

  Route<void>? _route(RouteSettings s) {
    final name = s.name ?? '/';
    final m = RegExp(r'^/modele/([A-Za-z0-9_-]+)/?$').firstMatch(name);
    if (m != null) return dialogRoute(s, (_) => DetailSheet(id: m.group(1)!));
    if (name == '/panier') return dialogRoute(s, (_) => const BasketSheet());
    if (name == '/verif') return MaterialPageRoute(settings: s, builder: (_) => const VerifPage());
    return PageRouteBuilder(
      settings: const RouteSettings(name: '/'),
      pageBuilder: (_, a, b) => const HomePage(),
      transitionDuration: Duration.zero,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Terii Print',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(TP.light),
      darkTheme: buildTheme(TP.darkTheme),
      themeMode: ThemeMode.system,
      locale: const Locale('fr', 'PF'),
      builder: (context, child) => CatalogueScope(
        state: _state,
        child: BasketScope(basket: _basket, child: child!),
      ),
      onGenerateRoute: _route,
      onGenerateInitialRoutes: (initial) {
        if (initial == '/verif') return [_route(const RouteSettings(name: '/verif'))!];
        final home = _route(const RouteSettings(name: '/'))!;
        if (RegExp(r'^/(modele/|panier)').hasMatch(initial)) return [home, _route(RouteSettings(name: initial))!];
        return [home];
      },
    );
  }
}
