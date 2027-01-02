import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_route_selector.dart';
import '../common/app_section_switch.dart';
import '../common/app_sheet_header.dart';
import '../common/app_theme.dart';
import '../common/course_interaction.dart';
import '../common/course_surface.dart';
import '../schedule/week_navigation.dart';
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
