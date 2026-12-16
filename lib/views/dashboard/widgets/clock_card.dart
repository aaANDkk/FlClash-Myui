import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form_row.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'card.dart';

const _defaultAssetPath = 'assets/images/xiaozhu.png';
const _prefKeyText = 'clock_card_custom_text';
const _prefKeyAuthor = 'clock_card_author';
const _prefKeyPortraitImage = 'clock_card_portrait_image';
const _prefKeyLandscapeImage = 'clock_card_landscape_image';
const _imagesDirName = 'clock_card_images';

class ClockCardData {
  const ClockCardData({
    this.customText,
    this.author,
    this.portraitImagePath,
    this.landscapeImagePath,
  });

  final String? customText;
  final String? author;
  final String? portraitImagePath;
  final String? landscapeImagePath;

  ClockCardData copyWith({
    String? customText,
    bool clearCustomText = false,
    String? author,
    bool clearAuthor = false,
    String? portraitImagePath,
    bool clearPortraitImage = false,
    String? landscapeImagePath,
    bool clearLandscapeImage = false,
  }) {
    return ClockCardData(
      customText: clearCustomText ? null : (customText ?? this.customText),
      author: clearAuthor ? null : (author ?? this.author),
      portraitImagePath: clearPortraitImage
          ? null
          : (portraitImagePath ?? this.portraitImagePath),
      landscapeImagePath: clearLandscapeImage
          ? null
          : (landscapeImagePath ?? this.landscapeImagePath),
    );
  }
}

class ClockCardNotifier extends Notifier<ClockCardData> {
  var _mutated = false;

  @override
  ClockCardData build() {
    unawaited(_load());
    return const ClockCardData();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_mutated) {
        return;
      }
      final text = prefs.getString(_prefKeyText);
      final author = prefs.getString(_prefKeyAuthor);
      final portrait = _existingPath(prefs.getString(_prefKeyPortraitImage));
      final landscape = _existingPath(prefs.getString(_prefKeyLandscapeImage));
      state = ClockCardData(
        customText: text != null && text.isNotEmpty ? text : null,
        author: author != null && author.isNotEmpty ? author : null,
        portraitImagePath: portrait,
        landscapeImagePath: landscape,
      );
    } catch (_) {
      // Ignore storage errors in tests or restricted environments.
    }
  }

  String? _existingPath(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    return File(path).existsSync() ? path : null;
  }

  Future<void> updateText({
    required String text,
    required String author,
  }) async {
    _mutated = true;
    final trimmedText = text.trim();
    final trimmedAuthor = author.trim();
    state = state.copyWith(
      customText: trimmedText.isEmpty ? null : trimmedText,
      clearCustomText: trimmedText.isEmpty,
      author: trimmedAuthor.isEmpty ? null : trimmedAuthor,
      clearAuthor: trimmedAuthor.isEmpty,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (trimmedText.isEmpty) {
        await prefs.remove(_prefKeyText);
      } else {
        await prefs.setString(_prefKeyText, trimmedText);
      }
      if (trimmedAuthor.isEmpty) {
        await prefs.remove(_prefKeyAuthor);
      } else {
        await prefs.setString(_prefKeyAuthor, trimmedAuthor);
      }
    } catch (_) {}
  }

  Future<void> setImage({
    required String sourcePath,
    required bool isLandscape,
  }) async {
    final copied = await _copyToAppStorage(
      sourcePath,
      slot: isLandscape ? 'landscape' : 'portrait',
    );
    if (copied == null) {
      return;
    }
    _mutated = true;
    final previous = isLandscape
        ? state.landscapeImagePath
        : state.portraitImagePath;
    final other = isLandscape
        ? state.portraitImagePath
        : state.landscapeImagePath;
    state = isLandscape
        ? state.copyWith(landscapeImagePath: copied)
        : state.copyWith(portraitImagePath: copied);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        isLandscape ? _prefKeyLandscapeImage : _prefKeyPortraitImage,
        copied,
      );
    } catch (_) {}
    if (previous != null && previous != copied && previous != other) {
      unawaited(_deleteManagedFile(previous));
    }
  }

  Future<void> clearImage({required bool isLandscape}) async {
    _mutated = true;
    final previous = isLandscape
        ? state.landscapeImagePath
        : state.portraitImagePath;
    final other = isLandscape
        ? state.portraitImagePath
        : state.landscapeImagePath;
    state = isLandscape
        ? state.copyWith(clearLandscapeImage: true)
        : state.copyWith(clearPortraitImage: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(
        isLandscape ? _prefKeyLandscapeImage : _prefKeyPortraitImage,
      );
    } catch (_) {}
    if (previous != null && previous != other) {
      unawaited(_deleteManagedFile(previous));
    }
  }

  Future<String?> _copyToAppStorage(
    String sourcePath, {
    required String slot,
  }) async {
    try {
      final source = File(sourcePath);
      if (!await source.exists()) {
        return null;
      }
      final dir = Directory(p.join(await appPath.homeDirPath, _imagesDirName));
      await dir.create(recursive: true);
      final rawExt = p.extension(sourcePath).toLowerCase();
      final ext = rawExt.isEmpty || rawExt.length > 8 ? '.png' : rawExt;
      final destPath = p.join(
        dir.path,
        '${slot}_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await source.copy(destPath);
      return destPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteManagedFile(String path) async {
    try {
      final dirPath = p.join(await appPath.homeDirPath, _imagesDirName);
      if (p.isWithin(dirPath, path)) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {}
  }
}

final clockCardProvider = NotifierProvider<ClockCardNotifier, ClockCardData>(
  ClockCardNotifier.new,
);

class ClockCard extends ConsumerStatefulWidget {
  const ClockCard({super.key});

  @override
  ConsumerState<ClockCard> createState() => _ClockCardState();
}

class _ClockCardState extends ConsumerState<ClockCard>
    with WidgetsBindingObserver {
  Timer? _timer;
  late String _timeText;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timeText = _formatNow();
    _scheduleNextTick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTime();
    }
  }

  String _formatNow() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _syncTime() {
    final next = _formatNow();
    if (mounted && next != _timeText) {
      setState(() => _timeText = next);
    }
    _scheduleNextTick();
  }

  void _scheduleNextTick() {
    _timer?.cancel();
    final now = DateTime.now();
    final remainingMs = (60 - now.second) * 1000 - now.millisecond + 100;
    _timer = Timer(
      Duration(milliseconds: math.max(500, remainingMs)),
      _syncTime,
    );
  }

  Future<void> _openSettings(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final scale = DashboardDensityScope.scaleOf(context);
    return showSheet<void>(
      context: context,
      props: SheetProps(backgroundColor: DashboardColors.of(context).page),
      builder: (_) => DashboardDensityScope(
        density: density,
        scale: scale,
        child: const _ClockCardSettingsSheet(),
      ),
    );
  }

  String _formatAuthor(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('—') || trimmed.startsWith('-')) {
      return trimmed;
    }
    return '—— $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final scale = DashboardDensityScope.scaleOf(context);
    final isDesktop = density.isDesktop;
    final isCompact = density.isCompact;
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final data = ref.watch(clockCardProvider);

    final quote = data.customText?.isNotEmpty == true
        ? data.customText!
        : appLocalizations.clockCardDefaultText;
    final author = _formatAuthor(
      data.author?.isNotEmpty == true
          ? data.author!
          : appLocalizations.clockCardDefaultAuthor,
    );

    final activeImagePath = isDesktop
        ? (data.landscapeImagePath ?? data.portraitImagePath)
        : (data.portraitImagePath ?? data.landscapeImagePath);

    final outerRadius = dashboardCardRadius(density);
    final cardPadding = dashboardCardPadding(density);
    final gap = isDesktop ? (isCompact ? 12.0 : 14.0) : 14.0;
    final photoRadius = isDesktop
        ? (isCompact ? outerRadius - 16.0 : outerRadius - 18.0)
        : outerRadius - 16.0;
    final quoteFontSize = isDesktop ? (isCompact ? 13.5 : 14.5) : 16.0;
    final quoteStyle = AppTextStyle.body
        .of(context, emphasized: true)
        .copyWith(
          fontSize: quoteFontSize,
          height: 1.35,
          letterSpacing: 0.15,
          color: colorScheme.onSurface,
        );
    final authorStyle = (isDesktop ? AppTextStyle.caption1 : AppTextStyle.footnote)
        .of(context)
        .copyWith(
          color: colorScheme.onSurfaceVariant,
          letterSpacing: 0.2,
        );

    final card = DashboardCard(
      padding: cardPadding,
      semanticLabel: appLocalizations.clockCard,
      onTap: () => _openSettings(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerWidth = constraints.maxWidth;
          final innerHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : (162 * scale - cardPadding.vertical);
          final photoWidth = isDesktop
              ? math.min(
                  innerHeight * 3 / 4,
                  innerWidth * (isCompact ? 0.41 : 0.42),
                )
              : math.min(innerHeight * 4 / 3, innerWidth * 0.47);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashboardCardHeader(
                      glyph: AppGlyphs.clock,
                      title: _timeText,
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          quote,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: quoteStyle,
                        ),
                      ),
                    ),
                    if (author.isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: authorStyle,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: math.max(0, photoWidth),
                child: _SuperellipsePhotoFrame(
                  imagePath: activeImagePath,
                  radius: photoRadius,
                  alignment: isDesktop
                      ? const Alignment(0, -0.45)
                      : const Alignment(0, -0.35),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (isDesktop) {
      return card;
    }
    return SizedBox(height: 162 * scale, child: card);
  }
}

class _SuperellipsePhotoFrame extends StatelessWidget {
  const _SuperellipsePhotoFrame({
    required this.imagePath,
    required this.radius,
    required this.alignment,
  });

  final String? imagePath;
  final double radius;
  final Alignment alignment;

  Widget _buildImage() {
    Widget fallback() => Image.asset(
      _defaultAssetPath,
      fit: BoxFit.cover,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
    );
    final path = imagePath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          alignment: alignment,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => fallback(),
        );
      }
    }
    return fallback();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRSuperellipse(
      borderRadius: AppRadius.all(radius),
      child: _buildImage(),
    );
  }
}

class _ClockCardSettingsSheet extends ConsumerStatefulWidget {
  const _ClockCardSettingsSheet();

  @override
  ConsumerState<_ClockCardSettingsSheet> createState() =>
      _ClockCardSettingsSheetState();
}

class _ClockCardSettingsSheetState
    extends ConsumerState<_ClockCardSettingsSheet> {
  late final TextEditingController _textController;
  late final TextEditingController _authorController;

  @override
  void initState() {
    super.initState();
    final data = ref.read(clockCardProvider);
    _textController = TextEditingController(text: data.customText ?? '');
    _authorController = TextEditingController(text: data.author ?? '');
  }

  @override
  void dispose() {
    _textController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(clockCardProvider.notifier)
        .updateText(
          text: _textController.text,
          author: _authorController.text,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickImage({required bool isLandscape}) async {
    final path = await picker.pickImage();
    if (path == null || path.isEmpty) {
      return;
    }
    await ref
        .read(clockCardProvider.notifier)
        .setImage(sourcePath: path, isLandscape: isLandscape);
  }

  Future<void> _resetImage({required bool isLandscape}) async {
    await ref
        .read(clockCardProvider.notifier)
        .clearImage(isLandscape: isLandscape);
  }

  Widget _buildImageSlot({
    required String title,
    required String ratioLabel,
    required double aspectRatio,
    required String? ownPath,
    required String? effectivePath,
    required Alignment alignment,
    required bool isLandscape,
  }) {
    final l = context.appLocalizations;
    final cs = context.colorScheme;
    final colors = DashboardColors.of(context);
    final isDark = cs.brightness == Brightness.dark;
    final primarySoft = cs.primary.withValues(alpha: isDark ? 0.16 : 0.12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            PressRegion(
              onTap: () => _pickImage(isLandscape: isLandscape),
              shape: AppShape.lg,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.tone,
                  shape: AppShape.lg,
                ),
                child: SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: AppShape.all(13),
                            shadows: [
                              BoxShadow(
                                color: Color.fromARGB(
                                  isDark ? 72 : 36,
                                  0,
                                  0,
                                  0,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: _SuperellipsePhotoFrame(
                            imagePath: effectivePath,
                            radius: 13,
                            alignment: alignment,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (ownPath != null)
              PositionedDirectional(
                top: 8,
                end: 8,
                child: Tooltip(
                  message: l.clockCardResetImage,
                  child: PressRegion(
                    onTap: () => _resetImage(isLandscape: isLandscape),
                    shape: AppShape.full,
                    child: const DecoratedBox(
                      decoration: ShapeDecoration(
                        color: Color(0x8C14141A),
                        shape: AppShape.full,
                      ),
                      child: SizedBox.square(
                        dimension: 26,
                        child: Center(
                          child: GlyphIcon(
                            AppGlyphs.reset,
                            size: 13,
                            color: Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
              ),
              const SizedBox(width: 6),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.tone,
                  shape: AppShape.xs,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    ratioLabel,
                    maxLines: 1,
                    style: AppTextStyle.caption2
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        PressRegion(
          onTap: () => _pickImage(isLandscape: isLandscape),
          shape: AppShape.full,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: primarySoft,
              shape: AppShape.full,
            ),
            child: SizedBox(
              height: 32,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      GlyphIcon(
                        AppGlyphs.photos,
                        size: 14,
                        color: cs.primary,
                      ),
                      Flexible(
                        child: Text(
                          l.clockCardSelectImage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1
                              .of(context, emphasized: true)
                              .copyWith(color: cs.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final data = ref.watch(clockCardProvider);

    return Scaffold(
      backgroundColor: DashboardColors.of(context).page,
      title: appLocalizations.clockCard,
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.confirm,
        onPressed: _save,
      ),
      body: SingleChildScrollView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding,
          bottom: 24 + context.bottomInset,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            generateSection(
              atTop: true,
              items: [
                FormRow(
                  title: appLocalizations.clockCardText,
                  trailing: FormRowTextField(
                    controller: _textController,
                    hintText: appLocalizations.clockCardDefaultText,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  ),
                ),
                FormRow(
                  title: appLocalizations.clockCardAuthor,
                  trailing: FormRowTextField(
                    controller: _authorController,
                    hintText: appLocalizations.clockCardDefaultAuthor,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(20)],
                    onFieldSubmitted: (_) => _save(),
                  ),
                ),
              ],
            ),
            generateSection(
              items: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Expanded(
                        child: _buildImageSlot(
                          title: appLocalizations.clockCardPortraitImage,
                          ratioLabel: '4:3',
                          aspectRatio: 4 / 3,
                          ownPath: data.portraitImagePath,
                          effectivePath:
                              data.portraitImagePath ?? data.landscapeImagePath,
                          alignment: const Alignment(0, -0.35),
                          isLandscape: false,
                        ),
                      ),
                      Expanded(
                        child: _buildImageSlot(
                          title: appLocalizations.clockCardLandscapeImage,
                          ratioLabel: '3:4',
                          aspectRatio: 3 / 4,
                          ownPath: data.landscapeImagePath,
                          effectivePath:
                              data.landscapeImagePath ?? data.portraitImagePath,
                          alignment: const Alignment(0, -0.45),
                          isLandscape: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (data.landscapeImagePath == null)
              ListFooter(text: appLocalizations.clockCardLandscapeImageHint),
          ],
        ),
      ),
    );
  }
}
