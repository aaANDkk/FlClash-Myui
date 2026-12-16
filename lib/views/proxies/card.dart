import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/ip_quality/ip_quality_sheet.dart';
import 'package:fl_clash/features/speed_test/view.dart';
import 'package:fl_clash/models/custom_proxy_names.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void selectGroupProxy(
  WidgetRef ref, {
  required String groupName,
  required GroupType groupType,
  required String proxyName,
}) {
  final isComputedSelected = groupType.isComputedSelected;
  if (isComputedSelected || groupType == GroupType.Selector) {
    final currentProxyName = ref.read(proxyNameProvider(groupName));
    final nextProxyName = switch (isComputedSelected) {
      true => currentProxyName == proxyName ? '' : proxyName,
      false => proxyName,
    };
    ref
        .read(proxiesActionProvider.notifier)
        .changeProxyDebounce(groupName, nextProxyName);
    return;
  }
  dialogs.showBanner(
    currentAppLocalizations.notSelectedTip,
    level: BannerLevel.warning,
  );
}

/// Built-ins and groups have no definition, and a custom profile's own proxies
/// are the local proxies already.
bool _isAddableToLocal(Proxy proxy, {required bool isCustomProfile}) {
  return (proxy.providerName != null || !isCustomProfile) &&
      !reservedCustomProxyNames.contains(proxy.name) &&
      GroupTypeExtension.getGroupType(proxy.type) == null;
}

bool _isTestableProxy(Proxy proxy) =>
    !const {'REJECT', 'REJECT-DROP', 'PASS'}.contains(proxy.name) &&
    !const {'Reject', 'RejectDrop', 'Pass', 'Compatible'}.contains(proxy.type);

class ProxyCard extends ConsumerWidget {
  final String groupName;
  final Proxy proxy;
  final GroupType groupType;
  final ProxyCardType type;
  final String? testUrl;

  const ProxyCard({
    super.key,
    required this.groupName,
    required this.testUrl,
    required this.proxy,
    required this.groupType,
    required this.type,
  });

  Widget _buildProxyNameText(
    BuildContext context,
    Measure measure,
    String displayName,
  ) {
    final lines = type == ProxyCardType.compact ? 1 : 2;
    return SizedBox(
      height: measure.textHeight(AppTextStyle.subheadline) * lines,
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minHeight: 0,
        maxHeight: double.infinity,
        fit: OverflowBoxFit.deferToChild,
        child: EmojiText(
          displayName,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
      ),
    );
  }

  void _handleSelect(WidgetRef ref) {
    selectGroupProxy(
      ref,
      groupName: groupName,
      groupType: groupType,
      proxyName: proxy.name,
    );
  }

  void _handleAddToLocalProxies(WidgetRef ref) {
    final proxiesAction = ref.read(proxiesActionProvider.notifier);
    globalState.safeRun(() => proxiesAction.addToLocalProxies(proxy.name));
  }

  List<PopupMenuItem> _menuItems(
    BuildContext context,
    WidgetRef ref, {
    required bool inUse,
    required bool pinned,
    required bool addable,
  }) {
    final appLocalizations = context.appLocalizations;
    return [
      if (groupType == GroupType.Selector)
        PopupMenuItem(
          glyph: AppGlyphs.checkCircle,
          label: appLocalizations.select,
          checked: inUse,
          onPressed: () => _handleSelect(ref),
        )
      else if (groupType.isComputedSelected)
        PopupMenuItem(
          glyph: AppGlyphs.pin,
          label: appLocalizations.preferred,
          checked: pinned,
          onPressed: () => _handleSelect(ref),
        ),
      if (addable)
        PopupMenuItem(
          glyph: AppGlyphs.listAdd,
          label: appLocalizations.addToLocalProxies,
          onPressed: () => _handleAddToLocalProxies(ref),
        ),
      if (_isTestableProxy(proxy)) ...[
        PopupMenuItem(
          glyph: AppGlyphs.speed,
          label: appLocalizations.speedTest,
          onPressed: () {
            if (context.mounted) {
              unawaited(showSpeedTestSheet(context, proxyName: proxy.name));
            }
          },
        ),
        PopupMenuItem(
          glyph: AppGlyphs.verified,
          label: appLocalizations.ipRiskCheck,
          onPressed: () {
            if (context.mounted) {
              unawaited(showIpQualitySheet(context, proxyName: proxy.name));
            }
          },
        ),
      ],
    ];
  }

  /// A proxy that is itself a group shows the icon configured for that group, as
  /// bettbox does.
  String? _configuredIconOf(WidgetRef ref) {
    final icon = ref.watch(proxyGroupIconProvider(proxy.name));
    if (icon.isEmpty) {
      return null;
    }
    return icon;
  }

  Widget _buildNameRow(
    BuildContext context,
    WidgetRef ref,
    Measure measure,
    String displayName,
  ) {
    final name = _buildProxyNameText(context, measure, displayName);
    final iconStyle = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.iconStyle),
    );
    final icon = iconStyle == ProxiesIconStyle.hidden
        ? null
        : _configuredIconOf(ref);
    if (icon == null) {
      return name;
    }
    final size = measure.textHeight(AppTextStyle.subheadline);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: size,
          child: FittedBox(
            fit: BoxFit.contain,
            child: IconTheme.merge(
              data: IconThemeData(size: size),
              child: CommonTargetIcon(
                src: icon,
                fallback: GroupMonogram(proxy.name),
                rasterizeSvg: true,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Flexible(child: name),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final measure = MeasureScope.of(context);
    final isLoose = type == ProxyCardType.loose;
    final isGroup = GroupType.values.any((t) => t.name == proxy.type);
    final multiplier = parseProxyMultiplier(
      proxy.name,
      isGroup: isGroup,
      proxyType: proxy.type,
    );
    return Consumer(
      builder: (context, ref, _) {
        final inUse = ref.watch(
          selectedProxyNameProvider(
            groupName,
          ).select((name) => name == proxy.name),
        );
        final pinned =
            groupType.isComputedSelected &&
            ref.watch(
              proxyNameProvider(groupName).select((name) => name == proxy.name),
            );
        final isCustomProfile = ref.watch(
          currentProfileProvider.select(
            (profile) => profile?.type == ProfileType.custom,
          ),
        );
        final colorScheme = context.colorScheme;
        final delayText = _DelayText(
          proxy: proxy,
          testUrl: testUrl,
          alignment: Alignment.centerRight,
        );
        final typeStyle = AppTextStyle.caption2
            .of(context)
            .copyWith(
              overflow: TextOverflow.ellipsis,
              color: colorScheme.onSurface.opacity80,
            );
        final footerRow = SizedBox(
          height: measure.textHeight(AppTextStyle.footnote),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: _ProtocolMultiplierPill(
                  protocol: TooltipText(
                    text: Text(
                      proxy.type,
                      maxLines: 1,
                      style: typeStyle,
                    ),
                  ),
                  multiplier: multiplier,
                ),
              ),
              const SizedBox(width: 4),
              delayText,
            ],
          ),
        );
        final details = isLoose
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: measure.textHeight(AppTextStyle.footnote),
                    child: isGroup ? _GroupSelectedNode(proxy: proxy) : null,
                  ),
                  const SizedBox(height: 6),
                  footerRow,
                ],
              )
            : footerRow;
        final showTint = inUse;
        return ContextMenuRegion(
          menuItems: _menuItems(
            context,
            ref,
            inUse: inUse,
            pinned: pinned,
            addable: _isAddableToLocal(proxy, isCustomProfile: isCustomProfile),
          ),
          child: Card(
            radius: AppCorner.lg,
            side: inUse
                ? BorderSide(color: colorScheme.primary, width: 1.5)
                : BorderSide.none,
            enterActionsOnRight: true,
            onPressed: () => _handleSelect(ref),
            isSelected: showTint,
            selectionTint: showTint ? colorScheme.primary.opacity15 : null,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Expanded(
                      child: _buildNameRow(
                        context,
                        ref,
                        measure,
                        multiplier.displayName,
                      ),
                    ),
                    if (pinned)
                      SelectionBadge(glyph: Glyphs.pin, tonal: !inUse),
                  ],
                ),
                const SizedBox(height: 8),
                details,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Borderless two-tone split-pill (`caption2` 11sp, 17dp height) fusing the
/// protocol label (flush-left) with an optional semantic-tinted multiplier cap.
/// Outer rounded edges keep `TonalChip`'s 6dp breathing room while the straight
/// center seam uses 5dp for optical balance.
class _ProtocolMultiplierPill extends StatelessWidget {
  const _ProtocolMultiplierPill({
    required this.protocol,
    required this.multiplier,
  });

  final Widget protocol;
  final ProxyMultiplierInfo multiplier;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final pillHeight =
        MeasureScope.of(context).textHeight(AppTextStyle.caption2) + 4;
    final protoBg = colorScheme.onSurface.withValues(
      alpha: isDark ? 0.105 : 0.075,
    );
    final tier = multiplier.tier;
    final (Color bg, Color fg)? rateColors = tier == null
        ? null
        : switch (tier) {
            ProxyMultiplierTier.free => isDark
                ? (const Color(0x4538BDF8), const Color(0xFF7DD3FC))
                : (const Color(0x360EA5E9), const Color(0xFF0369A1)),
            ProxyMultiplierTier.low => isDark
                ? (const Color(0x4534D399), const Color(0xFF6EE7B7))
                : (const Color(0x3610B981), const Color(0xFF047857)),
            ProxyMultiplierTier.normal => isDark
                ? (
                    colorScheme.onSurface.withValues(alpha: 0.17),
                    colorScheme.onSurface.withValues(alpha: 0.66),
                  )
                : (
                    colorScheme.onSurface.withValues(alpha: 0.135),
                    colorScheme.onSurface.withValues(alpha: 0.62),
                  ),
            ProxyMultiplierTier.elevated => isDark
                ? (const Color(0x47FBBF24), const Color(0xFFFCD34D))
                : (const Color(0x3DF59E0B), const Color(0xFFB45309)),
            ProxyMultiplierTier.high => isDark
                ? (const Color(0x4AF87171), const Color(0xFFFCA5A5))
                : (const Color(0x38EF4444), const Color(0xFFB91C1C)),
          };
    final protoPadding = rateColors != null
        ? const EdgeInsets.only(left: 6, right: 5)
        : const EdgeInsets.symmetric(horizontal: 6);
    return SizedBox(
      height: pillHeight,
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: AppShape.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ColoredBox(
                color: protoBg,
                child: Padding(
                  padding: protoPadding,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: _CapCentered(
                      fontSize: AppTextStyle.caption2.size,
                      child: protocol,
                    ),
                  ),
                ),
              ),
            ),
            if (rateColors != null)
              ColoredBox(
                color: rateColors.$1,
                child: Padding(
                  padding: const EdgeInsets.only(left: 5, right: 6),
                  child: Align(
                    alignment: Alignment.center,
                    widthFactor: 1,
                    child: _CapCentered(
                      fontSize: AppTextStyle.caption2.size,
                      child: Text(
                        multiplier.badgeLabel,
                        maxLines: 1,
                        style: AppTextStyle.caption2
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: rateColors.$2),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Aligns single-line text optically to the same horizontal cap-height midline
/// as prism_ui's `TonalChip`.
class _CapCentered extends SingleChildRenderObjectWidget {
  static const _capHeightPerEm = 0.7;

  final double fontSize;

  const _CapCentered({required this.fontSize, required super.child});

  double _capHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(fontSize) * _capHeightPerEm;

  @override
  _RenderCapCentered createRenderObject(BuildContext context) =>
      _RenderCapCentered(_capHeight(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCapCentered renderObject,
  ) {
    renderObject.capHeight = _capHeight(context);
  }
}

class _RenderCapCentered extends RenderShiftedBox {
  _RenderCapCentered(this._capHeight) : super(null);

  double _capHeight;

  set capHeight(double value) {
    if (_capHeight == value) {
      return;
    }
    _capHeight = value;
    markNeedsLayout();
  }

  double _shift(Size size, double alphabeticBaseline) =>
      (size.height + _capHeight) / 2 - alphabeticBaseline;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      child?.getDryLayout(constraints) ?? constraints.smallest;

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final child = this.child;
    if (child == null) {
      return null;
    }
    final alphabetic = child.getDryBaseline(
      constraints,
      TextBaseline.alphabetic,
    );
    final result = child.getDryBaseline(constraints, baseline);
    if (alphabetic == null || result == null) {
      return null;
    }
    return result + _shift(child.getDryLayout(constraints), alphabetic);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    size = child.size;
    final baseline = child.getDistanceToBaseline(TextBaseline.alphabetic);
    (child.parentData! as BoxParentData).offset = Offset(
      0,
      baseline == null ? 0 : _shift(size, baseline),
    );
  }
}

class _GroupSelectedNode extends ConsumerWidget {
  const _GroupSelectedNode({required this.proxy});

  final Proxy proxy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodeName = ref.watch(
      realSelectedProxyStateProvider(
        proxy.name,
      ).select((state) => state.proxyName),
    );
    if (nodeName.isEmpty || nodeName == proxy.name) {
      return const SizedBox.shrink();
    }
    // Dim via TextStyle color alpha rather than an Opacity widget: on Android
    // Impeller, OpacityLayer computes a tight saveLayer coverage rect around
    // glyphs that clips the top 1-2px of uppercase letters at fractional text
    // scales such as 105%.
    final style = AppTextStyle.caption1
        .of(context)
        .copyWith(
          height: 1.55,
          color: context.colorScheme.onSurface.withValues(alpha: 0.62),
        );
    return OverflowBox(
      alignment: Alignment.centerLeft,
      minHeight: 0,
      maxHeight: double.infinity,
      fit: OverflowBoxFit.deferToChild,
      child: EmojiText(
        nodeName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

class _DelayText extends ConsumerStatefulWidget {
  const _DelayText({
    required this.proxy,
    required this.testUrl,
    required this.alignment,
  });

  final Proxy proxy;
  final String? testUrl;
  final Alignment alignment;

  @override
  ConsumerState<_DelayText> createState() => _DelayTextState();
}

class _DelayTextState extends ConsumerState<_DelayText> {
  final FocusNode _focusNode = SkipTraversalFocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final isFocused = _focusNode.hasPrimaryFocus;
    if (isFocused == _isFocused) {
      return;
    }
    setState(() {
      _isFocused = isFocused;
    });
  }

  void _handleTestCurrentDelay() {
    ref
        .read(proxiesActionProvider.notifier)
        .proxyDelayTest(widget.proxy, widget.testUrl);
  }

  @override
  Widget build(BuildContext context) {
    final slot = MeasureScope.of(context).textHeight(AppTextStyle.footnote);
    final delay = ref.watch(
      delayProvider(proxyName: widget.proxy.name, testUrl: widget.testUrl),
    );
    final phase = ref.watch(
      delayTestPhaseProvider(
        proxyName: widget.proxy.name,
        testUrl: widget.testUrl,
      ),
    );
    return Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _handleTestCurrentDelay();
            return null;
          },
        ),
      },
      child: Focus(
        focusNode: _focusNode,
        child: SizedBox(
          height: slot,
          // Fade the delay label via TextStyle color alpha rather than
          // FadeBox's FadeTransition: on Android Impeller, OpacityLayer computes
          // a tight saveLayer bounds rect around glyphs and clips the top 1-2px
          // during the transition at fractional text scales.
          child: AnimatedSwitcher(
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            duration: context.motionDuration(commonDuration),
            layoutBuilder: (currentChild, previousChildren) => Align(
              alignment: widget.alignment,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: widget.alignment,
                children: <Widget>[...previousChildren, ?currentChild],
              ),
            ),
            transitionBuilder: (child, animation) {
              if (child.key == const ValueKey('delay')) {
                return _DelayTextOpacity(animation: animation, child: child);
              }
              return FadeTransition(opacity: animation, child: child);
            },
            child: phase != null || delay == null
                ? SizedBox(
                    key: const ValueKey('phase'),
                    height: slot,
                    width: slot,
                    child: _DelayTextFocusRing(
                      focused: _isFocused,
                      child: switch (phase) {
                        DelayTestPhase.running => ActivityIndicator(size: slot),
                        DelayTestPhase.queued => GlyphIcon(
                          AppGlyphs.clock,
                          size: slot,
                          color: context.colorScheme.onSurfaceVariant.opacity38,
                        ),
                        null => HoverTooltip(
                          message: context.appLocalizations.delayTest,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _handleTestCurrentDelay,
                            child: GlyphIcon(AppGlyphs.bolt, size: slot),
                          ),
                        ),
                      },
                    ),
                  )
                : SizedBox(
                    key: const ValueKey('delay'),
                    height: slot,
                    child: Align(
                      alignment: widget.alignment,
                      widthFactor: 1,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _handleTestCurrentDelay,
                        child: _DelayLabel(delay: delay, focused: _isFocused),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _DelayTextOpacity extends InheritedNotifier<Animation<double>> {
  const _DelayTextOpacity({
    required Animation<double> animation,
    required super.child,
  }) : super(notifier: animation);

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_DelayTextOpacity>()
          ?.notifier
          ?.value ??
      1.0;
}

class _DelayTextFocusRing extends StatelessWidget {
  const _DelayTextFocusRing({
    required this.focused,
    this.opacity = 1.0,
    required this.child,
  });

  final bool focused;
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!focused) {
      return child;
    }
    final side = focusRingSide(context.colorScheme);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -2,
          right: -3,
          bottom: -2,
          left: -3,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: AppShape.xs.copyWith(
                  side: side.copyWith(
                    color: side.color.withValues(alpha: side.color.a * opacity),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DelayLabel extends StatelessWidget {
  const _DelayLabel({required this.delay, required this.focused});

  final int delay;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final opacity = _DelayTextOpacity.of(context);
    final baseStyle = AppTextStyle.caption2
        .of(context, emphasized: true)
        .toTabular;
    final baseColor =
        context.colorScheme.delayColor(delay) ??
        baseStyle.color ??
        context.colorScheme.onSurface;
    return _DelayTextFocusRing(
      focused: focused,
      opacity: opacity,
      child: _CapCentered(
        fontSize: AppTextStyle.caption2.size,
        child: Text(
          delay > 0
              ? '$delay ms'
              : delayFailureText(delay, context.appLocalizations),
          maxLines: 1,
          style: baseStyle.copyWith(
            height: 15 / 11,
            overflow: TextOverflow.ellipsis,
            color: baseColor.withValues(alpha: baseColor.a * opacity),
          ),
        ),
      ),
    );
  }
}
