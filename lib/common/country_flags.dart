import 'dart:ui';

import 'package:prism_ui/color.dart' show ColorStyle;
import 'package:prism_ui/hct/hct.dart';
import 'package:prism_ui/theme_data.dart' show ColorScheme;

/// The five curated halo ring tones for circular country flags.
enum CountryFlagTone { grey, red, blue, yellow, green }

const _availableCountryFlags = <String>{
  'ac', 'ad', 'ae', 'af', 'ag', 'ai', 'al', 'am', 'an', 'ao', 'aq', 'ar',
  'as', 'at', 'au', 'aw', 'ax', 'az', 'ba', 'bb', 'bd', 'be', 'bf', 'bg',
  'bh', 'bi', 'bj', 'bl', 'bm', 'bn', 'bo', 'bq', 'br', 'bs', 'bt', 'bv',
  'bw', 'by', 'bz', 'ca', 'cc', 'cd', 'cf', 'cg', 'ch', 'ci', 'ck', 'cl',
  'cm', 'cn', 'co', 'cp', 'cq', 'cr', 'cu', 'cv', 'cw', 'cx', 'cy', 'cz',
  'de', 'dg', 'dj', 'dk', 'dm', 'do', 'dz', 'ea', 'ec', 'ee', 'eg', 'eh',
  'er', 'es', 'et', 'eu', 'fi', 'fj', 'fk', 'fm', 'fo', 'fr', 'fx', 'ga',
  'gb', 'gd', 'ge', 'gf', 'gg', 'gh', 'gi', 'gl', 'gm', 'gn', 'gp', 'gq',
  'gr', 'gs', 'gt', 'gu', 'gw', 'gy', 'hk', 'hm', 'hn', 'hr', 'ht', 'hu',
  'ic', 'id', 'ie', 'il', 'im', 'in', 'io', 'iq', 'ir', 'is', 'it', 'je',
  'jm', 'jo', 'jp', 'ke', 'kg', 'kh', 'ki', 'km', 'kn', 'kp', 'kr', 'kw',
  'ky', 'kz', 'la', 'lb', 'lc', 'li', 'lk', 'lr', 'ls', 'lt', 'lu', 'lv',
  'ly', 'ma', 'mc', 'md', 'me', 'mf', 'mg', 'mh', 'mk', 'ml', 'mm', 'mn',
  'mo', 'mp', 'mq', 'mr', 'ms', 'mt', 'mu', 'mv', 'mw', 'mx', 'my', 'mz',
  'na', 'nc', 'ne', 'nf', 'ng', 'ni', 'nl', 'no', 'np', 'nr', 'nu', 'nz',
  'om', 'pa', 'pe', 'pf', 'pg', 'ph', 'pk', 'pl', 'pm', 'pn', 'pr', 'ps',
  'pt', 'pw', 'py', 'qa', 're', 'ro', 'rs', 'ru', 'rw', 'sa', 'sb', 'sc',
  'sd', 'se', 'sg', 'sh', 'si', 'sj', 'sk', 'sl', 'sm', 'sn', 'so', 'sr',
  'ss', 'st', 'su', 'sv', 'sx', 'sy', 'sz', 'ta', 'tc', 'td', 'tf', 'tg',
  'th', 'tj', 'tk', 'tl', 'tm', 'tn', 'to', 'tr', 'tt', 'tv', 'tw', 'tz',
  'ua', 'ug', 'uk', 'um', 'un', 'us', 'uy', 'uz', 'va', 'vc', 've', 'vg',
  'vi', 'vn', 'vu', 'wf', 'ws', 'xk', 'xx', 'ye', 'yt', 'yu', 'za', 'zm',
  'zw',
};

const _redFlags = <String>{
  'ad', 'af', 'ag', 'al', 'ao', 'at', 'be', 'bh', 'bm', 'by', 'ca', 'ch',
  'cl', 'cn', 'cq', 'dk', 'es', 'gb', 'gl', 'hk', 'id', 'im', 'kg', 'lb',
  'li', 'lr', 'lv', 'ma', 'mc', 'md', 'me', 'mk', 'mn', 'mt', 'mv', 'my',
  'np', 'om', 'pe', 'pf', 'pg', 'pl', 'pr', 'pt', 'qa', 'ro', 'sg', 'su',
  'td', 'tl', 'tn', 'to', 'tr', 'tt', 'ug', 'uk', 'um', 'us', 'vn', 'wf',
  'ws',
};

const _blueFlags = <String>{
  'ac', 'ai', 'an', 'aq', 'ar', 'as', 'au', 'aw', 'ax', 'az', 'ba', 'bb',
  'bq', 'bs', 'bv', 'bw', 'bz', 'cd', 'ck', 'cp', 'cr', 'cu', 'cv', 'cw',
  'cx', 'cz', 'dg', 'do', 'er', 'eu', 'fj', 'fk', 'fm', 'fo', 'fr', 'fx',
  'ga', 'gp', 'gq', 'gr', 'gs', 'gt', 'gu', 'hm', 'hn', 'hr', 'ht', 'io',
  'is', 'kh', 'ki', 'km', 'kp', 'ky', 'kz', 'la', 'lc', 'ls', 'lu', 'mf',
  'mh', 'mp', 'ms', 'ni', 'nl', 'no', 'nr', 'nz', 'pa', 'ph', 'pm', 'pn',
  'pw', 'py', 're', 'rs', 'ru', 'rw', 'se', 'sh', 'si', 'sj', 'sk', 'sl',
  'sm', 'so', 'sv', 'sx', 'sz', 'ta', 'tc', 'tf', 'th', 'tk', 'tv', 'tw',
  'tz', 'un', 've', 'vg', 'xk', 'yu', 'za',
};

const _yellowFlags = <String>{
  'am', 'bn', 'bt', 'cf', 'co', 'de', 'ec', 'gf', 'ic', 'ie', 'lk', 'mz',
  'nu', 'ua', 'va', 'vc',
};

const _greenFlags = <String>{
  'ae', 'bd', 'bf', 'bg', 'bi', 'bj', 'bo', 'br', 'cc', 'cg', 'ci', 'cm',
  'dj', 'dm', 'dz', 'eh', 'et', 'gd', 'gh', 'gm', 'gn', 'gw', 'gy', 'hu',
  'in', 'ir', 'it', 'jm', 'jo', 'ke', 'kn', 'kw', 'lt', 'ly', 'mg', 'ml',
  'mm', 'mo', 'mq', 'mr', 'mu', 'mw', 'mx', 'na', 'nc', 'ne', 'nf', 'ng',
  'pk', 'ps', 'sa', 'sb', 'sc', 'sd', 'sn', 'sr', 'ss', 'st', 'tg', 'tj',
  'tm', 'uz', 'vu', 'zm', 'zw',
};

/// Sampled 8-direction perimeter color tokens (0..315 deg clockwise from 3 o'clock)
/// for each bundled SVG flag: r=red, b=blue, g=green, y=yellow/gold, s=white/silver, k=slate/black.
const _flagEdgePatterns = <String, String>{
  'ac': 'bbbbbrbb', 'ad': 'rrybbbyr', 'ae': 'skkrrrgg', 'af': 'ggrkkkrg',
  'ag': 'rrrrrkkk', 'ai': 'bbbbbrbb', 'al': 'rrrrrrrr', 'am': 'byyybrrr',
  'an': 'bsrsbsrs', 'ao': 'kkkkkrrr', 'aq': 'bbbbbbbb', 'ar': 'sbbbsbbb',
  'as': 'ssbbrbbs', 'at': 'srrrsrrr', 'au': 'bbbbbrbb', 'aw': 'bbbbbbbb',
  'ax': 'rbbyrybb', 'az': 'rgggrbbb', 'ba': 'bybbbyyy', 'bb': 'bbybbbyb',
  'bd': 'gggggggg', 'be': 'rrykkkyr', 'bf': 'gggggrrr', 'bg': 'grrrgsss',
  'bh': 'rrrsssrr', 'bi': 'gsrsgsrs', 'bj': 'rrrgggyy', 'bl': 'ssssssss',
  'bm': 'rrrrrrrr', 'bn': 'ykyyysyy', 'bo': 'ygggyrrr', 'bq': 'bbbssyss',
  'br': 'gggggggg', 'bs': 'ybbbkbbb', 'bt': 'yyyyyyyy', 'bv': 'brrrbrrr',
  'bw': 'kbbbkbbb', 'by': 'rggsssrr', 'bz': 'bbrbbbrb', 'ca': 'rrsrrrsr',
  'cc': 'gggggygg', 'cd': 'bbbrbbbr', 'cf': 'gyrygbrb', 'cg': 'rrrygggy',
  'ch': 'rrrrrrrr', 'ci': 'ggsyyysg', 'ck': 'bbbbbrbb', 'cl': 'rrrrrbss',
  'cm': 'yyrgggry', 'cn': 'rrrrrrrr', 'co': 'brrrbyyy', 'cp': 'bbbbbbbb',
  'cq': 'rsrsryrs', 'cr': 'rsbsrsbs', 'cu': 'bbbbrrbs', 'cv': 'sbbbsbbb',
  'cw': 'bbbbbbbb', 'cx': 'gbbbbbgg', 'cy': 'ssssssss', 'cz': 'rrrrbbss',
  'de': 'ryyyrkkk', 'dg': 'bbsbsrsb', 'dj': 'ggggsbbb', 'dk': 'srrrsrrr',
  'dm': 'ygsgsgyg', 'do': 'sbsrsbsr', 'dz': 'sssgggss', 'ea': 'sskskssk',
  'ec': 'brrrbyyy', 'ee': 'kssskbbb', 'eg': 'skkksrrr', 'eh': 'sgggrrkk',
  'er': 'rbbrrrgg', 'es': 'yrrryrrr', 'et': 'yrrryggg', 'eu': 'bbbbbbbb',
  'fi': 'bsssbsss', 'fj': 'bbbbbrbb', 'fk': 'bbbbbrbb', 'fm': 'bbbbbbbb',
  'fo': 'rssbrbss', 'fr': 'rrsbbbsr', 'fx': 'rrsbbbsr', 'ga': 'ybbbyggg',
  'gb': 'rrrsrrrs', 'gd': 'gyryyyrg', 'ge': 'rsrsrsrs', 'gf': 'gyyyyygg',
  'gg': 'rsrsrsrs', 'gh': 'ygggyrrr', 'gi': 'srrrssss', 'gl': 'rrrrrsss',
  'gm': 'bgggbrrr', 'gn': 'ggyrrryg', 'gp': 'kkkkkbbb', 'gq': 'srrrbbgg',
  'gr': 'bsbsbsbs', 'gs': 'bbbbbrbb', 'gt': 'bbsbbbsb', 'gu': 'bbrbbbrb',
  'gw': 'gggrrryy', 'gy': 'sggyrrgg', 'hk': 'rrrrrrrr', 'hm': 'bbbbbrbb',
  'hn': 'sbbbsbbb', 'hr': 'sbbbsrrr', 'ht': 'rrrrrbbb', 'hu': 'sgggsrrr',
  'ic': 'yybsssby', 'id': 'sssssrrr', 'ie': 'yysgggsy', 'il': 'sbsbsbsb',
  'im': 'rrrrrrrr', 'in': 'sgggsyyy', 'io': 'bbsbsrsb', 'iq': 'skkksrrr',
  'ir': 'srrrsggg', 'is': 'rbbbrbbb', 'it': 'rrsgggsr', 'je': 'srsrsryr',
  'jm': 'kygykygy', 'jo': 'sgggrrkk', 'jp': 'ssssssss', 'ke': 'rgggrkkk',
  'kg': 'rrrrrrrr', 'kh': 'rbbbrbbb', 'ki': 'sbbbbrrr', 'km': 'rbbbsyyy',
  'kn': 'rrrkgggk', 'kp': 'rsbsrrbs', 'kr': 'ssssssss', 'kw': 'srrrkggg',
  'ky': 'bbbbbrbb', 'kz': 'bbbbbbbb', 'la': 'brrrbrrr', 'lb': 'srrrsrrr',
  'lc': 'bbbbbbbb', 'li': 'rrrrrbbb', 'lk': 'yryygyyr', 'lr': 'rrrrsbrr',
  'ls': 'sgggsbbb', 'lt': 'grrrgyyy', 'lu': 'sbbbsrrr', 'lv': 'srrrsrrr',
  'ly': 'kgggkrrr', 'ma': 'rrrrrrrr', 'mc': 'sssssrrr', 'md': 'rrybbbyr',
  'me': 'rryrrryr', 'mf': 'bbsbbsss', 'mg': 'gggsssrr', 'mh': 'bbbbbbby',
  'mk': 'yyyyyyyy', 'ml': 'rrygggyr', 'mm': 'grrrgyyy', 'mn': 'rrbrrrbr',
  'mo': 'gggggggg', 'mp': 'bbbbbbbb', 'mq': 'kkkkrrgg', 'mr': 'grrrgrrr',
  'ms': 'bbbbbrbb', 'mt': 'rrrsssrr', 'mu': 'ygggyrrr', 'mv': 'rrrrrrrr',
  'mw': 'rgggrkkk', 'mx': 'rrsgggsr', 'my': 'ssrssysr', 'mz': 'kyyyrrgg',
  'na': 'gggrbbbr', 'nc': 'rgggrbbb', 'ne': 'sgggsyyy', 'nf': 'ggsgggsg',
  'ng': 'ggsgggsg', 'ni': 'sbbbsbbb', 'nl': 'sbbbsrrr', 'no': 'brrrbrrr',
  'np': 'ssrrrrbs', 'nr': 'bbbbbbbb', 'nu': 'yyyyysyy', 'nz': 'bbbbbrbb',
  'om': 'rggrrrss', 'pa': 'sssbbsrr', 'pe': 'rrsrrrsr', 'pf': 'srrrsrrr',
  'pg': 'rrkkkrrr', 'ph': 'rrrrybbb', 'pk': 'gggsssgg', 'pl': 'rrrrrsss',
  'pm': 'bbbrssbb', 'pn': 'bbbbbrbb', 'pr': 'rrrrbbrs', 'ps': 'sgggrrkk',
  'pt': 'rrrgggrr', 'pw': 'bbbbbbbb', 'py': 'sbbbsrrr', 'qa': 'rrrsssrr',
  're': 'yrrrbbyy', 'ro': 'rrybbbyr', 'rs': 'bsssbrrr', 'ru': 'brrrbsss',
  'rw': 'ygggybbb', 'sa': 'gggggggg', 'sb': 'ggggbbbb', 'sc': 'rggrbbyr',
  'sd': 'skkkgrrr', 'se': 'ybbbybbb', 'sg': 'sssssrrr', 'sh': 'bbbbbrbb',
  'si': 'brrrbsss', 'sj': 'brrrbrrr', 'sk': 'brrrbsss', 'sl': 'sbbbsggg',
  'sm': 'bbbbbsss', 'sn': 'rrygggyr', 'so': 'bbbbbbbb', 'sr': 'rgggrggg',
  'ss': 'rgggbbkk', 'st': 'ygggrrgg', 'su': 'rrrrrrrr', 'sv': 'sbbbsbbb',
  'sx': 'bbbbrrrr', 'sy': 'skkksggg', 'sz': 'rbbbrbbb', 'ta': 'bbbbbrbb',
  'tc': 'bbbbbrbb', 'td': 'rrybbbyr', 'tf': 'bbbbbsbb', 'tg': 'ggggrrgy',
  'th': 'bsrsbsrs', 'tj': 'sgggsrrr', 'tk': 'bbbbbbbb', 'tl': 'rrrrkyrr',
  'tm': 'gggrgygg', 'tn': 'rrrrrrrr', 'to': 'rrrrrsrr', 'tr': 'rrrrrrrr',
  'tt': 'rkrrrkrr', 'tv': 'bbbbbrbb', 'tw': 'bbbbbbbb', 'tz': 'bbbkgggk',
  'ua': 'yyyyybbb', 'ug': 'kyrykyky', 'uk': 'rrrsrrrs', 'um': 'ssrssbsr',
  'un': 'bbbbbbbb', 'us': 'ssrssbsr', 'uy': 'bbsbbsss', 'uz': 'sgggsbbb',
  'va': 'sssyyyss', 'vc': 'ggybbbyg', 've': 'brrrbyyy', 'vg': 'bbbbbrbb',
  'vi': 'ssssssss', 'vn': 'rrrrrrrr', 'vu': 'kgggkrrr', 'wf': 'srrrrsrr',
  'ws': 'rrrrrbrr', 'xk': 'bbbbbbbb', 'xx': 'ssssssss', 'ye': 'skkksrrr',
  'yt': 'ssssssss', 'yu': 'srrrsbbb', 'za': 'gbbbkgrr', 'zm': 'ykrggggg',
  'zw': 'kygkssgy',
};

/// Returns the bundled circular SVG asset path for an ISO 3166-1 alpha-2 code.
String? countryFlagAsset(String? countryCode) {
  if (countryCode == null) return null;
  final code = countryCode.trim().toLowerCase();
  if (!_availableCountryFlags.contains(code)) return null;
  return 'assets/images/flags/$code.svg';
}

/// Returns the curated 5-tone border category for [countryCode].
///
/// White-rim or neutral flags (such as JP, KR, FI) resolve to
/// [CountryFlagTone.grey]; blue/white/red flags where white + blue exceed red
/// (such as FR, RU) resolve to [CountryFlagTone.blue]; green-heavy flags
/// (such as IT, MX, MR, BG, IR) resolve to [CountryFlagTone.green].
CountryFlagTone countryFlagTone(String? countryCode) {
  if (countryCode == null) return CountryFlagTone.grey;
  final code = countryCode.trim().toLowerCase();
  if (_redFlags.contains(code)) return CountryFlagTone.red;
  if (_blueFlags.contains(code)) return CountryFlagTone.blue;
  if (_yellowFlags.contains(code)) return CountryFlagTone.yellow;
  if (_greenFlags.contains(code)) return CountryFlagTone.green;
  return CountryFlagTone.grey;
}

double _maxHctChroma(double hue, double tone) =>
    Hct.from(hue, 150.0, tone).chroma;

/// Derives the solid circular backing disc and two-layer ambient bloom using
/// FlClash's capped HCT chroma discipline across all 4 [ColorStyle]s.
({Color ring, Color glow, Color innerGlow}) countryFlagRingColors(
  CountryFlagTone tone,
  ColorScheme colorScheme,
  ColorStyle style, {
  Color? seedColor,
}) {
  final isDark = colorScheme.brightness == Brightness.dark;
  final source = Hct.fromInt((seedColor ?? colorScheme.primary).toARGB32());
  final maxSourceChroma = _maxHctChroma(source.hue, source.tone);
  final chromaRatio = maxSourceChroma > 1.0
      ? clampDouble(source.chroma / maxSourceChroma, 0.0, 1.0)
      : 0.0;

  if (style == ColorStyle.monochrome || source.chroma < 8.0) {
    final disc = Color(Hct.from(0.0, 0.0, isDark ? 32.0 : 86.0).toInt());
    final glowAlpha = isDark ? 0.12 : 0.08;
    return (
      ring: disc,
      glow: disc.withValues(alpha: glowAlpha),
      innerGlow: disc.withValues(alpha: glowAlpha * 0.55),
    );
  }

  final targetTone = switch (style) {
    ColorStyle.soft => isDark
        ? clampDouble(source.tone * 0.25 + 34.0, 44.0, 56.0)
        : clampDouble(source.tone * 0.30 + 56.0, 72.0, 85.0),
    ColorStyle.vivid || ColorStyle.tinted => isDark
        ? clampDouble(source.tone * 0.35 + 32.0, 42.0, 62.0)
        : clampDouble(source.tone * 0.40 + 48.0, 66.0, 84.0),
    ColorStyle.monochrome => isDark ? 32.0 : 86.0,
  };

  if (tone == CountryFlagTone.grey) {
    final greyTone = isDark
        ? clampDouble(targetTone - 4.0, 36.0, 54.0)
        : clampDouble(targetTone + 2.0, 76.0, 88.0);
    final isTinted = style == ColorStyle.tinted;
    final greyChroma = isTinted
        ? clampDouble(source.chroma / 6.0, 4.0, 10.0)
        : 0.0;
    final disc = Color(
      Hct.from(isTinted ? source.hue : 0.0, greyChroma, greyTone).toInt(),
    );
    final glowAlpha = isDark ? 0.12 : 0.07;
    return (
      ring: disc,
      glow: disc.withValues(alpha: glowAlpha),
      innerGlow: disc.withValues(alpha: glowAlpha * 0.55),
    );
  }

  final canonicalHue = switch (tone) {
    CountryFlagTone.red => 25.0,
    CountryFlagTone.blue => 257.0,
    CountryFlagTone.green => 142.0,
    CountryFlagTone.yellow => 76.0,
    CountryFlagTone.grey => 0.0,
  };

  final chromaCap = switch (style) {
    ColorStyle.vivid => isDark ? 36.0 : 38.0,
    ColorStyle.tinted => isDark ? 30.0 : 32.0,
    ColorStyle.soft => 22.0,
    ColorStyle.monochrome => 0.0,
  };
  final chroma = chromaCap * (0.45 + 0.55 * chromaRatio);
  final glowAlpha = switch (style) {
    ColorStyle.vivid => isDark ? 0.20 : 0.15,
    ColorStyle.tinted => isDark ? 0.18 : 0.13,
    ColorStyle.soft => isDark ? 0.14 : 0.10,
    ColorStyle.monochrome => isDark ? 0.12 : 0.08,
  };

  final disc = Color(Hct.from(canonicalHue, chroma, targetTone).toInt());
  return (
    ring: disc,
    glow: disc.withValues(alpha: glowAlpha),
    innerGlow: disc.withValues(alpha: glowAlpha * 0.55),
  );
}

Color _edgeTokenColor(String token, bool isDark) {
  return switch (token) {
    'r' => isDark ? const Color(0xFFFF626A) : const Color(0xFFF04650),
    'b' => isDark ? const Color(0xFF56A6FF) : const Color(0xFF2D82F5),
    'g' => isDark ? const Color(0xFF48DF85) : const Color(0xFF22B25E),
    'y' => isDark ? const Color(0xFFFFC947) : const Color(0xFFEA9C16),
    'k' => isDark ? const Color(0xFF8D9CB2) : const Color(0xFF6B778A),
    _ => isDark ? const Color(0xFFB4C4DC) : const Color(0xFF8C9BB2),
  };
}

/// Derives the flag-edge adaptive conic-to-radial halo colors for [countryCode].
///
/// Uniform flags return a 1-element [colors] list so the painter can render a
/// direct radial gradient; multi-color flags return 8 clockwise perimeter
/// colors starting at 3 o'clock for a smooth sweep halo that dissolves outward.
({List<Color> colors, double peakAlpha, Color innerRim}) countryFlagHaloColors(
  String? countryCode,
  ColorScheme colorScheme,
  ColorStyle style, {
  Color? seedColor,
}) {
  final isDark = colorScheme.brightness == Brightness.dark;
  final source = Hct.fromInt((seedColor ?? colorScheme.primary).toARGB32());
  final isMonochrome = style == ColorStyle.monochrome || source.chroma < 8.0;

  if (isMonochrome) {
    final mono = isDark ? const Color(0xFFBAC4D4) : const Color(0xFF7B8799);
    return (
      colors: [mono],
      peakAlpha: isDark ? 0.48 : 0.38,
      innerRim: isDark ? const Color(0x00000000) : const Color(0x1E5A6B82),
    );
  }

  final code = countryCode?.trim().toLowerCase();
  final pattern = code != null ? _flagEdgePatterns[code] : null;
  final fallbackToken = switch (countryFlagTone(countryCode)) {
    CountryFlagTone.red => 'r',
    CountryFlagTone.blue => 'b',
    CountryFlagTone.green => 'g',
    CountryFlagTone.yellow => 'y',
    CountryFlagTone.grey => 's',
  };
  final effective = (pattern != null && pattern.length == 8)
      ? pattern
      : fallbackToken * 8;

  final softMix = style == ColorStyle.soft ? 0.18 : 0.0;
  final neutral = isDark ? const Color(0xFFB4C4DC) : const Color(0xFF8C9BB2);

  Color resolve(String token) {
    final base = _edgeTokenColor(token, isDark);
    return softMix > 0 ? Color.lerp(base, neutral, softMix)! : base;
  }

  final uniqueTokens = effective.split('').toSet();
  final colors = uniqueTokens.length == 1
      ? [resolve(uniqueTokens.first)]
      : [for (var i = 0; i < 8; i++) resolve(effective[i])];

  final peakAlpha = switch (style) {
    ColorStyle.vivid => isDark ? 0.66 : 0.56,
    ColorStyle.tinted => isDark ? 0.62 : 0.52,
    ColorStyle.soft => isDark ? 0.50 : 0.42,
    ColorStyle.monochrome => isDark ? 0.48 : 0.38,
  };

  final hasWhiteRim = uniqueTokens.contains('s');
  final innerRim = !isDark && hasWhiteRim
      ? const Color(0x225A6B82)
      : const Color(0x00000000);

  return (colors: colors, peakAlpha: peakAlpha, innerRim: innerRim);
}

List<double> _flagToneMatrix(
  double saturation,
  double contrast,
  double brightness,
) {
  final scale = brightness * contrast;
  final offset = brightness * 127.5 * (1.0 - contrast);
  final inv = 1.0 - saturation;
  final r = 0.2126 * inv;
  final g = 0.7152 * inv;
  final b = 0.0722 * inv;
  return [
    scale * (r + saturation),
    scale * g,
    scale * b,
    0,
    offset,
    scale * r,
    scale * (g + saturation),
    scale * b,
    0,
    offset,
    scale * r,
    scale * g,
    scale * (b + saturation),
    0,
    offset,
    0,
    0,
    0,
    1,
    0,
  ];
}

/// Derives the adaptive recoloring matrix for the flag SVG.
///
/// Flags preserve natural brightness and crisp whites in both light and dark
/// modes, only desaturating cleanly under [ColorStyle.monochrome].
({List<double> colorMatrix, Color tintVeil}) countryFlagOverlayStyle(
  ColorScheme colorScheme,
  ColorStyle style,
) {
  final isDark = colorScheme.brightness == Brightness.dark;
  final primary = Hct.fromInt(colorScheme.primary.toARGB32());
  final isAchromatic = style == ColorStyle.monochrome || primary.chroma < 8.0;

  final (saturation, contrast, brightness) = isAchromatic
      ? (0.04, 1.02, isDark ? 0.95 : 1.0)
      : switch (style) {
          ColorStyle.soft => (
            isDark ? 0.88 : 0.90,
            1.0,
            isDark ? 0.96 : 1.0,
          ),
          ColorStyle.tinted => (
            isDark ? 0.96 : 0.96,
            1.0,
            isDark ? 0.98 : 1.0,
          ),
          ColorStyle.vivid || ColorStyle.monochrome => (
            isDark ? 0.98 : 1.0,
            1.0,
            isDark ? 0.98 : 1.0,
          ),
        };

  return (
    colorMatrix: _flagToneMatrix(saturation, contrast, brightness),
    tintVeil: const Color(0x00000000),
  );
}

/// Whether [countryCode] has a white/silver outer edge segment.
bool countryFlagHasWhiteRim(String? countryCode) {
  final code = countryCode?.trim().toLowerCase();
  final pattern = code != null ? _flagEdgePatterns[code] : null;
  if (pattern != null && pattern.isNotEmpty) {
    return pattern.contains('s');
  }
  return countryFlagTone(countryCode) == CountryFlagTone.grey;
}

Color _morandiTokenColor(String token, bool isDark) {
  return switch (token) {
    'r' => isDark ? const Color(0xFFD96E76) : const Color(0xFFC4565E),
    'b' => isDark ? const Color(0xFF6894D4) : const Color(0xFF4C74AD),
    'g' => isDark ? const Color(0xFF66B882) : const Color(0xFF4B9B66),
    'y' => isDark ? const Color(0xFFDFB362) : const Color(0xFFC89846),
    'k' => isDark ? const Color(0xFF8F99A8) : const Color(0xFF748092),
    _ => isDark ? const Color(0xFFA6B5CA) : const Color(0xFF8E9DB2),
  };
}

/// Derives a calm, desaturated 2-tone diagonal aura for Plan 3.
({
  Color primary,
  Color secondary,
  double peakAlpha,
  Color innerRim,
  double gradientTilt,
})
countryFlagDualAuraColors(
  String? countryCode,
  ColorScheme colorScheme,
  ColorStyle style, {
  Color? seedColor,
}) {
  final isDark = colorScheme.brightness == Brightness.dark;
  final source = Hct.fromInt((seedColor ?? colorScheme.primary).toARGB32());
  final isMonochrome = style == ColorStyle.monochrome || source.chroma < 8.0;
  final hasWhiteRim = countryFlagHasWhiteRim(countryCode);
  final innerRim = !isDark && hasWhiteRim
      ? const Color(0x2956667E)
      : (isDark ? const Color(0x17FFFFFF) : const Color(0x0A000000));

  if (isMonochrome) {
    final mono = isDark ? const Color(0xFFAAB5C5) : const Color(0xFF7C889A);
    return (
      primary: mono,
      secondary: mono,
      peakAlpha: isDark ? 0.46 : 0.36,
      innerRim: innerRim,
      gradientTilt: 1.0,
    );
  }

  final code = countryCode?.trim().toLowerCase();
  final pattern = code != null ? _flagEdgePatterns[code] : null;
  final fallbackToken = switch (countryFlagTone(countryCode)) {
    CountryFlagTone.red => 'r',
    CountryFlagTone.blue => 'b',
    CountryFlagTone.green => 'g',
    CountryFlagTone.yellow => 'y',
    CountryFlagTone.grey => 's',
  };
  final effective = (pattern != null && pattern.length == 8)
      ? pattern
      : fallbackToken * 8;

  final counts = <String, int>{};
  for (var i = 0; i < effective.length; i++) {
    final ch = effective[i];
    counts[ch] = (counts[ch] ?? 0) + 1;
  }
  final chromatic = counts.entries
      .where((e) => e.key != 's' && e.key != 'k')
      .toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  late final Color c1;
  late final Color c2;
  var gradientTilt = 1.0;
  if (code == 'jp') {
    c1 = isDark ? const Color(0xFFA9B8CE) : const Color(0xFF93A1B5);
    c2 = isDark ? const Color(0xFFCFA5AC) : const Color(0xFFB58D94);
  } else if (code == 'kr') {
    c1 = isDark ? const Color(0xFFA4B5CC) : const Color(0xFF8D9DB3);
    c2 = isDark ? const Color(0xFFB8BDD2) : const Color(0xFF9EA4B8);
  } else if (code == 'sg') {
    c1 = isDark ? const Color(0xFFDC7B84) : const Color(0xFFC96670);
    c2 = isDark ? const Color(0xFFA6B5CA) : const Color(0xFF9EACC0);
    gradientTilt = 0.42;
  } else if (chromatic.length >= 2) {
    c1 = _morandiTokenColor(chromatic[0].key, isDark);
    c2 = _morandiTokenColor(chromatic[1].key, isDark);
  } else if (chromatic.length == 1) {
    final tok = chromatic.first.key;
    c1 = _morandiTokenColor(tok, isDark);
    c2 = switch (tok) {
      'r' => isDark ? const Color(0xFFE69578) : const Color(0xFFD27962),
      'b' => isDark ? const Color(0xFF85AEE6) : const Color(0xFF658EC8),
      'g' => isDark ? const Color(0xFFA4CC72) : const Color(0xFF8AB25A),
      'y' => isDark ? const Color(0xFFE8C47A) : const Color(0xFFD4AC60),
      _ => _morandiTokenColor('s', isDark),
    };
  } else {
    c1 = _morandiTokenColor('s', isDark);
    c2 = _morandiTokenColor('k', isDark);
  }

  final softMix = style == ColorStyle.soft ? 0.22 : 0.0;
  final neutral = isDark ? const Color(0xFFA6B5CA) : const Color(0xFF8E9DB2);
  final primary = softMix > 0 ? Color.lerp(c1, neutral, softMix)! : c1;
  final secondary = softMix > 0 ? Color.lerp(c2, neutral, softMix)! : c2;

  final peakAlpha = switch (style) {
    ColorStyle.vivid => isDark ? 0.60 : 0.50,
    ColorStyle.tinted => isDark ? 0.56 : 0.46,
    ColorStyle.soft => isDark ? 0.46 : 0.38,
    ColorStyle.monochrome => isDark ? 0.46 : 0.36,
  };

  return (
    primary: primary,
    secondary: secondary,
    peakAlpha: peakAlpha,
    innerRim: innerRim,
    gradientTilt: gradientTilt,
  );
}
