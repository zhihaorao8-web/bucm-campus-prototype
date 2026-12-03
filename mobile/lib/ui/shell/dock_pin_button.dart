import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';

class DockPinButton extends ConsumerStatefulWidget {
  const DockPinButton(this.feature, {super.key})
    : assert(feature != PinnedDockFeature.none);

  final PinnedDockFeature feature;

  @override
  ConsumerState<DockPinButton> createState() => _DockPinButtonState();
}

class _DockPinButtonState extends ConsumerState<DockPinButton> {
  bool _saving = false;

  Future<void> _toggle(bool pinned) async {
    if (_saving) return;
    final feature = widget.feature;
    setState(() => _saving = true);
    try {
      await ref.read(appearanceProvider.notifier).change((settings) {
        if (pinned && settings.pinnedDockFeature != feature) return settings;
        return settings.copyWith(
          pinnedDockFeature: pinned ? PinnedDockFeature.none : feature,
        );
      });
    } catch (_) {
      if (mounted) showAppNotice(context, '未能保存固定项，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appearanceProvider).asData?.value;
    final pinned = settings?.pinnedDockFeature == widget.feature;
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      key: ValueKey('dock-pin-${widget.feature.name}'),
      tooltip: pinned ? '从底栏移除' : '固定到底栏',
      isSelected: pinned,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppLayout.minTap),
        tapTargetSize: MaterialTapTargetSize.padded,
        backgroundColor: pinned ? colors.primaryContainer : null,
        foregroundColor: pinned ? colors.onPrimaryContainer : null,
      ),
      onPressed: _saving || settings == null ? null : () => _toggle(pinned),
      icon: Transform.rotate(angle: 0.55, child: const AppIcon(AppIcons.pin)),
      selectedIcon: const AppIcon(AppIcons.pin),
    );
  }
}
