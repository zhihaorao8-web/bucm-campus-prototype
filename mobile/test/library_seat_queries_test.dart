import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/library_seat_queries.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/design/app_semantic_colors.dart';
import 'package:campus_schedule/ui/common/app_inline_alert.dart';
import 'package:campus_schedule/ui/common/app_key_value_row.dart';
import 'package:campus_schedule/ui/common/app_sheet_header.dart';
import 'package:campus_schedule/domain/library_seat_projection.dart';
import 'package:campus_schedule/domain/library_seats.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:campus_schedule/ui/library/library_floor_overview.dart';
import 'package:campus_schedule/ui/library/library_reservation_sheets.dart';
import 'package:campus_schedule/ui/library/library_query_skeleton.dart';
import 'package:campus_schedule/ui/library/library_seat_bookings.dart';
import 'package:campus_schedule/ui/library/library_seat_map.dart';
import 'package:campus_schedule/ui/library/library_seat_query_page.dart';
import 'package:campus_schedule/ui/library/library_seat_time.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart' show MiuixPressable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_schedule_repository.dart';
import 'support/campus_login_webview.dart';
import 'support/memory_appearance.dart';

class _LibraryHeadlessPlatform extends InAppWebViewPlatform {
  final views = <_LibraryHeadlessView>[];

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    final view = _LibraryHeadlessView(params);
    views.add(view);
    return view;
  }
}

class _LibraryHeadlessView extends PlatformHeadlessInAppWebView {
  _LibraryHeadlessView(super.params) : super.implementation();

  static const areas = '{"status":"ok","rows":[]}';
  final controller = CampusLoginTestController()
    ..executeAsync = (_, _) => areas;
  int disposals = 0;

  @override
  Future<void> run() async {
    params.onLoadStop?.call(
      params.controllerFromPlatform!(controller),
      params.initialUrlRequest?.url,
    );
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

_LibraryHeadlessPlatform _stubLibraryHeadlessView() {
  final previous = InAppWebViewPlatform.instance ?? CampusLoginTestPlatform();
  final platform = _LibraryHeadlessPlatform();
  InAppWebViewPlatform.instance = platform;
  addTearDown(() => InAppWebViewPlatform.instance = previous);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const assets = [LibrarySeatPolicy.readAsset, LibrarySeatPolicy.writeAsset];
  for (final asset in assets) {
    rootBundle.evict(asset);
  }
  messenger.setMockMessageHandler('flutter/assets', (message) async {
    final asset = utf8.decode(
      message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes),
    );
    return assets.contains(asset)
        ? ByteData.sublistView(
            utf8.encode('__LIBRARY_SEAT_COMMAND__; __LIBRARY_SEAT_CONFIG__;'),
          )
        : null;
  });
  addTearDown(() {
    messenger.setMockMessageHandler('flutter/assets', null);
    for (final asset in assets) {
      rootBundle.evict(asset);
    }
  });
  return platform;
}

LibrarySeat seat({
  String id = '1',
  String label = '合成座位',
  bool viewOnly = false,
  bool open = true,
  List<LibraryHours> hours = const [(510, 1320)],
  List<LibraryInterval> reservations = const [],
  LibrarySeatRule? rule,
  double? x,
  double? y,
}) => LibrarySeat(
  id: id,
  label: label,
  open: open,
  viewOnly: viewOnly,
  hours: hours,
  reservations: reservations,
  rule: rule,
  x: x,
  y: y,
);

class FakeLibrarySeatReader extends LibrarySeatReader {
  final pending = <Completer<List<LibrarySeat>>>[];
  final List<LibraryArea> areaList = const [
    LibraryArea('32', '二层北区', '二层'),
    LibraryArea('33', '三层南区', '三层'),
  ];

  Future<List<LibraryArea>> Function()? onAreas;
  Future<List<LibrarySeat>> Function(String area, DateTime date)? onSeats;
  Future<LibraryBookingPage> Function(DateTime begin, DateTime end, int page)?
  onBookings;
  Future<LibraryWriteResult> Function(
    String seatId,
    DateTime date,
    int startMinutes,
    int endMinutes,
  )?
  onReserve;
  int reserveCalls = 0;
  int seatReads = 0, bookingReads = 0;
  Future<LibraryWriteResult> Function(LibraryBooking)? onCancelBooking;
  int cancelCalls = 0;
  Future<LibraryReuseResult> Function()? onReuseSession;
  int reuseCalls = 0;
  int resetCount = 0;
  Completer<void>? pendingReset;

  @override
  Future<LibraryReuseResult> tryReuseCampusSession() {
    reuseCalls++;
    if (onReuseSession != null) return onReuseSession!();
    return Future.value(LibraryReuseResult.authentication);
  }

  @override
  Future<List<LibraryArea>> areas() {
    if (onAreas != null) return onAreas!();
    return Future.value(areaList);
  }

  @override
  Future<List<LibrarySeat>> seats(String area, DateTime date) {
    seatReads++;
    if (onSeats != null) return onSeats!(area, date);
    final next = Completer<List<LibrarySeat>>();
    pending.add(next);
    return next.future;
  }

  @override
  Future<LibraryBookingPage> bookings(DateTime begin, DateTime end, int page) {
    bookingReads++;
    if (onBookings != null) return onBookings!(begin, end, page);
    return Future.value(LibraryBookingPage(const [], false, page: page));
  }

  @override
  Future<LibraryWriteResult> reserve({
    required String seatId,
    required DateTime date,
    required int startMinutes,
    required int endMinutes,
  }) {
    reserveCalls++;
    if (onReserve != null) {
      return onReserve!(seatId, date, startMinutes, endMinutes);
    }
    return Future.value(const LibraryWriteResult(LibraryWriteStatus.ok));
  }

  @override
  Future<LibraryWriteResult> cancelBooking(
    LibraryBooking booking,
    DateTime begin,
    DateTime end,
    int page,
  ) {
    cancelCalls++;
    return onCancelBooking!(booking);
  }

  @override
  Future<void> reset() async {
    resetCount++;
    if (pendingReset != null) await pendingReset!.future;
  }
}

const cancellationFixture = LibraryBooking(
  '8002',
  '合成区域',
  'N002',
  '2099-10-10 09:00',
  '2099-10-10 12:00',
  2,
);

Widget wrapLibraryPage(
  LibrarySeatReader reader, {
  Key? pageKey,
  DateTime Function()? now,
  Future<bool> Function(BuildContext context, String reason)? loginOpener,
  WidgetBuilder? officialPageBuilder,
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
  bool disableAnimations = false,
  AppearanceSettings settings = const AppearanceSettings(),
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(settings),
    ),
    currentAppearanceProvider.overrideWithValue(settings),
  ],
  child: MaterialApp(
    theme: appTheme(
      dark ? Brightness.dark : Brightness.light,
      settings: settings,
    ),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        highContrast: highContrast,
        disableAnimations: disableAnimations,
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: LibrarySeatQueryPage(
      key: pageKey,
      reader: reader,
      now: now,
      loginOpener: loginOpener,
      officialPageBuilder: officialPageBuilder,
    ),
  ),
);

void _pauseAppLifecycle(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
}

void _resumeAppLifecycle(WidgetTester tester) {
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

Widget wrapEmbeddedLibraryPage(
  LibrarySeatReader reader, {
  required ValueNotifier<bool> active,
  DateTime Function()? now,
  Future<bool> Function(BuildContext context, String reason)? loginOpener,
  WidgetBuilder? officialPageBuilder,
  AppearanceSettings settings = const AppearanceSettings(),
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(settings),
    ),
    currentAppearanceProvider.overrideWithValue(settings),
  ],
  child: MaterialApp(
    theme: appTheme(Brightness.light, settings: settings),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MiuixThemeBridge(child: child!),
    home: Scaffold(
      body: ValueListenableBuilder<bool>(
        valueListenable: active,
        builder: (_, isActive, _) => LibrarySeatQueryPage(
          reader: reader,
          embedded: true,
          active: isActive,
          now: now,
          loginOpener: loginOpener,
          officialPageBuilder: officialPageBuilder,
        ),
      ),
    ),
  ),
);

Future<void> reveal(
  WidgetTester tester,
  Finder target, {
  double delta = 180,
}) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      delta,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> enterLibraryArea(
  WidgetTester tester, {
  String floor = '二层',
  String zoneKey = 'library-zone-north',
}) async {
  await reveal(tester, find.byKey(ValueKey('library-floor-card-$floor')));
  await tester.tap(find.byKey(ValueKey('library-floor-card-$floor')));
  await tester.pumpAndSettle();
  await reveal(tester, find.byKey(ValueKey(zoneKey)));
  await tester.tap(find.byKey(ValueKey(zoneKey)));
  await tester.pumpAndSettle();
}

void expectLibraryLiquidSurface(
  WidgetTester tester, {
  required Finder surfaceRoot,
  required Key blurKey,
  required double expectedRadius,
  required bool expectedLiquid,
  required List<Finder> foregroundFinders,
  double? maxWidth,
  double? expectedWidth,
  String? reason,
}) {
  expect(surfaceRoot, findsOneWidget, reason: reason);
  final rootWidget = surfaceRoot.evaluate().single.widget;
  final acrylicFinder = rootWidget is AcrylicSurface
      ? surfaceRoot
      : find.descendant(of: surfaceRoot, matching: find.byType(AcrylicSurface));
  expect(acrylicFinder, findsOneWidget, reason: reason);
  final acrylic = tester.widget<AcrylicSurface>(acrylicFinder);
  expect(acrylic.liquidGlass, isTrue, reason: reason);
  expect(acrylic.radius, expectedRadius, reason: reason);
  expect(acrylic.blurKey, blurKey, reason: reason);
  expect(acrylic.edgeDepth, AppLiquidGlass.focusEdgeDepth, reason: reason);
  expect(acrylic.refraction, AppLiquidGlass.focusRefraction, reason: reason);

  final acrylicSize = tester.getSize(acrylicFinder);
  expect(acrylicSize.width.isFinite, isTrue, reason: reason);
  expect(acrylicSize.height.isFinite, isTrue, reason: reason);
  expect(acrylicSize.width, greaterThan(0), reason: reason);
  expect(acrylicSize.height, greaterThan(0), reason: reason);
  if (maxWidth != null) {
    expect(
      acrylicSize.width,
      lessThanOrEqualTo(maxWidth + 0.1),
      reason: reason,
    );
  }
  if (expectedWidth != null) {
    expect(acrylicSize.width, closeTo(expectedWidth, 0.1), reason: reason);
  }

  final backdropFinder = find.descendant(
    of: acrylicFinder,
    matching: find.byType(BackdropFilter),
  );
  expect(backdropFinder, findsOneWidget, reason: reason);
  final blurFinder = find.descendant(
    of: acrylicFinder,
    matching: find.byKey(blurKey),
  );
  expect(blurFinder, findsOneWidget, reason: reason);
  expect(
    tester.widget<BackdropFilter>(blurFinder).enabled,
    expectedLiquid,
    reason: reason,
  );

  final glassFinder = find.descendant(
    of: acrylicFinder,
    matching: find.byType(LiquidGlassSurface),
  );
  if (expectedLiquid) {
    expect(glassFinder, findsOneWidget, reason: reason);
    final glass = tester.widget<LiquidGlassSurface>(glassFinder);
    expect(glass.radius, expectedRadius, reason: reason);
    expect(glass.blur, AppSurface.focusBlur, reason: reason);
    expect(glass.edgeDepth, AppLiquidGlass.focusEdgeDepth, reason: reason);
    expect(glass.refraction, AppLiquidGlass.focusRefraction, reason: reason);
    expect(glass.blurKey, blurKey, reason: reason);

    final glassSize = tester.getSize(glassFinder);
    expect(glassSize.width.isFinite, isTrue, reason: reason);
    expect(glassSize.height.isFinite, isTrue, reason: reason);
    expect(glassSize.width, closeTo(acrylicSize.width, 0.1), reason: reason);
    expect(glassSize.height, closeTo(acrylicSize.height, 0.1), reason: reason);

    final stack = tester.widget<Stack>(
      find.ancestor(of: glassFinder, matching: find.byType(Stack)).first,
    );
    expect(stack.children.length, 2, reason: reason);
    expect(stack.children.first, isA<Positioned>(), reason: reason);
    expect(stack.children.last, isA<DecoratedBox>(), reason: reason);

    for (final fg in foregroundFinders) {
      expect(
        find.descendant(of: acrylicFinder, matching: fg),
        findsAtLeastNWidgets(1),
        reason: reason,
      );
      expect(
        find.descendant(of: glassFinder, matching: fg),
        findsNothing,
        reason: reason,
      );
      expect(
        find.descendant(of: blurFinder, matching: fg),
        findsNothing,
        reason: reason,
      );
    }
  } else {
    expect(glassFinder, findsNothing, reason: reason);
    for (final fg in foregroundFinders) {
      expect(
        find.descendant(of: acrylicFinder, matching: fg),
        findsAtLeastNWidgets(1),
        reason: reason,
      );
    }
  }
}

Finder get _floorMapPaint => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is LibrarySeatMapPainter,
);

LibrarySeatMapPainter _floorMapPainter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_floorMapPaint).painter!
        as LibrarySeatMapPainter;

List<Invocation> _floorMapPaintCalls(WidgetTester tester) {
  final canvas = TestRecordingCanvas();
  _floorMapPainter(tester).paint(canvas, tester.getSize(_floorMapPaint));
  return [for (final call in canvas.invocations) call.invocation];
}

List<Offset> _paintedFloorMapLabels(WidgetTester tester) {
  final labels = <Offset>[];
  Offset? center;
  for (final call in _floorMapPaintCalls(tester)) {
    if (call.memberName == #translate) {
      center = Offset(
        call.positionalArguments[0] as double,
        call.positionalArguments[1] as double,
      );
    } else if (call.memberName == #drawParagraph) {
      labels.add(center!);
    }
  }
  return labels;
}

Rect _floorMapSeatRect(WidgetTester tester, String label) =>
    _floorMapPainter(tester)
        .semanticsBuilder(tester.getSize(_floorMapPaint))
        .singleWhere((node) => node.properties.label!.startsWith('$label，'))
        .rect;

Future<void> _tapFloorMapSeat(WidgetTester tester, String label) async {
  await reveal(tester, _floorMapPaint);
  final rect = _floorMapSeatRect(tester, label);
  final point = tester
      .renderObject<RenderBox>(_floorMapPaint)
      .localToGlobal(rect.center);
  final viewport = find.byKey(const ValueKey('library-floor-map-viewport'));
  expect(tester.getRect(viewport).contains(point), isTrue);
  await tester.tapAt(point);
}

Widget _wrapSeatMap(
  LibrarySeatFloorMap map, {
  bool disableAnimations = false,
  double width = 340,
  Brightness brightness = Brightness.light,
  bool highContrast = false,
  double textScale = 1.0,
}) => ProviderScope(
  overrides: [
    currentAppearanceProvider.overrideWithValue(const AppearanceSettings()),
  ],
  child: MaterialApp(
    theme: appTheme(brightness),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: disableAnimations,
        highContrast: highContrast,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: map),
      ),
    ),
  ),
);

Rect? _seatDrawBounds(Invocation call) => switch (call.memberName) {
  #drawRRect || #drawDRRect => (call.positionalArguments[0] as RRect).outerRect,
  #drawRect || #drawOval || #drawArc => call.positionalArguments[0] as Rect,
  #drawCircle => Rect.fromCircle(
    center: call.positionalArguments[0] as Offset,
    radius: call.positionalArguments[1] as double,
  ),
  #drawLine => Rect.fromPoints(
    call.positionalArguments[0] as Offset,
    call.positionalArguments[1] as Offset,
  ).inflate(0.01),
  #drawPath => (call.positionalArguments[0] as Path).getBounds(),
  _ => null,
};

/// Color-free geometry signature and label bounds inside [seatRect] (ignores Paint).
({String sig, List<Invocation> calls, List<Rect> labels}) _seatCanvasSnapshot(
  WidgetTester tester,
  Rect seatRect,
) {
  String fmt(Object? arg) => switch (arg) {
    double v => v.toStringAsFixed(2),
    Offset o => '${o.dx.toStringAsFixed(2)},${o.dy.toStringAsFixed(2)}',
    Rect r => '${fmt(r.topLeft)}-${fmt(r.bottomRight)}',
    RRect r => '${fmt(r.outerRect)}:${fmt(r.tlRadiusX)}',
    Path p => fmt(p.getBounds()),
    _ => '',
  };
  final target = seatRect.inflate(0.25), labelTarget = seatRect.inflate(0.5);
  final calls = <Invocation>[], tokens = <String>[], labels = <Rect>[];
  Offset? origin;
  var scale = 1.0;
  for (final call in _floorMapPaintCalls(tester)) {
    switch (call.memberName) {
      case #save:
        origin = null;
        scale = 1.0;
      case #translate:
        origin = Offset(
          call.positionalArguments[0] as double,
          call.positionalArguments[1] as double,
        );
      case #scale:
        scale = call.positionalArguments[0] as double;
      case #drawParagraph when origin != null && labelTarget.contains(origin):
        final offset = call.positionalArguments[1] as Offset;
        labels.add(
          Rect.fromCenter(
            center: origin,
            width: offset.dx.abs() * 2 * scale,
            height: offset.dy.abs() * 2 * scale,
          ),
        );
      default:
        final bounds = _seatDrawBounds(call);
        if (bounds == null || !target.contains(bounds.center)) continue;
        calls.add(call);
        tokens.add(
          '${call.memberName}(${[for (final a in call.positionalArguments)
            if (a is! Paint) fmt(a)].join(',')})',
        );
    }
  }
  return (sig: tokens.join('|'), calls: calls, labels: labels);
}

void main() {
  testWidgets('no rule facts hides the heading but keeps check-in risk', (
    tester,
  ) async {
    await tester.pumpWidget(wrapLibraryPage(FakeLibrarySeatReader()));
    await tester.pumpAndSettle();
    final result = showLibraryConfirmReservationSheet(
      tester.element(find.byType(LibrarySeatQueryPage)),
      seat: seat(hours: const []),
      areaLabel: '二层北区',
      date: DateTime(2026, 10, 10),
      start: const TimeOfDay(hour: 9, minute: 0),
      end: const TimeOfDay(hour: 10, minute: 0),
      ruleLines: const [],
      blockingReason: null,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('适用规则'), findsNothing);
    expect(find.text('须按校方规定签到，逾期按校方规则记违约'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭预约核对'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });

  testWidgets(
    'idle and background reclaim the headless reader and allow reopen',
    (tester) async {
      final platform = _stubLibraryHeadlessView();
      final reader = LibrarySeatReader();
      addTearDown(reader.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await reader.areas(), isEmpty);
      final initial = platform.views.single;
      const lastSecond = Duration(seconds: 1);
      await tester.pump(LibrarySeatPolicy.idleViewTimeout - lastSecond);
      expect(initial.disposals, 0);
      expect(await reader.areas(), isEmpty);
      await tester.pump(lastSecond);
      expect(platform.views, hasLength(1));
      expect(initial.disposals, 0);
      await tester.pump(LibrarySeatPolicy.idleViewTimeout);
      expect(initial.disposals, 1);

      expect(await reader.areas(), isEmpty);
      expect(platform.views, hasLength(2));
      final next = platform.views.last;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(next.disposals, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await reader.areas(), isEmpty);
      expect(platform.views, hasLength(3));
      await reader.reset();
      expect(platform.views.map((view) => view.disposals), everyElement(1));
    },
  );

  testWidgets(
    'memory pressure waits for concurrent read and write completion',
    (tester) async {
      final platform = _stubLibraryHeadlessView();
      final reader = LibrarySeatReader();
      addTearDown(reader.reset);
      await reader.areas();
      final view = platform.views.single;
      final readReply = Completer<String>();
      final writeReply = Completer<String>();
      view.controller.executeAsync = (body, _) =>
          body.contains('"action":"reserve"')
          ? writeReply.future
          : readReply.future;
      final read = reader.areas();
      final write = reader.reserve(
        seatId: 'synthetic-seat',
        date: DateTime(2026, 10, 10),
        startMinutes: 540,
        endMinutes: 600,
      );
      await tester.pump();
      expect(view.controller.asyncCalls, hasLength(3));
      tester.binding.handleMemoryPressure();
      expect(view.disposals, 0);
      readReply.complete(_LibraryHeadlessView.areas);
      expect(await read, isEmpty);
      expect(view.disposals, 0);
      writeReply.complete('{"status":"ok","bookingId":"synthetic-booking"}');
      expect((await write).bookingId, 'synthetic-booking');
      expect(view.disposals, 1);
      expect(await reader.areas(), isEmpty);
      expect(platform.views.last.controller.asyncCalls, hasLength(1));
      await reader.reset();
    },
  );

  testWidgets('school session change discards the reader and its late result', (
    tester,
  ) async {
    final platform = _stubLibraryHeadlessView();
    final reader = LibrarySeatReader();
    addTearDown(reader.reset);
    await reader.areas();
    final initial = platform.views.single;
    final response = Completer<String>();
    initial.controller.executeAsync = (_, _) => response.future;
    final read = reader.areas();
    final stale = expectLater(read, throwsA(LibraryReadFailure.unavailable));
    await tester.pump();
    // Publish the same epoch notification as sign-out, without touching storage.
    invalidateSchoolSession();
    expect(initial.disposals, 1);
    expect(await reader.areas(), isEmpty);
    final current = platform.views.last;
    tester.binding.handleMemoryPressure();
    expect(current.disposals, 1);
    expect(await reader.areas(), isEmpty);
    final reopened = platform.views.last;
    response.complete(_LibraryHeadlessView.areas);
    await stale;
    expect(reopened.disposals, 0);
    await reader.reset();
  });

  testWidgets('floor map caches layout across pinch, label and seat updates', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < 48; i++)
        (
          seat(id: '$i', label: 'S$i', x: i % 24 * 3.8, y: 50 + i ~/ 24 * 7.0),
          LibrarySeatStatus.available,
        ),
    ];
    Future<void> show({
      double width = 340,
      String? selected,
      bool filter = false,
    }) => tester.pumpWidget(
      _wrapSeatMap(
        LibrarySeatFloorMap(
          allSeats: items,
          visibleSeats: filter ? items.take(1).toList() : [...items],
          selectedSeatId: selected,
          busy: false,
          onSelectSeat: (_) {},
          onInspectPartial: (_) {},
          onUnavailableTap: (_, _) {},
        ),
        width: width,
      ),
    );

    await show();
    final painter = _floorMapPainter(tester);
    final layout = painter.layout;
    expect(_paintedFloorMapLabels(tester), isEmpty);

    final viewer = find.byKey(const ValueKey('library-floor-map-viewer'));
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    bool enabled(String control) =>
        tester
            .widget<IconButton>(
              find.byKey(ValueKey('library-map-zoom-$control')),
            )
            .onPressed !=
        null;
    expect(enabled('in'), isTrue);
    expect(enabled('out'), isFalse);
    expect(enabled('fit'), isFalse);

    final focalPoint = tester.getCenter(viewer);
    final left = await tester.startGesture(focalPoint - const Offset(12, 0));
    final right = await tester.startGesture(focalPoint + const Offset(12, 0));
    final pinchScales = <double>{};
    for (var i = 1; i <= 5; i++) {
      await left.moveTo(focalPoint - Offset(12 + i * 7, 0));
      await right.moveTo(focalPoint + Offset(12 + i * 7, 0));
      await tester.pump();
      final scale = controller.value.getMaxScaleOnAxis();
      if (scale <= 1.05) continue;
      expect(find.text('平面分布 · 缩放 ${(scale * 100).round()}%'), findsOneWidget);
      expect(_floorMapPainter(tester), same(painter));
      expect(_floorMapPainter(tester).layout, same(layout));
      pinchScales.add(scale);
    }
    expect(pinchScales.length, greaterThanOrEqualTo(3));
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(_paintedFloorMapLabels(tester), isNotEmpty);
    expect(enabled('out'), isTrue);
    expect(enabled('fit'), isTrue);

    // Around the exact label threshold, a small reverse motion keeps its label.
    final threshold = 12.5 / layout.medianNodeWidth;
    void scaleTo(double scale) {
      controller.value = Matrix4.diagonal3Values(scale, scale, 1);
    }

    scaleTo(threshold + 0.01);
    await tester.pump();
    final labels = _paintedFloorMapLabels(tester);
    expect(labels, isNotEmpty);
    scaleTo(threshold - 0.02);
    await tester.pump();
    expect(_paintedFloorMapLabels(tester), labels);
    scaleTo(threshold - 0.06);
    await tester.pump();
    expect(_paintedFloorMapLabels(tester), isEmpty);
    expect(_floorMapPainter(tester), same(painter));

    scaleTo(6);
    await tester.pump();
    expect(find.text('平面分布 · 缩放 600%'), findsOneWidget);
    expect(enabled('in'), isFalse);
    await tester.tap(find.byKey(const ValueKey('library-map-zoom-out')));
    await tester.pumpAndSettle();
    expect(find.text('平面分布 · 缩放 400%'), findsOneWidget);
    expect(enabled('in'), isTrue);
    await tester.tap(find.byKey(const ValueKey('library-map-zoom-fit')));
    await tester.pumpAndSettle();
    expect(find.text('平面分布'), findsOneWidget);
    expect(enabled('out'), isFalse);
    expect(enabled('fit'), isFalse);
    expect(controller.value, Matrix4.identity());
    expect(_floorMapPainter(tester).layout, same(layout));

    await show(selected: '0');
    expect(_floorMapPainter(tester).layout, same(layout));
    await show(selected: '0', filter: true);
    expect(_floorMapPainter(tester).layout, same(layout));

    // The inputs use the same list instance. A changed coordinate must still
    // invalidate the cached snapshot.
    items[0] = (seat(id: '0', label: 'S0', x: 1, y: 50), items[0].$2);
    await show();
    final editedLayout = _floorMapPainter(tester).layout;
    expect(editedLayout, isNot(same(layout)));
    expect(editedLayout.positions, isNot(layout.positions));

    await show(width: 310);
    expect(_floorMapPainter(tester).layout, isNot(same(editedLayout)));
    expect(
      _floorMapPainter(tester).layout.canvasWidth,
      lessThan(layout.canvasWidth),
    );
  });

  testWidgets('transformed floor map taps and semantics share seat bounds', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final items = [
      for (var i = 0; i <= 5; i++)
        (
          seat(id: '$i', label: 'S$i', x: 20 + i * 12.0, y: 50),
          switch (i) {
            2 => LibrarySeatStatus.partial,
            3 => LibrarySeatStatus.occupied,
            4 => LibrarySeatStatus.closed,
            _ => LibrarySeatStatus.available,
          },
        ),
    ];
    final actions = <String>[];
    Future<void> show({bool busy = false, String? selected}) =>
        tester.pumpWidget(
          _wrapSeatMap(
            LibrarySeatFloorMap(
              allSeats: items,
              visibleSeats: [...items.take(4), items.last],
              selectedSeatId: selected,
              busy: busy,
              onSelectSeat: (seat) => actions.add('select ${seat.id}'),
              onInspectPartial: (seat) => actions.add('inspect ${seat.id}'),
              onUnavailableTap: (seat, status) =>
                  actions.add('${status.name} ${seat.id}'),
            ),
            brightness: Brightness.dark,
          ),
        );

    await show(selected: '1');
    final layout = _floorMapPainter(tester).layout;
    await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
    await tester.pumpAndSettle();
    final viewer = find.byKey(const ValueKey('library-floor-map-viewer'));
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final zoomTransform = controller.value.clone();

    final pan = await tester.startGesture(tester.getCenter(viewer));
    await pan.moveBy(const Offset(-24, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await pan.moveBy(const Offset(-8, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await pan.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), 1.5);
    expect(
      controller.value.getTranslation().x,
      lessThan(zoomTransform.getTranslation().x),
    );
    expect(actions, isEmpty);

    final viewport = tester.getRect(viewer);
    Future<void> tapIndex(int index) async {
      final point = tester
          .renderObject<RenderBox>(_floorMapPaint)
          .localToGlobal(layout.positions[index]);
      expect(viewport.contains(point), isTrue);
      await tester.tapAt(point);
      await tester.pump();
    }

    for (var i = 1; i <= 4; i++) {
      await tapIndex(i);
    }
    expect(actions, ['select 1', 'inspect 2', 'occupied 3']);

    final available = find.semantics.byLabel('S1，空闲');
    final partial = find.semantics.byLabel('S2，半空闲');
    final occupied = find.semantics.byLabel('S3，使用中');
    final hidden = find.semantics.byLabel('S4，不开放');
    expect(
      available.evaluate().single,
      matchesSemantics(
        label: 'S1，空闲',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
        textDirection: TextDirection.ltr,
      ),
    );
    expect(hidden.evaluate(), isEmpty);
    tester.semantics.tap(available);
    tester.semantics.tap(partial);
    tester.semantics.tap(occupied);
    expect(actions, [
      'select 1',
      'inspect 2',
      'occupied 3',
      'select 1',
      'inspect 2',
      'occupied 3',
    ]);

    actions.clear();
    await show(busy: true);
    expect(_floorMapPainter(tester).layout, same(layout));
    for (var i = 1; i <= 4; i++) {
      await tapIndex(i);
    }
    expect(actions, isEmpty);
    expect(
      available.evaluate().single,
      matchesSemantics(
        label: 'S1，空闲',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: false,
        isEnabled: false,
        hasEnabledState: true,
        textDirection: TextDirection.ltr,
      ),
    );
    expect(hidden.evaluate(), isEmpty);

    await show();
    Focus.of(tester.element(_floorMapPaint)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(actions, ['select 0', 'inspect 2', 'select 1']);
    semantics.dispose();
  });

  test(
    'projection counts adjacent bookings and preserves booking section order',
    () {
      final from = DateTime.utc(2026, 1, 5, 2);
      final mid = from.add(const Duration(minutes: 30));
      final until = mid.add(const Duration(minutes: 30));
      final partial = seat(id: 'p', reservations: [(mid, until)]);
      final full = seat(id: 'f', reservations: [(from, mid), (mid, until)]);
      final list = LibrarySeatListProjection(
        seats: [full, partial],
        date: DateTime(2026, 1, 5),
        startMinutes: 600,
        endMinutes: 660,
        selectedId: 'p',
      );
      expect(
        [list.available, list.partial, list.occupied, list.inactive],
        [0, 1, 1, 0],
      );
      expect(list.selectedStatus, isNull);
      expect(() => list.entries.clear(), throwsUnsupportedError);
      LibraryBooking booking(String id, int? status) => LibraryBooking(
        id,
        'room',
        'seat',
        '2026-01-05 10:00',
        '2026-01-05 11:00',
        status,
      );
      final active = booking('1', 4),
          ended = booking('2', 128),
          pending = booking('3', 2),
          unknown = booking('4', null);
      final rows = partitionLibraryBookings([
        ended,
        active,
        unknown,
        pending,
      ], from);
      expect(rows.focus, [active, pending]);
      expect(rows.history, [ended, unknown]);
    },
  );

  test(
    'library windows merge, clip school-day bookings and retain qualifying gaps',
    () {
      final date = DateTime(2026, 1, 5);
      expect(
        normalizeLibraryHours([(810, 900), (600, 750), (750, 800), (10, 5)]),
        [(600, 800), (810, 900)],
      );
      expect(normalizeLibraryHours([(4, 4)]), [(510, 1320)]);
      final busy = seat(
        reservations: [
          (DateTime.utc(2026, 1, 4, 15), DateTime.utc(2026, 1, 5, 2, 30)),
          (DateTime.utc(2026, 1, 5, 2, 20), DateTime.utc(2026, 1, 5, 3)),
          (DateTime.utc(2026, 1, 5, 7), DateTime.utc(2026, 1, 6)),
        ],
      );
      expect(libraryMinutesOnDate(DateTime.utc(2026, 1, 4, 15), date), -60);
      final booked = libraryBookedIntervalsOnDate(busy, date, 600, 960);
      expect(booked, [(600, 660), (900, 960)]);
      expect(
        libraryFreeGapsOnDate(
          [(600, 680), (720, 960)],
          booked,
          minDuration: 30,
        ),
        [(720, 900)],
      );
    },
  );
  test('floor grouping retains order and leaves duplicate slots unmapped', () {
    const north = LibraryArea('1', '二层北区', '二层'),
        duplicate = LibraryArea('2', '北区', '二层'),
        west = LibraryArea('3', '西A', '三层');
    final groups = groupLibraryFloors([north, west, duplicate]);
    expect(groups.map((g) => g.floor), ['二层', '三层']);
    expect(classifyLibraryFloor('二层', [north]), LibraryFloorKind.floor2);
    expect(groups.last.kind, LibraryFloorKind.standard3to5);
    final zones = resolveFloorZones(groups.first);
    expect(zones.mapped, {LibraryZoneSlot.north: north});
    expect(zones.unmapped, [duplicate]);
  });
  test('seat projection keeps selection independent of search and filter', () {
    final a = seat(label: 'A01'),
        b = seat(id: '2', label: 'B01', viewOnly: true);
    LibrarySeatListProjection project(
      int? start,
      String selected, {
      LibrarySeatStatus? filter,
    }) => LibrarySeatListProjection(
      seats: [a, b],
      date: DateTime(2026, 1, 5),
      startMinutes: start,
      endMinutes: 660,
      query: ' b0 ',
      selectedId: selected,
      filter: filter,
    );
    final valid = project(600, '1', filter: LibrarySeatStatus.viewOnly);
    expect([valid.total, valid.available, valid.inactive], [2, 1, 1]);
    expect(valid.searchMatches, [(b, LibrarySeatStatus.viewOnly)]);
    expect(valid.selectedSeat, a);
    expect(valid.selectedStatus, LibrarySeatStatus.available);
    for (final start in <int?>[null, 660, 800]) {
      final invalid = project(start, '1');
      expect(invalid.entries, [
        (a, LibrarySeatStatus.closed),
        (b, LibrarySeatStatus.viewOnly),
      ]);
      expect(invalid.selectedSeat, isNull);
    }
    expect(project(600, '2').selectedSeat, isNull);
  });

  test('library time conversion round trips and uses a 24-hour clock', () {
    for (final (minutes, label) in [
      (0, '00:00'),
      (305, '05:05'),
      (1439, '23:59'),
    ]) {
      final time = libraryTimeOfDay(minutes);
      expect(libraryTimeMinutes(time), minutes);
      expect(formatLibraryTime(time), label);
    }
  });
  final androidOnly = TargetPlatformVariant.only(TargetPlatform.android);

  for (final reduced in [false, true]) {
    testWidgets(
      '3B booking section retains scroll keys and fades only when enabled $reduced',
      variant: androidOnly,
      (tester) async {
        final reader = FakeLibrarySeatReader();
        await tester.pumpWidget(
          wrapLibraryPage(reader, disableAnimations: reduced),
        );
        await tester.pumpAndSettle();
        const seats = PageStorageKey('library_seats');
        const bookings = PageStorageKey('library_bookings');
        expect(find.byKey(seats), findsOneWidget);
        await tester.tap(find.text('我的预约'));
        await tester.pump();
        expect(find.byKey(seats), findsNothing);
        expect(find.byKey(bookings), findsOneWidget);
        final fade = find
            .ancestor(
              of: find.byType(LibraryBookingsControlsCard),
              matching: find.byType(FadeTransition),
            )
            .first;
        if (!reduced) await tester.pump(const Duration(milliseconds: 60));
        expect(
          tester.widget<FadeTransition>(fade).opacity.value,
          reduced ? equals(1) : inExclusiveRange(0, 1),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
        expect(reader.bookingReads, 1);
        await tester.tap(find.text('选座'));
        await tester.pumpAndSettle();
        expect(find.byKey(seats), findsOneWidget);
        expect(find.byKey(bookings), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      '3B day slider and seat summary respect reduced motion $reduced',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final reader = FakeLibrarySeatReader()
          ..onSeats = (_, _) async => [
            seat(id: '1', label: 'N001'),
            seat(id: '2', label: 'N002'),
          ];
        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 9),
            disableAnimations: reduced,
          ),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);
        final indicator = find.byKey(const ValueKey('library-day-indicator'));
        await reveal(tester, indicator);
        final start = tester.getCenter(indicator).dx;
        final end = tester.getCenter(find.text('明天')).dx;
        expect(tester.getSize(indicator).height, greaterThanOrEqualTo(48));
        expect(start, lessThan(end));
        await tester.tap(find.text('明天'));
        await tester.pump();
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 40));
          expect(tester.getCenter(indicator).dx, inExclusiveRange(start, end));
          await tester.pumpAndSettle();
        }
        expect(tester.getCenter(indicator).dx, closeTo(end, 1));
        await reveal(tester, find.text('N001'));
        await tester.tap(find.text('N001'));
        await tester.pumpAndSettle();
        final capsule = find.byKey(const ValueKey('library-selected-capsule'));
        final shell = tester.element(capsule);
        final action = tester.element(find.text('核对预约'));
        await reveal(tester, find.text('N002'));
        await tester.tap(find.text('N002'));
        await tester.pump();
        expect(tester.element(capsule), same(shell));
        expect(tester.element(find.text('核对预约')), same(action));
        Finder summary(String label) =>
            find.descendant(of: capsule, matching: find.textContaining(label));
        expect(summary('N002'), findsOneWidget);
        expect(summary('N001'), reduced ? findsNothing : findsOneWidget);
        await tester.pump(const Duration(milliseconds: 161));
        await tester.pump();
        expect(summary('N001'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('3B map zoom, interrupt and fit reduced motion $reduced', (
      tester,
    ) async {
      final items = [
        (
          seat(id: '1', label: 'N001', x: 10, y: 10),
          LibrarySeatStatus.available,
        ),
        (
          seat(id: '2', label: 'N002', x: 80, y: 70),
          LibrarySeatStatus.available,
        ),
      ];
      await tester.pumpWidget(
        _wrapSeatMap(
          LibrarySeatFloorMap(
            allSeats: items,
            visibleSeats: items,
            selectedSeatId: null,
            busy: false,
            onSelectSeat: (_) {},
            onInspectPartial: (_) {},
            onUnavailableTap: (_, _) {},
          ),
          disableAnimations: reduced,
        ),
      );
      final viewer = find.byKey(const ValueKey('library-floor-map-viewer'));
      final controller = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      double scale() => controller.value.getMaxScaleOnAxis();
      final zoomIn = find.byKey(const ValueKey('library-map-zoom-in'));
      await tester.tap(zoomIn);
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 55));
        expect(scale(), inExclusiveRange(1, 1.5));
        await tester.pumpAndSettle();
      }
      expect(scale(), 1.5);
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-fit')));
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 55));
        expect(scale(), inExclusiveRange(1, 1.5));
        await tester.pumpAndSettle();
      }
      expect(controller.value, Matrix4.identity());
      if (!reduced) {
        await tester.tap(zoomIn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 55));
        final gesture = await tester.startGesture(tester.getCenter(viewer));
        await gesture.moveBy(const Offset(-32, 0));
        final interrupted = scale();
        await tester.pump(AppMotion.segment);
        expect(scale(), interrupted);
        await gesture.up();
      }
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
    });
  }

  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  setUp(() {
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      return call.method == 'hasReadySaved' ? false : null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'library skeletons announce once, preserve refresh and stop on results (reduced=$reduced)',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final areas = Completer<List<LibraryArea>>();
        final refresh = Completer<List<LibraryArea>>();
        final bookings = Completer<LibraryBookingPage>();
        var areaReads = 0;
        final reader = FakeLibrarySeatReader()
          ..onAreas = (() => ++areaReads == 1 ? areas.future : refresh.future)
          ..onBookings = (_, _, _) => bookings.future;
        final skeleton = find.byType(LibraryQuerySkeleton);
        final summary = find.byType(LibrarySkeletonSummary);
        final progress = find.byType(LinearProgressIndicator);

        Future<void> checkLoading(
          String label, {
          required bool withSummary,
        }) async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(skeleton, findsOneWidget);
          expect(summary, withSummary ? findsOneWidget : findsNothing);
          expect(progress, findsNothing);
          expect(find.bySemanticsLabel(label), findsOneWidget);
          expect(find.textContaining('正在读取'), findsNothing);
          for (final region in [skeleton, if (withSummary) summary]) {
            expect(
              find.descendant(of: region, matching: find.byType(ShaderMask)),
              reduced ? findsNothing : findsWidgets,
            );
          }
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8),
            disableAnimations: reduced,
            highContrast: reduced,
            dark: reduced,
          ),
        );
        await checkLoading('正在加载楼层', withSummary: false);
        areas.complete(reader.areaList);
        await tester.pumpAndSettle();
        final floor = find.byKey(const ValueKey('library-floor-card-二层'));
        expect(skeleton, findsNothing);
        await tester.tap(find.byKey(const ValueKey('library-refresh-button')));
        await tester.pump();
        expect(floor, findsOneWidget);
        expect(progress, findsOneWidget);
        expect(skeleton, findsNothing);
        refresh.complete(reader.areaList);
        await tester.pumpAndSettle();

        await tester.tap(floor);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('library-zone-north')));
        await checkLoading('正在加载座位', withSummary: true);
        reader.pending.single.complete([seat(label: '2N018')]);
        await tester.pumpAndSettle();
        expect(skeleton, findsNothing);
        expect(summary, findsNothing);
        expect(find.text('2N018'), findsOneWidget);

        await tester.tap(find.text('我的预约'));
        await checkLoading('正在加载我的预约', withSummary: true);
        bookings.complete(const LibraryBookingPage([], false, page: 1));
        await tester.pumpAndSettle();
        expect(find.byType(LibraryBookingsEmptyCard), findsOneWidget);
        expect(skeleton, findsNothing);
        expect(summary, findsNothing);
        expect(reader.seatReads, 1);
        expect(reader.bookingReads, 1);
        expect(reader.reserveCalls + reader.cancelCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'one pending cancellation refreshes the same page and blocks a repeated tap',
    () async {
      final reply = Completer<LibraryWriteResult>();
      var listReads = 0;
      final reader = FakeLibrarySeatReader()
        ..onCancelBooking = ((_) => reply.future)
        ..onBookings = ((_, _, page) async => LibraryBookingPage(
          listReads++ == 0 ? [cancellationFixture] : [],
          false,
          page: page,
        ));
      final queries = LibrarySeatQueries(reader);
      addTearDown(queries.dispose);
      final day = DateTime(2099, 10, 10);
      await queries.loadBookings(day, day, 1);
      final confirmation = queries.confirmationFor(cancellationFixture);
      final query = (begin: day, end: day, page: 1);
      final running = queries.cancelBooking(confirmation, query);
      await queries.cancelBooking(confirmation, query);
      reply.complete(const LibraryWriteResult(LibraryWriteStatus.ok));
      await running;
      expect(reader.cancelCalls, 1);
      expect(listReads, 2);
      expect(queries.cancellation?.removed, true);
      expect(queries.bookings?.rows, isEmpty);
    },
  );

  test(
    'lost cancellation response remains uncertain after a refresh and does not re-send',
    () async {
      final reader = FakeLibrarySeatReader()
        ..onCancelBooking = ((_) async => throw StateError('synthetic timeout'))
        ..onBookings = ((_, _, page) async =>
            LibraryBookingPage([cancellationFixture], false, page: page));
      final queries = LibrarySeatQueries(reader);
      addTearDown(queries.dispose);
      final day = DateTime(2099, 10, 10);
      await queries.loadBookings(day, day, 1);
      final query = (begin: day, end: day, page: 1);
      await queries.cancelBooking(
        queries.confirmationFor(cancellationFixture),
        query,
      );
      await queries.cancelBooking(
        queries.confirmationFor(cancellationFixture),
        query,
      );
      expect(reader.cancelCalls, 1);
      expect(queries.cancellation?.status, LibraryWriteStatus.uncertain);
      expect(queries.cancellation?.removed, false);
      expect(queries.bookings?.rows, [cancellationFixture]);
    },
  );

  test(
    'a started reservation never reaches the cancellation transport',
    () async {
      const expired = LibraryBooking(
        '8003',
        '合成区域',
        'N003',
        '2000-10-10 09:00',
        '2000-10-10 12:00',
        2,
      );
      final reader = FakeLibrarySeatReader()
        ..onBookings = ((_, _, page) async =>
            LibraryBookingPage([expired], false, page: page));
      final queries = LibrarySeatQueries(reader);
      addTearDown(queries.dispose);
      final day = DateTime(2000, 10, 10);
      await queries.loadBookings(day, day, 1);
      await queries.cancelBooking(queries.confirmationFor(expired), (
        begin: day,
        end: day,
        page: 1,
      ));
      expect(reader.cancelCalls, 0);
    },
  );

  testWidgets(
    'cancel confirmation shows the target and keeps the booking when dismissed',
    variant: androidOnly,
    (tester) async {
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat()])
        ..onBookings = ((_, _, page) async => LibraryBookingPage(
          [cancellationFixture],
          false,
          page: page,
          totalCount: 1,
        ));
      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2099, 10, 10)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('取消预约'));
      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();
      expect(find.text('确认取消预约'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(QuietSheet),
          matching: find.text('8002'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(QuietSheet),
          matching: find.text('校方确认取消后释放座位'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('保留预约'));
      await tester.pumpAndSettle();
      expect(reader.cancelCalls, 0);
      expect(find.text('确认取消预约'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  final day = DateTime(2026, 10, 10);
  DateTime at(int hour, [int minute = 0]) =>
      DateTime.utc(2026, 10, 10, hour - 8, minute);

  test(
    'seat statuses use the selected time, cover overlaps and exclude view-only seats',
    () {
      expect(seat().statusOn(day, 540, 660), LibrarySeatStatus.available);
      expect(seat().statusOn(day, 480, 660), LibrarySeatStatus.closed);
      expect(
        seat(open: false).statusOn(day, 540, 660),
        LibrarySeatStatus.closed,
      );
      expect(
        seat(viewOnly: true).statusOn(day, 540, 660),
        LibrarySeatStatus.viewOnly,
      );
      expect(
        seat(reservations: [(at(10), at(11))]).statusOn(day, 540, 660),
        LibrarySeatStatus.partial,
      );
      expect(
        seat(
          reservations: [(at(9), at(10)), (at(10), at(11))],
        ).statusOn(day, 540, 660),
        LibrarySeatStatus.occupied,
      );
      expect(
        seat(reservations: [(at(8), at(9))]).statusOn(day, 540, 660),
        LibrarySeatStatus.available,
      );

      final overlaps = seat(
        reservations: [(at(14), at(15)), (at(10, 30), at(11, 30))],
      ).overlappingReservations(day, 600, 960);
      expect(overlaps.map(formatLibraryInterval).toList(), [
        '10:30–11:30',
        '14:00–15:00',
      ]);
      expect(formatClockMinutes(510), '08:30');
    },
  );

  test('booking status bitmasks decode official flags and unknown codes', () {
    expect(libraryBookingStatusLabels(null), isEmpty);
    expect(libraryBookingStatusLabels(4 | 64), ['生效中', '已签到']);
    expect(libraryBookingStatusLabels(2 | 1024), ['待生效', '审核通过']);
    expect(libraryBookingStatusLabels(128 | 16), ['已结束', '违约']);
    expect(libraryBookingStatusLabels(256 | 512 | 2048 | 4096), [
      '待审核',
      '审核未通过',
      '暂离中',
      '已签离',
    ]);
    expect(libraryBookingStatusLabels(32768), ['学校状态码 32768']);
  });

  test(
    'a later selection wins and a reset discards responses for the previous session',
    () async {
      final reader = FakeLibrarySeatReader();
      final controller = LibrarySeatQueries(reader);
      addTearDown(controller.dispose);
      final first = controller.loadSeats('1', day);
      final second = controller.loadSeats('2', day);
      reader.pending[1].complete([]);
      await second;
      reader.pending[0].complete([seat()]);
      await first;
      expect(controller.seats, isEmpty);

      final priorAccount = controller.loadSeats('2', day);
      await controller.clearSession();
      reader.pending[2].complete([seat()]);
      await priorAccount;
      expect(controller.seats, isNull);
      expect(controller.loading, false);
      expect(controller.sessionCleared, true);

      final third = controller.loadAreaSeats(preferredAreaId: '33', date: day);
      await Future<void>.delayed(Duration.zero);
      final fourth = controller.loadAreaSeats(preferredAreaId: '32', date: day);
      reader.pending[4].complete([seat(id: '3201', label: 'A01')]);
      final chosen = await fourth;
      expect(chosen?.id, '32');
      reader.pending[3].complete([seat(id: '3301', label: 'B01')]);
      expect(await third, isNull);
      expect(controller.seats?.single.id, '3201');
      expect(controller.sessionCleared, false);
    },
  );

  test(
    'expiration clears already loaded personal data and stays distinct from query failure',
    () async {
      final reader = FakeLibrarySeatReader();
      final controller = LibrarySeatQueries(reader);
      addTearDown(controller.dispose);
      controller.bookings = const LibraryBookingPage([], false);
      final expired = controller.loadSeats('1', day);
      reader.pending[0].completeError(LibraryReadFailure.login);
      await expired;
      expect(controller.needsLogin, true);
      expect(controller.bookings, isNull);
      final failed = controller.loadSeats('1', day);
      reader.pending[1].completeError(LibraryReadFailure.unavailable);
      await failed;
      expect(controller.needsLogin, false);
      expect(controller.failed, true);
    },
  );

  testWidgets(
    'seat page handles empty areas, empty seats, and seats with no open hours',
    variant: androidOnly,
    (tester) async {
      final emptyAreaReader = FakeLibrarySeatReader()
        ..onAreas = () async => const [];
      await tester.pumpWidget(
        wrapLibraryPage(
          emptyAreaReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 10),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('暂无座位区域'), findsOneWidget);

      final emptySeatReader = FakeLibrarySeatReader()
        ..onSeats = (_, _) async => const [];
      await tester.pumpWidget(
        wrapLibraryPage(
          emptySeatReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 10),
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      expect(find.text('该日期暂无座位'), findsOneWidget);

      final closedDayReader = FakeLibrarySeatReader()
        ..onSeats = (_, _) async => [
          seat(id: '10', label: 'N001', hours: const []),
          seat(id: '11', label: 'N002', viewOnly: true, hours: const []),
        ];
      await tester.pumpWidget(
        wrapLibraryPage(
          closedDayReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 10),
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      expect(find.text('所选日期暂无开放时段。'), findsOneWidget);
      expect(find.text('N001'), findsOneWidget);
      expect(find.text('不开放'), findsOneWidget);
      expect(find.text('N002'), findsOneWidget);
      expect(find.text('仅查看'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'seat page lists all statuses, supports candidate selection and only-available filter',
    variant: androidOnly,
    (tester) async {
      final reader = FakeLibrarySeatReader()
        ..onSeats = (_, _) async => [
          seat(id: '1', label: 'N001'),
          seat(id: '2', label: 'N002', reservations: [(at(10), at(11))]),
          seat(id: '3', label: 'N003', reservations: [(at(8, 30), at(22))]),
          seat(id: '4', label: 'N004', open: false),
          seat(id: '5', label: 'N005', viewOnly: true),
        ];

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      expect(find.text('共 5 席'), findsOneWidget);
      expect(find.text('空闲 1'), findsOneWidget);
      expect(find.text('半空闲 1'), findsOneWidget);
      expect(find.text('使用中 1'), findsOneWidget);
      expect(find.text('不可用 2'), findsOneWidget);
      expect(find.text('已约 10:00–11:00'), findsOneWidget);

      // Tapping partial seat opens the time-slot inspection sheet instead of silent no-op.
      await reveal(tester, find.text('N002'));
      await tester.tap(find.text('N002'));
      await tester.pumpAndSettle();
      expect(find.text('查看可约空档'), findsOneWidget);
      expect(find.text('N002 · 半空闲'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭时段选择'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsNothing,
      );

      // Tapping available seat selects it and displays bottom floating capsule.
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      expectLibraryLiquidSurface(
        tester,
        surfaceRoot: find.byKey(const ValueKey('library-selected-capsule')),
        blurKey: const ValueKey('library-selected-blur'),
        expectedRadius: AppRadius.card,
        expectedLiquid: true,
        maxWidth: 520,
        expectedWidth: 520,
        foregroundFinders: [
          find.text('二层北区 · N001'),
          find.text('核对预约'),
          find.byTooltip('清除选择'),
        ],
      );
      expect(
        find.descendant(
          of: find.byType(LibrarySeatGridRow),
          matching: find.byType(LiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(find.text('二层北区 · N001'), findsOneWidget);
      final capsule = find.byKey(const ValueKey('library-selected-capsule'));
      for (final label in ['2026-10-10', '08:30–22:00', '13 小时 30 分钟']) {
        expect(
          find.descendant(of: capsule, matching: find.text(label)),
          findsOneWidget,
        );
      }

      // Tapping clear deselects it.
      await tester.tap(find.byTooltip('清除选择'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsNothing,
      );

      // Filtering only available hides non-available items.
      await reveal(tester, find.text('仅看空闲'));
      await tester.tap(find.text('仅看空闲'));
      await tester.pumpAndSettle();
      expect(find.text('N001'), findsOneWidget);
      expect(find.text('N002'), findsNothing);
      expect(find.text('N005'), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'switching date discards stale seat response and clears prior selection',
    variant: androidOnly,
    (tester) async {
      final today = DateTime(2026, 10, 10);
      final tomorrow = DateTime(2026, 10, 11);
      final requests = <(DateTime, Completer<List<LibrarySeat>>)>[];
      final reader = FakeLibrarySeatReader()
        ..onSeats = (_, date) {
          final c = Completer<List<LibrarySeat>>();
          requests.add((date, c));
          return c.future;
        };

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-floor-card-二层')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-zone-north')));
      await tester.pump();
      requests[0].$2.complete([seat(id: '1', label: '今日座位')]);
      await tester.pumpAndSettle();

      await tester.tap(find.text('今日座位'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsOneWidget,
      );

      // Switch to tomorrow while a manual refresh on today could still be pending.
      await tester.tap(find.byKey(const ValueKey('library-refresh-button')));
      await tester.pump();
      await tester.tap(find.text('明天'));
      await tester.pump();

      expect(
        find.byKey(const ValueKey('library-selected-capsule')).hitTestable(),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsNothing,
      );
      expect(requests.length, 3);
      expect(requests[1].$1, today);
      expect(requests[2].$1, tomorrow);

      requests[2].$2.complete([seat(id: '2', label: '明日座位')]);
      await tester.pumpAndSettle();
      requests[1].$2.complete([seat(id: '9', label: '迟到旧座位')]);
      await tester.pumpAndSettle();

      expect(find.text('明日座位'), findsOneWidget);
      expect(find.text('迟到旧座位'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'bookings tab decodes statuses, supports pagination and handles empty list',
    variant: androidOnly,
    (tester) async {
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat()])
        ..onBookings = (_, _, page) async {
          if (page == 1) {
            return const LibraryBookingPage(
              [
                LibraryBooking(
                  '7001',
                  '二层北区',
                  'N001',
                  '2026-10-10 08:30',
                  '2026-10-10 12:00',
                  4 | 64,
                ),
              ],
              true,
              page: 1,
              totalCount: 12,
            );
          }
          return const LibraryBookingPage(
            [
              LibraryBooking(
                '7002',
                '三层南区',
                'S008',
                '2026-10-09 14:00',
                '2026-10-09 18:00',
                128,
              ),
            ],
            false,
            page: 2,
            totalCount: 12,
          );
        };

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();

      expect(find.text('第 1 页 · 共 12 条'), findsOneWidget);
      expect(find.text('二层北区 · N001'), findsOneWidget);
      expect(find.text('生效中 · 已签到 · 预约编号 7001'), findsOneWidget);

      await tester.tap(find.text('下一页'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 页 · 共 12 条'), findsOneWidget);
      expect(find.text('三层南区 · S008'), findsOneWidget);
      expect(find.text('已结束 · 预约编号 7002'), findsOneWidget);

      await tester.tap(find.text('上一页'));
      await tester.pumpAndSettle();
      expect(find.text('二层北区 · N001'), findsOneWidget);

      reader.onBookings = (_, _, page) async =>
          LibraryBookingPage(const [], false, page: page, totalCount: 0);
      await tester.tap(find.text('刷新预约'));
      await tester.pumpAndSettle();
      expect(find.text('暂无座位预约'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'login expiration, failure retry, and global session clear behave safely',
    variant: androidOnly,
    (tester) async {
      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-lib-session-'),
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(
        CampusNativeLogin.schoolChannel,
        (_) async => null,
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        await folder!.delete(recursive: true);
      });

      var phase = 0;
      final reader = FakeLibrarySeatReader()
        ..onSeats = (_, _) async {
          if (phase == 0) throw LibraryReadFailure.login;
          if (phase == 1) throw LibraryReadFailure.unavailable;
          return [seat(id: '88', label: '恢复后座位')];
        };

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (context, _) async =>
              await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () {
                          phase = 1;
                          Navigator.of(context).pop(true);
                        },
                        child: const Text('模拟登录完成返回'),
                      ),
                    ),
                  ),
                ),
              ) ??
              false,
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      // Step 1: needsLogin prompts user to authenticate.
      expect(find.text('需要登录学校账号'), findsOneWidget);
      await tester.tap(find.text('登录校园账号').last);
      await tester.pumpAndSettle();
      expect(find.text('模拟登录完成返回'), findsOneWidget);

      // Step 2: pop triggers reload -> phase 1 fails -> retry recovers at phase 2.
      await tester.tap(find.text('模拟登录完成返回'));
      await tester.pumpAndSettle();
      expect(find.text('查询未完成'), findsOneWidget);

      phase = 2;
      await tester.tap(find.text('重试查询'));
      await tester.pumpAndSettle();
      expect(find.text('恢复后座位'), findsOneWidget);

      // Step 3: school logout clears seats and shows prompt.
      await tester.runAsync(
        tester.container().read(schoolSessionControllerProvider).clearSession,
      );
      await tester.pumpAndSettle();
      expect(find.text('恢复后座位'), findsNothing);
      expect(find.text('学校会话已清除'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (
      name: 'light-narrow-1.5x',
      dark: false,
      scale: 1.5,
      highContrast: false,
      disableAnimations: false,
    ),
    (
      name: 'dark-narrow-2.0x-hc-reduced',
      dark: true,
      scale: 2.0,
      highContrast: true,
      disableAnimations: true,
    ),
  ]) {
    testWidgets(
      'responsive and accessibility check: ${scenario.name}',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final reader = FakeLibrarySeatReader()
          ..onSeats = (_, _) async => [
            seat(
              id: '1',
              label: 'A001',
              rule: scenario.dark
                  ? const LibrarySeatRule(cancelMinutes: 0)
                  : null,
            ),
            seat(id: '2', label: 'A002', reservations: [(at(10), at(11))]),
          ];

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 9),
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.highContrast,
            disableAnimations: scenario.disableAnimations,
          ),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);

        await reveal(tester, find.text('A001'));
        await tester.tap(find.text('A001'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('核对预约'));
        final capsule = find.byKey(const ValueKey('library-selected-capsule'));
        final clear = find.descendant(
          of: capsule,
          matching: find.byType(IconButton),
        );
        final review = find.descendant(
          of: capsule,
          matching: find.byType(FilledButton),
        );
        for (final button in [clear, review]) {
          expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        }
        final scrollView = tester.widget<CustomScrollView>(
          find.byKey(const PageStorageKey('library_seats')),
        );
        final padding =
            scrollView.slivers.whereType<SliverPadding>().first.padding
                as EdgeInsets;
        expect(
          padding.bottom,
          closeTo(
            tester.getSize(capsule).height + AppSpace.md + AppSpace.sm,
            .1,
          ),
        );
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(find.text('核对预约信息'), findsOneWidget);
        expect(
          find.text(scenario.highContrast ? '注意 · 签到与违约' : '签到与违约'),
          findsOneWidget,
        );
        expect(find.text('须按校方规定签到，逾期按校方规则记违约'), findsOneWidget);
        expect(find.text('适用规则'), findsOneWidget);
        expect(find.text('当日开放：08:30–22:00'), findsOneWidget);
        expect(find.textContaining('提交前将复核余位'), findsNothing);
        expect(find.textContaining('违约 1 次'), findsNothing);
        final close = find.byTooltip('关闭预约核对');
        final before = tester.getRect(close);
        await tester.ensureVisible(find.text('取消'));
        await tester.pumpAndSettle();
        expect(tester.getRect(close), before);
        expect(find.text('提交预约').hitTestable(), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(reader.reserveCalls, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'seat rules decode limits, check durations, and match confirmed bookings',
    () {
      const rule = LibrarySeatRule(
        minMinutes: 30,
        maxMinutes: 240,
        earliestMinutes: 1440,
        latestMinutes: 0,
        cancelMinutes: 30,
        limit: 1 | 8 | 32,
      );
      expect(formatLibraryDuration(150), '2 小时 30 分钟');
      expect(formatLibraryDuration(1440), '1 天');
      expect(rule.limitLabels, ['需要审核', '增删改预约不发送短信', '预约结束必须操作才能离开']);
      expect(rule.durationViolation(540, 550), contains('至少 30 分钟'));
      expect(rule.durationViolation(540, 900), contains('最长 4 小时'));
      expect(rule.durationViolation(540, 660), isNull);

      final req = LibraryBookingRequest(
        areaId: '32',
        areaName: '二层北区',
        areaLabel: '二层 · 二层北区',
        seatId: '100',
        seatLabel: '2N001',
        date: DateTime(2026, 10, 10),
        startMinutes: 540,
        endMinutes: 660,
        rule: rule,
      );
      expect(req.beginTimestamp, '2026-10-10 09:00');
      expect(req.endTimestamp, '2026-10-10 11:00');
      expect(req.weekBegin, DateTime(2026, 10, 5));
      expect(req.weekEnd, DateTime(2026, 10, 11));
      expect(
        req.matchesBooking(
          const LibraryBooking(
            '5566',
            '二层北区',
            '2N001',
            '2026-10-10 09:00',
            '2026-10-10 11:00',
            2,
          ),
          bookingId: '5566',
        ),
        true,
      );
      expect(
        req.matchesBooking(
          const LibraryBooking(
            '9999',
            '二层北区',
            '2N001',
            '2026-10-10 09:00',
            '2026-10-10 11:00',
            128,
          ),
          bookingId: '5566',
        ),
        false,
      );
      expect(
        req.matchesBooking(
          const LibraryBooking(
            '5566',
            '二层北区',
            '2N001',
            '2026-10-10 09:00',
            '2026-10-10 11:00',
            2,
          ),
        ),
        true,
      );
    },
  );

  final reservation = LibraryBookingRequest(
    areaId: '32',
    areaName: '二层北区',
    areaLabel: '二层 · 二层北区',
    seatId: '100',
    seatLabel: 'N001',
    date: day,
    startMinutes: 510,
    endMinutes: 1320,
  );

  for (final change in ['logout', 'start passed', 'seat renamed']) {
    testWidgets(
      'reservation confirmation rejects $change while the sheet is open',
      variant: androidOnly,
      (tester) async {
        var now = DateTime(2026, 10, 10, 8);
        var label = 'N001';
        var reads = 0;
        final reader = FakeLibrarySeatReader()
          ..onSeats = (_, _) async {
            reads++;
            return [seat(id: '100', label: label)];
          };
        await tester.pumpWidget(wrapLibraryPage(reader, now: () => now));
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);
        await reveal(tester, find.text('N001'));
        await tester.tap(find.text('N001'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('核对预约'));
        await tester.tap(find.text('核对预约'));
        await tester.pumpAndSettle();
        final before = reads;
        switch (change) {
          case 'logout':
            invalidateSchoolSession();
          case 'start passed':
            now = DateTime(2026, 10, 10, 8, 31);
          case 'seat renamed':
            label = 'N002';
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('提交预约'));
        await tester.pumpAndSettle();
        expect(reader.reserveCalls, 0);
        expect(reads, before + (change == 'seat renamed' ? 1 : 0));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test('a matching booking number alone does not confirm the wrong slot', () {
    for (final row in const [
      LibraryBooking(
        '5566',
        '二层北区',
        'N002',
        '2026-10-10 08:30',
        '2026-10-10 22:00',
        2,
      ),
      LibraryBooking(
        '5566',
        '二层北区',
        'N001',
        '2026-10-11 08:30',
        '2026-10-11 22:00',
        2,
      ),
      LibraryBooking(
        '5566',
        '二层北区',
        'N001',
        '2026-10-10 08:30',
        '2026-10-10 21:00',
        2,
      ),
    ]) {
      expect(reservation.matchesBooking(row, bookingId: '5566'), isFalse);
    }
  });

  for (final change in ['selection', 'logout', 'clock', 'rule']) {
    test('reservation precheck revalidates $change before sending', () async {
      var selected = true;
      var now = day;
      final reader = FakeLibrarySeatReader();
      final queries = LibrarySeatQueries(reader, now: () => now);
      addTearDown(queries.dispose);
      final confirmation = queries.confirmationFor(reservation);
      final result = queries.submitReservation(
        confirmation,
        stillSelected: () => selected,
      );
      if (change == 'selection') selected = false;
      if (change == 'logout') invalidateSchoolSession();
      if (change == 'clock') now = calendarAdd(day, 1);
      reader.pending.single.complete([
        seat(
          id: '100',
          label: 'N001',
          rule: change == 'rule' ? const LibrarySeatRule(maxMinutes: 60) : null,
        ),
      ]);
      await result;
      expect(reader.reserveCalls, 0);
      expect(queries.submitting, isFalse);
    });
  }

  test('read recovery is scoped to one area or seat query', () async {
    final reader = FakeLibrarySeatReader()
      ..onAreas = (() async => throw LibraryReadFailure.login)
      ..onSeats = ((_, _) async => throw LibraryReadFailure.login)
      ..onBookings = (_, _, _) async => throw LibraryReadFailure.login;
    final queries = LibrarySeatQueries(reader);
    addTearDown(queries.dispose);
    await queries.loadAreas();
    final first = queries.recoverableRead;
    expect(first, isNotNull);
    await queries.loadSeats('32', day);
    expect(queries.recoverableRead, isNotNull);
    expect(queries.recoverableRead, isNot(same(first)));
    await queries.loadBookings(day, day, 1);
    expect(queries.recoverableRead, isNull);
    expect(queries.pendingVerification, isNull);
  });

  test(
    'interrupted verification survives repeated login and ignores another page',
    () async {
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
        ..onReserve = ((_, _, _, _) async =>
            const LibraryWriteResult(LibraryWriteStatus.uncertain))
        ..onBookings = (_, _, _) async => throw LibraryReadFailure.login;
      final queries = LibrarySeatQueries(reader, now: () => day);
      addTearDown(queries.dispose);
      final confirmation = queries.confirmationFor(reservation);
      final query = (
        begin: reservation.weekBegin,
        end: reservation.weekEnd,
        page: 1,
      );
      await queries.submitReservation(confirmation, stillSelected: () => true);
      expect(queries.pendingVerification, query);
      expect(queries.recoverableRead, isNull);
      await queries.resetReaderForAuthentication();
      await queries.loadBookings(query.begin, query.end, 1);
      expect(queries.pendingVerification, query);
      reader.onBookings = (_, _, _) async =>
          throw LibraryReadFailure.unavailable;
      await queries.loadBookings(query.begin, query.end, 1);
      expect(queries.needsLogin, isFalse);
      expect(queries.pendingVerification, query);
      reader.onAreas = () async => throw LibraryReadFailure.login;
      await queries.loadAreas();
      expect(queries.recoverableRead, isNotNull);
      expect(queries.pendingVerification, query);
      reader.onBookings = (_, _, page) async =>
          LibraryBookingPage(const [], false, page: page);
      await queries.loadBookings(query.begin, query.end, 2);
      expect(queries.submission?.kind, LibrarySubmissionKind.uncertain);
      await queries.loadBookings(query.begin, query.end, 1);
      expect(queries.submission, isNull);
      await queries.submitReservation(confirmation, stillSelected: () => true);
      expect(reader.reserveCalls, 1);
      expect(reader.cancelCalls, 0);
    },
  );

  test(
    'cancel recovery requires the original page and a new confirmation',
    () async {
      final reader = FakeLibrarySeatReader()
        ..onBookings = ((_, _, page) async =>
            LibraryBookingPage([cancellationFixture], false, page: page))
        ..onCancelBooking = (_) async =>
            const LibraryWriteResult(LibraryWriteStatus.login);
      final queries = LibrarySeatQueries(reader);
      addTearDown(queries.dispose);
      final query = (begin: day, end: calendarAdd(day, 3), page: 2);
      await queries.loadBookings(query.begin, query.end, 2);
      final confirmation = queries.confirmationFor(cancellationFixture);
      await queries.cancelBooking(confirmation, query);
      expect(queries.pendingVerification, query);
      await queries.loadBookings(query.begin, query.end, 1);
      expect(queries.canCancelBooking(cancellationFixture), isFalse);
      await queries.loadBookings(query.begin, query.end, 2);
      expect(queries.canCancelBooking(cancellationFixture), isTrue);
      await queries.cancelBooking(confirmation, query);
      expect(reader.cancelCalls, 1);
      expect(reader.reserveCalls, 0);
    },
  );

  for (final lostResponse in [false, true]) {
    test(
      'uncertain reservation checks only its week (lost=$lostResponse)',
      () async {
        final reads = <(DateTime, DateTime, int)>[];
        final reader = FakeLibrarySeatReader()
          ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
          ..onReserve = (_, _, _, _) async {
            if (lostResponse) throw TimeoutException('synthetic');
            return const LibraryWriteResult(LibraryWriteStatus.uncertain);
          }
          ..onBookings = (begin, end, page) async {
            reads.add((begin, end, page));
            return LibraryBookingPage(const [], false, page: page);
          };
        final queries = LibrarySeatQueries(reader, now: () => day);
        addTearDown(queries.dispose);
        final confirmation = queries.confirmationFor(reservation);
        final outcome = await queries.submitReservation(
          confirmation,
          stillSelected: () => true,
        );
        await queries.submitReservation(
          confirmation,
          stillSelected: () => true,
        );
        expect(outcome?.kind, LibrarySubmissionKind.uncertain);
        expect(reads, [(reservation.weekBegin, reservation.weekEnd, 1)]);
        expect(reader.reserveCalls, 1);
        expect(reader.cancelCalls, 0);
      },
    );
  }

  test('cancellation rejects a range other than the loaded list', () async {
    final reader = FakeLibrarySeatReader()
      ..onBookings = ((_, _, page) async =>
          LibraryBookingPage([cancellationFixture], false, page: page))
      ..onCancelBooking = (_) async =>
          const LibraryWriteResult(LibraryWriteStatus.ok);
    final queries = LibrarySeatQueries(reader);
    addTearDown(queries.dispose);
    await queries.loadBookings(day, day, 2);
    await queries.cancelBooking(queries.confirmationFor(cancellationFixture), (
      begin: day,
      end: calendarAdd(day, 1),
      page: 2,
    ));
    expect(reader.cancelCalls, 0);
  });

  test('duplicate submitReservation calls send only one write', () async {
    final writeCompleter = Completer<LibraryWriteResult>();
    final reader = FakeLibrarySeatReader()
      ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
      ..onReserve = ((_, _, _, _) => writeCompleter.future)
      ..onBookings = ((_, _, _) async => const LibraryBookingPage([
        LibraryBooking(
          '5566',
          '二层北区',
          'N001',
          '2026-10-10 08:30',
          '2026-10-10 22:00',
          2,
        ),
      ], false));
    final controller = LibrarySeatQueries(reader, now: () => day);
    addTearDown(controller.dispose);

    final confirmation = controller.confirmationFor(reservation);
    final first = controller.submitReservation(
      confirmation,
      stillSelected: () => true,
    );
    final second = await controller.submitReservation(
      confirmation,
      stillSelected: () => true,
    );
    expect(second, isNull);
    writeCompleter.complete(
      const LibraryWriteResult(LibraryWriteStatus.ok, bookingId: '5566'),
    );
    final outcome = await first;
    expect(
      await controller.submitReservation(
        confirmation,
        stillSelected: () => true,
      ),
      isNull,
    );
    expect(reader.reserveCalls, 1);
    expect(outcome?.kind, LibrarySubmissionKind.confirmed);
  });

  testWidgets(
    'confirmation dialog verifies rules and confirms single submission into my bookings',
    variant: androidOnly,
    (tester) async {
      const rule = LibrarySeatRule(
        minMinutes: 30,
        maxMinutes: 900,
        earliestMinutes: 1440,
        latestMinutes: 0,
        cancelMinutes: 30,
        limit: 8,
      );
      var bookings = const <LibraryBooking>[];
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [
          seat(id: '100', label: 'N001', rule: rule),
        ])
        ..onReserve = ((_, _, _, _) async {
          bookings = const [
            LibraryBooking(
              '5566',
              '二层北区',
              'N001',
              '2026-10-10 08:30',
              '2026-10-10 22:00',
              2,
            ),
          ];
          return const LibraryWriteResult(
            LibraryWriteStatus.ok,
            bookingId: '5566',
            message: '预约成功',
          );
        })
        ..onBookings = ((_, _, page) async => LibraryBookingPage(
          bookings,
          false,
          page: page,
          totalCount: bookings.length,
        ));

      // Before 08:30 so default 08:30-22:00 is not in the past.
      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      final readsBefore = (reader.seatReads, reader.bookingReads);
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();

      expect(find.text('核对预约信息'), findsOneWidget);
      final sheet = find.byKey(
        const ValueKey('library-confirm-reservation-sheet'),
      );
      final group = tester.widget<AppKeyValueGroup>(
        find.descendant(of: sheet, matching: find.byType(AppKeyValueGroup)),
      );
      expect(group.rows.map((r) => r.label), ['座位', '日期', '起止时间', '总时长']);
      expect(group.rows.every((r) => r.tabular), isTrue);
      expect(group.rows.first.value, contains('N001'));
      expect(group.rows.skip(1).map((r) => r.value), [
        '2026-10-10',
        '08:30–22:00',
        '13 小时 30 分钟',
      ]);
      expect(find.text('签到与违约'), findsOneWidget);
      expect(
        tester
            .widget<AppSheetHeader>(find.byType(AppSheetHeader))
            .showDragHandle,
        isTrue,
      );
      expect((reader.seatReads, reader.bookingReads), readsBefore);
      expect(find.textContaining('最长 15 小时'), findsWidgets);
      expect(find.textContaining('最多提前 1 天'), findsWidgets);

      // Cancel issues zero writes.
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(reader.reserveCalls, 0);
      expect((reader.seatReads, reader.bookingReads), readsBefore);

      // A fast second tap during dismissal cannot issue another write.
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();
      final submitPoint = tester.getCenter(find.text('提交预约'));
      await tester.tapAt(submitPoint);
      await tester.tapAt(submitPoint);
      await tester.pumpAndSettle();

      expect(reader.reserveCalls, 1);
      expect(find.text('预约已核对'), findsOneWidget);
      expect(find.textContaining('预约编号 5566'), findsOneWidget);

      await tester.tap(find.text('查看“我的预约”'));
      await tester.pumpAndSettle();
      expect(find.text('二层北区 · N001'), findsOneWidget);
      expect(find.text('待生效 · 预约编号 5566'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dialog blocks invalid duration or past start time on today without sending writes',
    variant: androidOnly,
    (tester) async {
      const strictRule = LibrarySeatRule(minMinutes: 30, maxMinutes: 240);
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [
          seat(id: '100', label: 'N001', rule: strictRule),
        ]);

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9, 30)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();

      expect(find.text('开始时间早于当前时间，请先调整开始时间。'), findsOneWidget);
      final pastConfirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '提交预约'),
      );
      expect(pastConfirm.onPressed, isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('明天'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();

      expect(find.textContaining('超过学校允许的最长时长'), findsOneWidget);
      final overDurationConfirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '提交预约'),
      );
      expect(overDurationConfirm.onPressed, isNull);
      expect(reader.reserveCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'handles availability change, rejection, web-required, auth interruption without auto-retry, and uncertain查单',
    variant: androidOnly,
    (tester) async {
      var seatsResult = [seat(id: '100', label: 'N001')];
      LibraryWriteResult Function() reserveBehavior = () =>
          const LibraryWriteResult(LibraryWriteStatus.ok, bookingId: '1');
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => seatsResult)
        ..onReserve = ((_, _, _, _) async => reserveBehavior())
        ..onBookings = ((_, _, page) async => LibraryBookingPage(
          const [
            LibraryBooking(
              '8001',
              '二层北区',
              'N001',
              '2026-10-10 08:30',
              '2026-10-10 22:00',
              2,
            ),
          ],
          false,
          page: page,
          totalCount: 1,
        ));

      Future<void> openAndConfirmFirstSeat() async {
        await reveal(tester, find.text('N001'));
        await tester.tap(find.text('N001'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('核对预约'));
        await tester.tap(find.text('核对预约'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('提交预约'));
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 8, 0),
          loginOpener: (context, _) async =>
              await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () {
                          seatsResult = [seat(id: '100', label: 'N001')];
                          Navigator.of(context).pop(true);
                        },
                        child: const Text('认证完成返回'),
                      ),
                    ),
                  ),
                ),
              ) ??
              false,
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      // 1. Availability changed during pre-check -> 0 writes.
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();
      seatsResult = [
        seat(id: '100', label: 'N001', reservations: [(at(10), at(12))]),
      ];
      await tester.tap(find.text('提交预约'));
      await tester.pumpAndSettle();
      expect(find.text('余位已变化，未提交'), findsOneWidget);
      expect(find.text('已刷新座位列表'), findsOneWidget);
      expect(reader.reserveCalls, 0);

      // Reset seat back to available.
      seatsResult = [seat(id: '100', label: 'N001')];
      await tester.tap(find.byKey(const ValueKey('library-refresh-button')));
      await tester.pumpAndSettle();

      // 2. School rejection -> 1 write, no retry.
      reserveBehavior = () => const LibraryWriteResult(
        LibraryWriteStatus.rejected,
        message: '预约人数已达上限',
      );
      await openAndConfirmFirstSeat();
      expect(reader.reserveCalls, 1);
      expect(find.text('学校未受理预约'), findsOneWidget);
      expect(find.text('预约人数已达上限 · 未自动重发'), findsOneWidget);

      // 3. Web required -> 1 write call (preflight stopped in bridge), no retry.
      reserveBehavior = () => const LibraryWriteResult(
        LibraryWriteStatus.webRequired,
        reason: 'captcha',
      );
      await openAndConfirmFirstSeat();
      expect(reader.reserveCalls, 2);
      expect(find.text('需要前往学校网页完成确认'), findsOneWidget);
      expect(find.textContaining('验证码'), findsOneWidget);

      // 4. Auth interrupted -> clears personal data, re-login does NOT auto-retry POST!
      reserveBehavior = () =>
          const LibraryWriteResult(LibraryWriteStatus.login);
      await openAndConfirmFirstSeat();
      expect(reader.reserveCalls, 3);
      expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.text('N001'), findsNothing);
      await tester.tap(find.text('登录校园账号').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('认证完成返回'));
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功，正在核对预约记录'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(reader.reserveCalls, 3);
      expect(find.text('待生效 · 预约编号 8001'), findsOneWidget);
      await tester.tap(find.text('选座'));
      await tester.pumpAndSettle();
      expect(find.text('N001'), findsOneWidget);

      // 5. Timeout / uncertain -> no auto-retry, prompts user to verify in My Bookings.
      reserveBehavior = () =>
          const LibraryWriteResult(LibraryWriteStatus.uncertain);
      await openAndConfirmFirstSeat();
      expect(reader.reserveCalls, 4);
      expect(find.text('提交结果未确认'), findsOneWidget);
      expect(
        tester.widget<AppInlineAlert>(find.byType(AppInlineAlert)).tone,
        AppTone.warning,
      );
      expect(find.text('未自动重发 · 请核对「我的预约」'), findsOneWidget);
      await tester.tap(find.text('查看我的预约'));
      await tester.pumpAndSettle();
      expect(reader.reserveCalls, 4);
      expect(find.text('待生效 · 预约编号 8001'), findsOneWidget);
      await tester.tap(find.text('选座'));
      await tester.pumpAndSettle();
      reserveBehavior = () =>
          const LibraryWriteResult(LibraryWriteStatus.ok, bookingId: '9000');
      await openAndConfirmFirstSeat();
      expect(reader.reserveCalls, 5);
      expect(find.text('申请已提交，待核对'), findsOneWidget);
      expect(find.text('编号 9000 · 未自动重发'), findsOneWidget);
      await tester.tap(find.text('查看我的预约'));
      await tester.pumpAndSettle();
      expect(reader.reserveCalls, 5);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'LibrarySeat.fromJson parses valid coordinates and rejects out-of-range pairs',
    () {
      Map<String, dynamic> payload(Object? x, Object? y) => {
        'id': '1',
        'label': '2N001',
        'open': true,
        'viewOnly': false,
        'hours': [
          ['08:30', '22:00'],
        ],
        'reservations': const <Object>[],
        'x': x,
        'y': y,
      };

      final valid = LibrarySeat.fromJson(payload(12.5, 64));
      expect(valid.hasCoordinates, true);
      expect(valid.x, 12.5);
      expect(valid.y, 64.0);

      for (final (x, y) in [
        (null, 20),
        (10, null),
        (-0.1, 20),
        (10, 100.1),
        (double.nan, 10),
      ]) {
        final invalid = LibrarySeat.fromJson(payload(x, y));
        expect(invalid.hasCoordinates, false);
        expect(invalid.x, isNull);
        expect(invalid.y, isNull);
      }
    },
  );

  testWidgets(
    'embedded library page loads lazily only when active and stays offline in demo mode',
    (tester) async {
      var areaCalls = 0;
      var seatCalls = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = () async {
          areaCalls++;
          return const [LibraryArea('32', '二层北区', '二层')];
        }
        ..onSeats = (_, _) async {
          seatCalls++;
          return [seat(id: '10', label: '2N010')];
        };

      Widget buildEmbedded({
        required bool active,
        required bool demo,
        VoidCallback? onExitDemo,
      }) => ProviderScope(
        overrides: [
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: LibrarySeatQueryPage(
              reader: reader,
              embedded: true,
              active: active,
              demo: demo,
              onExitDemo: onExitDemo,
              now: () => DateTime(2026, 10, 10, 9),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildEmbedded(active: false, demo: false));
      await tester.pumpAndSettle();
      expect(areaCalls, 0);
      expect(seatCalls, 0);

      await tester.pumpWidget(buildEmbedded(active: true, demo: true));
      await tester.pumpAndSettle();
      expect(areaCalls, 0);
      expect(seatCalls, 0);
      expect(find.text('合成示例模式'), findsOneWidget);

      var exited = false;
      await tester.pumpWidget(
        buildEmbedded(
          active: true,
          demo: true,
          onExitDemo: () => exited = true,
        ),
      );
      await tester.tap(find.text('退出示例'));
      await tester.pumpAndSettle();
      expect(exited, true);

      await tester.pumpWidget(buildEmbedded(active: true, demo: false));
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(seatCalls, 0);
      expect(
        find.byKey(const ValueKey('library-floor-card-二层')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('library-floor-card-二层')));
      await tester.pumpAndSettle();
      expect(seatCalls, 0);

      await tester.tap(find.byKey(const ValueKey('library-zone-north')));
      await tester.pumpAndSettle();
      expect(seatCalls, 1);
      expect(find.text('2N010'), findsOneWidget);

      await tester.pumpWidget(buildEmbedded(active: false, demo: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(buildEmbedded(active: true, demo: false));
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(seatCalls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AppShell default 3-slot dock opens library from 更多, pins library lazily to slot 3, persists on restart, and isolates demo mode',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var areaCalls = 0;
      var seatCalls = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = () async {
          areaCalls++;
          return const [LibraryArea('32', '二层北区', '二层')];
        }
        ..onSeats = (_, _) async {
          seatCalls++;
          return [seat(id: '10', label: '2N018')];
        };
      final appearanceRepo = MemoryAppearanceRepository();

      Widget shell() => ProviderScope(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          repositoryProvider.overrideWithValue(
            MemoryRepository(const ScheduleData()),
          ),
          appearanceRepositoryProvider.overrideWithValue(appearanceRepo),
          appInfoProvider.overrideWith(
            (ref) async => const AppPlatformInfo(
              version: 'test',
              build: '7',
              sdk: 36,
              systemAccent: 0xff00897b,
            ),
          ),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (_, child) => MiuixThemeBridge(child: child!),
          home: AppShell(libraryReader: reader),
        ),
      );

      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();

      expect(GlassNavigation.labels, ['今日', '课表', '更多']);
      expect(find.byKey(const ValueKey('tab-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      expect(areaCalls, 0);
      expect(seatCalls, 0);

      // Going to 更多 and opening standalone 图书馆座位预约 keeps 3-slot dock and works.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(areaCalls, 0);
      expect(seatCalls, 0);

      final standaloneEntry = find.byKey(const ValueKey('more-library-seat'));
      expect(standaloneEntry, findsOneWidget);
      await tester.tap(standaloneEntry);
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(
        find.byKey(const ValueKey('library-floor-card-二层')),
        findsOneWidget,
      );
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, Colors.transparent);
      expect(appBar.surfaceTintColor, Colors.transparent);
      expect(appBar.scrolledUnderElevation, 0);
      await tester.tap(find.byKey(const ValueKey('dock-pin-library')));
      await tester.pumpAndSettle();
      expect(find.text('图书馆座位预约'), findsOneWidget);
      expect(areaCalls, 1);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();

      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.library);
      expect(find.byKey(const ValueKey('tab-3')), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-3')))
            .properties
            .selected,
        isTrue,
      );
      expect(areaCalls, 1);
      expect(seatCalls, 0);

      // Switching via bottom dock 图书馆 tab reaches the embedded library page lazily.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .selected,
        isTrue,
      );
      expect(areaCalls, 2);
      expect(seatCalls, 0);
      expect(
        find.byKey(const ValueKey('library-floor-card-二层')),
        findsOneWidget,
      );

      await enterLibraryArea(tester);
      expect(seatCalls, 1);
      expect(find.text('2N018'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('library-refresh-button')));
      await tester.pumpAndSettle();
      expect(seatCalls, 2);

      // Cold restart preserves pinned 4-slot dock and keeps library lazy until selected.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(shell());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tab-3')), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-0')))
            .properties
            .selected,
        isTrue,
      );
      expect(areaCalls, 2);
      expect(seatCalls, 2);

      // Demo mode isolates both embedded 图书馆 tab and standalone 更多 entry.
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(find.text('合成示例模式'), findsOneWidget);
      expect(areaCalls, 2);
      expect(seatCalls, 2);
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MiuixPressable>(
              find.byKey(const ValueKey('more-library-seat')),
            )
            .enabled,
        isFalse,
      );
      expect(areaCalls, 2);
      expect(seatCalls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'floor map defaults when coordinates exist, zooms safely, and toggles to searchable segmented grid',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final items = [
        for (var i = 1; i <= 120; i++)
          seat(
            id: '$i',
            label: '2N${i.toString().padLeft(3, '0')}',
            x: 10 + (i % 12) * 7.0,
            y: 12 + (i ~/ 12) * 8.0,
          ),
      ];
      final reader = FakeLibrarySeatReader()..onSeats = (_, _) async => items;

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      // Floor map is active by default when coordinates are present.
      expect(
        find.byKey(const ValueKey('library-floor-map-viewport')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('library-seat-search')), findsNothing);

      // Zoom in and reset controls work smoothly.
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
      await tester.pumpAndSettle();
      expect(find.textContaining('缩放'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-fit')));
      await tester.pumpAndSettle();
      expect(find.text('平面分布'), findsOneWidget);

      // Tap a seat in map -> floating selected capsule appears.
      await _tapFloorMapSeat(tester, '2N001');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsOneWidget,
      );
      expect(find.text('二层北区 · 2N001'), findsOneWidget);

      // Toggle to compact grid, jump segment, and search for 2N115.
      await tester.tap(find.byKey(const ValueKey('library-view-grid')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-seat-search')), findsOneWidget);
      expect(find.text('81–120'), findsOneWidget);

      await tester.tap(find.text('81–120'));
      await tester.pumpAndSettle();
      expect(find.text('2N001'), findsNothing);
      expect(find.text('2N081'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('library-seat-search')),
        '2N115',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(LibrarySeatGridRow),
          matching: find.text('2N115'),
        ),
        findsOneWidget,
      );
      expect(find.text('2N081'), findsNothing);

      // Searching an absent code shows empty guidance and clear action.
      await tester.enterText(
        find.byKey(const ValueKey('library-seat-search')),
        'NO_SUCH_SEAT',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('未找到包含'), findsOneWidget);
      await tester.tap(find.text('清空搜索'));
      await tester.pumpAndSettle();
      expect(find.text('2N001'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing coordinates fall back to grid and area sheet filters by floor',
    variant: androidOnly,
    (tester) async {
      String? requestedArea;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async => const [
          LibraryArea('32', '二层北区', '二层'),
          LibraryArea('33', '三层南区', '三层'),
          LibraryArea('41', '四层阅览室', '四层'),
        ])
        ..onSeats = ((area, _) async {
          requestedArea = area;
          return [
            seat(id: '${area}01', label: area == '33' ? '3S001' : '2N001'),
          ];
        });

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      // Without coordinates, falls back to grid and disables map switch.
      expect(
        find.byKey(const ValueKey('library-floor-map-viewport')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('library-seat-search')), findsOneWidget);
      final mapButton = tester.widget<IconButton>(
        find.byKey(const ValueKey('library-view-map')),
      );
      expect(mapButton.onPressed, isNull);
      expect(mapButton.tooltip, '当前区域暂无平面坐标');

      // Open area drawer and filter to 三层.
      await tester.tap(find.byKey(const ValueKey('library-area-picker')));
      await tester.pumpAndSettle();
      expect(find.text('选择座位区域'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '三层'));
      await tester.pumpAndSettle();
      expect(find.text('四层阅览室'), findsNothing);
      await tester.tap(find.text('三层南区'));
      await tester.pumpAndSettle();

      expect(requestedArea, '33');
      expect(find.text('3S001'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'time slot sheet inspects partial seat gaps, validates duration, and applies clean gap selection',
    variant: androidOnly,
    (tester) async {
      const rule = LibrarySeatRule(minMinutes: 30, maxMinutes: 240);
      final reader = FakeLibrarySeatReader()
        ..onSeats = (_, _) async => [
          seat(
            id: '24',
            label: '2N024',
            reservations: [(at(10), at(12))],
            rule: rule,
          ),
        ];

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      // Open time slot sheet from partial seat 2N024.
      await tester.tap(find.text('2N024'));
      await tester.pumpAndSettle();

      expect(find.text('查看可约空档'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-timeline-track')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(QuietSheet),
          matching: find.text('已约 10:00–12:00'),
        ),
        findsOneWidget,
      );
      expect(find.text('可用空档'), findsOneWidget);

      // Free gap 08:30–10:00 was auto-selected and fits 240m limit cleanly.
      expect(find.text('共 1 小时 30 分钟'), findsOneWidget);
      final summary = find.byKey(const ValueKey('library-time-summary'));
      expect(tester.widget<Text>(summary).data, '08:30–10:00');
      expect(find.text('最长 4 小时'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '12:00–22:00'), findsOneWidget);

      // Picking 12:00–22:00 (10 hours) violates 4-hour max rule and disables apply CTA.
      await tester.tap(find.text('12:00–22:00'));
      await tester.pumpAndSettle();
      expect(find.text('共 10 小时 · 至少 30 分钟，最长 4 小时'), findsOneWidget);
      final blockedButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '选中 2N024'),
      );
      expect(blockedButton.onPressed, isNull);

      // Switching back to 08:30–10:00 makes it valid and selects 2N024 cleanly.
      await tester.tap(find.widgetWithText(ChoiceChip, '08:30–10:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('选中 2N024'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('library-selected-capsule')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('library-selected-capsule')),
          matching: find.text('08:30–10:00'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final variant in [
    (
      name: 'light-narrow-1.5x-floor',
      dark: false,
      scale: 1.5,
      highContrast: false,
      disableAnimations: false,
      glass: true,
    ),
    (
      name: 'dark-narrow-2.0x-hc-noglass',
      dark: true,
      scale: 2.0,
      highContrast: true,
      disableAnimations: true,
      glass: false,
    ),
  ]) {
    testWidgets(
      'Stage 7B responsive and accessibility check: ${variant.name}',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final reader = FakeLibrarySeatReader()
          ..onSeats = (_, _) async => [
            seat(id: '1', label: '2N001', x: 15, y: 20),
            seat(
              id: '2',
              label: '2N002',
              x: 55,
              y: 45,
              reservations: [(at(10), at(11))],
            ),
          ];

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8, 0),
            dark: variant.dark,
            scale: variant.scale,
            highContrast: variant.highContrast,
            disableAnimations: variant.disableAnimations,
            settings: AppearanceSettings(glass: variant.glass),
          ),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);

        await _tapFloorMapSeat(tester, '2N001');
        await tester.pumpAndSettle();
        expectLibraryLiquidSurface(
          tester,
          surfaceRoot: find.byKey(const ValueKey('library-selected-capsule')),
          blurKey: const ValueKey('library-selected-blur'),
          expectedRadius: AppRadius.card,
          expectedLiquid: variant.glass && !variant.highContrast,
          maxWidth: 520,
          expectedWidth: 288,
          foregroundFinders: [
            find.text('二层北区 · 2N001'),
            find.text('核对预约'),
            find.byTooltip('清除选择'),
          ],
          reason: variant.name,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('library-floor-map-viewport')),
            matching: find.byType(LiquidGlassSurface),
          ),
          findsNothing,
          reason: variant.name,
        );

        await tester.tap(find.byTooltip('清除选择'));
        await tester.pumpAndSettle();
        await reveal(tester, find.byKey(const ValueKey('library-view-grid')));
        await tester.tap(find.byKey(const ValueKey('library-view-grid')));
        await tester.pumpAndSettle();
        await reveal(tester, find.byKey(const ValueKey('library-seat-search')));
        expect(
          find.byKey(const ValueKey('library-seat-search')),
          findsOneWidget,
        );

        await reveal(tester, find.byKey(const ValueKey('library-time-picker')));
        await tester.tap(find.byKey(const ValueKey('library-time-picker')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-timeline-track')),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('关闭时段选择'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'dense mixed-spacing floor map avoids seat overlap and keeps zoom controls above viewport',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final items = <LibrarySeat>[
        // Main 4x6 block with standard spacing.
        for (var r = 0; r < 4; r++)
          for (var c = 0; c < 6; c++)
            seat(
              id: 'm_${r}_$c',
              label: '3S${(100 + r * 6 + c).toString().padLeft(3, '0')}',
              x: 20 + c * 5.0,
              y: 25 + r * 7.0,
            ),
        // Dense bottom strip (~2.3% horizontal spacing) similar to 三层南区 edge rows.
        for (var c = 0; c < 12; c++)
          seat(
            id: 'd_$c',
            label: '3S${(49 + c).toString().padLeft(3, '0')}',
            x: 55 + c * 2.3,
            y: 88,
          ),
      ];
      final reader = FakeLibrarySeatReader()..onSeats = (_, _) async => items;

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      final zoomRect = tester.getRect(
        find.byKey(const ValueKey('library-map-zoom-in')),
      );
      final viewportRect = tester.getRect(
        find.byKey(const ValueKey('library-floor-map-viewport')),
      );
      expect(zoomRect.overlaps(viewportRect), false);
      expect(zoomRect.bottom <= viewportRect.top, true);

      final rects = [
        for (final call in _floorMapPaintCalls(tester))
          if (call.memberName == #drawRRect)
            (call.positionalArguments.first as RRect).outerRect,
      ];
      expect(rects, hasLength(items.length));
      for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
          expect(
            rects[i].overlaps(rects[j]),
            false,
            reason:
                'seat rects $i (${rects[i]}) and $j (${rects[j]}) overlapped',
          );
        }
      }

      // Zooming in twice reveals labels on the dense bottom row.
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
      await tester.pumpAndSettle();
      expect(find.textContaining('225%'), findsOneWidget);
      expect(
        _paintedFloorMapLabels(tester),
        contains(_floorMapSeatRect(tester, '3S049').center),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'focus classification and countdown hints respect active statuses and 7-day window',
    () {
      final now = DateTime(2026, 10, 10, 8, 5);
      const upcoming = LibraryBooking(
        '9001',
        '二层北区',
        '2N018',
        '2026-10-10 08:30',
        '2026-10-10 12:00',
        2 | 1024,
      );
      const inProgress = LibraryBooking(
        '9002',
        '二层北区',
        '2N019',
        '2026-10-10 07:30',
        '2026-10-10 10:05',
        4 | 64,
      );
      const farFuture = LibraryBooking(
        '9003',
        '二层北区',
        '2N020',
        '2026-10-25 09:00',
        '2026-10-25 12:00',
        2,
      );
      const ended = LibraryBooking(
        '9004',
        '三层南区',
        '3S001',
        '2026-10-09 14:00',
        '2026-10-09 18:00',
        128 | 4096,
      );
      const violated = LibraryBooking(
        '9005',
        '三层南区',
        '3S002',
        '2026-10-08 09:00',
        '2026-10-08 11:00',
        16,
      );

      expect(isFocusLibraryBooking(upcoming, now), true);
      expect(isFocusLibraryBooking(inProgress, now), true);
      expect(isFocusLibraryBooking(ended, now), false);
      expect(isFocusLibraryBooking(violated, now), false);

      expect(libraryBookingTimeHint(upcoming, now), '25 分钟后开始');
      expect(libraryBookingTimeHint(inProgress, now), '距结束还剩 2 小时');
      expect(libraryBookingTimeHint(farFuture, now), isNull);
      expect(libraryBookingTimeHint(ended, now), isNull);
    },
  );

  testWidgets(
    'Stage 7C confirmation QuietSheets show rules, release impact, and send zero writes when closed',
    variant: androidOnly,
    (tester) async {
      const rule = LibrarySeatRule(
        minMinutes: 30,
        maxMinutes: 900,
        cancelMinutes: 30,
        limit: 8,
      );
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [
          seat(id: '100', label: '2N018', rule: rule),
        ])
        ..onBookings = ((_, _, page) async => LibraryBookingPage(
          [cancellationFixture],
          false,
          page: page,
          totalCount: 1,
        ));

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      await reveal(tester, find.text('2N018'));
      await tester.tap(find.text('2N018'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('library-confirm-reservation-sheet')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(QuietSheet),
          matching: find.text('核对预约信息'),
        ),
        findsOneWidget,
      );
      expect(find.text('签到与违约'), findsOneWidget);
      expect(find.text('生效后 30 分钟内须签到，逾期记违约 1 次'), findsOneWidget);

      await tester.tap(find.byTooltip('关闭预约核对'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-confirm-reservation-sheet')),
        findsNothing,
      );
      expect(reader.reserveCalls, 0);

      await reveal(tester, find.text('我的预约'), delta: -180);
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('取消预约'));
      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('library-confirm-cancel-sheet')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(QuietSheet),
          matching: find.text('确认取消预约'),
        ),
        findsOneWidget,
      );
      expect(find.text('校方确认取消后释放座位'), findsOneWidget);

      await tester.tap(find.byTooltip('关闭取消确认'));
      await tester.pumpAndSettle();
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Stage 7C my bookings layers focus AcrylicSurface tickets above history and supports quick ranges and empty CTA',
    variant: androidOnly,
    (tester) async {
      final queriedRanges = <(DateTime, DateTime)>[];
      var emptyMode = false;
      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat(id: '100', label: '2N018')])
        ..onBookings = (begin, end, page) async {
          queriedRanges.add((begin, end));
          if (emptyMode) {
            return LibraryBookingPage(
              const [],
              false,
              page: page,
              totalCount: 0,
            );
          }
          return const LibraryBookingPage(
            [
              LibraryBooking(
                '7002',
                '三层南区',
                'S008',
                '2026-10-08 14:00',
                '2026-10-08 18:00',
                128,
              ),
              LibraryBooking(
                '7001',
                '二层北区',
                '2N018',
                '2026-10-10 08:30',
                '2026-10-10 12:00',
                2 | 1024,
              ),
            ],
            false,
            page: 1,
            totalCount: 2,
          );
        };

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 5)),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);

      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();

      final focusFinder = find.byKey(
        const ValueKey('library-booking-focus-7001'),
      );
      final historyFinder = find.byKey(
        const ValueKey('library-booking-history-7002'),
      );
      expectLibraryLiquidSurface(
        tester,
        surfaceRoot: focusFinder,
        blurKey: const ValueKey('library-booking-blur-7001'),
        expectedRadius: AppRadius.focus,
        expectedLiquid: true,
        foregroundFinders: [find.text('二层北区 · 2N018'), find.text('官方预约页')],
      );
      expect(
        find.descendant(
          of: find.byType(LibraryBookingsControlsCard),
          matching: find.byType(LiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(find.text('25 分钟后开始'), findsOneWidget);
      expect(find.text('08:30–12:00'), findsOneWidget);
      expect(find.text('2026-10-10 · 今天'), findsOneWidget);
      expect(find.text('近期记录'), findsOneWidget);

      await reveal(tester, historyFinder);
      expect(historyFinder, findsOneWidget);
      expect(
        find.descendant(
          of: historyFinder,
          matching: find.byType(LiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: historyFinder,
          matching: find.byType(AcrylicSurface),
        ),
        findsNothing,
      );
      expect(
        tester.getTopLeft(focusFinder).dy < tester.getTopLeft(historyFinder).dy,
        true,
      );

      // Quick range 近 30 天 triggers reload from today - 29 to today + 1 and transitions empty CTA back to 选座.
      emptyMode = true;
      await reveal(tester, find.text('近 30 天'));
      await tester.tap(find.text('近 30 天'));
      await tester.pumpAndSettle();
      expect(queriedRanges.last.$1, DateTime(2026, 9, 11));
      expect(queriedRanges.last.$2, DateTime(2026, 10, 11));
      expect(find.text('暂无座位预约'), findsOneWidget);

      await tester.tap(find.text('去选座'));
      await tester.pumpAndSettle();
      expect(find.text('2N018'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final variant in [
    (
      name: 'light-narrow-1.5x-stage7c',
      dark: false,
      scale: 1.5,
      highContrast: false,
      disableAnimations: false,
      glass: true,
    ),
    (
      name: 'dark-narrow-2.0x-hc-noglass-stage7c',
      dark: true,
      scale: 2.0,
      highContrast: true,
      disableAnimations: true,
      glass: false,
    ),
  ]) {
    testWidgets(
      'Stage 7C responsive and accessibility check: ${variant.name}',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const rule = LibrarySeatRule(
          minMinutes: 30,
          maxMinutes: 900,
          cancelMinutes: 30,
        );
        final reader = FakeLibrarySeatReader()
          ..onSeats = ((_, _) async => [
            seat(id: '1', label: '2N018', rule: rule),
          ])
          ..onBookings = ((_, _, page) async => const LibraryBookingPage(
            [
              LibraryBooking(
                '7010',
                '二层北区',
                '2N018',
                '2099-10-10 08:30',
                '2099-10-10 12:00',
                2 | 1024,
              ),
              LibraryBooking(
                '7011',
                '三层南区',
                '3S001',
                '2026-10-08 14:00',
                '2026-10-08 18:00',
                128,
              ),
            ],
            false,
            page: 1,
            totalCount: 2,
          ));

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8, 0),
            dark: variant.dark,
            scale: variant.scale,
            highContrast: variant.highContrast,
            disableAnimations: variant.disableAnimations,
            settings: AppearanceSettings(glass: variant.glass),
          ),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);

        await reveal(tester, find.text('2N018'));
        await tester.tap(find.text('2N018'));
        await tester.pumpAndSettle();
        expectLibraryLiquidSurface(
          tester,
          surfaceRoot: find.byKey(const ValueKey('library-selected-capsule')),
          blurKey: const ValueKey('library-selected-blur'),
          expectedRadius: AppRadius.card,
          expectedLiquid: variant.glass && !variant.highContrast,
          maxWidth: 520,
          expectedWidth: 288,
          foregroundFinders: [
            find.text('二层北区 · 2N018'),
            find.text('核对预约'),
            find.byTooltip('清除选择'),
          ],
          reason: variant.name,
        );
        await reveal(tester, find.text('核对预约'));
        await tester.tap(find.text('核对预约'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-confirm-reservation-sheet')),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('取消'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('清除选择'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('我的预约'), delta: -180);
        await tester.tap(find.text('我的预约'));
        await tester.pumpAndSettle();
        final focusFinder = find.byKey(
          const ValueKey('library-booking-focus-7010'),
        );
        await reveal(tester, focusFinder);
        expect(focusFinder, findsOneWidget);
        expectLibraryLiquidSurface(
          tester,
          surfaceRoot: focusFinder,
          blurKey: const ValueKey('library-booking-blur-7010'),
          expectedRadius: AppRadius.focus,
          expectedLiquid: variant.glass && !variant.highContrast,
          expectedWidth: 288,
          foregroundFinders: [
            find.text('二层北区 · 2N018'),
            find.text('取消预约'),
            find.text('官方预约页'),
          ],
          reason: variant.name,
        );
        await reveal(tester, find.text('取消预约'));
        await tester.tap(find.text('取消预约'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-confirm-cancel-sheet')),
          findsOneWidget,
        );
        await tester.tap(find.text('保留预约'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'Stage 8A floor grouping, dedicated 2F vs 3F-5F parity, and zero schematic overlap',
    () {
      const sampleAreas = [
        LibraryArea('32', '二层北区', '图书馆二层'),
        LibraryArea('33', '三层南区', '图书馆三层'),
        LibraryArea('34', '三层西A区', '图书馆三层'),
        LibraryArea('35', '三层西B区', '图书馆三层'),
        LibraryArea('36', '三层西C区', '图书馆三层'),
        LibraryArea('37', '三层北区', '图书馆三层'),
        LibraryArea('41', '四层北区', '图书馆四层'),
        LibraryArea('42', '四层阅览室', '图书馆四层'),
      ];
      final groups = groupLibraryFloors(sampleAreas);
      expect(groups.map((g) => g.floor).toList(), ['图书馆二层', '图书馆三层', '图书馆四层']);
      expect(groups[0].kind, LibraryFloorKind.floor2);
      expect(groups[1].kind, LibraryFloorKind.standard3to5);
      expect(groups[2].kind, LibraryFloorKind.standard3to5);

      // Dedicated 2F north wing shares exact northeast rect with 3F-5F.
      expect(
        libraryZoneRect(LibraryZoneSlot.north, kind: LibraryFloorKind.floor2),
        libraryZoneRect(
          LibraryZoneSlot.north,
          kind: LibraryFloorKind.standard3to5,
        ),
      );
      expect(
        libraryZoneRect(LibraryZoneSlot.westA, kind: LibraryFloorKind.floor2),
        isNull,
      );
      expect(
        libraryZoneRect(LibraryZoneSlot.westC, kind: LibraryFloorKind.floor2),
        isNull,
      );
      expect(
        libraryZoneRect(LibraryZoneSlot.south, kind: LibraryFloorKind.floor2),
        isNull,
      );

      final resolved2F = resolveFloorZones(
        const LibraryFloorGroup(
          floor: '图书馆二层',
          areas: [
            LibraryArea('32', '二层北区', '图书馆二层'),
            LibraryArea('39', '二层南区', '图书馆二层'),
          ],
          kind: LibraryFloorKind.floor2,
        ),
      );
      expect(resolved2F.mapped.keys.toList(), [LibraryZoneSlot.north]);
      expect(resolved2F.unmapped.single.id, '39');

      final resolved4F = resolveFloorZones(groups[2]);
      expect(resolved4F.mapped[LibraryZoneSlot.north]?.id, '41');
      expect(resolved4F.unmapped.single.id, '42');

      const nonOverlappingRects = <Rect>[
        libraryWestARect,
        libraryWestBRect,
        libraryCourtyardRect,
        libraryNorthNonSeatStrip,
        libraryWestCEastArmRect,
        libraryWestCSouthArmRect,
        libraryNorthZoneRect,
        librarySouthZoneRect,
        libraryCompassRect,
      ];
      for (var i = 0; i < nonOverlappingRects.length; i++) {
        for (var j = i + 1; j < nonOverlappingRects.length; j++) {
          expect(
            nonOverlappingRects[i].overlaps(nonOverlappingRects[j]),
            false,
            reason:
                'schematic rects $i (${nonOverlappingRects[i]}) and $j (${nonOverlappingRects[j]}) overlapped',
          );
        }
      }
    },
  );

  testWidgets(
    'library floor highlight rebuilds only the recent zone material',
    (tester) async {
      var selections = 0;
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: Scaffold(
              body: LibraryFloorSchematicView(
                group: const LibraryFloorGroup(
                  floor: '三层',
                  kind: LibraryFloorKind.standard3to5,
                  areas: [
                    LibraryArea('31', '三层北区', '三层'),
                    LibraryArea('33', '三层西A区', '三层'),
                  ],
                ),
                recentZoneSlot: LibraryZoneSlot.north,
                busy: false,
                onSelectZone: (_, _, _) => selections++,
                onBackToFloors: () {},
              ),
            ),
          ),
        ),
      );
      final board = find.byKey(
        const ValueKey('library-floor-schematic-canvas'),
      );
      final north = find.byKey(const ValueKey('library-zone-north'));
      final west = find.byKey(const ValueKey('library-zone-westA'));
      Material materialOf(Finder zone) => tester.widget<Material>(
        find.ancestor(of: zone, matching: find.byType(Material)).first,
      );
      final boardStack = tester.widget<SizedBox>(board).child;
      final westMaterial = materialOf(west);
      final northMaterial = materialOf(north);
      final northHitTarget = tester.widget(north);
      await tester.pump(AppMotion.libraryZoneHighlight ~/ 2);
      expect(materialOf(north).color, isNot(northMaterial.color));
      expect(materialOf(west), same(westMaterial));
      expect(tester.widget(north), same(northHitTarget));
      expect(tester.widget<SizedBox>(board).child, same(boardStack));
      await tester.tap(north);
      await tester.pumpAndSettle();
      expect(selections, 1);
    },
  );

  testWidgets(
    'Stage 8A 3-level spatial flow renders dedicated 2F map, L-shaped 西C dual-arm linkage, and lazy seat fetch',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seatRequests = <String>[];
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async => const [
          LibraryArea('21', '二层北区', '图书馆二层'),
          LibraryArea('31', '三层北区', '图书馆三层'),
          LibraryArea('32', '三层南区', '图书馆三层'),
          LibraryArea('33', '三层西A区', '图书馆三层'),
          LibraryArea('34', '三层西B区', '图书馆三层'),
          LibraryArea('35', '三层西C区', '图书馆三层'),
          LibraryArea('41', '四层北区', '图书馆四层'),
          LibraryArea('42', '四层阅览室', '图书馆四层'),
        ])
        ..onSeats = (area, _) async {
          seatRequests.add(area);
          return [
            seat(
              id: '${area}01',
              label: area == '35' ? '3WC01' : '${area}S01',
              x: 25,
              y: 40,
            ),
          ];
        };

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();

      // Level 1 shows floors only; zero seat requests triggered yet.
      expect(seatRequests, isEmpty);
      expect(
        find.byKey(const ValueKey('library-floor-card-图书馆二层')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('library-floor-card-图书馆三层')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('library-floor-card-图书馆四层')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('library-floor-schematic-canvas')),
        findsNothing,
      );

      // 2F uses dedicated schematic: 北区 + 中庭 + ↑ 北 only, no 3F-5F zone labels.
      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆二层')));
      await tester.pumpAndSettle();
      expect(seatRequests, isEmpty);
      expect(
        find.byKey(const ValueKey('library-floor-schematic-canvas')),
        findsOneWidget,
      );
      expect(find.text('北区'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('library-floor-schematic-canvas')),
          matching: find.text('中庭'),
        ),
        findsOneWidget,
      );
      expect(find.text('↑ 北'), findsOneWidget);
      expect(find.text('南区'), findsNothing);
      expect(find.text('西C'), findsNothing);

      // Breadcrumb returns to Level 1, then enter 3F 5-zone schematic.
      await tester.tap(find.byKey(const ValueKey('library-breadcrumb-floors')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆三层')));
      await tester.pumpAndSettle();
      expect(seatRequests, isEmpty);
      expect(find.byKey(const ValueKey('library-zone-north')), findsOneWidget);
      expect(find.byKey(const ValueKey('library-zone-south')), findsOneWidget);
      expect(find.byKey(const ValueKey('library-zone-westA')), findsOneWidget);
      expect(find.byKey(const ValueKey('library-zone-westB')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-zone-westC-east')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('library-zone-westC-south')),
        findsOneWidget,
      );

      // Tapping east arm of L-shaped 西C loads 三层西C区 and shows locator pill.
      await tester.tap(find.byKey(const ValueKey('library-zone-westC-east')));
      await tester.pumpAndSettle();
      expect(seatRequests, ['35']);
      expect(
        _paintedFloorMapLabels(tester),
        contains(_floorMapSeatRect(tester, '3WC01').center),
      );
      expect(find.text('中庭东南翼 · ↑ 北'), findsOneWidget);

      // Tapping locator pill returns to 3F schematic; tapping south arm of 西C also opens 西C.
      await tester.tap(find.byKey(const ValueKey('library-level3-locator')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-zone-westC-south')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('library-zone-westC-south')));
      await tester.pumpAndSettle();
      expect(seatRequests, ['35', '35']);
      expect(
        _paintedFloorMapLabels(tester),
        contains(_floorMapSeatRect(tester, '3WC01').center),
      );

      // 4F shows extra unmapped zone button cleanly beneath schematic.
      await tester.tap(find.byKey(const ValueKey('library-breadcrumb-floors')));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.byKey(const ValueKey('library-floor-card-图书馆四层')),
      );
      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆四层')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('library-zone-extra-42')));
      expect(find.text('四层阅览室'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Stage 8A spatial transitions block outgoing hit/focus, survive rapid interruption, step via system back, and honor reduced motion',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FakeLibrarySeatReader buildReader() => FakeLibrarySeatReader()
        ..onAreas = (() async => const [
          LibraryArea('21', '二层北区', '图书馆二层'),
          LibraryArea('31', '三层南区', '图书馆三层'),
          LibraryArea('32', '三层北区', '图书馆三层'),
        ])
        ..onSeats = (_, _) async => [
          seat(id: '10', label: '3S001', x: 20, y: 30),
        ];

      final reader = buildReader();
      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 8, 0)),
      );
      await tester.pumpAndSettle();

      // 1. Mid-transition Level 1 -> Level 2 keeps outgoing blocked from hit/focus/semantics.
      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆三层')));
      await tester.pump(const Duration(milliseconds: 90));
      final spatial = find.byType(LibrarySpatialLevelTransition);
      final outgoingFocusBlocker = find.descendant(
        of: spatial,
        matching: find.byWidgetPredicate(
          (w) => w is ExcludeFocus && w.excluding,
        ),
      );
      expect(outgoingFocusBlocker, findsOneWidget);
      expect(
        find.descendant(
          of: outgoingFocusBlocker,
          matching: find.byWidgetPredicate(
            (w) => w is IgnorePointer && w.ignoring,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: outgoingFocusBlocker,
          matching: find.byWidgetPredicate(
            (w) => w is ExcludeSemantics && w.excluding,
          ),
        ),
        findsAtLeastNWidgets(1),
      );
      expect(
        find.descendant(
          of: outgoingFocusBlocker,
          matching: find.byType(LibraryFloorListView),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(outgoingFocusBlocker, findsNothing);

      // 2. Rapid interruption: step back & switch floor mid-flight cleanly.
      await tester.tap(find.byKey(const ValueKey('library-breadcrumb-floors')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆三层')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-zone-south')), findsOneWidget);

      // 3. Mid-transition Level 2 -> Level 3 (zoneDrillIn) and Level 3 map <-> grid.
      await tester.tap(find.byKey(const ValueKey('library-zone-south')));
      await tester.pump(const Duration(milliseconds: 90));
      expect(outgoingFocusBlocker, findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-floor-map-viewport')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('library-view-grid')));
      await tester.pump(const Duration(milliseconds: 90));
      final modeSwitcher = find.byType(LibrarySeatViewModeTransition);
      final modeOutgoingFocusBlocker = find.descendant(
        of: modeSwitcher,
        matching: find.byWidgetPredicate(
          (w) => w is ExcludeFocus && w.excluding,
        ),
      );
      expect(modeOutgoingFocusBlocker, findsOneWidget);
      expect(
        find.descendant(
          of: modeOutgoingFocusBlocker,
          matching: find.byType(LibrarySeatFloorMap),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(modeOutgoingFocusBlocker, findsNothing);

      // 4. PopScope system back steps cleanly Level 3 -> Level 2 -> Level 1.
      final navigator = Navigator.of(
        tester.element(find.byType(LibrarySeatQueryPage)),
      );
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-floor-schematic-canvas')),
        findsOneWidget,
      );

      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('library-floor-card-图书馆二层')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      // 5. disableAnimations: true performs instant switch without lingering outgoing layers.
      await tester.pumpWidget(
        wrapLibraryPage(
          buildReader(),
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 8, 0),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆三层')));
      await tester.pump();
      expect(find.byKey(const ValueKey('library-zone-south')), findsOneWidget);
      expect(outgoingFocusBlocker, findsNothing);

      await tester.tap(find.byKey(const ValueKey('library-zone-south')));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('library-floor-map-viewport')),
        findsOneWidget,
      );
      expect(outgoingFocusBlocker, findsNothing);

      await tester.tap(find.byKey(const ValueKey('library-view-grid')));
      await tester.pump();
      expect(find.byKey(const ValueKey('library-seat-search')), findsOneWidget);
      expect(modeOutgoingFocusBlocker, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final variant in [
    (
      name: 'light-narrow-1.5x-stage8a',
      dark: false,
      scale: 1.5,
      highContrast: false,
      disableAnimations: false,
      glass: true,
    ),
    (
      name: 'dark-narrow-2.0x-hc-noglass-stage8a',
      dark: true,
      scale: 2.0,
      highContrast: true,
      disableAnimations: true,
      glass: false,
    ),
  ]) {
    testWidgets(
      'Stage 8A responsive and accessibility check: ${variant.name}',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final reader = FakeLibrarySeatReader()
          ..onAreas = (() async => const [
            LibraryArea('21', '二层北区', '图书馆二层'),
            LibraryArea('31', '三层北区', '图书馆三层'),
            LibraryArea('32', '三层南区', '图书馆三层'),
            LibraryArea('33', '三层西A区', '图书馆三层'),
            LibraryArea('34', '三层西B区', '图书馆三层'),
            LibraryArea('35', '三层西C区', '图书馆三层'),
          ])
          ..onSeats = (_, _) async => [
            seat(id: '1', label: '3N001', x: 18, y: 24),
            seat(id: '2', label: '3N002', x: 48, y: 24),
          ];

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8, 0),
            dark: variant.dark,
            scale: variant.scale,
            highContrast: variant.highContrast,
            disableAnimations: variant.disableAnimations,
            settings: AppearanceSettings(glass: variant.glass),
          ),
        );
        await tester.pumpAndSettle();

        // Check 2F schematic on narrow 320px + scaled typography.
        await reveal(
          tester,
          find.byKey(const ValueKey('library-floor-card-图书馆二层')),
        );
        await tester.tap(
          find.byKey(const ValueKey('library-floor-card-图书馆二层')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-zone-north')),
          findsOneWidget,
        );

        // Return to Level 1 and verify 3F schematic + Level 3 map & grid.
        await reveal(
          tester,
          find.byKey(const ValueKey('library-back-to-floors')),
        );
        await tester.tap(find.byKey(const ValueKey('library-back-to-floors')));
        await tester.pumpAndSettle();

        await reveal(
          tester,
          find.byKey(const ValueKey('library-floor-card-图书馆三层')),
        );
        await tester.tap(
          find.byKey(const ValueKey('library-floor-card-图书馆三层')),
        );
        await tester.pumpAndSettle();
        await reveal(
          tester,
          find.byKey(const ValueKey('library-zone-westC-east')),
        );
        await tester.tap(find.byKey(const ValueKey('library-zone-westC-east')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-floor-map-viewport')),
          findsOneWidget,
        );

        await reveal(tester, find.byKey(const ValueKey('library-view-grid')));
        await tester.tap(find.byKey(const ValueKey('library-view-grid')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-seat-search')),
          findsOneWidget,
        );

        await reveal(
          tester,
          find.byKey(const ValueKey('library-level3-locator')),
        );
        await tester.tap(find.byKey(const ValueKey('library-level3-locator')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-floor-schematic-canvas')),
          findsOneWidget,
        );

        await reveal(
          tester,
          find.byKey(const ValueKey('library-breadcrumb-floors')),
        );
        await tester.tap(
          find.byKey(const ValueKey('library-breadcrumb-floors')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library-floor-card-图书馆二层')),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    '200-seat maps stay disjoint with sparse and coincident coordinates',
    () {
      for (final (points, width) in [
        (
          [
            for (var i = 0; i < 199; i++) (2.0 + i * .18, 45.0 + i % 2 * .01),
            (99.0, 47.0),
          ],
          340.0,
        ),
        (
          [
            for (var i = 0; i < 193; i++)
              (3.0 + i % 20 * 4.5, 3.0 + i ~/ 20 * 9),
            for (var i = 0; i < 6; i++) (3.0, 3.0),
            (3.01, 3.0),
          ],
          480.0,
        ),
        (List.filled(200, (50.0, 50.0)), 1.0),
      ]) {
        final layout = computeLibraryFloorMapLayout([
          for (final (i, (x, y)) in points.indexed)
            seat(id: 'seat-$i', label: 'Seat $i', x: x, y: y),
        ], width);
        expect(layout.positions.toSet(), hasLength(200));
        expect(layout.sizes, hasLength(200));
        expect(
          layout.sizes.every((size) => size.isFinite && !size.isEmpty),
          isTrue,
        );
        final rects = [
          for (final (i, size) in layout.sizes.indexed)
            Rect.fromCenter(
              center: layout.positions[i],
              width: size.width,
              height: size.height,
            ),
        ];
        for (var i = 0; i < rects.length; i++) {
          expect(
            rects.skip(i + 1).any(rects[i].overlaps),
            isFalse,
            reason: 'seat $i',
          );
        }
      }
    },
  );

  test(
    'Stage 8C isotropic layout keeps 西A区 compact and 南区 cloverleaf/edge rows square without overlap',
    () {
      final westASeats = <LibrarySeat>[
        for (var i = 0; i < 24; i++) ...[
          seat(
            id: 'wa_n_$i',
            label: '5WA${(i * 2 + 2).toString().padLeft(3, '0')}',
            x: 6.0 + i * 3.8,
            y: 55.0,
          ),
          seat(
            id: 'wa_s_$i',
            label: '5WA${(i * 2 + 1).toString().padLeft(3, '0')}',
            x: 6.0 + i * 3.8,
            y: 62.0,
          ),
        ],
      ];

      final westALayout = computeLibraryFloorMapLayout(westASeats, 340);
      expect(westALayout.canvasHeight, lessThan(180.0));
      final rowGap = (westALayout.positions[1].dy - westALayout.positions[0].dy)
          .abs();
      expect(rowGap, lessThan(35.0));
      for (final size in westALayout.sizes) {
        expect((size.width - size.height).abs(), lessThan(0.01));
      }
      for (var i = 0; i < westALayout.positions.length; i++) {
        final ri = Rect.fromCenter(
          center: westALayout.positions[i],
          width: westALayout.sizes[i].width,
          height: westALayout.sizes[i].height,
        );
        for (var j = i + 1; j < westALayout.positions.length; j++) {
          final rj = Rect.fromCenter(
            center: westALayout.positions[j],
            width: westALayout.sizes[j].width,
            height: westALayout.sizes[j].height,
          );
          expect(ri.overlaps(rj), false);
        }
      }

      // 南区 fixture: symmetric 4-seat cloverleaf (phys dx == dy => y% span = 1.72 * x% span),
      // main study block, and dense window edge strip.
      const cloverStepX = 3.0;
      const cloverStepY = cloverStepX * LibrarySeatFloorMap.schoolCanvasAspect;
      final southSeats = <LibrarySeat>[
        // Main block
        for (var r = 0; r < 4; r++)
          for (var c = 0; c < 6; c++)
            seat(
              id: 'sm_${r}_$c',
              label: '5S${(60 + r * 6 + c).toString().padLeft(3, '0')}',
              x: 24.0 + c * 4.2,
              y: 20.0 + r * 6.5,
            ),
        // Cloverleaf 4-seat table cluster
        seat(id: 'sc_0', label: '5S033', x: 40.0, y: 60.0),
        seat(id: 'sc_1', label: '5S034', x: 40.0 + cloverStepX, y: 60.0),
        seat(id: 'sc_2', label: '5S031', x: 40.0, y: 60.0 + cloverStepY),
        seat(
          id: 'sc_3',
          label: '5S032',
          x: 40.0 + cloverStepX,
          y: 60.0 + cloverStepY,
        ),
        // Dense bottom window row
        for (var c = 0; c < 12; c++)
          seat(
            id: 'sd_$c',
            label: '5S${(100 + c).toString().padLeft(3, '0')}',
            x: 56.0 + c * 2.1,
            y: 86.0,
          ),
      ];

      final southLayout = computeLibraryFloorMapLayout(southSeats, 340);
      for (final size in southLayout.sizes) {
        final aspect = size.width / size.height;
        expect(aspect, inInclusiveRange(0.85, 1.18));
      }
      final cloverDx =
          (southLayout.positions[25].dx - southLayout.positions[24].dx).abs();
      final cloverDy =
          (southLayout.positions[26].dy - southLayout.positions[24].dy).abs();
      expect((cloverDy / cloverDx - 1.0).abs(), lessThan(0.05));
      for (var i = 0; i < southLayout.positions.length; i++) {
        final ri = Rect.fromCenter(
          center: southLayout.positions[i],
          width: southLayout.sizes[i].width,
          height: southLayout.sizes[i].height,
        );
        for (var j = i + 1; j < southLayout.positions.length; j++) {
          final rj = Rect.fromCenter(
            center: southLayout.positions[j],
            width: southLayout.sizes[j].width,
            height: southLayout.sizes[j].height,
          );
          expect(ri.overlaps(rj), false);
        }
      }
    },
  );

  testWidgets(
    'Stage 8C aligns breadcrumb segments, groups controls by function, and keeps 西A区 labels consistent across zoom',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final westASeats = <LibrarySeat>[
        for (var i = 0; i < 24; i++) ...[
          seat(
            id: 'wa_n_$i',
            label: '5WA${(i * 2 + 2).toString().padLeft(3, '0')}',
            x: 6.0 + i * 3.8,
            y: 55.0,
          ),
          seat(
            id: 'wa_s_$i',
            label: '5WA${(i * 2 + 1).toString().padLeft(3, '0')}',
            x: 6.0 + i * 3.8,
            y: 62.0,
          ),
        ],
      ];

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async => const [
          LibraryArea('51', '五层西A区', '图书馆五层'),
          LibraryArea('52', '五层南区', '图书馆五层'),
          LibraryArea('53', '五层北区', '图书馆五层'),
        ])
        ..onSeats = ((_, _) async => westASeats);

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          dark: true,
          now: () => DateTime(2026, 11, 20, 9, 0),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('library-floor-card-图书馆五层')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-zone-westA')));
      await tester.pumpAndSettle();

      // 1. Breadcrumb segments share the same vertical center line.
      final crumbAllY = tester.getCenter(find.text('全部楼层')).dy;
      final crumbFloorY = tester.getCenter(find.text('图书馆五层')).dy;
      final crumbAreaY = tester.getCenter(find.text('五层西A区')).dy;
      final barCenterY = tester
          .getCenter(find.byKey(const ValueKey('library-breadcrumb-area')))
          .dy;
      expect((crumbAllY - crumbFloorY).abs(), lessThanOrEqualTo(1.5));
      expect((crumbFloorY - crumbAreaY).abs(), lessThanOrEqualTo(1.5));
      expect((crumbAllY - barCenterY).abs(), lessThanOrEqualTo(1.5));

      // 2. Controls card orders Location -> Date/Time -> Status & Only-Available.
      final locatorRect = tester.getRect(
        find.byKey(const ValueKey('library-level3-locator')),
      );
      final viewToggleRect = tester.getRect(
        find.byKey(const ValueKey('library-view-grid')),
      );
      final areaPickerRect = tester.getRect(
        find.byKey(const ValueKey('library-area-picker')),
      );
      final todayCenterY = tester.getCenter(find.text('今天')).dy;
      final tomorrowCenterY = tester.getCenter(find.text('明天')).dy;
      final datePickerRect = tester.getRect(
        find.byKey(const ValueKey('library-date-picker')),
      );
      final timePickerRect = tester.getRect(
        find.byKey(const ValueKey('library-time-picker')),
      );
      final statsRect = tester.getRect(find.text('共 48 席'));
      final onlyAvailRect = tester.getRect(
        find.byKey(const ValueKey('library-only-available-toggle')),
      );

      expect(
        (locatorRect.center.dy - viewToggleRect.center.dy).abs(),
        lessThan(8.0),
      );
      expect(areaPickerRect.bottom, lessThanOrEqualTo(locatorRect.top));
      for (final (mode, icon, tooltip) in [
        ('map', AppIcons.map, '平面选座图'),
        ('grid', AppIcons.grid, '紧凑网格'),
      ]) {
        final finder = find.byKey(ValueKey('library-view-$mode'));
        final button = tester.widget<IconButton>(finder);
        expect((button.icon as AppIcon).icon, icon);
        expect(button.tooltip, tooltip);
        expect(
          tester.getSize(finder).shortestSide,
          greaterThanOrEqualTo(AppLayout.minTap),
        );
      }
      expect(find.text('地图'), findsNothing);
      expect(find.text('网格'), findsNothing);
      for (final action in ['in', 'out', 'fit']) {
        final size = tester.getSize(
          find.byKey(ValueKey('library-map-zoom-$action')),
        );
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      expect(areaPickerRect.bottom, lessThan(datePickerRect.top));
      expect(
        (todayCenterY - datePickerRect.center.dy).abs(),
        lessThanOrEqualTo(1.5),
      );
      expect(
        (tomorrowCenterY - datePickerRect.center.dy).abs(),
        lessThanOrEqualTo(1.5),
      );
      expect(datePickerRect.bottom, lessThan(timePickerRect.top));
      expect(timePickerRect.bottom, lessThan(statsRect.top));
      expect(timePickerRect.bottom, lessThan(onlyAvailRect.top));
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byType(FilterChip), findsNothing);

      // 3. Dense 西A区 suppresses crowded labels consistently at 1.0x and reveals cleanly on zoom.
      expect(_paintedFloorMapLabels(tester), isEmpty);

      await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
      await tester.pumpAndSettle();
      expect(
        _paintedFloorMapLabels(tester),
        containsAll([
          _floorMapSeatRect(tester, '5WA001').center,
          _floorMapSeatRect(tester, '5WA048').center,
        ]),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'library login silently reuses active CAS session without opening webpage',
    variant: androidOnly,
    (tester) async {
      var hasSavedCalls = 0;
      var takeForRecoveryCalls = 0;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'hasReadySaved') {
          hasSavedCalls++;
          return false;
        }
        if (call.method == 'takeForRecovery') {
          takeForRecoveryCalls++;
          return null;
        }
        return null;
      });
      var loggedIn = false;
      var openerCalls = 0;
      final reuseGate = Completer<LibraryReuseResult>();
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() => reuseGate.future)
        ..onSeats = ((_, _) async => [seat(id: '10', label: '2N010')]);

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return false;
          },
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 1);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('需要登录学校账号'), findsNothing);

      loggedIn = true;
      reuseGate.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();
      expect(reader.reuseCalls, 1);
      expect(openerCalls, 0);
      expect(hasSavedCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
        SnackBarBehavior.floating,
      );
      expect(find.text('二层'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'library official page stays covered when loading completes during exit',
    variant: androidOnly,
    (tester) async {
      final previous =
          InAppWebViewPlatform.instance ?? CampusLoginTestPlatform();
      final platform = CampusLoginTestPlatform();
      InAppWebViewPlatform.instance = platform;
      addTearDown(() => InAppWebViewPlatform.instance = previous);
      await tester.pumpWidget(wrapLibraryPage(FakeLibrarySeatReader()));
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('library-official-button'));
      final reveal = find.byKey(
        const ValueKey('library-seat-open-school-page'),
      );
      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final view = platform.views.single;
      final url = WebUri(SchoolEndpoints.librarySeatHome);
      expect(find.byType(InAppWebView), findsNothing);
      view.params.onLoadStop!(view.web, url);
      await tester.pump();
      expect(find.byType(InAppWebView), findsOneWidget);
      view.params.onLoadStart!(view.web, url);
      await tester.pump();
      expect(reveal, findsOneWidget);

      await tester.tap(find.text('返回应用'));
      await tester.pump();
      view.params.onLoadStop!(view.web, url);
      await tester.pump(const Duration(milliseconds: 16));
      expect(reveal, findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.byType(InAppWebView, skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView, skipOffstage: false), findsNothing);

      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(reveal);
      await tester.pump();
      expect(find.byType(InAppWebView), findsOneWidget);
      expect(platform.views, hasLength(2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'leaving the library query while its reader resets cancels official navigation',
    variant: androidOnly,
    (tester) async {
      await tester.pumpWidget(wrapLibraryPage(FakeLibrarySeatReader()));
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      final reader = FakeLibrarySeatReader()..pendingReset = gate;
      var opened = false;
      final route = MaterialPageRoute<void>(
        builder: (_) => LibrarySeatQueryPage(
          reader: reader,
          officialPageBuilder: (_) {
            opened = true;
            return const Scaffold();
          },
        ),
      );
      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).push(route),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-official-button')));
      await tester.pump();
      expect(reader.resetCount, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(route.animation!.status, AnimationStatus.reverse);
      gate.complete();
      await tester.pumpAndSettle();
      expect(opened, isFalse);
      expect(find.byType(LibrarySeatQueryPage), findsOneWidget);
    },
  );

  testWidgets(
    'library official login auto-closes after seatMenu succeeds and loads seat status',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      var loggedIn = false;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onSeats = ((_, _) async => [seat(id: '11', label: '2N011')]);

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();
      expect(reader.reuseCalls, 1);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('需要登录学校账号'), findsOneWidget);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(
        tester
            .widget<CampusLoginPage>(find.byType(CampusLoginPage))
            .recoverSavedCredentials,
        isFalse,
      );
      expect(find.text('学校官方页面 · 图书馆座位预约'), findsOneWidget);

      final view = platform.views.single;
      loggedIn = true;
      view.controller.ready = true;
      view.visit(SchoolEndpoints.librarySeatHome);
      await tester.pumpAndSettle();
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'expired library read opens saved recovery and reissues only the read',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final credentialCalls = <String>[];
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        credentialCalls.add(call.method);
        return call.method == 'hasReadySaved' ? true : null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      var reads = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          reads++;
          throw LibraryReadFailure.login;
        });
      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(reader.reuseCalls, 1);
      expect(reads, 1);
      expect(
        tester
            .widget<CampusLoginPage>(find.byType(CampusLoginPage))
            .recoverSavedCredentials,
        isTrue,
      );
      final view = platform.views.single;
      view.controller.ready = true;
      view.visit(SchoolEndpoints.librarySeatHome);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(credentialCalls, ['hasReadySaved']);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'three confirmations then interrupted classroom login pauses fresh library reads',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final recovery = SyntheticRecovery(tester);
      await tester.pumpWidget(wrapLibraryPage(FakeLibrarySeatReader()));
      await tester.pumpAndSettle();
      await tester.runAsync(() => rootBundle.loadString('assets/classroom.js'));
      final context = tester.element(find.byType(LibrarySeatQueryPage));
      for (var i = 0; i < 4; i++) {
        final login = openCampusLogin(
          context,
          target: CampusLoginTarget.classroom,
          reason: '合成录播',
          recoverSavedCredentials: true,
        );
        final other = openCampusLogin(
          context,
          target: CampusLoginTarget.library,
          reason: '合成图书馆',
          recoverSavedCredentials: true,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(platform.views, hasLength(i + 1));
        await recovery.authenticate(
          tester,
          platform.views.last,
          interrupt: i == 3,
        );
        if (i == 3) Navigator.of(context).pop(false);
        await tester.pumpAndSettle();
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(await login, i != 3);
        expect(await other, isFalse);
      }
      expect(recovery.ready, isFalse);
      final before = recovery.calls.length;
      await tester.pumpWidget(const SizedBox());
      final reader = FakeLibrarySeatReader()
        ..onAreas = () async => throw LibraryReadFailure.login;
      await tester.pumpWidget(wrapLibraryPage(reader));
      await tester.pumpAndSettle();
      expect(recovery.calls.skip(before), ['hasReadySaved']);
      expect(platform.views, hasLength(4));
      expect(recovery.submits, 4);
      expect(find.text('需要登录学校账号'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'L3 library SMS resumes one read without replay',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final recovery = SyntheticRecovery(tester);
      var reads = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          reads++;
          throw LibraryReadFailure.login;
        });
      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(reader.reuseCalls, 1);
      expect(reads, 1);
      expect(
        tester
            .widget<CampusLoginPage>(find.byType(CampusLoginPage))
            .recoverSavedCredentials,
        isTrue,
      );
      final view = platform.views.single;
      await recovery.authenticate(tester, view, library: true, sms: true);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(recovery.submits, 1);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'library login cancellation leaves state clean with zero writes or notice',
    variant: androidOnly,
    (tester) async {
      var areaCalls = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          throw LibraryReadFailure.login;
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async => false,
        ),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      await tester.tap(find.text('登录校园账号'));
      await tester.pumpAndSettle();
      expect(reader.reuseCalls, 2);
      expect(areaCalls, 1);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final saved in [false, true]) {
    testWidgets(
      'interrupted reservation checks bookings first after login without retrying the write saved=$saved',
      variant: androidOnly,
      (tester) async {
        final platform = CampusLoginTestPlatform();
        final previous = InAppWebViewPlatform.instance;
        InAppWebViewPlatform.instance = platform;
        if (previous != null) {
          addTearDown(() => InAppWebViewPlatform.instance = previous);
        }
        final recovery = SyntheticRecovery(tester);
        var loggedIn = true;
        var reserveCount = 0;
        var openerCalls = 0;
        final recoveryReads = <String>[];
        final reader = FakeLibrarySeatReader()
          ..onAreas = (() async => const [LibraryArea('32', '二层北区', '二层')])
          ..onSeats = ((_, _) async {
            if (!loggedIn) throw LibraryReadFailure.login;
            if (reserveCount != 0) recoveryReads.add('seats');
            return [seat(id: '100', label: 'N001')];
          })
          ..onBookings = ((begin, end, page) async {
            recoveryReads.add(
              'bookings:${isoDate(begin)}:${isoDate(end)}:$page',
            );
            return LibraryBookingPage(const [], false, page: page);
          })
          ..onReuseSession = (() async {
            loggedIn = true;
            return saved
                ? LibraryReuseResult.authentication
                : LibraryReuseResult.ready;
          })
          ..onReserve = ((_, _, _, _) async {
            reserveCount++;
            loggedIn = false;
            return const LibraryWriteResult(LibraryWriteStatus.login);
          });

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8, 0),
            loginOpener: saved
                ? null
                : (_, _) async {
                    openerCalls++;
                    return false;
                  },
          ),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);
        await reveal(tester, find.text('N001'));
        await tester.tap(find.text('N001'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('核对预约'));
        await tester.tap(find.text('核对预约'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('提交预约'));
        await tester.pumpAndSettle();

        expect(reserveCount, 1);
        expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);
        await tester.tap(find.text('登录校园账号').last);
        if (saved) {
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          await recovery.authenticate(
            tester,
            platform.views.single,
            library: true,
          );
        } else {
          expect(recovery.calls, isEmpty);
        }
        await tester.pumpAndSettle();

        expect(reader.reuseCalls, 1);
        expect(openerCalls, 0);
        expect(reserveCount, 1);
        expect(reader.cancelCalls, 0);
        expect(recoveryReads, ['bookings:2026-10-05:2026-10-11:1']);
        expect(find.text('校园账号登录成功，正在核对预约记录'), findsOneWidget);
        expect(find.text('登录状态已中断，已停止本次提交'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'interrupted cancellation reloads bookings after login without repeating the write',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final recovery = SyntheticRecovery(tester);
      final reads = <(DateTime, DateTime, int)>[];
      final reader = FakeLibrarySeatReader()
        ..onBookings = ((begin, end, page) async {
          reads.add((begin, end, page));
          if (reads.length == 2) throw LibraryReadFailure.unavailable;
          return LibraryBookingPage([cancellationFixture], false, page: page);
        })
        ..onCancelBooking = ((_) async =>
            const LibraryWriteResult(LibraryWriteStatus.login));
      await tester.pumpWidget(wrapLibraryPage(reader));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('取消预约'));
      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认取消'));
      await tester.pumpAndSettle();
      expect(reader.cancelCalls, 1);
      expect(reads, hasLength(1));
      await reveal(tester, find.text('登录校园账号'));
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await recovery.authenticate(tester, platform.views.single, library: true);
      await tester.pumpAndSettle();
      expect(reads, [reads.first, reads.first]);
      await reveal(tester, find.text('重试核对'));
      await tester.tap(find.text('重试核对'));
      await tester.pumpAndSettle();
      expect(reads, [reads.first, reads.first, reads.first]);
      expect(reader.cancelCalls, 1);
      expect(reader.reserveCalls, 0);
      expect(find.text('重试核对'), findsNothing);
      expect(find.text('学校会话已失效'), findsNothing);
      await reveal(tester, find.text('取消预约'));
      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();
      expect(find.text('确认取消'), findsOneWidget);
      expect(reader.cancelCalls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'clearSession mid-authentication discards stale reuse and login result',
    variant: androidOnly,
    (tester) async {
      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-lib-auth-race-'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(
        CampusNativeLogin.schoolChannel,
        (call) async => null,
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        await folder!.delete(recursive: true);
      });

      final reuseCompleter = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var reuseDispatch = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          throw LibraryReadFailure.login;
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return reuseDispatch == 1
              ? Future.value(LibraryReuseResult.cancelled)
              : reuseCompleter.future;
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.runAsync(
        tester.container().read(schoolSessionControllerProvider).clearSession,
      );
      reuseCompleter.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();

      expect(openerCalls, 0);
      expect(areaCalls, 1);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Stage 3 library focus ticket and selected capsule honor liquid glass across light/dark 320dp 2.0x, degradation modes, reduced motion, and button states',
    variant: androidOnly,
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final reserveCompleter = Completer<LibraryWriteResult>();
      final cancelCompleter = Completer<LibraryWriteResult>();
      var officialOpened = 0;
      var officialPageCounted = false;

      final reader = FakeLibrarySeatReader();
      reader.onSeats = (_, _) async => [seat(id: '1', label: '2N001')];
      reader.onBookings = (_, _, page) async => const LibraryBookingPage(
        [
          LibraryBooking(
            '7101',
            '二层北区',
            '2N001',
            '2099-10-10 09:00',
            '2099-10-10 12:00',
            2 | 1024,
          ),
          LibraryBooking(
            '7102',
            '二层北区',
            '2N002',
            '2026-10-10 07:30',
            '2026-10-10 10:30',
            4 | 64,
          ),
          LibraryBooking(
            '7103',
            '三层南区',
            '3S001',
            '2026-10-08 14:00',
            '2026-10-08 18:00',
            128,
          ),
        ],
        false,
        page: 1,
        totalCount: 3,
      );
      reader.onReserve = (_, _, _, _) => reserveCompleter.future;
      reader.onCancelBooking = (_) => cancelCompleter.future;

      Future<void> pumpConfig({
        bool dark = false,
        double scale = 2.0,
        bool highContrast = false,
        bool disableAnimations = false,
        AppearanceSettings settings = const AppearanceSettings(),
      }) {
        return tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 8, 0),
            dark: dark,
            scale: scale,
            highContrast: highContrast,
            disableAnimations: disableAnimations,
            settings: settings,
            officialPageBuilder: (context) {
              if (!officialPageCounted) {
                officialPageCounted = true;
                officialOpened++;
              }
              return Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('返回测试'),
                  ),
                ),
              );
            },
          ),
        );
      }

      // 1. Selected seat capsule: light/dark 320dp 2.0x, degradation & reduced motion.
      await pumpConfig(dark: false, scale: 2.0);
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      await reveal(tester, find.text('2N001'));
      await tester.tap(find.text('2N001'));
      await tester.pumpAndSettle();

      final capsuleFinder = find.byKey(
        const ValueKey('library-selected-capsule'),
      );
      void expectCapsule({
        required bool expectedLiquid,
        required String reason,
      }) {
        expectLibraryLiquidSurface(
          tester,
          surfaceRoot: capsuleFinder,
          blurKey: const ValueKey('library-selected-blur'),
          expectedRadius: AppRadius.card,
          expectedLiquid: expectedLiquid,
          maxWidth: 520,
          expectedWidth: 288,
          foregroundFinders: [
            find.text('二层北区 · 2N001'),
            find.text('核对预约'),
            find.byTooltip('清除选择'),
          ],
          reason: reason,
        );
      }

      expectCapsule(expectedLiquid: true, reason: 'capsule-light-2.0x');

      await pumpConfig(dark: true, scale: 2.0);
      await tester.pumpAndSettle();
      expectCapsule(expectedLiquid: true, reason: 'capsule-dark-2.0x');

      const modes = [
        (
          name: 'reduced',
          highContrast: false,
          disableAnimations: true,
          settings: AppearanceSettings(),
          liquid: true,
        ),
        (
          name: 'blur-off',
          highContrast: false,
          disableAnimations: false,
          settings: AppearanceSettings(blur: false),
          liquid: false,
        ),
        (
          name: 'glass-off',
          highContrast: false,
          disableAnimations: false,
          settings: AppearanceSettings(glass: false),
          liquid: false,
        ),
        (
          name: 'system-contrast',
          highContrast: true,
          disableAnimations: false,
          settings: AppearanceSettings(),
          liquid: false,
        ),
      ];

      for (final mode in modes) {
        await pumpConfig(
          dark: true,
          scale: 2.0,
          highContrast: mode.highContrast,
          disableAnimations: mode.disableAnimations,
          settings: mode.settings,
        );
        await tester.pumpAndSettle();
        expectCapsule(
          expectedLiquid: mode.liquid,
          reason: 'capsule-${mode.name}',
        );
      }

      // 2. Capsule button enabled -> disabled during pending submit -> cleared after outcome.
      await pumpConfig(dark: false, scale: 1.0);
      await tester.pumpAndSettle();

      IconButton capsuleClearButton() => tester.widget<IconButton>(
        find.descendant(
          of: capsuleFinder,
          matching: find.byWidgetPredicate(
            (w) => w is IconButton && w.tooltip == '清除选择',
          ),
        ),
      );

      FilledButton capsuleConfirmButton() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.descendant(of: capsuleFinder, matching: find.text('核对预约')),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );

      expect(capsuleClearButton().onPressed, isNotNull);
      expect(capsuleConfirmButton().onPressed, isNotNull);

      await tester.tap(
        find.descendant(of: capsuleFinder, matching: find.text('核对预约')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('提交预约'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(reader.reserveCalls, 1);
      expectCapsule(expectedLiquid: true, reason: 'capsule-submitting');
      expect(capsuleClearButton().onPressed, isNull);
      expect(capsuleConfirmButton().onPressed, isNull);

      reserveCompleter.complete(
        const LibraryWriteResult(LibraryWriteStatus.rejected, message: '合成拒绝'),
      );
      await tester.pumpAndSettle();
      expect(capsuleFinder, findsNothing);

      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // 3. Focus booking ticket: light/dark 320dp 2.0x, degradation & reduced motion.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('我的预约'));
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();

      final focus7101 = find.byKey(
        const ValueKey('library-booking-focus-7101'),
      );
      final focus7102 = find.byKey(
        const ValueKey('library-booking-focus-7102'),
      );
      final history7103 = find.byKey(
        const ValueKey('library-booking-history-7103'),
      );

      void expectFocus7101({
        required bool expectedLiquid,
        required String reason,
        bool includeButtons = true,
      }) {
        expectLibraryLiquidSurface(
          tester,
          surfaceRoot: focus7101,
          blurKey: const ValueKey('library-booking-blur-7101'),
          expectedRadius: AppRadius.focus,
          expectedLiquid: expectedLiquid,
          expectedWidth: 288,
          foregroundFinders: [
            find.text('二层北区 · 2N001'),
            if (includeButtons) ...[find.text('取消预约'), find.text('官方预约页')],
          ],
          reason: reason,
        );
      }

      await pumpConfig(dark: false, scale: 2.0);
      await tester.pumpAndSettle();
      await reveal(tester, focus7101);
      expectFocus7101(expectedLiquid: true, reason: 'focus-light-2.0x');

      await pumpConfig(dark: true, scale: 2.0);
      await tester.pumpAndSettle();
      await reveal(tester, focus7101);
      expectFocus7101(expectedLiquid: true, reason: 'focus-dark-2.0x');

      for (final mode in modes) {
        await pumpConfig(
          dark: true,
          scale: 2.0,
          highContrast: mode.highContrast,
          disableAnimations: mode.disableAnimations,
          settings: mode.settings,
        );
        await tester.pumpAndSettle();
        await reveal(tester, focus7101);
        expectFocus7101(
          expectedLiquid: mode.liquid,
          reason: 'focus-${mode.name}',
        );
      }

      // 4. Focus ticket buttons, non-cancellable ticket, plain history row, and busy state.
      await pumpConfig(dark: false, scale: 1.0);
      await tester.pumpAndSettle();
      await reveal(tester, focus7101);

      OutlinedButton focusCancelButton() => tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.descendant(of: focus7101, matching: find.text('取消预约')),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
        ),
      );

      TextButton focusOfficialButton() => tester.widget<TextButton>(
        find.ancestor(
          of: find.descendant(of: focus7101, matching: find.text('官方预约页')),
          matching: find.byWidgetPredicate((w) => w is TextButton),
        ),
      );

      expect(focusCancelButton().onPressed, isNotNull);
      expect(focusOfficialButton().onPressed, isNotNull);

      await reveal(
        tester,
        find.descendant(of: focus7101, matching: find.text('官方预约页')),
      );
      await tester.tap(
        find.descendant(of: focus7101, matching: find.text('官方预约页')),
      );
      await tester.pumpAndSettle();
      expect(officialOpened, 1);
      await tester.tap(find.text('返回测试'));
      await tester.pumpAndSettle();

      await reveal(tester, focus7102);
      expectLibraryLiquidSurface(
        tester,
        surfaceRoot: focus7102,
        blurKey: const ValueKey('library-booking-blur-7102'),
        expectedRadius: AppRadius.focus,
        expectedLiquid: true,
        expectedWidth: 288,
        foregroundFinders: [find.text('二层北区 · 2N002'), find.text('官方预约页')],
        reason: 'focus-non-cancellable',
      );
      expect(
        find.descendant(of: focus7102, matching: find.text('取消预约')),
        findsNothing,
      );

      await reveal(tester, history7103);
      expect(
        find.descendant(
          of: history7103,
          matching: find.byType(LiquidGlassSurface),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: history7103, matching: find.byType(AcrylicSurface)),
        findsNothing,
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
      await tester.pumpAndSettle();
      await reveal(tester, focus7101);
      await reveal(
        tester,
        find.descendant(of: focus7101, matching: find.text('取消预约')),
      );
      await tester.tap(
        find.descendant(of: focus7101, matching: find.text('取消预约')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(reader.cancelCalls, 1);
      expectFocus7101(
        expectedLiquid: true,
        reason: 'focus-busy',
        includeButtons: false,
      );
      expect(
        find.descendant(of: focus7101, matching: find.text('取消预约')),
        findsNothing,
      );
      expect(
        find.descendant(of: focus7101, matching: find.text('官方预约页')),
        findsNothing,
      );

      cancelCompleter.complete(
        const LibraryWriteResult(LibraryWriteStatus.rejected),
      );
      await tester.pumpAndSettle();

      await reveal(tester, focus7101);
      expect(
        find.descendant(of: focus7101, matching: find.text('取消预约')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: focus7101, matching: find.text('官方预约页')),
        findsOneWidget,
      );
      expect(focusCancelButton().onPressed, isNotNull);
      expect(focusOfficialButton().onPressed, isNotNull);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'displays campus network notice on both seats and bookings tabs at 320dp 2.0x dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final reader = FakeLibrarySeatReader();
        reader.onAreas = () async => const [LibraryArea('32', '二层北区', '二层')];
        reader.onBookings = (_, _, page) async =>
            LibraryBookingPage(const [], false, page: page);

        await tester.pumpWidget(
          wrapLibraryPage(reader, dark: dark, scale: 2.0, highContrast: dark),
        );
        await tester.pumpAndSettle();

        final noticeFinder = find.byKey(
          const ValueKey('library-campus-network-notice'),
        );
        expect(noticeFinder, findsOneWidget);
        expect(find.text('图书馆座位查询功能目前仅在校园网环境下开放'), findsOneWidget);
        final seatNoticeRect = tester.getRect(noticeFinder);
        expect(seatNoticeRect.left, greaterThanOrEqualTo(0));
        expect(seatNoticeRect.right, lessThanOrEqualTo(320));

        await tester.tap(find.text('我的预约'));
        await tester.pumpAndSettle();

        expect(noticeFinder, findsOneWidget);
        expect(find.text('图书馆座位查询功能目前仅在校园网环境下开放'), findsOneWidget);
        final bookingNoticeRect = tester.getRect(noticeFinder);
        expect(bookingNoticeRect.left, greaterThanOrEqualTo(0));
        expect(bookingNoticeRect.right, lessThanOrEqualTo(320));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'high-contrast floor map distinguishes five unselected states by shape without color across themes, zoom, legend and interactions',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final singleSeat = seat(id: 'same', label: '2N018', x: 50, y: 50);
      final denseBase = [
        for (var i = 0; i < 48; i++)
          (
            seat(
              id: 'd$i',
              label: '5WA${(i + 1).toString().padLeft(3, '0')}',
              x: 6.0 + (i % 24) * 3.8,
              y: 52.0 + (i ~/ 24) * 7.0,
            ),
            LibrarySeatStatus.available,
          ),
      ];
      final actions = <String>[];

      Future<Rect> pumpMap(
        List<(LibrarySeat, LibrarySeatStatus)> all, {
        required Brightness brightness,
        List<(LibrarySeat, LibrarySeatStatus)>? visible,
        String? selected,
        bool highContrast = true,
        double textScale = 1.0,
        Key? mapKey,
      }) async {
        await tester.pumpWidget(
          _wrapSeatMap(
            LibrarySeatFloorMap(
              key: mapKey,
              allSeats: all,
              visibleSeats: visible ?? all,
              selectedSeatId: selected,
              busy: false,
              onSelectSeat: (s) => actions.add('select ${s.id}'),
              onInspectPartial: (s) => actions.add('inspect ${s.id}'),
              onUnavailableTap: (s, st) => actions.add('${st.name} ${s.id}'),
            ),
            width: 320,
            brightness: brightness,
            highContrast: highContrast,
            textScale: textScale,
          ),
        );
        final layout = _floorMapPainter(tester).layout;
        return Rect.fromCenter(
          center: layout.positions.first,
          width: layout.sizes.first.width,
          height: layout.sizes.first.height,
        );
      }

      void expectLabelClear(
        Rect seatRect,
        List<Invocation> calls,
        List<Rect> labels,
      ) {
        final labelRect = labels.single;
        expect(seatRect.inflate(0.5).contains(labelRect.topLeft), isTrue);
        expect(seatRect.inflate(0.5).contains(labelRect.bottomRight), isTrue);
        var drrects = 0;
        for (final call in calls) {
          if (call.memberName == #drawDRRect && ++drrects > 1) {
            final hole = (call.positionalArguments[1] as RRect).outerRect;
            expect(hole.inflate(0.1).contains(labelRect.topLeft), isTrue);
            expect(hole.inflate(0.1).contains(labelRect.bottomRight), isTrue);
          } else if (call.memberName != #drawRRect &&
              call.memberName != #drawDRRect) {
            expect(_seatDrawBounds(call)!.overlaps(labelRect), isFalse);
          }
        }
      }

      final mapFinder = find.byType(LibrarySeatFloorMap);
      for (final brightness in [Brightness.light, Brightness.dark]) {
        // 1. Identical seat & position: 5 unselected shapes differ without Paint, distinct from focus/hidden/selected.
        final labeledSigs = <String>{};
        late Rect rect;
        for (final status in LibrarySeatStatus.values) {
          FocusManager.instance.primaryFocus?.unfocus();
          rect = await pumpMap([(singleSeat, status)], brightness: brightness);
          final (:sig, :calls, :labels) = _seatCanvasSnapshot(tester, rect);
          expectLabelClear(rect, calls, labels);
          labeledSigs.add(sig);

          Focus.of(tester.element(_floorMapPaint)).requestFocus();
          await tester.pump();
          final focusedSig = _seatCanvasSnapshot(tester, rect).sig;
          expect(focusedSig, isNot(sig));
          expect(focusedSig.startsWith(sig), isTrue);
        }
        expect(labeledSigs, hasLength(LibrarySeatStatus.values.length));

        FocusManager.instance.primaryFocus?.unfocus();
        await pumpMap(
          [(singleSeat, LibrarySeatStatus.available)],
          visible: const [],
          brightness: brightness,
        );
        expect(
          labeledSigs,
          isNot(contains(_seatCanvasSnapshot(tester, rect).sig)),
        );
        await pumpMap(
          [(singleSeat, LibrarySeatStatus.available)],
          selected: singleSeat.id,
          brightness: brightness,
        );
        expect(
          labeledSigs,
          isNot(contains(_seatCanvasSnapshot(tester, rect).sig)),
        );

        // 2. High-contrast legend at 320dp 2.0x explains all 5 states and is non-interactive.
        actions.clear();
        await pumpMap(
          [(singleSeat, LibrarySeatStatus.available)],
          brightness: brightness,
          textScale: 2.0,
        );
        for (final status in LibrarySeatStatus.values) {
          final label = find.descendant(
            of: mapFinder,
            matching: find.text(LibrarySeatPalette.statusLabel(status)),
          );
          expect(label, findsOneWidget);
          expect(
            find.ancestor(of: label, matching: find.byType(InkWell)),
            findsNothing,
          );
          await tester.tap(label, warnIfMissed: false);
        }
        expect(actions, isEmpty);
        expect(tester.takeException(), isNull);

        // 3. Dense small seats at 320dp: same seat 0 differs at 1.0x (hidden label) and 225% (labeled).
        final denseKey = GlobalKey();
        final unlabeledSigs = <String>{};
        for (final status in LibrarySeatStatus.values) {
          final rect0 = await pumpMap(
            [(denseBase.first.$1, status), ...denseBase.skip(1)],
            brightness: brightness,
            mapKey: denseKey,
          );
          expect(rect0.width, lessThan(12.0));
          expect(_paintedFloorMapLabels(tester), isEmpty);
          unlabeledSigs.add(_seatCanvasSnapshot(tester, rect0).sig);
        }
        expect(unlabeledSigs, hasLength(LibrarySeatStatus.values.length));

        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(const ValueKey('library-map-zoom-in')));
          await tester.pumpAndSettle();
        }
        final zoomedSigs = <String>{};
        late Rect availableZoomedLabel;
        for (final status in LibrarySeatStatus.values) {
          final rect0 = await pumpMap(
            [(denseBase.first.$1, status), ...denseBase.skip(1)],
            brightness: brightness,
            mapKey: denseKey,
          );
          final (:sig, :calls, :labels) = _seatCanvasSnapshot(tester, rect0);
          expectLabelClear(rect0, calls, labels);
          if (status == LibrarySeatStatus.available) {
            availableZoomedLabel = labels.single;
          } else {
            expect(
              labels.single.height,
              greaterThan(availableZoomedLabel.height * 0.58),
            );
          }
          zoomedSigs.add(sig);
        }
        expect(zoomedSigs, hasLength(LibrarySeatStatus.values.length));

        // 4. Default mode keeps original 2-primitive geometry and omits high-contrast legend.
        final defaultSigs = <String>{};
        for (final status in LibrarySeatStatus.values) {
          rect = await pumpMap(
            [(singleSeat, status)],
            brightness: brightness,
            highContrast: false,
          );
          final (:sig, :calls, labels: _) = _seatCanvasSnapshot(tester, rect);
          expect(calls.map((c) => c.memberName), const [
            #drawRRect,
            #drawDRRect,
          ]);
          defaultSigs.add(sig);
        }
        expect(defaultSigs, hasLength(1));
        expect(
          find.descendant(of: mapFinder, matching: find.text('仅查看')),
          findsNothing,
        );
      }

      // 5. High-contrast taps and semantics remain intact across all 5 states + hidden seat.
      actions.clear();
      final items = [
        for (final (i, status) in LibrarySeatStatus.values.indexed)
          (seat(id: 's$i', label: 'S$i', x: 14 + i * 14.0, y: 50), status),
        (seat(id: 's5', label: 'S5', x: 84, y: 50), LibrarySeatStatus.closed),
      ];
      await pumpMap(
        items,
        visible: items.take(5).toList(),
        selected: 's0',
        brightness: Brightness.dark,
      );
      final layout = _floorMapPainter(tester).layout;
      for (var i = 0; i < 6; i++) {
        await tester.tapAt(
          tester
              .renderObject<RenderBox>(_floorMapPaint)
              .localToGlobal(layout.positions[i]),
        );
        await tester.pump();
      }
      expect(actions, [
        'select s0',
        'inspect s1',
        'occupied s2',
        'closed s3',
        'viewOnly s4',
      ]);
      expect(find.semantics.byLabel('S0，空闲').evaluate(), hasLength(1));
      expect(find.semantics.byLabel('S4，仅查看').evaluate(), hasLength(1));
      expect(find.semantics.byLabel('S5，不开放').evaluate(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (result, expectedTitle) in const [
    (LibraryReuseResult.network, '网络连接异常'),
    (LibraryReuseResult.timeout, '会话检查超时'),
    (LibraryReuseResult.unavailable, '图书馆服务暂不可用'),
    (LibraryReuseResult.forbidden, '当前账号暂无访问权限'),
    (LibraryReuseResult.unknown, '页面状态暂无法确认'),
  ]) {
    testWidgets(
      'non-auth reuse failure ${result.name} retains context, avoids login/credential read, and recovers on safe retry',
      variant: androidOnly,
      (tester) async {
        final platform = CampusLoginTestPlatform();
        final previous = InAppWebViewPlatform.instance;
        InAppWebViewPlatform.instance = platform;
        if (previous != null) {
          addTearDown(() => InAppWebViewPlatform.instance = previous);
        }
        var hasSavedCalls = 0;
        var takeForRecoveryCalls = 0;
        var saveCalls = 0;
        messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
          call,
        ) async {
          switch (call.method) {
            case 'hasReadySaved':
              hasSavedCalls++;
              return true;
            case 'takeForRecovery':
              takeForRecoveryCalls++;
              return null;
            case 'save':
              saveCalls++;
              return null;
            default:
              return null;
          }
        });

        var reuseResult = result;
        var failTomorrowSeats = true;
        String? lastArea;
        DateTime? lastDate;
        final reader = FakeLibrarySeatReader()
          ..onReuseSession = (() async => reuseResult)
          ..onSeats = ((area, date) async {
            lastArea = area;
            lastDate = date;
            if (date == DateTime(2026, 10, 11) && failTomorrowSeats) {
              throw LibraryReadFailure.login;
            }
            return [
              seat(
                id: date == DateTime(2026, 10, 11) ? '99' : '10',
                label: date == DateTime(2026, 10, 11) ? '2N099' : '2N010',
              ),
            ];
          });

        await tester.pumpWidget(
          wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
        );
        await tester.pumpAndSettle();
        await enterLibraryArea(tester);
        expect(find.text('2N010'), findsOneWidget);

        await tester.tap(find.text('明天'));
        await tester.pumpAndSettle();

        expect(reader.reuseCalls, 1);
        expect(hasSavedCalls, 0);
        expect(takeForRecoveryCalls, 0);
        expect(saveCalls, 0);
        expect(platform.views, isEmpty);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('library-reuse-failure-card')),
          findsOneWidget,
        );
        expect(find.text(expectedTitle), findsOneWidget);
        expect(find.text('需要登录学校账号'), findsNothing);
        expect(find.text('二层'), findsOneWidget);
        expect(find.text('二层北区'), findsOneWidget);
        expect(find.text('2026-10-11'), findsOneWidget);
        expect(reader.reserveCalls, 0);
        expect(reader.cancelCalls, 0);

        failTomorrowSeats = false;
        reuseResult = LibraryReuseResult.ready;
        await reveal(
          tester,
          find.byKey(const ValueKey('library-reuse-retry-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey('library-reuse-retry-button')),
        );
        await tester.pumpAndSettle();

        expect(reader.reuseCalls, 2);
        expect(takeForRecoveryCalls, 0);
        expect(saveCalls, 0);
        expect(platform.views, isEmpty);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('library-reuse-failure-card')),
          findsNothing,
        );
        expect(lastArea, '32');
        expect(lastDate, DateTime(2026, 10, 11));
        expect(find.text('2N099'), findsOneWidget);
        expect(reader.reserveCalls, 0);
        expect(reader.cancelCalls, 0);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'explicit manual login works after non-auth reuse failure without credential read or re-popup on cancel',
    variant: androidOnly,
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      var hasSavedCalls = 0;
      var takeForRecoveryCalls = 0;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'hasReadySaved') {
          hasSavedCalls++;
          return true;
        }
        if (call.method == 'takeForRecovery') {
          takeForRecoveryCalls++;
          return null;
        }
        return null;
      });

      var loggedIn = false;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() async => LibraryReuseResult.timeout);

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();

      expect(hasSavedCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(reader.reuseCalls, 1);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('会话检查超时'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('library-manual-login-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 1);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(
        tester
            .widget<CampusLoginPage>(find.byType(CampusLoginPage))
            .recoverSavedCredentials,
        isFalse,
      );
      expect(takeForRecoveryCalls, 0);

      // Cancel manual login -> no re-popup, stays on failure card.
      await tester.tap(find.byType(BackButton));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(reader.reuseCalls, 1);
      expect(takeForRecoveryCalls, 0);
      expect(find.text('会话检查超时'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);

      // Explicit manual login a second time succeeds and resumes read-only load.
      await tester.tap(
        find.byKey(const ValueKey('library-manual-login-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      final view = platform.views.last;
      loggedIn = true;
      view.controller.ready = true;
      view.visit(SchoolEndpoints.librarySeatHome);
      await tester.pumpAndSettle();

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      expect(find.text('二层'), findsOneWidget);
      expect(reader.reuseCalls, 1);
      expect(takeForRecoveryCalls, 0);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cancelled reuse result keeps state clean without popup, credential read or re-trigger',
    variant: androidOnly,
    (tester) async {
      var hasSavedCalls = 0;
      var takeForRecoveryCalls = 0;
      var openerCalls = 0;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'hasReadySaved') {
          hasSavedCalls++;
          return true;
        }
        if (call.method == 'takeForRecovery') {
          takeForRecoveryCalls++;
          return null;
        }
        return null;
      });

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async => throw LibraryReadFailure.login)
        ..onReuseSession = (() async => LibraryReuseResult.cancelled);

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(hasSavedCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(reader.reuseCalls, 1);
      expect(openerCalls, 0);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      expect(find.text('需要登录学校账号'), findsOneWidget);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(reader.reuseCalls, 2);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'write-interrupted non-auth reuse failure preserves context and safe retry verifies bookings with zero write replay',
    variant: androidOnly,
    (tester) async {
      var takeForRecoveryCalls = 0;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'takeForRecovery') {
          takeForRecoveryCalls++;
          return null;
        }
        return call.method == 'hasReadySaved' ? true : null;
      });

      // 1. Interrupted reservation -> forbidden reuse -> safe retry checks bookings only.
      var openerCalls = 0;
      var reuseResult = LibraryReuseResult.forbidden;
      final bookingReads = <String>[];
      final reserveReader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
        ..onReserve = ((_, _, _, _) async =>
            const LibraryWriteResult(LibraryWriteStatus.login))
        ..onReuseSession = (() async => reuseResult)
        ..onBookings = ((begin, end, page) async {
          bookingReads.add('${isoDate(begin)}:${isoDate(end)}:$page');
          return LibraryBookingPage(const [], false, page: page);
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reserveReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 8, 0),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('提交预约'));
      await tester.pumpAndSettle();

      expect(reserveReader.reserveCalls, 1);
      expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);
      await tester.tap(find.text('登录校园账号').last);
      await tester.pumpAndSettle();

      expect(reserveReader.reuseCalls, 1);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(reserveReader.reserveCalls, 1);
      expect(reserveReader.cancelCalls, 0);
      expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);
      expect(find.text('当前账号暂无访问权限'), findsOneWidget);
      expect(find.text('重试核对'), findsOneWidget);
      expect(find.text('手动登录'), findsOneWidget);

      reuseResult = LibraryReuseResult.ready;
      await tester.tap(
        find.byKey(const ValueKey('library-reuse-retry-button')),
      );
      await tester.pumpAndSettle();

      expect(reserveReader.reuseCalls, 2);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(reserveReader.reserveCalls, 1);
      expect(reserveReader.cancelCalls, 0);
      expect(bookingReads, ['2026-10-05:2026-10-11:1']);
      expect(find.text('登录状态已中断，已停止本次提交'), findsNothing);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );

      // 2. Interrupted cancellation -> network reuse -> safe retry checks bookings only.
      var cancelReuseResult = LibraryReuseResult.network;
      final cancelReads = <(DateTime, DateTime, int)>[];
      final cancelReader = FakeLibrarySeatReader()
        ..onBookings = ((begin, end, page) async {
          cancelReads.add((begin, end, page));
          return LibraryBookingPage([cancellationFixture], false, page: page);
        })
        ..onCancelBooking = ((_) async =>
            const LibraryWriteResult(LibraryWriteStatus.login))
        ..onReuseSession = (() async => cancelReuseResult);

      await tester.pumpWidget(
        wrapLibraryPage(
          cancelReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 8, 0),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('取消预约'));
      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认取消'));
      await tester.pumpAndSettle();

      expect(cancelReader.cancelCalls, 1);
      expect(cancelReads, hasLength(1));
      await reveal(tester, find.text('登录校园账号'));
      await tester.tap(find.text('登录校园账号'));
      await tester.pumpAndSettle();

      expect(cancelReader.reuseCalls, 1);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(cancelReader.cancelCalls, 1);
      expect(cancelReader.reserveCalls, 0);
      expect(find.text('学校会话已失效'), findsOneWidget);
      expect(find.text('网络连接异常'), findsOneWidget);
      expect(find.text('重试核对'), findsOneWidget);

      cancelReuseResult = LibraryReuseResult.ready;
      await reveal(
        tester,
        find.byKey(const ValueKey('library-reuse-retry-button')),
        delta: -180,
      );
      await tester.tap(
        find.byKey(const ValueKey('library-reuse-retry-button')),
      );
      await tester.pumpAndSettle();

      expect(cancelReader.reuseCalls, 2);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(cancelReader.cancelCalls, 1);
      expect(cancelReader.reserveCalls, 0);
      expect(cancelReads, [cancelReads.first, cancelReads.first]);
      expect(find.text('学校会话已失效'), findsNothing);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'reuse failure card wraps cleanly at 320dp 2.0x dark=$dark',
      variant: androidOnly,
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final reader = FakeLibrarySeatReader()
          ..onAreas = (() async => throw LibraryReadFailure.login)
          ..onReuseSession = (() async => LibraryReuseResult.timeout);

        await tester.pumpWidget(
          wrapLibraryPage(
            reader,
            now: () => DateTime(2026, 10, 10, 9),
            dark: dark,
            scale: 2.0,
            highContrast: dark,
            disableAnimations: dark,
          ),
        );
        await tester.pumpAndSettle();

        expect(reader.reuseCalls, 1);
        expect(find.text('会话检查超时'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('library-reuse-retry-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('library-manual-login-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('library-reuse-official-button')),
          findsOneWidget,
        );
        final cardRect = tester.getRect(
          find.byKey(const ValueKey('library-reuse-failure-card')),
        );
        expect(cardRect.left, greaterThanOrEqualTo(0));
        expect(cardRect.right, lessThanOrEqualTo(320));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'P4.1-O: embedded tab switch cancels manual reuse, drops late result after return, restores interactivity and retries cleanly',
    variant: androidOnly,
    (tester) async {
      final active = ValueNotifier<bool>(true);
      addTearDown(active.dispose);
      final firstReuse = Completer<LibraryReuseResult>();
      final secondReuse = Completer<LibraryReuseResult>();
      final thirdReuse = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var loggedIn = false;

      var reuseDispatch = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return switch (reuseDispatch) {
            1 => Future.value(LibraryReuseResult.cancelled),
            2 => firstReuse.future,
            3 => secondReuse.future,
            _ => thirdReuse.future,
          };
        });

      await tester.pumpWidget(
        wrapEmbeddedLibraryPage(
          reader,
          active: active,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);

      AppActionButton loginButton() => tester.widget<AppActionButton>(
        find.ancestor(
          of: find.text('登录校园账号'),
          matching: find.byType(AppActionButton),
        ),
      );

      expect(loginButton().onPressed, isNotNull);
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(reader.resetCount, 2);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Switch away to another tab during pending reuse -> cancels & resets reader.
      active.value = false;
      await tester.pump();
      expect(reader.resetCount, 3);

      // Switch back BEFORE old reuse completes -> button is interactive immediately.
      active.value = true;
      await tester.pump();
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(loginButton().onPressed, isNotNull);

      // Late ready result from cancelled op 1 after returning to active tab is ignored.
      firstReuse.complete(LibraryReuseResult.ready);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      expect(areaCalls, 1);
      expect(openerCalls, 0);
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      expect(loginButton().onPressed, isNotNull);

      // Start retry (op 2), switch away/back, start retry (op 3), then let stale op 2
      // resolve with timeout while op 3 is still in flight -> must not clobber op 3.
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 3);
      expect(reader.resetCount, 4);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      active.value = false;
      await tester.pump();
      expect(reader.resetCount, 5);
      active.value = true;
      await tester.pump();
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(loginButton().onPressed, isNotNull);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 4);
      expect(reader.resetCount, 6);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      secondReuse.complete(LibraryReuseResult.timeout);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('library-reuse-failure-card')),
        findsNothing,
      );
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Foreground op 3 succeeds cleanly.
      loggedIn = true;
      thirdReuse.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(areaCalls, 2);
      expect(openerCalls, 0);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: backgrounding cancels manual reuse once, drops late auth result after resume, and allows clean retry',
    variant: androidOnly,
    (tester) async {
      _resumeAppLifecycle(tester);
      addTearDown(() => _resumeAppLifecycle(tester));

      final firstReuse = Completer<LibraryReuseResult>();
      final secondReuse = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var loggedIn = false;
      var reuseDispatch = 0;

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return switch (reuseDispatch) {
            1 => Future.value(LibraryReuseResult.cancelled),
            2 => firstReuse.future,
            _ => secondReuse.future,
          };
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);

      AppActionButton loginButton() => tester.widget<AppActionButton>(
        find.ancestor(
          of: find.text('登录校园账号'),
          matching: find.byType(AppActionButton),
        ),
      );

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(reader.resetCount, 2);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Background lifecycle transitions cancel active reuse once.
      _pauseAppLifecycle(tester);
      await tester.pump();
      expect(reader.resetCount, 3);

      // Return to foreground -> controls restored before stale reuse settles.
      _resumeAppLifecycle(tester);
      await tester.pump();
      expect(find.text('需要登录学校账号'), findsOneWidget);
      expect(loginButton().onPressed, isNotNull);

      // Late authentication result after resuming must not open login or resume read.
      firstReuse.complete(LibraryReuseResult.authentication);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(openerCalls, 0);
      expect(areaCalls, 1);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      expect(loginButton().onPressed, isNotNull);

      // Manual retry in foreground succeeds.
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 3);
      loggedIn = true;
      secondReuse.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(areaCalls, 2);
      expect(openerCalls, 0);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: covering route cancels manual reuse, drops late result after pop, and restores retry',
    variant: androidOnly,
    (tester) async {
      final firstReuse = Completer<LibraryReuseResult>();
      final secondReuse = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var loggedIn = false;
      var reuseDispatch = 0;

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return switch (reuseDispatch) {
            1 => Future.value(LibraryReuseResult.cancelled),
            2 => firstReuse.future,
            _ => secondReuse.future,
          };
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(reader.resetCount, 2);
      expect(find.text('需要登录学校账号'), findsNothing);

      // Push an unrelated covering route while reuse is in flight.
      final nav = Navigator.of(
        tester.element(find.byType(LibrarySeatQueryPage)),
      );
      unawaited(
        nav.push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('遮挡页面'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('遮挡页面'), findsOneWidget);
      expect(reader.resetCount, 3);

      // Pop covering route -> page is interactive again.
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('遮挡页面'), findsNothing);

      AppActionButton loginButton() => tester.widget<AppActionButton>(
        find.ancestor(
          of: find.text('登录校园账号'),
          matching: find.byType(AppActionButton),
        ),
      );
      expect(loginButton().onPressed, isNotNull);

      // Late ready from cancelled reuse after uncovering is discarded.
      firstReuse.complete(LibraryReuseResult.ready);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      expect(areaCalls, 1);
      expect(openerCalls, 0);

      // Retry succeeds.
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      loggedIn = true;
      secondReuse.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(areaCalls, 2);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: automatic read recovery reuse cancels on backgrounding and tab switch, ignores late result after return, and allows manual retry',
    variant: androidOnly,
    (tester) async {
      _resumeAppLifecycle(tester);
      addTearDown(() => _resumeAppLifecycle(tester));

      final hasSavedGate = Completer<bool>();
      var hasSavedCalls = 0;
      var takeForRecoveryCalls = 0;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'hasReadySaved') {
          hasSavedCalls++;
          if (hasSavedCalls == 1) return hasSavedGate.future;
          return true;
        }
        if (call.method == 'takeForRecovery') {
          takeForRecoveryCalls++;
          return null;
        }
        return null;
      });

      final active = ValueNotifier<bool>(true);
      addTearDown(active.dispose);
      final autoReuse = Completer<LibraryReuseResult>();
      final manualReuse = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var loggedIn = false;
      var reuseDispatch = 0;

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() async => LibraryReuseResult.authentication);

      await tester.pumpWidget(
        wrapEmbeddedLibraryPage(
          reader,
          active: active,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      expect(hasSavedCalls, 1);
      expect(openerCalls, 0);

      // Tab switch away and back while _authenticate awaits hasSavedForRecovery
      // after explicit authentication cancels automatic recovery so late callback
      // never opens login.
      active.value = false;
      await tester.pump();
      active.value = true;
      await tester.pump();
      hasSavedGate.complete(true);
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 1);
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(find.byType(CampusLoginPage), findsNothing);

      // Refresh triggers a fresh automatic read recovery into reuse phase.
      await tester.pumpWidget(const SizedBox());
      areaCalls = 0;
      reuseDispatch = 0;
      final reader2 = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return reuseDispatch == 1 ? autoReuse.future : manualReuse.future;
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader2,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(areaCalls, 1);
      expect(reader2.reuseCalls, 1);
      expect(reader2.resetCount, 1);
      expect(find.text('需要登录学校账号'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Background during automatic reuse cancels and resets reader.
      _pauseAppLifecycle(tester);
      await tester.pump();
      expect(reader2.resetCount, 2);

      // Return to foreground; late authentication result must not open login.
      _resumeAppLifecycle(tester);
      await tester.pump();
      autoReuse.complete(LibraryReuseResult.authentication);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(openerCalls, 0);
      expect(takeForRecoveryCalls, 0);
      expect(areaCalls, 1);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);

      // User can manually retry and succeed.
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader2.reuseCalls, 2);
      loggedIn = true;
      manualReuse.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(areaCalls, 2);
      expect(openerCalls, 0);
      expect(reader2.reserveCalls, 0);
      expect(reader2.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: active CampusLoginPage route is not falsely cancelled by route cover or backgrounding and returns normally',
    variant: androidOnly,
    (tester) async {
      _resumeAppLifecycle(tester);
      addTearDown(() => _resumeAppLifecycle(tester));

      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }

      var loggedIn = false;
      var areaCalls = 0;
      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() async => LibraryReuseResult.authentication);

      await tester.pumpWidget(
        wrapLibraryPage(reader, now: () => DateTime(2026, 10, 10, 9)),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('需要登录学校账号'), findsOneWidget);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(reader.resetCount, 2);
      expect(find.byType(CampusLoginPage), findsOneWidget);

      // Pushing CampusLoginPage covered LibrarySeatQueryPage; must NOT reset reader again.
      expect(reader.resetCount, 2);

      // Backgrounding while CampusLoginPage is open (e.g. SMS / WeCom switch)
      // must NOT cancel the parent page's awaiting login route.
      _pauseAppLifecycle(tester);
      await tester.pump();
      expect(reader.resetCount, 2);

      _resumeAppLifecycle(tester);
      await tester.pump();

      final view = platform.views.single;
      loggedIn = true;
      view.controller.ready = true;
      view.visit(SchoolEndpoints.librarySeatHome);
      await tester.pumpAndSettle();

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(areaCalls, 2);
      expect(reader.resetCount, 2);
      expect(reader.reserveCalls, 0);
      expect(reader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());

      // Also verify _authenticateManual from reuse failure card preserves login route.
      var manualLoggedIn = false;
      var manualAreaCalls = 0;
      final manualReader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          manualAreaCalls++;
          if (!manualLoggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() async => LibraryReuseResult.timeout);

      await tester.pumpWidget(
        wrapLibraryPage(
          manualReader,
          pageKey: UniqueKey(),
          now: () => DateTime(2026, 10, 10, 9),
        ),
      );
      await tester.pumpAndSettle();
      expect(manualReader.reuseCalls, 1);
      expect(find.text('会话检查超时'), findsOneWidget);
      final resetsBeforeManual = manualReader.resetCount;

      await tester.tap(
        find.byKey(const ValueKey('library-manual-login-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(manualReader.resetCount, resetsBeforeManual + 1);

      _pauseAppLifecycle(tester);
      await tester.pump();
      _resumeAppLifecycle(tester);
      await tester.pump();
      expect(manualReader.resetCount, resetsBeforeManual + 1);

      final manualView = platform.views.last;
      manualLoggedIn = true;
      manualView.controller.ready = true;
      manualView.visit(SchoolEndpoints.librarySeatHome);
      await tester.pumpAndSettle();

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      expect(manualAreaCalls, 2);
      expect(manualReader.reserveCalls, 0);
      expect(manualReader.cancelCalls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: clearSession and unmount abandon pending reuse immediately without stuck busy state or double reset',
    variant: androidOnly,
    (tester) async {
      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-lib-p41o-clear-'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(
        CampusNativeLogin.schoolChannel,
        (call) async => null,
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        await folder!.delete(recursive: true);
      });

      final firstReuse = Completer<LibraryReuseResult>();
      final secondReuse = Completer<LibraryReuseResult>();
      var areaCalls = 0;
      var openerCalls = 0;
      var loggedIn = false;
      var reuseDispatch = 0;

      final reader = FakeLibrarySeatReader()
        ..onAreas = (() async {
          areaCalls++;
          if (!loggedIn) throw LibraryReadFailure.login;
          return const [LibraryArea('32', '二层北区', '二层')];
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return switch (reuseDispatch) {
            1 => Future.value(LibraryReuseResult.cancelled),
            2 => firstReuse.future,
            _ => secondReuse.future,
          };
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 9),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(areaCalls, 1);
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);

      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      expect(reader.resetCount, 2);
      expect(find.text('需要登录学校账号'), findsNothing);

      // Clear session while firstReuse is STILL pending.
      await tester.runAsync(
        tester.container().read(schoolSessionControllerProvider).clearSession,
      );
      await tester.pump();
      expect(find.text('学校会话已清除'), findsOneWidget);
      // Only clearSession's own reset (no extra reset from _abandonAuth).
      expect(reader.resetCount, 3);

      // Button is immediately enabled even before firstReuse completes.
      final retryButton = tester.widget<AppActionButton>(
        find.ancestor(
          of: find.text('登录校园账号'),
          matching: find.byType(AppActionButton),
        ),
      );
      expect(retryButton.onPressed, isNotNull);

      // Start fresh retry while stale firstReuse is still unresolved.
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 3);

      // Late completion of firstReuse does not show notice or clobber retry.
      firstReuse.complete(LibraryReuseResult.ready);
      await tester.pump();
      expect(find.text('校园账号登录成功，正在获取座位状态'), findsNothing);
      expect(areaCalls, 1);
      expect(openerCalls, 0);

      // Unmount while secondReuse is pending -> single dispose reset, late completion safe.
      final resetsBeforeUnmount = reader.resetCount;
      await tester.pumpWidget(const SizedBox());
      expect(reader.resetCount, resetsBeforeUnmount + 1);

      loggedIn = true;
      secondReuse.complete(LibraryReuseResult.ready);
      await tester.pump();
      expect(areaCalls, 1);
      expect(openerCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'floor map adapts shapes, legend and tones to system high contrast without changing layout',
    (tester) async {
      final mapKey = GlobalKey();
      final items = [
        for (final (i, status) in LibrarySeatStatus.values.indexed)
          (seat(id: 'c$i', label: 'C$i', x: 14 + i * 16.0, y: 50), status),
      ];
      const expectedCalls = {
        LibrarySeatStatus.available: [#drawRRect, #drawDRRect],
        LibrarySeatStatus.partial: [#drawRRect, #drawDRRect, #drawRect],
        LibrarySeatStatus.occupied: [#drawRRect, #drawDRRect, #drawCircle],
        LibrarySeatStatus.closed: [
          #drawRRect,
          #drawDRRect,
          #drawLine,
          #drawLine,
        ],
        LibrarySeatStatus.viewOnly: [#drawRRect, #drawDRRect, #drawDRRect],
      };
      final mapFinder = find.byType(LibrarySeatFloorMap);
      LibraryFloorMapLayout? cachedLayout;

      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final expectHighContrast in const [false, true]) {
          await tester.pumpWidget(
            _wrapSeatMap(
              LibrarySeatFloorMap(
                key: mapKey,
                allSeats: items,
                visibleSeats: items,
                selectedSeatId: null,
                busy: false,
                onSelectSeat: (_) {},
                onInspectPartial: (_) {},
                onUnavailableTap: (_, _) {},
              ),
              brightness: brightness,
              highContrast: expectHighContrast,
            ),
          );
          await tester.pumpAndSettle();

          final painter = _floorMapPainter(tester);
          cachedLayout ??= painter.layout;
          expect(painter.layout, same(cachedLayout));
          expect(painter.highContrast, expectHighContrast);

          final mapContext = tester.element(_floorMapPaint);
          final colors = Theme.of(mapContext).colorScheme;
          expect(
            MediaQuery.highContrastOf(tester.element(mapFinder)),
            expectHighContrast,
          );
          expect(MediaQuery.highContrastOf(mapContext), expectHighContrast);

          expect(
            find.descendant(of: mapFinder, matching: find.text('图例')),
            expectHighContrast ? findsOneWidget : findsNothing,
          );
          for (final (i, status) in LibrarySeatStatus.values.indexed) {
            expect(
              find.descendant(
                of: mapFinder,
                matching: find.text(LibrarySeatPalette.statusLabel(status)),
              ),
              expectHighContrast ? findsOneWidget : findsNothing,
            );
            final expectedTone = LibrarySeatPalette.toneOf(mapContext, status);
            final tone = painter.tones[status]!;
            expect(tone.foreground, expectedTone.foreground);
            expect(tone.background, expectedTone.background);
            expect(tone.border, expectedTone.border);
            expect(tone.dot, expectedTone.dot);
            if (expectHighContrast) {
              expect(tone.foreground, colors.onSurface);
              expect(tone.background, colors.surface);
              expect(tone.border, colors.outline);
            } else if (status == LibrarySeatStatus.available) {
              expect(tone.background, isNot(colors.surface));
              expect(tone.border, isNot(colors.outline));
            }
            final seatRect = Rect.fromCenter(
              center: painter.layout.positions[i],
              width: painter.layout.sizes[i].width,
              height: painter.layout.sizes[i].height,
            );
            final calls = _seatCanvasSnapshot(tester, seatRect).calls;
            expect(
              calls.map((c) => c.memberName),
              expectHighContrast
                  ? expectedCalls[status]!
                  : const [#drawRRect, #drawDRRect],
            );
          }

          final expectedSelected = LibrarySeatPalette.toneOf(
            mapContext,
            LibrarySeatStatus.available,
            selected: true,
          );
          expect(
            painter.selectedTone.border,
            expectHighContrast ? colors.onPrimary : colors.primary,
          );
          expect(painter.selectedTone.border, expectedSelected.border);
          expect(painter.selectedTone.background, expectedSelected.background);
          expect(painter.selectedTone.foreground, expectedSelected.foreground);
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: write-interrupted pending verification survives cancelled reuse and retry checks bookings with zero write replay',
    variant: androidOnly,
    (tester) async {
      final firstReuse = Completer<LibraryReuseResult>();
      final secondReuse = Completer<LibraryReuseResult>();
      final bookingReads = <String>[];
      var openerCalls = 0;
      var reuseDispatch = 0;

      final reader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
        ..onReserve = ((_, _, _, _) async =>
            const LibraryWriteResult(LibraryWriteStatus.login))
        ..onBookings = ((begin, end, page) async {
          bookingReads.add('${isoDate(begin)}:${isoDate(end)}:$page');
          return LibraryBookingPage(const [], false, page: page);
        })
        ..onReuseSession = (() {
          reuseDispatch++;
          return reuseDispatch == 1 ? firstReuse.future : secondReuse.future;
        });

      await tester.pumpWidget(
        wrapLibraryPage(
          reader,
          now: () => DateTime(2026, 10, 10, 8, 0),
          loginOpener: (_, _) async {
            openerCalls++;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('提交预约'));
      await tester.pumpAndSettle();

      expect(reader.reserveCalls, 1);
      expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);

      await tester.tap(find.text('登录校园账号').last);
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 1);
      expect(reader.resetCount, 1);

      // Cover with another route during reuse -> cancels reuse while preserving verification.
      final nav = Navigator.of(
        tester.element(find.byType(LibrarySeatQueryPage)),
      );
      unawaited(
        nav.push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('临时遮挡'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(reader.resetCount, 2);
      nav.pop();
      await tester.pumpAndSettle();

      // Late ready from cancelled reuse must not verify or replay.
      firstReuse.complete(LibraryReuseResult.ready);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(bookingReads, isEmpty);
      expect(find.text('登录状态已中断，已停止本次提交'), findsOneWidget);
      expect(find.text('校园账号登录成功，正在核对预约记录'), findsNothing);
      expect(reader.reserveCalls, 1);
      expect(reader.cancelCalls, 0);

      // Retry succeeds and checks the original week's bookings with zero write replay.
      await tester.tap(find.text('登录校园账号').last);
      await tester.pump();
      await tester.pump();
      expect(reader.reuseCalls, 2);
      secondReuse.complete(LibraryReuseResult.ready);
      await tester.pumpAndSettle();

      expect(openerCalls, 0);
      expect(reader.reserveCalls, 1);
      expect(reader.cancelCalls, 0);
      expect(bookingReads, ['2026-10-05:2026-10-11:1']);
      expect(find.text('校园账号登录成功，正在核对预约记录'), findsOneWidget);
      expect(find.text('登录状态已中断，已停止本次提交'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'P4.1-O: tab switch, backgrounding and covering route do not reset unrelated in-flight reads or writes',
    variant: androidOnly,
    (tester) async {
      _resumeAppLifecycle(tester);
      addTearDown(() => _resumeAppLifecycle(tester));

      // 1. In-flight seat read is not reset by tab switch, backgrounding or route cover.
      final active = ValueNotifier<bool>(true);
      addTearDown(active.dispose);
      final readGate = Completer<List<LibrarySeat>>();
      final readReader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) => readGate.future);

      await tester.pumpWidget(
        wrapEmbeddedLibraryPage(
          readReader,
          active: active,
          now: () => DateTime(2026, 10, 10, 9),
        ),
      );
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('library-floor-card-二层')));
      await tester.tap(find.byKey(const ValueKey('library-floor-card-二层')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('library-zone-north')));
      await tester.tap(find.byKey(const ValueKey('library-zone-north')));
      await tester.pump();

      active.value = false;
      await tester.pump();
      _pauseAppLifecycle(tester);
      await tester.pump();
      final readNav = Navigator.of(
        tester.element(find.byType(LibrarySeatQueryPage)),
      );
      unawaited(
        readNav.push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('遮挡读'))),
        ),
      );
      await tester.pump();
      expect(readReader.resetCount, 0);

      readNav.pop();
      _resumeAppLifecycle(tester);
      active.value = true;
      readGate.complete([seat(id: '1', label: '2N001')]);
      await tester.pumpAndSettle();
      expect(readReader.resetCount, 0);
      await tester.pumpWidget(const SizedBox());

      // 2. In-flight reservation write is not reset by tab switch, backgrounding or route cover.
      final writeActive = ValueNotifier<bool>(true);
      addTearDown(writeActive.dispose);
      final writeGate = Completer<LibraryWriteResult>();
      final writeReader = FakeLibrarySeatReader()
        ..onSeats = ((_, _) async => [seat(id: '100', label: 'N001')])
        ..onReserve = ((_, _, _, _) => writeGate.future)
        ..onBookings = ((_, _, page) async =>
            LibraryBookingPage(const [], false, page: page));

      await tester.pumpWidget(
        wrapEmbeddedLibraryPage(
          writeReader,
          active: writeActive,
          now: () => DateTime(2026, 10, 10, 8, 0),
        ),
      );
      await tester.pumpAndSettle();
      await enterLibraryArea(tester);
      await reveal(tester, find.text('N001'));
      await tester.tap(find.text('N001'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('核对预约'));
      await tester.tap(find.text('核对预约'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('提交预约'));
      await tester.pump();
      await tester.pump();
      expect(writeReader.reserveCalls, 1);

      writeActive.value = false;
      await tester.pump();
      _pauseAppLifecycle(tester);
      await tester.pump();
      final writeNav = Navigator.of(
        tester.element(find.byType(LibrarySeatQueryPage)),
      );
      unawaited(
        writeNav.push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('遮挡写'))),
        ),
      );
      await tester.pump();
      expect(writeReader.resetCount, 0);

      writeNav.pop();
      _resumeAppLifecycle(tester);
      writeActive.value = true;
      writeGate.complete(const LibraryWriteResult(LibraryWriteStatus.ok));
      await tester.pumpAndSettle();
      expect(writeReader.resetCount, 0);
      expect(writeReader.reserveCalls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
