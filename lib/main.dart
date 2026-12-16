import 'package:material_ui/material_ui.dart';

import 'data/loader.dart';
import 'ui/detail.dart';
import 'ui/home_page.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';
import 'ui/verif_page.dart';

void main() => runApp(const TeriiPrintApp());

/// Pages:
///   #/                  the catalogue
///   #/modele/ID        one model, over the catalogue (shareable link)
///   #/verif             owner's check page (not linked from the site)
class TeriiPrintApp extends StatefulWidget {
  const TeriiPrintApp({super.key});

  @override
  State<TeriiPrintApp> createState() => _TeriiPrintAppState();
}

class _TeriiPrintAppState extends State<TeriiPrintApp> {
  CatalogueState _state = const CatalogueState();

  @override
  void initState() {
    super.initState();
    loadCatalogue().then(
      (c) => setState(() => _state = CatalogueState(catalogue: c)),
      onError: (Object e) => setState(() => _state = CatalogueState(error: e)),
    );
  }

  Route<void>? _route(RouteSettings s) {
    final name = s.name ?? '/';
    final m = RegExp(r'^/modele/([A-Za-z0-9_-]+)/?$').firstMatch(name);
    if (m != null) return dialogRoute(s, (_) => DetailSheet(id: m.group(1)!));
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
      builder: (context, child) => CatalogueScope(state: _state, child: child!),
      onGenerateRoute: _route,
      onGenerateInitialRoutes: (initial) {
        if (initial == '/verif') return [_route(const RouteSettings(name: '/verif'))!];
        final home = _route(const RouteSettings(name: '/'))!;
        if (RegExp(r'^/modele/').hasMatch(initial)) return [home, _route(RouteSettings(name: initial))!];
        return [home];
      },
    );
  }
}
