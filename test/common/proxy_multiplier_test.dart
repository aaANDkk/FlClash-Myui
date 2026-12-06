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
      '🇭🇰 香港 0.001x': (0.001, '0.001x', '🇭🇰 香港'),
      '🇭🇰 香港x0.8': (0.8, '0.8x', '🇭🇰 香港'),
      '🇭🇰 香港0.8x': (0.8, '0.8x', '🇭🇰 香港'),
      '0.5x香港01': (0.5, '0.5x', '香港01'),
      '🇺🇸 美国 1.5x 01': (1.5, '1.5x', '🇺🇸 美国 01'),
      // Chinese formats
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
      // English rate tags
      '🇫🇷 法国 (rate:0.2)': (0.2, '0.2x', '🇫🇷 法国'),
      '🇬🇧 英国 | rate 1.5': (1.5, '1.5x', '🇬🇧 英国'),
      '🇩🇪 德国 [ratio=0.5]': (0.5, '0.5x', '🇩🇪 德国'),
      '🇺🇸 美国 mult:3': (3.0, '3x', '🇺🇸 美国'),
      '🇯🇵 日本 1.5 rate': (1.5, '1.5x', '🇯🇵 日本'),
      // Fullwidth digits/symbols & CJK vertical bars
      '🇭🇰 香港 丨 １．５ｘ': (1.5, '1.5x', '🇭🇰 香港'),
      '🇯🇵 日本｜×２': (2.0, '2x', '🇯🇵 日本'),
      '🇸🇬 新加坡（０．５倍）': (0.5, '0.5x', '🇸🇬 新加坡'),
      // Brackets & middle positions
      '[2x] 新加坡W02': (2.0, '2x', '新加坡W02'),
      'x0.5 - 香港01': (0.5, '0.5x', '香港01'),
      '🇺🇸 美国 | 1.5x | IEPL': (1.5, '1.5x', '🇺🇸 美国 | IEPL'),
      '🇸🇬新加坡01-0.1倍 | 电信联通推荐': (0.1, '0.1x', '🇸🇬新加坡01 | 电信联通推荐'),
      '🇺🇸美国01 | 合适下载使用-0.01倍': (0.01, '0.01x', '🇺🇸美国01 | 合适下载使用'),
      '🇭🇰香港-0.5x-IEPL': (0.5, '0.5x', '🇭🇰香港-IEPL'),
      '🇭🇰香港 | 0.5x-IEPL': (0.5, '0.5x', '🇭🇰香港 | IEPL'),
      '🇭🇰 香港 01 [IEPL | 1.5x]': (1.5, '1.5x', '🇭🇰 香港 01 [IEPL]'),
      '🇭🇰 香港 01 [1.5x | IEPL]': (1.5, '1.5x', '🇭🇰 香港 01 [IEPL]'),
      '🇺🇸 美国 02 (Netflix 2x)': (2.0, '2x', '🇺🇸 美国 02 (Netflix)'),
      '🇯🇵 日本 03【原生IP · 0.5倍】': (0.5, '0.5x', '🇯🇵 日本 03【原生IP】'),
      // Explicit 1x & 0x
      '🇭🇰 香港04 | 1x': (1.0, '1x', '🇭🇰 香港04'),
      '🇭🇰 香港04 (1.0倍)': (1.0, '1x', '🇭🇰 香港04'),
      '🇹🇼 台湾 03 - 0x': (0.0, '0x', '🇹🇼 台湾 03'),
      '🇭🇰 香港 0.0x': (0.0, '0x', '🇭🇰 香港'),
      '🇬🇧 英国 (0x) 节点': (0.0, '0x', '🇬🇧 英国 节点'),
      '🇯🇵 日本 [0倍]': (0.0, '0x', '🇯🇵 日本'),
      '🇭🇰 香港 | 零倍率': (0.0, '0x', '🇭🇰 香港'),
      '🇸🇬 新加坡 [免倍率]': (0.0, '0x', '🇸🇬 新加坡'),
      // Bare multiplier name guard (never empty)
      '2x': (2.0, '2x', '2x'),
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
      '🇸🇬 新加坡 免流 02',
      '🇺🇸 美国 不计流量',
      '🇹🇼 台湾 不扣流量 01',
      '🇬🇧 UK Free 01',
      '🇩🇪 Germany Charity Node',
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
      '🇺🇸 美国 2x10Gbps',
      '🇩🇪 德国 10Gbps W02',
      '🇯🇵 日本 Hysteria2 01',
      '🇸🇬新加坡 | 高速专线-hy2',
      '🇭🇰 香港 V2Ray TLS1.3 IPv6',
      '🇹🇼 台湾 10倍速 专线',
      '🇺🇸 美国 3X-UI 节点',
      '🇭🇰 香港 X01',
      '🇭🇰 香港 X02',
      '🇭🇰 香港 X 2',
      '🇯🇵 日本 AMD 5800X',
      '🇺🇸 美国 7950X 独服',
      '🇭🇰 香港 xray 01',
      '🇸🇬 新加坡 AdFree 节点',
      '🇺🇸 US FreeBSD Server',
      '🇭🇰 香港 **2** 推荐',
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
        '官网地址：example.com',
        '到期：2026-12-31',
        '免费更新订阅：example.com',
        'Traffic Remaining: 100GB',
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
