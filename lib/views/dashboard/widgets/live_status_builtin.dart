import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import 'card.dart';
import 'live_status.dart';
import 'live_status_card.dart';

const _mb = 1024 * 1024;

String _progressText(UpdateDownloading download) {
  final received = download.received.traffic.show;
  if (download.total <= 0) {
    return received;
  }
  return '$received / ${download.total.traffic.show}';
}

String _readyTip(AppLocalizations appLocalizations) => system.isDesktop
    ? '${appLocalizations.updateReadyTip}\n${appLocalizations.updateRestartTip}'
    : appLocalizations.updateReadyTip;

/// The core's own phase. Starting and stopped lead the deck; a running core
/// is only there to reach its restart, so it comes last.
final class CoreLiveStatus extends LiveStatus {
  const CoreLiveStatus(this.phase, {super.preview});

  final CoreStatus phase;

  @override
  Object get pillKind => phase;

  @override
  bool get confirms => phase == CoreStatus.connected;

  @override
  LiveStatusPill pillOf(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    return phase == CoreStatus.disconnected
        ? (
            fill: colorScheme.errorFill,
            content: colorScheme.onErrorFill,
            label: appLocalizations.coreStopped,
            glyph: const GlyphIcon(AppGlyphs.error, fill: 1),
          )
        : (
            fill: null,
            content: null,
            label: appLocalizations.connecting,
            glyph: Builder(
              builder: (context) =>
                  ActivityIndicator(color: IconTheme.of(context).color),
            ),
          );
  }

  @override
  LiveStatusCard cardOf(
    BuildContext context,
    WidgetRef ref,
    LiveStatusCardScope scope,
  ) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final core = ref.read(coreActionProvider.notifier);
    final restart = scope.effect(() => unawaited(_restartCore(core)));
    return switch (phase) {
      CoreStatus.disconnected => (
        tint: colorScheme.errorContainer,
        hero: const _CoreHero(CoreStatus.disconnected),
        title: appLocalizations.coreStopped,
        body:
            (preview == null ? ref.watch(coreStopReasonProvider) : null) ??
            appLocalizations.coreStoppedDesc,
        action: (
          label: appLocalizations.restartCore,
          onPressed: restart,
          background: colorScheme.errorFill,
          foreground: colorScheme.onErrorFill,
        ),
        ask: null,
      ),
      CoreStatus.connecting => (
        tint: colorScheme.primaryContainer,
        hero: const _CoreHero(CoreStatus.connecting),
        title: appLocalizations.coreStarting,
        body: appLocalizations.coreStartingDesc,
        action: null,
        ask: null,
      ),
      CoreStatus.connected => (
        tint: scope.neutral,
        hero: const _CoreHero(CoreStatus.connected),
        title: appLocalizations.coreRunning,
        body: appLocalizations.coreRunningDesc,
        action: (
          label: appLocalizations.forceRestartCore,
          onPressed: scope.ask,
          background: scope.neutral,
          foreground: colorScheme.onSurface,
        ),
        ask: (
          title: appLocalizations.forceRestartCoreAsk,
          body: appLocalizations.forceRestartCoreAskDesc,
          label: appLocalizations.restart,
          run: restart,
        ),
      ),
    };
  }

  static Future<void> _restartCore(CoreAction core) async {
    try {
      await core.restartCore();
    } catch (error) {
      dialogs.showBanner(error.toString(), level: BannerLevel.error);
    }
  }
}

/// A stopped core, and one starting where the user can watch it start; a
/// running one is the deck's own last card.
List<LiveStatus> watchCoreStatuses(
  WidgetRef ref, {
  required bool separateCore,
}) {
  final core = ref.watch(heldCoreStatusProvider);
  return [
    if (core == CoreStatus.disconnected ||
        separateCore && core == CoreStatus.connecting)
      CoreLiveStatus(core),
  ];
}

const coreStatusPreviews = <LiveStatus>[
  CoreLiveStatus(CoreStatus.disconnected, preview: 'stopped'),
  CoreLiveStatus(CoreStatus.connecting, preview: 'starting'),
];

/// Desktop screen wakelock toggle shown inside the live status popup deck so
/// the dashboard header stays uncluttered.
final class WakelockLiveStatus extends LiveStatus {
  const WakelockLiveStatus({required this.enabled, super.preview});

  final bool enabled;

  @override
  Object get pillKind => (WakelockLiveStatus, enabled);

  @override
  LiveStatusPill pillOf(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    return (
      fill: colorScheme.primary,
      content: colorScheme.onPrimary,
      label: appLocalizations.wakelock,
      glyph: const GlyphIcon(AppGlyphs.sun, fill: 1),
    );
  }

  @override
  LiveStatusCard cardOf(
    BuildContext context,
    WidgetRef ref,
    LiveStatusCardScope scope,
  ) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final active = preview == null ? ref.watch(wakelockProvider) : enabled;
    final toggle = scope.effect(
      () => ref.read(wakelockProvider.notifier).toggle(),
    );
    final tint = active ? colorScheme.primaryContainer : scope.neutral;
    return (
      tint: tint,
      hero: _WakelockHero(active: active, cutoutColor: tint),
      title: appLocalizations.wakelock,
      body: active
          ? appLocalizations.wakelockActiveDesc
          : appLocalizations.wakelockInactiveDesc,
      action: (
        label: active ? appLocalizations.turnOff : appLocalizations.turnOn,
        onPressed: toggle,
        background: active ? scope.neutral : colorScheme.primary,
        foreground: active ? colorScheme.onSurface : colorScheme.onPrimary,
      ),
      ask: null,
    );
  }
}

class _WakelockHero extends StatelessWidget {
  const _WakelockHero({required this.active, required this.cutoutColor});

  static const _stageWidth = 112.0;
  static const _stageHeight = 84.0;
  static const _computerWidth = 60.0;
  static const _screenWidth = 56.0;
  static const _screenHeight = 39.0;
  static const _screenCenterY = 42.0;

  final bool active;
  final Color cutoutColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final floatingSurface = SurfaceLevel.floatingOf(
      colorScheme,
    ).colorOf(colorScheme);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: active ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final screenFill = Color.lerp(
          floatingSurface,
          colorScheme.primaryContainer,
          t,
        )!;
        final screenGlow = Color.alphaBlend(
          colorScheme.primary.withValues(alpha: 0.14 * t),
          screenFill,
        );
        final lineColor = Color.lerp(
          colorScheme.onSurfaceVariant,
          colorScheme.onPrimaryContainer,
          t,
        )!;
        final badgeFill = Color.lerp(
          floatingSurface,
          colorScheme.primary,
          t,
        )!;
        final badgeIconColor = Color.lerp(
          colorScheme.onSurfaceVariant,
          colorScheme.onPrimary,
          t,
        )!;
        final chipAccent = Color.lerp(
          colorScheme.onSurfaceVariant,
          colorScheme.primary,
          t,
        )!;

        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                SizedBox(
                  width: _stageWidth,
                  height: _stageHeight,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _WakelockHaloPainter(
                            progress: t,
                            centerY: _screenCenterY,
                            activeColor: colorScheme.primary,
                            inactiveColor: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: _computerWidth,
                        height: _stageHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _WakelockComputerPainter(
                                  centerY: _screenCenterY,
                                  screenWidth: _screenWidth,
                                  screenHeight: _screenHeight,
                                  fill: screenFill,
                                  glow: t > 0.01 ? screenGlow : null,
                                  line: lineColor,
                                ),
                              ),
                            ),
                            Positioned(
                              top: _screenCenterY - _screenHeight / 2,
                              left: (_computerWidth - _screenWidth) / 2,
                              width: _screenWidth,
                              height: _screenHeight,
                              child: Center(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  transitionBuilder: (child, anim) =>
                                      FadeTransition(
                                        opacity: anim,
                                        child: ScaleTransition(
                                          scale: Tween<double>(
                                            begin: 0.82,
                                            end: 1.0,
                                          ).animate(anim),
                                          child: child,
                                        ),
                                      ),
                                  child: active
                                      ? GlyphIcon(
                                          AppGlyphs.sun,
                                          key: const ValueKey(true),
                                          size: 18,
                                          fill: 1,
                                          color: colorScheme.primary,
                                        )
                                      : GlyphIcon(
                                          AppGlyphs.sunnyLow,
                                          key: const ValueKey(false),
                                          size: 16,
                                          fill: 0,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                ),
                              ),
                            ),
                            PositionedDirectional(
                              top: _screenCenterY - _screenHeight / 2 - 7,
                              end: -6,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: ShapeDecoration(
                                  color: badgeFill,
                                  shape: AppShape.circle.copyWith(
                                    side: BorderSide(
                                      color: cutoutColor,
                                      width: 2.0,
                                    ),
                                  ),
                                ),
                                child: Center(
                                  child: GlyphIcon(
                                    active
                                        ? AppGlyphs.lock
                                        : AppGlyphs.lockOpen,
                                    size: 10,
                                    fill: active ? 1 : 0,
                                    color: badgeIconColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: floatingSurface,
                    shape: AppShape.full,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: ShapeDecoration(
                            color: Color.lerp(
                              colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.45,
                              ),
                              colorScheme.primary,
                              t,
                            ),
                            shape: AppShape.circle,
                          ),
                        ),
                        Text(
                          active
                              ? appLocalizations.wakelockActiveChip
                              : appLocalizations.wakelockInactiveChip,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.footnote
                              .of(context, emphasized: active)
                              .copyWith(color: chipAccent),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Matches Tailnet's computer silhouette at a compact hero scale: a rounded
/// superellipse screen with a round-capped outline and floating horizontal base.
class _WakelockComputerPainter extends CustomPainter {
  const _WakelockComputerPainter({
    required this.centerY,
    required this.screenWidth,
    required this.screenHeight,
    required this.fill,
    required this.glow,
    required this.line,
  });

  final double centerY;
  final double screenWidth;
  final double screenHeight;
  final Color fill;
  final Color? glow;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, centerY);
    final rect = Rect.fromCenter(
      center: center,
      width: screenWidth,
      height: screenHeight,
    );
    final screen = AppRadius.all(8.0).toRSuperellipse(rect);
    final fillPaint = Paint()..color = fill;
    if (glow case final glowColor?) {
      fillPaint.shader = RadialGradient(
        center: Alignment.center,
        radius: 0.85,
        colors: [glowColor, fill],
      ).createShader(rect);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..color = line;
    canvas
      ..drawRSuperellipse(screen, fillPaint)
      ..drawRSuperellipse(screen, stroke)
      ..drawLine(
        center + const Offset(-11.0, 29.0),
        center + const Offset(11.0, 29.0),
        stroke,
      );
  }

  @override
  bool shouldRepaint(_WakelockComputerPainter oldDelegate) =>
      oldDelegate.centerY != centerY ||
      oldDelegate.screenWidth != screenWidth ||
      oldDelegate.screenHeight != screenHeight ||
      oldDelegate.fill != fill ||
      oldDelegate.glow != glow ||
      oldDelegate.line != line;
}

class _WakelockHaloPainter extends CustomPainter {
  const _WakelockHaloPainter({
    required this.progress,
    required this.centerY,
    required this.activeColor,
    required this.inactiveColor,
  });

  static const _rayCount = 24;

  final double progress;
  final double centerY;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, centerY);
    final t = progress.clamp(0.0, 1.0);
    if (t > 0.01) {
      final glowRadius = 42.0 + 6.0 * t;
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            activeColor.withValues(alpha: 0.2 * t),
            activeColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
      canvas.drawCircle(center, glowRadius, glowPaint);
    }

    final innerBase = 34.5 + 2.0 * t;
    final tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8;

    for (var i = 0; i < _rayCount; i++) {
      final angle = i / _rayCount * math.pi * 2 - math.pi / 2;
      final isMajor = i % 2 == 0;
      final tickLen = (isMajor ? 5.0 : 2.8) * (0.55 + 0.45 * t);
      final outer = innerBase + tickLen;
      final dir = Offset(math.cos(angle), math.sin(angle));
      tickPaint.color = Color.lerp(
        inactiveColor.withValues(alpha: isMajor ? 0.16 : 0.08),
        activeColor.withValues(alpha: isMajor ? 0.42 : 0.20),
        t,
      )!;
      canvas.drawLine(
        center + dir * innerBase,
        center + dir * outer,
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_WakelockHaloPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.centerY != centerY ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor;
}

final class UpdateStatus extends LiveStatus {
  const UpdateStatus(this.download, {super.preview});

  final UpdateDownload download;

  @override
  Object get pillKind => download is UpdateReady ? UpdateReady : key;

  @override
  bool get confirms => download is UpdateDownloading;

  @override
  String? pillNumber(int count) => switch (download) {
    UpdateReady() => '100%',
    UpdateDownloading(:final received, :final total) =>
      total > 0 ? '${received * 100 ~/ total}%' : received.traffic.show,
  };

  @override
  LiveStatusPill pillOf(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    return switch (download) {
      UpdateReady() => (
        fill: colorScheme.successFill,
        content: colorScheme.onSuccessFill,
        label: appLocalizations.updateReady,
        glyph: const GlyphIcon(AppGlyphs.checkCircle, fill: 1),
      ),
      UpdateDownloading(:final received, :final total) => (
        fill: null,
        content: null,
        label: appLocalizations.downloadingUpdate,
        glyph: _PillProgressRing(value: total > 0 ? received / total : null),
      ),
    };
  }

  @override
  LiveStatusCard cardOf(
    BuildContext context,
    WidgetRef ref,
    LiveStatusCardScope scope,
  ) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final action = ref.read(updateActionProvider.notifier);
    return switch (download) {
      final UpdateDownloading download => (
        tint: colorScheme.primaryContainer,
        hero: _DownloadHero(download: download),
        title: appLocalizations.downloadingUpdate,
        body: _progressText(download),
        action: (
          label: appLocalizations.cancel,
          onPressed: scope.ask,
          background: scope.neutral,
          foreground: colorScheme.onSurface,
        ),
        ask: (
          title: appLocalizations.stopUpdateDownloadTip,
          body: appLocalizations.stopUpdateDownloadDesc,
          label: appLocalizations.stopDownload,
          run: scope.effect(action.cancelDownload),
        ),
      ),
      final UpdateReady download => (
        tint: colorScheme.successContainer,
        hero: _ReadyHero(
          tag: download.tag,
          onDiscard: scope.effect(() => unawaited(action.discard())),
        ),
        title: appLocalizations.updateReady,
        body: _readyTip(appLocalizations),
        action: (
          label: appLocalizations.installUpdate,
          onPressed: scope.effect(() {
            Navigator.of(context).pop();
            unawaited(action.install());
          }),
          background: colorScheme.successFill,
          foreground: colorScheme.onSuccessFill,
        ),
        ask: null,
      ),
    };
  }
}

List<LiveStatus> watchUpdateStatuses(
  WidgetRef ref, {
  required bool separateCore,
}) {
  final state = ref.watch(appUpdateStateProvider);
  return [if (state is UpdateDownload) UpdateStatus(state)];
}

const updateStatusPreviews = <LiveStatus>[
  UpdateStatus(UpdateReady('v9.9.9', ''), preview: 'ready'),
  UpdateStatus(
    UpdateDownloading('v9.9.9', received: 18 * _mb, total: 43 * _mb),
    preview: 'downloading',
  ),
];

class _PillProgressRing extends StatelessWidget {
  const _PillProgressRing({required this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? context.colorScheme.onPrimary;
    return CustomPaint(
      painter: _RingPainter(value: value ?? 0, color: color),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.14;
    final rect = (Offset.zero & size).deflate(stroke / 2 + 1);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.3);
    canvas.drawOval(rect, paint);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * value.clamp(0, 1),
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

/// The app and the core, joined by what lies between them now: a broken line
/// when the core stopped, a spinner while it starts, a line once it runs.
class _CoreHero extends StatelessWidget {
  const _CoreHero(this.phase);

  static const _linkWidth = 32.0;

  final CoreStatus phase;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final nodeFill = SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme);
    final (labelColor, coreFill, coreColor, coreLabel) = switch (phase) {
      CoreStatus.disconnected => (
        colorScheme.onErrorContainer,
        colorScheme.errorFill,
        colorScheme.onErrorFill,
        colorScheme.error,
      ),
      CoreStatus.connecting => (
        colorScheme.onPrimaryContainer,
        nodeFill,
        colorScheme.primary,
        colorScheme.onPrimaryContainer,
      ),
      CoreStatus.connected => (
        colorScheme.onSurfaceVariant,
        colorScheme.successFill,
        colorScheme.onSuccessFill,
        colorScheme.success,
      ),
    };
    final link = switch (phase) {
      CoreStatus.disconnected => SizedBox(
        width: _linkWidth,
        height: 2,
        child: CustomPaint(painter: _DashPainter(colorScheme.error)),
      ),
      CoreStatus.connecting => const SizedBox(
        width: _linkWidth,
        child: Center(child: ActivityIndicator(size: 16)),
      ),
      CoreStatus.connected => SizedBox(
        width: _linkWidth,
        height: 2,
        child: ColoredBox(color: colorScheme.success),
      ),
    };
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Node(
            glyph: AppGlyphs.devices,
            label: appLocalizations.app,
            fill: nodeFill,
            color: colorScheme.onSurfaceVariant,
            labelColor: labelColor,
          ),
          Padding(
            padding: EdgeInsets.only(bottom: _Node.labelRoom),
            child: link,
          ),
          _Node(
            glyph: AppGlyphs.cpu,
            label: appLocalizations.core,
            fill: coreFill,
            color: coreColor,
            labelColor: coreLabel,
            emphasized: phase != CoreStatus.connecting,
          ),
        ],
      ),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({
    required this.glyph,
    required this.label,
    required this.fill,
    required this.color,
    required this.labelColor,
    this.emphasized = false,
  });

  static const size = 44.0;
  static const _labelGap = 6.0;
  static final labelRoom = _labelGap + AppTextStyle.caption1.leading;

  final Glyph glyph;
  final String label;
  final Color fill;
  final Color color;
  final Color labelColor;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: _labelGap,
        children: [
          SizedBox.square(
            dimension: size,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: fill, shape: AppShape.circle),
              child: Center(child: GlyphIcon(glyph, size: 22, color: color)),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption1
                .of(context, emphasized: emphasized)
                .copyWith(color: labelColor),
          ),
        ],
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 4.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    for (var x = dash / 2; x < size.width; x += dash * 2) {
      canvas.drawLine(Offset(x, y), Offset(x + dash / 2, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}

class _DownloadHero extends StatelessWidget {
  const _DownloadHero({required this.download});

  final UpdateDownloading download;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final total = download.total;
    final value = total > 0 ? download.received / total : null;
    const tabular = [FontFeature.tabularFigures()];
    return Center(
      child: SizedBox.square(
        dimension: 132,
        child: CustomPaint(
          painter: _TicksPainter(
            value: value ?? 0,
            on: colorScheme.primary,
            off: colorScheme.primary.withValues(alpha: 0.22),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value == null
                      ? download.received.traffic.show
                      : '${(value * 100).floor()}%',
                  style: AppTextStyle.title1
                      .of(context, emphasized: true)
                      .copyWith(
                        color: colorScheme.onPrimaryContainer,
                        fontFeatures: tabular,
                      ),
                ),
                Text(
                  download.tag,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(
                        color: colorScheme.onPrimaryContainer,
                        fontFeatures: tabular,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  const _TicksPainter({
    required this.value,
    required this.on,
    required this.off,
  });

  static const _count = 60;

  final double value;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2 - 4;
    final lit = (value.clamp(0.0, 1.0) * _count).round();
    final paint = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _count; i++) {
      final angle = i / _count * math.pi * 2 - math.pi / 2;
      final inner = outer - (i % 5 == 0 ? 13 : 8);
      final direction = Offset(math.cos(angle), math.sin(angle));
      paint.color = i < lit ? on : off;
      canvas.drawLine(
        center + direction * outer,
        center + direction * inner,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TicksPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.on != on ||
      oldDelegate.off != off;
}

class _ReadyHero extends StatelessWidget {
  const _ReadyHero({required this.tag, required this.onDiscard});

  final String tag;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Stack(
      children: [
        LiveStatusBadgeHero(
          color: colorScheme.successFill,
          glyph: AppGlyphs.check,
          glyphColor: colorScheme.onSuccessFill,
          chips: [
            LiveStatusHeroChip(
              installedVersionName(globalState.packageInfo.version),
              color: colorScheme.onSurfaceVariant,
            ),
            GlyphIcon(
              AppGlyphs.chevronForward,
              size: 16,
              color: colorScheme.onSuccessContainer,
            ),
            LiveStatusHeroChip(
              tag.replaceFirst(RegExp('^v'), ''),
              color: colorScheme.success,
              emphasized: true,
            ),
          ],
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: DashboardIconButton(
            glyph: AppGlyphs.close,
            tooltip: context.appLocalizations.cancel,
            onPressed: onDiscard,
          ),
        ),
      ],
    );
  }
}
