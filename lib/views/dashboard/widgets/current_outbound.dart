import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/service_probe.dart';
import 'package:fl_clash/features/ip_quality/risk_model.dart';
import 'package:fl_clash/features/ip_quality/risk_provider.dart';
import 'package:fl_clash/features/ip_quality/risk_view.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'current_outbound_exit.dart';
import 'status_metrics.dart';

const _builtinOutbounds = {'DIRECT', 'REJECT', 'REJECT-DROP', 'PASS'};

bool isBuiltinOutbound(String name) => _builtinOutbounds.contains(name);

/// The address the proxied traffic leaves by.
class ExitStatusContent extends ConsumerStatefulWidget {
  const ExitStatusContent({
    super.key,
    required this.header,
    required this.running,
    required this.suspended,
  });

  final Widget header;
  final bool running;
  final bool suspended;

  @override
  ConsumerState<ExitStatusContent> createState() => _ExitStatusContentState();
}

class _ExitStatusContentState extends ConsumerState<ExitStatusContent> {
  late final OutboundIpProbe _probe;

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
  }

  @override
  void dispose() {
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  void _refresh(String? ip) {
    _probe.refresh(const [routedOutbound]);
    if (ip != null && ref.read(ipRiskProvider(ip)).hasError) {
      ref.invalidate(ipRiskProvider(ip));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(
      outboundIpProbeProvider.select((state) => state.entryOf(routedOutbound)),
    );
    final ipInfo = entry.value;
    final phase = entry.phase;
    final failed = phase == ProbePhase.failed && ipInfo == null;
    final awaitingExit = ipInfo == null && !failed;
    final riskState = ipInfo == null
        ? null
        : ref.watch(ipRiskProvider(ipInfo.ip));
    final risk = riskState?.value;
    final riskLoading = riskState != null && risk == null && riskState.isLoading;
    final countryCode = (risk?.countryCode.trim().isNotEmpty ?? false)
        ? risk!.countryCode.trim()
        : (ipInfo?.countryCode.trim() ?? '');
    return _ExitColumn(
      header: widget.header,
      running: widget.running,
      suspended: widget.suspended,
      info: ipInfo,
      flag: countryCode.isNotEmpty
          ? CountryFlag(countryCode)
          : awaitingExit
          ? const AwaitedFlag()
          : const UnknownFlag(),
      failed: failed,
      loading: awaitingExit || riskLoading,
      checking: phase == ProbePhase.probing || riskLoading,
      risk: risk,
      onRefresh: () => _refresh(ipInfo?.ip),
    );
  }
}

// An address reserved for documentation, so it is nobody's.
const _previewExit = IpInfo(ip: '203.0.113.1', countryCode: '');

/// [ExitStatusContent] with an example address, for a preview that must look
/// nothing up.
class ExitStatusPreview extends StatelessWidget {
  const ExitStatusPreview({
    super.key,
    required this.header,
    required this.running,
    required this.suspended,
  });

  final Widget header;
  final bool running;
  final bool suspended;

  @override
  Widget build(BuildContext context) {
    return _ExitColumn(
      header: header,
      running: running,
      suspended: suspended,
      info: _previewExit,
      flag: const UnknownFlag(),
      failed: false,
      loading: false,
      checking: false,
      risk: null,
      onRefresh: () {},
    );
  }
}

class _ExitColumn extends StatelessWidget {
  const _ExitColumn({
    required this.header,
    required this.running,
    required this.suspended,
    required this.info,
    required this.flag,
    required this.failed,
    required this.loading,
    required this.checking,
    required this.risk,
    required this.onRefresh,
  });

  final Widget header;
  final bool running;
  final bool suspended;
  final IpInfo? info;
  final ExitFlag flag;
  final bool failed;
  final bool loading;
  final bool checking;
  final IpRisk? risk;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final metrics = statusMetricsOf(density);
    final active = running && !suspended;
    return Padding(
      padding: metrics.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          if (density.isDesktop)
            const Spacer()
          else
            SizedBox(height: metrics.heroTop),
          OutboundExitRow(
            info: info,
            flag: flag,
            failed: failed,
            loading: loading,
            checking: checking,
            onRefresh: onRefresh,
            quality: risk,
            active: active,
            badgeSize: metrics.badgeSize,
            ipStyle: metrics.ip,
            large: !density.isDesktop,
          ),
          if (density.isDesktop) const Spacer() else const SizedBox(height: 16),
          _Cells(
            risk: risk,
            loading: loading,
            active: active,
            gap: metrics.cellGap,
          ),
        ],
      ),
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells({
    required this.risk,
    required this.loading,
    required this.active,
    required this.gap,
  });

  final IpRisk? risk;
  final bool loading;
  final bool active;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final Widget scoreValue = risk != null
        ? _PurityScoreValue(
            score: risk!.purityScore,
            level: risk!.purityLevel,
          )
        : loading
        ? SkeletonText(width: 56, style: _cellStyle(context))
        : const _Placeholder();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RunTimeCell(active: active),
        SizedBox(width: gap),
        Expanded(
          child: _Cell(label: appLocalizations.ipScore, value: scoreValue),
        ),
      ],
    );
  }
}

class _PurityScoreValue extends StatelessWidget {
  const _PurityScoreValue({required this.score, required this.level});

  final int score;
  final IpPurityLevel level;

  @override
  Widget build(BuildContext context) {
    final scoreColor = purityScoreColor(score);
    final scoreStyle = _cellStyle(context);
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final denominatorStyle = scoreStyle.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      height: 1.0,
      letterSpacing: 0,
      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
    );
    final pillTextStyle = AppTextStyle.caption1
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: scoreColor);
    final pillHeight = MediaQuery.textScalerOf(context).scale(22.0);

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$score',
                  style: scoreStyle.copyWith(color: scoreColor),
                ),
                TextSpan(text: ' / 100', style: denominatorStyle),
              ],
            ),
            maxLines: 1,
            style: scoreStyle,
          ),
          const SizedBox(width: 8),
          Container(
            height: pillHeight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: ShapeDecoration(
              shape: AppShape.full.copyWith(
                side: BorderSide(
                  color: scoreColor.withValues(alpha: isDark ? 0.42 : 0.36),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  level.label(context),
                  maxLines: 1,
                  style: pillTextStyle,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final cellHeight = MediaQuery.textScalerOf(context).scale(22.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.label(context),
        ),
        const SizedBox(height: 3),
        SizedBox(
          height: cellHeight,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: value,
          ),
        ),
      ],
    );
  }
}

TextStyle _cellStyle(BuildContext context) {
  final isDesktop = DashboardDensityScope.of(context).isDesktop;
  final size = isDesktop ? 16.5 : 15.5;
  return AppTextStyle.callout
      .of(context, emphasized: true)
      .toTabular
      .copyWith(
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 22 / size,
        letterSpacing: -0.01 * size,
      );
}

class _CellText extends StatelessWidget {
  const _CellText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _cellStyle(context),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    return Text('—', maxLines: 1, style: _cellStyle(context));
  }
}

double _measureTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  return painter.width;
}

double _runTimeSlotWidth(BuildContext context, int hourDigits) {
  final style = _cellStyle(context);
  final labelStyle = DashboardText.label(context);
  final count = math.max(2, hourDigits);
  final template8 = '${'8' * count}:88:88';
  final template0 = '${'0' * count}:00:00';
  final template4 = '${'4' * count}:44:44';
  final template9 = '${'9' * count}:99:99';
  final w8 = _measureTextWidth(context, template8, style);
  final w0 = _measureTextWidth(context, template0, style);
  final w4 = _measureTextWidth(context, template4, style);
  final w9 = _measureTextWidth(context, template9, style);
  final valueWidth = math.max(math.max(w8, w0), math.max(w4, w9));
  final labelWidth = _measureTextWidth(
    context,
    context.appLocalizations.runTime,
    labelStyle,
  );
  return math.max(valueWidth, labelWidth) + 1.0;
}

class _RunTimeCell extends ConsumerWidget {
  const _RunTimeCell({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final String timeText;
    final int hourDigits;
    if (active) {
      timeText = getTimeText(ref.watch(runTimeProvider));
      final colon = timeText.indexOf(':');
      hourDigits = colon == -1 ? 2 : math.max(2, colon);
    } else {
      timeText = '00:00:00';
      hourDigits = 2;
    }
    final slotWidth = _runTimeSlotWidth(context, hourDigits);

    return SizedBox(
      width: slotWidth,
      child: _Cell(label: appLocalizations.runTime, value: _CellText(timeText)),
    );
  }
}
