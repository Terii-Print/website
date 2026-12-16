import 'package:material_ui/material_ui.dart';

/// The prototype's colours: lagoon teal, white cards, coral prices and
/// buttons, sun yellow. One set for light mode, one for dark mode.
@immutable
class TP extends ThemeExtension<TP> {
  const TP({
    required this.bg,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.sea,
    required this.deep,
    required this.tint,
    required this.link,
    required this.coral,
    required this.warn,
    required this.warnBg,
    required this.bad,
    required this.badBg,
    required this.dark,
  });

  final Color bg, card, ink, muted, line, sea, deep, tint, link, coral, warn, warnBg, bad, badBg;
  final bool dark;

  static const btn = Color(0xFFCF4429);
  static const sun = Color(0xFFFFC23D);
  static const okBg = Color(0xFF1D7A46);
  static const radius = 16.0;

  static const light = TP(
    bg: Color(0xFFF3F9F9),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF10252C),
    muted: Color(0xFF4B636A),
    line: Color(0xFFD5E5E7),
    sea: Color(0xFF0C7782),
    deep: Color(0xFF085661),
    tint: Color(0xFFE2F3F4),
    link: Color(0xFF0B6F7A),
    coral: Color(0xFFCF4429),
    warn: Color(0xFF8A5000),
    warnBg: Color(0xFFFFF4D6),
    bad: Color(0xFFB42318),
    badBg: Color(0xFFFDE2DF),
    dark: false,
  );

  static const darkTheme = TP(
    bg: Color(0xFF0A181C),
    card: Color(0xFF10252B),
    ink: Color(0xFFE6F2F3),
    muted: Color(0xFFA0B8BD),
    line: Color(0xFF23434C),
    sea: Color(0xFF0B5864),
    deep: Color(0xFF06343B),
    tint: Color(0xFF12323A),
    link: Color(0xFF5FD0D9),
    coral: Color(0xFFFF8F75),
    warn: Color(0xFFFFC46B),
    warnBg: Color(0xFF3A2C0B),
    bad: Color(0xFFFF8A80),
    badBg: Color(0xFF3F1714),
    dark: true,
  );

  @override
  TP copyWith() => this;

  @override
  TP lerp(TP? other, double t) => t < .5 || other == null ? this : other;
}

extension TPContext on BuildContext {
  TP get tp => Theme.of(this).extension<TP>()!;
}

const fredoka = 'Fredoka';
const nunito = 'Nunito';

/// Title style (Fredoka), like the prototype's h1/h2/h3.
TextStyle title(double size, {FontWeight weight = FontWeight.w600, Color? color, double height = 1.08}) =>
    TextStyle(fontFamily: fredoka, fontSize: size, fontWeight: weight, height: height, color: color);

/// Body style (Nunito).
TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color? color, double height = 1.55}) =>
    TextStyle(fontFamily: nunito, fontSize: size, fontWeight: weight, height: height, color: color);

ThemeData buildTheme(TP p) {
  final scheme = ColorScheme.fromSeed(
    seedColor: p.sea,
    brightness: p.dark ? Brightness.dark : Brightness.light,
  ).copyWith(primary: p.sea, surface: p.card, onSurface: p.ink, error: p.bad);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    fontFamily: nunito,
    textTheme: Typography.material2021().black.apply(fontFamily: nunito, bodyColor: p.ink, displayColor: p.ink),
    extensions: [p],
    splashFactory: NoSplash.splashFactory,
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.sea, selectionColor: p.sea.withValues(alpha: .25)),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStatePropertyAll(p.muted.withValues(alpha: .5))),
  );
}

/// Same horizontal padding as the prototype: max(5vw, 16px).
double sidePad(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return (w * .05).clamp(16.0, double.infinity);
}

/// Vertical band padding: clamp(24px, 4vw, 56px).
double bandPad(BuildContext context) => (MediaQuery.sizeOf(context).width * .04).clamp(24.0, 56.0);

double clampVw(BuildContext context, double min, double vw, double max) =>
    (MediaQuery.sizeOf(context).width * vw / 100).clamp(min, max);
