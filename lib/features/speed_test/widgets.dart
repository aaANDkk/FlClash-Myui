import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/traffic_chart.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

import 'gauge.dart';

Color speedUploadColor(BuildContext context) =>
    DashboardColors.of(context).complement;

class SpeedTestPhaseBar extends StatelessWidget {
  const SpeedTestPhaseBar({super.key, this.phase});

  final SpeedTestPhase? phase;

  int get _currentStep => switch (phase) {
    SpeedTestPhase.latency => 0,
    SpeedTestPhase.download => 1,
    SpeedTestPhase.upload => 2,
    SpeedTestPhase.done => 3,
    SpeedTestPhase.connecting || null => -1,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final downColor = cs.primary;
    final upColor = speedUploadColor(context);
    final current = _currentStep;
    final steps = [
      (l.delay, downColor),
      (l.download, downColor),
      (l.upload, upColor),
    ];
    final track = DashboardColors.of(context).tone2;
    final idleDot = track;
    final idleLine = track;
    final idleText = cs.onSurfaceVariant.withValues(alpha: 0.72);

    return LayoutBuilder(
      builder: (context, constraints) {
        final lineWidth = ((constraints.maxWidth - 210) / 2).clamp(20.0, 56.0);
        final height = 22 * MediaQuery.textScalerOf(context).scale(1);
        return SizedBox(
          height: height,
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: lineWidth,
                        height: 2,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(1),
                          color: current > i - 1 && i - 1 == 0
                              ? downColor.withValues(alpha: 0.65)
                              : current <= i - 1
                              ? idleLine
                              : null,
                          gradient: current > i - 1 && i - 1 == 1
                              ? LinearGradient(
                                  colors: [
                                    downColor.withValues(alpha: 0.65),
                                    upColor.withValues(alpha: 0.65),
                                  ],
                                )
                              : null,
                        ),
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: current >= i ? steps[i].$2 : idleDot,
                          boxShadow: current == i
                              ? [
                                  BoxShadow(
                                    color: steps[i].$2.withValues(alpha: 0.24),
                                    spreadRadius: 3,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        steps[i].$1,
                        maxLines: 1,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: current == i)
                            .copyWith(
                              color: current == i
                                  ? cs.onSurface
                                  : current > i
                                  ? cs.onSurface.withValues(alpha: 0.78)
                                  : idleText,
                            ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

String speedTestBytes(int bytes) => bytes >= 1000000000
    ? '${(bytes / 1000000000).toStringAsFixed(2)} GB'
    : '${(bytes / 1000000).toStringAsFixed(1)} MB';

String speedProtocolLabel(String value) => switch (value) {
  'h3' => 'HTTP/3',
  'h2' => 'HTTP/2',
  _ => 'HTTP/1.1',
};

String _loadedLatencyValue(SpeedTestState? state) {
  if (state == null || state.downloadLatency <= 0 && state.uploadLatency <= 0) {
    return '—';
  }
  return [
    if (state.downloadLatency > 0) '↓${state.downloadLatency.round()}',
    if (state.uploadLatency > 0) '↑${state.uploadLatency.round()}',
  ].join(' ');
}

String _loadedLatency(SpeedTestState? state) =>
    '${_loadedLatencyValue(state)} ms';

class SpeedTestMetrics extends StatelessWidget {
  const SpeedTestMetrics({super.key, this.state, this.speedsOnly = false});
  final bool speedsOnly;
  final SpeedTestState? state;

  Widget _speed(BuildContext context, bool up) {
    final l = context.appLocalizations;
    final s = state;
    final value = s == null
        ? null
        : up
        ? s.phase == SpeedTestPhase.upload
              ? s.speed
              : s.upload
        : s.phase == SpeedTestPhase.download
        ? s.speed
        : s.download;
    final color = up ? speedUploadColor(context) : context.colorScheme.primary;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: DashboardColors.of(context).tone,
        shape: AppShape.lg,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 6,
              children: [
                GlyphIcon(
                  up ? AppGlyphs.arrowUp : AppGlyphs.arrowDown,
                  color: color,
                  size: 16,
                ),
                Flexible(
                  child: Text(
                    up ? l.upload : l.download,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 32 * MediaQuery.textScalerOf(context).scale(1),
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: value == null || value < 0
                            ? '—'
                            : speedTestValue(value),
                        style: AppTextStyle.title2
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: color),
                      ),
                      TextSpan(
                        text: ' ${speedTestUnit(value ?? 0)}',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(
                              color: context.colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(
    BuildContext context,
    String label,
    double? value,
    String unit, {
    String? text,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: context.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 4),
      Text(
        text ?? '${value == null || value <= 0 ? '—' : value.round()} $unit',
        style: AppTextStyle.headline.of(context).toTabular,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final s = state;
    if (speedsOnly) {
      return Row(
        children: [
          Expanded(child: _speed(context, false)),
          const SizedBox(width: 10),
          Expanded(child: _speed(context, true)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _speed(context, false)),
            const SizedBox(width: 10),
            Expanded(child: _speed(context, true)),
          ],
        ),
        const SizedBox(height: 20),
        Divider(thickness: Divider.separatorThicknessOf(context)),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _stat(context, l.delay, s?.latency, 'ms')),
            const SizedBox(width: 16),
            Expanded(child: _stat(context, l.speedTestJitter, s?.jitter, 'ms')),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _stat(
                context,
                l.speedTestLoadedLatency,
                s == null
                    ? null
                    : s.uploadLatency > 0
                    ? s.uploadLatency
                    : s.downloadLatency,
                'ms',
                text: _loadedLatency(s),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _stat(
                context,
                l.speedTestResponsiveness,
                s?.rpm.toDouble(),
                'RPM',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SpeedTestConnectionCard extends StatelessWidget {
  const SpeedTestConnectionCard({
    super.key,
    required this.outbound,
    required this.server,
    this.onSelect,
    this.selectable = false,
  });
  final String outbound;
  final String server;
  final VoidCallback? onSelect;
  final bool selectable;

  Widget _card(
    BuildContext context, {
    Key? itemKey,
    required Glyph glyph,
    required String label,
    required String value,
    Widget? trailing,
    VoidCallback? onPressed,
  }) {
    return ItemPositionProvider(
      position: ItemPosition.startAndEnd,
      child: DecorationListItem(
        key: itemKey,
        leading: GlyphIcon(glyph),
        onPressed: onPressed,
        trailing: trailing,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            HoverTooltip(
              message: value,
              child: EmojiText(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.headline
                    .of(context, emphasized: true)
                    .copyWith(color: context.colorScheme.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectorCard(
    BuildContext context, {
    Key? itemKey,
    required String label,
    required String value,
    required bool selectable,
    required VoidCallback? onPressed,
  }) {
    return ItemPositionProvider(
      position: ItemPosition.startAndEnd,
      child: DecorationListItem(
        key: itemKey,
        onPressed: onPressed,
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (selectable)
              GlyphIcon(
                AppGlyphs.chevronForward,
                size: 16,
                color: onPressed != null
                    ? context.colorScheme.primary
                    : context.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final outboundCard = _selectorCard(
      context,
      itemKey: const ValueKey('speed-test-outbound-picker'),
      label: l.speedTestExitNode,
      value: outbound,
      selectable: selectable,
      onPressed: onSelect,
    );
    final serverCard = _card(
      context,
      glyph: AppGlyphs.dns,
      label: l.speedTestServer,
      value: server,
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 640
          ? Row(
              children: [
                Expanded(child: outboundCard),
                const SizedBox(width: 12),
                Expanded(child: serverCard),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                outboundCard,
                const SizedBox(height: 12),
                serverCard,
              ],
            ),
    );
  }
}

class SpeedTestStatGrid extends StatelessWidget {
  const SpeedTestStatGrid({super.key, this.state, this.testing = false});
  final SpeedTestState? state;
  final bool testing;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final s = state;
    final latencyActive = testing && s?.phase == SpeedTestPhase.latency;
    final loadActive =
        testing &&
        (s?.phase == SpeedTestPhase.download ||
            s?.phase == SpeedTestPhase.upload);
    String number(double? value) =>
        value == null || value <= 0 ? '\u2014' : value.round().toString();
    final items = [
      (l.delay, number(s?.latency), 'ms', latencyActive),
      (l.speedTestJitter, number(s?.jitter), 'ms', latencyActive),
      (l.speedTestLoadedLatency, _loadedLatencyValue(s), 'ms', loadActive),
      (l.speedTestResponsiveness, number(s?.rpm.toDouble()), 'RPM', loadActive),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? 4 : 2;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (label, value, unit, active) in items)
              SizedBox(
                width: width,
                child: Card(
                  radius: AppCorner.lg,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              color: context.colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height:
                            28 * MediaQuery.textScalerOf(context).scale(1),
                        width: double.infinity,
                        child: FadeBox(
                          alignment: AlignmentDirectional.centerStart,
                          child: active
                              ? const ActivityIndicator(
                                  key: ValueKey('loading'),
                                  size: 18,
                                )
                              : FittedBox(
                                  key: const ValueKey('value'),
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: value,
                                          style: AppTextStyle.title2
                                              .of(context, emphasized: true)
                                              .toTabular
                                              .copyWith(
                                                color: context
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                        ),
                                        TextSpan(
                                          text: ' $unit',
                                          style: AppTextStyle.caption1
                                              .of(context)
                                              .copyWith(
                                                color: context
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class SpeedTestWaveform extends StatelessWidget {
  const SpeedTestWaveform({super.key, required this.samples});
  final List<Traffic> samples;

  double _peakBps({required bool upload}) {
    var peak = 0.0;
    for (final sample in samples) {
      final value = (upload ? sample.up : sample.down).toDouble();
      if (value > peak) peak = value;
    }
    return peak * 8;
  }

  String _peakLabel(BuildContext context, double bps) {
    final prefix = context.appLocalizations.speedTestPeak;
    if (bps <= 0) return '$prefix —';
    return '$prefix ${speedTestValue(bps)} ${speedTestUnit(bps)}';
  }

  Widget _chart(BuildContext context, {bool? upload}) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final down = cs.primary;
    final up = speedUploadColor(context);
    final downPeak = _peakBps(upload: false);
    final upPeak = _peakBps(upload: true);
    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              spacing: 8,
              children: [
                if (upload != null)
                  GlyphIcon(
                    upload ? AppGlyphs.arrowUp : AppGlyphs.arrowDown,
                    color: upload ? up : down,
                    size: 20,
                  ),
                Expanded(
                  child: Text(
                    upload == null
                        ? l.speedTestRealtime
                        : upload
                        ? l.upload
                        : l.download,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.headline.of(context, emphasized: true),
                  ),
                ),
                if (upload != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.55,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        _peakLabel(context, upload ? upPeak : downPeak),
                        maxLines: 1,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          RepaintBoundary(
            child: SizedBox(
              height: 144,
              child: TrafficBarsChart(
                samples: samples,
                capacity: 60,
                downColor: down,
                upColor: up,
                baselineColor: Divider.colorOf(context),
                upload: upload,
              ),
            ),
          ),
          if (upload == null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final isUp in [false, true])
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        GlyphIcon(
                          isUp ? AppGlyphs.arrowUp : AppGlyphs.arrowDown,
                          color: isUp ? up : down,
                          size: 14,
                        ),
                        Text(
                          isUp ? l.upload : l.download,
                          maxLines: 1,
                          style: AppTextStyle.footnote.of(context),
                        ),
                        Text(
                          _peakLabel(context, isUp ? upPeak : downPeak),
                          maxLines: 1,
                          style: AppTextStyle.footnote
                              .of(context, emphasized: true)
                              .toTabular
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth >= 640
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _chart(context, upload: false)),
              const SizedBox(width: 12),
              Expanded(child: _chart(context, upload: true)),
            ],
          )
        : _chart(context),
  );
}
