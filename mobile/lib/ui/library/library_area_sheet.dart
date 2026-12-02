import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';

Future<LibraryArea?> showLibraryAreaSheet(
  BuildContext context, {
  required List<LibraryArea> areas,
  required LibraryArea? selected,
}) {
  return showQuietSheet<LibraryArea>(
    context,
    builder: (_) => _LibraryAreaSheet(areas: areas, selected: selected),
  );
}

class _LibraryAreaSheet extends StatefulWidget {
  const _LibraryAreaSheet({required this.areas, required this.selected});
  final List<LibraryArea> areas;
  final LibraryArea? selected;
  @override
  State<_LibraryAreaSheet> createState() => _LibraryAreaSheetState();
}

class _LibraryAreaSheetState extends State<_LibraryAreaSheet> {
  String? selectedFloor;
  late final floors = <String>[
    ...{
      for (final area in widget.areas)
        if (area.floor.isNotEmpty) area.floor,
    },
  ];
  @override
  Widget build(BuildContext context) {
    final areas = widget.areas;
    final selected = widget.selected;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final visibleAreas = selectedFloor == null
        ? areas
        : areas.where((area) => area.floor == selectedFloor).toList();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: Text('选择座位区域', style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: '关闭区域选择',
                    icon: const AppIcon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (floors.length > 1) ...[
                const SizedBox(height: AppSpace.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.xs),
                        child: ChoiceChip(
                          label: const Text('全部楼层'),
                          selected: selectedFloor == null,
                          onSelected: (_) =>
                              setState(() => selectedFloor = null),
                        ),
                      ),
                      for (final floor in floors)
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpace.xs),
                          child: ChoiceChip(
                            label: Text(floor),
                            selected: selectedFloor == floor,
                            onSelected: (_) =>
                                setState(() => selectedFloor = floor),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: visibleAreas.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.sm),
                  itemBuilder: (_, index) {
                    final area = visibleAreas[index];
                    final isSelected = selected?.id == area.id;
                    return Semantics(
                      button: true,
                      selected: isSelected,
                      child: Material(
                        color: isSelected
                            ? colors.primaryContainer.withValues(alpha: .72)
                            : colors.surfaceContainerLow.withValues(
                                alpha: highContrast ? 1.0 : .75,
                              ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          side: BorderSide(
                            width: isSelected || highContrast ? 1.2 : 0.7,
                            color: isSelected
                                ? colors.primary
                                : (highContrast
                                      ? colors.outline
                                      : colors.outlineVariant),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(area),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: AppLayout.minTap,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.lg,
                                vertical: AppSpace.md,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          area.name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                color: isSelected
                                                    ? colors.primary
                                                    : colors.onSurface,
                                              ),
                                        ),
                                        if (area.floor.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            area.floor,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    AppIcon(
                                      AppIcons.check,
                                      size: AppControl.icon,
                                      color: colors.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
