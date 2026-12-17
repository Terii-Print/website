import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/catalogue.dart';
import '../data/build_info.dart';
import 'basket_ui.dart';
import 'first_frame_web.dart';
import 'pics.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

const _pageSize = 24;

const _prices = [('', 'Tous les prix'), ('800', 'Jusqu’à 800\u00A0frs'), ('1500', 'Jusqu’à 1\u00A0500\u00A0frs'), ('3000', 'Jusqu’à 3\u00A0000\u00A0frs')];

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Start where the visitor had scrolled the HTML copy of the page.
  final _scroll = ScrollController(initialScrollOffset: bootScrollOffset());
  final _shopKey = GlobalKey();
  final _howKey = GlobalKey();
  final _search = TextEditingController();

  String _cat = 'tous', _q = '', _price = '';
  int _shown = _pageSize;
  bool _moreOpen = false;

  @override
  void initState() {
    super.initState();
    // The visitor may have scrolled the HTML copy a little more while this
    // first frame was being drawn.
    firstFrame.then((_) {
      if (!mounted || !_scroll.hasClients) return;
      final pos = _scroll.position;
      final want = bootScrollOffset().clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if ((want - pos.pixels).abs() > .5) _scroll.jumpTo(want);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _go(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic);
    }
  }

  void _top() => _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic);

  void _set(VoidCallback f) => setState(() {
        f();
        _shown = _pageSize;
      });

  bool get _filtered => _cat != 'tous' || _q.isNotEmpty || _price.isNotEmpty;

  List<Model> _results(Catalogue cat) {
    final q = normalize(_q);
    return cat.live.where((m) {
      if (_cat != 'tous' && m.category != _cat) return false;
      if (q.isNotEmpty) {
        final hay = normalize([
          m.name,
          m.description,
          cat.categoryLabel(m.category),
          m.originalTitle,
          ...m.colourIds.map((id) => cat.colour(id).name),
        ].join(' '));
        if (!hay.contains(q)) return false;
      }
      if (_price.isNotEmpty && m.price > int.parse(_price)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogueScope.of(context);
    return Scaffold(
      body: Column(children: [
        SiteHeader(onTop: _top, onModels: () => _go(_shopKey)),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Hero(onModels: () => _go(_shopKey), onHow: () => _go(_howKey)),
              KeyedSubtree(key: _howKey, child: const _HowToOrder()),
              KeyedSubtree(key: _shopKey, child: _shop(context, state)),
              SiteFooter(settings: state.catalogue?.settings),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _shop(BuildContext context, CatalogueState state) {
    final p = context.tp;
    final cat = state.catalogue;
    if (cat == null && state.error != null) {
      return Band(
        child: SizedBox(
          height: 240,
          child: Center(
            child: Text('Le catalogue n’a pas pu être chargé. Réessayez dans un instant.',
                textAlign: TextAlign.center, style: body(16, color: p.muted)),
          ),
        ),
      );
    }
    if (cat == null) {
      // Same layout as the loaded section, with grey cards in place of the
      // models: nothing moves when they arrive.
      return Band(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 14,
              runSpacing: 6,
              children: [
                Text('Les modèles', style: title(clampVw(context, 26, 3.6, 36), color: p.ink)),
                Semantics(
                  liveRegion: true,
                  child: Text('Chargement des modèles…', style: body(16, weight: FontWeight.w700, color: p.muted)),
                ),
              ],
            ),
          ),
          _SearchBox(controller: _search, onChanged: (v) => _set(() => _q = v.trim())),
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: _ChipRow(children: [
              for (final w in const [54.0, 150.0, 96.0, 84.0, 76.0])
                Container(
                  width: w,
                  height: 44,
                  decoration: BoxDecoration(
                    color: p.card,
                    border: Border.all(color: p.line, width: 2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
            ]),
          ),
          ExcludeSemantics(child: _MoreFilters(open: false, onToggle: () {}, children: const [])),
          const _SkeletonGrid(),
        ]),
      );
    }
    final live = cat.live;
    final results = _results(cat);
    final cats = [
      const ('tous', 'Tout'),
      for (final c in cat.categories)
        if (live.any((m) => m.category == c.id)) (c.id, c.label),
    ];
    final shown = results.take(_shown).toList();
    final rest = results.length - shown.length;

    return Band(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 14,
            runSpacing: 6,
            children: [
              Text('Les modèles', style: title(clampVw(context, 26, 3.6, 36), color: p.ink)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${results.length} modèle${results.length > 1 ? 's' : ''}',
                    style: body(16, weight: FontWeight.w700, color: p.muted)),
                if (_filtered) ...[
                  const SizedBox(width: 8),
                  TextLink('Effacer les filtres', onTap: () {
                    _search.clear();
                    _set(() {
                      _cat = 'tous';
                      _q = _price = '';
                    });
                  }),
                ],
              ]),
            ],
          ),
        ),
        _SearchBox(controller: _search, onChanged: (v) => _set(() => _q = v.trim())),
        const SizedBox(height: 12),
        _ChipRow(children: [
          for (final (id, label) in cats) TpChip(label, pressed: _cat == id, onTap: () => _set(() => _cat = id)),
        ]),
        _MoreFilters(
          open: _moreOpen,
          onToggle: () => setState(() => _moreOpen = !_moreOpen),
          children: [
            _FilterGroup('Prix', _ChipRow(children: [
              for (final (v, t) in _prices) TpChip(t, pressed: _price == v, onTap: () => _set(() => _price = v)),
            ])),
          ],
        ),
        if (results.isEmpty)
          DashedBox(
            color: p.line,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              child: Text('Aucun modèle ne correspond. Essayez un autre mot, ou effacez les filtres.',
                  textAlign: TextAlign.center, style: body(16, color: p.muted)),
            ),
          )
        else
          _Grid(children: [for (final m in shown) ModelCard(model: m, catalogue: cat)]),
        if (rest > 0)
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 4),
            child: Center(
              child: TpButton('Voir plus de modèles ($rest)',
                  kind: BtnKind.soft, onTap: () => setState(() => _shown += _pageSize)),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ header

class SiteHeader extends StatelessWidget {
  const SiteHeader({super.key, this.onTop, this.onModels, this.trailing, this.showBasket = true});
  final VoidCallback? onTop;
  final VoidCallback? onModels;
  final Widget? trailing;
  final bool showBasket;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final narrow = MediaQuery.sizeOf(context).width <= 420;
    return Material(
      color: p.deep,
      elevation: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: sidePad(context), vertical: 6),
          child: Row(children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onTop,
                child: Semantics(
                  link: true,
                  label: 'Terii Print, haut de la page',
                  excludeSemantics: true,
                  child: SizedBox(
                    height: 44,
                    child: Row(children: [
                      SvgPicture.string(logoSvg, width: 30, height: 30),
                      const SizedBox(width: 9),
                      Text('Terii Print', style: title(22, weight: FontWeight.w700, color: Colors.white, height: 1)),
                    ]),
                  ),
                ),
              ),
            ),
            const Spacer(),
            if (onModels != null && !narrow)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onModels,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                    child: Text('Les modèles', style: body(16, weight: FontWeight.w800, color: Colors.white, height: 1.2)),
                  ),
                ),
              ),
            if (showBasket) ...[const SizedBox(width: 10), const BasketButton()],
            ?trailing,
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ hero

class _Hero extends StatelessWidget {
  const _Hero({required this.onModels, required this.onHow});
  final VoidCallback onModels;
  final VoidCallback onHow;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final w = MediaQuery.sizeOf(context).width;
    final wide = w >= 860;
    final side = sidePad(context);
    final h1 = clampVw(context, 34, 6, 52);

    final copy = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: h1 * 8.2),
        child: Text('Petits trésors imprimés en 3D à Tahiti',
            style: title(h1, weight: FontWeight.w700, color: Colors.white)),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Text(
            'Animaux articulés, fidgets et porte-clés, imprimés à la commande dans notre petit atelier. '
            'Remplissez votre panier, puis envoyez-nous votre commande par message.',
            style: body(17, color: const Color(0xFFE6FBFC)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          TpButton('Voir les modèles', onTap: onModels),
          TpButton('Comment commander', kind: BtnKind.ghost, ghostColor: Colors.white, onTap: onHow),
        ]),
      ),
    ]);

    Widget art = SvgPicture.string(heroSvg, fit: BoxFit.cover, alignment: Alignment.bottomCenter);
    if (p.dark) {
      art = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          .82, 0, 0, 0, 0, //
          0, .82, 0, 0, 0, //
          0, 0, .82, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: art,
      );
    }
    final figure = ExcludeSemantics(child: AspectRatio(aspectRatio: 5 / 3, child: ClipRect(child: art)));

    return ColoredBox(
      color: p.sea,
      child: wide
          ? Padding(
              padding: EdgeInsets.fromLTRB(side, bandPad(context), side, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(flex: 5, child: Padding(padding: const EdgeInsets.only(bottom: 56), child: copy)),
                    const SizedBox(width: 40),
                    Expanded(flex: 6, child: figure),
                  ]),
                ),
              ),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: EdgeInsets.fromLTRB(side, bandPad(context), side, 0), child: copy),
              const SizedBox(height: 4),
              figure,
            ]),
    );
  }
}

// ------------------------------------------------------------------ how to order

class _HowToOrder extends StatelessWidget {
  const _HowToOrder();

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    const steps = [
      ('Remplissez votre panier', 'Choisissez vos modèles, leur couleur quand elle est au choix, et la quantité.'),
      ('Envoyez la commande', 'Votre message est déjà écrit, il n’y a plus qu’à l’envoyer. Pas de paiement en ligne.'),
      ('On vous répond', 'Chaque objet est imprimé pour vous : on vous dit le délai, puis on convient du retrait ou de la livraison.'),
    ];
    return Band(
      color: p.card,
      border: Border(bottom: BorderSide(color: p.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text('Comment commander', style: title(clampVw(context, 24, 3.4, 32), color: p.ink)),
        ),
        LayoutBuilder(builder: (context, box) {
          const gap = 16.0;
          final cols = math.max(1, math.min(3, ((box.maxWidth + gap) / (230 + gap)).floor()));
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (var i = 0; i < steps.length; i++)
              SizedBox(
                width: w,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: TP.sun, shape: BoxShape.circle),
                    child: Text('${i + 1}', style: title(20, color: const Color(0xFF10252C), height: 1)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SizedBox(height: 2),
                      Text(steps[i].$1, style: body(16, weight: FontWeight.w800, color: p.ink)),
                      const SizedBox(height: 4),
                      Text(steps[i].$2, style: body(16, color: p.muted)),
                    ]),
                  ),
                ]),
              ),
          ]);
        }),
      ]),
    );
  }
}

// ------------------------------------------------------------------ filters

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(color: p.line, width: 2),
    );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: body(16, color: p.ink, height: 1.3),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: p.card,
        hintText: 'Rechercher : tortue, fidget, porte-clés…',
        hintStyle: body(16, color: p.muted, height: 1.3),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 16, right: 10),
          child: CustomPaint(size: const Size(20, 20), painter: _SearchIcon(p.muted)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 20),
        contentPadding: const EdgeInsets.fromLTRB(0, 14, 18, 14),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: TP.sun, width: 3)),
      ),
    );
  }
}

class _SearchIcon extends CustomPainter {
  _SearchIcon(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * k
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(11 * k, 11 * k), 7 * k, paint);
    canvas.drawLine(Offset(20 * k, 20 * k), Offset(16 * k, 16 * k), paint);
  }

  @override
  bool shouldRepaint(_SearchIcon old) => old.color != color;
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 8), children[i]],
      ]),
    );
  }
}

class _MoreFilters extends StatelessWidget {
  const _MoreFilters({required this.open, required this.onToggle, required this.children});
  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 18),
      decoration: BoxDecoration(
        color: p.card,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(TP.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  AnimatedRotation(
                    turns: open ? .25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: CustomPaint(size: const Size(10, 12), painter: _Triangle(p.ink)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Plus de filtres : prix',
                        style: body(16, weight: FontWeight.w800, color: p.ink, height: 1.3)),
                  ),
                ]),
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
            ]),
          ),
      ]),
    );
  }
}

class _Triangle extends CustomPainter {
  _Triangle(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(1, 1)
      ..lineTo(size.width - 1, size.height / 2)
      ..lineTo(1, size.height - 1)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Triangle old) => old.color != color;
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(label, style: body(14, weight: FontWeight.w800, color: context.tp.muted)),
      ),
      child,
    ]);
  }
}

// ------------------------------------------------------------------ grid

class _Grid extends StatelessWidget {
  const _Grid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final vw = MediaQuery.sizeOf(context).width;
    final gap = (vw * .02).clamp(10.0, 20.0);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final minTile = math.min(.46 * w, 240.0);
      final cols = vw <= 440 ? 2 : math.max(1, ((w + gap) / (minTile + gap)).floor());
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        rows.add(Padding(
          padding: EdgeInsets.only(bottom: i + cols < children.length ? gap : 0),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = 0; j < cols; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(
                  child: i + j < children.length ? children[i + j] : const SizedBox.shrink(),
                ),
              ],
            ]),
          ),
        ));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }
}

/// Eight grey cards shown while the models load, with the loading
/// animation: a soft light sweeping across each card. Same timing as the
/// HTML copy in web/index.html, on the same clock, so the hand-over is smooth.
class _SkeletonGrid extends StatefulWidget {
  const _SkeletonGrid();

  @override
  State<_SkeletonGrid> createState() => _SkeletonGridState();
}

class _SkeletonGridState extends State<_SkeletonGrid> with SingleTickerProviderStateMixin {
  static const _period = 1600.0; // ms, like « tp-sweep 1.6s » in index.html
  late final _sweep = AnimationController(vsync: this, duration: Duration(milliseconds: _period.round()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.value = (pageClockMs() % _period) / _period;
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return _Grid(children: [for (var i = 0; i < 8; i++) _SkeletonCard(sweep: still ? null : _sweep)]);
  }
}

/// Grey card shown while the models load.
class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({this.sweep});
  final Animation<double>? sweep;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final shine = Colors.white.withValues(alpha: p.dark ? .06 : .6);
    Widget bar(double width, double height, [Color? color]) => FractionallySizedBox(
          widthFactor: width,
          alignment: Alignment.centerLeft,
          child: Container(
            height: height,
            decoration: BoxDecoration(color: color ?? p.line, borderRadius: BorderRadius.circular(6)),
          ),
        );
    return ExcludeSemantics(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.card,
          border: Border.all(color: p.line),
          borderRadius: BorderRadius.circular(TP.radius),
        ),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(aspectRatio: 1, child: ColoredBox(color: p.tint)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                bar(.7, 16),
                const SizedBox(height: 10),
                bar(1, 10),
                const SizedBox(height: 6),
                bar(.8, 10),
                const SizedBox(height: 16),
                bar(.4, 16, p.coral.withValues(alpha: .25)),
              ]),
            ),
          ]),
          if (sweep != null)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: sweep!,
                builder: (context, child) {
                  // 0–75 % of the time: the light crosses the card; then a pause.
                  final t = sweep!.value;
                  final x = t < .75 ? Curves.easeInOut.transform(t / .75) : 1.0;
                  return FractionalTranslation(translation: Offset(x * 2 - 1, 0), child: child);
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [shine.withValues(alpha: 0), shine, shine.withValues(alpha: 0)],
                      stops: const [.3, .5, .7],
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class ModelCard extends StatefulWidget {
  const ModelCard({super.key, required this.model, required this.catalogue});
  final Model model;
  final Catalogue catalogue;

  @override
  State<ModelCard> createState() => _ModelCardState();
}

class _ModelCardState extends State<ModelCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final m = widget.model;
    final cat = widget.catalogue;
    final ids = m.colourIds;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(TP.radius),
      side: BorderSide(color: p.line),
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
      child: Semantics(
        button: true,
        label: '${m.name}, ${formatPrice(m.price)}, ${m.available ? 'Disponible' : 'Sur commande'}',
        excludeSemantics: true,
        child: Material(
          color: p.card,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).pushNamed('/modele/${m.id}'),
            onHover: (h) => setState(() => _hover = h),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 1,
                child: PhotoTile(model: m, catalogue: cat, overlay: StatusBadge(available: m.available)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 11, 12, 13),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(m.name, style: title(18, color: p.ink)),
                    const SizedBox(height: 5),
                    Text(m.description,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: body(14, color: p.muted, height: 1.45)),
                    if (m.required.isEmpty && m.choice.length > 1) ...[
                      const SizedBox(height: 5),
                      Text('Couleur au choix', style: body(13, weight: FontWeight.w800, color: p.link, height: 1.3)),
                    ],
                    const Spacer(),
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(formatPrice(m.price),
                            style: title(19, weight: FontWeight.w700, color: p.coral, height: 1.2)),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          for (final id in ids.take(6)) ...[
                            Swatch(cat.colour(id), size: 16),
                            const SizedBox(width: 4),
                          ],
                          if (ids.length > 6) Text('+${ids.length - 6}', style: body(12, color: p.muted)),
                        ]),
                      ],
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ footer

/// Read once, after the first frame, like the models.
final Future<BuildInfo?> _buildInfo = firstFrame.then((_) => loadBuildInfo());

class SiteFooter extends StatelessWidget {
  const SiteFooter({super.key, required this.settings});
  final Settings? settings;

  @override
  Widget build(BuildContext context) {
    final p = context.tp;
    final s = settings;
    const txt = Color(0xFFD2EFF1);
    const small = Color(0xFFB4DFE2);
    final contact = s == null
        ? ''
        : s.contactSet
            ? '${contactTypes[s.contactType]} : ${s.contactValue}'
            : '[coordonnées à compléter]';
    final tahiti = s?.tahitiNumber.trim() ?? '';

    Widget line(String label, String value) => Text.rich(
          TextSpan(children: [
            TextSpan(text: '$label : ', style: body(16, weight: FontWeight.w800, color: txt)),
            TextSpan(text: value, style: body(16, color: txt)),
          ]),
        );

    final cols = [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Terii Print', style: title(22, color: Colors.white)),
        const SizedBox(height: 4),
        Text('Impression 3D artisanale à Tahiti.', style: body(16, color: txt)),
        const SizedBox(height: 4),
        Text('Objets imprimés à la commande, en PLA. Prix en francs Pacifique (frs).', style: body(14, color: small)),
        // Which build is online, once the page is drawn.
        FutureBuilder<BuildInfo?>(
          future: _buildInfo,
          builder: (context, snap) => snap.data == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(snap.data!.label, style: body(13, color: small)),
                ),
        ),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Shop details come with the model list: nothing shows until then.
        if (s != null && s.shopPlace.trim().isNotEmpty) ...[
          line('Où nous trouver', s.shopPlace.trim()),
          const SizedBox(height: 4),
        ],
        if (s != null) line('Contact', contact),
        // N° TAHITI only once settings.csv gives one.
        if (tahiti.isNotEmpty) ...[
          const SizedBox(height: 4),
          line('N° TAHITI', tahiti),
        ],
      ]),
      Text(
        'Les modèles 3D appartiennent à leurs auteurs et sont utilisés selon leur licence, créditée sur chaque fiche. '
        'Nous vendons des objets imprimés, jamais les fichiers 3D.',
        style: body(14, color: small),
      ),
    ];
    return Band(
      color: p.deep,
      child: LayoutBuilder(builder: (context, box) {
        const gx = 28.0;
        final n = math.max(1, math.min(3, ((box.maxWidth + gx) / (250 + gx)).floor()));
        final w = (box.maxWidth - gx * (n - 1)) / n;
        return Wrap(spacing: gx, runSpacing: 14, children: [for (final c in cols) SizedBox(width: w, child: c)]);
      }),
    );
  }
}
