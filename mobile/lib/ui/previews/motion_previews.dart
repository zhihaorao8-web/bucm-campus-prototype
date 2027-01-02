import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_semantic_colors.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../classroom/classroom_small_window.dart';
import '../common/acrylic_surface.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_controls.dart';
import '../common/app_icon_controls.dart' show AppExpansionTile;
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_motion_primitives.dart';
import '../common/app_route_selector.dart';
import '../common/app_section_switch.dart';
import '../common/app_sheet_header.dart';
import '../common/app_theme.dart';
import '../common/course_interaction.dart';
import '../common/course_surface.dart';
import '../common/quiet_backdrop.dart' show ambientMotionEnabledProvider;
import '../common/visual_policy.dart';
import '../schedule/week_navigation.dart';
import '../schedule/weekday_tabs.dart';
import '../shell/dock_pin_button.dart';
import '../shell/glass_navigation.dart';

/// Shared in-memory appearance repository for isolated widget previews.
class _PreviewAppearanceRepository implements AppearanceRepository {
  AppearanceSettings _settings = const AppearanceSettings();

  @override
  Future<AppearanceSettings> load() async => _settings;

  @override
  Future<void> save(AppearanceSettings value) async {
    _settings = value;
  }
}

/// Applies the project's Material + MIUIX theme bridge to widget previews.
final class AppPreviewThemeData extends PreviewThemeData {
  const AppPreviewThemeData();

  @override
  Widget apply(BuildContext context, Widget child) {
    final brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light;
    return Theme(
      data: appTheme(brightness),
      child: MiuixThemeBridge(child: child),
    );
  }
}

PreviewThemeData appPreviewTheme() => const AppPreviewThemeData();

PreviewLocalizationsData appPreviewLocalizations() =>
    const PreviewLocalizationsData(
      locale: Locale('zh', 'CN'),
      supportedLocales: [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );

/// Resolves root-relative `assets/...` keys against the `campus_schedule`
/// package bundle when hosted inside `flutter widget-preview`.
class _PreviewPackageAssetBundle extends CachingAssetBundle {
  _PreviewPackageAssetBundle(this._inner);

  final AssetBundle _inner;

  @override
  Future<ByteData> load(String key) async {
    if (key.startsWith('assets/')) {
      try {
        return await _inner.load('packages/campus_schedule/$key');
      } catch (_) {
        // Fall back to the original key if hosted as the root package.
      }
    }
    return _inner.load(key);
  }
}

Widget appPreviewWrapper(Widget child) => DefaultAssetBundle(
  bundle: _PreviewPackageAssetBundle(rootBundle),
  child: ProviderScope(
    overrides: [
      appearanceRepositoryProvider.overrideWithValue(
        _PreviewAppearanceRepository(),
      ),
    ],
    child: Scaffold(backgroundColor: Colors.transparent, body: child),
  ),
);

/// Renders both light and dark previews for interactive motion inspection.
final class AppMotionPreview extends MultiPreview {
  const AppMotionPreview({
    required this.name,
    this.group = '动效预览',
    this.size = const Size(390, 320),
  });

  final String name;
  final String group;
  final Size size;

  @override
  List<Preview> get previews => const [
    Preview(brightness: Brightness.light),
    Preview(brightness: Brightness.dark),
  ];

  @override
  List<Preview> transform() {
    return super.transform().map((preview) {
      final mode = preview.brightness == Brightness.dark ? '深色' : '浅色';
      final builder = preview.toBuilder()
        ..group = group
        ..name = '$name · $mode'
        ..size = size
        ..theme = appPreviewTheme
        ..localizations = appPreviewLocalizations
        ..wrapper = appPreviewWrapper;
      return builder.build();
    }).toList();
  }
}

@AppMotionPreview(name: '悬浮底栏液态玻璃', size: Size(412, 280))
Widget dockLiquidGlassPreview() => const _DockLiquidGlassPreview();

@AppMotionPreview(name: '分段弹簧切换', size: Size(390, 260))
Widget segmentSpringPreview() => const _SegmentSpringPreview();

@AppMotionPreview(name: '锚定浮层与抽屉', size: Size(390, 340))
Widget anchoredPopoverPreview() => const _AnchoredPopoverPreview();

@AppMotionPreview(name: '按钮与卡片按压回弹', size: Size(390, 320))
Widget pressableSpringPreview() => const _PressableSpringPreview();

@AppMotionPreview(name: '阶段2：图钉、周次与星期条', size: Size(390, 380))
Widget stage2ScheduleMotionPreview() => const _Stage2ScheduleMotionPreview();

@AppMotionPreview(name: '阶段2：小窗 PiP 边角吸附', size: Size(390, 320))
Widget stage2SmallWindowPreview() => const _Stage2SmallWindowPreview();

@AppMotionPreview(name: '阶段3：焦点呼吸点、折叠与进度', size: Size(390, 360))
Widget stage3FocusMotionPreview() => const _FocusMotionPreview();

@AppMotionPreview(name: '阶段3：选座日期滑块与稳定胶囊', size: Size(390, 320))
Widget stage3SeatMotionPreview() => const _SeatMotionPreview();

class _PreviewCanvas extends StatelessWidget {
  const _PreviewCanvas({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF101824), Color(0xFF1C2C42), Color(0xFF192434)]
              : const [Color(0xFFEAF2FF), Color(0xFFF6EEFF), Color(0xFFE9F8F5)],
        ),
      ),
      child: child,
    );
  }
}

class _DockLiquidGlassPreview extends StatefulWidget {
  const _DockLiquidGlassPreview();

  @override
  State<_DockLiquidGlassPreview> createState() =>
      _DockLiquidGlassPreviewState();
}

class _DockLiquidGlassPreviewState extends State<_DockLiquidGlassPreview> {
  int _selected = 0;
  int _lastSpan = 0;
  bool _fourSlots = true;

  List<GlassNavigationItem> get _items => GlassNavigation.itemsFor(
    _fourSlots ? PinnedDockFeature.library : PinnedDockFeature.none,
  );

  String get _tierLabel => switch (_lastSpan) {
    0 => '同席轻触（0 格 · 轻盈微抬）',
    1 => '相邻滑移（1 格 · 顺滑满抬）',
    2 => '跨格飞跃（2 格 · 拉伸增折射）',
    _ => '满栏滑翔（3 格 · 全幅流光）',
  };

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final safeSelected = _selected.clamp(0, items.length - 1);
    final colors = Theme.of(context).colorScheme;
    return _PreviewCanvas(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.md,
              AppSpace.lg,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前页签：${items[safeSelected].label}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        _tierLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _fourSlots = !_fourSlots;
                    _selected = _selected.clamp(0, _items.length - 1);
                    _lastSpan = 0;
                  }),
                  child: Text(_fourSlots ? '切换为 3 席' : '切换为 4 席'),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final tint in [
                  colors.primary.withValues(alpha: .28),
                  colors.tertiary.withValues(alpha: .26),
                  colors.secondary.withValues(alpha: .26),
                ])
                  Container(
                    width: 72,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          GlassNavigation(
            items: items,
            selected: safeSelected,
            onSelect: (index) => setState(() {
              _lastSpan = (index - safeSelected).abs();
              _selected = index;
            }),
          ),
        ],
      ),
    );
  }
}

class _SegmentSpringPreview extends StatefulWidget {
  const _SegmentSpringPreview();

  @override
  State<_SegmentSpringPreview> createState() => _SegmentSpringPreviewState();
}

class _SegmentSpringPreviewState extends State<_SegmentSpringPreview> {
  int _classroomTab = 0;
  int _libraryTab = 0;
  bool _daily = false;

  @override
  Widget build(BuildContext context) {
    return _PreviewCanvas(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.lg,
          children: [
            AppSectionSwitch(
              tabs: const ['录播', '直播'],
              selectedIndex: _classroomTab,
              onSelected: (index) => setState(() => _classroomTab = index),
            ),
            AppSectionSwitch(
              tabs: const ['选座', '我的预约'],
              selectedIndex: _libraryTab,
              blurKey: const ValueKey('preview-library-switch-blur'),
              onSelected: (index) => setState(() => _libraryTab = index),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _daily ? '当前：日视图' : '当前：周视图',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                ScheduleModeSwitch(
                  daily: _daily,
                  onChanged: (value) => setState(() => _daily = value),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnchoredPopoverPreview extends StatefulWidget {
  const _AnchoredPopoverPreview();

  @override
  State<_AnchoredPopoverPreview> createState() =>
      _AnchoredPopoverPreviewState();
}

class _AnchoredPopoverPreviewState extends State<_AnchoredPopoverPreview> {
  String _route = '校园网直连';
  String _term = '2026-2027-1';

  Future<void> _openRouteMenu(BuildContext anchor) async {
    final picked = await showAppAnchoredMenu<String>(
      context: context,
      anchorContext: anchor,
      headerTitle: '访问线路',
      barrierLabel: '关闭访问线路菜单',
      alignEnd: true,
      matchAnchorWidth: false,
      selected: _route,
      options: const [
        AppMenuOption(value: '校园网直连', label: '校园网直连'),
        AppMenuOption(value: '学校 WebVPN', label: '学校 WebVPN'),
      ],
    );
    if (mounted && picked != null) setState(() => _route = picked);
  }

  Future<void> _openTermMenu(BuildContext anchor) async {
    final picked = await showAppAnchoredMenu<String>(
      context: context,
      anchorContext: anchor,
      headerTitle: '选择学年学期',
      barrierLabel: '关闭学期菜单',
      selected: _term,
      options: const [
        AppMenuOption(value: '2026-2027-1', label: '2026-2027-1'),
        AppMenuOption(value: '2025-2026-2', label: '2025-2026-2'),
        AppMenuOption(value: '2025-2026-1', label: '2025-2026-1'),
      ],
    );
    if (mounted && picked != null) setState(() => _term = picked);
  }

  Future<void> _openSheet() => showQuietSheet<void>(
    context,
    headerBuilder: (_) => const AppSheetHeader(title: '流体抽屉预览'),
    builder: (context) => Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '当前线路：$_route · 当前学期：$_term',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpace.lg),
          AppActionButton(
            label: '完成',
            icon: AppIcons.check,
            prominent: true,
            expand: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _PreviewCanvas(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.md,
          children: [
            Row(
              children: [
                const AppInfoDisclosure(
                  label: '动效说明',
                  title: '锚点浮层',
                  content: '锚定浮层按触发点坐标做 0.90 到 1.0 绽放弹出，减少动画下即时切换。',
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    '点击 (i) 或菜单查看弹出动效',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                AppRouteSelector(label: _route, onOpen: _openRouteMenu),
              ],
            ),
            Builder(
              builder: (anchorContext) => AppActionButton(
                label: '学期：$_term',
                icon: AppIcons.calendar,
                outlined: true,
                expand: true,
                onPressed: () => _openTermMenu(anchorContext),
              ),
            ),
            AppActionButton(
              label: '打开 QuietSheet 抽屉',
              icon: AppIcons.sliders,
              prominent: true,
              expand: true,
              onPressed: _openSheet,
            ),
          ],
        ),
      ),
    );
  }
}

class _PressableSpringPreview extends StatefulWidget {
  const _PressableSpringPreview();

  @override
  State<_PressableSpringPreview> createState() =>
      _PressableSpringPreviewState();
}

class _PressableSpringPreviewState extends State<_PressableSpringPreview> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return _PreviewCanvas(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.md,
          children: [
            CoursePressable(
              onPressed: () => setState(() => _count++),
              child: QuietCard(
                insideMargin: const EdgeInsets.all(AppSpace.lg),
                child: Row(
                  children: [
                    const AppIcon(AppIcons.book, size: 22),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '中医基础理论（示例卡片）',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            '按下微缩并经 snappySpring 回弹 · 已点击 $_count 次',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  label: '主操作',
                  icon: AppIcons.search,
                  prominent: true,
                  onPressed: () => setState(() => _count++),
                ),
                AppActionButton(
                  label: '常规',
                  icon: AppIcons.refresh,
                  onPressed: () => setState(() => _count++),
                ),
                AppActionButton(
                  label: '次操作',
                  icon: AppIcons.globe,
                  outlined: true,
                  onPressed: () => setState(() => _count++),
                ),
                AppActionButton(
                  label: '清除',
                  icon: AppIcons.logOut,
                  destructive: true,
                  onPressed: () => setState(() => _count = 0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stage2ScheduleMotionPreview extends ConsumerStatefulWidget {
  const _Stage2ScheduleMotionPreview();

  @override
  ConsumerState<_Stage2ScheduleMotionPreview> createState() =>
      _Stage2ScheduleMotionPreviewState();
}

class _Stage2ScheduleMotionPreviewState
    extends ConsumerState<_Stage2ScheduleMotionPreview> {
  static const int _currentWeek = 10;
  static const int _maximumWeek = 30;
  static const Set<int> _courseDays = {1, 2, 4, 5};
  static final DateTime _termStart = DateTime(2026, 9, 7);

  int _week = _currentWeek;
  int _day = 1;
  bool _daily = false;

  DateTime get _monday => calendarAdd(_termStart, (_week - 1) * 7);

  String get _range {
    final monday = _monday;
    final sunday = calendarAdd(monday, 6);
    return '${monday.month}/${monday.day}–${sunday.month}/${sunday.day}';
  }

  String get _weekHint => _week == _currentWeek
      ? '当前为本周（第 $_currentWeek 周），「本周」按钮已收起'
      : '第 $_week 周 · 点「本周」经 FluidSpringValue 展开并回归';

  Widget _pinRow(BuildContext context, bool pinned) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        const DockPinButton(PinnedDockFeature.library),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                pinned ? '底栏已固定「图书馆」' : '固定「图书馆」到底栏',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '点击图钉：0.55↔0 rad 旋转 · 0.88→1.0 脉冲 · 底色与图标色渐变',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final settings = ref.watch(appearanceProvider).asData?.value;
    final pinned = settings?.pinnedDockFeature == PinnedDockFeature.library;
    final selectedDate = calendarAdd(_monday, _day - 1);
    final hasCourse = _courseDays.contains(_day);
    return _PreviewCanvas(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _pinRow(context, pinned),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WeekNavigation(
                  week: _week,
                  range: _range,
                  isCurrent: _week == _currentWeek,
                  onPrevious: _week > 1
                      ? () => setState(() => _week--)
                      : null,
                  onNext: _week < _maximumWeek
                      ? () => setState(() => _week++)
                      : null,
                  onCurrent: () => setState(() => _week = _currentWeek),
                  modeSwitch: ScheduleModeSwitch(
                    daily: _daily,
                    onChanged: (value) => setState(() => _daily = value),
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  _weekHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '已选 周${weekdays[_day - 1]} · ${selectedDate.month}/${selectedDate.day} · ${hasCourse ? '有课' : '无课'}（圆点标记有课日）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                WeekdayTabs(
                  day: _day,
                  onSelected: (day) => setState(() => _day = day),
                  monday: _monday,
                  courseDays: _courseDays,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stage2SmallWindowPreview extends StatefulWidget {
  const _Stage2SmallWindowPreview();

  @override
  State<_Stage2SmallWindowPreview> createState() =>
      _Stage2SmallWindowPreviewState();
}

class _Stage2SmallWindowPreviewState
    extends State<_Stage2SmallWindowPreview> {
  static const double _initialWidthFraction = .42;

  late final ClassroomSmallWindowPlacement _placement;
  bool _smallOpen = true;
  bool _swapped = false;
  int _windowGeneration = 0;

  @override
  void initState() {
    super.initState();
    _placement = ClassroomSmallWindowPlacement()
      ..widthFraction = _initialWidthFraction;
  }

  String get _mainLabel => _swapped ? '教师画面' : '课件画面';

  String get _smallLabel => _swapped ? '课件画面' : '教师画面';

  void _swap() {
    AppHaptics.selection();
    setState(() => _swapped = !_swapped);
  }

  void _close() {
    setState(() => _smallOpen = false);
  }

  void _restore() {
    setState(() {
      _smallOpen = true;
      _windowGeneration++;
    });
  }

  void _resetPlacement() {
    setState(() {
      _placement
        ..alignment = const Offset(1, 1)
        ..widthFraction = _initialWidthFraction;
      _windowGeneration++;
    });
  }

  void _onInteraction() {
    AppHaptics.selection();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _PreviewCanvas(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '16:9 深色课堂画布 · 点小窗交换主/小画面 · 双指缩放 · 右上角关闭',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final viewport = Size(
                  constraints.maxWidth,
                  constraints.maxWidth * 9 / 16,
                );
                return ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: SizedBox(
                    width: viewport.width,
                    height: viewport.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _ClassroomCanvasPlaceholder(
                          label: '主画面 · $_mainLabel',
                          swapped: _swapped,
                        ),
                        if (_smallOpen)
                          ClassroomSmallWindow(
                            key: ValueKey(
                              'stage2-small-window-$_windowGeneration',
                            ),
                            placement: _placement,
                            viewport: viewport,
                            reservedTop: 12,
                            label: _smallLabel,
                            picture: _SmallWindowPlaceholder(
                              label: _smallLabel,
                              swapped: _swapped,
                            ),
                            onSwap: _swap,
                            onClose: _close,
                            onInteraction: _onInteraction,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _smallOpen
                        ? '单指拖动松手经 120ms 速度投射吸附安全边角 · 可随时打断'
                        : '小窗已关闭',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _smallOpen
                          ? colors.onSurfaceVariant
                          : colors.primary,
                      fontWeight: _smallOpen ? null : FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                if (_smallOpen)
                  TextButton.icon(
                    onPressed: _resetPlacement,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, AppLayout.minTap),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm,
                      ),
                    ),
                    icon: const AppIcon(AppIcons.refresh, size: 18),
                    label: const Text('重置位置'),
                  )
                else
                  AppActionButton(
                    label: '恢复小窗',
                    icon: AppIcons.pictureInPicture,
                    prominent: true,
                    onPressed: _restore,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassroomCanvasPlaceholder extends StatelessWidget {
  const _ClassroomCanvasPlaceholder({
    required this.label,
    required this.swapped,
  });

  final String label;
  final bool swapped;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: swapped
              ? const [
                  Color(0xFF0B1220),
                  Color(0xFF152238),
                  Color(0xFF223C4A),
                ]
              : const [
                  Color(0xFF0B1220),
                  Color(0xFF13263A),
                  Color(0xFF1B3D55),
                ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xD9FFFFFF),
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: .4,
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallWindowPlaceholder extends StatelessWidget {
  const _SmallWindowPlaceholder({
    required this.label,
    required this.swapped,
  });

  final String label;
  final bool swapped;

  @override
  Widget build(BuildContext context) {
    final colors = swapped
        ? const [Color(0xFF4A3A78), Color(0xFF8E72C7), Color(0xFFE3B4D6)]
        : const [Color(0xFF1F5F74), Color(0xFF3D8FA3), Color(0xFF9AD9E0)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Colors.black45, blurRadius: 4)],
            ),
          ),
        ),
      ),
    );
  }
}

// The production focus and seat libraries also import device storage and
// WebView services. Keep these samples on the Web-safe UI side of that boundary.
class _FocusMotionPreview extends ConsumerStatefulWidget {
  const _FocusMotionPreview();

  @override
  ConsumerState<_FocusMotionPreview> createState() =>
      _FocusMotionPreviewState();
}

class _FocusMotionPreviewState extends ConsumerState<_FocusMotionPreview>
    with WidgetsBindingObserver {
  static const _steps = [18, 64, 92, 36];
  static const _lesson = TeachingSegment('08:00', '09:30');
  final _clock = SteadyRepaintClock();
  final _tick = ValueNotifier<int>(0);
  bool _live = true;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _clock.stop();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final moving =
        _live &&
        !policy.reducedMotion &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        TickerMode.valuesOf(context).enabled &&
        ref.watch(ambientMotionEnabledProvider);
    if (moving) {
      _clock.start(onTick: () => _tick.value++);
    } else {
      _clock.stop();
    }
    final dot = _live
        ? appToneOf(context, AppTone.success, policy).accent
        : colors.primary;
    final accent = policy.highContrast
        ? colors.onSurface
        : AppSurface.focusAccent(colors);
    final track = policy.highContrast
        ? colors.outline
        : accent.withValues(
            alpha: theme.brightness == Brightness.dark ? .20 : .13,
          );
    final percent = _steps[_step];
    return _PreviewCanvas(
      child: SizedBox.expand(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AcrylicSurface(
                liquidGlass: true,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.sm,
                    children: [
                      Row(
                        children: [
                          _statusDot(dot, moving && !policy.highContrast),
                          const SizedBox(width: AppSpace.sm),
                          Text(
                            _live ? '正在上课' : '下一节课',
                            style: theme.textTheme.labelLarge,
                          ),
                          const Spacer(),
                          Text(_live ? '剩 36 分钟' : '15 分钟后开始'),
                        ],
                      ),
                      Text(
                        _lesson.start,
                        style: TextStyle(
                          color: accent,
                          fontSize: AppType.focusTime,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabularTime,
                        ),
                      ),
                      Text('中医基础理论', style: theme.textTheme.titleMedium),
                      Row(
                        children: [
                          const AppIcon(AppIcons.map, size: AppType.control),
                          const SizedBox(width: AppSpace.xs),
                          const Expanded(child: Text('教学楼 203')),
                          Text('${_lesson.end} ${_live ? '下课' : '结束'}'),
                        ],
                      ),
                      SizedBox(
                        height: AppSpace.md,
                        width: double.infinity,
                        child: !_live
                            ? null
                            : RepaintBoundary(
                                child: CustomPaint(
                                  painter: _PreviewLessonWave(
                                    _clock,
                                    _tick,
                                    accent,
                                    track,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => setState(() => _live = !_live),
                    child: Text(_live ? '切换到下一节' : '切换到上课中'),
                  ),
                  TextButton(
                    onPressed: () =>
                        setState(() => _step = (_step + 1) % _steps.length),
                    child: const Text('模拟进度跳变'),
                  ),
                ],
              ),
              Row(
                children: [
                  Text('下载进度', style: theme.textTheme.labelLarge),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: ExcludeSemantics(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: percent / 100),
                        duration: policy.reducedMotion
                            ? Duration.zero
                            : AppMotion.contentEnter,
                        curve: AppMotion.fluidCurve,
                        builder: (_, value, _) => LinearProgressIndicator(
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(AppSpace.xs),
                          value: value,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Text(
                    '$percent%',
                    style: const TextStyle(fontFeatures: tabularTime),
                  ),
                ],
              ),
              const AppExpansionTile(
                title: Text('课程安排'),
                tilePadding: EdgeInsets.zero,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('周一 · 第 1–2 节 · 阴阳学说'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusDot(Color color, bool breathing) {
    final dot = DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return SizedBox.square(
      dimension: AppSpace.sm,
      child: !breathing
          ? dot
          : RepaintBoundary(
              child: ListenableBuilder(
                listenable: _tick,
                child: dot,
                builder: (_, child) {
                  const period = Duration(milliseconds: 2200);
                  final phase =
                      (_clock.elapsedMicros % period.inMicroseconds) /
                      period.inMicroseconds;
                  final breath = (1 - math.cos(2 * math.pi * phase)) / 2;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .07 + .10 * breath),
                          spreadRadius: AppSpace.sm * (.14 + .36 * breath),
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
              ),
            ),
    );
  }
}

class _PreviewLessonWave extends CustomPainter {
  _PreviewLessonWave(this.clock, Listenable tick, this.accent, this.track)
    : super(repaint: tick);
  final SteadyRepaintClock clock;
  final Color accent, track;
  final _wave = Path();
  final _paint = Paint()
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final period = AppMotion.wave.inMicroseconds;
    final phase = (clock.elapsedMicros % period) / period;
    final y = size.height / 2;
    final end = size.width * .6;
    double wave(double x) => y - 2.6 * math.sin(2 * math.pi * (x / 26 - phase));
    _wave
      ..reset()
      ..moveTo(1.4, wave(1.4));
    for (var x = 2.9; x < end; x += 1.5) {
      _wave.lineTo(x, wave(x));
    }
    canvas.drawPath(
      _wave,
      _paint
        ..color = accent
        ..strokeWidth = 2.8,
    );
    canvas.drawLine(
      Offset(end + 6, y),
      Offset(size.width - 2, y),
      _paint
        ..color = track
        ..strokeWidth = 3.5,
    );
  }

  @override
  bool shouldRepaint(_PreviewLessonWave old) =>
      clock != old.clock || accent != old.accent || track != old.track;
}

class _SeatMotionPreview extends StatefulWidget {
  const _SeatMotionPreview();

  @override
  State<_SeatMotionPreview> createState() => _SeatMotionPreviewState();
}

class _SeatMotionPreviewState extends State<_SeatMotionPreview> {
  static const _days = ['今天', '明天'];
  static const _seats = [
    ('A01', '08:30–10:30'),
    ('B12', '13:00–15:00'),
    ('C08', '16:30–18:30'),
  ];
  int _day = 0;
  int _seat = 0;
  bool _visible = true;

  void _toggle() => setState(() => _visible = !_visible);

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final (seat, time) = _seats[_seat];
    final theme = Theme.of(context);
    final summary = Column(
      key: ValueKey((_day, seat)),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('二层北区 · $seat', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpace.xs),
        Text(
          '${_days[_day]} · $time · 2小时',
          style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabularTime),
        ),
      ],
    );
    final capsule = AcrylicSurface(
      key: const ValueKey('preview-seat-capsule'),
      liquidGlass: true,
      radius: AppRadius.card,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Expanded(
              child: reduced
                  ? summary
                  : AnimatedSwitcher(
                      duration: AppMotion.popoverExit,
                      switchInCurve: AppMotion.fluidCurve,
                      switchOutCurve: AppMotion.fluidCurve,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          for (final old in previous)
                            ExcludeSemantics(child: old),
                          ?current,
                        ],
                      ),
                      child: summary,
                    ),
            ),
            IconButton(
              tooltip: '清除选择',
              onPressed: _toggle,
              icon: const AppIcon(AppIcons.close, size: AppControl.icon),
            ),
          ],
        ),
      ),
    );
    return _PreviewCanvas(
      child: SizedBox.expand(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.lg,
            children: [
              _daySwitch(context, reduced),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () {
                      AppHaptics.selection();
                      setState(() {
                        _seat = (_seat + 1) % _seats.length;
                        _visible = true;
                      });
                    },
                    child: const Text('切换座位 A01 / B12 / C08'),
                  ),
                  TextButton(
                    onPressed: _toggle,
                    child: Text(_visible ? '隐藏胶囊' : '显示胶囊'),
                  ),
                ],
              ),
              if (reduced)
                _visible ? capsule : const SizedBox.shrink()
              else
                AnimatedSwitcher(
                  duration: AppMotion.contentEnter,
                  reverseDuration: AppMotion.contentExit,
                  switchInCurve: AppMotion.fluidCurve,
                  switchOutCurve: AppMotion.fluidCurve,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      for (final old in previous)
                        ExcludeSemantics(
                          child: ExcludeFocus(child: IgnorePointer(child: old)),
                        ),
                      ?current,
                    ],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: BackdropSuspensionAnimation(
                      animation: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, .14),
                          end: Offset.zero,
                        ).animate(animation),
                        child: ScaleTransition(
                          scale: Tween(begin: .95, end: 1.0).animate(animation),
                          alignment: Alignment.bottomCenter,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                  child: _visible ? capsule : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _daySwitch(BuildContext context, bool reduced) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(AppRadius.small - 2);
    Widget day(int index) {
      final selected = _day == index;
      final style = theme.textTheme.bodyMedium!.copyWith(
        color: selected
            ? (contrast ? colors.onPrimary : colors.primary)
            : colors.onSurfaceVariant,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      );
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              if (selected) return;
              AppHaptics.selection();
              setState(() => _day = index);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppLayout.minTap),
              child: Center(
                child: reduced
                    ? Text(_days[index], style: style)
                    : AnimatedDefaultTextStyle(
                        style: style,
                        duration: AppMotion.segment,
                        curve: AppMotion.fluidCurve,
                        child: Text(_days[index]),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
        side: BorderSide(
          color: contrast ? colors.outline : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Stack(
          children: [
            Positioned.fill(
              child: AppSegmentIndicator(
                selected: Directionality.of(context) == TextDirection.rtl
                    ? 1 - _day
                    : _day,
                count: 2,
                liquidGlass: false,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: contrast
                      ? colors.primary
                      : colors.primaryContainer.withValues(alpha: .92),
                ),
              ),
            ),
            Row(children: [day(0), day(1)]),
          ],
        ),
      ),
    );
  }
}
