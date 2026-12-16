import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/widgets/text_ink.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

import 'ring_chart.dart';
import 'site_icon.dart';

enum TrafficStatsPeriod { day, week, month }

enum TrafficStatsRankTab { domain, process, node, profile }

Color trafficUploadColor(BuildContext context) =>
    DashboardColors.of(context).series2;

Color trafficDownloadColor(BuildContext context) => context.colorScheme.primary;

String trafficStatsDayKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime _weekStart(DateTime date) {
  final d = _dateOnly(date);
  return d.subtract(Duration(days: d.weekday - DateTime.monday));
}

DateTime _monthEnd(int year, int month) => DateTime(year, month + 1, 0);

(String start, String end) trafficStatsDateRange(
  TrafficStatsPeriod period,
  DateTime anchor,
) {
  final d = _dateOnly(anchor);
  switch (period) {
    case TrafficStatsPeriod.day:
      final key = trafficStatsDayKey(d);
      return (key, key);
    case TrafficStatsPeriod.week:
      final start = _weekStart(d);
      final end = start.add(const Duration(days: 6));
      return (trafficStatsDayKey(start), trafficStatsDayKey(end));
    case TrafficStatsPeriod.month:
      final start = DateTime(d.year, d.month, 1);
      final end = _monthEnd(d.year, d.month);
      return (trafficStatsDayKey(start), trafficStatsDayKey(end));
  }
}

DateTime trafficStatsStepAnchor(
  TrafficStatsPeriod period,
  DateTime anchor,
  int delta,
) {
  final d = _dateOnly(anchor);
  switch (period) {
    case TrafficStatsPeriod.day:
      return d.add(Duration(days: delta));
    case TrafficStatsPeriod.week:
      return d.add(Duration(days: delta * 7));
    case TrafficStatsPeriod.month:
      return DateTime(d.year, d.month + delta, 1);
  }
}

bool trafficStatsCanStepForward(
  TrafficStatsPeriod period,
  DateTime anchor, [
  DateTime? now,
]) {
  final current = _dateOnly(now ?? DateTime.now());
  final d = _dateOnly(anchor);
  switch (period) {
    case TrafficStatsPeriod.day:
      return d.isBefore(current);
    case TrafficStatsPeriod.week:
      return _weekStart(d).isBefore(_weekStart(current));
    case TrafficStatsPeriod.month:
      return d.year < current.year ||
          (d.year == current.year && d.month < current.month);
  }
}

String trafficStatsPeriodLabel(TrafficStatsPeriod period, DateTime anchor) {
  final d = _dateOnly(anchor);
  switch (period) {
    case TrafficStatsPeriod.day:
      return trafficStatsDayKey(d);
    case TrafficStatsPeriod.week:
      final start = _weekStart(d);
      final end = start.add(const Duration(days: 6));
      String mmdd(DateTime v) =>
          '${v.month.toString().padLeft(2, '0')}/${v.day.toString().padLeft(2, '0')}';
      if (start.year != end.year) {
        return '${trafficStatsDayKey(start)} \u2013 ${trafficStatsDayKey(end)}';
      }
      return '${start.year} ${mmdd(start)} \u2013 ${mmdd(end)}';
    case TrafficStatsPeriod.month:
      return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
  }
}

String trafficStatsFormatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  final show = bytes.traffic;
  return '${show.value} ${show.unit}';
}

String trafficStatsFormatAxisBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  final show = bytes.traffic;
  return '${show.value} ${show.unit}';
}

class _HeaderIconBadge extends StatelessWidget {
  const _HeaderIconBadge({required this.glyph, required this.color});

  final Glyph glyph;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: AppShape.sm,
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: GlyphIcon(glyph, size: 18, color: color),
      ),
    );
  }
}

class _GlyphBadge extends StatelessWidget {
  const _GlyphBadge({
    required this.glyph,
    required this.color,
    this.size = 28,
    this.iconSize = 16,
  });

  final Glyph glyph;
  final Color color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.14),
        shape: AppShape.all(AppCorner.sm),
      ),
      child: GlyphIcon(glyph, size: iconSize, color: color),
    );
  }
}

class TrafficStatsPeriodBar extends StatelessWidget {
  const TrafficStatsPeriodBar({
    super.key,
    required this.period,
    required this.anchor,
    required this.onPeriodChanged,
    required this.onStep,
  });

  final TrafficStatsPeriod period;
  final DateTime anchor;
  final ValueChanged<TrafficStatsPeriod> onPeriodChanged;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final canForward = trafficStatsCanStepForward(period, anchor);
    final segments = SegmentedControl<TrafficStatsPeriod>(
      segments: [
        (TrafficStatsPeriod.day, l.trafficStatsDay),
        (TrafficStatsPeriod.week, l.trafficStatsWeek),
        (TrafficStatsPeriod.month, l.trafficStatsMonth),
      ],
      value: period,
      onChanged: onPeriodChanged,
    );
    final dateStepper = Card(
      radius: AppCorner.full,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            IconButton(
              icon: const GlyphIcon(AppGlyphs.chevronBack, size: 18),
              onPressed: () => onStep(-1),
            ),
            Expanded(
              child: Text(
                trafficStatsPeriodLabel(period, anchor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .toTabular,
              ),
            ),
            IconButton(
              icon: const GlyphIcon(AppGlyphs.chevronForward, size: 18),
              onPressed: canForward ? () => onStep(1) : null,
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) {
          return Row(
            children: [
              SizedBox(width: 248, child: segments),
              const SizedBox(width: 12),
              Expanded(child: dateStepper),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [segments, const SizedBox(height: 10), dateStepper],
        );
      },
    );
  }
}

class TrafficStatsDisabledCard extends StatelessWidget {
  const TrafficStatsDisabledCard({super.key, required this.onEnable});

  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _GlyphBadge(
            glyph: AppGlyphs.dataUsage,
            color: cs.primary,
            size: 56,
            iconSize: 28,
          ),
          const SizedBox(height: 16),
          Text(
            l.trafficStatsDisabled,
            textAlign: TextAlign.center,
            style: AppTextStyle.title3.of(context, emphasized: true),
          ),
          const SizedBox(height: 8),
          Text(
            l.trafficStatsDisabledDesc,
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onEnable,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(l.trafficStatsEnable),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TrafficStatsDisabledBanner extends StatelessWidget {
  const TrafficStatsDisabledBanner({super.key, required this.onEnable});

  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          _GlyphBadge(glyph: AppGlyphs.dataUsage, color: cs.primary, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.trafficStatsDisabled,
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                const SizedBox(height: 2),
                Text(
                  l.trafficStatsDisabledDesc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: onEnable,
            child: Text(l.trafficStatsEnableAction),
          ),
        ],
      ),
    );
  }
}

class TrafficStatsOverviewCard extends StatelessWidget {
  const TrafficStatsOverviewCard({
    super.key,
    required this.result,
    this.fillHeight = false,
  });

  final TrafficStatsResult result;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final proxyColor = trafficDownloadColor(context);
    final directColor = trafficUploadColor(context);
    final proxyTotal = result.proxyTotal;
    final directTotal = (result.total - proxyTotal).clamp(0, result.total);
    final routeTotal = proxyTotal + directTotal;
    final proxyPct = routeTotal > 0
        ? (proxyTotal * 100 / routeTotal).round()
        : 0;
    final directPct = routeTotal > 0 ? 100 - proxyPct : 0;
    final showDirectCenter = directTotal > proxyTotal;
    final centerPct = showDirectCenter ? directPct : proxyPct;
    final centerLabel = showDirectCenter ? l.direct : l.proxies;
    final centerColor = routeTotal > 0
        ? (showDirectCenter ? directColor : proxyColor)
        : cs.onSurfaceVariant;
    final trackColor = DashboardColors.of(context).tone2;

    final topRow = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _HeaderIconBadge(
                      glyph: AppGlyphs.dataUsage,
                      color: proxyColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          l.trafficStatsOverview,
                          maxLines: 1,
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          l.trafficStatsTotal,
                          maxLines: 1,
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          trafficStatsFormatBytes(result.total),
                          maxLines: 1,
                          style: AppTextStyle.title1
                              .of(context, emphasized: true)
                              .toTabular,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final dir in [
                            (arrow: '\u2193', bytes: result.down),
                            (arrow: '\u2191', bytes: result.up),
                          ])
                            DecoratedBox(
                              decoration: ShapeDecoration(
                                color: DashboardColors.of(context).tone,
                                shape: AppShape.full,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                child: Text(
                                  '${dir.arrow} ${trafficStatsFormatBytes(dir.bytes)}',
                                  maxLines: 1,
                                  style: AppTextStyle.caption1
                                      .of(context)
                                      .toTabular
                                      .copyWith(color: cs.onSurfaceVariant),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox.shrink(),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 86, maxHeight: 86),
              child: AspectRatio(
                aspectRatio: 1,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: MediaQuery.withNoTextScaling(
                    child: RingChart(
                      size: 86,
                      strokeWidth: 4.0,
                      tickCount: 20,
                      trackColor: trackColor,
                      innerDiscColor: routeTotal > 0
                          ? centerColor.withValues(alpha: 0.08)
                          : trackColor.withValues(alpha: 0.35),
                      total: routeTotal > 0 ? routeTotal.toDouble() : null,
                      segments: [
                        RingSegment(
                          value: proxyTotal.toDouble(),
                          color: proxyColor,
                        ),
                        RingSegment(
                          value: directTotal.toDouble(),
                          color: directColor,
                        ),
                      ],
                      centerChild: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$centerPct%',
                                style: AppTextStyle.headline
                                    .of(context, emphasized: true)
                                    .toTabular
                                    .copyWith(
                                      fontSize: 14.5,
                                      height: 1.15,
                                      color: centerColor,
                                    ),
                              ),
                              Text(
                                centerLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(
                                      fontSize: 10.5,
                                      height: 1.2,
                                      color: cs.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fillHeight) Expanded(child: topRow) else topRow,
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 6,
                  child: _TrafficStatsRunningTime(
                    seconds: result.runningSeconds,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _TrafficStatsRouteBlock(
                          name: l.proxies,
                          color: proxyColor,
                          bytes: proxyTotal,
                          blockKey: const ValueKey('traffic-stats-proxy-total'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _TrafficStatsRouteBlock(
                          name: l.direct,
                          color: directColor,
                          bytes: directTotal,
                          blockKey: const ValueKey(
                            'traffic-stats-direct-total',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrafficStatsRouteBlock extends StatelessWidget {
  const _TrafficStatsRouteBlock({
    required this.name,
    required this.color,
    required this.bytes,
    required this.blockKey,
  });

  final String name;
  final Color color;
  final int bytes;
  final Key blockKey;

  @override
  Widget build(BuildContext context) {
    final value = trafficStatsFormatBytes(bytes).split(' ');
    return DecoratedBox(
      key: blockKey,
      decoration: ShapeDecoration(
        color: DashboardColors.of(context).tone,
        shape: AppShape.md,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: color,
                        shape: AppShape.circle,
                      ),
                      child: const SizedBox.square(dimension: 6),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      name,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: value.first),
                      TextSpan(
                        text: ' ${value.last}',
                        style: AppTextStyle.caption2
                            .of(context)
                            .copyWith(
                              color: context.colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: true)
                      .toTabular,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrafficStatsRunningTime extends StatelessWidget {
  const _TrafficStatsRunningTime({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final duration = Duration(seconds: seconds);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final headerScale = math.max(1.0, textScale);
    final numberStyle = AppTextStyle.title1
        .of(context, emphasized: true)
        .toTabular
        .copyWith(fontWeight: FontWeight.w600);
    final unitStyle = AppTextStyle.caption2
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 88),
      child: DecoratedBox(
        key: const ValueKey('traffic-stats-running-time'),
        decoration: ShapeDecoration(
          color: DashboardColors.of(context).tone,
          shape: AppShape.lg,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            mainAxisSize: MainAxisSize.min,
            children: [
              _RunningTimeTitle(
                title: l.trafficStatsRunningTime,
                scale: headerScale,
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 34 * textScale,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${duration.inHours}',
                          style: numberStyle,
                        ),
                        TextSpan(
                          text: ' ${l.trafficStatsHourUnit}',
                          style: unitStyle,
                        ),
                        TextSpan(
                          text: ' ${duration.inMinutes.remainder(60)}',
                          style: numberStyle,
                        ),
                        TextSpan(
                          text: ' ${l.trafficStatsMinuteUnit}',
                          style: unitStyle,
                        ),
                      ],
                    ),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RunningTimeTitle extends StatefulWidget {
  const _RunningTimeTitle({required this.title, required this.scale});

  final String title;
  final double scale;

  @override
  State<_RunningTimeTitle> createState() => _RunningTimeTitleState();
}

class _RunningTimeTitleState extends State<_RunningTimeTitle> {
  (String, TextStyle, double, TextDirection, Locale?)? _inkKey;
  Future<TextInk?>? _measurement;

  @override
  Widget build(BuildContext context) {
    final color = context.colorScheme.onSurfaceVariant;
    final density = DashboardDensity.of(
      MediaQuery.sizeOf(context) / widget.scale,
    );
    final style =
        (density.isDesktop
                ? DashboardText.cardTitle(context)
                : DashboardText.mobileCardTitle(context))
            .copyWith(color: color);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final key = (
      widget.title,
      style,
      scaler.scale(style.fontSize!),
      direction,
      locale,
    );

    if (_inkKey != key) {
      _inkKey = key;
      // Capitals give an alphabetic title its visual height without descenders.
      final capitals = widget.title.runes
          .map(String.fromCharCode)
          .where(
            (letter) =>
                letter == letter.toUpperCase() &&
                letter != letter.toLowerCase(),
          )
          .join();
      _measurement = measureTextInk(
        capitals.isEmpty ? widget.title : capitals,
        style,
        scaler,
        textDirection: direction,
        locale: locale,
      );
    }

    final clock = GlyphIcon(
      AppGlyphs.clock,
      size: DashboardCardHeader.glyphSize,
      color: color,
    );
    final label = Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return SizedBox(
      height:
          (density.isDesktop ? DashboardCardHeader.height : 26) * widget.scale,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FutureBuilder<TextInk?>(
          key: ValueKey(key),
          future: _measurement,
          builder: (context, snapshot) {
            final ink = snapshot.data;
            return Row(
              spacing: 8,
              crossAxisAlignment: ink == null
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (ink == null)
                  clock
                else
                  BaselineAt(
                    baseline:
                        DashboardCardHeader.glyphSize / 2 +
                        (ink.ascent - ink.descent) / 2,
                    child: clock,
                  ),
                Expanded(child: label),
              ],
            );
          },
        ),
      ),
    );
  }
}

class TrafficStatsTrendCard extends StatefulWidget {
  const TrafficStatsTrendCard({
    super.key,
    required this.points,
    required this.period,
    this.fillHeight = false,
  });

  final List<TrafficStatsPoint> points;
  final TrafficStatsPeriod period;
  final bool fillHeight;

  @override
  State<TrafficStatsTrendCard> createState() => _TrafficStatsTrendCardState();
}

class _TrafficStatsTrendCardState extends State<TrafficStatsTrendCard> {
  int? _selectedIndex;
  int? _tappedAlreadySelectedIndex;
  ScrollPosition? _scrollPosition;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scrollPosition) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
      _scrollPosition = position;
      _scrollPosition?.isScrollingNotifier.addListener(_onScrollChanged);
    }
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _onScrollChanged() {
    if (_scrollPosition?.isScrollingNotifier.value == true) {
      _clearSelection();
    }
  }

  void _clearSelection() {
    _tappedAlreadySelectedIndex = null;
    if (_selectedIndex != null && mounted) {
      setState(() => _selectedIndex = null);
    }
  }

  @override
  void didUpdateWidget(covariant TrafficStatsTrendCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final rangeChanged =
        oldWidget.period != widget.period ||
        oldWidget.points.length != widget.points.length ||
        (oldWidget.points.isNotEmpty &&
            widget.points.isNotEmpty &&
            oldWidget.points.first.label != widget.points.first.label);
    if (rangeChanged ||
        (_selectedIndex != null && _selectedIndex! >= widget.points.length)) {
      _selectedIndex = null;
      _tappedAlreadySelectedIndex = null;
    }
  }

  int? _indexFromDx(double dx, double width, double rightPad) {
    final count = widget.points.length;
    if (count == 0) return null;
    const leftPad = _TrendBarPainter._leftPad;
    final chartWidth = width - leftPad - rightPad;
    if (chartWidth <= 0) return null;
    final rel = ((dx - leftPad) / chartWidth).clamp(0.0, 0.9999);
    return (rel * count).floor().clamp(0, count - 1);
  }

  void _updateIndexFromDx(double dx, double width, double rightPad) {
    final idx = _indexFromDx(dx, width, rightPad);
    if (idx != null && idx != _selectedIndex) {
      setState(() => _selectedIndex = idx);
    }
  }

  String _pointDisplayLabel(TrafficStatsPoint point) {
    switch (widget.period) {
      case TrafficStatsPeriod.day:
        return '${point.label}:00';
      case TrafficStatsPeriod.week:
        final parts = point.label.split('-');
        return parts.length == 3 ? '${parts[1]}/${parts[2]}' : point.label;
      case TrafficStatsPeriod.month:
        return point.label;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final upColor = trafficUploadColor(context);
    final downColor = trafficDownloadColor(context);
    final hasAnyTraffic = widget.points.any((p) => p.total > 0);
    final activePoint =
        _selectedIndex != null && _selectedIndex! < widget.points.length
        ? widget.points[_selectedIndex!]
        : null;

    final labelStyle = AppTextStyle.caption2
        .of(context)
        .toTabular
        .copyWith(color: cs.onSurfaceVariant);
    final rightPad = _TrendBarPainter.measureRightPad(
      widget.points,
      labelStyle,
    );

    final chartArea = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 136),
      child: !hasAnyTraffic
          ? Center(
              child: Text(
                l.noData,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            )
          : Builder(
              builder: (chartCtx) {
                double chartWidth() =>
                    (chartCtx.findRenderObject() as RenderBox?)?.size.width ??
                    0;

                return TapRegion(
                  onTapOutside: (_) => _clearSelection(),
                  child: MouseRegion(
                    onHover: (e) => _updateIndexFromDx(
                      e.localPosition.dx,
                      chartWidth(),
                      rightPad,
                    ),
                    onExit: (_) => _clearSelection(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        final idx = _indexFromDx(
                          d.localPosition.dx,
                          chartWidth(),
                          rightPad,
                        );
                        if (idx == null) return;
                        if (idx == _selectedIndex) {
                          _tappedAlreadySelectedIndex = idx;
                        } else {
                          _tappedAlreadySelectedIndex = null;
                          setState(() => _selectedIndex = idx);
                        }
                      },
                      onTap: () {
                        if (_tappedAlreadySelectedIndex != null) {
                          _clearSelection();
                        }
                      },
                      onTapCancel: () {
                        _tappedAlreadySelectedIndex = null;
                      },
                      onHorizontalDragStart: (d) {
                        _tappedAlreadySelectedIndex = null;
                        _updateIndexFromDx(
                          d.localPosition.dx,
                          chartWidth(),
                          rightPad,
                        );
                      },
                      onHorizontalDragUpdate: (d) {
                        _tappedAlreadySelectedIndex = null;
                        _updateIndexFromDx(
                          d.localPosition.dx,
                          chartWidth(),
                          rightPad,
                        );
                      },
                      child: CustomPaint(
                        size: const Size(double.infinity, 136),
                        painter: _TrendBarPainter(
                          points: widget.points,
                          period: widget.period,
                          selectedIndex: _selectedIndex,
                          rightPad: rightPad,
                          downloadColor: downColor,
                          uploadColor: upColor,
                          gridColor: Divider.colorOf(context),
                          gridThickness: Divider.separatorThicknessOf(context),
                          highlightColor: cs.primary.withValues(alpha: 0.08),
                          labelStyle: labelStyle,
                          activeLabelStyle: AppTextStyle.caption2
                              .of(context, emphasized: true)
                              .toTabular
                              .copyWith(color: cs.primary),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );

    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: widget.fillHeight ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _HeaderIconBadge(glyph: AppGlyphs.ranking, color: downColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.trafficStatsTrend,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline.of(context, emphasized: true),
                ),
              ),
              const SizedBox(width: 8),
              if (activePoint != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: ShapeDecoration(
                    color: DashboardColors.of(context).tone,
                    shape: AppShape.full,
                  ),
                  child: Text(
                    '${_pointDisplayLabel(activePoint)}  \u2193 ${trafficStatsFormatAxisBytes(activePoint.down)}  \u2191 ${trafficStatsFormatAxisBytes(activePoint.up)}',
                    style: AppTextStyle.caption2
                        .of(context, emphasized: true)
                        .toTabular,
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: downColor, label: l.download),
                    const SizedBox(width: 10),
                    _LegendDot(color: upColor, label: l.upload),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (widget.fillHeight) Expanded(child: chartArea) else chartArea,
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: ShapeDecoration(color: color, shape: AppShape.full),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _TrendBarPainter extends CustomPainter {
  _TrendBarPainter({
    required this.points,
    required this.period,
    required this.selectedIndex,
    required this.rightPad,
    required this.downloadColor,
    required this.uploadColor,
    required this.gridColor,
    required this.gridThickness,
    required this.highlightColor,
    required this.labelStyle,
    required this.activeLabelStyle,
  });

  final List<TrafficStatsPoint> points;
  final TrafficStatsPeriod period;
  final int? selectedIndex;
  final double rightPad;
  final Color downloadColor;
  final Color uploadColor;
  final Color gridColor;
  final double gridThickness;
  final Color highlightColor;
  final TextStyle labelStyle;
  final TextStyle activeLabelStyle;

  static const _leftPad = 4.0;
  static const _minRightPad = 46.0;
  static const _topPad = 10.0;
  static const _bottomPad = 24.0;
  static const _axisGap = 8.0;
  static const _unitNames = ['B', 'KB', 'MB', 'GB', 'TB'];
  static const _niceSteps = [
    1.0,
    1.2,
    1.6,
    2.0,
    2.4,
    3.0,
    4.0,
    5.0,
    6.0,
    8.0,
    10.0,
  ];

  static ({int maxBytes, String topLabel, String midLabel}) _scaleOf(
    List<TrafficStatsPoint> points,
  ) {
    var rawMax = 0;
    for (final p in points) {
      if (p.total > rawMax) rawMax = p.total;
    }
    if (rawMax <= 0) {
      return (maxBytes: 1, topLabel: '1 B', midLabel: '0.5 B');
    }
    var factor = 1.0;
    var unitIdx = 0;
    while (rawMax / factor >= 1024 && unitIdx < _unitNames.length - 1) {
      factor *= 1024;
      unitIdx++;
    }
    final val = rawMax / factor;
    final mag = math.pow(10, (math.log(val) / math.ln10).floor()).toDouble();
    final norm = val / mag;
    var step = 10.0;
    for (final candidate in _niceSteps) {
      if (norm <= candidate + 1e-9) {
        step = candidate;
        break;
      }
    }
    final topVal = step * mag;
    final midVal = topVal / 2;
    final maxBytes = math.max(rawMax, (topVal * factor).round());
    final decimals = unitIdx == 0 ? 0 : 1;
    final unit = _unitNames[unitIdx];
    return (
      maxBytes: maxBytes,
      topLabel: '${topVal.fixed(decimals: decimals)} $unit',
      midLabel: '${midVal.fixed(decimals: decimals)} $unit',
    );
  }

  static double measureRightPad(
    List<TrafficStatsPoint> points,
    TextStyle labelStyle,
  ) {
    final scale = _scaleOf(points);
    var maxWidth = 0.0;
    for (final text in ['0', scale.topLabel, scale.midLabel]) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width > maxWidth) maxWidth = tp.width;
    }
    return math.max(_minRightPad, maxWidth + _axisGap);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const chartLeft = _leftPad;
    final chartRight = size.width - rightPad;
    const chartTop = _topPad;
    final chartBottom = size.height - _bottomPad;
    final chartWidth = chartRight - chartLeft;
    final chartHeight = chartBottom - chartTop;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final scale = _scaleOf(points);
    final maxTotal = scale.maxBytes;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = gridThickness;
    final dashPaint = Paint()
      ..color = gridColor
      ..strokeWidth = gridThickness;

    const steps = 2;
    for (var s = 0; s <= steps; s++) {
      final frac = s / steps;
      final y = chartBottom - chartHeight * frac;
      canvas.drawLine(Offset(chartLeft, y), Offset(chartRight, y), gridPaint);

      final label = s == 0
          ? '0'
          : s == steps
          ? scale.topLabel
          : scale.midLabel;
      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(chartRight + _axisGap, math.max(0.0, y - tp.height / 2)),
      );
    }

    final count = points.length;
    final slotWidth = chartWidth / count;
    final guideBottom = math.min(size.height - 2.0, chartBottom + 20.0);
    for (final boundary in _verticalGuideIndices(count)) {
      final x = chartLeft + boundary * slotWidth;
      _drawDashedVerticalLine(canvas, x, chartTop, guideBottom, dashPaint);
    }

    final barWidth = math.max(
      4.0,
      math.min(
        count <= 10 ? 36.0 : 18.0,
        slotWidth * (count <= 10 ? 0.64 : 0.68),
      ),
    );
    final cornerRadius = math.min(
      AppCorner.sm,
      (barWidth / 4).roundToDouble(),
    );
    final barRadius = Radius.circular(cornerRadius);

    for (var i = 0; i < count; i++) {
      final point = points[i];
      final slotLeft = chartLeft + i * slotWidth;
      final cx = slotLeft + slotWidth / 2;
      final isSelected = selectedIndex == i;
      final alpha = selectedIndex == null || isSelected ? 1.0 : 0.35;

      if (point.total > 0) {
        final totalH = math
            .max(3.0, (point.total / maxTotal) * chartHeight)
            .clamp(3.0, chartHeight)
            .toDouble();
        final downH = point.down == 0
            ? 0.0
            : math.min(totalH, math.max(2.0, totalH * point.down / point.total));
        final upH = math.max(0.0, totalH - downH);

        final barLeft = cx - barWidth / 2;
        final barRight = cx + barWidth / 2;
        final barTop = chartBottom - totalH;
        final barRect = Rect.fromLTRB(barLeft, barTop, barRight, chartBottom);
        final superellipse = RSuperellipse.fromRectAndRadius(
          barRect,
          barRadius,
        );

        canvas.save();
        if (system.isDesktop) {
          canvas.clipPath(Path()..addRSuperellipse(superellipse));
        } else {
          canvas.clipRSuperellipse(superellipse);
        }
        if (upH > 0) {
          canvas.drawRect(
            Rect.fromLTRB(barLeft, barTop, barRight, barTop + upH),
            Paint()..color = uploadColor.withValues(alpha: uploadColor.a * alpha),
          );
        }
        if (downH > 0) {
          canvas.drawRect(
            Rect.fromLTRB(barLeft, chartBottom - downH, barRight, chartBottom),
            Paint()
              ..color = downloadColor.withValues(alpha: downloadColor.a * alpha),
          );
        }
        canvas.restore();
      }

      if (_shouldShowTick(i, count)) {
        final tp = TextPainter(
          text: TextSpan(
            text: _shortAxisLabel(point.label),
            style: isSelected ? activeLabelStyle : labelStyle,
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = period == TrafficStatsPeriod.week
            ? (cx - tp.width / 2)
                  .clamp(chartLeft, math.max(chartLeft, chartRight - tp.width))
                  .toDouble()
            : (slotLeft + 4.0)
                  .clamp(chartLeft, math.max(chartLeft, chartRight - tp.width))
                  .toDouble();
        tp.paint(canvas, Offset(x, chartBottom + 6));
      }
    }
  }

  List<int> _verticalGuideIndices(int count) {
    switch (period) {
      case TrafficStatsPeriod.day:
        return [for (var i = 0; i < count; i += 6) i, count];
      case TrafficStatsPeriod.week:
        return [for (var i = 0; i <= count; i++) i];
      case TrafficStatsPeriod.month:
        return [
          for (var i = 0; i < count; i += 7)
            if (i == 0 || count - i >= 4) i,
          count,
        ];
    }
  }

  void _drawDashedVerticalLine(
    Canvas canvas,
    double x,
    double top,
    double bottom,
    Paint paint,
  ) {
    const dash = 2.5;
    const gap = 2.5;
    var y = top;
    while (y < bottom) {
      final nextY = math.min(y + dash, bottom);
      canvas.drawLine(Offset(x, y), Offset(x, nextY), paint);
      y += dash + gap;
    }
  }

  bool _shouldShowTick(int index, int count) {
    switch (period) {
      case TrafficStatsPeriod.day:
        return index == 0 || index == 6 || index == 12 || index == 18;
      case TrafficStatsPeriod.week:
        return true;
      case TrafficStatsPeriod.month:
        return (index % 7 == 0) && (index == 0 || count - index >= 4);
    }
  }

  String _shortAxisLabel(String raw) {
    switch (period) {
      case TrafficStatsPeriod.day:
        return raw;
      case TrafficStatsPeriod.week:
        final parts = raw.split('-');
        return parts.length == 3 ? '${parts[1]}/${parts[2]}' : raw;
      case TrafficStatsPeriod.month:
        final parts = raw.split('-');
        return parts.length == 3
            ? '${int.tryParse(parts[2]) ?? parts[2]}'
            : raw;
    }
  }

  @override
  bool shouldRepaint(covariant _TrendBarPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.period != period ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.rightPad != rightPad ||
      oldDelegate.downloadColor != downloadColor ||
      oldDelegate.uploadColor != uploadColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.gridThickness != gridThickness;
}

class TrafficStatsRuleHitsSection extends StatelessWidget {
  const TrafficStatsRuleHitsSection({
    super.key,
    required this.rules,
    required this.totalHits,
    this.horizontalPadding = 16,
  });

  final List<TrafficStatsItem> rules;
  final int totalHits;
  final double horizontalPadding;

  static const _ringPalette = [
    Color(0xFF4C8DFF),
    Color(0xFF34C759),
    Color(0xFFFF9F0A),
    Color(0xFFAF52DE),
    Color(0xFFFF375F),
    Color(0xFF30B0C7),
  ];

  @override
  Widget build(BuildContext context) {
    if (rules.isEmpty) return const SizedBox.shrink();
    final l = context.appLocalizations;
    final sideInsets = EdgeInsets.symmetric(horizontal: horizontalPadding);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: sideInsets,
          child: ListHeader(title: l.trafficStatsRuleHits),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: sideInsets,
          child: IntrinsicHeight(
            child: Row(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rules.length; i++)
                  _RuleHitCard(
                    item: rules[i],
                    totalHits: totalHits,
                    accent: _ringPalette[i % _ringPalette.length],
                    hitCountText: l.trafficStatsHitCount(rules[i].hits),
                    defaultBadge: l.defaultText,
                    fallbackRuleBadge: l.rule,
                    trackColor: DashboardColors.of(context).tone2,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RuleHitCard extends StatelessWidget {
  const _RuleHitCard({
    required this.item,
    required this.totalHits,
    required this.accent,
    required this.hitCountText,
    required this.defaultBadge,
    required this.fallbackRuleBadge,
    required this.trackColor,
  });

  final TrafficStatsItem item;
  final int totalHits;
  final Color accent;
  final String hitCountText;
  final String defaultBadge;
  final String fallbackRuleBadge;
  final Color trackColor;

  ({String body, String badge}) _splitRuleName(String raw) {
    final sep = raw.indexOf(',');
    if (sep > 0 && sep + 1 < raw.length) {
      return (
        body: raw.substring(sep + 1).trim(),
        badge: raw.substring(0, sep).trim(),
      );
    }
    final upper = raw.trim().toUpperCase();
    return (
      body: raw,
      badge: (upper == 'MATCH' || upper == 'FINAL')
          ? defaultBadge
          : fallbackRuleBadge,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final pct = totalHits > 0 ? (item.hits * 100 / totalHits).round() : 0;
    final rule = _splitRuleName(item.name);
    final captionMuted = AppTextStyle.caption1
        .of(context)
        .toTabular
        .copyWith(color: cs.onSurfaceVariant);
    final captionStrong = AppTextStyle.caption1
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: cs.onSurface);
    return SizedBox(
      width: 244,
      child: Card(
        radius: AppCorner.xl,
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                RingChart(
                  size: 44,
                  strokeWidth: 4.5,
                  trackColor: trackColor,
                  total: totalHits > 0 ? totalHits.toDouble() : null,
                  segments: [
                    RingSegment(value: item.hits.toDouble(), color: accent),
                  ],
                  centerChild: Text(
                    '$pct%',
                    style: AppTextStyle.caption2
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: cs.onSurface),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    rule.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurface, height: 1.25),
                  ),
                ),
              ],
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  thickness: Divider.separatorThicknessOf(context),
                ),
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: item.name,
                        triggerMode: TooltipTriggerMode.longPress,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: accent.withValues(alpha: 0.12),
                            shape: AppShape.xs,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            child: Text(
                              rule.badge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context, emphasized: true)
                                  .copyWith(color: accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$hitCountText \u00b7 ',
                              style: captionMuted,
                            ),
                            TextSpan(
                              text: trafficStatsFormatBytes(item.total),
                              style: captionStrong,
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _rankingPreviewLimit = 8;

Widget _rankingLeadingForItem(
  BuildContext context,
  TrafficStatsRankTab tab,
  TrafficStatsSettings settings,
  TrafficStatsItem item,
) {
  final cs = context.colorScheme;
  switch (tab) {
    case TrafficStatsRankTab.domain:
      return SiteIcon(
        domain: item.name,
        enabled: settings.siteIcon,
        size: 28,
      );
    case TrafficStatsRankTab.process:
      if (system.isAndroid && item.name.contains('.')) {
        return ClipRRect(
          borderRadius: AppRadius.all(AppCorner.sm),
          child: PackageIcon(packageName: item.name, size: 28),
        );
      }
      return _GlyphBadge(glyph: AppGlyphs.appsList, color: cs.primary);
    case TrafficStatsRankTab.node:
      return _GlyphBadge(glyph: AppGlyphs.connections, color: cs.primary);
    case TrafficStatsRankTab.profile:
      return _GlyphBadge(glyph: AppGlyphs.profiles, color: cs.primary);
  }
}

String _rankingTabTitle(BuildContext context, TrafficStatsRankTab tab) {
  final l = context.appLocalizations;
  return switch (tab) {
    TrafficStatsRankTab.domain => l.domain,
    TrafficStatsRankTab.process => l.process,
    TrafficStatsRankTab.node => l.trafficStatsNode,
    TrafficStatsRankTab.profile => l.profile,
  };
}

String _rankingAllLabel(BuildContext context, TrafficStatsRankTab tab) {
  final l = context.appLocalizations;
  return switch (tab) {
    TrafficStatsRankTab.domain => l.usageAllDomains,
    TrafficStatsRankTab.process => l.usageAllApps,
    TrafficStatsRankTab.node => l.usageAllNodes,
    TrafficStatsRankTab.profile => l.profiles,
  };
}

class _TrafficStatsRankRow extends StatelessWidget {
  const _TrafficStatsRankRow({
    super.key,
    required this.tab,
    required this.settings,
    required this.item,
    required this.sumTotal,
  });

  final TrafficStatsRankTab tab;
  final TrafficStatsSettings settings;
  final TrafficStatsItem item;
  final int sumTotal;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return DecorationListItem(
      leading: _rankingLeadingForItem(context, tab, settings, item),
      title: Row(
        children: [
          Expanded(
            child:
                tab == TrafficStatsRankTab.node ||
                    tab == TrafficStatsRankTab.profile
                ? EmojiText(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          const SizedBox(width: 12),
          Text(
            trafficStatsFormatBytes(item.total),
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .toTabular,
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: AppRadius.full,
            child: SizedBox(
              height: 4,
              width: double.infinity,
              child: ColoredBox(
                color: DashboardColors.of(context).tone2,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    heightFactor: 1,
                    widthFactor: sumTotal > 0 && item.total > 0
                        ? (item.total / sumTotal).clamp(0.02, 1.0).toDouble()
                        : 0,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: cs.primary,
                        shape: AppShape.full,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  '\u2193 ${trafficStatsFormatBytes(item.down)}   \u2191 ${trafficStatsFormatBytes(item.up)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .toTabular
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                sumTotal > 0
                    ? '${(item.total * 100 / sumTotal).toStringAsFixed(1)}%'
                    : '0.0%',
                style: AppTextStyle.caption2
                    .of(context)
                    .toTabular
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TrafficStatsRankingSection extends StatelessWidget {
  const TrafficStatsRankingSection({
    super.key,
    required this.result,
    required this.settings,
    required this.tab,
    required this.scope,
    required this.onTabChanged,
  });

  final TrafficStatsResult result;
  final TrafficStatsSettings settings;
  final TrafficStatsRankTab tab;
  final String scope;
  final ValueChanged<TrafficStatsRankTab> onTabChanged;

  List<TrafficStatsItem> _itemsForTab() {
    switch (tab) {
      case TrafficStatsRankTab.domain:
        return result.hosts;
      case TrafficStatsRankTab.process:
        return result.processes;
      case TrafficStatsRankTab.node:
        return result.nodes;
      case TrafficStatsRankTab.profile:
        return result.profiles;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final items = _itemsForTab();
    final visible = items.length > _rankingPreviewLimit
        ? items.sublist(0, _rankingPreviewLimit)
        : items;
    final sumTotal = result.total > 0
        ? result.total
        : items.fold<int>(0, (prev, item) => prev + item.total);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListHeader(title: l.trafficStatsRanking),
        if (!settings.detail) ...[
          Card(
            radius: AppCorner.lg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                GlyphIcon(AppGlyphs.info, size: 16, color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l.trafficStatsDetailOffTip,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        SegmentedControl<TrafficStatsRankTab>(
          segments: [
            (TrafficStatsRankTab.domain, l.domain),
            (TrafficStatsRankTab.process, l.process),
            (TrafficStatsRankTab.node, l.trafficStatsNode),
            (TrafficStatsRankTab.profile, l.profile),
          ],
          value: tab,
          onChanged: onTabChanged,
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Card(
            radius: AppCorner.xl,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            child: Center(
              child: Text(
                l.noData,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          )
        else
          generateGroup([
            for (final item in visible)
              _TrafficStatsRankRow(
                tab: tab,
                settings: settings,
                item: item,
                sumTotal: sumTotal,
              ),
            if (items.length > _rankingPreviewLimit)
              DecorationListItem(
                title: Text(_rankingAllLabel(context, tab)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Text(
                      '${items.length}',
                      style: context.listValueStyle.toTabular,
                    ),
                    GlyphIcon(
                      AppGlyphs.chevronForward,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
                onPressed: () => pushNestedPage<void>(
                  context,
                  TrafficStatsRankingAllView(
                    tab: tab,
                    items: items,
                    sumTotal: sumTotal,
                    settings: settings,
                    scope: scope,
                  ),
                ),
              ),
          ]),
      ],
    );
  }
}

class TrafficStatsRankingAllView extends StatefulWidget {
  const TrafficStatsRankingAllView({
    super.key,
    required this.tab,
    required this.items,
    required this.sumTotal,
    required this.settings,
    required this.scope,
  });

  final TrafficStatsRankTab tab;
  final List<TrafficStatsItem> items;
  final int sumTotal;
  final TrafficStatsSettings settings;
  final String scope;

  @override
  State<TrafficStatsRankingAllView> createState() =>
      _TrafficStatsRankingAllViewState();
}

class _TrafficStatsRankingAllViewState
    extends State<TrafficStatsRankingAllView> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.items
        : [
            for (final item in widget.items)
              if (item.name.toLowerCase().contains(query)) item,
          ];
    return Scaffold(
      title: _rankingTabTitle(context, widget.tab),
      searchState: AppBarSearchState(
        onSearch: (value) => setState(() => _query = value),
      ),
      body: NullStatusSwitcher(
        isLoading: false,
        isEmpty: filtered.isEmpty,
        isSearching: query.isNotEmpty,
        nullStatus: NullStatus(
          label: l.noData,
          illustration: NullStatusIllustration.data,
        ),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: context.listInsets.page(
                top: context.contentTopPadding,
                bottom: 20 + context.bottomInset,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: ListHeader(
                      atTop: true,
                      title: widget.scope,
                      trailing: Text(
                        trafficStatsFormatBytes(widget.sumTotal),
                        style: context.listCaptionStyle.toTabular,
                      ),
                    ),
                  ),
                  generateSliverSection<TrafficStatsItem>(
                    atTop: true,
                    items: filtered,
                    itemBuilder: (item) => _TrafficStatsRankRow(
                      key: ValueKey(item.name),
                      tab: widget.tab,
                      settings: widget.settings,
                      item: item,
                      sumTotal: widget.sumTotal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
