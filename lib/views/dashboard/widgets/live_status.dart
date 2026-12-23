import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import 'config_warnings_status.dart';
import 'live_status_builtin.dart';
import 'live_status_deck.dart';
import 'mitm_consent_status.dart';
import 'service_faults_status.dart';
import 'status_badge.dart';
import 'tailnet_status.dart';

/// What is happening now and still needs the user: one card each in the deck.
abstract class LiveStatus {
  const LiveStatus({this.preview});

  /// Set on a card the developer page shows, which may share its kind with
  /// another and whose actions do nothing.
  final String? preview;

  Object get key => preview ?? runtimeType;

  /// What the bar button keeps its look for while the status changes.
  Object get pillKind => key;

  bool get confirms => false;

  /// Whether its card grows in place to show a list; see
  /// [LiveStatusCardScope.expansion].
  bool get expands => false;

  LiveStatusPill pillOf(BuildContext context);

  /// Laid over the bar button's lower corner.
  Widget? pillBadgeOf(BuildContext context) => null;

  String? pillNumber(int count) => count > 1 ? '$count' : null;

  LiveStatusCard cardOf(
    BuildContext context,
    WidgetRef ref,
    LiveStatusCardScope scope,
  );
}

typedef LiveStatusPill = ({
  Color? fill,
  Color? content,
  String label,
  Widget glyph,
});

typedef LiveStatusAction = ({
  String label,
  VoidCallback onPressed,
  Color background,
  Color foreground,
});

typedef LiveStatusAsk = ({
  String title,
  String body,
  String label,
  VoidCallback run,
});

typedef LiveStatusCard = ({
  Color tint,
  Widget hero,
  String title,
  String body,
  LiveStatusAction? action,
  LiveStatusAsk? ask,
});

class LiveStatusCardScope {
  const LiveStatusCardScope({
    required this.live,
    required this.ask,
    required this.neutral,
    required this.expansion,
    required this.listOpen,
    required this.toggleList,
    this.listScroll,
  });

  final bool live;

  final VoidCallback ask;

  final Color neutral;

  /// How far the card has grown toward its whole list, which its hero lays
  /// out to measure while [listScroll] is set.
  final Animation<double> expansion;

  final bool listOpen;

  final VoidCallback toggleList;

  final ScrollController? listScroll;

  VoidCallback effect(VoidCallback run) => live ? run : () {};
}

typedef LiveStatusSource = ({
  List<LiveStatus> Function(WidgetRef ref, {required bool separateCore}) watch,
  List<LiveStatus> previews,
});

/// In the deck's order; a running core in its own process always comes last.
const liveStatusSources = <LiveStatusSource>[
  (watch: watchCoreStatuses, previews: coreStatusPreviews),
  (watch: watchServiceFaultStatuses, previews: serviceFaultStatusPreviews),
  (watch: watchUpdateStatuses, previews: updateStatusPreviews),
  (watch: watchMitmConsentStatuses, previews: mitmConsentStatusPreviews),
  (watch: watchConfigWarningStatuses, previews: configWarningStatusPreviews),
  (watch: watchTailnetStatuses, previews: tailnetStatusPreviews),
];

bool _isRunningCore(LiveStatus status) =>
    status is CoreLiveStatus && status.phase == CoreStatus.connected;

bool _isQuietStatus(LiveStatus status) =>
    _isRunningCore(status) ||
    (status is WakelockLiveStatus && !status.enabled);

/// [separateCore] is a core in its own process, which the user can watch
/// start and restart; one inside the app only ever shows having stopped.
List<LiveStatus> watchLiveStatuses(
  WidgetRef ref, {
  required bool separateCore,
}) {
  final core = ref.watch(heldCoreStatusProvider);
  final showWakelock = separateCore && system.isDesktop;
  final wakelock = showWakelock && ref.watch(wakelockProvider);
  return [
    for (final source in liveStatusSources)
      ...source.watch(ref, separateCore: separateCore),
    if (showWakelock && wakelock) const WakelockLiveStatus(enabled: true),
    if (separateCore && core == CoreStatus.connected)
      const CoreLiveStatus(CoreStatus.connected),
    if (showWakelock && !wakelock) const WakelockLiveStatus(enabled: false),
  ];
}

/// Opens the deck on one card of every kind, from the developer page.
void showLiveStatusPreview(BuildContext context) {
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final top = MediaQuery.paddingOf(context).top;
  final anchor = Rect.fromLTWH(overlay.size.width - 60, top + 8, 44, 44);
  unawaited(
    navigator.push(
      LiveStatusRoute(
        anchor: anchor,
        separateCore: true,
        barrierColor: context.colorScheme.alertScrim,
        barrierLabel: context.appLocalizations.close,
        statuses: [
          for (final source in liveStatusSources) ...source.previews,
          const CoreLiveStatus(CoreStatus.connected, preview: 'running'),
        ],
      ),
    ),
  );
}

/// The dashboard's bar button: it wears the most important live status and
/// counts the rest. A running core alone shrinks it to a check, and with an
/// in-app core it is gone while nothing is happening.
class LiveStatusButton extends ConsumerWidget {
  const LiveStatusButton({super.key, this.separateCore});

  /// Whether the core runs in its own process; the build's core when null.
  final bool? separateCore;

  void _open(BuildContext context, {required bool separateCore}) {
    final navigator = Navigator.of(context);
    final box = context.findRenderObject()! as RenderBox;
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    unawaited(
      navigator.push(
        LiveStatusRoute(
          anchor: anchor,
          separateCore: separateCore,
          barrierColor: context.colorScheme.alertScrim,
          barrierLabel: context.appLocalizations.close,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSeparateCore =
        separateCore ?? ref.watch<bool>(separateCoreProvider);
    final statuses = watchLiveStatuses(ref, separateCore: isSeparateCore);
    final top = statuses.firstOrNull;
    return _FocusHandOff(
      leaving: top == null,
      child: FadeScaleBox(
        alignment: Alignment.centerRight,
        child: switch (top) {
          null => const SizedBox.shrink(),
          _ when _isRunningCore(top) => _RunningCoreButton(
            key: const ValueKey(CoreStatus.connected),
            onPressed: () => _open(context, separateCore: isSeparateCore),
          ),
          _ => _LiveStatusPill(
            key: ValueKey(top.pillKind),
            status: top,
            count: statuses.where((it) => !_isQuietStatus(it)).length,
            onPressed: () => _open(context, separateCore: isSeparateCore),
          ),
        },
      ),
    );
  }
}

class _RunningCoreButton extends StatelessWidget {
  const _RunningCoreButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return IconButton.filled(
      tooltip: context.appLocalizations.liveStatus,
      style: statusBadgeStyle(
        context,
        background: colorScheme.successFill,
        foreground: colorScheme.onSuccessFill,
      ),
      onPressed: onPressed,
      icon: const GlyphIcon(AppGlyphs.check, fill: 1),
    );
  }
}

// A closing deck hands focus back to the button while it fades out, and once a
// focused node unmounts Flutter picks whichever node held focus before it.
class _FocusHandOff extends StatefulWidget {
  const _FocusHandOff({required this.leaving, required this.child});

  final bool leaving;
  final Widget child;

  @override
  State<_FocusHandOff> createState() => _FocusHandOffState();
}

class _FocusHandOffState extends State<_FocusHandOff> {
  final _node = FocusNode(canRequestFocus: false, skipTraversal: true);

  @override
  void didUpdateWidget(_FocusHandOff oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handOff());
    }
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _handOff() {
    if (!mounted || !widget.leaving) return;
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null || !focused.ancestors.contains(_node)) return;
    focused.nextFocus();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    includeSemantics: false,
    descendantsAreTraversable: !widget.leaving,
    onFocusChange: (_) => _handOff(),
    child: widget.child,
  );
}

/// The top status's glyph and one number: an update's progress, or how many
/// statuses there are beside others; the cards say the rest.
class _LiveStatusPill extends StatelessWidget {
  const _LiveStatusPill({
    super.key,
    required this.status,
    required this.count,
    required this.onPressed,
  });

  final LiveStatus status;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final (:fill, :content, :label, :glyph) = status.pillOf(context);
    final shown = status.pillNumber(count);
    final inlineIcon = SizedBox.square(
      dimension: globalState.measure.textHeight(AppTextStyle.subheadline),
      child: glyph,
    );
    final style = statusBadgeStyle(
      context,
      background: fill,
      foreground: content,
    );
    final badge = status.pillBadgeOf(context);
    final button = Semantics(
      label: shown == null ? label : '$label, $shown',
      onTap: onPressed,
      excludeSemantics: true,
      button: true,
      child: shown != null
          ? Tooltip(
              message: appLocalizations.liveStatus,
              child: FilledButton.icon(
                onPressed: onPressed,
                style: style,
                icon: inlineIcon,
                label: Text(
                  shown,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            )
          : IconButton.filled(
              tooltip: appLocalizations.liveStatus,
              style: style,
              onPressed: onPressed,
              icon: glyph,
            ),
    );
    if (badge == null) {
      return button;
    }
    return Stack(
      children: [
        button,
        Positioned.fill(child: IgnorePointer(child: badge)),
      ],
    );
  }
}
