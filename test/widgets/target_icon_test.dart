import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:file/memory.dart';
import 'package:fl_clash/common/cache.dart';
import 'package:fl_clash/models/models.dart' hide FileInfo;
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/icon_style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' show join;

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/test_database_providers.dart';

class _MockIconCache extends Mock implements CacheManager {}

class _MockFileService extends Mock implements FileService {}

class _FakeFileServiceResponse implements FileServiceResponse {
  _FakeFileServiceResponse(this.validTill, {this.statusCode = 200});

  @override
  Stream<List<int>> get content => const Stream.empty();

  @override
  int? get contentLength => 0;

  @override
  final int statusCode;

  @override
  final DateTime validTill;

  @override
  String? get eTag => null;

  @override
  String get fileExtension => '.png';
}

Future<void> _pump(WidgetTester tester, Widget icon) {
  return tester.pumpWidget(
    TestApp(
      child: Center(
        child: IconTheme(data: const IconThemeData(size: 32), child: icon),
      ),
    ),
  );
}

void main() {
  test(
    'IconFileService floors short cache expiries while preserving longer ones',
    () async {
      final inner = _MockFileService();
      final service = IconFileService(
        inner: inner,
        minCacheDuration: const Duration(days: 7),
      );
      final now = DateTime.now();
      when(() => inner.get('https://example.com/short.png')).thenAnswer(
        (_) async =>
            _FakeFileServiceResponse(now.add(const Duration(minutes: 5))),
      );
      when(() => inner.get('https://example.com/long.png')).thenAnswer(
        (_) async => _FakeFileServiceResponse(now.add(const Duration(days: 30))),
      );

      final shortRes = await service.get('https://example.com/short.png');
      final longRes = await service.get('https://example.com/long.png');

      expect(
        shortRes.validTill.isAfter(now.add(const Duration(days: 6))),
        isTrue,
      );
      expect(
        longRes.validTill.isAfter(now.add(const Duration(days: 29))),
        isTrue,
      );
    },
  );

  test(
    'IconFileService fresh refresh skips 7-day floor, busts cache, and falls '
    'back to bare URL on 4xx',
    () async {
      final inner = _MockFileService();
      final service = IconFileService(
        inner: inner,
        minCacheDuration: const Duration(days: 7),
      );
      final now = DateTime.now();
      final shortExpiry = now.add(const Duration(minutes: 5));
      final requested = <String>[];

      when(
        () => inner.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((call) async {
        final url = call.positionalArguments.first as String;
        requested.add(url);
        final headers = call.namedArguments[#headers] as Map<String, String>?;
        expect(headers?['Cache-Control'], 'no-cache, no-store, max-age=0');
        expect(headers?['Pragma'], 'no-cache');
        if (url.contains('?_r=')) {
          return _FakeFileServiceResponse(shortExpiry, statusCode: 403);
        }
        return _FakeFileServiceResponse(shortExpiry);
      });

      final res = await service.get(
        'https://example.com/icon.svg',
        headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      );

      expect(res.statusCode, 200);
      expect(res.validTill, shortExpiry);
      expect(requested, hasLength(2));
      expect(requested.first, startsWith('https://example.com/icon.svg?_r='));
      expect(requested.last, 'https://example.com/icon.svg');
    },
  );

  test(
    'IconFileService purges jsDelivr and prefers GitHub raw on fresh refresh, '
    'falling back to jsDelivr if raw fails',
    () async {
      final inner = _MockFileService();
      final service = IconFileService(
        inner: inner,
        minCacheDuration: const Duration(days: 7),
      );
      final now = DateTime.now();
      final shortExpiry = now.add(const Duration(minutes: 5));
      final requested = <String>[];
      var failRaw = false;

      when(
        () => inner.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((call) async {
        final url = call.positionalArguments.first as String;
        requested.add(url);
        if (url.startsWith('https://raw.githubusercontent.com/') && failRaw) {
          return _FakeFileServiceResponse(shortExpiry, statusCode: 404);
        }
        return _FakeFileServiceResponse(shortExpiry);
      });

      const jsDelivrUrl =
          'https://fastly.jsdelivr.net/gh/aaANDkk/Qure_Style_SVG@main/icon/svg/common/ShouHouWangLuo(2).svg';

      final firstRes = await service.get(
        jsDelivrUrl,
        headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      );
      expect(firstRes.statusCode, 200);
      expect(
        firstRes.validTill.isAfter(now.add(const Duration(days: 6))),
        isTrue,
      );
      expect(
        requested,
        contains(
          'https://purge.jsdelivr.net/gh/aaANDkk/Qure_Style_SVG@main/icon/svg/common/ShouHouWangLuo(2).svg',
        ),
      );
      expect(
        requested.any(
          (url) => url.startsWith(
            'https://raw.githubusercontent.com/aaANDkk/Qure_Style_SVG/main/icon/svg/common/ShouHouWangLuo(2).svg?_r=',
          ),
        ),
        isTrue,
      );

      requested.clear();
      failRaw = true;

      final fallbackRes = await service.get(
        jsDelivrUrl,
        headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      );
      expect(fallbackRes.statusCode, 200);
      expect(
        requested.any((url) => url.startsWith('$jsDelivrUrl?_r=')),
        isTrue,
      );
    },
  );

  test(
    'resolveProxyGroupIcon applies matching icon rules before group icons',
    () {
      final rules = [
        IconRule(pattern: 'HK|香港', icon: 'https://example.com/hk.svg'),
      ];
      expect(
        resolveProxyGroupIcon('🇭🇰 香港节点', 'https://example.com/old.png', rules),
        'https://example.com/hk.svg',
      );
      expect(
        resolveProxyGroupIcon('🇯🇵 日本节点', 'https://example.com/jp.png', rules),
        'https://example.com/jp.png',
      );
    },
  );

  test(
    'icon files survive a fresh cache instance after temporary cleanup',
    () async {
      final root = await io.Directory.systemTemp.createTemp('icon-storage');
      addTearDown(() => root.delete(recursive: true));
      final support = join(root.path, 'support');
      final temporary = join(root.path, 'temporary');
      final legacy = await io.Directory(
        join(temporary, DefaultCacheManager.key),
      ).create(recursive: true);
      await io.File(join(legacy.path, 'cached.png')).writeAsBytes(_onePixelPng);

      IconCacheFileSystem openCache() => IconCacheFileSystem(
        supportPath: () async => support,
        temporaryPath: () async => temporary,
      );

      final cache = openCache();
      final migrated = await cache.createFile('cached.png');
      expect(await migrated.readAsBytes(), _onePixelPng);
      expect(await legacy.exists(), isFalse);

      final downloaded = await cache.createFile('downloaded.png');
      await downloaded.writeAsBytes(_onePixelPng);
      await io.Directory(temporary).delete(recursive: true);

      final reopened = openCache();
      for (final name in ['cached.png', 'downloaded.png']) {
        final file = await reopened.createFile(name);
        expect(await file.readAsBytes(), _onePixelPng);
        expect(file.parent.path, join(support, 'target_icons'));
      }
    },
  );

  test('refresh removes disk icons and downloads PNG and SVG again, '
      'without restoring unused icons from earlier sessions', () async {
    final manager = _MockIconCache();
    final fs = MemoryFileSystem();
    final file = fs.file('/icon.png')..writeAsBytesSync(_onePixelPng);
    final events = <String>[];
    when(manager.emptyCache).thenAnswer((_) async {
      events.add('clear');
    });
    when(
      () => manager.downloadFile(
        any(),
        force: true,
        authHeaders: any(named: 'authHeaders'),
      ),
    ).thenAnswer((call) async {
      final url = call.positionalArguments.first as String;
      events.add(url);
      return FileInfo(file, FileSource.Online, DateTime.now(), url);
    });
    targetIconCacheManager = manager;
    addTearDown(() => targetIconCacheManager = null);

    await refreshTargetIcons([
      'https://example.com/group.png',
      'https://example.com/group.svg',
      'https://example.com/group.png',
      'data:image/png;base64,embedded',
      'assets/images/icon.png',
      'file:///local/icon.svg',
    ]);

    expect(events.first, 'clear');
    expect(events, isNot(contains('https://example.com/previous-session.svg')));
    expect(events.where((url) => url.endsWith('/group.png')), hasLength(1));
    expect(events, contains('https://example.com/group.svg'));
    expect(events.skip(1).every((url) => url.startsWith('https://')), isTrue);
  });

  test(
    'refresh clears icons before reloading sets and requests fresh images',
    () async {
      final manager = _MockIconCache();
      final events = <String>[];
      final file = MemoryFileSystem().file('/new.png')
        ..writeAsBytesSync(_onePixelPng);
      when(manager.emptyCache).thenAnswer((_) async => events.add('clear'));
      when(
        () => manager.downloadFile(
          any(),
          force: true,
          authHeaders: any(named: 'authHeaders'),
        ),
      ).thenAnswer((call) async {
        expect(call.namedArguments[#authHeaders], {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        });
        final url = call.positionalArguments.first as String;
        events.add(url);
        return FileInfo(file, FileSource.Online, DateTime.now(), url);
      });
      targetIconCacheManager = manager;
      addTearDown(() => targetIconCacheManager = null);
      await refreshTargetIcons(
        const [],
        reloadSources: () async {
          events.add('reload sets');
          return ['https://example.com/latest-cover.png'];
        },
      );
      expect(events, [
        'clear',
        'reload sets',
        'https://example.com/latest-cover.png',
      ]);
    },
  );

  test('IconSet cover getter is accessible statically via IconSetExt', () {
    const iconSet = IconSet(
      id: 1,
      name: 'Test Set',
      url: 'https://example.com/set.json',
      icons: [
        IconSetIcon(name: 'test.png', url: 'https://example.com/test.png'),
      ],
    );
    expect(iconSet.cover, 'https://example.com/test.png');
    final List<IconSet> list = [iconSet];
    final covers = [for (final IconSet set in list) set.cover];
    expect(covers, ['https://example.com/test.png']);
  });

  test('a failed download releases the refresh lock for a retry', () async {
    final manager = _MockIconCache();
    when(manager.emptyCache).thenAnswer((_) async {});
    when(
      () => manager.downloadFile(
        any(),
        force: true,
        authHeaders: any(named: 'authHeaders'),
      ),
    ).thenThrow(StateError('offline'));
    targetIconCacheManager = manager;
    addTearDown(() => targetIconCacheManager = null);

    await expectLater(
      refreshTargetIcons(['https://example.com/offline.svg']),
      throwsStateError,
    );
    await refreshTargetIcons([]);
    verify(manager.emptyCache).called(2);
  });

  test(
    'a single failing icon URL does not abort refreshing healthy icons',
    () async {
      final manager = _MockIconCache();
      final file = MemoryFileSystem().file('/healthy.png')
        ..writeAsBytesSync(_onePixelPng);
      final refreshed = <String>[];
      when(manager.emptyCache).thenAnswer((_) async {});
      when(
        () => manager.downloadFile(
          any(),
          force: true,
          authHeaders: any(named: 'authHeaders'),
        ),
      ).thenAnswer((call) async {
        final url = call.positionalArguments.first as String;
        if (url.endsWith('/broken.svg')) {
          throw StateError('404');
        }
        refreshed.add(url);
        return FileInfo(file, FileSource.Online, DateTime.now(), url);
      });
      targetIconCacheManager = manager;
      addTearDown(() => targetIconCacheManager = null);

      await refreshTargetIcons([
        'https://example.com/broken.svg',
        'https://example.com/healthy.png',
      ]);

      expect(refreshed, ['https://example.com/healthy.png']);
    },
  );

  testWidgets('icon style refresh button spins like traffic stats instead of '
      'greying out while refreshing', (tester) async {
    final container = ProviderContainer(
      overrides: [iconSetsProvider.overrideWith(TestIconSets.new)],
    );
    addTearDown(container.dispose);
    globalState.container = container;

    final manager = _MockIconCache();
    final refreshGate = Completer<void>();
    when(manager.emptyCache).thenAnswer((_) => refreshGate.future);
    targetIconCacheManager = manager;
    addTearDown(() => targetIconCacheManager = null);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: ProxiesIconStyleView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final refreshButton = find.byWidgetPredicate(
      (widget) =>
          widget is AppBarActionButton &&
          widget.data.glyph == AppGlyphs.refresh,
    );
    expect(refreshButton, findsOneWidget);
    expect(
      tester.widget<AppBarActionButton>(refreshButton).data.isLoading,
      isFalse,
    );
    expect(find.byType(ActivityIndicator), findsNothing);

    await tester.tap(refreshButton);
    await tester.pumpAndSettle();

    final buttonDuringDialog = tester.widget<AppBarActionButton>(refreshButton);
    expect(buttonDuringDialog.data.isLoading, isFalse);
    expect(buttonDuringDialog.data.onPressed, isNotNull);
    expect(find.byType(ActivityIndicator), findsNothing);

    await tester.tap(find.text('Confirm'));
    await tester.pump();
    await tester.pump();

    final buttonRefreshing = tester.widget<AppBarActionButton>(refreshButton);
    expect(buttonRefreshing.data.isLoading, isTrue);
    expect(buttonRefreshing.data.onPressed, isNull);
    expect(find.byType(ActivityIndicator), findsOneWidget);

    refreshGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    verify(manager.emptyCache).called(1);
    final buttonDone = tester.widget<AppBarActionButton>(refreshButton);
    expect(buttonDone.data.isLoading, isFalse);
    expect(buttonDone.data.onPressed, isNotNull);
    expect(find.byType(ActivityIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a group without an icon shows the first letter of its name, '
      'past a leading emoji', (tester) async {
    for (final (name, mark) in [
      ('🚀 节点选择', '节'),
      ('proxy', 'P'),
      ('♻️ 9 Auto', '9'),
      ('🇭🇰', '🇭🇰'),
    ]) {
      await _pump(
        tester,
        CommonTargetIcon(src: '', fallback: GroupMonogram(name)),
      );

      expect(find.text(mark), findsOne, reason: name);
    }
  });

  testWidgets('a missing image shows a placeholder, as does an empty name', (
    tester,
  ) async {
    await _pump(tester, const CommonTargetIcon(src: ''));

    expect(find.byGlyph(AppGlyphs.photos), findsOne);

    await _pump(tester, const GroupMonogram(''));

    expect(find.byGlyph(AppGlyphs.photos), findsOne);
  });

  testWidgets('the placeholder glyph is opaque, so a grid of icons that '
      'cannot load paints no offscreen layer per tile', (tester) async {
    await _pump(tester, const CommonTargetIcon(src: ''));

    final glyph = tester.widget<GlyphIcon>(find.byGlyph(AppGlyphs.photos));
    expect(glyph.color!.a, 1);
  });

  group('a remote icon', () {
    late List<String> reads;

    setUp(() {
      reads = [];
      readRemoteIcon = (src) {
        reads.add(src);
        return Stream.value(_onePixelPng);
      };
    });

    tearDown(() => readRemoteIcon = null);

    testWidgets('reuses a fresh icon after backgrounding and remounting', (
      tester,
    ) async {
      readRemoteIcon = null;
      final manager = _MockIconCache();
      targetIconCacheManager = manager;
      addTearDown(() => targetIconCacheManager = null);
      const src = 'https://example.com/restored-group.png';
      final file = MemoryFileSystem().file('/restored-group.png')
        ..writeAsBytesSync(_onePixelPng);
      when(() => manager.getFileFromCache(src)).thenAnswer(
        (_) async => FileInfo(
          file,
          FileSource.Cache,
          DateTime.now().add(const Duration(hours: 1)),
          src,
        ),
      );

      const icon = CommonTargetIcon(src: src, fallback: GroupMonogram('proxy'));
      await _pump(tester, icon);
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      imageCache.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      await _pump(tester, icon);
      expect(find.byType(Image), findsOneWidget);
      verify(() => manager.getFileFromCache(src)).called(1);
      verifyNoMoreInteractions(manager);
    });

    testWidgets(
      'precacheTargetIcons re-warms raster PNG and SVG icons after memory '
      'pressure without re-reading disk cache',
      (tester) async {
        readRemoteIcon = null;
        final manager = _MockIconCache();
        targetIconCacheManager = manager;
        addTearDown(() => targetIconCacheManager = null);
        const pngSrc = 'https://example.com/prewarm-after-trim.png';
        const svgSrc = 'https://example.com/prewarm-after-trim.svg';
        final fs = MemoryFileSystem();
        final pngFile = fs.file('/prewarm.png')..writeAsBytesSync(_onePixelPng);
        final svgFile = fs.file('/prewarm.svg')..writeAsBytesSync(_svg);
        final validTill = DateTime.now().add(const Duration(days: 7));
        when(() => manager.getFileFromCache(pngSrc)).thenAnswer(
          (_) async => FileInfo(pngFile, FileSource.Cache, validTill, pngSrc),
        );
        when(() => manager.getFileFromCache(svgSrc)).thenAnswer(
          (_) async => FileInfo(svgFile, FileSource.Cache, validTill, svgSrc),
        );

        await tester.runAsync(() => precacheTargetIcons([pngSrc, svgSrc]));
        verify(() => manager.getFileFromCache(pngSrc)).called(1);
        verify(() => manager.getFileFromCache(svgSrc)).called(1);

        // Simulate Android background memory pressure wiping ImageCache.
        imageCache.clear();
        expect(imageCache.currentSize, 0);

        // AppLifecycleState.resumed triggers precacheTargetIcons again.
        await tester.runAsync(() => precacheTargetIcons([pngSrc, svgSrc]));
        expect(imageCache.currentSize, 2);
        verifyNoMoreInteractions(manager);

        await _pump(
          tester,
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CommonTargetIcon(
                src: pngSrc,
                fallback: GroupMonogram('Alpha'),
                rasterizeSvg: true,
              ),
              CommonTargetIcon(
                src: svgSrc,
                fallback: GroupMonogram('Beta'),
                rasterizeSvg: true,
              ),
            ],
          ),
        );
        expect(find.text('A'), findsNothing);
        expect(find.text('B'), findsNothing);
        final rawImages = tester.widgetList<RawImage>(find.byType(RawImage));
        expect(rawImages, hasLength(2));
        expect(rawImages.every((img) => img.image != null), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('deduplicates concurrent loads for the same icon URL', (
      tester,
    ) async {
      final controller = StreamController<Uint8List>();
      addTearDown(() => unawaited(controller.close()));
      var calls = 0;
      readRemoteIcon = (_) {
        calls++;
        return controller.stream;
      };
      const src = 'https://example.com/dedup-icon.png';

      late Future<void> precache;
      await tester.runAsync(() async {
        precache = precacheTargetIcons([src]);
      });
      await _pump(
        tester,
        const CommonTargetIcon(src: src, fallback: GroupMonogram('Dedup')),
      );
      expect(calls, 1);

      await tester.runAsync(() async {
        controller.add(Uint8List.fromList(_onePixelPng));
        await controller.close();
        await precache;
      });
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('refresh replaces a displayed cached image with new pixels', (
      tester,
    ) async {
      final manager = _MockIconCache();
      final next = (await tester.runAsync(() => _squarePng(2)))!;
      final file = MemoryFileSystem().file('/replacement.png')
        ..writeAsBytesSync(next);
      var refreshed = false;
      readRemoteIcon = (_) => Stream.value(refreshed ? next : _onePixelPng);
      when(manager.emptyCache).thenAnswer((_) async {});
      when(
        () => manager.downloadFile(
          any(),
          force: true,
          authHeaders: any(named: 'authHeaders'),
        ),
      ).thenAnswer((call) async {
        refreshed = true;
        return FileInfo(
          file,
          FileSource.Online,
          DateTime.now(),
          call.positionalArguments.first as String,
        );
      });
      targetIconCacheManager = manager;
      addTearDown(() => targetIconCacheManager = null);
      const src = 'https://example.com/replaced-image.png';
      await _pump(tester, const CommonTargetIcon(src: src));
      await tester.pump();
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(find.byType(Image)).image,
          tester.element(find.byType(Image)),
        ),
      );
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 1);
      await tester.runAsync(() => refreshTargetIcons([src]));
      await tester.pump();
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(find.byType(Image)).image,
          tester.element(find.byType(Image)),
        ),
      );
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a cold group icon stays visible until its first image frame', (
      tester,
    ) async {
      final stream = StreamController<Uint8List>();
      addTearDown(() => unawaited(stream.close()));
      readRemoteIcon = (_) => stream.stream;
      imageCache.clear();
      await _pump(
        tester,
        const SizedBox.square(
          dimension: 32,
          child: CommonTargetIcon(
            src: 'https://example.com/cold-desktop-group.png',
            fallback: GroupMonogram('Proxy'),
          ),
        ),
      );
      expect(find.text('P'), findsOne);
      final size = tester.getSize(find.byType(CommonTargetIcon));
      stream.add(Uint8List.fromList(_onePixelPng));
      await tester.pump();
      final painted =
          find.byType(RawImage).evaluate().isNotEmpty &&
          tester.widget<RawImage>(find.byType(RawImage)).image != null;
      expect(find.text('P'), painted ? findsNothing : findsOne);
      await tester.runAsync(() async {
        await precacheImage(
          tester.widget<Image>(find.byType(Image)).image,
          tester.element(find.byType(Image)),
        );
      });
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(find.text('P'), findsNothing);
      expect(tester.getSize(find.byType(CommonTargetIcon)), size);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('refreshing a loaded group keeps its previous image until the '
        'replacement decodes', (tester) async {
      final stream = StreamController<Uint8List>();
      addTearDown(() => unawaited(stream.close()));
      readRemoteIcon = (_) => stream.stream;
      await _pump(
        tester,
        const CommonTargetIcon(
          src: 'https://example.com/refresh-group.png',
          fallback: GroupMonogram('Refresh'),
        ),
      );
      Future<void> finishDecode() async {
        await tester.runAsync(
          () => precacheImage(
            tester.widget<Image>(find.byType(Image)).image,
            tester.element(find.byType(Image)),
          ),
        );
        await tester.pump();
      }

      stream.add(Uint8List.fromList(_onePixelPng));
      await tester.pump();
      await finishDecode();
      expect(find.text('R'), findsNothing);
      final previous = tester.widget<RawImage>(find.byType(RawImage)).image;
      final replacement = (await tester.runAsync(() => _squarePng(2)))!;
      stream.add(replacement);
      await tester.pump();
      await tester.pump();
      expect(find.text('R'), findsNothing);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, previous);
      await finishDecode();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, 2);
      expect(find.text('R'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a group SVG keeps its fallback through reading and decoding', (
      tester,
    ) async {
      final stream = StreamController<Uint8List>();
      addTearDown(() => unawaited(stream.close()));
      readRemoteIcon = (_) => stream.stream;
      final bytes = Uint8List.fromList(
        utf8.encode(
          '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">'
          '<rect width="32" height="32" fill="#00aa00"/></svg>',
        ),
      );
      const key = ValueKey('group-svg-paint');
      await _pump(
        tester,
        const SizedBox.square(
          dimension: 32,
          child: RepaintBoundary(
            key: key,
            child: CommonTargetIcon(
              src: 'https://example.com/cold-group.svg',
              fallback: GroupMonogram('SVG'),
            ),
          ),
        ),
      );
      expect(find.text('S'), findsOne);
      stream.add(bytes);
      await tester.pump();
      expect(await _hasPaintedIcon(tester, key), isTrue);
      await tester.runAsync(() async {
        final picture = await vg.loadPicture(SvgBytesLoader(bytes), null);
        picture.picture.dispose();
      });
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsOne);
      expect(find.text('S'), findsNothing);
      expect(await _hasPaintedIcon(tester, key), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a generic image keeps its quiet loading state', (
      tester,
    ) async {
      readRemoteIcon = (_) => const Stream.empty();
      await _pump(
        tester,
        const CommonTargetIcon(src: 'https://example.com/generic-missing.png'),
      );
      expect(find.byGlyph(AppGlyphs.photos), findsNothing);
      await tester.pump();
      expect(find.byGlyph(AppGlyphs.photos), findsOne);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('loads at once on a page that sits still', (tester) async {
      const src = 'https://example.com/still.png';
      await _pump(tester, const CommonTargetIcon(src: src));
      await tester.pump();

      expect(reads, [src]);
      expect(find.byType(Image), findsOne);
    });

    testWidgets('loads while the route bringing it in arrives', (tester) async {
      const src = 'https://example.com/pushed.png';
      await tester.pumpWidget(
        TestApp(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                HostPageRoute<void>(
                  builder: (_) => const Center(
                    child: IconTheme(
                      data: IconThemeData(size: 32),
                      child: CommonTargetIcon(src: src),
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(reads, [src]);
      expect(find.byGlyph(AppGlyphs.photos), findsNothing);
      expect(find.byType(Image), findsOne);
      await tester.pumpAndSettle();
    });

    testWidgets('a page pushed again shows a whole set it loaded before '
        'from its first frame', (tester) async {
      readRemoteIcon = (src) {
        reads.add(src);
        return Stream.value(Uint8List.fromList(_onePixelPng));
      };
      final icons = Wrap(
        children: [
          for (var i = 0; i < 340; i++)
            CommonTargetIcon(src: 'https://example.com/set/$i.png'),
        ],
      );
      await _pump(tester, icons);
      await tester.pump();
      await tester.pumpWidget(
        TestApp(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                HostPageRoute<void>(
                  builder: (_) => IconTheme(
                    data: const IconThemeData(size: 32),
                    child: icons,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(Image), findsNWidgets(340));
    });

    testWidgets('an oversized icon decodes at icon size, into the one cache '
        'entry its precache filled', (tester) async {
      final png = (await tester.runAsync(() => _squarePng(512)))!;
      readRemoteIcon = (_) => Stream.value(png);
      const src = 'https://example.com/large.png';
      imageCache.clear();
      await tester.runAsync(() async {
        await precacheTargetIcons([src]);
        await precacheTargetIcons(['https://example.com/another.png']);
      });

      expect(imageCache.currentSize, 1);

      await _pump(tester, const CommonTargetIcon(src: src));
      await tester.pump();

      final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(image.width, (48 * tester.view.devicePixelRatio).ceil());
      expect(imageCache.currentSize, 1);

      final witness = image.clone();
      addTearDown(witness.dispose);
      imageCache.clear();
      await tester.pumpWidget(const SizedBox.shrink());
      expect(witness.debugGetOpenHandleStackTraces(), hasLength(1));
    });

    for (final (kind, src, bytes, rasterizeSvg) in [
      ('a raster icon', 'https://example.com/small.png', _onePixelPng, false),
      ('an svg icon', 'https://example.com/star.svg', _svg, false),
      ('a rasterized svg icon', 'https://example.com/star.svg', _svg, true),
      ('an unreadable icon', 'https://example.com/broken.png', _broken, false),
    ]) {
      testWidgets('$kind keeps the icon size from loading to loaded', (
        tester,
      ) async {
        final load = StreamController<Uint8List>();
        readRemoteIcon = (_) => load.stream;
        await _pump(
          tester,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CommonTargetIcon(
                src: src,
                fallback: const GroupMonogram('p'),
                rasterizeSvg: rasterizeSvg,
              ),
              const Text('name'),
            ],
          ),
        );
        final name = tester.getTopLeft(find.text('name'));
        void expectSteady(String phase) {
          expect(
            tester.getSize(find.byType(CommonTargetIcon)),
            const Size.square(32),
            reason: phase,
          );
          expect(tester.getTopLeft(find.text('name')), name, reason: phase);
        }

        expectSteady('loading');
        load.add(Uint8List.fromList(bytes));
        await tester.pump();
        expectSteady('read, not decoded');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        expectSteady('decoded');
        await load.close();
        await tester.pump();
        expectSteady('loaded');
      });
    }

    testWidgets('keeps the group fallback when a load ends without an image', (
      tester,
    ) async {
      readRemoteIcon = (_) => const Stream.empty();
      await _pump(
        tester,
        const CommonTargetIcon(
          src: 'https://example.com/missing.png',
          fallback: GroupMonogram('proxy'),
        ),
      );

      expect(find.text('P'), findsOne);

      await tester.pump();

      expect(find.text('P'), findsOne);
    });
  });
}

Future<bool> _hasPaintedIcon(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      for (var offset = 3; offset < data.lengthInBytes; offset += 4) {
        if (data.getUint8(offset) != 0) return true;
      }
      return false;
    } finally {
      image.dispose();
    }
  }))!;
}

Future<Uint8List> _squarePng(int size) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    Paint()..color = const Color(0xFF2196F3),
  );
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

final _svg = utf8.encode(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
  '<rect width="24" height="24"/></svg>',
);

final _broken = Uint8List.fromList([1, 2, 3]);

final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
