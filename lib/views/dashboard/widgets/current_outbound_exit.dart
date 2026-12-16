import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/country_flags.dart';
import 'package:fl_clash/common/country_names.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/ip_quality/risk_model.dart';
import 'package:fl_clash/features/ip_quality/risk_view.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/text_ink.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:vector_graphics/vector_graphics_compat.dart'
    show RenderingStrategy;

import 'card.dart';

const _ipSubGap = 3.0;

const _flagMask =
    '<mask id="a"><circle cx="256" cy="256" r="256" fill="#fff"/></mask>'
    '<g mask="url(#a)">';
const _flagClip =
    '<clipPath id="a"><circle cx="256" cy="256" r="256"/></clipPath>'
    '<g clip-path="url(#a)">';

double outboundExitHeight(
  BuildContext context, {
  required AppTextStyle ip,
  required bool large,
}) =>
    ip.leading * DashboardDensityScope.scaleOf(context) +
    _ipSubGap +
    MediaQuery.textScalerOf(context).scale(18.0);

sealed class ExitFlag {
  const ExitFlag();
}

class AwaitedFlag extends ExitFlag {
  const AwaitedFlag();
}

class CountryFlag extends ExitFlag {
  const CountryFlag(this.code);

  final String code;
}

class UnknownFlag extends ExitFlag {
  const UnknownFlag();
}

class OutboundExitRow extends StatelessWidget {
  const OutboundExitRow({
    super.key,
    required this.info,
    required this.flag,
    required this.failed,
    required this.loading,
    required this.checking,
    required this.onRefresh,
    required this.quality,
    required this.active,
    required this.badgeSize,
    required this.ipStyle,
    required this.large,
  });

  final IpInfo? info;
  final ExitFlag flag;
  final bool failed;
  final bool loading;
  final bool checking;
  final VoidCallback onRefresh;
  final IpRisk? quality;
  final bool active;
  final double badgeSize;
  final AppTextStyle ipStyle;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final style = DashboardText.figure(
      context,
      ipStyle,
      color: active ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
    ).copyWith(letterSpacing: 0);
    final info = this.info;
    final appLocalizations = context.appLocalizations;
    final Widget ip = info != null
        ? Tooltip(
            message: appLocalizations.details(appLocalizations.outboundIp),
            child: FocusRing(
              shape: AppShape.xs,
              standsOff: true,
              child: PressRegion(
                onTap: () => showIpQualitySheet(context, ip: info.ip),
                shape: AppShape.xs,
                overlay: PressRegion.focusOverlay,
                child: _IpText(ip: info.ip, style: style),
              ),
            ),
          )
        : failed
        ? Text(
            appLocalizations.serviceFailed,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(color: colorScheme.error),
          )
        : SkeletonText(width: 140, style: style);
    final effectiveCountryCode =
        (quality?.countryCode.trim().isNotEmpty ?? false)
        ? quality!.countryCode
        : info?.countryCode;
    return Row(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _CountryBadge(
          flag: flag,
          size: badgeSize,
          active: active,
          checking: checking,
          onRefresh: onRefresh,
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height:
                    ipStyle.leading * DashboardDensityScope.scaleOf(context),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ip,
                ),
              ),
              const SizedBox(height: _ipSubGap),
              if (failed)
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(18.0),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      appLocalizations.tapIconToRetry,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ),
                )
              else
                _IpLocationSubText(
                  quality: quality,
                  countryCode: effectiveCountryCode,
                  loading: loading,
                  active: active,
                  onTap: info != null
                      ? () => showIpQualitySheet(context, ip: info.ip)
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IpText extends ConsumerWidget {
  const _IpText({required this.ip, required this.style});

  final String ip;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideIp = ref.watch(
      appSettingProvider.select((state) => state.hideIp),
    );
    return DashboardFitText(hideIp ? IpQualityText.mask : ip, style: style);
  }
}

class _IpLocationSubText extends StatelessWidget {
  const _IpLocationSubText({
    required this.quality,
    required this.countryCode,
    required this.loading,
    required this.active,
    this.onTap,
  });

  final IpRisk? quality;
  final String? countryCode;
  final bool loading;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDesktop = DashboardDensityScope.of(context).isDesktop;
    final style = AppTextStyle.footnote
        .of(context, emphasized: true)
        .copyWith(
          fontSize: isDesktop ? 13 : 12.5,
          height: 1.2,
          color: active
              ? context.colorScheme.onSurfaceVariant
              : context.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
        );
    final subHeight = MediaQuery.textScalerOf(context).scale(18.0);
    return SizedBox(
      height: subHeight,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: _buildContent(context, style),
      ),
    );
  }

  Widget _buildContent(BuildContext context, TextStyle style) {
    if (loading) {
      return SkeletonText(width: 80, style: style);
    }
    final riskCountry = quality?.country.trim();
    final rawCode = (quality?.countryCode.trim().isNotEmpty ?? false)
        ? quality!.countryCode.trim()
        : countryCode?.trim();
    final fallbackCode = (rawCode != null && rawCode.isNotEmpty)
        ? rawCode.toUpperCase()
        : null;
    final localized = localizedCountryName(
      rawCode,
      Localizations.maybeLocaleOf(context),
    );
    final display = (localized != null && localized.isNotEmpty)
        ? localized
        : (riskCountry != null && riskCountry.isNotEmpty)
        ? riskCountry
        : (quality?.placeLabel?.isNotEmpty ?? false)
        ? quality!.placeLabel
        : fallbackCode;
    if (display == null || display.isEmpty) {
      return Text('\u2014', maxLines: 1, style: style);
    }
    final foreground = active
        ? context.colorScheme.onSurface
        : context.colorScheme.onSurfaceVariant;
    final row = _LocationLabelRow(
      text: display,
      style: style.copyWith(color: foreground),
      iconSize: 13,
    );
    final interactive = onTap == null
        ? row
        : FocusRing(
            shape: AppShape.xs,
            standsOff: true,
            child: PressRegion(
              onTap: onTap,
              shape: AppShape.xs,
              overlay: PressRegion.focusOverlay,
              child: row,
            ),
          );
    final tooltip = quality?.fullLocationLabel;
    if (tooltip == null || tooltip.isEmpty) return interactive;
    return Tooltip(message: tooltip, child: interactive);
  }
}

class _LocationLabelRow extends StatefulWidget {
  const _LocationLabelRow({
    required this.text,
    required this.style,
    required this.iconSize,
  });

  final String text;
  final TextStyle style;
  final double iconSize;

  @override
  State<_LocationLabelRow> createState() => _LocationLabelRowState();
}

class _LocationLabelRowState extends State<_LocationLabelRow> {
  (String, TextStyle, double, TextDirection, Locale?)? _inkKey;
  Future<TextInk?>? _measurement;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final measureStyle = widget.style.copyWith(color: const Color(0xFF000000));
    final key = (
      widget.text,
      measureStyle,
      scaler.scale(measureStyle.fontSize ?? 13),
      direction,
      locale,
    );

    if (_inkKey != key) {
      _inkKey = key;
      final capitals = widget.text.runes
          .map(String.fromCharCode)
          .where(
            (letter) =>
                letter == letter.toUpperCase() &&
                letter != letter.toLowerCase(),
          )
          .join();
      _measurement = measureTextInk(
        capitals.isEmpty ? widget.text : capitals,
        measureStyle,
        scaler,
        textDirection: direction,
        locale: locale,
      );
    }

    final pin = GlyphIcon(
      AppGlyphs.location,
      size: widget.iconSize,
      color: widget.style.color,
    );
    final label = Text(
      widget.text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widget.style,
    );
    return FutureBuilder<TextInk?>(
      key: ValueKey(key),
      future: _measurement,
      builder: (context, snapshot) {
        final ink = snapshot.data;
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          crossAxisAlignment: ink == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            if (ink == null)
              pin
            else
              BaselineAt(
                baseline:
                    widget.iconSize / 2 + (ink.ascent - ink.descent) / 2,
                child: pin,
              ),
            Flexible(child: label),
          ],
        );
      },
    );
  }
}

class _CountryBadge extends StatefulWidget {
  const _CountryBadge({
    required this.flag,
    required this.size,
    required this.active,
    required this.checking,
    required this.onRefresh,
  });

  final ExitFlag flag;
  final double size;
  final bool active;
  final bool checking;
  final VoidCallback onRefresh;

  @override
  State<_CountryBadge> createState() => _CountryBadgeState();
}

class _CountryBadgeState extends State<_CountryBadge> {
  var _hovered = false;
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final foreground = widget.active
        ? colorScheme.onSurface
        : colorScheme.onSurfaceVariant;
    final enabled = !widget.checking;
    final size = widget.size;
    final flag = widget.flag;
    final tooltip = context.appLocalizations.retry;
    final unknown = _UnknownCountry(size: size, color: foreground);
    // ActivityIndicator's 4 wide ring fills 20/24 of it; the 2 clears the flag.
    final ringSize = (size / 2 + 2 + 4) * 2 * 24 / 20;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: PressRegion(
          onTap: enabled ? widget.onRefresh : null,
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          child: ElasticPress(
            enabled: enabled,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                color: foreground.withValues(
                  alpha: enabled && _hovered ? 0.08 : 0,
                ),
                shape: AppShape.circle.copyWith(
                  side: _focused ? focusRingSide(colorScheme) : BorderSide.none,
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  switch (flag) {
                    AwaitedFlag() => SkeletonPill(width: size, height: size),
                    CountryFlag(:final code) => _CircleFlag(
                      key: ValueKey(code),
                      code: code,
                      size: size,
                      fallback: unknown,
                    ),
                    UnknownFlag() => _MarkShadow(child: unknown),
                  },
                  Positioned.fill(
                    child: OverflowBox(
                      maxWidth: ringSize,
                      maxHeight: ringSize,
                      child: FadeBox(
                        child: widget.checking && flag is! AwaitedFlag
                            ? ActivityIndicator(size: ringSize)
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleFlag extends ConsumerWidget {
  const _CircleFlag({
    super.key,
    required this.code,
    required this.size,
    required this.fallback,
  });

  final String code;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asset = countryFlagAsset(code);
    if (asset == null) {
      return SvgPicture(
        _CircleFlagLoader(code),
        width: size,
        height: size,
        renderingStrategy: RenderingStrategy.raster,
        semanticsLabel: code.toUpperCase(),
        placeholderBuilder: (_) => SkeletonPill(width: size, height: size),
        imageBuilder: (_, flag) => _MarkShadow(child: flag),
        errorBuilder: (_, _, _) => _MarkShadow(child: fallback),
      );
    }
    final colorScheme = context.colorScheme;
    final themeSpec = ref.watch(
      themeSettingProvider.select(
        (state) => (
          primaryColor: state.primaryColor,
          colorStyle: state.colorStyle,
        ),
      ),
    );
    final dynamicSeed = ref.watch(
      dynamicColorProvider.select(
        (seeds) => seeds.seedOf(colorScheme.brightness),
      ),
    );
    final seedColor = themeSpec.primaryColor != null
        ? Color(themeSpec.primaryColor!)
        : dynamicSeed;
    final cardColor = DashboardColors.of(context).card;
    final dual = countryFlagDualAuraColors(
      code,
      colorScheme,
      themeSpec.colorStyle,
      seedColor: seedColor,
    );
    final flagOverlay = countryFlagOverlayStyle(
      colorScheme,
      themeSpec.colorStyle,
    );
    final ringStart = Color.alphaBlend(
      dual.primary.withValues(alpha: dual.peakAlpha),
      cardColor,
    );
    final ringEnd = Color.alphaBlend(
      dual.secondary.withValues(alpha: dual.peakAlpha),
      cardColor,
    );
    const ringPadding = 3.0;
    final flagSize = size - ringPadding * 2;
    return SvgPicture.asset(
      asset,
      width: flagSize,
      height: flagSize,
      fit: BoxFit.cover,
      renderingStrategy: RenderingStrategy.raster,
      semanticsLabel: code.toUpperCase(),
      placeholderBuilder: (_) => SkeletonPill(width: size, height: size),
      imageBuilder: (_, flag) => _MarkShadow(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment(-dual.gradientTilt, -1.0),
              end: Alignment(dual.gradientTilt, 1.0),
              colors: [ringStart, ringEnd],
            ),
          ),
          child: SizedBox.square(
            dimension: size,
            child: Padding(
              padding: const EdgeInsets.all(ringPadding),
              child: ClipOval(
                child: SizedBox.square(
                  dimension: flagSize,
                  child: Transform.scale(
                    scale: 1.02,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.matrix(flagOverlay.colorMatrix),
                      child: flag,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      errorBuilder: (_, _, _) => _MarkShadow(child: fallback),
    );
  }
}

class _MarkShadow extends StatelessWidget {
  const _MarkShadow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.colorScheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: AppShape.circle,
        shadows: dark
            ? const [
                BoxShadow(
                  color: Color(0x1E000000),
                  blurRadius: 3,
                  spreadRadius: 0,
                  offset: Offset.zero,
                ),
                BoxShadow(
                  color: Color(0x2C000000),
                  blurRadius: 8,
                  spreadRadius: 0.25,
                  offset: Offset.zero,
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x0C000000),
                  blurRadius: 3,
                  spreadRadius: 0,
                  offset: Offset.zero,
                ),
                BoxShadow(
                  color: Color(0x11000000),
                  blurRadius: 7,
                  spreadRadius: 0.25,
                  offset: Offset.zero,
                ),
              ],
      ),
      child: child,
    );
  }
}

// vector_graphics drops a mask's alpha, which leaves the round flag's rim jagged.
class _CircleFlagLoader extends SvgAssetLoader {
  _CircleFlagLoader(String code)
    : super(
        'assets/svg/${code.toLowerCase()}.svg',
        packageName: 'circle_flags',
      );

  @override
  String provideSvg(ByteData? message) =>
      super.provideSvg(message).replaceFirst(_flagMask, _flagClip);
}

class _UnknownCountry extends StatelessWidget {
  const _UnknownCountry({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: DashboardColors.of(context).tone2,
        shape: AppShape.circle,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: GlyphIcon(AppGlyphs.proxies, size: size * 0.42, color: color),
        ),
      ),
    );
  }
}
