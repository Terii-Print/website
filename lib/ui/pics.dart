import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/catalogue.dart';
import 'theme.dart';

/// The Terii Print mark of the header: the logo's frame and nozzle, without the
/// name, which is unreadable this small. The full logo is web/logo.svg; the
/// same mark is web/favicon.svg and is copied in web/index.html.
const logoSvg = '<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg">'
    '<rect x="2.5" y="2.5" width="59" height="59" rx="10" fill="#F5F0DB" stroke="#0b0c09" stroke-width="5"/>'
    '<g fill="none" stroke="#0b0c09" stroke-width="3.2" stroke-linejoin="round">'
    '<rect x="10.5" y="10.5" width="43" height="43" rx="1.5"/><rect x="17" y="17" width="30" height="30"/>'
    '<path d="M10.5 10.5L17 17M53.5 10.5L47 17M10.5 53.5L17 47M53.5 53.5L47 47"/></g>'
    '<path d="M21.6 10.5L42.4 10.5L42.4 20.9L36.8 27.2L36.8 30L32 35.2L27.2 30L27.2 27.2L21.6 20.9Z" fill="#0b0c09"/>'
    '<path d="M25.1 13.3h3v3.9h8v2.8h-11z" fill="#F5F0DB"/>'
    '</svg>';

/// Lagoon scene with a segmented print-in-place turtle swimming over the reef.
const heroSvg = '''
<svg viewBox="0 0 600 360" xmlns="http://www.w3.org/2000/svg">
<defs>
<linearGradient id="hsea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5fd3d6"/><stop offset=".55" stop-color="#1aa3b0"/><stop offset="1" stop-color="#0c7782"/></linearGradient>
<linearGradient id="hsand" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe6b3"/><stop offset="1" stop-color="#f3c77e"/></linearGradient>
<radialGradient id="hsun" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#fff3c4"/><stop offset="1" stop-color="#ffc23d"/></radialGradient>
<linearGradient id="hshell" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffd166"/><stop offset="1" stop-color="#f08a24"/></linearGradient>
</defs>
<rect width="600" height="360" fill="url(#hsea)"/>
<circle cx="520" cy="58" r="40" fill="url(#hsun)" opacity=".95"/>
<g fill="none" stroke="#bff3f2" stroke-width="3" stroke-linecap="round" opacity=".55"><path d="M20 70q30-14 60 0t60 0 60 0"/><path d="M250 40q25-12 50 0t50 0"/><path d="M380 120q30-14 60 0t60 0"/></g>
<path d="M0 300q80-30 160-8t170 4 150-14 120 6v72H0z" fill="url(#hsand)"/>
<g fill="#ff7f66"><path d="M70 300c-6-30 4-44 8-60 4 16 2 30 10 40 4-14 12-20 16-30 0 20-6 34-10 50z"/><path d="M500 304c-4-24 6-36 10-50 2 14 0 24 8 34 4-10 10-16 14-24-2 16-6 28-10 40z" fill="#ff9f8a"/></g>
<g fill="#2f9e57"><path d="M120 300c-2-26 6-46 4-64 10 20 6 40 6 64z"/><path d="M450 300c0-20 8-34 6-50 8 16 4 32 4 50z"/></g>
<g transform="translate(300 175) rotate(-12)">
<g fill="#2f9e57" stroke="#1d6f3c" stroke-width="3" stroke-linejoin="round"><path d="M-60-30c-40-28-78-26-92-12 22 6 44 22 66 38z"/><path d="M60-30c40-28 78-26 92-12-22 6-44 22-66 38z"/><path d="M-52 40c-30 12-44 30-44 44 18-6 36-18 54-34z"/><path d="M52 40c30 12 44 30 44 44-18-6-36-18-54-34z"/><path d="M-10 72l10 26 10-26z"/><ellipse cx="0" cy="-84" rx="24" ry="22"/></g>
<circle cx="-9" cy="-92" r="3.6" fill="#10252c"/><circle cx="9" cy="-92" r="3.6" fill="#10252c"/>
<ellipse cx="0" cy="8" rx="76" ry="84" fill="url(#hshell)" stroke="#b5561b" stroke-width="4"/>
<g fill="none" stroke="#b5561b" stroke-width="4" stroke-linecap="round"><path d="M-74-18h148M-76 18h152M-66 52h132M-62-50h124"/><path d="M-26-74v156M26-74v156"/></g>
<g fill="#fff" opacity=".35"><ellipse cx="-36" cy="-36" rx="16" ry="8"/><ellipse cx="22" cy="-62" rx="10" ry="5"/></g>
</g>
<g fill="#fff" opacity=".7"><circle cx="384" cy="70" r="6"/><circle cx="400" cy="46" r="4"/><circle cx="392" cy="26" r="3"/></g>
<g transform="translate(110 150)"><path d="M0 0c16-14 40-14 52 0-12 14-36 14-52 0z" fill="#ffc23d"/><path d="M50 0l16-12v24z" fill="#ffc23d"/><circle cx="12" cy="-2" r="2.6" fill="#10252c"/></g>
<g transform="translate(470 200) scale(.7)"><path d="M0 0c16-14 40-14 52 0-12 14-36 14-52 0z" fill="#fff"/><path d="M50 0l16-12v24z" fill="#fff"/><circle cx="12" cy="-2" r="2.6" fill="#10252c"/></g>
</svg>''';

const _lz = '<path d="M32 7C35 7 37 10 37 13S35 18 32 18S27 16 27 13S29 7 32 7Z"/><ellipse cx="32" cy="30" rx="5.5" ry="11"/><path d="M32 41C32 47 37 50 35 55C33 60 26 59 26 55M27.5 24L21 21L19 17M36.5 24L43 21L45 17M27.5 36L21 39L20 44M36.5 36L43 39L44 44"/><circle cx="30" cy="12" r="1" fill="currentColor" stroke="none"/><circle cx="34" cy="12" r="1" fill="currentColor" stroke="none"/>';

/// Line drawings shown on « Photo bientôt » tiles, by the CSV's icon column.
const pics = <String, String>{
  'turtle': '<ellipse cx="32" cy="35" rx="13" ry="15"/><circle cx="32" cy="15" r="5"/><path d="M21 27c-7-3-12-1-13 3 5 0 9 1 13 2M43 27c7-3 12-1 13 3-5 0-9 1-13 2M22 44c-5 2-8 6-8 9 4-1 7-3 10-6M42 44c5 2 8 6 8 9-4-1-7-3-10-6M32 50v5M20 35h24M23 26h18M23 44h18"/>',
  'shark': '<path d="M6 36C12 30 24 27 36 27L42 16L45 28C50 29 54 31 56 33L61 24L60 42L56 37C46 44 22 45 6 36Z"/><path d="M26 41L22 50L32 42M17 33v5M20.5 33v5"/><circle cx="11.5" cy="34" r="1.6" fill="currentColor" stroke="none"/>',
  'fish': '<path d="M8 32C16 20 34 18 46 28L56 20V44L46 36C34 46 16 44 8 32Z"/><path d="M26 24v16M34 23v18M41 26v12"/><circle cx="17" cy="30" r="1.8" fill="currentColor" stroke="none"/>',
  'manta': '<path d="M32 20C36 20 39 24 42 27C48 28 54 30 58 34C52 36 46 37 41 39C38 43 35 46 32 46C29 46 26 43 23 39C18 37 12 36 6 34C10 30 16 28 22 27C25 24 28 20 32 20Z"/><path d="M32 46V60M28 21L26 15M36 21L38 15"/>',
  'octopus': '<path d="M18 32C18 20 24 12 32 12S46 20 46 32C40 36 24 36 18 32ZM18 32C16 40 10 42 8 38M25 34C25 42 21 48 16 48M32 35V48C32 52 36 53 37 50M39 34C39 42 43 48 48 48M46 32C48 40 54 42 56 38"/><circle cx="27" cy="25" r="2" fill="currentColor" stroke="none"/><circle cx="37" cy="25" r="2" fill="currentColor" stroke="none"/>',
  'star': '<path d="M32 9L37.9 24.9L54.8 25.6L41.5 36.1L46.1 52.4L32 43L17.9 52.4L22.5 36.1L9.2 25.6L26.1 24.9Z"/><g fill="currentColor" stroke="none"><circle cx="32" cy="19" r="1.4"/><circle cx="44" cy="29" r="1.4"/><circle cx="39" cy="43" r="1.4"/><circle cx="25" cy="43" r="1.4"/><circle cx="20" cy="29" r="1.4"/><circle cx="32" cy="32" r="1.6"/></g>',
  'dino': '<path d="M12 46c4-6 10-8 16-8l3-11c1-6 6-9 12-9h7c4 0 5 4 2 6l-7 2-1 6 4 3-4 2-4-3c0 8-2 12-6 14l2 8h-5l-2-7h-5l-1 7h-5v-8c-4-1-7-1-10-2z"/><circle cx="46" cy="21.5" r="1.5" fill="currentColor" stroke="none"/>',
  'lizard': _lz,
  'dragon': '<path d="M27 25C20 18 12 17 7 20C11 22 13 26 14 30C18 28 23 28 27 30M37 25C44 18 52 17 57 20C53 22 51 26 50 30C46 28 41 28 37 30M29 9L26 4M35 9L38 4"/>$_lz',
  'flower': '<circle cx="32" cy="32" r="5"/><path d="M32 27c-4-8-2-15 0-17 2 2 4 9 0 17M36.8 30.5c5-7 12-8 15-7-1 3-6 8-15 7M35 37c8 3 11 9 11 12-3 0-9-3-11-12M29 37c-2 9-8 12-11 12 0-3 3-9 11-12M27.2 30.5c-9 1-14-4-15-7 3-1 10 0 15 7"/>',
  'cube': '<path d="M32 10L50 20V42L32 52L14 42V20ZM14 20L32 30L50 20M32 30V52M23 15L41 25M41 15L23 25M14 31L32 41L50 31M23 25V47M41 25V47"/>',
  'wheel': '<circle cx="32" cy="32" r="15"/><circle cx="32" cy="32" r="5"/><path d="M32 11V6M32 53v5M11 32H6M53 32h5M17.2 17.2l-3.5-3.5M46.8 46.8l3.5 3.5M46.8 17.2l3.5-3.5M17.2 46.8l-3.5 3.5M32 27V17M32 37v10M27 32H17M37 32h10"/>',
  'cone': '<path d="M32 7L14 52C20 57 44 57 50 52Z"/><path d="M18 42C26 46 40 44 46 38M22 32C29 35 37 33 41 28M26 22C30 24 34 23 37 19"/>',
  'egg': '<path d="M32 7C22 7 14 23 14 35C14 46 22 55 32 55S50 46 50 35C50 23 42 7 32 7Z"/><path d="M15 32C20 28 26 36 32 32S44 28 49 32M25 18C27 21 30 21 32 18C34 21 37 21 39 18M20 44C23 47 26 47 28 44C30 47 34 47 36 44C38 47 41 47 44 44"/>',
  'slider': '<rect x="8" y="22" width="48" height="20" rx="10"/><circle cx="22" cy="32" r="6"/><path d="M36 32h12M44 28l4 4-4 4"/>',
  'pineapple': '<ellipse cx="32" cy="40" rx="12" ry="16"/><path d="M24 31L40 51M30 26L43 42M21 38L34 55M40 31L24 51M34 26L21 42M43 38L30 55M32 24C30 18 30 12 32 7C34 12 34 18 32 24M32 24C27 20 23 16 21 11C26 13 30 17 32 24M32 24C37 20 41 16 43 11C38 13 34 17 32 24"/>',
  'keyring': '<circle cx="24" cy="20" r="10"/><path d="M31 27l6 6M37 33c4-3 11-3 14 2-3 5-10 6-14 2l-4 4v-10z"/><circle cx="44" cy="35" r="1.4" fill="currentColor" stroke="none"/>',
};

String hex6(Color c) =>
    '#${[c.r, c.g, c.b].map((v) => (v * 255).round().toRadixString(16).padLeft(2, '0')).join()}';

Color mix(Color a, Color b, double k) => Color.lerp(a, b, k)!;

double luminance(Color c) => c.computeLuminance();

/// The model's first colour, used to tint its drawing.
Color toneOf(Model m, Catalogue cat) =>
    m.colourIds.isEmpty ? const Color(0xFF0C7782) : cat.colour(m.colourIds.first).hex;

/// Line drawing for a model without photo, in its first colour, darkened on
/// light backgrounds and lightened on dark ones so it stays readable.
Widget modelPic(BuildContext context, Model m, Catalogue cat, {double size = 64}) {
  final tone = toneOf(m, cat);
  final l = luminance(tone);
  final Color c = context.tp.dark
      ? (l < .12 ? mix(tone, Colors.white, .55) : tone)
      : (l > .4 ? mix(tone, Colors.black, .42) : tone);
  final key = pics.containsKey(m.icon) ? m.icon : (cat.category(m.category)?.icon ?? 'fish');
  final inner = (pics[key] ?? pics['fish']!).replaceAll('currentColor', hex6(c));
  final svg = '<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg" fill="none" stroke="${hex6(c)}" '
      'stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">$inner</svg>';
  return SvgPicture.string(svg, width: size, height: size);
}

/// Filament colour dot; silk multicolour shows as a diagonal gradient.
class Swatch extends StatelessWidget {
  const Swatch(this.colour, {super.key, this.size = 22});
  final TpColour colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = colour;
    return Tooltip(
      message: c.name,
      waitDuration: const Duration(milliseconds: 400),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.hex2 == null ? c.hex : null,
          gradient: c.hex2 == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.hex, c.hex2!],
                ),
          border: Border.all(color: Colors.black.withValues(alpha: .18), width: 2),
        ),
      ),
    );
  }
}
