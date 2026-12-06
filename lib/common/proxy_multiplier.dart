import 'package:fl_clash/enum/enum.dart';

/// Semantic tier for a proxy node's traffic billing multiplier.
enum ProxyMultiplierTier {
  /// Free / charity / 0x traffic nodes.
  free,

  /// Discounted multiplier (< 1x, e.g. 0.2x, 0.5x, 0.8x).
  low,

  /// Standard 1x billing (explicit 1x or default when unspecified).
  normal,

  /// Moderately elevated multiplier (> 1x and <= 2x, e.g. 1.5x, 2x).
  elevated,

  /// High multiplier (> 2x, e.g. 3x, 5x, 10x).
  high,
}

/// Parsed traffic multiplier and cleaned display name for a proxy card.
///
/// The raw `proxy.name` is never mutated; [displayName] is used purely for UI
/// presentation while all core/selection/delay operations continue using the
/// original name.
class ProxyMultiplierInfo {
  final String displayName;

  /// Effective traffic multiplier, or `null` when the entry is not a billable
  /// proxy node (e.g. proxy groups, built-in `DIRECT`/`REJECT`, or airport
  /// status info entries).
  final double? rate;

  /// Whether the multiplier came from an explicit rate token or free/charity
  /// keyword rather than the default `1x` fallback.
  final bool isExplicit;

  const ProxyMultiplierInfo({
    required this.displayName,
    required this.rate,
    required this.isExplicit,
  });

  bool get hasBadge => rate != null;

  ProxyMultiplierTier? get tier {
    final value = rate;
    if (value == null) return null;
    if (value == 0) return ProxyMultiplierTier.free;
    if (value < 1) return ProxyMultiplierTier.low;
    if (value == 1) return ProxyMultiplierTier.normal;
    if (value <= 2) return ProxyMultiplierTier.elevated;
    return ProxyMultiplierTier.high;
  }

  /// Formatted badge text, e.g. `0x`, `0.5x`, `1x`, `1.5x`, `2x`, `5x`.
  String get badgeLabel {
    final value = rate;
    if (value == null) return '';
    if (value == 0) return '0x';
    if (value == value.roundToDouble()) {
      return '${value.toInt()}x';
    }
    var text = value.toStringAsFixed(3);
    while (text.contains('.') && (text.endsWith('0') || text.endsWith('.'))) {
      text = text.substring(0, text.length - 1);
    }
    return '${text}x';
  }
}

const double _maxValidMultiplier = 50.0;

const Set<String> _nonBillableNames = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'COMPATIBLE',
};

const Set<String> _nonBillableTypes = {
  'direct',
  'reject',
  'rejectdrop',
  'pass',
  'compatible',
};

/// Dummy informational rows commonly injected by subscription providers.
final RegExp _infoRowRe = RegExp(
  r'(?:剩余流量|套餐到期|到期时间|过期时间|距离下次重置|重置剩余|流量重置|已用流量|可用流量|官网地址|最新网址|订阅更新|更新订阅|节点失效|(?:到期|过期|剩余|官网|重置|订阅)\s*[:：]|Traffic\s*Remaining|Expire\s*Date|Next\s*Reset)',
  caseSensitive: false,
);

/// Paired bracket characters: opening -> matching closing.
const Map<String, String> _bracketPairs = {
  '(': ')',
  '[': ']',
  '{': '}',
  '<': '>',
  '（': '）',
  '【': '】',
  '「': '」',
  '『': '』',
  '《': '》',
  '〔': '〕',
  '〖': '〗',
};

/// Numeric value pattern: 0, 0.xxx, 1..99(.xxx), or .xx (rejects zero-padded
/// integers such as 01, 02, 08 which are server indices like X01 / W02).
const String _numPattern =
    r'(?:0(?:\.\d{1,3})?|[1-9]\d?(?:\.\d{1,3})?|\.\d{1,2})';

/// Core multiplier expression (without outer boundaries or brackets).
const String _coreMultiplierExpr =
    // 1. Explicit label prefix: 倍率1.5 / 倍率:2x / 流量倍率 0.5倍 / rate:1.5 / ratio=0.8 / mult:2
    r'(?:(?:流量)?(?:倍率|计费|扣费|费率)|rate|ratio|mult(?:iplier)?)\s*[:=]?\s*'
    '(?<v1>$_numPattern)'
    r'\s*(?:[xX×*]|倍(?:率|流量|计费|扣费)?)?'
    r'|'
    // 2. Number + suffix: 0.8x / 1.5X / 2× / 0.5* / 1.5倍 / 0.5倍率 / 2倍流量 / 0.5X倍率 / 5x流量 / 0.5x计费 / 1.5 rate
    '(?<v2>$_numPattern)'
    r'(?:\s*(?:[xX×*](?:倍率?|率|流量|计费|扣费)?|倍(?:率|流量|计费|扣费)?(?![速线通网])|(?:rate|ratio)\b))'
    r'|'
    // 3. Prefix symbol + number: x0.8 / X1.5 / ×2 / *0.5 / x 1.5 / × 2 / x0.5倍 / x2流量
    r'(?<pfx>[xX×*])(?<psp>\s*)'
    '(?<v3>$_numPattern)'
    r'(?:\s*(?:倍(?:率|流量|计费|扣费)?|流量))?';

/// Pure Chinese zero-multiplier tokens (stripped from title like `0x`).
const String _zeroTokenExpr = r'(?:零倍率|零倍|无倍率|免倍率)';

/// Whole paired-bracket patterns (each opener paired strictly with its twin).
final List<RegExp> _wrappedPatterns = _bracketPairs.entries.map((entry) {
  final open = RegExp.escape(entry.key);
  final close = RegExp.escape(entry.value);
  return RegExp(
    '$open\\s*(?:(?<z>$_zeroTokenExpr)|$_coreMultiplierExpr)\\s*$close',
    caseSensitive: false,
    unicode: true,
  );
}).toList(growable: false);

/// Standalone token pattern with strict word/number boundaries.
final RegExp _standalonePattern = RegExp(
  r'(?<![A-Za-z0-9_.])'
  '(?:(?<z>$_zeroTokenExpr)|$_coreMultiplierExpr)'
  r'(?![A-Za-z0-9_.])',
  caseSensitive: false,
  unicode: true,
);

/// Free / charity keywords (fallback to 0x when no numeric multiplier exists;
/// kept in display name to preserve node identity).
final RegExp _freeKeywordCnRe = RegExp(
  r'(?:公益|免费|免流|不计流量|不扣流量|不计费|不扣费|白嫖)',
);
final RegExp _freeKeywordEnRe = RegExp(
  r'(?<![A-Za-z0-9_])(?:free(?!\s*bsd)|charity|zero[\s-]?rate|no[\s-]?traffic)(?![A-Za-z0-9_])',
  caseSensitive: false,
);

/// Separators commonly placed around tags in airport node names.
const String _sepChars = r'|｜丨︱│┃\-–—_·•‧・/\\,，、;；:：~～';
final RegExp _trailingSepRe = RegExp('(?:\\s*[$_sepChars]\\s*)+\$');
final RegExp _leadingSepRe = RegExp('^(?:\\s*[$_sepChars]\\s*)+');
final RegExp _trailingOpenBracketRe = RegExp(r'[(\[{<（【「『《〔〖]\s*$');
final RegExp _leadingCloseBracketRe = RegExp(r'^\s*[)\]}>）】」』》〕〗]');
final RegExp _emptyBracketsRe = RegExp(
  r'(?:\(\s*\)|\[\s*\]|\{\s*\}|<\s*>|（\s*）|【\s*】|「\s*」|『\s*』|《\s*》|〔\s*〕|〖\s*〗)',
);
final RegExp _multiSpaceRe = RegExp(r'\s{2,}');

/// Normalizes fullwidth digits/symbols to ASCII 1:1 (preserving exact code-unit
/// indices so slices on the original string stay exact even with emoji).
String _normalizeForMatch(String input) {
  final codes = input.codeUnits;
  StringBuffer? buf;
  for (var i = 0; i < codes.length; i++) {
    final c = codes[i];
    int mapped = c;
    if (c >= 0xFF10 && c <= 0xFF19) {
      mapped = c - 0xFF10 + 0x30; // ０-９ -> 0-9
    } else if (c == 0xFF0E) {
      mapped = 0x2E; // ． -> .
    } else if (c == 0xFF58) {
      mapped = 0x78; // ｘ -> x
    } else if (c == 0xFF38) {
      mapped = 0x58; // Ｘ -> X
    } else if (c == 0xFF0A || c == 0x2217) {
      mapped = 0x2A; // ＊ / ∗ -> *
    } else if (c == 0x2715 || c == 0x2716) {
      mapped = 0x00D7; // ✕ / ✖ -> ×
    } else if (c == 0xFF1A) {
      mapped = 0x3A; // ： -> :
    } else if (c == 0xFF1D) {
      mapped = 0x3D; // ＝ -> =
    }
    if (mapped != c) {
      buf ??= StringBuffer(input.substring(0, i));
      buf.writeCharCode(mapped);
    } else if (buf != null) {
      buf.writeCharCode(c);
    }
  }
  return buf?.toString() ?? input;
}

bool _isDigitCode(int code) => code >= 0x30 && code <= 0x39;

bool _isFalsePositive(
  String normalized,
  RegExpMatch match, {
  required bool wrapped,
}) {
  final start = match.start;
  final end = match.end;
  final rawSlice = normalized.substring(start, end);
  final core = wrapped && rawSlice.length >= 2
      ? rawSlice.substring(1, rawSlice.length - 1).trim()
      : rawSlice.trim();

  // Guard against architecture tokens: x32, x64, x86 (even when bracketed).
  if (RegExp(r'^[xX]\s*(?:32|64|86)$').hasMatch(core)) {
    return true;
  }

  // Guard against uppercase "X 2" (e.g. server line "香港 X 2"), while still
  // allowing "x 2", "× 2", "X 0.5", "X 1.5", tight "X2", and bracketed "[X 2]".
  final pfx = match.namedGroup('pfx');
  final psp = match.namedGroup('psp');
  final v3 = match.namedGroup('v3');
  if (!wrapped &&
      pfx == 'X' &&
      psp != null &&
      psp.isNotEmpty &&
      v3 != null &&
      !v3.contains('.')) {
    return true;
  }

  // Guard against "3X-UI" / "3x-ui" panel names.
  final tail = normalized.substring(end);
  if (!wrapped && RegExp(r'^[-–—]ui\b', caseSensitive: false).hasMatch(tail)) {
    return true;
  }

  // Guard against double asterisks like "**2" or "2**".
  if (!wrapped &&
      core.startsWith('*') &&
      start > 0 &&
      normalized[start - 1] == '*') {
    return true;
  }
  if (!wrapped &&
      core.endsWith('*') &&
      end < normalized.length &&
      normalized[end] == '*') {
    return true;
  }

  // Guard against dimension/bandwidth expressions like "1080x1920", "4x4",
  // "2x10G" where digits appear directly on both sides of x/×/*.
  if (!wrapped &&
      start > 0 &&
      _isDigitCode(normalized.codeUnitAt(start - 1)) &&
      RegExp(r'^[xX×*]').hasMatch(core)) {
    return true;
  }
  if (!wrapped &&
      end < normalized.length &&
      _isDigitCode(normalized.codeUnitAt(end)) &&
      RegExp(r'[xX×*]$').hasMatch(core)) {
    return true;
  }

  return false;
}

double? _extractRate(RegExpMatch match) {
  if (match.namedGroup('z') != null) {
    return 0.0;
  }
  final raw =
      match.namedGroup('v1') ??
      match.namedGroup('v2') ??
      match.namedGroup('v3');
  if (raw == null) return null;
  final normalizedNum = raw.startsWith('.') ? '0$raw' : raw;
  final value = double.tryParse(normalizedNum);
  if (value == null || !value.isFinite) return null;
  if (value < 0 || value > _maxValidMultiplier) return null;
  return (value * 1000).roundToDouble() / 1000;
}

const String _barSepChars = '|｜丨︱│┃';

int _separatorPriority(String rawSep) {
  final trimmed = rawSep.trim();
  if (trimmed.isEmpty) return 0;
  if (_barSepChars.contains(trimmed[0])) return 3;
  final hasSpace = rawSep.length > trimmed.length;
  return hasSpace ? 2 : 1;
}

String _stripMatchAndClean(String rawName, int start, int end) {
  final before = rawName.substring(0, start);
  final after = rawName.substring(end);

  final leftSepMatch = _trailingSepRe.firstMatch(before);
  final rightSepMatch = _leadingSepRe.firstMatch(after);
  final beforeEndsOpenBracket = _trailingOpenBracketRe.hasMatch(before);
  final afterStartsCloseBracket = _leadingCloseBracketRe.hasMatch(after);

  String joined;
  if (beforeEndsOpenBracket && afterStartsCloseBracket) {
    // Inner token was the only item inside brackets: keep brackets for final
    // empty-bracket cleanup, and clean any separator outside if needed.
    joined = '${before.trimRight()}${after.trimLeft()}';
  } else if (beforeEndsOpenBracket) {
    // e.g. "[1.5x | IEPL]" -> "[IEPL]"
    final cleanAfter = rightSepMatch != null
        ? after.substring(rightSepMatch.end)
        : after.trimLeft();
    joined = '${before.trimRight()}$cleanAfter';
  } else if (afterStartsCloseBracket) {
    // e.g. "[IEPL | 1.5x]" -> "[IEPL]"
    final cleanBefore = leftSepMatch != null
        ? before.substring(0, leftSepMatch.start)
        : before.trimRight();
    joined = '$cleanBefore${after.trimLeft()}';
  } else if (after.trim().isEmpty) {
    // Tail position: "香港W08 | x0.8" -> "香港W08"
    joined = leftSepMatch != null
        ? before.substring(0, leftSepMatch.start)
        : before;
  } else if (before.trim().isEmpty) {
    // Head position: "[2x] 新加坡W02" -> "新加坡W02"
    joined = rightSepMatch != null ? after.substring(rightSepMatch.end) : after;
  } else if (leftSepMatch != null && rightSepMatch != null) {
    // Middle position flanked by separators: preserve the higher-precedence
    // structural separator (e.g. "新加坡01-0.1倍 | 电信" -> "新加坡01 | 电信").
    final cleanBefore = before.substring(0, leftSepMatch.start).trimRight();
    final cleanAfter = after.substring(rightSepMatch.end).trimLeft();
    final leftRaw = leftSepMatch.group(0)!;
    final rightRaw = rightSepMatch.group(0)!;
    final chosenRaw =
        _separatorPriority(rightRaw) > _separatorPriority(leftRaw)
        ? rightRaw
        : leftRaw;
    final sepSample = chosenRaw.trim();
    final primarySep = sepSample.isNotEmpty ? sepSample[0] : '|';
    final hasSpace = chosenRaw.length > sepSample.length;
    joined = hasSpace
        ? '$cleanBefore $primarySep $cleanAfter'
        : '$cleanBefore$primarySep$cleanAfter';
  } else if (leftSepMatch != null) {
    // Separator only on left: "日本 - 1.5x IEPL" -> "日本 IEPL"
    final cleanBefore = before.substring(0, leftSepMatch.start).trimRight();
    joined = '$cleanBefore ${after.trimLeft()}';
  } else if (rightSepMatch != null) {
    // Separator only on right: "日本 1.5x - IEPL" -> "日本 IEPL"
    final cleanAfter = after.substring(rightSepMatch.end).trimLeft();
    joined = '${before.trimRight()} $cleanAfter';
  } else {
    // Plain spaces around token: "日本 1.5x IEPL" -> "日本 IEPL"
    final needSpace =
        before.isNotEmpty &&
        after.isNotEmpty &&
        !before.endsWith(' ') &&
        !after.startsWith(' ');
    joined = needSpace ? '$before $after' : '$before$after';
  }

  // Clean any emptied paired brackets and collapse leftover separators/spaces.
  var cleaned = joined;
  while (_emptyBracketsRe.hasMatch(cleaned)) {
    cleaned = cleaned.replaceAll(_emptyBracketsRe, ' ');
  }
  cleaned = cleaned
      .replaceAll(_trailingSepRe, '')
      .replaceAll(_leadingSepRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();

  return cleaned.isEmpty ? rawName : cleaned;
}

/// Parses the traffic multiplier of a proxy node and returns its cleaned
/// display name.
///
/// - Proxy groups, built-in entries (`DIRECT`, `REJECT`, etc.), and airport
///   status/info rows return `rate = null` (no multiplier badge).
/// - Nodes with explicit numeric or zero-multiplier tokens have that token
///   cleanly stripped from [ProxyMultiplierInfo.displayName].
/// - Nodes without an explicit numeric multiplier that contain free/charity
///   keywords (e.g. `免费`, `公益`, `Free`) default to `0x` while preserving
///   their descriptive name.
/// - All other real proxy nodes default to `1x`.
ProxyMultiplierInfo parseProxyMultiplier(
  String rawName, {
  bool isGroup = false,
  String? proxyType,
}) {
  final trimmed = rawName.trim();
  if (trimmed.isEmpty) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: null,
      isExplicit: false,
    );
  }

  final typeLower = proxyType?.toLowerCase();
  final resolvedIsGroup =
      isGroup ||
      (proxyType != null && GroupTypeExtension.getGroupType(proxyType) != null);
  if (resolvedIsGroup ||
      _nonBillableNames.contains(trimmed.toUpperCase()) ||
      (typeLower != null && _nonBillableTypes.contains(typeLower)) ||
      _infoRowRe.hasMatch(trimmed)) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: null,
      isExplicit: false,
    );
  }

  final normalized = _normalizeForMatch(rawName);

  // Pass 1: Whole paired-bracket matches (e.g. "[x0.8]", "(1.5倍)", "【倍率:2】").
  for (final pattern in _wrappedPatterns) {
    for (final match in pattern.allMatches(normalized)) {
      if (_isFalsePositive(normalized, match, wrapped: true)) continue;
      final rate = _extractRate(match);
      if (rate != null) {
        return ProxyMultiplierInfo(
          displayName: _stripMatchAndClean(rawName, match.start, match.end),
          rate: rate,
          isExplicit: true,
        );
      }
    }
  }

  // Pass 2: Standalone token matches (including inside multi-item brackets).
  for (final match in _standalonePattern.allMatches(normalized)) {
    if (_isFalsePositive(normalized, match, wrapped: false)) continue;
    final rate = _extractRate(match);
    if (rate != null) {
      return ProxyMultiplierInfo(
        displayName: _stripMatchAndClean(rawName, match.start, match.end),
        rate: rate,
        isExplicit: true,
      );
    }
  }

  // Pass 3: Free / charity keywords -> 0x (keep keyword in display name).
  if (_freeKeywordCnRe.hasMatch(normalized) ||
      _freeKeywordEnRe.hasMatch(normalized)) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: 0.0,
      isExplicit: true,
    );
  }

  // Default for real proxy nodes without explicit multiplier: 1x.
  return ProxyMultiplierInfo(
    displayName: rawName,
    rate: 1.0,
    isExplicit: false,
  );
}
