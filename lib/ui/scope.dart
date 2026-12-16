import 'package:material_ui/material_ui.dart';

import '../data/catalogue.dart';

/// Loading state of the catalogue, shared by every page.
class CatalogueState {
  const CatalogueState({this.catalogue, this.error});
  final Catalogue? catalogue;
  final Object? error;
  bool get loading => catalogue == null && error == null;
}

class CatalogueScope extends InheritedWidget {
  const CatalogueScope({super.key, required this.state, required super.child});
  final CatalogueState state;

  static CatalogueState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CatalogueScope>()!.state;

  @override
  bool updateShouldNotify(CatalogueScope old) => old.state != state;
}
