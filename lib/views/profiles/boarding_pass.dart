import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dashboard/widgets/profile_detail.dart';
import 'package:fl_clash/views/dashboard/widgets/profiles.dart';
import 'package:fl_clash/views/profiles/custom/custom.dart';
import 'package:fl_clash/views/profiles/extend/extend.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'edit.dart';
import 'preview.dart';
import 'profile_icon.dart';

typedef ProfileUsageData = ({int used, int total, int remaining, double share});

typedef MultiProviderUsageData = ({
  int used,
  int total,
  int remaining,
  double share,
  List<ProviderUsageItem> items,
  int othersCount,
  int othersUsed,
});

ProfileUsageData? profileUsageOf(Profile profile) {
  if (profile.type != ProfileType.url) {
    return null;
  }
  final info = profile.subscriptionInfo;
  if (info == null || info.total <= 0) {
    return null;
  }
  final used = math.max(0, info.upload + info.download);
  final remaining = math.max(0, info.total - used);
  return (
    used: used,
    total: info.total,
    remaining: remaining,
    share: (used / info.total).clamp(0.0, 1.0).toDouble(),
  );
}

MultiProviderUsageData? multiProviderUsageOf(List<ProviderUsageItem> items) {
  if (items.length < 2) {
    return null;
  }
  final total = items.fold<int>(0, (sum, item) => sum + item.total);
  if (total <= 0) {
    return null;
  }
  final used = items.fold<int>(0, (sum, item) => sum + item.used);
  final remaining = items.fold<int>(0, (sum, item) => sum + item.remaining);
  final indexed = [
    for (final (index, item) in items.indexed) (index: index, item: item),
  ];
  indexed.sort((a, b) {
    final byUsed = b.item.used.compareTo(a.item.used);
    if (byUsed != 0) return byUsed;
    final byTotal = b.item.total.compareTo(a.item.total);
    if (byTotal != 0) return byTotal;
    return a.index.compareTo(b.index);
  });
  final sorted = [for (final entry in indexed) entry.item];
  if (sorted.length <= 3) {
    return (
      used: used,
      total: total,
      remaining: remaining,
      share: (used / total).clamp(0.0, 1.0).toDouble(),
      items: sorted,
      othersCount: 0,
      othersUsed: 0,
    );
  }
  final top = sorted.take(3).toList();
  final rest = sorted.skip(3).toList();
  return (
    used: used,
    total: total,
    remaining: remaining,
    share: (used / total).clamp(0.0, 1.0).toDouble(),
    items: top,
    othersCount: rest.length,
    othersUsed: rest.fold<int>(0, (sum, item) => sum + item.used),
  );
}

DateTime? profileExpireDateOf(Profile profile) =>
    profile.type == ProfileType.url
    ? profile.subscriptionInfo?.expireDate
    : null;

bool profileIsExpired(Profile profile) {
  final expire = profileExpireDateOf(profile);
  return expire != null && expire.isBeforeNow;
}

String profileSubtitleText(BuildContext context, Profile profile) {
  final l = context.appLocalizations;
  final time = profile.lastUpdateDate?.getLastUpdateTimeDesc(
    context,
    compact: true,
  );
  final expire = profileExpireDateOf(profile);
  final lead = switch (profile.type) {
    ProfileType.url => switch (expire) {
      final date? when date.isBeforeNow => l.expired,
      final date? => date.show,
      null => l.infiniteTime,
    },
    ProfileType.file || ProfileType.custom => l.lastEdited,
  };
  return time == null || time.isEmpty ? lead : '$lead · $time';
}

Future<void> handleDeleteProfile(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async {
  final profilesAction = ref.read(profilesActionProvider.notifier);
  final appLocalizations = context.appLocalizations;
  final users = await profilesAction.providerUsers(profile);
  final res = await dialogs.showMessage(
    title: appLocalizations.tip,
    message: TextSpan(
      text: users.isEmpty
          ? appLocalizations.deleteTip(appLocalizations.profile)
          : appLocalizations.providerInUse(
              profile.realLabel,
              users.map((item) => item.realLabel).join(', '),
            ),
    ),
    destructive: true,
    confirmText: appLocalizations.delete,
  );
  if (res != true) {
    return;
  }
  await profilesAction.deleteProfile(profile.id);
}

Future<void> handleSyncProfile(WidgetRef ref, Profile profile) async {
  if (profile.type != ProfileType.url) return;
  await globalState.loadingRun(() async {
    await ref
        .read(profilesActionProvider.notifier)
        .updateProfile(profile, showLoading: true);
  }, tag: LoadingTag.profiles);
}

void handleEditProfile(BuildContext context, Profile profile) {
  if (profile.type == ProfileType.custom) {
    BaseNavigator.push(context, CustomProfileView(profileId: profile.id));
  } else {
    showNestedExtend(
      context,
      builder: (context) => EditProfileView(profile: profile),
    );
  }
}

void handleExtendProfile(BuildContext context, Profile profile) {
  BaseNavigator.push(context, ExtendView(profileId: profile.id));
}

void handlePreviewProfile(BuildContext context, Profile profile) {
  unawaited(
    pushNestedPage<void>(context, PreviewProfileView(profile: profile)),
  );
}

Future<void> handleCopyProfileLink(
  BuildContext context,
  Profile profile,
) async {
  await Clipboard.setData(ClipboardData(text: profile.url));
  if (context.mounted) {
    dialogs.showBanner(
      context.appLocalizations.copySuccess,
      level: BannerLevel.success,
    );
  }
}

void handleShowProfileQrCode(BuildContext context, Profile profile) {
  dialogs.showQrCode(
    title: profile.realLabel,
    data: profile.url,
    message: context.appLocalizations.shareQrcodeTip,
  );
}

Future<void> handleExportProfileFile(
  BuildContext context,
  Profile profile,
) async {
  final appLocalizations = context.appLocalizations;
  final res = await globalState.safeRun<bool>(() async {
    final mFile = await profile.file;
    final value = await picker.saveFile(
      profile.exportFileName,
      mFile.readAsBytesSync(),
    );
    if (value == null) return false;
    return true;
  }, title: appLocalizations.tip);
  if (res == true && context.mounted) {
    dialogs.showBanner(
      appLocalizations.exportSuccess,
      level: BannerLevel.success,
    );
  }
}

List<PopupMenuItem> buildProfileMenuItems(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) {
  final appLocalizations = context.appLocalizations;
  final isUrl = profile.type == ProfileType.url;
  final isCustom = profile.type == ProfileType.custom;
  return [
    PopupMenuItem(
      glyph: AppGlyphs.edit,
      label: appLocalizations.edit,
      onPressed: () => handleEditProfile(context, profile),
    ),
    if (isCustom) ...[
      PopupMenuItem(
        glyph: AppGlyphs.textShort,
        label: appLocalizations.rename,
        onPressed: () => renameProfile(context, ref, profile),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.photos,
        label: appLocalizations.customIcon,
        onPressed: () => openProfileIconPicker(context, ref, profile),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.eye,
        label: appLocalizations.runtimeConfig,
        onPressed: () => handlePreviewProfile(context, profile),
      ),
    ] else ...[
      PopupMenuItem(
        glyph: AppGlyphs.puzzle,
        label: appLocalizations.extend,
        onPressed: () => handleExtendProfile(context, profile),
      ),
      if (isUrl)
        PopupMenuItem(
          glyph: AppGlyphs.sync,
          label: appLocalizations.sync,
          onPressed: () => handleSyncProfile(ref, profile),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.photos,
        label: appLocalizations.customIcon,
        onPressed: () => openProfileIconPicker(context, ref, profile),
      ),
      PopupMenuItem(
        glyph: AppGlyphs.moreCircle,
        label: appLocalizations.more,
        subItems: [
          PopupMenuItem(
            glyph: AppGlyphs.eye,
            label: appLocalizations.runtimeConfig,
            onPressed: () => handlePreviewProfile(context, profile),
          ),
          if (isUrl)
            PopupMenuItem(
              glyph: AppGlyphs.copy,
              label: appLocalizations.copyLink,
              onPressed: () => handleCopyProfileLink(context, profile),
            ),
          if (isUrl)
            PopupMenuItem(
              glyph: AppGlyphs.qrCode,
              label: appLocalizations.qrcode,
              onPressed: () => handleShowProfileQrCode(context, profile),
            ),
          PopupMenuItem(
            glyph: AppGlyphs.export,
            label: appLocalizations.exportFile,
            onPressed: () => handleExportProfileFile(context, profile),
          ),
        ],
      ),
    ],
    PopupMenuItem(
      danger: true,
      glyph: AppGlyphs.delete,
      label: appLocalizations.delete,
      onPressed: () => handleDeleteProfile(context, ref, profile),
    ),
  ];
}

/// Which portion of [ProfileBoardingPass] to render. Used internally by the
/// profile-switch FLIP overlay so each hero card can animate independently.
enum HeroCardPart { all, primaryOnly, actionsOnly }

/// Active profile hero:
/// - Portrait (`!isWide`): vertical boarding pass with top info + 2 circular
///   actions (primary + `⋯` PopupAnchor morph menu), horizontal perforated
///   tear-line with semicircular notches, and bottom traffic wavy bar or 3
///   stat tiles.
/// - Landscape (`isWide`): two independent 50/50 rounded superellipse cards
///   separated by [spacing] — left info & metrics card paired with right
///   2-row aligned action grid (unified 8dp horizontal gap, 14dp vertical gap).
class ProfileBoardingPass extends ConsumerStatefulWidget {
  const ProfileBoardingPass({
    super.key,
    required this.profile,
    required this.isWide,
    this.spacing = 16.0,
    this.part = HeroCardPart.all,
    this.primaryCardKey,
    this.actionsCardKey,
    this.hidePrimary = false,
    this.hideActions = false,
    this.metricsReveal = 1.0,
  });

  final Profile profile;
  final bool isWide;
  final double spacing;
  final HeroCardPart part;
  final GlobalKey? primaryCardKey;
  final GlobalKey? actionsCardKey;
  final bool hidePrimary;
  final bool hideActions;
  final double metricsReveal;

  @override
  ConsumerState<ProfileBoardingPass> createState() =>
      _ProfileBoardingPassState();
}

class _ProfileBoardingPassState extends ConsumerState<ProfileBoardingPass>
    with ConfigCountsWatch<ProfileBoardingPass> {
  static const _nearlyUsedShare = 0.9;

  /// Shared height for the top band (header info ↔ landscape primary actions)
  /// so all profile types align horizontally and stay height-identical.
  static double _topBandHeightOf(Measure measure) {
    final headerText =
        measure.textHeight(AppTextStyle.headline) +
        3.0 +
        measure.textHeight(AppTextStyle.footnote);
    return math.max(46.0, (headerText + 2.0).ceilToDouble());
  }

  /// Shared height for the bottom band (single wavy bar ↔ multi-provider bar
  /// ↔ 3 stat tiles ↔ landscape secondary actions) so Remote, Local YAML, and
  /// Custom hero cards keep the exact same compact height in both portrait and
  /// landscape without vertical jumping when switching profiles.
  static double _bottomBandHeightOf(Measure measure) {
    final usageHeight =
        measure.textHeight(AppTextStyle.title3) +
        4.0 +
        12.0 +
        4.0 +
        measure.textHeight(AppTextStyle.caption1);
    final secondaryTileHeight =
        16.0 + 17.0 + 5.0 + measure.textHeight(AppTextStyle.caption2);
    return math.max(
      62.0,
      math.max(usageHeight, secondaryTileHeight).ceilToDouble(),
    );
  }

  static String _compactTraffic(int bytes) {
    final show = bytes.traffic;
    final unit = switch (show.unit) {
      'KB' => 'K',
      'MB' => 'M',
      'GB' => 'G',
      'TB' => 'T',
      final other => other,
    };
    return '${show.value}$unit';
  }

  ProfileStats? _statsOf(List<ExternalProvider> providers) {
    final effectiveCounts =
        configCounts ?? cachedConfigCounts() ?? configCountsNotifier.value;
    return switch (effectiveCounts) {
      final counts? => profileStatsOf(counts, providers),
      null =>
        providers.isNotEmpty
            ? (
                groups: 0,
                proxies: providers
                    .where((p) => p.type == 'Proxy')
                    .fold(0, (sum, p) => sum + p.count),
                rules: 0,
                providers: providers.length,
              )
            : null,
    };
  }

  Widget _buildTypeStamp(BuildContext context, Profile profile) {
    return TonalChip(
      label: profileTypeStamp(context, profile.type),
      color: DashboardColors.of(context).tone,
      foregroundColor: context.colorScheme.onSurfaceVariant,
    );
  }

  Widget _buildHeaderInfo(
    BuildContext context,
    Profile profile,
    double topBandHeight,
  ) {
    final colorScheme = context.colorScheme;
    final expired = profileIsExpired(profile);
    final subtitle = profileSubtitleText(context, profile);
    return SizedBox(
      height: topBandHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ProfileIconBadge(
            profile: profile,
            size: 46,
            onTap: () => openProfileIconPicker(context, ref, profile),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: EmojiText(
                        profile.realLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.headline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildTypeStamp(context, profile),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: expired
                      ? AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(color: colorScheme.error)
                      : AppTextStyle.footnote.of(context).toLighter,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitActions(
    BuildContext context,
    Profile profile,
    bool isUpdating,
    List<PopupMenuItem> menuItems,
  ) {
    final l = context.appLocalizations;
    final accent = profileTypeAccent(context, profile.type);
    final Widget primaryButton = switch (profile.type) {
      ProfileType.url => _CircleIconButton(
        tooltip: l.sync,
        accent: accent,
        onPressed: isUpdating ? null : () => handleSyncProfile(ref, profile),
        child: isUpdating
            ? const ActivityIndicator(size: 16)
            : const GlyphIcon(AppGlyphs.sync, size: 18),
      ),
      ProfileType.file => _CircleIconButton(
        tooltip: l.edit,
        accent: accent,
        onPressed: () => handleEditProfile(context, profile),
        child: const GlyphIcon(AppGlyphs.edit, size: 18),
      ),
      ProfileType.custom => _CircleIconButton(
        tooltip: l.edit,
        accent: accent,
        onPressed: () => handleEditProfile(context, profile),
        child: const GlyphIcon(AppGlyphs.customize, size: 18),
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        primaryButton,
        PopupAnchor(
          targetBuilder: (open) => _CircleIconButton(
            tooltip: l.more,
            onPressed: isUpdating ? null : open,
            child: const GlyphIcon(AppGlyphs.more, size: 18),
          ),
          popupBuilder: (_) => PopupMenu(items: menuItems),
        ),
      ],
    );
  }

  Widget _buildUsageStub(
    BuildContext context,
    Profile profile,
    ProfileUsageData usage,
    ProfileStats? stats, {
    required double bottomBandHeight,
    String? providerName,
    DateTime? providerExpire,
  }) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final colors = DashboardColors.of(context);
    final expire = providerName != null
        ? providerExpire
        : profileExpireDateOf(profile);
    final expired = expire != null && expire.isBeforeNow;
    final percentText = '${(usage.share * 100).round()}%';
    final trafficText =
        '${dashboardTraffic(usage.used)} / ${dashboardTraffic(usage.total)}';
    final percentStyle = DashboardText.figure(
      context,
      AppTextStyle.title3,
    ).copyWith(letterSpacing: 0);
    final unitStyle = DashboardText.unit(context, AppTextStyle.footnote);
    final trafficStyle = AppTextStyle.footnote
        .of(context)
        .toTabular
        .copyWith(color: colorScheme.onSurfaceVariant);
    final waveColor = expired
        ? colorScheme.error
        : usage.share >= _nearlyUsedShare
        ? colors.warn
        : colorScheme.primary;
    final leftFoot = expired
        ? l.expired
        : '${l.remainingShort} ${dashboardTraffic(usage.remaining)}';
    final statsSummary = stats != null && (stats.proxies > 0 || stats.rules > 0)
        ? '${dashboardCount(stats.proxies)} ${l.nodeCount} · ${dashboardCount(stats.rules)} ${l.ruleCount}'
        : null;
    final rightFoot = switch ((providerName, statsSummary, expire)) {
      (final name?, final summary?, _) => '$name · $summary',
      (final name?, null, final date?) => '$name · ${date.show}',
      (final name?, null, null) => name,
      (null, final summary?, _) => summary,
      (null, null, final date?) => date.show,
      _ => null,
    };

    return SizedBox(
      height: bottomBandHeight,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: percentText, style: percentStyle),
                    TextSpan(text: ' ${l.usedShort}', style: unitStyle),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Expanded(
                child: Text(
                  trafficText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: trafficStyle,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 12,
            child: CustomPaint(
              painter: WavyProgressPainter(
                value: usage.share,
                active: waveColor,
                track: colors.tone2,
              ),
            ),
          ),
          Row(
            spacing: 12,
            children: [
              Text(
                leftFoot,
                maxLines: 1,
                style: expired
                    ? AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .copyWith(color: colorScheme.error)
                    : DashboardText.label(context),
              ),
              if (rightFoot != null)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: EmojiText(
                      rightFoot,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiUsageStub(
    BuildContext context,
    Measure measure,
    MultiProviderUsageData multi, {
    required double bottomBandHeight,
    required bool isWide,
  }) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final colors = DashboardColors.of(context);
    final isDark = colorScheme.brightness == Brightness.dark;
    final isTwoOnly = multi.items.length == 2 && multi.othersCount == 0;
    final itemSpacing = multi.othersCount > 0 ? 8.0 : 10.0;

    final palette = isTwoOnly
        ? [colorScheme.primary, colors.series2]
        : [colorScheme.primary, colorScheme.tertiary, colors.complement];
    final othersColor = Color.alphaBlend(
      colorScheme.onSurfaceVariant.withValues(alpha: isDark ? 0.55 : 0.68),
      colors.card,
    );
    final remainingColor = colors.tone2;

    final segments = [
      for (final (index, item) in multi.items.indexed)
        (value: item.used, color: palette[index]),
      if (multi.othersCount > 0)
        (value: multi.othersUsed, color: othersColor),
      (value: multi.remaining, color: remainingColor),
    ];

    final percentText = '${(multi.share * 100).round()}%';
    final trafficText =
        '${dashboardTraffic(multi.used)} / ${dashboardTraffic(multi.total)}';
    final remainingAmount = dashboardTraffic(multi.remaining);
    final remainingText = '${l.remainingShort} $remainingAmount';
    final othersLabel = l.other;

    final percentStyle = DashboardText.figure(
      context,
      AppTextStyle.title3,
    ).copyWith(letterSpacing: 0);
    final unitStyle = DashboardText.unit(context, AppTextStyle.footnote);
    final trafficStyle = AppTextStyle.footnote
        .of(context)
        .toTabular
        .copyWith(color: colorScheme.onSurfaceVariant);
    final labelStyle = DashboardText.label(context);
    final valueStyle = AppTextStyle.caption1
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: colorScheme.onSurface);

    double textWidth(String text, TextStyle style) =>
        measure.computeTextSize(Text(text, style: style)).width;

    Widget buildTopRow({required bool inlineRemaining}) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 8,
        children: [
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: percentText, style: percentStyle),
                  TextSpan(text: ' ${l.usedShort}', style: unitStyle),
                  if (inlineRemaining)
                    TextSpan(
                      text: ' · $remainingText',
                      style: trafficStyle,
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            trafficText,
            maxLines: 1,
            textAlign: TextAlign.end,
            style: trafficStyle,
          ),
        ],
      );
    }

    Widget inlineItem(
      Color dotColor,
      String name,
      int bytes, {
      bool mutedValue = false,
      bool flexible = true,
      bool compactAmount = true,
    }) {
      final amount = compactAmount
          ? _compactTraffic(bytes)
          : dashboardTraffic(bytes);
      final amountStyle = mutedValue ? labelStyle : valueStyle;
      if (!flexible) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            _LegendDot(color: dotColor),
            EmojiText(name, maxLines: 1, style: labelStyle),
            Text(amount, maxLines: 1, style: amountStyle),
          ],
        );
      }
      final amountWidth = textWidth(amount, amountStyle);
      return Flexible(
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < amountWidth + 24) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  _LegendDot(color: dotColor),
                  Flexible(
                    child: EmojiText(
                      '$name $amount',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: labelStyle,
                    ),
                  ),
                ],
              );
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                _LegendDot(color: dotColor),
                Flexible(
                  child: EmojiText(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                Text(amount, maxLines: 1, style: amountStyle),
              ],
            );
          },
        ),
      );
    }

    Widget buildInlineLegend({required bool showRemainingRight}) {
      final providerItems = [
        for (final (index, item) in multi.items.indexed)
          inlineItem(palette[index], item.name, item.used),
        if (multi.othersCount > 0)
          inlineItem(othersColor, othersLabel, multi.othersUsed),
      ];
      if (!showRemainingRight) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.start,
          spacing: itemSpacing,
          children: providerItems,
        );
      }
      return Row(
        spacing: 10,
        children: [
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              spacing: itemSpacing,
              children: providerItems,
            ),
          ),
          inlineItem(
            remainingColor,
            l.remainingShort,
            multi.remaining,
            mutedValue: true,
            flexible: false,
            compactAmount: false,
          ),
        ],
      );
    }

    return SizedBox(
      height: bottomBandHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final remainingChipW =
              7.0 +
              4.0 +
              textWidth(l.remainingShort, labelStyle) +
              4.0 +
              textWidth(remainingAmount, labelStyle);
          var minProvidersW = 0.0;
          for (final (index, item) in multi.items.indexed) {
            if (index > 0) minProvidersW += itemSpacing;
            minProvidersW +=
                7.0 +
                4.0 +
                24.0 +
                4.0 +
                textWidth(_compactTraffic(item.used), valueStyle);
          }
          if (multi.othersCount > 0) {
            minProvidersW +=
                itemSpacing +
                7.0 +
                4.0 +
                textWidth(othersLabel, labelStyle) +
                4.0 +
                textWidth(_compactTraffic(multi.othersUsed), valueStyle);
          }
          final canShowRemainingOnBottom = isWide || isTwoOnly;
          final showRemainingRight =
              canShowRemainingOnBottom &&
              minProvidersW + 10.0 + remainingChipW <= constraints.maxWidth;
          final inlineRemaining = !showRemainingRight;
          return Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildTopRow(inlineRemaining: inlineRemaining),
              _SegmentedTrafficBar(
                segments: segments,
                trackColor: remainingColor,
              ),
              buildInlineLegend(showRemainingRight: showRemainingRight),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatsStub(
    BuildContext context,
    Profile profile,
    ProfileStats? stats,
    int? customGroupsCount, {
    required double bottomBandHeight,
  }) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final tileFill = DashboardColors.of(context).tone;
    final figureStyle = AppTextStyle.title3
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: colorScheme.onSurface, letterSpacing: 0, height: 1.0);
    final labelStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant, height: 1.0);

    Widget valueWidget(int? value) {
      if (value != null) {
        return Text(dashboardCount(value), maxLines: 1, style: figureStyle);
      }
      if (configCountsFailed) {
        return Text('—', maxLines: 1, style: figureStyle);
      }
      return SkeletonText(width: 28, style: figureStyle);
    }

    Widget tile(int? value, String label) {
      return Expanded(
        child: Container(
          height: bottomBandHeight,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: ShapeDecoration(color: tileFill, shape: AppShape.all(14)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              valueWidget(value),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ],
          ),
        ),
      );
    }

    final isCustom = profile.type == ProfileType.custom;
    return SizedBox(
      height: bottomBandHeight,
      child: Row(
        spacing: 8,
        children: [
          if (isCustom)
            tile(customGroupsCount ?? stats?.groups, l.proxyGroup)
          else
            tile(stats?.providers, l.providerCount),
          tile(stats?.proxies, l.nodeCount),
          tile(stats?.rules, l.ruleCount),
        ],
      ),
    );
  }

  ({List<_PillAction> pills, List<_StubAction> actions}) _landscapeStubPlan(
    BuildContext context,
    Profile profile,
    bool isUpdating,
  ) {
    final l = context.appLocalizations;
    final accent = profileTypeAccent(context, profile.type);
    return switch (profile.type) {
      ProfileType.url => (
        pills: [
          _PillAction(
            glyph: AppGlyphs.sync,
            label: l.sync,
            accent: accent,
            tinted: true,
            loading: isUpdating,
            onPressed: isUpdating
                ? null
                : () => handleSyncProfile(ref, profile),
          ),
          _PillAction(
            glyph: AppGlyphs.edit,
            label: l.edit,
            accent: accent,
            tinted: false,
            onPressed: () => handleEditProfile(context, profile),
          ),
          _PillAction(
            glyph: AppGlyphs.puzzle,
            label: l.extend,
            accent: accent,
            tinted: false,
            onPressed: () => handleExtendProfile(context, profile),
          ),
        ],
        actions: [
          _StubAction(
            glyph: AppGlyphs.photos,
            label: l.icon,
            onPressed: () => openProfileIconPicker(context, ref, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.eye,
            label: l.preview,
            onPressed: () => handlePreviewProfile(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.copy,
            label: l.copyLink,
            onPressed: () => handleCopyProfileLink(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.qrCode,
            label: l.qrcode,
            onPressed: () => handleShowProfileQrCode(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.export,
            label: l.exportFile,
            onPressed: () => handleExportProfileFile(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.delete,
            label: l.delete,
            danger: true,
            onPressed: () => handleDeleteProfile(context, ref, profile),
          ),
        ],
      ),
      ProfileType.file => (
        pills: [
          _PillAction(
            glyph: AppGlyphs.edit,
            label: l.edit,
            accent: accent,
            tinted: true,
            onPressed: () => handleEditProfile(context, profile),
          ),
          _PillAction(
            glyph: AppGlyphs.puzzle,
            label: l.extend,
            accent: accent,
            tinted: false,
            onPressed: () => handleExtendProfile(context, profile),
          ),
        ],
        actions: [
          _StubAction(
            glyph: AppGlyphs.photos,
            label: l.icon,
            onPressed: () => openProfileIconPicker(context, ref, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.eye,
            label: l.preview,
            onPressed: () => handlePreviewProfile(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.export,
            label: l.exportFile,
            onPressed: () => handleExportProfileFile(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.delete,
            label: l.delete,
            danger: true,
            onPressed: () => handleDeleteProfile(context, ref, profile),
          ),
        ],
      ),
      ProfileType.custom => (
        pills: [
          _PillAction(
            glyph: AppGlyphs.customize,
            label: l.edit,
            accent: accent,
            tinted: true,
            span: 2,
            onPressed: () => handleEditProfile(context, profile),
          ),
          _PillAction(
            glyph: AppGlyphs.textShort,
            label: l.rename,
            accent: accent,
            tinted: false,
            onPressed: () => renameProfile(context, ref, profile),
          ),
        ],
        actions: [
          _StubAction(
            glyph: AppGlyphs.photos,
            label: l.icon,
            onPressed: () => openProfileIconPicker(context, ref, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.eye,
            label: l.preview,
            onPressed: () => handlePreviewProfile(context, profile),
          ),
          _StubAction(
            glyph: AppGlyphs.delete,
            label: l.delete,
            danger: true,
            onPressed: () => handleDeleteProfile(context, ref, profile),
          ),
        ],
      ),
    };
  }

  Widget _buildLandscapeActionMatrix(
    BuildContext context,
    Profile profile,
    bool isUpdating, {
    required double topBandHeight,
    required double bottomBandHeight,
  }) {
    final plan = _landscapeStubPlan(context, profile, isUpdating);
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GridSpanRow(
          spans: [for (final pill in plan.pills) pill.span],
          spacing: 8,
          textDirection: Directionality.of(context),
          children: [
            for (final pill in plan.pills)
              _PrimaryActionTile(action: pill, height: topBandHeight),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            for (final action in plan.actions)
              Expanded(
                child: _SecondaryActionTile(
                  action: action,
                  height: bottomBandHeight,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPendingUsageStub(
    BuildContext context, {
    required double bottomBandHeight,
  }) {
    final colors = DashboardColors.of(context);
    final percentStyle = DashboardText.figure(
      context,
      AppTextStyle.title3,
    ).copyWith(letterSpacing: 0);
    final trafficStyle = AppTextStyle.footnote.of(context);
    final labelStyle = DashboardText.label(context);
    return SizedBox(
      height: bottomBandHeight,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SkeletonText(width: 68, style: percentStyle),
              SkeletonText(width: 96, style: trafficStyle),
            ],
          ),
          ClipRSuperellipse(
            borderRadius: AppRadius.full,
            child: SizedBox(
              height: _SegmentedTrafficBar._height,
              child: ColoredBox(color: colors.tone2),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SkeletonText(width: 112, style: labelStyle),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchConfigCounts();
    final measure = MeasureScope.of(context);
    final profile = widget.profile;
    final isWide = widget.isWide;
    final topBandHeight = _topBandHeightOf(measure);
    final bottomBandHeight = _bottomBandHeightOf(measure);
    final isUpdating = ref.watch(isUpdatingProvider(profile.updatingKey));
    final liveProviders = ref.watch(providersProvider);
    final providerCache = ref.watch(profileProviderCacheProvider);
    final isSyncedForProfile = providerCache.syncedProfileId == profile.id;
    final cachedUsages = providerCache.byProfile[profile.id];
    final effectiveLiveProviders =
        (providerCache.syncedProfileId == null || isSyncedForProfile)
            ? liveProviders
            : const <ExternalProvider>[];
    final customGroupsCount = profile.type == ProfileType.custom
        ? ref.watch(profileGroupsCountProvider(profile.id)).value
        : null;
    final stats = _statsOf(effectiveLiveProviders);
    final usage = profileUsageOf(profile);
    final List<ProviderUsageItem>? providerUsages;
    if (usage != null) {
      providerUsages = const <ProviderUsageItem>[];
    } else if (cachedUsages != null) {
      providerUsages = cachedUsages;
    } else if (providerCache.syncedProfileId != null && !isSyncedForProfile) {
      providerUsages = null;
    } else {
      providerUsages = proxyProviderUsagesOf(liveProviders);
    }
    final multiUsage = providerUsages == null
        ? null
        : multiProviderUsageOf(providerUsages);
    final colorScheme = context.colorScheme;
    final cardColor = SurfaceLevel.card.colorOf(colorScheme);
    final menuItems = buildProfileMenuItems(context, ref, profile);

    final Widget bodyMetrics;
    if (usage != null) {
      bodyMetrics = _buildUsageStub(
        context,
        profile,
        usage,
        stats,
        bottomBandHeight: bottomBandHeight,
      );
    } else if (providerUsages == null) {
      bodyMetrics = _buildPendingUsageStub(
        context,
        bottomBandHeight: bottomBandHeight,
      );
    } else if (providerUsages.length == 1) {
      final single = providerUsages.single;
      bodyMetrics = _buildUsageStub(
        context,
        profile,
        (
          used: single.used,
          total: single.total,
          remaining: single.remaining,
          share: (single.used / single.total).clamp(0.0, 1.0).toDouble(),
        ),
        stats,
        bottomBandHeight: bottomBandHeight,
        providerName: single.name,
        providerExpire: single.expireDate,
      );
    } else if (multiUsage != null) {
      bodyMetrics = _buildMultiUsageStub(
        context,
        measure,
        multiUsage,
        bottomBandHeight: bottomBandHeight,
        isWide: isWide,
      );
    } else {
      bodyMetrics = _buildStatsStub(
        context,
        profile,
        stats,
        customGroupsCount,
        bottomBandHeight: bottomBandHeight,
      );
    }
    final reveal = widget.metricsReveal.clamp(0.0, 1.0);
    final Widget revealedMetrics = reveal >= 1.0
        ? bodyMetrics
        : Opacity(
            opacity: reveal,
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - reveal)),
              child: bodyMetrics,
            ),
          );

    Widget cardShell({Key? key, required Widget child}) {
      return ClipPath(
        key: key,
        clipper: ShapeBorderClipper(shape: AppShape.all(AppCorner.xl)),
        child: ColoredBox(
          color: cardColor,
          child: SurfaceScope(level: SurfaceLevel.card, child: child),
        ),
      );
    }

    Widget buildPrimaryLandscapeCard({Key? key}) {
      return cardShell(
        key: key,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderInfo(context, profile, topBandHeight),
              const SizedBox(height: 14),
              revealedMetrics,
            ],
          ),
        ),
      );
    }

    Widget buildActionsLandscapeCard({Key? key}) {
      return cardShell(
        key: key,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _buildLandscapeActionMatrix(
            context,
            profile,
            isUpdating,
            topBandHeight: topBandHeight,
            bottomBandHeight: bottomBandHeight,
          ),
        ),
      );
    }

    Widget buildPortraitCard({Key? key}) {
      final isDark = colorScheme.brightness == Brightness.dark;
      final pageColor = SurfaceLevel.page.colorOf(colorScheme);
      final dashColor = colorScheme.onSurface.withValues(
        alpha: isDark ? 0.14 : 0.11,
      );
      Widget perforation = SizedBox(
        height: 18,
        child: CustomPaint(
          painter: _HorizontalPerforationPainter(
            notchColor: pageColor,
            dashColor: dashColor,
          ),
          child: const SizedBox.expand(),
        ),
      );
      if (reveal < 1.0) {
        perforation = Opacity(opacity: reveal, child: perforation);
      }
      return cardShell(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 10,
                children: [
                  Expanded(
                    child: _buildHeaderInfo(context, profile, topBandHeight),
                  ),
                  _buildPortraitActions(
                    context,
                    profile,
                    isUpdating,
                    menuItems,
                  ),
                ],
              ),
            ),
            perforation,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: revealedMetrics,
            ),
          ],
        ),
      );
    }

    if (widget.part == HeroCardPart.primaryOnly) {
      return widget.isWide ? buildPrimaryLandscapeCard() : buildPortraitCard();
    }
    if (widget.part == HeroCardPart.actionsOnly) {
      return buildActionsLandscapeCard();
    }

    final Widget passContent;
    if (widget.isWide) {
      passContent = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: widget.spacing,
          children: [
            Expanded(
              child: Opacity(
                opacity: widget.hidePrimary ? 0.0 : 1.0,
                child: buildPrimaryLandscapeCard(key: widget.primaryCardKey),
              ),
            ),
            Expanded(
              child: Opacity(
                opacity: widget.hideActions ? 0.0 : 1.0,
                child: buildActionsLandscapeCard(key: widget.actionsCardKey),
              ),
            ),
          ],
        ),
      );
    } else {
      passContent = Opacity(
        opacity: widget.hidePrimary ? 0.0 : 1.0,
        child: buildPortraitCard(key: widget.primaryCardKey),
      );
    }

    return ContextMenuRegion(
      menuItems: isUpdating ? null : menuItems,
      child: Focus(child: passContent),
    );
  }
}

class _PillAction {
  const _PillAction({
    required this.glyph,
    required this.label,
    required this.accent,
    required this.tinted,
    required this.onPressed,
    this.span = 1,
    this.loading = false,
  });

  final Glyph glyph;
  final String label;
  final Color accent;
  final bool tinted;
  final VoidCallback? onPressed;
  final int span;
  final bool loading;
}

class _GridSpanRowParentData extends ContainerBoxParentData<RenderBox> {}

/// Single-row grid whose items occupy integer column spans over an equal-unit
/// track with uniform [spacing], so a `span: 2` item matches `2 * unit + spacing`
/// exactly and works cleanly inside [IntrinsicHeight].
class _GridSpanRow extends MultiChildRenderObjectWidget {
  const _GridSpanRow({
    required this.spans,
    required this.spacing,
    required this.textDirection,
    required super.children,
  }) : assert(spans.length == children.length);

  final List<int> spans;
  final double spacing;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGridSpanRow(
    spans: spans,
    spacing: spacing,
    textDirection: textDirection,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGridSpanRow renderObject,
  ) {
    renderObject
      ..spans = spans
      ..spacing = spacing
      ..textDirection = textDirection;
  }
}

class _RenderGridSpanRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GridSpanRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GridSpanRowParentData> {
  _RenderGridSpanRow({
    required List<int> spans,
    required double spacing,
    required TextDirection textDirection,
  }) : _spans = spans,
       _spacing = spacing,
       _textDirection = textDirection;

  List<int> _spans;
  List<int> get spans => _spans;
  set spans(List<int> value) {
    if (listEquals(_spans, value)) return;
    _spans = value;
    markNeedsLayout();
  }

  double _spacing;
  double get spacing => _spacing;
  set spacing(double value) {
    if (_spacing == value) return;
    _spacing = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  TextDirection get textDirection => _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  int get _totalUnits => _spans.fold(0, (sum, span) => sum + span);

  double _widthForSpan(double totalWidth, int span) {
    final units = _totalUnits;
    if (units <= 0 || !totalWidth.isFinite) {
      return 0;
    }
    final unitWidth = math.max(
      0.0,
      (totalWidth - (units - 1) * _spacing) / units,
    );
    return unitWidth * span + (span - 1) * _spacing;
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GridSpanRowParentData) {
      child.parentData = _GridSpanRowParentData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var total = 0.0;
    var count = 0;
    var child = firstChild;
    while (child != null) {
      total += child.getMinIntrinsicWidth(height);
      count++;
      child = childAfter(child);
    }
    return count > 1 ? total + (count - 1) * _spacing : total;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    var total = 0.0;
    var count = 0;
    var child = firstChild;
    while (child != null) {
      total += child.getMaxIntrinsicWidth(height);
      count++;
      child = childAfter(child);
    }
    return count > 1 ? total + (count - 1) * _spacing : total;
  }

  double _computeIntrinsicHeight(double width, {required bool maxMode}) {
    var result = 0.0;
    var index = 0;
    var child = firstChild;
    while (child != null) {
      final span = index < _spans.length ? _spans[index] : 1;
      final childWidth = width.isFinite
          ? _widthForSpan(width, span)
          : double.infinity;
      final h = maxMode
          ? child.getMaxIntrinsicHeight(childWidth)
          : child.getMinIntrinsicHeight(childWidth);
      if (h > result) {
        result = h;
      }
      index++;
      child = childAfter(child);
    }
    return result;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _computeIntrinsicHeight(width, maxMode: false);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _computeIntrinsicHeight(width, maxMode: true);

  @override
  void performLayout() {
    final totalWidth = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : computeMaxIntrinsicWidth(constraints.maxHeight);
    var maxHeight = constraints.minHeight;
    final widths = <double>[];
    var index = 0;
    var child = firstChild;
    while (child != null) {
      final span = index < _spans.length ? _spans[index] : 1;
      final w = _widthForSpan(totalWidth, span);
      widths.add(w);
      child.layout(
        BoxConstraints(
          minWidth: w,
          maxWidth: w,
          minHeight: constraints.minHeight,
          maxHeight: constraints.maxHeight,
        ),
        parentUsesSize: true,
      );
      if (child.size.height > maxHeight) {
        maxHeight = child.size.height;
      }
      index++;
      child = childAfter(child);
    }
    final resolvedHeight = constraints.constrainHeight(maxHeight);
    final isRtl = _textDirection == TextDirection.rtl;
    var cursor = isRtl ? totalWidth : 0.0;
    index = 0;
    child = firstChild;
    while (child != null) {
      final w = widths[index];
      if (child.size.height != resolvedHeight) {
        child.layout(
          BoxConstraints.tightFor(width: w, height: resolvedHeight),
          parentUsesSize: true,
        );
      }
      final dx = isRtl ? cursor - w : cursor;
      (child.parentData! as _GridSpanRowParentData).offset = Offset(dx, 0);
      cursor = isRtl ? dx - _spacing : dx + w + _spacing;
      index++;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(totalWidth, resolvedHeight));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _PrimaryActionTile extends StatelessWidget {
  const _PrimaryActionTile({required this.action, required this.height});

  final _PillAction action;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final fill = action.tinted
        ? action.accent.withValues(alpha: isDark ? 0.18 : 0.11)
        : DashboardColors.of(context).tone;
    final foreground = action.tinted ? action.accent : colorScheme.onSurface;
    return SizedBox(
      height: height,
      child: PressSurface(
        fill: fill,
        foreground: foreground,
        shape: AppShape.all(14),
        minimum: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        onPressed: action.onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (action.loading)
              const ActivityIndicator(size: 15)
            else
              GlyphIcon(action.glyph, size: 16),
            Flexible(
              child: Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
    this.accent,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final fill =
        accent?.withValues(alpha: isDark ? 0.18 : 0.11) ??
        DashboardColors.of(context).tone;
    final foreground = accent ?? colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: PressSurface(
        fill: fill,
        foreground: foreground,
        shape: AppShape.full,
        minimum: const BoxConstraints.tightFor(width: 36, height: 36),
        onPressed: onPressed,
        child: Center(child: child),
      ),
    );
  }
}

class _StubAction {
  const _StubAction({
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;
}

class _SecondaryActionTile extends StatelessWidget {
  const _SecondaryActionTile({required this.action, required this.height});

  final _StubAction action;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final fill = action.danger
        ? colorScheme.error.withValues(alpha: isDark ? 0.16 : 0.10)
        : DashboardColors.of(context).tone;
    final iconColor = action.danger ? colorScheme.error : colorScheme.onSurface;
    final labelColor = action.danger
        ? colorScheme.error
        : colorScheme.onSurfaceVariant;
    return Tooltip(
      message: action.label,
      child: SizedBox(
        height: height,
        child: PressSurface(
          fill: fill,
          foreground: iconColor,
          shape: AppShape.all(14),
          minimum: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
          onPressed: action.onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 5,
            children: [
              GlyphIcon(action.glyph, size: 17, color: iconColor),
              Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: labelColor, height: 1.0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HorizontalPerforationPainter extends CustomPainter {
  const _HorizontalPerforationPainter({
    required this.notchColor,
    required this.dashColor,
  });

  final Color notchColor;
  final Color dashColor;

  static const _notchRadius = 9.0;
  static const _dashWidth = 5.0;
  static const _dashGap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final dashPaint = Paint()
      ..color = dashColor
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    var x = _notchRadius + 6.0;
    final maxX = size.width - _notchRadius - 6.0;
    while (x < maxX) {
      final endX = math.min(x + _dashWidth, maxX);
      canvas.drawLine(Offset(x, y), Offset(endX, y), dashPaint);
      x += _dashWidth + _dashGap;
    }
    final notchPaint = Paint()..color = notchColor;
    canvas.drawCircle(Offset(0, y), _notchRadius, notchPaint);
    canvas.drawCircle(Offset(size.width, y), _notchRadius, notchPaint);
  }

  @override
  bool shouldRepaint(_HorizontalPerforationPainter oldDelegate) =>
      oldDelegate.notchColor != notchColor ||
      oldDelegate.dashColor != dashColor;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: color, shape: AppShape.circle),
      child: const SizedBox.square(dimension: 7),
    );
  }
}

/// Segmented pill progress bar matching [ProportionBar] geometry (8dp full-pill
/// height, 2dp gaps) with exact byte-proportional widths and a minimal visible
/// floor for non-zero segments.
class _SegmentedTrafficBar extends StatelessWidget {
  const _SegmentedTrafficBar({
    required this.segments,
    required this.trackColor,
  });

  static const _height = 8.0;
  static const _gap = 2.0;
  static const _scale = 10000;
  static const _minFlex = 180;

  final List<({int value, Color color})> segments;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final positive = [
      for (final segment in segments)
        if (segment.value > 0) segment,
    ];
    final total = positive.fold<int>(0, (sum, s) => sum + s.value);
    return ClipRSuperellipse(
      borderRadius: AppRadius.full,
      child: SizedBox(
        height: _height,
        child: total <= 0
            ? ColoredBox(color: trackColor)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, segment) in positive.indexed) ...[
                    if (index > 0) const SizedBox(width: _gap),
                    Expanded(
                      flex: math.max(
                        _minFlex,
                        (segment.value * _scale / total).round(),
                      ),
                      child: ColoredBox(color: segment.color),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
