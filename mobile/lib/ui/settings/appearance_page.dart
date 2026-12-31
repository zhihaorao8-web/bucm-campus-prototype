import '../../config/runtime_config.dart';
import '../../design/app_palette.dart';
import '../../design/app_tokens.dart';
import '../common/app_icon_controls.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../platform/app_platform.dart';
import '../shell/glass_navigation.dart';
import '../common/quiet_backdrop.dart';
import 'settings_scaffold.dart';
import '../common/visual_policy.dart';

const accentChoices = <int, String>{
  AppPalette.accentValue: 'MIUIX 蓝',
  AppPalette.indigoValue: '靛青',
  AppPalette.violetValue: '紫罗兰',
  AppPalette.tealValue: '青绿',
  AppPalette.roseValue: '玫瑰',
  AppPalette.amberValue: '琥珀',
};
const variantChoices = <DynamicSchemeVariant, String>{
  DynamicSchemeVariant.tonalSpot: '柔和色调',
  DynamicSchemeVariant.fidelity: '忠实原色',
  DynamicSchemeVariant.vibrant: '鲜明',
  DynamicSchemeVariant.expressive: '活力',
  DynamicSchemeVariant.neutral: '低饱和',
  DynamicSchemeVariant.monochrome: '单色',
};

class AppearancePage extends ConsumerStatefulWidget {
  const AppearancePage({super.key});
  @override
  ConsumerState<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends ConsumerState<AppearancePage> {
  final _sections = {
    for (final title in ['课表显示', '主题与背景', '底栏与手势']) title: GlobalKey(),
  };

  Future<void> _jump(BuildContext anchor) async {
    final selected = await showAppAnchoredMenu<String>(
      context: context,
      anchorContext: anchor,
      options: [
        for (final title in _sections.keys)
          AppMenuOption(
            value: title,
            label: title,
            itemKey: ValueKey('jump-$title'),
          ),
      ],
      selected: null,
      barrierLabel: '关闭分组菜单',
      alignEnd: true,
      matchAnchorWidth: false,
    );
    if (!mounted || selected == null) return;
    final target = _sections[selected]?.currentContext;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.navigation,
      curve: Curves.easeOut,
    );
  }

  Widget _heading(String title, {Widget? action}) => Semantics(
    header: true,
    key: _sections[title],
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?action,
        ],
      ),
    ),
  );

  static Future<void> save(
    BuildContext context,
    WidgetRef ref,
    AppearanceSettings Function(AppearanceSettings) change,
  ) async {
    try {
      await ref.read(appearanceProvider.notifier).change(change);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('设置未能保存，请重试')));
      }
    }
  }

  Future<T?> choose<T>(
    BuildContext context,
    String title,
    Map<T, String> choices,
    T current,
  ) => showDialog<T>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        for (final entry in choices.entries)
          ListTile(
            title: Text(entry.value),
            subtitle: switch (entry.key) {
              DynamicSchemeVariant.tonalSpot => const Text('Tonal Spot'),
              DynamicSchemeVariant variant => Text(variant.name),
              _ => null,
            },
            selected: entry.key == current,
            trailing: entry.key == current
                ? const AppIcon(AppIcons.check)
                : null,
            leading: entry.key is int
                ? CircleAvatar(
                    radius: 12,
                    backgroundColor: Color(entry.key as int),
                  )
                : null,
            onTap: () => Navigator.pop(context, entry.key),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appearanceProvider);
    final p = ref.watch(currentAppearanceProvider);
    final info = ref.watch(appInfoProvider).asData?.value;
    final ready = state.hasValue;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeBackdrop = p.backdropForBrightness(dark);
    Widget toggle(
      String title,
      String? summary,
      AppIconData icon,
      bool value,
      AppearanceSettings Function(AppearanceSettings, bool) change, {
      bool enabled = true,
    }) => Semantics(
      container: true,
      excludeSemantics: true,
      label: summary == null ? title : '$title\n$summary',
      toggled: value,
      enabled: ready && enabled,
      onTap: ready && enabled
          ? () => save(context, ref, (previous) => change(previous, !value))
          : null,
      child: MiuixSwitchPreference(
        key: ValueKey('appearance-$title'),
        title: title,
        summary: summary,
        startAction: AppIcon(icon),
        value: value,
        enabled: ready && enabled,
        onChanged: (value) =>
            save(context, ref, (previous) => change(previous, value)),
      ),
    );
    Widget choice(
      String title,
      String summary,
      AppIconData icon,
      VoidCallback onTap, {
      Key? key,
      bool enabled = true,
    }) => AppArrowPreference(
      key: key,
      title: title,
      summary: summary,
      startAction: AppIcon(icon),
      enabled: ready && enabled,
      onClick: onTap,
    );
    return SettingsScaffold(
      title: '外观设置',
      actions: [
        Builder(
          builder: (anchor) => IconButton(
            tooltip: '定位设置分组',
            icon: const AppIcon(AppIcons.grid),
            onPressed: () => _jump(anchor),
          ),
        ),
      ],
      // Keep all three anchors mounted even when far outside the viewport.
      fillChild: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: ThemePhonePreview()),
          const SizedBox(height: AppSpace.sm),
          Center(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (mode, label) in [
                  (ThemeMode.system, '跟随系统'),
                  (ThemeMode.light, '浅色'),
                  (ThemeMode.dark, '深色'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: p.mode == mode,
                    onSelected: ready
                        ? (_) =>
                              save(context, ref, (v) => v.copyWith(mode: mode))
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (state.hasError) ...[
            const Text('外观设置暂时无法读取，原文件已保留。'),
            TextButton(
              onPressed: () => ref.invalidate(appearanceProvider),
              child: const Text('重新读取'),
            ),
          ],
          _heading('课表显示'),
          settingsGroup([
            choice(
              '课程卡片着色',
              p.softCards ? '柔和全底' : '极简色条',
              AppIcons.palette,
              () async {
                final value = await choose(context, '课程卡片着色', {
                  false: '极简色条',
                  true: '柔和全底',
                }, p.softCards);
                if (value != null && context.mounted) {
                  await save(context, ref, (v) => v.copyWith(softCards: value));
                }
              },
            ),
            toggle(
              '显示周末列',
              '仅影响周视图',
              AppIcons.calendarWeek,
              p.showWeekend,
              (v, value) => v.copyWith(showWeekend: value),
            ),
            toggle(
              '在线一言',
              '需联网 · 离线用本地语录',
              AppIcons.refresh,
              p.onlineQuotes,
              (v, value) => v.copyWith(onlineQuotes: value),
            ),
          ]),
          _heading(
            '主题与背景',
            action: const AppInfoDisclosure(
              label: '主题配色说明',
              content: '配色使用 Material 3。系统支持动态取色时，开启后将跟随壁纸提取强调色（Monet）。',
            ),
          ),
          settingsGroup([
            toggle(
              '壁纸取色',
              info?.systemAccent != null ? '跟随系统壁纸' : '设备不支持 · 手动选色',
              AppIcons.wallpaper,
              p.monet,
              (v, value) => v.copyWith(monet: value),
              enabled: info?.systemAccent != null,
            ),
            choice(
              '强调色',
              p.monet && info?.systemAccent != null
                  ? '跟随系统壁纸'
                  : accentChoices[p.accent] ?? '自定义',
              AppIcons.pipette,
              () async {
                final color = await choose(
                  context,
                  '强调色',
                  accentChoices,
                  p.accent,
                );
                if (color != null && context.mounted) {
                  await save(context, ref, (v) => v.copyWith(accent: color));
                }
              },
              enabled: !p.monet || info?.systemAccent == null,
            ),
            choice(
              '色彩风格',
              variantChoices[p.variant] ?? p.variant.name,
              AppIcons.palette,
              () async {
                final variant = await choose(
                  context,
                  '色彩风格',
                  variantChoices,
                  p.variant,
                );
                if (variant != null && context.mounted) {
                  await save(context, ref, (v) => v.copyWith(variant: variant));
                }
              },
            ),
            choice(
              '色彩对比度',
              p.contrast == 0
                  ? '标准'
                  : p.contrast == .5
                  ? '中对比度'
                  : '高对比度',
              AppIcons.contrast,
              () async {
                final value = await choose(context, '色彩对比度', {
                  0.0: '标准',
                  .5: '中对比度',
                  1.0: '高对比度',
                }, p.contrast);
                if (value != null && context.mounted) {
                  await save(context, ref, (v) => v.copyWith(contrast: value));
                }
              },
            ),
          ]),
          settingsGroup([
            toggle(
              '左上角极光',
              '高对比度时关闭',
              AppIcons.sun,
              p.aurora,
              (v, value) => v.copyWith(aurora: value),
            ),
            choice(
              '背景主题',
              p.aurora ? activeBackdrop.label : '关闭柔光背景时停用',
              AppIcons.palette,
              () async {
                final selected = await showDialog<BackdropTheme>(
                  context: context,
                  builder: (context) => SimpleDialog(
                    title: const Text('背景主题'),
                    children: [
                      for (final theme in BackdropTheme.values.where(
                        (theme) => theme.supportsBrightness(dark),
                      ))
                        ListTile(
                          leading: _BackdropThemeSwatch(
                            theme: theme,
                            dark: dark,
                          ),
                          title: Text(theme.label),
                          subtitle: Text(theme.description),
                          selected: theme == activeBackdrop,
                          trailing: theme == activeBackdrop
                              ? const AppIcon(AppIcons.check)
                              : null,
                          onTap: () => Navigator.pop(context, theme),
                        ),
                    ],
                  ),
                );
                if (selected != null && context.mounted) {
                  await save(
                    context,
                    ref,
                    (v) => dark
                        ? v.copyWith(darkBackdropTheme: selected)
                        : v.copyWith(lightBackdropTheme: selected),
                  );
                }
              },
              key: const ValueKey('appearance-backdrop-theme'),
              enabled: p.aurora,
            ),
            const _ScaleSetting(),
            toggle(
              '宣纸微纹理',
              null,
              AppIcons.wallpaper,
              p.paperTexture,
              (v, value) => v.copyWith(paperTexture: value),
            ),
          ]),
          _heading('底栏与手势'),
          settingsGroup([
            toggle(
              '模糊',
              '顶栏与底栏',
              AppIcons.blur,
              p.blur,
              (v, value) => v.copyWith(blur: value),
            ),
            toggle(
              '悬浮底栏',
              null,
              AppIcons.dock,
              p.floating,
              (v, value) => v.copyWith(floating: value),
            ),
            toggle(
              '液态玻璃',
              '需要开启模糊与悬浮底栏',
              AppIcons.droplet,
              p.glass,
              (v, value) => v.copyWith(glass: value),
              enabled: p.floating && p.blur,
            ),
          ]),
          settingsGroup([
            toggle(
              '预测性返回动画',
              'Android 14 及以上',
              AppIcons.swipe,
              p.predictiveBack,
              (v, value) => v.copyWith(predictiveBack: value),
              enabled: (info?.sdk ?? 0) >= 34,
            ),
            toggle(
              '横移返回手势',
              '从子页面左边缘右滑',
              AppIcons.swipe,
              p.swipeBack,
              (v, value) => v.copyWith(swipeBack: value),
            ),
            toggle(
              '页面切换手势',
              '横滑切换底栏页面',
              AppIcons.swapHorizontal,
              p.swipePages,
              (v, value) => v.copyWith(swipePages: value),
            ),
          ]),
        ],
      ),
    );
  }
}

class _ScaleSetting extends ConsumerStatefulWidget {
  const _ScaleSetting();
  @override
  ConsumerState<_ScaleSetting> createState() => _ScaleSettingState();
}

class _ScaleSettingState extends ConsumerState<_ScaleSetting> {
  double? draft;
  @override
  Widget build(BuildContext context) {
    final p = ref.watch(currentAppearanceProvider),
        value = draft ?? ref.watch(currentAppearanceProvider).scale;
    return Column(
      children: [
        ListTile(
          leading: const AppIcon(AppIcons.fontSize),
          title: const Text('界面缩放'),
          subtitle: const Text('保留系统字号设置'),
          trailing: Text('${(value * 100).round()}%'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
          child: Slider(
            key: const ValueKey('interface-scale-slider'),
            value: value,
            min: .8,
            max: 1.2,
            divisions: 4,
            semanticFormatterCallback: (v) => '${(v * 100).round()}%',
            onChanged: (v) => setState(() => draft = v),
            onChangeEnd: (v) async {
              await _AppearancePageState.save(
                context,
                ref,
                (previous) => previous.copyWith(scale: v),
              );
              if (mounted) setState(() => draft = null);
            },
          ),
        ),
        if (p.scale != 1)
          TextButton(
            onPressed: () => _AppearancePageState.save(
              context,
              ref,
              (v) => v.copyWith(scale: 1),
            ),
            child: const Text('恢复 100%'),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _BackdropThemeSwatch extends StatelessWidget {
  const _BackdropThemeSwatch({required this.theme, required this.dark});
  final BackdropTheme theme;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final spec = BackdropStyleSpec.forTab(theme, dark, 0);
    final colors = theme == BackdropTheme.diffusion
        ? spec.colors.take(3).toList()
        : spec.colors.length >= 4
        ? [spec.colors[0], spec.colors[2], spec.colors[3]]
        : spec.colors;
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
    );
  }
}

class ThemePhonePreview extends ConsumerWidget {
  const ThemePhonePreview({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final settings = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, settings);
    final dockItems = GlassNavigation.itemsFor(settings.pinnedDockFeature);
    return ExcludeSemantics(
      child: Container(
        width: 136,
        height: 246,
        margin: const EdgeInsets.symmetric(vertical: AppSpace.comfortable),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.outline, width: 1.2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card - 1),
          child: TickerMode(
            enabled: false,
            child: QuietBackdrop(
              tab: 0,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      AppIdentity.displayName,
                      style: TextStyle(
                        fontSize: AppType.micro,
                        color: c.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: c.primaryContainer.withValues(
                          alpha: policy.opaque ? 1 : .86,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHighest.withValues(
                            alpha: policy.opaque ? 1 : .78,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 24,
                      decoration: BoxDecoration(
                        color: c.surfaceContainer.withValues(
                          alpha: policy.opaque ? 1 : .84,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.section),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (var i = 0; i < dockItems.length; i++)
                            AppIcon(
                              dockItems[i].icon,
                              size: 12,
                              color: i == 0 ? c.primary : c.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
