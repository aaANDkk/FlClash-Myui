import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/traffic_stats/client.dart';
import 'package:fl_clash/features/traffic_stats/store.dart';
import 'package:fl_clash/features/traffic_stats/view.dart';
import 'package:fl_clash/features/traffic_stats/widgets.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/usage/usage_summary.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'card.dart';
import 'traffic_beat.dart';

class UsageTodayCard extends ConsumerWidget {
  const UsageTodayCard({super.key});

  static const _bodyHeight = 70.0;

  void _openTrafficStats(BuildContext context) {
    showNestedSheet<void>(context, builder: (_) => const TrafficStatsView());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final recording = ref.watch(
      trafficStatsStoreProvider.select((state) => state.value?.enable ?? false),
    );
    final density = DashboardDensityScope.of(context);
    if (density.isDesktop) {
      return DashboardCard(
        semanticLabel: l.trafficUsage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardCardHeader(
              glyph: AppGlyphs.dataUsage,
              title: l.trafficUsage,
              trailing: [
                Transform.translate(
                  offset: const Offset(8, 0),
                  child: DashboardIconButton(
                    glyph: AppGlyphs.chevronForward,
                    tooltip: l.details(l.trafficUsage),
                    onPressed: () => _openTrafficStats(context),
                  ),
                ),
              ],
            ),
            SizedBox(height: density.isCompact ? 6 : 8),
            Expanded(child: recording ? const _Recent() : const _CellOff()),
          ],
        ),
      );
    }
    return DashboardCard(
      semanticLabel: l.trafficUsage,
      onTap: () => _openTrafficStats(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.dataUsage,
            title: l.trafficUsage,
            chevron: true,
          ),
          SizedBox(
            height: _bodyHeight * DashboardDensityScope.scaleOf(context),
            child: recording ? const _Recent() : const _Off(),
          ),
        ],
      ),
    );
  }
}

class _Off extends ConsumerWidget {
  const _Off();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    return Row(
      spacing: 16,
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.disabled,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.title2
                    .of(context, emphasized: true)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
              Text(
                l.usageNotRecording,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DashboardText.label(context),
              ),
            ],
          ),
        ),
        // The button fills one level above the surface it stands on.
        SurfaceScope(
          level: SurfaceLevel.card,
          child: TonalButton(
            label: l.turnOn,
            onPressed: () {
              unawaited(
                ref
                    .read(trafficStatsStoreProvider.notifier)
                    .updateSettings((s) => s.copyWith(enable: true)),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The grid's cell is too narrow for the notice beside its button.
class _CellOff extends ConsumerWidget {
  const _CellOff();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.disabled,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.title2
              .of(context, emphasized: true)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
        Text(
          l.usageNotRecording,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.label(context),
        ),
        const Spacer(),
        SurfaceScope(
          level: SurfaceLevel.card,
          child: TonalButton(
            label: l.turnOn,
            onPressed: () {
              unawaited(
                ref
                    .read(trafficStatsStoreProvider.notifier)
                    .updateSettings((s) => s.copyWith(enable: true)),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Recent extends ConsumerStatefulWidget {
  const _Recent();

  @override
  ConsumerState<_Recent> createState() => _RecentState();
}

class _RecentState extends ConsumerState<_Recent>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<_Recent>,
        TrafficBeatMixin<_Recent> {
  static const _dayCount = 7;

  UsageRecent? _recent;
  var _failed = false;

  @override
  Duration get pollInterval => const Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    // No design library is imported to load these.
    unawaited(initializeDateFormatting());
  }

  UsageRecent _emptyRecent() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return (
      today: today,
      days: List<UsageSum>.filled(_dayCount, const UsageSum()),
    );
  }

  @override
  Future<void> poll(PollGuard isCurrent) async {
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      if (_recent == null && isCurrent()) {
        setState(() {
          _recent = _emptyRecent();
          _failed = false;
        });
      }
      return;
    }
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final start = today.subtract(const Duration(days: _dayCount - 1));
      final result = await ref
          .read(trafficStatsClientProvider)
          .getStats(
            start: trafficStatsDayKey(start),
            end: trafficStatsDayKey(today),
            top: 1,
          );
      if (!isCurrent()) {
        return;
      }
      final byDay = <String, UsageSum>{
        for (final point in result.series)
          point.label: UsageSum(
            proxyDown: point.proxy.clamp(0, point.total),
            directDown: math.max(0, point.total - point.proxy),
          ),
      };
      final days = [
        for (var i = 0; i < _dayCount; i++)
          byDay[trafficStatsDayKey(start.add(Duration(days: i)))] ??
              const UsageSum(),
      ];
      final next = (today: today, days: days);
      showOnBeat(() {
        if (!mounted) return;
        setState(() {
          _recent = next;
          _failed = false;
        });
      });
    } catch (_) {
      if (!isCurrent()) return;
      if (_recent == null) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    ref.listen(coreStatusProvider, (prev, next) {
      if (next == CoreStatus.connected && prev != CoreStatus.connected) {
        restartPolling();
      }
    });
    if (_failed && _recent == null) {
      return Text(l.error, style: DashboardText.label(context));
    }
    final recent = _recent;
    if (recent == null) {
      return const SizedBox.shrink();
    }
    final today = recent.days.last;
    final density = DashboardDensityScope.of(context);
    if (density.isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: density.isCompact ? 12 : 16,
        children: [
          _CellSummary(sum: today),
          Expanded(child: _CellBars(days: recent.days)),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 16,
      children: [
        Expanded(child: _Today(sum: today)),
        _Bars(recent: recent),
      ],
    );
  }
}

class _Today extends StatelessWidget {
  const _Today({required this.sum});

  final UsageSum sum;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final label = DashboardText.label(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.usageToday, maxLines: 1, style: label),
        _Total(sum: sum, style: AppTextStyle.title1),
        Row(
          spacing: 5,
          children: [
            if (sum.total > 0) const _ProxyDot(),
            Flexible(
              child: Text(
                sum.total > 0
                    ? '${l.usageProxy} ${dashboardTraffic(sum.proxy)}'
                    : l.usageNoTraffic,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: label,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CellSummary extends StatelessWidget {
  const _CellSummary({required this.sum});

  final UsageSum sum;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final compact = DashboardDensityScope.of(context).isCompact;
    final labelStyle = DashboardText.label(context);
    final total = sum.total.traffic;
    final totalText = Text.rich(
      TextSpan(
        text: total.value,
        style: DashboardText.figure(context, AppTextStyle.title2),
        children: [
          TextSpan(
            text: ' ${total.unit}',
            style: DashboardText.unit(context, AppTextStyle.footnote),
          ),
        ],
      ),
      maxLines: 1,
    );
    final proxyNote = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        if (sum.total > 0) const _ProxyDot(),
        Text(
          sum.total > 0
              ? '${l.usageProxy} ${sum.proxyPercent}%'
              : l.usageNoTraffic,
          maxLines: 1,
          style: labelStyle,
        ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 8,
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: compact ? 6 : 8,
              children: [totalText, proxyNote],
            ),
          ),
        ),
        Text(
          l.usageToday,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: labelStyle,
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.sum, required this.style});

  final UsageSum sum;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context) {
    final total = sum.total.traffic;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          text: total.value,
          style: DashboardText.figure(context, style),
          children: [
            TextSpan(
              text: ' ${total.unit}',
              style: DashboardText.unit(context, AppTextStyle.footnote),
            ),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

class _ProxyDot extends StatelessWidget {
  const _ProxyDot();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.colorScheme.primary,
        shape: AppShape.circle,
      ),
      child: const SizedBox.square(dimension: 8),
    );
  }
}

/// The week along the foot of a grid cell, each day as wide as the cell
/// leaves it and without a label the cell has no row for.
class _CellBars extends StatelessWidget {
  const _CellBars({required this.days});

  static const _spacing = 8.0;

  final List<UsageSum> days;

  @override
  Widget build(BuildContext context) {
    final peak = days.fold(0, (value, day) => math.max(value, day.total));
    final proxy = context.colorScheme.primary;
    final direct = DashboardColors.of(context).series2;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: _spacing,
        children: [
          for (final day in days)
            Expanded(
              child: UsageBar(
                sum: day,
                peak: peak,
                height: constraints.maxHeight,
                maxWidth: double.infinity,
                proxy: proxy,
                direct: direct,
                emptyHeight: 3,
              ),
            ),
        ],
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.recent});

  static const _width = 14.0;
  static const _spacing = 8.0;
  static const _height = 52.0;

  final UsageRecent recent;

  @override
  Widget build(BuildContext context) {
    final (:today, :days) = recent;
    final peak = days.fold(0, (value, day) => math.max(value, day.total));
    final locale = Localizations.localeOf(context).toString();
    final weekday = DateFormat('ccccc', locale);
    final scale = DashboardDensityScope.scaleOf(context);
    final colorScheme = context.colorScheme;
    final direct = DashboardColors.of(context).series2;
    final style = AppTextStyle.caption2
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: _spacing,
      children: [
        for (final (index, day) in days.indexed)
          SizedBox(
            width: _width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                UsageBar(
                  sum: day,
                  peak: peak,
                  height: _height,
                  maxWidth: _width,
                  proxy: colorScheme.primary,
                  direct: direct,
                  emptyHeight: 3,
                ),
                SizedBox(
                  height: 13 * scale,
                  child: OverflowBox(
                    minWidth: 0,
                    maxWidth: _width + _spacing,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: index == days.length - 1
                          ? Text(
                              context.appLocalizations.usageTodayNarrow,
                              style: AppTextStyle.caption2.of(
                                context,
                                emphasized: true,
                              ),
                            )
                          : Text(
                              weekday.format(
                                DateTime(
                                  today.year,
                                  today.month,
                                  today.day - (days.length - 1 - index),
                                ),
                              ),
                              style: style,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
