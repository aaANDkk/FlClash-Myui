import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/ip_quality/ip_lookup_view.dart';
import 'package:fl_clash/features/speed_test/view.dart';
import 'package:fl_clash/features/traffic_stats/view.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/views/profiles/edit.dart';
import 'package:fl_clash/views/views.dart';
import 'package:flutter/widgets.dart' show BuildContext;

class Navigation implements NavigationPort {
  static Navigation? _instance;

  @override
  List<NavigationItem> getItems({
    bool openLogs = false,
    bool hasProxies = false,
    bool capturing = false,
    bool trafficStatistics = false,
  }) {
    final requests = NavigationItem(
      glyph: AppGlyphs.requests,
      label: PageLabel.requests,
      builder: (_) => const RequestsView(),
      modes: capturing
          ? [NavigationItemMode.desktop, NavigationItemMode.mobile]
          : [NavigationItemMode.desktop, NavigationItemMode.moreFull],
    );
    return [
      NavigationItem(
        glyph: AppGlyphs.dashboard,
        label: PageLabel.dashboard,
        builder: (_) => const DashboardView(),
      ),
      if (capturing) requests,
      NavigationItem(
        glyph: AppGlyphs.compass,
        label: PageLabel.proxies,
        builder: (_) => const ProxiesView(),
        modes: hasProxies
            ? [NavigationItemMode.mobile, NavigationItemMode.desktop]
            : [],
      ),
      NavigationItem(
        glyph: AppGlyphs.profiles,
        label: PageLabel.profiles,
        builder: (_) => const ProfilesView(),
      ),
      if (!capturing) requests,
      NavigationItem(
        glyph: AppGlyphs.location,
        label: PageLabel.ipQuery,
        builder: (_) => const IpLookupView(),
        modes: [NavigationItemMode.desktop, NavigationItemMode.moreFull],
      ),
      NavigationItem(
        glyph: AppGlyphs.dataUsage,
        label: PageLabel.usage,
        builder: (_) => const TrafficStatsView(),
        modes: [NavigationItemMode.desktop, NavigationItemMode.moreFull],
      ),
      NavigationItem(
        glyph: AppGlyphs.speed,
        label: PageLabel.speedTest,
        builder: (_) => const SpeedTestView(),
        modes: [NavigationItemMode.desktop, NavigationItemMode.moreFull],
      ),
      NavigationItem(
        glyph: AppGlyphs.resources,
        label: PageLabel.resources,
        builder: (_) => const ResourcesView(),
        modes: [NavigationItemMode.more],
      ),
      NavigationItem(
        glyph: AppGlyphs.logs,
        label: PageLabel.logs,
        builder: (_) => const LogsView(),
        modes: openLogs
            ? [NavigationItemMode.desktop, NavigationItemMode.more]
            : [],
      ),
      NavigationItem(
        glyph: AppGlyphs.tools,
        label: PageLabel.tools,
        builder: (_) => const ToolsView(),
        modes: [NavigationItemMode.desktop, NavigationItemMode.mobile],
      ),
    ];
  }

  @override
  Future<void> editProfile(BuildContext context, Profile profile) =>
      showEditProfile(context, profile);

  Navigation._internal();

  factory Navigation() {
    _instance ??= Navigation._internal();
    return _instance!;
  }
}

final navigation = Navigation();
