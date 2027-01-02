import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../application/library_seat_queries.dart';
import '../../data/appearance_repository.dart' show PinnedDockFeature;
import '../../design/app_tokens.dart';
import '../../domain/library_seat_projection.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/library_seat_reader.dart';
import '../../platform/session_epoch_guard.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_skeleton.dart';
import '../auth/campus_login_page.dart';
import '../common/app_section_switch.dart';
import '../common/course_surface.dart';
import '../shell/dock_pin_button.dart';
import 'library_floor_overview.dart';
import 'library_query_skeleton.dart';
import 'library_seat_bookings.dart';
import 'library_seat_controls.dart';
import 'library_seat_map.dart';
import 'library_seat_page.dart';
import 'library_seat_sheets.dart';
import 'library_seat_status_cards.dart';
import 'library_seat_time.dart';
import '../common/quiet_backdrop.dart';
import '../common/visual_policy.dart';

class LibrarySeatTabController {
  VoidCallback? _onRefresh;
  VoidCallback? _onOpenOfficial;

  void _attach({
    required VoidCallback onRefresh,
    required VoidCallback onOpenOfficial,
  }) {
    _onRefresh = onRefresh;
    _onOpenOfficial = onOpenOfficial;
  }

  void _detach(VoidCallback onRefresh) {
    if (identical(_onRefresh, onRefresh)) {
      _onRefresh = null;
      _onOpenOfficial = null;
    }
  }

  void refresh() => _onRefresh?.call();
  void openOfficial() => _onOpenOfficial?.call();
  void dispose() {
    _onRefresh = null;
    _onOpenOfficial = null;
  }
}

class LibrarySeatQueryPage extends StatefulWidget {
  const LibrarySeatQueryPage({
    super.key,
    this.reader,
    this.now,
    this.loginOpener,
    this.officialPageBuilder,
    this.embedded = false,
    this.active = true,
    this.demo = false,
    this.onExitDemo,
    this.scrollController,
    this.contentInsets,
    this.tabController,
  });

  final LibrarySeatReader? reader;
  final DateTime Function()? now;
  final Future<bool> Function(BuildContext context, String reason)? loginOpener;
  final WidgetBuilder? officialPageBuilder;
  final bool embedded, active, demo;
  final VoidCallback? onExitDemo;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final LibrarySeatTabController? tabController;

  @override
  State<LibrarySeatQueryPage> createState() => _LibrarySeatQueryPageState();
}

enum _LibraryAuthPhase { none, reusing, loginRoute }

class _LibrarySeatQueryPageState extends State<LibrarySeatQueryPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final _section = AnimationController(
    vsync: this,
    duration: AppMotion.contentEnter,
    value: 1,
  );
  late final _sectionOpacity = _section.drive(
    CurveTween(curve: AppMotion.fluidCurve),
  );

  void _selectSection(bool bookings) {
    if (_showBookings == bookings) return;
    _showBookings = bookings;
    if (!MediaQuery.disableAnimationsOf(context)) _section.forward(from: 0);
  }

  static const int _gridSegmentSize = 80;
  static const String _defaultAuthReason = '登录后自动获取座位状态';

  late final LibrarySeatQueries _queries;
  late DateTime _date, _bookingBegin, _bookingEnd;
  final TextEditingController _searchController = TextEditingController();
  LibraryArea? _area;
  LibrarySelectionLevel _level = LibrarySelectionLevel.floors;
  String? _selectedFloor, _recentFloor;
  LibraryZoneSlot? _activeZoneSlot, _recentZoneSlot;
  Alignment _activeZoneAnchor = Alignment.center;
  TimeOfDay? _start, _end;
  String? _selected;
  final _capsuleKey = GlobalKey();
  double _capsuleHeight = 0;
  final _localScroll = ScrollController();
  ScrollController get _seatScroll =>
      widget.embedded ? widget.scrollController ?? _localScroll : _localScroll;
  String _searchQuery = '';
  int _bookingPage = 1, _gridSegment = -1;
  LibrarySeatStatus? _statusFilter;
  LibraryReuseResult? _reuseFailure;
  String _reuseFailureReason = _defaultAuthReason;
  int _authOpSeq = 0, _foregroundSeq = 0;
  int? _activeAuthOp;
  _LibraryAuthPhase _authPhase = _LibraryAuthPhase.none;
  bool _showBookings = false,
      _openingOfficial = false,
      _mapView = true,
      _started = false;

  DateTime _currentSchoolNow() => (widget.now ?? schoolNow)();
  bool get _authOrOfficialBusy => _openingOfficial || _activeAuthOp != null;
  bool get _busy => _authOrOfficialBusy || _queries.submitting;
  bool get _canRunNativeQueries =>
      widget.reader != null || defaultTargetPlatform == TargetPlatform.android;
  bool get _canStepBack =>
      widget.active &&
      !_showBookings &&
      !_busy &&
      _level != LibrarySelectionLevel.floors;
  double get _noticeBottomInset => widget.embedded
      ? ((widget.contentInsets?.bottom ?? 0) -
                MediaQuery.paddingOf(context).bottom)
            .clamp(0.0, 200.0)
      : 0.0;

  late final VoidCallback _tabRefreshCallback = _handleTabRefresh;
  late final VoidCallback _tabOfficialCallback = _handleTabOfficial;

  void _handleTabRefresh() {
    if (!mounted ||
        _busy ||
        _queries.loading ||
        widget.demo ||
        !_canRunNativeQueries) {
      return;
    }
    _started = true;
    if (_reuseFailure != null) {
      setState(() => _reuseFailure = null);
    }
    _queries.clearSubmission();
    unawaited(
      _showBookings
          ? _loadBookings(_bookingPage)
          : (_level == LibrarySelectionLevel.areaSeats && _area != null
                ? _loadSeats()
                : _loadAreas()),
    );
  }

  void _handleTabOfficial() {
    if (!mounted || _busy || widget.demo || !_canRunNativeQueries) return;
    unawaited(_official());
  }

  void _maybeLazyStart() {
    if (!widget.embedded ||
        _started ||
        !widget.active ||
        widget.demo ||
        !_canRunNativeQueries) {
      return;
    }
    _started = true;
    unawaited(_loadAreas());
  }

  late final VoidCallback _stopSessionListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _queries = LibrarySeatQueries(
      widget.reader ?? LibrarySeatReader(),
      now: _currentSchoolNow,
    );
    final today = dateOnly(_currentSchoolNow());
    _date = today;
    _bookingBegin = calendarAdd(today, 1 - today.weekday);
    _bookingEnd = calendarAdd(_bookingBegin, 6);
    _stopSessionListener = schoolSessionEpoch.listen(_sessionCleared);
    widget.tabController?._attach(
      onRefresh: _tabRefreshCallback,
      onOpenOfficial: _tabOfficialCallback,
    );
    if (!widget.embedded) {
      if (!widget.demo && _canRunNativeQueries) {
        _started = true;
        unawaited(_loadAreas());
      }
    } else {
      _maybeLazyStart();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && _section.isAnimating) {
      _section.value = 1;
    }
    final isCurrent = ModalRoute.of(context)?.isCurrent == true;
    if (!isCurrent) {
      _foregroundSeq++;
      _cancelActiveReuse(notifyUi: false);
    }
  }

  @override
  void didUpdateWidget(covariant LibrarySeatQueryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabController != widget.tabController) {
      oldWidget.tabController?._detach(_tabRefreshCallback);
      widget.tabController?._attach(
        onRefresh: _tabRefreshCallback,
        onOpenOfficial: _tabOfficialCallback,
      );
    }
    if (!widget.active || widget.demo) {
      if (oldWidget.active || !oldWidget.demo) {
        _foregroundSeq++;
      }
      _cancelActiveReuse(notifyUi: false);
    }
    _maybeLazyStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _foregroundSeq++;
      _cancelActiveReuse(notifyUi: true);
    }
  }

  @override
  void dispose() {
    _foregroundSeq++;
    _abandonAuth();
    WidgetsBinding.instance.removeObserver(this);
    widget.tabController?._detach(_tabRefreshCallback);
    _stopSessionListener();
    _searchController.dispose();
    _section.dispose();
    _localScroll.dispose();
    _queries.dispose();
    super.dispose();
  }

  void _resetReaderForReuseCancellation() {
    unawaited(
      _queries.resetReaderForAuthentication().catchError((Object _) {}),
    );
  }

  void _cancelActiveReuse({required bool notifyUi}) {
    if (_authPhase != _LibraryAuthPhase.reusing) return;
    _authOpSeq++;
    _activeAuthOp = null;
    _authPhase = _LibraryAuthPhase.none;
    if (notifyUi && mounted) {
      setState(() {});
    }
    _resetReaderForReuseCancellation();
  }

  void _abandonAuth() {
    if (_activeAuthOp == null && _authPhase == _LibraryAuthPhase.none) return;
    _authOpSeq++;
    _activeAuthOp = null;
    _authPhase = _LibraryAuthPhase.none;
  }

  void _sessionCleared() {
    _foregroundSeq++;
    _abandonAuth();
    _searchController.clear();
    if (mounted) {
      setState(() {
        _level = LibrarySelectionLevel.floors;
        _selectedFloor = null;
        _recentFloor = null;
        _activeZoneSlot = null;
        _recentZoneSlot = null;
        _activeZoneAnchor = Alignment.center;
        _selected = null;
        _area = null;
        _start = _end = null;
        _searchQuery = '';
        _gridSegment = -1;
        _statusFilter = null;
        _reuseFailure = null;
        _reuseFailureReason = _defaultAuthReason;
      });
    } else {
      _level = LibrarySelectionLevel.floors;
      _selectedFloor = null;
      _recentFloor = null;
      _activeZoneSlot = null;
      _recentZoneSlot = null;
      _activeZoneAnchor = Alignment.center;
      _selected = null;
      _area = null;
      _start = _end = null;
      _searchQuery = '';
      _gridSegment = -1;
      _statusFilter = null;
      _reuseFailure = null;
      _reuseFailureReason = _defaultAuthReason;
    }
    unawaited(_queries.clearSession());
  }

  Future<void> _loadAreas({bool recover = true}) async {
    if (_reuseFailure != null) {
      if (mounted) {
        setState(() => _reuseFailure = null);
      } else {
        _reuseFailure = null;
      }
    }
    final revision = schoolSessionEpoch.capture();
    final foregroundSeq = _foregroundSeq;
    await _queries.loadAreas();
    if (!mounted || _showBookings || _authOrOfficialBusy) return;
    if (_queries.needsLogin) {
      if (recover) await _recoverRead(revision, foregroundSeq);
      return;
    }
    final floors = groupLibraryFloors(_queries.areas ?? const []);
    if (_selectedFloor != null &&
        !floors.any((group) => group.floor == _selectedFloor)) {
      setState(() {
        _level = LibrarySelectionLevel.floors;
        _selectedFloor = null;
        _area = null;
        _selected = null;
        _activeZoneSlot = null;
        _recentZoneSlot = null;
        _activeZoneAnchor = Alignment.center;
      });
    }
  }

  Future<void> _loadSeats({bool recover = true}) async {
    final targetArea = _area;
    if (targetArea == null) {
      await _loadAreas(recover: recover);
      return;
    }
    if (mounted && (_selected != null || _reuseFailure != null)) {
      setState(() {
        _selected = null;
        _reuseFailure = null;
      });
    } else {
      _selected = null;
      _reuseFailure = null;
    }
    final date = _date;
    final revision = schoolSessionEpoch.capture();
    final foregroundSeq = _foregroundSeq;
    final selectedArea = await _queries.loadAreaSeats(
      preferredAreaId: targetArea.id,
      date: date,
    );
    if (!mounted ||
        _showBookings ||
        _authOrOfficialBusy ||
        _level != LibrarySelectionLevel.areaSeats ||
        _area?.id != targetArea.id ||
        _date != date) {
      return;
    }
    if (selectedArea == null) {
      if (recover && _queries.needsLogin) {
        await _recoverRead(revision, foregroundSeq);
      }
      return;
    }
    final hadArea = _area?.id == selectedArea.id;
    final opening = _queries.seats?.expand((seat) => seat.hours).firstOrNull;
    setState(() {
      _area = selectedArea;
      if (!hadArea || _start == null || _end == null) {
        if (opening != null) {
          _start = libraryTimeOfDay(opening.$1);
          _end = libraryTimeOfDay(opening.$2);
        } else {
          _start = null;
          _end = null;
        }
      }
    });
  }

  void _openFloor(LibraryFloorGroup group) {
    if (_busy) return;
    _queries.clearSubmission();
    setState(() {
      _level = LibrarySelectionLevel.floorMap;
      _selectedFloor = group.floor;
      _recentZoneSlot = null;
      _area = null;
      _selected = null;
      _activeZoneAnchor = Alignment.center;
    });
  }

  void _openZone(LibraryArea area, LibraryZoneSlot? slot, Alignment anchor) {
    if (_busy) return;
    _queries.clearSubmission();
    _searchController.clear();
    setState(() {
      _level = LibrarySelectionLevel.areaSeats;
      _selectedFloor = area.floor.trim().isEmpty
          ? (_selectedFloor ?? '座位区域')
          : area.floor.trim();
      _area = area;
      _activeZoneSlot = slot;
      _activeZoneAnchor = anchor;
      _recentZoneSlot = null;
      _start = _end = null;
      _selected = null;
      _searchQuery = '';
      _gridSegment = -1;
      _statusFilter = null;
    });
    unawaited(_loadSeats());
  }

  void _backToFloorMap() {
    if (_busy || _level != LibrarySelectionLevel.areaSeats) return;
    _queries.clearSubmission();
    _searchController.clear();
    setState(() {
      _recentZoneSlot = _activeZoneSlot;
      _level = LibrarySelectionLevel.floorMap;
      _selected = null;
      _searchQuery = '';
      _gridSegment = -1;
      _statusFilter = null;
    });
  }

  void _backToFloors() {
    if (_busy || _level == LibrarySelectionLevel.floors) return;
    _queries.clearSubmission();
    _searchController.clear();
    setState(() {
      _recentFloor = _selectedFloor;
      _level = LibrarySelectionLevel.floors;
      _area = null;
      _selected = null;
      _activeZoneSlot = null;
      _recentZoneSlot = null;
      _searchQuery = '';
      _gridSegment = -1;
      _statusFilter = null;
    });
  }

  void _stepBack() {
    if (_level == LibrarySelectionLevel.areaSeats) {
      _backToFloorMap();
    } else if (_level == LibrarySelectionLevel.floorMap) {
      _backToFloors();
    }
  }

  Future<void> _loadBookings([int page = 1]) {
    if (_busy) return Future<void>.value();
    if (_reuseFailure != null && mounted) {
      setState(() => _reuseFailure = null);
    } else {
      _reuseFailure = null;
    }
    _bookingPage = page;
    _selected = null;
    return _queries.loadBookings(_bookingBegin, _bookingEnd, page);
  }

  Future<void> _openBookingsFor(DateTime date, {bool reload = true}) {
    final begin = calendarAdd(date, 1 - date.weekday);
    return _openBookingQuery((
      begin: begin,
      end: calendarAdd(begin, 6),
      page: 1,
    ), reload: reload);
  }

  Future<void> _openBookingQuery(
    LibraryBookingQuery query, {
    bool reload = true,
  }) async {
    if (_busy) return;
    setState(() {
      _selectSection(true);
      _bookingBegin = query.begin;
      _bookingEnd = query.end;
      _bookingPage = query.page;
      _selected = null;
    });
    if (reload || !_queries.hasBookingsFor(query)) {
      await _loadBookings(query.page);
    }
  }

  bool get _isForegroundLifecycle {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  bool get _isForegroundActiveRoute =>
      mounted &&
      widget.active &&
      !widget.demo &&
      ModalRoute.of(context)?.isCurrent == true &&
      _isForegroundLifecycle;

  bool get _canRecoverRead =>
      _isForegroundActiveRoute &&
      defaultTargetPlatform == TargetPlatform.android;

  Future<void> _recoverRead(int revision, int foregroundSeq) async {
    if (!_canRecoverRead ||
        foregroundSeq != _foregroundSeq ||
        !schoolSessionEpoch.isCurrent(revision) ||
        _queries.recoverableRead == null) {
      return;
    }
    // A live campus session can be reused even without a saved password.
    await _authenticate(automatic: true);
  }

  Future<bool> _openLibraryLogin({
    required String reason,
    required bool recoverSavedCredentials,
  }) =>
      widget.loginOpener?.call(context, reason) ??
      openCampusLogin(
        context,
        target: CampusLoginTarget.library,
        reason: reason,
        recoverSavedCredentials: recoverSavedCredentials,
      );

  Future<void> _resumeAfterLogin(LibraryBookingQuery? verification) async {
    showAppNotice(
      context,
      verification != null || _showBookings
          ? '校园账号登录成功，正在核对预约记录'
          : '校园账号登录成功，正在获取座位状态',
      success: true,
      bottomInset: _noticeBottomInset,
    );
    if (verification != null) {
      await _openBookingQuery(verification);
      return;
    }
    if (_showBookings) {
      await _loadBookings(_bookingPage);
      return;
    }
    await (_level == LibrarySelectionLevel.areaSeats && _area != null
        ? _loadSeats(recover: false)
        : _loadAreas(recover: false));
  }

  Future<void> _authenticate({
    String reason = _defaultAuthReason,
    bool automatic = false,
  }) async {
    if (_busy || _queries.loading) return;
    if (automatic ? !_canRecoverRead : !_isForegroundActiveRoute) return;
    final op = ++_authOpSeq;
    final revision = schoolSessionEpoch.capture();
    final verification = automatic ? null : _queries.pendingVerification;
    bool current() =>
        _activeAuthOp == op &&
        schoolSessionEpoch.isCurrent(revision) &&
        (automatic ? _canRecoverRead : _isForegroundActiveRoute);

    setState(() {
      _activeAuthOp = op;
      _authPhase = _LibraryAuthPhase.reusing;
      _reuseFailure = null;
    });
    var signedIn = false;
    var shouldResume = false;
    LibraryReuseResult? reuseFailure;
    try {
      await _queries.resetReaderForAuthentication();
      if (!current()) return;
      final reuse = await _queries.tryReuseCampusSession();
      if (!current()) return;
      switch (reuse) {
        case LibraryReuseResult.ready:
          signedIn = true;
        case LibraryReuseResult.authentication:
          setState(() => _selected = null);
          final canRecover = await CampusNativeLogin.hasSavedForRecovery();
          if (!current() || (automatic && !canRecover)) return;
          _authPhase = _LibraryAuthPhase.loginRoute;
          signedIn = await _openLibraryLogin(
            reason: reason,
            recoverSavedCredentials: canRecover,
          );
        case LibraryReuseResult.network:
        case LibraryReuseResult.timeout:
        case LibraryReuseResult.unavailable:
        case LibraryReuseResult.forbidden:
        case LibraryReuseResult.unknown:
          reuseFailure = reuse;
        case LibraryReuseResult.cancelled:
          break;
      }
    } on Exception {
      return;
    } finally {
      if (_activeAuthOp == op) {
        final stillCurrent = current();
        _activeAuthOp = null;
        _authPhase = _LibraryAuthPhase.none;
        shouldResume = signedIn && stillCurrent;
        if (mounted) {
          setState(() {
            if (stillCurrent && reuseFailure != null) {
              _reuseFailure = reuseFailure;
              _reuseFailureReason = reason;
            }
            if (shouldResume) {
              _started = true;
              _selected = null;
            }
          });
        }
      }
    }
    if (!shouldResume ||
        !mounted ||
        _authOpSeq != op ||
        !schoolSessionEpoch.isCurrent(revision) ||
        !(automatic ? _canRecoverRead : _isForegroundActiveRoute)) {
      return;
    }
    await _resumeAfterLogin(verification);
  }

  Future<void> _authenticateManual({String reason = _defaultAuthReason}) async {
    if (_busy || _queries.loading) return;
    if (!_isForegroundActiveRoute) return;
    final op = ++_authOpSeq;
    final revision = schoolSessionEpoch.capture();
    final verification = _queries.pendingVerification;
    bool current() =>
        _activeAuthOp == op &&
        schoolSessionEpoch.isCurrent(revision) &&
        _isForegroundActiveRoute;

    setState(() {
      _activeAuthOp = op;
      _authPhase = _LibraryAuthPhase.reusing;
      _selected = null;
    });
    var signedIn = false;
    var shouldResume = false;
    try {
      await _queries.resetReaderForAuthentication();
      if (!current()) return;
      _authPhase = _LibraryAuthPhase.loginRoute;
      signedIn = await _openLibraryLogin(
        reason: reason,
        recoverSavedCredentials: false,
      );
    } on Exception {
      return;
    } finally {
      if (_activeAuthOp == op) {
        final stillCurrent = current();
        _activeAuthOp = null;
        _authPhase = _LibraryAuthPhase.none;
        shouldResume = signedIn && stillCurrent;
        if (mounted) {
          setState(() {
            if (shouldResume) {
              _reuseFailure = null;
              _started = true;
            }
          });
        }
      }
    }
    if (!shouldResume ||
        !mounted ||
        _authOpSeq != op ||
        !schoolSessionEpoch.isCurrent(revision) ||
        !_isForegroundActiveRoute) {
      return;
    }
    await _resumeAfterLogin(verification);
  }

  Future<void> _official() async {
    if (_busy || !_isForegroundActiveRoute) return;
    final foregroundSeq = _foregroundSeq;
    setState(() {
      _openingOfficial = true;
      _selected = null;
      _start = _end = null;
      _reuseFailure = null;
    });
    await _queries.clearSession();
    if (!mounted) return;
    if (foregroundSeq != _foregroundSeq || !_isForegroundActiveRoute) {
      setState(() => _openingOfficial = false);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: widget.officialPageBuilder ?? (_) => const LibrarySeatPage(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _openingOfficial = false;
      _started = true;
    });
    await (_showBookings
        ? _loadBookings(_bookingPage)
        : (_level == LibrarySelectionLevel.areaSeats && _area != null
              ? _loadSeats()
              : _loadAreas()));
  }

  Future<void> _selectSeatDate(DateTime date) async {
    if (_busy) return;
    final normalized = dateOnly(date);
    if (normalized == _date && _queries.seats != null && !_queries.failed) {
      return;
    }
    _queries.clearSubmission();
    _searchController.clear();
    setState(() {
      _date = normalized;
      _start = _end = null;
      _selected = null;
      _searchQuery = '';
      _gridSegment = -1;
    });
    await _loadSeats();
  }

  Future<void> _chooseDate() async {
    if (_busy) return;
    final today = dateOnly(_currentSchoolNow());
    final date = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: calendarAdd(today, 365),
      helpText: '选择预约日期',
    );
    if (date == null || !mounted) return;
    await _selectSeatDate(date);
  }

  Future<void> _chooseArea(List<LibraryArea> areas) async {
    if (_busy || areas.isEmpty) return;
    final chosen = await showLibraryAreaSheet(
      context,
      areas: areas,
      selected: _area,
    );
    if (chosen == null || chosen.id == _area?.id || !mounted) return;
    _queries.clearSubmission();
    _searchController.clear();
    final slot = matchLibraryZoneSlot(chosen);
    setState(() {
      _level = LibrarySelectionLevel.areaSeats;
      _selectedFloor = chosen.floor.trim().isEmpty
          ? (_selectedFloor ?? '座位区域')
          : chosen.floor.trim();
      _area = chosen;
      _activeZoneSlot = slot;
      _activeZoneAnchor = libraryZoneAnchor(slot);
      _recentZoneSlot = null;
      _start = _end = null;
      _selected = null;
      _searchQuery = '';
      _gridSegment = -1;
    });
    await _loadSeats();
  }

  Future<void> _chooseTimeSlot({LibrarySeat? focusSeat}) async {
    if (_busy) return;
    final seats = _queries.seats ?? const <LibrarySeat>[];
    final openHours = focusSeat != null && focusSeat.hours.isNotEmpty
        ? focusSeat.hours
        : seats
              .firstWhere(
                (seat) => seat.hours.isNotEmpty,
                orElse: () => const LibrarySeat(
                  id: '',
                  label: '',
                  open: true,
                  viewOnly: false,
                  hours: [(510, 1320)],
                  reservations: [],
                ),
              )
              .hours;
    final rule =
        focusSeat?.rule ??
        seats.map((seat) => seat.rule).whereType<LibrarySeatRule>().firstOrNull;
    final picked = await showLibraryTimeSlotSheet(
      context,
      date: _date,
      currentSchoolNow: _currentSchoolNow(),
      initialStart: _start,
      initialEnd: _end,
      openHours: openHours,
      focusSeat: focusSeat,
      rule: rule,
    );
    if (picked == null || !mounted) return;
    _queries.clearSubmission();
    setState(() {
      _start = picked.start;
      _end = picked.end;
      if (picked.selectSeat &&
          focusSeat != null &&
          focusSeat.statusOn(
                _date,
                libraryTimeMinutes(picked.start),
                libraryTimeMinutes(picked.end),
              ) ==
              LibrarySeatStatus.available) {
        _selected = focusSeat.id;
        if (_statusFilter == LibrarySeatStatus.partial) {
          _statusFilter = null;
        }
      } else {
        _selected = null;
      }
    });
  }

  void _toggleStatusFilter(LibrarySeatStatus status) {
    if (_busy) return;
    setState(() {
      _statusFilter = _statusFilter == status ? null : status;
      if (_statusFilter != null &&
          _statusFilter != LibrarySeatStatus.available) {
        _selected = null;
      }
    });
  }

  void _handleSeatSelect(LibrarySeat seat) {
    if (_busy) return;
    _queries.clearSubmission();
    setState(() => _selected = _selected == seat.id ? null : seat.id);
  }

  void _handleUnavailableTap(LibrarySeat seat, LibrarySeatStatus status) {
    if (_busy) return;
    final label = LibrarySeatPalette.statusLabel(status);
    showAppNotice(
      context,
      '${seat.label} 当前时段$label',
      bottomInset: _noticeBottomInset,
    );
  }

  Future<void> _chooseBookingDates() async {
    if (_busy) return;
    final today = dateOnly(_currentSchoolNow());
    final range = await showDateRangePicker(
      context: context,
      firstDate: calendarAdd(today, -365),
      lastDate: calendarAdd(today, 365),
      initialDateRange: DateTimeRange(start: _bookingBegin, end: _bookingEnd),
      helpText: '选择预约查询范围',
    );
    if (range == null || !mounted) return;
    _bookingBegin = dateOnly(range.start);
    _bookingEnd = dateOnly(range.end);
    _bookingPage = 1;
    await _loadBookings(1);
  }

  Future<void> _selectBookingRange(DateTime begin, DateTime end) async {
    if (_busy) return;
    final nextBegin = dateOnly(begin);
    final nextEnd = dateOnly(end);
    if (nextBegin == _bookingBegin &&
        nextEnd == _bookingEnd &&
        _queries.bookings != null &&
        !_queries.failed) {
      return;
    }
    _bookingBegin = nextBegin;
    _bookingEnd = nextEnd;
    _bookingPage = 1;
    await _loadBookings(1);
  }

  void _switch(bool bookings) {
    if (bookings == _showBookings || _busy) return;
    setState(() => _selectSection(bookings));
    if (bookings) {
      unawaited(_loadBookings(_bookingPage));
    } else if (_level == LibrarySelectionLevel.areaSeats && _area != null) {
      unawaited(_loadSeats());
    } else if (_queries.areas == null) {
      unawaited(_loadAreas());
    }
  }

  List<String> _ruleLines(LibrarySeat seat) {
    final lines = <String>[];
    if (seat.hours.isNotEmpty) {
      final windows = seat.hours
          .map((h) => '${formatClockMinutes(h.$1)}–${formatClockMinutes(h.$2)}')
          .join('、');
      lines.add('当日开放：$windows');
    }
    final rule = seat.rule;
    if (rule != null) {
      final min = rule.minMinutes;
      final max = rule.maxMinutes;
      if ((min != null && min > 0) || (max != null && max > 0)) {
        final parts = [
          if (min != null && min > 0) '最短 ${formatLibraryDuration(min)}',
          if (max != null && max > 0) '最长 ${formatLibraryDuration(max)}',
        ];
        lines.add('允许时长：${parts.join(' · ')}');
      }
      final earliest = rule.earliestMinutes;
      final latest = rule.latestMinutes;
      if (earliest != null || latest != null) {
        if ((earliest ?? 0) == 0 && (latest ?? 0) == 0) {
          lines.add('提前预约范围：当天');
        } else if (earliest != null && earliest > 0) {
          final latestText = latest != null && latest > 0
              ? '提前 ${formatLibraryDuration(latest)} 至 '
              : '最多提前 ';
          lines.add('提前预约范围：$latestText${formatLibraryDuration(earliest)}');
        }
      }
      if (rule.limitLabels.isNotEmpty) {
        lines.add('规则限制：${rule.limitLabels.join('、')}');
      }
    }
    return lines;
  }

  Future<void> _confirmReservation(
    LibrarySeat seat,
    TimeOfDay start,
    TimeOfDay end,
  ) async {
    if (_busy) return;
    final startMin = libraryTimeMinutes(start);
    final endMin = libraryTimeMinutes(end);
    final now = _currentSchoolNow();
    final pastTodayStart =
        _date == dateOnly(now) && startMin < now.hour * 60 + now.minute;
    final durationIssue = seat.rule?.durationViolation(startMin, endMin);
    final blockingReason = pastTodayStart
        ? '开始时间早于当前时间，请先调整开始时间。'
        : durationIssue;
    final area = _area;
    if (area == null) return;
    final request = LibraryBookingRequest(
      areaId: area.id,
      areaName: area.name,
      areaLabel: area.label,
      seatId: seat.id,
      seatLabel: seat.label,
      date: _date,
      startMinutes: startMin,
      endMinutes: endMin,
      rule: seat.rule,
    );
    final confirmation = _queries.confirmationFor(request);
    final ruleLines = _ruleLines(seat);
    final proceed = await showLibraryConfirmReservationSheet(
      context,
      seat: seat,
      areaLabel: request.areaLabel,
      date: request.date,
      start: start,
      end: end,
      ruleLines: ruleLines,
      blockingReason: blockingReason,
    );

    if (proceed != true || !mounted || _busy) return;
    final outcome = await _queries.submitReservation(
      confirmation,
      stillSelected: () =>
          mounted &&
          widget.active &&
          !widget.demo &&
          !_showBookings &&
          _level == LibrarySelectionLevel.areaSeats &&
          _area?.id == request.areaId &&
          _selected == request.seatId &&
          _date == request.date &&
          _start == start &&
          _end == end,
    );
    if (!mounted || outcome == null) return;
    setState(() => _selected = null);

    if ((outcome.kind == LibrarySubmissionKind.uncertain ||
            outcome.kind == LibrarySubmissionKind.submittedUnverified) &&
        widget.active &&
        !_showBookings &&
        _seatScroll.hasClients) {
      _seatScroll.jumpTo(_seatScroll.position.minScrollExtent);
    }
  }

  // Measure the rendered switcher, including wrapped text and the outgoing
  // capsule. Layout notifications must not rebuild the list during layout.
  bool _onCapsuleResize(SizeChangedLayoutNotification notification) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _capsuleKey.currentContext?.size?.height;
      if (height != null && height != _capsuleHeight) {
        setState(() => _capsuleHeight = height);
      }
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final canStepBack = _canStepBack;
    if (widget.embedded) {
      if (widget.demo) {
        return LibraryEmbeddedNotice(
          contentInsets: widget.contentInsets,
          scrollController: widget.scrollController,
          title: '合成示例模式',
          detail: '示例模式不连接图书馆。',
          actions: [
            if (widget.onExitDemo != null)
              AppActionButton(
                label: '退出示例',
                icon: AppIcons.check,
                onPressed: widget.onExitDemo,
              ),
          ],
        );
      }
      if (!_canRunNativeQueries) {
        return LibraryEmbeddedNotice(
          contentInsets: widget.contentInsets,
          scrollController: widget.scrollController,
          title: '图书馆座位预约',
          detail: '座位预约目前支持 Android。',
        );
      }
      return PopScope(
        canPop: !canStepBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && canStepBack) _stepBack();
        },
        child: ListenableBuilder(
          listenable: _queries,
          builder: (_, _) => _content(context),
        ),
      );
    }
    final body = widget.demo
        ? LibraryEmbeddedNotice(
            contentInsets: widget.contentInsets,
            scrollController: widget.scrollController,
            title: '合成示例模式',
            detail: '示例模式不连接图书馆。',
            actions: [
              if (widget.onExitDemo != null)
                AppActionButton(
                  label: '退出示例',
                  icon: AppIcons.check,
                  onPressed: widget.onExitDemo,
                ),
            ],
          )
        : _canRunNativeQueries
        ? ListenableBuilder(
            listenable: _queries,
            builder: (_, _) => _content(context),
          )
        : const Center(child: Text('座位预约目前支持 Android。'));
    return PopScope(
      canPop: !canStepBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canStepBack) _stepBack();
      },
      child: QuietBackdrop(
        tab: 2,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text(
              '图书馆座位预约',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            leading: IconButton(
              tooltip: '返回',
              icon: const AppIcon(AppIcons.arrowBack),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              if (!widget.demo && _canRunNativeQueries)
                ListenableBuilder(
                  listenable: _queries,
                  builder: (_, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: '刷新座位或预约',
                        child: IconButton(
                          key: const ValueKey('library-refresh-button'),
                          onPressed: _busy || _queries.loading
                              ? null
                              : _handleTabRefresh,
                          icon: const AppIcon(AppIcons.refresh),
                        ),
                      ),
                      Tooltip(
                        message: '打开学校预约网页',
                        child: IconButton(
                          key: const ValueKey('library-official-button'),
                          onPressed: _busy ? null : _official,
                          icon: const AppIcon(AppIcons.globe),
                        ),
                      ),
                    ],
                  ),
                ),
              const DockPinButton(PinnedDockFeature.library),
            ],
          ),
          body: SafeArea(top: false, child: body),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final seats = _queries.seats;
    final page = _queries.bookings;
    final start = _start, end = _end;
    final hasValidRange =
        start != null &&
        end != null &&
        libraryTimeMinutes(start) < libraryTimeMinutes(end);

    final hasFloorMap = canUseLibraryFloorMap(seats);
    final usingMap = hasFloorMap && _mapView;
    final trimmedQuery = _searchQuery.trim().toLowerCase();
    final projection = LibrarySeatListProjection(
      seats: _showBookings ? const [] : seats ?? const [],
      date: _date,
      startMinutes: start == null ? null : libraryTimeMinutes(start),
      endMinutes: end == null ? null : libraryTimeMinutes(end),
      selectedId: _selected,
      filter: _statusFilter,
      query: usingMap ? '' : trimmedQuery,
    );
    final selectedSeat = projection.selectedSeat;
    final searchedItems = projection.searchMatches;
    final segmentCount =
        usingMap ||
            trimmedQuery.isNotEmpty ||
            searchedItems.length <= _gridSegmentSize
        ? 0
        : (searchedItems.length / _gridSegmentSize).ceil();
    final activeSegment = segmentCount <= 1
        ? -1
        : _gridSegment.clamp(-1, segmentCount - 1);
    final segmentLabels = segmentCount <= 1
        ? const <String>[]
        : [
            for (var i = 0; i < segmentCount; i++)
              '${i * _gridSegmentSize + 1}–${math.min((i + 1) * _gridSegmentSize, searchedItems.length)}',
          ];
    final gridItems = activeSegment < 0
        ? searchedItems
        : searchedItems.sublist(
            activeSegment * _gridSegmentSize,
            math.min(
              (activeSegment + 1) * _gridSegmentSize,
              searchedItems.length,
            ),
          );

    final insets = widget.embedded
        ? (widget.contentInsets ?? EdgeInsets.zero)
        : EdgeInsets.zero;
    final contentWidth = math.max(
      240.0,
      math.min(MediaQuery.sizeOf(context).width, 1000.0) -
          (AppSpace.lg * 2 + insets.left + insets.right),
    );
    final gridColumns = LibrarySeatGridRow.columnsFor(context, contentWidth);
    final gridRowCount = (gridItems.length / gridColumns).ceil();

    final now = _currentSchoolNow();
    final (
      focus: bookingFocusRows,
      history: bookingHistoryRows,
    ) = partitionLibraryBookings(
      _showBookings ? page?.rows ?? const [] : const [],
      now,
    );
    final bookingWidgets = <Widget>[
      for (final row in bookingFocusRows)
        LibraryBookingFocusTicket(
          row: row,
          now: now,
          canCancel: _queries.canCancelBooking(row),
          busy: _busy,
          onCancel: () => _confirmCancellation(row),
          onOpenOfficial: _official,
        ),
      if (bookingFocusRows.isNotEmpty && bookingHistoryRows.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            AppSpace.sm,
          ),
          child: Text(
            '近期记录',
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      for (final row in bookingHistoryRows)
        LibraryBookingHistoryRow(
          row: row,
          canCancel: _queries.canCancelBooking(row),
          busy: _busy,
          onCancel: () => _confirmCancellation(row),
        ),
    ];

    final floors = groupLibraryFloors(_queries.areas ?? const []);
    final currentFloorGroup = _selectedFloor == null
        ? floors.firstOrNull
        : floors.where((g) => g.floor == _selectedFloor).firstOrNull ??
              floors.firstOrNull;
    final activeFloorGroup =
        currentFloorGroup ??
        (_area == null
            ? null
            : LibraryFloorGroup(
                floor: _area!.floor,
                areas: [_area!],
                kind: classifyLibraryFloor(_area!.floor, [_area!]),
              ));

    final showCapsule =
        !_showBookings &&
        _level == LibrarySelectionLevel.areaSeats &&
        selectedSeat != null &&
        hasValidRange;
    final capsuleBottom = widget.embedded ? insets.bottom : AppSpace.md;
    final bottomInset = showCapsule
        ? capsuleBottom + _capsuleHeight + AppSpace.sm
        : (widget.embedded ? insets.bottom : 0.0) + AppSpace.xxl;
    final hasBottomList = _showBookings && bookingWidgets.isNotEmpty;

    Widget buildGridSection() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LibrarySeatGridControls(
          searchController: _searchController,
          query: _searchQuery,
          totalFilteredCount: searchedItems.length,
          segmentIndex: activeSegment,
          segmentCount: segmentCount,
          segmentLabels: segmentLabels,
          onQueryChanged: (value) => setState(() {
            _searchQuery = value;
            _gridSegment = -1;
          }),
          onSegmentSelected: (index) => setState(() => _gridSegment = index),
        ),
        if (gridItems.isEmpty && trimmedQuery.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md),
          LibraryEmptySeatCard(
            message: '未找到包含“${_searchQuery.trim()}”的座位',
            actionLabel: '清空搜索',
            onPressed: () {
              _searchController.clear();
              setState(() => _searchQuery = '');
            },
          ),
        ] else if (gridRowCount > 0) ...[
          const SizedBox(height: AppSpace.md),
          for (var rowIndex = 0; rowIndex < gridRowCount; rowIndex++) ...[
            if (rowIndex > 0) const SizedBox(height: AppSpace.sm),
            LibrarySeatGridRow(
              items: gridItems.sublist(
                rowIndex * gridColumns,
                math.min((rowIndex + 1) * gridColumns, gridItems.length),
              ),
              columns: gridColumns,
              date: _date,
              start: start,
              end: end,
              hasValidRange: hasValidRange,
              selectedSeatId: _selected,
              busy: _busy,
              onSelectSeat: _handleSeatSelect,
              onInspectPartial: (seat) =>
                  unawaited(_chooseTimeSlot(focusSeat: seat)),
              onUnavailableTap: _handleUnavailableTap,
            ),
          ],
        ],
      ],
    );

    // Keep the progress bar for authentication, writes, and reads with data.
    final loading = _queries.loading && !_busy;
    final loadingBookings = loading && _showBookings && page == null;
    final loadingSeats =
        loading &&
        !_showBookings &&
        _level == LibrarySelectionLevel.areaSeats &&
        seats == null;
    final loadingFloors =
        loading &&
        !_showBookings &&
        switch (_level) {
          LibrarySelectionLevel.floors => _queries.areas == null,
          LibrarySelectionLevel.floorMap => currentFloorGroup == null,
          LibrarySelectionLevel.areaSeats => false,
        };
    final showSkeleton = loadingFloors || loadingSeats || loadingBookings;

    Widget buildSpatialSeatContent() {
      if (loadingFloors) {
        return const LibraryQuerySkeleton(LibrarySkeletonRegion.floors);
      }
      switch (_level) {
        case LibrarySelectionLevel.floors:
          if (_queries.areas?.isEmpty == true) {
            return QuietCard(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Text(
                  '暂无座位区域',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
          if (floors.isEmpty) {
            return const SizedBox.shrink();
          }
          return LibraryFloorListView(
            floors: floors,
            recentFloor: _recentFloor,
            busy: _busy,
            onSelectFloor: _openFloor,
          );
        case LibrarySelectionLevel.floorMap:
          if (currentFloorGroup == null) {
            return const SizedBox.shrink();
          }
          return LibraryFloorSchematicView(
            group: currentFloorGroup,
            recentZoneSlot: _recentZoneSlot,
            busy: _busy,
            onSelectZone: _openZone,
            onBackToFloors: _backToFloors,
          );
        case LibrarySelectionLevel.areaSeats:
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LibrarySeatControls(
                loading: loadingSeats,
                projection: projection,
                availableAreas: _queries.areas,
                start: _start,
                end: _end,
                today: dateOnly(_currentSchoolNow()),
                date: _date,
                activeZoneSlot: _activeZoneSlot,
                busy: _busy,
                statusFilter: _statusFilter,
                selectSeatDate: _selectSeatDate,
                onMapChanged: (value) => setState(() => _mapView = value),
                backToFloorMap: _backToFloorMap,
                chooseDate: _chooseDate,
                chooseTimeSlot: _chooseTimeSlot,
                toggleStatusFilter: _toggleStatusFilter,
                floorGroup: activeFloorGroup,
                seats: seats,
                hasFloorMap: hasFloorMap,
                usingMap: usingMap,
              ),
              if (loadingSeats) ...[
                const SizedBox(height: AppSpace.md),
                const LibraryQuerySkeleton(LibrarySkeletonRegion.seats),
              ],
              if (seats != null && seats.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                if (projection.statusMatches.isEmpty)
                  LibraryEmptySeatCard(
                    message: _statusFilter == LibrarySeatStatus.partial
                        ? '当前时段暂无半空闲座位'
                        : '当前时段暂无空闲座位',
                    actionLabel: '显示全部',
                    onPressed: () => setState(() => _statusFilter = null),
                  )
                else
                  LibrarySeatViewModeTransition(
                    usingMap: usingMap,
                    mapChild: LibrarySeatFloorMap(
                      key: ValueKey('library-floor-map-${_area?.id ?? ''}'),
                      allSeats: projection.entries,
                      visibleSeats: projection.statusMatches,
                      selectedSeatId: _selected,
                      busy: _busy,
                      onSelectSeat: _handleSeatSelect,
                      onInspectPartial: (seat) =>
                          unawaited(_chooseTimeSlot(focusSeat: seat)),
                      onUnavailableTap: _handleUnavailableTap,
                    ),
                    gridChild: buildGridSection(),
                  ),
              ],
            ],
          );
      }
    }

    final spatialContentKey = switch (_level) {
      LibrarySelectionLevel.floors => 'floors',
      LibrarySelectionLevel.floorMap =>
        'floor:${currentFloorGroup?.floor ?? _selectedFloor ?? ''}',
      LibrarySelectionLevel.areaSeats => 'area:${_area?.id ?? ''}',
    };

    final scrollView = CustomScrollView(
      key: widget.embedded
          ? const PageStorageKey('library-tab-page')
          : PageStorageKey(
              _showBookings ? 'library_bookings' : 'library_seats',
            ),
      controller: _seatScroll,
      slivers: [
        if (widget.embedded)
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg + insets.left,
            AppSpace.md,
            AppSpace.lg + insets.right,
            hasBottomList ? AppSpace.sm : bottomInset,
          ),
          sliver: SliverList.list(
            children: [
              IgnorePointer(
                ignoring: _busy,
                child: Opacity(
                  opacity: _busy ? 0.65 : 1.0,
                  child: AppSectionSwitch(
                    tabs: const ['选座', '我的预约'],
                    selectedIndex: _showBookings ? 1 : 0,
                    onSelected: (index) => _switch(index == 1),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              const LibraryCampusNetworkNotice(),
              if (_busy || (_queries.loading && !showSkeleton)) ...[
                const SizedBox(height: AppSpace.sm),
                const ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
                if (_queries.submitting) ...[
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    _showBookings ? '正在核对并取消预约…' : '正在核对余位并提交预约…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
              if (_queries.submission != null) ...[
                const SizedBox(height: AppSpace.md),
                LibrarySubmissionCard(
                  state: _queries.submission!,
                  busy: _busy,
                  openBookingsFor: _openBookingsFor,
                  clearSubmission: _queries.clearSubmission,
                  openOfficial: _official,
                  loadSeats: _loadSeats,
                  authenticate: () => _authenticate(reason: '登录后核对本次预约记录'),
                ),
              ],
              if (_reuseFailure != null) ...[
                const SizedBox(height: AppSpace.md),
                LibrarySessionReuseFailureCard(
                  result: _reuseFailure!,
                  hasPendingWriteVerification:
                      _queries.pendingVerification != null,
                  busy: _busy,
                  loading: _queries.loading,
                  onRetry: () =>
                      unawaited(_authenticate(reason: _reuseFailureReason)),
                  onManualLogin: () => unawaited(
                    _authenticateManual(reason: _reuseFailureReason),
                  ),
                  onOpenOfficial: _official,
                ),
              ],
              if (_queries.sessionCleared &&
                  _reuseFailure == null &&
                  !_queries.loading &&
                  !_queries.needsLogin &&
                  !_queries.failed) ...[
                const SizedBox(height: AppSpace.md),
                LibrarySeatStatusCard(
                  title: '学校会话已清除',
                  detail: '必要时在学校页面完成验证。',
                  actions: [
                    AppActionButton(
                      label: '登录校园账号',
                      icon: AppIcons.chevronRight,
                      onPressed: _busy ? null : _authenticate,
                    ),
                    AppActionButton(
                      label: '刷新',
                      icon: AppIcons.refresh,
                      outlined: true,
                      onPressed: _busy
                          ? null
                          : () => _showBookings
                                ? _loadBookings(_bookingPage)
                                : _loadSeats(),
                    ),
                  ],
                ),
              ],
              if (_queries.needsLogin &&
                  _reuseFailure == null &&
                  _authPhase != _LibraryAuthPhase.reusing &&
                  !(_showBookings && _queries.cancellation != null) &&
                  _queries.submission?.kind !=
                      LibrarySubmissionKind.authInterrupted) ...[
                const SizedBox(height: AppSpace.md),
                LibrarySeatStatusCard(
                  title: '需要登录学校账号',
                  detail: '必要时在学校页面完成验证。',
                  isError: false,
                  actions: [
                    AppActionButton(
                      label: '登录校园账号',
                      icon: AppIcons.chevronRight,
                      onPressed: _busy ? null : _authenticate,
                    ),
                  ],
                ),
              ],
              if (_queries.failed) ...[
                const SizedBox(height: AppSpace.md),
                LibrarySeatStatusCard(
                  title: '查询未完成',
                  detail: '未能读取学校座位或预约数据，请检查网络后重试，或打开学校预约网页查看。',
                  isError: true,
                  actions: [
                    if (_queries.pendingVerification case final query?)
                      AppActionButton(
                        label: '重试核对',
                        icon: AppIcons.refresh,
                        onPressed: _queries.loading || _busy
                            ? null
                            : () => _openBookingQuery(query),
                      ),
                    AppActionButton(
                      label: '重试查询',
                      icon: AppIcons.refresh,
                      onPressed: _queries.loading || _busy
                          ? null
                          : () => _showBookings
                                ? _loadBookings(_bookingPage)
                                : _loadSeats(),
                    ),
                    AppActionButton(
                      label: '打开学校预约网页',
                      icon: AppIcons.chevronRight,
                      outlined: true,
                      onPressed: _busy ? null : _official,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              if (_showBookings) ...[
                FadeTransition(
                  opacity: _sectionOpacity,
                  child: LibraryBookingsControlsCard(
                    begin: _bookingBegin,
                    end: _bookingEnd,
                    now: now,
                    page: page,
                    busy: _busy,
                    loading: _queries.loading,
                    onSelectRange: (b, e) =>
                        unawaited(_selectBookingRange(b, e)),
                    onChooseCustomRange: _chooseBookingDates,
                    onRefresh: () => unawaited(_loadBookings(_bookingPage)),
                    onPageChanged: (nextPage) =>
                        unawaited(_loadBookings(nextPage)),
                  ),
                ),
                if (_queries.cancellation != null) ...[
                  const SizedBox(height: AppSpace.md),
                  LibraryCancellationCard(
                    result: _queries.cancellation!,
                    needsLogin: _queries.needsLogin,
                    busy: _busy,
                    loading: _queries.loading,
                    loadBookings: () => _loadBookings(_bookingPage),
                    authenticate: _authenticate,
                    openOfficial: _official,
                  ),
                ],
                if (loadingBookings) ...[
                  const SizedBox(height: AppSpace.sm),
                  const LibraryQuerySkeleton(LibrarySkeletonRegion.bookings),
                ],
                if (page != null && page.rows.isEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  LibraryBookingsEmptyCard(
                    page: page,
                    begin: _bookingBegin,
                    end: _bookingEnd,
                    now: now,
                    busy: _busy,
                    onGoToSelectSeat: () => _switch(false),
                    onViewRecent30Days: () {
                      final today = dateOnly(now);
                      unawaited(
                        _selectBookingRange(
                          calendarAdd(today, -29),
                          calendarAdd(today, 1),
                        ),
                      );
                    },
                  ),
                ],
              ] else ...[
                if (loadingFloors ||
                    floors.isNotEmpty ||
                    _level != LibrarySelectionLevel.floors) ...[
                  LibrarySpatialBreadcrumbBar(
                    level: _level,
                    floorName: currentFloorGroup?.floor ?? _selectedFloor,
                    areaName: _area?.name,
                    onChooseArea: switch (_queries.areas) {
                      final areas? when areas.isNotEmpty => () => _chooseArea(
                        areas,
                      ),
                      _ => null,
                    },
                    busy: _busy,
                    onSelectFloors: _backToFloors,
                    onSelectFloorMap: _backToFloorMap,
                  ),
                  const SizedBox(height: AppSpace.sm),
                ],
                FadeTransition(
                  opacity: _sectionOpacity,
                  child: LibrarySpatialLevelTransition(
                    level: _level.index,
                    contentKey: spatialContentKey,
                    focusAnchor: _activeZoneAnchor,
                    child: buildSpatialSeatContent(),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_showBookings && bookingWidgets.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.only(
              left: insets.left,
              right: insets.right,
              bottom: bottomInset,
            ),
            sliver: SliverFadeTransition(
              opacity: _sectionOpacity,
              sliver: SliverList.builder(
                itemCount: bookingWidgets.length,
                itemBuilder: (_, index) => bookingWidgets[index],
              ),
            ),
          ),
      ],
    );

    final reduced = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        AppSkeletonScope(
          reducedMotion: reduced || !showSkeleton || !widget.active,
          child: scrollView,
        ),
        Positioned(
          left: AppSpace.lg + insets.left,
          right: AppSpace.lg + insets.right,
          bottom: capsuleBottom,
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: _onCapsuleResize,
            child: SizeChangedLayoutNotifier(
              key: _capsuleKey,
              child: IgnorePointer(
                ignoring: !showCapsule,
                child: AnimatedSwitcher(
                  duration: reduced ? Duration.zero : AppMotion.contentEnter,
                  reverseDuration: reduced
                      ? Duration.zero
                      : AppMotion.contentExit,
                  switchInCurve: AppMotion.navigationCurve,
                  switchOutCurve: AppMotion.navigationCurve,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      for (final prev in previousChildren)
                        ExcludeSemantics(
                          child: ExcludeFocus(
                            child: IgnorePointer(child: prev),
                          ),
                        ),
                      ?currentChild,
                    ],
                  ),
                  transitionBuilder: (child, animation) => reduced
                      ? child
                      : FadeTransition(
                          opacity: animation,
                          child: BackdropSuspensionAnimation(
                            animation: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.14),
                                end: Offset.zero,
                              ).animate(animation),
                              child: ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.95,
                                  end: 1.0,
                                ).animate(animation),
                                alignment: Alignment.bottomCenter,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                  child: showCapsule
                      ? LibrarySelectedSeatCapsule(
                          key: const ValueKey('library-seat-capsule-shell'),
                          seat: selectedSeat,
                          start: start,
                          end: end,
                          area: _area,
                          date: _date,
                          busy: _busy,
                          clear: () => setState(() => _selected = null),
                          confirm: () =>
                              _confirmReservation(selectedSeat, start, end),
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('library-no-capsule'),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmCancellation(LibraryBooking row) async {
    if (_busy || !_queries.canCancelBooking(row)) return;
    final confirmation = _queries.confirmationFor(row);
    final proceed = await showLibraryConfirmCancelSheet(context, booking: row);
    if (proceed != true ||
        !mounted ||
        _busy ||
        !widget.active ||
        widget.demo ||
        !_showBookings) {
      return;
    }
    await _queries.cancelBooking(confirmation, (
      begin: _bookingBegin,
      end: _bookingEnd,
      page: _bookingPage,
    ));
  }
}
