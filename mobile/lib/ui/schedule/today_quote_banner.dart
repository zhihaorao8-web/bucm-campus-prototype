import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../application/quote_service.dart';
import '../../design/app_palette.dart';
import '../../design/app_shape.dart';
import '../../design/app_tokens.dart';
import '../common/app_icons.dart';
import '../common/app_motion_primitives.dart';
import '../common/visual_policy.dart';

/// Inline quotation for the Today page.
class TodayQuoteBanner extends ConsumerStatefulWidget {
  const TodayQuoteBanner({super.key});

  @override
  ConsumerState<TodayQuoteBanner> createState() => _TodayQuoteBannerState();
}

class _TodayQuoteBannerState extends ConsumerState<TodayQuoteBanner> {
  // Reused for every switcher transition instead of allocating a new tween.
  static final _quoteSlide = Tween<Offset>(
    begin: const Offset(0, .08),
    end: Offset.zero,
  );

  late DailyQuote quote;
  bool loading = false;
  int requestTicket = 0;

  @override
  void initState() {
    super.initState();
    final service = ref.read(quoteServiceProvider);
    quote = service.pickLocal();
    final allowOnline = ref.read(currentAppearanceProvider).onlineQuotes;
    if (allowOnline) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh(allowOnline: true);
      });
    }
  }

  Future<void> _refresh({
    required bool allowOnline,
    bool userTriggered = false,
  }) async {
    final ticket = ++requestTicket;
    final service = ref.read(quoteServiceProvider);
    if (!allowOnline) {
      setState(() {
        loading = false;
        quote = service.pickLocal(excludeText: quote.text);
      });
      return;
    }
    if (userTriggered) {
      setState(() => loading = true);
    }
    final next = await service.nextQuote(
      allowOnline: true,
      excludeText: quote.text,
    );
    if (!mounted || ticket != requestTicket) return;
    final stillEnabled = ref.read(currentAppearanceProvider).onlineQuotes;
    if (!stillEnabled && next.isOnline) {
      setState(() => loading = false);
      return;
    }
    setState(() {
      loading = false;
      quote = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(currentAppearanceProvider);
    ref.listen<bool>(currentAppearanceProvider.select((s) => s.onlineQuotes), (
      previous,
      next,
    ) {
      if (previous != next) {
        _refresh(allowOnline: next);
      }
    });
    final colors = Theme.of(context).colorScheme;
    final policy = AppVisualPolicy.of(context, appearance);
    final highContrast = policy.highContrast;
    final shape = AppShape.rounded(
      AppRadius.inset,
      side: highContrast
          ? BorderSide(color: colors.onSurface)
          : BorderSide.none,
    );
    void refresh() {
      AppHaptics.selection();
      _refresh(allowOnline: appearance.onlineQuotes, userTriggered: true);
    }

    return Semantics(
      container: true,
      label: '今日语录：${quote.text}，${quote.attribution}',
      child: Material(
        key: const ValueKey('today-quote-strip'),
        color: highContrast
            ? (colors.brightness == Brightness.dark
                  ? AppPalette.night
                  : AppPalette.paper)
            : Colors.transparent,
        shape: shape,
        clipBehavior: highContrast ? Clip.antiAlias : Clip.none,
        child: InkWell(
          onTap: refresh,
          customBorder: shape,
          child: Padding(
            padding: highContrast
                ? const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  )
                : const EdgeInsetsDirectional.only(start: 2, top: 2, bottom: 2),
            child: Row(
              children: [
                Expanded(
                  // Isolate quote crossfades and height changes from the Today
                  // list so sibling course cards are not repainted.
                  child: RepaintBoundary(
                    child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsetsDirectional.only(start: 14),
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(
                          width: 2,
                          color: highContrast
                              ? colors.onSurface
                              : colors.primary.withValues(alpha: .5),
                        ),
                      ),
                    ),
                    child: _quoteTransition(
                      reduced: policy.reducedMotion,
                      child: Column(
                        key: ValueKey('${quote.text}|${quote.source}'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            quote.text,
                            style: TextStyle(
                              fontSize: AppType.label,
                              height: 1.48,
                              fontWeight: FontWeight.w500,
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  quote.attribution,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppType.smallLabel,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                              if (quote.isOnline) ...[
                                const SizedBox(width: AppSpace.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpace.sm,
                                    vertical: AppSpace.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.xs,
                                    ),
                                  ),
                                  child: Text(
                                    '一言',
                                    style: TextStyle(
                                      fontSize: AppType.micro,
                                      fontWeight: FontWeight.w600,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Tooltip(
                  message: '换一句语录',
                  child: MiuixIconButton(
                    key: const ValueKey('today-quote-refresh'),
                    minWidth: AppLayout.minTap,
                    minHeight: AppLayout.minTap,
                    onPressed: refresh,
                    child: AppIcon(
                      AppIcons.refresh,
                      size: 17,
                      color: highContrast
                          ? colors.onSurface
                          : loading
                          ? colors.onSurfaceVariant.withValues(alpha: .55)
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quoteTransition({required bool reduced, required Widget child}) {
    final switcher = AnimatedSwitcher(
      duration: reduced ? Duration.zero : AppMotion.segment,
      switchInCurve: AppMotion.fluidCurve,
      switchOutCurve: AppMotion.fluidCurve,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: _quoteSlide.animate(animation),
          child: child,
        ),
      ),
      // Size to the incoming quote immediately, even when the old one was taller.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        clipBehavior: Clip.none,
        children: [
          for (final old in previous)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ExcludeSemantics(child: old),
            ),
          ?current,
        ],
      ),
      child: child,
    );
    if (reduced) return switcher;
    // Clip outgoing text to the animated bounds while the banner shrinks.
    return ClipRect(
      child: AnimatedSize(
        duration: AppMotion.segment,
        curve: AppMotion.fluidCurve,
        alignment: Alignment.topLeft,
        clipBehavior: Clip.none,
        child: switcher,
      ),
    );
  }
}
