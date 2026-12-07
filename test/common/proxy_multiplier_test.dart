import 'package:fl_clash/common/proxy_multiplier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseProxyMultiplier - explicit numeric formats', () {
    final cases = <String, (double, String, String)>{
      // (expectedRate, expectedBadge, expectedDisplayName)
      '🇭🇰 香港W08 | x0.8': (0.8, '0.8x', '🇭🇰 香港W08'),
      '🇺🇸 美国W01 | IEPL | x1.5': (1.5, '1.5x', '🇺🇸 美国W01 | IEPL'),
      '🇸🇬 新加坡W02 | IEPL | 2x': (2.0, '2x', '🇸🇬 新加坡W02 | IEPL'),
      '🇯🇵 日本 01 | X2.0': (2.0, '2x', '🇯🇵 日本 01'),
      '🇹🇼 台湾 ×0.5': (0.5, '0.5x', '🇹🇼 台湾'),
      '🇰🇷 韩国 0.25×': (0.25, '0.25x', '🇰🇷 韩国'),
      '🇩🇪 德国W01 - *2.5': (2.5, '2.5x', '🇩🇪 德国W01'),
      '🇫🇷 法国 0.1*': (0.1, '0.1x', '🇫🇷 法国'),
      '🇬🇧 英国 .5x': (0.5, '0.5x', '🇬🇧 英国'),
      '🇬🇧 英国 x.8': (0.8, '0.8x', '🇬🇧 英国'),
      '🇭🇰 香港 .125x': (0.125, '0.125x', '🇭🇰 香港'),
      '🇭🇰 香港 0.001x': (0.001, '0.001x', '🇭🇰 香港'),
      '🇯🇵 日本 0.0001x': (0.0001, '0.0001x', '🇯🇵 日本'),
      '🇭🇰 香港 ×0.5x': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 x1.5x': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 ×2×': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 0.5\u200Bx': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港\u200B1.5倍': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港x0.8': (0.8, '0.8x', '🇭🇰 香港'),
      '🇭🇰 香港0.8x': (0.8, '0.8x', '🇭🇰 香港'),
      '0.5x香港01': (0.5, '0.5x', '香港01'),
      '🇺🇸 美国 1.5x 01': (1.5, '1.5x', '🇺🇸 美国 01'),
      '🇭🇰 香港 01 x0.8': (0.8, '0.8x', '🇭🇰 香港 01'),
      '🇯🇵 日本 01 ×2': (2.0, '2x', '🇯🇵 日本 01'),
      '🇭🇰 香港 2x 10G': (2.0, '2x', '🇭🇰 香港 10G'),
      // Glued CJK & Latin boundaries
      '🇭🇰 香港 0.5倍IEPL': (0.5, '0.5x', '🇭🇰 香港 IEPL'),
      '🇭🇰 香港01倍率2': (2.0, '2x', '🇭🇰 香港01'),
      '🇺🇸 美国IEPL倍率0.5': (0.5, '0.5x', '🇺🇸 美国IEPL'),
      '🇯🇵 日本W02倍率:1.5': (1.5, '1.5x', '🇯🇵 日本W02'),
      '🇸🇬 新加坡IPLC2倍': (2.0, '2x', '🇸🇬 新加坡IPLC'),
      '🇺🇸 美国IEPL0.5x': (0.5, '0.5x', '🇺🇸 美国IEPL'),
      '🇭🇰 香港US1.5x': (1.5, '1.5x', '🇭🇰 香港US'),
      // Chinese formats (Simplified & Traditional) & zero orphaned labels
      '🇯🇵 日本 01 [0.5倍]': (0.5, '0.5x', '🇯🇵 日本 01'),
      '🇸🇬 新加坡 2倍': (2.0, '2x', '🇸🇬 新加坡'),
      '🇺🇸 美国 1.5倍率': (1.5, '1.5x', '🇺🇸 美国'),
      '🇹🇼 台湾【倍率:3】IPLC': (3.0, '3x', '🇹🇼 台湾 IPLC'),
      '🇰🇷 韩国 倍率：0.8': (0.8, '0.8x', '🇰🇷 韩国'),
      '🇭🇰 香港 流量倍率 2x': (2.0, '2x', '🇭🇰 香港'),
      '🇯🇵 日本 0.2倍计费': (0.2, '0.2x', '🇯🇵 日本'),
      '🇺🇸 美国 2倍扣费': (2.0, '2x', '🇺🇸 美国'),
      '🇸🇬 新加坡 0.5X倍率': (0.5, '0.5x', '🇸🇬 新加坡'),
      '🇯🇵 日本 01 | 5x流量': (5.0, '5x', '🇯🇵 日本 01'),
      '🇭🇰 香港 0.5x计费': (0.5, '0.5x', '🇭🇰 香港'),
      '🇸🇬 新加坡 x2流量': (2.0, '2x', '🇸🇬 新加坡'),
      '🇭🇰 香港 01 | [x2] | IEPL': (2.0, '2x', '🇭🇰 香港 01 | IEPL'),
      '🇯🇵 日本 [0.5x/IEPL]': (0.5, '0.5x', '🇯🇵 日本 [IEPL]'),
      '🇺🇸 美国 01 - Hysteria2 0.5x': (0.5, '0.5x', '🇺🇸 美国 01 - Hysteria2'),
      '🇭🇰 香港01[x2]': (2.0, '2x', '🇭🇰 香港01'),
      '🇭🇰 香港倍率1.5': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 倍率x2': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 | 倍率×1.5': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 01 | 流量x2': (2.0, '2x', '🇭🇰 香港 01'),
      '🇭🇰 香港 流量2倍': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 流量:0.5x': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 流量：2倍': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 计费x0.5': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 计费:0.2x': (0.2, '0.2x', '🇭🇰 香港'),
      '🇭🇰 香港 1.5X流量倍率': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 消耗0.5倍': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 1.5倍 计费': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 0.5倍 扣费': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 倍数:2': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 2倍数': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 低倍率0.5': (0.5, '0.5x', '🇭🇰 香港'),
      '🇺🇸 美国 高倍率2x': (2.0, '2x', '🇺🇸 美国'),
      '🇯🇵 日本 超低倍率 0.1': (0.1, '0.1x', '🇯🇵 日本'),
      '🇸🇬 新加坡 低倍0.5x': (0.5, '0.5x', '🇸🇬 新加坡'),
      '🇭🇰 香港 0.5x低倍': (0.5, '0.5x', '🇭🇰 香港'),
      '🇺🇸 美国 2x高倍': (2.0, '2x', '🇺🇸 美国'),
      '🇭🇰 香港 按0.5倍计费': (0.5, '0.5x', '🇭🇰 香港'),
      '🇺🇸 美国 仅0.5x': (0.5, '0.5x', '🇺🇸 美国'),
      '🇯🇵 日本 仅需0.2倍': (0.2, '0.2x', '🇯🇵 日本'),
      '🇸🇬 新加坡 扣0.2倍': (0.2, '0.2x', '🇸🇬 新加坡'),
      '🇸🇬 新加坡 扣除2倍流量': (2.0, '2x', '🇸🇬 新加坡'),
      '🇭🇰 香港 倍率→1.5': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 01 | X2': (2.0, '2x', '🇭🇰 香港 01'),
      '🇭🇰 香港 01 - X3': (3.0, '3x', '🇭🇰 香港 01'),
      '🇭🇰 香港 [X2]': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰香港·ISP 0.5x·⭐': (0.5, '0.5x', '🇭🇰香港·ISP·⭐'),
      '🇭🇰香港·0.5x ISP': (0.5, '0.5x', '🇭🇰香港·ISP'),
      '🇭🇰香港·0.5x·IEPL': (0.5, '0.5x', '🇭🇰香港·IEPL'),
      '🇭🇰香港·0.5x': (0.5, '0.5x', '🇭🇰香港'),
      '🇺🇸 美国 Disney+ 0.5x': (0.5, '0.5x', '🇺🇸 美国 Disney+'),
      '🇯🇵 日本 GPT+ | 1.5x': (1.5, '1.5x', '🇯🇵 日本 GPT+'),
      '🇹🇼 台灣 計費0.5': (0.5, '0.5x', '🇹🇼 台灣'),
      '🇹🇼 台灣 費率 2': (2.0, '2x', '🇹🇼 台灣'),
      '🇹🇼 台灣 1.5倍數': (1.5, '1.5x', '🇹🇼 台灣'),
      // English rate tags & suffixes
      '🇫🇷 法国 (rate:0.2)': (0.2, '0.2x', '🇫🇷 法国'),
      '🇬🇧 英国 | rate 1.5': (1.5, '1.5x', '🇬🇧 英国'),
      '🇩🇪 德国 [ratio=0.5]': (0.5, '0.5x', '🇩🇪 德国'),
      '🇺🇸 美国 mult:3': (3.0, '3x', '🇺🇸 美国'),
      '🇯🇵 日本 1.5 rate': (1.5, '1.5x', '🇯🇵 日本'),
      '🇭🇰 香港 Rate x2': (2.0, '2x', '🇭🇰 香港'),
      '🇺🇸 US 2x Traffic': (2.0, '2x', '🇺🇸 US'),
      '🇺🇸 US 0.5x billing': (0.5, '0.5x', '🇺🇸 US'),
      // Underscore & hyphen slug formats
      'HK_01_0.5x': (0.5, '0.5x', 'HK_01'),
      'US_IEPL_1.5x': (1.5, '1.5x', 'US_IEPL'),
      'JP_02_2x_BGP': (2.0, '2x', 'JP_02_BGP'),
      'SG_x0.8_IPLC': (0.8, '0.8x', 'SG_IPLC'),
      'hk-01-rate-0.5': (0.5, '0.5x', 'hk-01'),
      'us-mult-2': (2.0, '2x', 'us'),
      'jp-倍率-1.5': (1.5, '1.5x', 'jp'),
      // Fullwidth digits/symbols, emoji multiplication & extra bracket styles
      '🇭🇰 香港 丨 １．５ｘ': (1.5, '1.5x', '🇭🇰 香港'),
      '🇯🇵 日本｜×２': (2.0, '2x', '🇯🇵 日本'),
      '🇸🇬 新加坡（０．５倍）': (0.5, '0.5x', '🇸🇬 新加坡'),
      '🇭🇰 香港 ✖️0.5': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 2✖️': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 ⨯1.5': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 ［2x］': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 〈0.5x〉': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 ｛x2｝': (2.0, '2x', '🇭🇰 香港'),
      '🇭🇰 香港 ＜1.5倍＞': (1.5, '1.5x', '🇭🇰 香港'),
      '🇭🇰 香港 ｢0.8x｣': (0.8, '0.8x', '🇭🇰 香港'),
      // Brackets, middle positions, structural bar preservation & nested brackets
      '[2x] 新加坡W02': (2.0, '2x', '新加坡W02'),
      'x0.5 - 香港01': (0.5, '0.5x', '香港01'),
      '🇺🇸 美国 | 1.5x | IEPL': (1.5, '1.5x', '🇺🇸 美国 | IEPL'),
      '🇸🇬新加坡01-0.1倍 | 电信联通推荐': (0.1, '0.1x', '🇸🇬新加坡01 | 电信联通推荐'),
      '🇺🇸美国01 | 合适下载使用-0.01倍': (0.01, '0.01x', '🇺🇸美国01 | 合适下载使用'),
      '🇭🇰香港-0.5x-IEPL': (0.5, '0.5x', '🇭🇰香港-IEPL'),
      '🇭🇰香港 | 0.5x-IEPL': (0.5, '0.5x', '🇭🇰香港 | IEPL'),
      '🇭🇰 香港 01 0.5x | IEPL': (0.5, '0.5x', '🇭🇰 香港 01 | IEPL'),
      '🇭🇰 香港 01 | 0.5x 专线': (0.5, '0.5x', '🇭🇰 香港 01 | 专线'),
      '🇭🇰 香港 01 0.5倍 | 电信联通推荐': (0.5, '0.5x', '🇭🇰 香港 01 | 电信联通推荐'),
      '🇭🇰 香港 01 [IEPL | 1.5x]': (1.5, '1.5x', '🇭🇰 香港 01 [IEPL]'),
      '🇭🇰 香港 01 [1.5x | IEPL]': (1.5, '1.5x', '🇭🇰 香港 01 [IEPL]'),
      '🇺🇸 美国 02 (Netflix 2x)': (2.0, '2x', '🇺🇸 美国 02 (Netflix)'),
      '🇭🇰 香港 (0.5x IEPL)': (0.5, '0.5x', '🇭🇰 香港 (IEPL)'),
      '🇭🇰 香港 (IEPL 0.5x Netflix)': (0.5, '0.5x', '🇭🇰 香港 (IEPL Netflix)'),
      '🇭🇰 香港 [IEPL | 0.5x Netflix]': (0.5, '0.5x', '🇭🇰 香港 [IEPL | Netflix]'),
      '🇭🇰 香港 [0.5x | ]': (0.5, '0.5x', '🇭🇰 香港'),
      '🇭🇰 香港 [IEPL · 1.5x · IPLC]': (1.5, '1.5x', '🇭🇰 香港 [IEPL · IPLC]'),
      '🇭🇰 香港 [1.5x、IEPL]': (1.5, '1.5x', '🇭🇰 香港 [IEPL]'),
      '🇭🇰 香港 [IEPL, 1.5x]': (1.5, '1.5x', '🇭🇰 香港 [IEPL]'),
      '🇯🇵 日本 03【原生IP · 0.5倍】': (0.5, '0.5x', '🇯🇵 日本 03【原生IP】'),
      '【1.5x】🇭🇰 香港 (Netflix)': (1.5, '1.5x', '🇭🇰 香港 (Netflix)'),
      '【IEPL】【0.5x】【原生】': (0.5, '0.5x', '【IEPL】【原生】'),
      '🇭🇰 香港【0.5x】【原生】': (0.5, '0.5x', '🇭🇰 香港【原生】'),
      '🇭🇰 香港 01 | ([1.5x]) | IEPL': (1.5, '1.5x', '🇭🇰 香港 01 | IEPL'),
      '🇭🇰 香港 01 [ (1.5x) ]': (1.5, '1.5x', '🇭🇰 香港 01'),
      '🇭🇰 香港 01 [IEPL | (1.5x)]': (1.5, '1.5x', '🇭🇰 香港 01 [IEPL]'),
      // Disambiguation (line code X1/X2 vs real rate) & duplicate stripping
      '🇺🇸 美国 X1 | 0.5x': (0.5, '0.5x', '🇺🇸 美国 X1'),
      '🇭🇰 香港 X2 | 1.5x': (1.5, '1.5x', '🇭🇰 香港 X2'),
      '🇭🇰 香港 X2 | 2x': (2.0, '2x', '🇭🇰 香港 X2'),
      '🇯🇵 日本 X3 [2倍]': (2.0, '2x', '🇯🇵 日本 X3'),
      '🇭🇰 香港 01 [0.5x] | 0.5倍': (0.5, '0.5x', '🇭🇰 香港 01'),
      '🇺🇸 美国 [1.5x] (1.5x)': (1.5, '1.5x', '🇺🇸 美国'),
      '🇭🇰 香港 01 [0.5倍 | 0.5x]': (0.5, '0.5x', '🇭🇰 香港 01'),
      '🇭🇰 香港 | 0.5x | [0.5倍] | IEPL': (0.5, '0.5x', '🇭🇰 香港 | IEPL'),
      // Explicit 1x & 0x
      '🇭🇰 香港04 | 1x': (1.0, '1x', '🇭🇰 香港04'),
      '🇭🇰 香港04 (1.0倍)': (1.0, '1x', '🇭🇰 香港04'),
      '🇭🇰 香港 01 [1x]': (1.0, '1x', '🇭🇰 香港 01'),
      '🇭🇰 香港 01 (x1)': (1.0, '1x', '🇭🇰 香港 01'),
      '🇭🇰 香港 | 无倍率': (1.0, '1x', '🇭🇰 香港'),
      '🇭🇰 香港 | 标准倍率': (1.0, '1x', '🇭🇰 香港'),
      '🇭🇰 香港 [原倍率]': (1.0, '1x', '🇭🇰 香港'),
      '🇭🇰 香港 公益 无倍率': (0.0, '0x', '🇭🇰 香港 公益'),
      '🇭🇰 香港 0计费': (0.0, '0x', '🇭🇰 香港'),
      '🇭🇰 香港 0扣费': (0.0, '0x', '🇭🇰 香港'),
      '🇹🇼 台湾 03 - 0x': (0.0, '0x', '🇹🇼 台湾 03'),
      '🇭🇰 香港 0.0x': (0.0, '0x', '🇭🇰 香港'),
      '🇬🇧 英国 (0x) 节点': (0.0, '0x', '🇬🇧 英国 节点'),
      '🇯🇵 日本 [0倍]': (0.0, '0x', '🇯🇵 日本'),
      '🇭🇰 香港 | 零倍率': (0.0, '0x', '🇭🇰 香港'),
      '🇸🇬 新加坡 [免倍率]': (0.0, '0x', '🇸🇬 新加坡'),
      '🇹🇼 台湾 [免计费]': (0.0, '0x', '🇹🇼 台湾'),
      '🇯🇵 日本 (零消耗)': (0.0, '0x', '🇯🇵 日本'),
      // Bare multiplier name guard (never empty)
      '2x': (2.0, '2x', '2x'),
      '[0.5x]': (0.5, '0.5x', '[0.5x]'),
      '倍率:2': (2.0, '2x', '倍率:2'),
    };

    for (final entry in cases.entries) {
      test(entry.key, () {
        final info = parseProxyMultiplier(
          entry.key,
          proxyType: 'Shadowsocks',
        );
        expect(info.rate, entry.value.$1);
        expect(info.badgeLabel, entry.value.$2);
        expect(info.displayName, entry.value.$3);
        expect(info.isExplicit, isTrue);
      });
    }
  });

  group('parseProxyMultiplier - free / charity 0x keywords', () {
    final freeCases = [
      '🇭🇰 香港 公益 01',
      '🇯🇵 日本 免费节点',
      '🇹🇼 台灣 免費節點',
      '🇸🇬 新加坡 免流 02',
      '🇺🇸 美国 不计流量',
      '🇹🇼 台湾 不扣流量 01',
      '🇬🇧 UK Free 01',
      '🇺🇸 US-Free-01',
      'HK_Free_01',
      '🇩🇪 Germany Charity Node',
      '🇩🇪 Germany Unmetered',
      '🇯🇵 Japan Zero-Rate 01',
    ];

    for (final name in freeCases) {
      test('detects 0x and preserves descriptive name: $name', () {
        final info = parseProxyMultiplier(name, proxyType: 'Trojan');
        expect(info.rate, 0.0);
        expect(info.badgeLabel, '0x');
        expect(info.tier, ProxyMultiplierTier.free);
        expect(info.displayName, name);
        expect(info.isExplicit, isTrue);
      });
    }

    test('explicit numeric rate overrides free/charity keyword', () {
      final info = parseProxyMultiplier(
        '🇭🇰 香港 公益 0.1x',
        proxyType: 'Shadowsocks',
      );
      expect(info.rate, 0.1);
      expect(info.badgeLabel, '0.1x');
      expect(info.tier, ProxyMultiplierTier.low);
      expect(info.displayName, '🇭🇰 香港 公益');
    });
  });

  group('parseProxyMultiplier - default 1x & anti-false-positive guards', () {
    final normal1xCases = [
      '🇭🇰 香港W04 | IEPL',
      '🇺🇸 美国 IEPL x64 专线',
      '🇺🇸 美国 [x64] 专线',
      '🇯🇵 日本 x86 服务器',
      '🇸🇬 新加坡 x32 节点',
      '🇭🇰 香港 1080x1920 高清',
      '🇯🇵 日本 4x4 专线',
      '🇯🇵 日本 4 x 4 专线',
      '🇺🇸 美国 2x10Gbps',
      '🇺🇸 美国 2 x 10Gbps',
      '🇺🇸 美国 24x7 客服',
      '🇩🇪 德国 10Gbps W02',
      '🇯🇵 日本 Hysteria2 01',
      '🇸🇬新加坡 | 高速专线-hy2',
      '🇭🇰 香港 V2Ray TLS1.3 IPv6',
      '🇹🇼 台湾 10倍速 专线',
      '🇺🇸 美国 2倍加速',
      '🇺🇸 美国 2x Speed',
      '🇯🇵 日本 10x Faster',
      '🇺🇸 美国 3X-UI 节点',
      '🇭🇰 香港 X01',
      '🇭🇰 香港 X02',
      '🇭🇰 香港 X 2',
      '🇭🇰 香港 X1',
      '🇭🇰 香港 X2',
      '🇭🇰 香港X3',
      '🇺🇸 美国 X2 专线',
      '🇯🇵 日本 X3 | IEPL',
      '🇭🇰 香港 低倍 1',
      '🇭🇰 香港 低倍 2',
      '🇭🇰 香港 低倍 3',
      '🇺🇸 美国 高倍 2',
      '🇭🇰 香港 2 * 专线',
      '🇭🇰 香港 * 2',
      '🇭🇰 香港 0x1F',
      '🇭🇰 香港 0x10',
      '🇭🇰 香港 0xFF',
      '🇺🇸 美国 3倍带宽',
      '🇺🇸 美国 2倍提速',
      '🇺🇸 美国 01 | 免费解锁ChatGPT',
      '🇯🇵 日本 01 免费解锁Netflix',
      '🇺🇸 美国 01 (禁止BT)',
      '🇭🇰 香港 01 | 禁P2P',
      '🇺🇸 美国 01 | 解锁 netflix.com',
      '🇺🇸 美国 Open.AI 01',
      '🇯🇵 日本 Abema.TV 01',
      '🇯🇵 日本 DMM.JP 01',
      '🇭🇰 香港 S1x 专线',
      '🇭🇰 香港 V2x 节点',
      '🇭🇰 香港 M3X 节点',
      '🇭🇰 香港 Linux2 节点',
      '🇭🇰 香港 Max2 节点',
      '🇭🇰 香港 Pirate 2',
      '🇭🇰 香港 Separate 2',
      '🇭🇰 香港 x2ray',
      '🇭🇰 香港 100x 专线',
      '🇭🇰 香港 100倍 专线',
      '🇭🇰 香港 HK02倍',
      '🇯🇵 日本 AMD 5800X',
      '🇺🇸 美国 7950X 独服',
      '🇭🇰 香港 xray 01',
      '🇸🇬 新加坡 AdFree 节点',
      '🇺🇸 US Ad-Free 01',
      'US_Ad_Free_01',
      '🇯🇵 JP Lag-Free Game',
      '🇺🇸 US Freedom 01',
      '🇺🇸 US FreeBSD Server',
      '🇭🇰 香港 移动免流 01',
      '🇭🇰 香港 联通免流',
      '🇭🇰 香港 电信免流 02',
      '🇭🇰 香港 定向免流',
      '🇭🇰 香港 **2** 推荐',
      '🇭🇰 香港 *2* 推荐',
      '🇯🇵 日本 Reality-x25519',
      '🇺🇸 美国 Vless-XHTTP',
      '🇯🇵 日本 4K 5G 8K',
    ];

    for (final name in normal1xCases) {
      test('no false positive -> default 1x & unchanged title: $name', () {
        final info = parseProxyMultiplier(name, proxyType: 'Shadowsocks');
        expect(info.rate, 1.0);
        expect(info.badgeLabel, '1x');
        expect(info.tier, ProxyMultiplierTier.normal);
        expect(info.isExplicit, isFalse);
        expect(info.displayName, name);
      });
    }
  });

  group('parseProxyMultiplier - non-billable groups, built-ins & info rows', () {
    test('skips badge for proxy groups', () {
      final byFlag = parseProxyMultiplier('🇺🇸 美国节点', isGroup: true);
      expect(byFlag.rate, isNull);
      expect(byFlag.hasBadge, isFalse);

      final byType = parseProxyMultiplier('⚡ 自动选择', proxyType: 'URLTest');
      expect(byType.rate, isNull);
      expect(byType.hasBadge, isFalse);
    });

    test('skips badge for built-in proxies', () {
      for (final name in ['DIRECT', 'REJECT', 'REJECT-DROP', 'PASS']) {
        final info = parseProxyMultiplier(name, proxyType: 'Direct');
        expect(info.rate, isNull);
        expect(info.hasBadge, isFalse);
      }
    });

    test('skips badge for airport info dummy rows', () {
      final infoRows = [
        '剩余流量：88.5 GB',
        '套餐到期：2026-12-31',
        '套餐到期：长期有效',
        '距离下次重置还有 12 天',
        '下次重置：2026-12-01',
        '官网地址：example.com',
        '最新地址：example.com',
        '发布页 example.com',
        '防失联：example.com',
        '🌍 备用域名：xxx.com',
        '到期：2026-12-31',
        '免费更新订阅：example.com',
        '官方TG群：@example',
        'Telegram频道 @example',
        '客服邮箱：a@b.com',
        '⚠️ 公告：请及时续费',
        '⚠️ 流量已用尽',
        '流量：12.5GB / 200GB',
        '流量: 100G',
        'Traffic Remaining: 100GB',
        'Expire: 2026-12-31',
        'Expires 2026-12-31',
        '🇭🇰 网站 : nav.example.info',
        'VPN2.CC',
        'Pv2026-9-25',
        '⚠️特殊时期部分线路不稳，预计持续数日',
        '1❤️官网：example.net 1.5x',
        'https://myairport.com',
        't.me/myairport_channel',
        'www.myairport.xyz',
        'support@airport.io',
        '🌐 myairport.cloud',
        '01. myairport.top',
        '2026年12月31日',
        '2026-12-31',
        '剩余 15 天',
        '12.5GB / 200GB',
        '50G/100GB',
        '⚠️ 节点维护中，请稍候',
        '📢 温馨提示：请重新订阅获取最新节点',
        '🎉 欢迎使用本服务',
        '📦 套餐：VIP1 100GB',
        'TG: @myairport',
        '🌐 官网 example.tw',
        '⏱️ 距离重置还有 3 天',
        '💎 套餐名称：标准版',
        'Valid Until 2026-12-31',
        '15 Days Left',
        'Reset in 12 days',
      ];
      for (final row in infoRows) {
        final info = parseProxyMultiplier(row, proxyType: 'Shadowsocks');
        expect(info.rate, isNull);
        expect(info.hasBadge, isFalse);
        expect(info.displayName, row);
      }
    });
  });

  group('parseProxyMultiplier - tier mapping', () {
    test('maps tiers accurately', () {
      expect(parseProxyMultiplier('HK 0x', proxyType: 'VMess').tier, ProxyMultiplierTier.free);
      expect(parseProxyMultiplier('HK 0.5x', proxyType: 'VMess').tier, ProxyMultiplierTier.low);
      expect(parseProxyMultiplier('HK 0.99x', proxyType: 'VMess').tier, ProxyMultiplierTier.low);
      expect(parseProxyMultiplier('HK 1x', proxyType: 'VMess').tier, ProxyMultiplierTier.normal);
      expect(parseProxyMultiplier('HK 1.5x', proxyType: 'VMess').tier, ProxyMultiplierTier.elevated);
      expect(parseProxyMultiplier('HK 2x', proxyType: 'VMess').tier, ProxyMultiplierTier.elevated);
      expect(parseProxyMultiplier('HK 2.5x', proxyType: 'VMess').tier, ProxyMultiplierTier.high);
      expect(parseProxyMultiplier('HK 10x', proxyType: 'VMess').tier, ProxyMultiplierTier.high);
    });
  });
}
