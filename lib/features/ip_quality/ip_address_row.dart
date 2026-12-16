import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/ip.dart';
import 'package:fl_clash/features/ip_quality/ip_quality_sheet.dart';
import 'package:fl_clash/features/ip_quality/ip_quality_text.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/ip_country.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/widgets/record.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class IpAddressRow extends ConsumerWidget {
  const IpAddressRow({
    super.key,
    this.title,
    required this.address,
    this.countries = const [],
    this.allowDetails = true,
  });

  final String? title;
  final String address;
  final List<String> countries;
  final bool allowDetails;

  static String? _normalizeCountry(String? raw) {
    if (raw == null) return null;
    final code = raw.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(code) || code == 'ZZ' || code == 'XX') {
      return null;
    }
    return code;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final publicIp = publicIpOf(address);
    final hidden =
        publicIp != null &&
        ref.watch(appSettingProvider.select((state) => state.hideIp));
    final shown = hidden ? IpQualityText.mask : address;
    final ip = allowDetails ? publicIp : null;
    final title = this.title;
    if (ip == null) {
      return title == null
          ? DecorationListItem(
              title: Text(shown),
              onPressed: () => dialogs.copy(address),
            )
          : DetailRow(
              title: title,
              copyText: address,
              value: Text(shown),
            );
    }
    final country =
        countries.map(_normalizeCountry).nonNulls.firstOrNull ??
        _normalizeCountry(ref.watch(ipCountryProvider(ip)).value) ??
        '';
    final prefix = country.isEmpty ? '' : '${country.countryFlagEmoji} ';
    final text = EmojiText(
      '$prefix$shown',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    void openDetails() => showIpQualitySheet(context, ip: ip, outbound: false);
    if (title == null) {
      return DecorationListItem(title: text, onPressed: openDetails);
    }
    return DetailRow(title: title, onPressed: openDetails, value: text);
  }
}
