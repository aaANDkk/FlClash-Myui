import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_clash/common/country_flags.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

class FlagGlobeBadgeStyle {
  const FlagGlobeBadgeStyle({
    required this.ringStart,
    required this.ringEnd,
    required this.gradientTilt,
    required this.colorMatrix,
    required this.ringFraction,
  });

  final Color ringStart;
  final Color ringEnd;
  final double gradientTilt;
  final List<double> colorMatrix;
  final double ringFraction;
}

const _tilt = 16 * math.pi / 180;
const _gloss = 0.7;
const _lift = 0.12;
const _bounce = 0.35;

class GlobeMotion {
  GlobeMotion._();

  // Where both springs have come to rest.
  static const duration = Duration(milliseconds: 1008);

  static const _delay = 0.08;
  static final _turn = _spring(9, 1 - 0.42 * _bounce, 0, 1, 0);
  static final _rise = _spring(16.25, 0.9, 0, 1, 0);
  static final double _fallAt = () {
    var t = _delay;
    while (turn(t) < 0.78) {
      t += 0.001;
    }
    return t;
  }();
  static final _fall = _spring(
    16.25,
    1 - 0.6 * _bounce,
    _rise.x(_fallAt),
    0,
    _rise.dx(_fallAt),
  );

  static SpringSimulation _spring(
    double frequency,
    double ratio,
    double start,
    double end,
    double velocity,
  ) => SpringSimulation(
    SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: frequency * frequency,
      ratio: ratio,
    ),
    start,
    end,
    velocity,
  );

  static double turn(double seconds) =>
      seconds <= _delay ? 0 : _turn.x(seconds - _delay);

  static double swell(double seconds) =>
      seconds < _fallAt ? _rise.x(seconds) : _fall.x(seconds - _fallAt);
}

class FlagGlobe {
  FlagGlobe._(this._shader, this._from, this._to);

  final ui.FragmentShader _shader;
  final ui.Image _from;
  final ui.Image _to;

  /// Null when the shader or either flag cannot be had.
  static Future<FlagGlobe?> load({
    required AssetBundle bundle,
    required String from,
    required String to,
    required int pixels,
    FlagGlobeBadgeStyle? Function(String code)? badgeStyleOf,
  }) async {
    final images = <ui.Image>[];
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/flag_globe.frag',
      );
      for (final code in [from, to]) {
        images.add(
          await _texture(
            bundle,
            code,
            pixels,
            badgeStyle: badgeStyleOf?.call(code),
          ),
        );
      }
      return FlagGlobe._(program.fragmentShader(), images[0], images[1]);
    } catch (_) {
      for (final image in images) {
        image.dispose();
      }
      return null;
    }
  }

  static Future<ui.Image> _texture(
    AssetBundle bundle,
    String code,
    int pixels, {
    FlagGlobeBadgeStyle? badgeStyle,
  }) async {
    final localAsset = countryFlagAsset(code);
    final info = await (localAsset != null
        ? (() async {
            final svg = await bundle.loadString(localAsset, cache: false);
            return vg.loadPicture(SvgStringLoader(svg), null);
          })()
        : (() async {
            final svg = await bundle.loadString(
              'packages/circle_flags/assets/svg/$code.svg',
              cache: false,
            );
            // Unmasked: the sphere samples up to the rim, where the mask is half clear.
            return vg.loadPicture(
              SvgStringLoader(
                svg
                    .replaceFirst(RegExp('<mask .*?</mask>'), '')
                    .replaceFirst(' mask="url(#a)"', ''),
              ),
              null,
            );
          })());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final side = pixels.toDouble();
    if (localAsset != null && badgeStyle != null) {
      // Fill the entire square with the badge ring gradient so sphere-edge
      // sampling never hits transparent or black pixels.
      canvas.drawRect(
        Rect.fromLTWH(0, 0, side, side),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment(-badgeStyle.gradientTilt, -1.0),
            end: Alignment(badgeStyle.gradientTilt, 1.0),
            colors: [badgeStyle.ringStart, badgeStyle.ringEnd],
          ).createShader(Rect.fromLTWH(0, 0, side, side)),
      );
      final ringPx = side * badgeStyle.ringFraction;
      final innerDiameter = math.max(1.0, side - ringPx * 2);
      final innerRect = Rect.fromLTWH(
        ringPx,
        ringPx,
        innerDiameter,
        innerDiameter,
      );
      canvas.save();
      canvas.clipPath(Path()..addOval(innerRect));
      canvas.saveLayer(
        innerRect,
        Paint()..colorFilter = ColorFilter.matrix(badgeStyle.colorMatrix),
      );
      final center = side / 2;
      canvas.translate(center, center);
      canvas.scale(1.02);
      final fitScale = math.max(
        innerDiameter / info.size.width,
        innerDiameter / info.size.height,
      );
      canvas.scale(fitScale);
      canvas.translate(-info.size.width / 2, -info.size.height / 2);
      canvas.drawPicture(info.picture);
      canvas.restore();
      canvas.restore();
    } else if (localAsset != null) {
      final center = side / 2;
      canvas.translate(center, center);
      canvas.scale(1.02);
      final fitScale = math.max(
        side / info.size.width,
        side / info.size.height,
      );
      canvas.scale(fitScale);
      canvas.translate(-info.size.width / 2, -info.size.height / 2);
      canvas.drawPicture(info.picture);
    } else {
      canvas
        ..scale(pixels / info.size.width, pixels / info.size.height)
        ..drawPicture(info.picture);
    }
    final picture = recorder.endRecording();
    final ui.Image rendered;
    try {
      rendered = await picture.toImage(pixels, pixels);
    } finally {
      picture.dispose();
      info.picture.dispose();
    }
    // Uploaded from pixels: Impeller's OpenGL ES backend hands a shader a
    // rendered image upside down.
    final ByteData? bytes;
    try {
      bytes = await rendered.toByteData();
    } finally {
      rendered.dispose();
    }
    return _upload(bytes!.buffer.asUint8List(), pixels);
  }

  static Future<ui.Image> _upload(Uint8List rgba, int side) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
    try {
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: side,
        height: side,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  void dispose() {
    _shader.dispose();
    _from.dispose();
    _to.dispose();
  }
}

class FlagGlobePainter extends CustomPainter {
  FlagGlobePainter({
    required this.globe,
    required this.progress,
    required this.shadows,
    required this.devicePixelRatio,
  }) : super(repaint: progress);

  final FlagGlobe globe;
  final Animation<double> progress;
  final List<BoxShadow> shadows;
  final double devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = progress.value * GlobeMotion.duration.inMilliseconds / 1000;
    final turned = GlobeMotion.turn(seconds);
    final swell = GlobeMotion.swell(seconds);
    final lit = swell.clamp(0.0, 1.0);
    final scale = 1 + _lift * swell;
    final side = size.shortestSide;
    final center = size.center(Offset.zero);

    for (final (index, shadow) in shadows.indexed) {
      final raised = index == shadows.length - 1 ? lit : 0.0;
      final lifted = BoxShadow(
        color: shadow.color.withValues(
          alpha: shadow.color.a * (1 + raised / 4),
        ),
        blurRadius: shadow.blurRadius + raised * 4 / 0.57735,
      );
      canvas.drawCircle(
        center + (shadow.offset + Offset(0, 5 * raised)) * scale,
        (side / 2 + shadow.spreadRadius) * scale,
        lifted.toPaint(),
      );
    }

    final past = turned >= 1;
    final shader = globe._shader
      ..setFloat(0, side)
      ..setFloat(1, side * devicePixelRatio)
      ..setFloat(2, (past ? turned - 1 : turned) * math.pi)
      ..setFloat(3, _tilt)
      ..setFloat(4, lit)
      ..setFloat(5, _gloss)
      ..setFloat(6, scale)
      ..setImageSampler(
        0,
        past ? globe._to : globe._from,
        filterQuality: FilterQuality.medium,
      )
      ..setImageSampler(1, globe._to, filterQuality: FilterQuality.medium);
    canvas.drawRect(
      (Offset.zero & size).inflate(side / 4),
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(FlagGlobePainter oldDelegate) =>
      globe != oldDelegate.globe ||
      shadows != oldDelegate.shadows ||
      devicePixelRatio != oldDelegate.devicePixelRatio;
}
