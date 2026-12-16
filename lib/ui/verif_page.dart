import 'package:material_ui/material_ui.dart';

import '../data/catalogue.dart';
import 'home_page.dart';
import 'pics.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Owner's page, at #/verif (not linked from the site): what the CSV files
/// contain, which models are blocked and why, and the filament list.
class VerifPage extends StatelessWidget {
  const VerifPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final state = CatalogueScope.of(context);
    final cat = state.catalogue;
    return Title(
      title: 'Vérification – Terii Print',
      color: p.sea,
      child: Scaffold(
        body: Column(children: [
          SiteHeader(
            showBasket: false,
            onTop: () => Navigator.of(context).pushReplacementNamed('/'),
            trailing: TpButton('Voir le site',
                kind: BtnKind.ghost,
                small: true,
                ghostColor: Colors.white,
                onTap: () => Navigator.of(context).pushReplacementNamed('/')),
          ),
          Expanded(
            child: cat == null
                ? Center(
                    child: state.error == null
                        ? CircularProgressIndicator(color: p.sea)
                        : Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text('Lecture du catalogue impossible : ${state.error}',
                                style: body(16, color: p.bad)),
                          ))
                : SingleChildScrollView(child: Band(child: _report(context, cat))),
          ),
        ]),
      ),
    );
  }

  Widget _report(BuildContext context, Catalogue cat) {
    final p = context.tp;
    final all = cat.models;
    final live = cat.live;
    final blocked = all.where((m) => m.visible && m.issues.isNotEmpty).toList();
    final hidden = all.where((m) => !m.visible).toList();

    Widget section(String t, List<Widget> children, {String? note}) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.card,
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t, style: title(19, color: p.ink)),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: body(14, color: p.muted))),
            const SizedBox(height: 6),
            ...children,
          ]),
        );

    Widget modelLine(Model m, {Color? reasonColor}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: m.name.isEmpty ? '(sans nom)' : m.name, style: body(16, weight: FontWeight.w800, color: p.ink)),
              TextSpan(text: '  ·  ${m.id} · ligne ${m.line}', style: body(14, color: p.muted)),
            ])),
            for (final i in m.issues) Text(i, style: body(14, color: reasonColor ?? p.bad)),
          ]),
        );

    // Filaments needed by the models online
    final req = <String, List<Model>>{}, opt = <String, List<Model>>{};
    for (final m in live) {
      for (final c in m.required) {
        (req[c.colourId] ??= []).add(m);
      }
      for (final id in m.choice) {
        (opt[id] ??= []).add(m);
      }
    }
    List<Widget> filLines(Map<String, List<Model>> map, {required bool choice}) {
      final ids = map.keys.toList()..sort((a, b) => map[b]!.length.compareTo(map[a]!.length));
      return [
        for (final id in ids)
          Builder(builder: (context) {
            final ms = map[id]!;
            final known = ms.where((m) => m.gramsPerItem != null).toList();
            final grams = known.fold<double>(0, (s, m) => s + m.gramsPerItem!);
            final users = {...req[id] ?? <Model>[], ...opt[id] ?? <Model>[]};
            final c = cat.colour(id);
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Swatch(c),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(TextSpan(children: [
                      TextSpan(text: c.name, style: body(16, weight: FontWeight.w800, color: p.ink)),
                      TextSpan(text: '  ·  ${c.material}', style: body(14, color: p.muted)),
                      if (users.length == 1) TextSpan(text: '  ·  1 seul modèle', style: body(14, weight: FontWeight.w800, color: p.warn)),
                    ])),
                    Text('${ms.length} modèle${ms.length > 1 ? 's' : ''} : ${ms.map((m) => m.name).join(', ')}',
                        style: body(14, color: p.muted)),
                  ]),
                ),
                if (choice) ...[
                  const SizedBox(width: 10),
                  Text(
                    known.isEmpty ? 'à mesurer' : '${grams.round()} g${known.length < ms.length ? ' et plus' : ''}',
                    style: body(15, weight: FontWeight.w800, color: p.ink),
                  ),
                ],
              ]),
            );
          }),
      ];
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Vérification du catalogue', style: title(clampVw(context, 26, 3.6, 36), color: p.ink)),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        child: Text(
          '${all.length} modèles dans models.csv : ${live.length} en ligne, ${hidden.length} masqués (visible = no), '
          '${blocked.length} bloqués par une règle.',
          style: body(16, color: p.ink),
        ),
      ),
      if (cat.warnings.isNotEmpty)
        section('Remarques sur les fichiers', [
          for (final w in cat.warnings) Text('• $w', style: body(14, color: p.warn)),
        ]),
      section(
        'Bloqués : visibles, mais une règle les empêche de s’afficher',
        blocked.isEmpty ? [Text('Aucun.', style: body(14, color: p.muted))] : [for (final m in blocked) modelLine(m)],
        note: 'Corrigez la ligne dans models.csv, ou passez « visible » à no.',
      ),
      section(
        'Masqués (visible = no)',
        hidden.isEmpty
            ? [Text('Aucun.', style: body(14, color: p.muted))]
            : [for (final m in hidden) modelLine(m, reasonColor: p.muted)],
        note: 'Rien n’est supprimé : passez « visible » à yes pour les remettre en ligne, si aucune règle ne les bloque.',
      ),
      section(
        'Filaments : couleurs obligatoires',
        req.isEmpty ? [Text('Aucune.', style: body(14, color: p.muted))] : filLines(req, choice: false),
        note: 'Modèles multicolores en ligne : le modèle ne se fait pas sans ces couleurs.',
      ),
      section(
        'Filaments : couleurs au choix',
        opt.isEmpty ? [Text('Aucune.', style: body(14, color: p.muted))] : filLines(opt, choice: true),
        note: 'Grammes pour imprimer un exemplaire de chaque modèle dans cette couleur (colonne grams_per_item).',
      ),
    ]);
  }
}
