import '../../design/app_tokens.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/classroom_stores.dart';
import '../../platform/classroom_player.dart';
import '../../data/classroom_playback_progress.dart';
import '../../application/classroom_playback_progress_session.dart';
import 'classroom_small_window.dart';
import 'classroom_seek_surface.dart';

typedef _ClassroomViews = ({
  String main,
  String? small,
  List<String> available,
});
typedef _ClassroomTexture = ({int id, double ratio});
typedef _ClassroomPlayerView = ({
  _ClassroomViews views,
  _ClassroomTexture? mainTexture,
  _ClassroomTexture? smallTexture,
  bool playing,
  bool wanted,
  bool buffering,
  bool live,
  bool ended,
  bool recovering,
  int duration,
  double speed,
  String watermark,
  String? error,
  String? failure,
});
typedef _ClassroomProgressView = ({
  bool blocked,
  bool invalidated,
  int? choicePosition,
  String? warning,
});

/// Original MIUIX-aligned controls. Interaction reference: fluttercommunity/chewie
/// (MIT), https://github.com/fluttercommunity/chewie. No upstream code copied.
class ClassroomPlayerPage extends StatefulWidget {
  const ClassroomPlayerPage({
    super.key,
    required this.title,
    required this.controller,
    this.identity,
    this.progressStore,
  });
  final String title;
  final ClassroomPlayerController controller;
  final ClassroomPlaybackIdentity? identity;
  final ClassroomPlaybackProgressStore? progressStore;
  @override
  State<ClassroomPlayerPage> createState() => _ClassroomPlayerPageState();
}

class _ClassroomPlayerPageState extends State<ClassroomPlayerPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool fullscreen = false;
  bool changingFullscreen = false;
  bool controlsVisible = true, menuOpen = false;
  bool foreground = true, accessibleNavigation = false;
  int pointersDown = 0;
  Timer? controlsTimer;
  static const _idleDelay = Duration(seconds: 3);
  static const _fadeOut = AppMotion.contentEnter;
  late final _controlOpacity = AnimationController(vsync: this, value: 1);
  bool _fadingOut = false;
  bool _reducedMotion = false;
  double? dragging;
  int? draggingDuration;
  String? lastSmall;
  final smallPlacement = ClassroomSmallWindowPlacement();
  ClassroomPlaybackProgressSession? progress;
  late _ClassroomPlayerView playerView;
  late final ValueNotifier<_ClassroomViews> drawerViews;
  late final ValueNotifier<_ClassroomProgressView> progressView;
  late final ValueNotifier<int> playbackPosition;
  late final ValueNotifier<int> elapsedSeconds;
  bool resumeDialogOpen = false;
  Animation<double>? entryAnimation;
  ClassroomPlayerController get player => widget.controller;
  bool get canScrub =>
      foreground &&
      !player.state.live &&
      player.state.duration > 0 &&
      player.state.error == null &&
      player.failure == null &&
      !(progress?.blocked ?? false);

  void invalidateSliderDrag() {
    if (!canScrub || draggingDuration != player.state.duration) {
      dragging = null;
      draggingDuration = null;
    }
  }

  _ClassroomTexture? textureView(Map<String, Object?>? texture) {
    if (texture == null) return null;
    return (
      id: texture['texture'] as int,
      ratio: (texture['ratio'] as num).toDouble(),
    );
  }

  _ClassroomPlayerView readPlayerView([_ClassroomViews? previous]) {
    final state = player.state;
    final available = previous?.available;
    final small = state.small;
    return (
      views: (
        main: state.main,
        small: small,
        available: available != null && listEquals(available, state.available)
            ? available
            : state.available,
      ),
      mainTexture: textureView(state.texture(state.main)),
      smallTexture: small == null ? null : textureView(state.texture(small)),
      playing: state.playing,
      wanted: state.wanted,
      buffering: state.buffering,
      live: state.live,
      ended: state.ended,
      recovering: state.recovering,
      duration: state.duration,
      speed: state.speed,
      watermark: state.watermark,
      error: state.error,
      failure: player.failure,
    );
  }

  _ClassroomProgressView readProgressView() => (
    blocked: progress?.blocked ?? false,
    invalidated: progress?.invalidated ?? false,
    choicePosition: progress?.choicePosition,
    warning: progress?.warning,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    playerView = readPlayerView();
    drawerViews = ValueNotifier(playerView.views);
    playbackPosition = ValueNotifier(player.state.position);
    elapsedSeconds = ValueNotifier(player.state.position ~/ 1000);
    if (!player.state.live && widget.identity != null) {
      progress = ClassroomPlaybackProgressSession(
        player: player,
        identity: widget.identity!,
        store:
            widget.progressStore ??
            ProviderScope.containerOf(
              context,
              listen: false,
            ).read(classroomProgressStoreProvider),
        canPlay: () => foreground,
      );
    }
    progressView = ValueNotifier(readProgressView());
    player.addListener(changed);
    if (player.state.live && !foreground) {
      player.stopLiveForBackground();
    } else {
      player.start();
    }
    progress?.addListener(progressChanged);
    progress?.start();
  }

  void progressChanged() {
    if (!mounted) return;
    final next = readProgressView();
    if (next != progressView.value) {
      progressView.value = next;
      invalidateSliderDrag();
      updateControls(rebuild: true);
    }
    if (!foreground ||
        next.choicePosition == null ||
        resumeDialogOpen ||
        next.invalidated) {
      return;
    }
    resumeDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(offerResume()),
    );
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> offerResume() async {
    final current = progress;
    if (!mounted ||
        current == null ||
        current.invalidated ||
        current.choicePosition == null) {
      resumeDialogOpen = false;
      return;
    }
    final route = ModalRoute.of(context);
    if (!foreground ||
        (route != null &&
            (!route.isCurrent ||
                route.offstage ||
                !(route.animation?.isCompleted ?? true)))) {
      resumeDialogOpen = false;
      return;
    }
    final choice = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ValueListenableBuilder<_ClassroomProgressView>(
        valueListenable: progressView,
        builder: (context, view, _) => AlertDialog(
          title: const Text('继续观看？'),
          content: Text(
            view.invalidated
                ? '学校会话已清除，请返回录播列表重新连接。'
                : '本机上次播放到 ${time(view.choicePosition ?? 0)}。\n本机进度不代表学校观看记录。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('返回列表'),
            ),
            TextButton(
              onPressed: view.invalidated
                  ? null
                  : () => Navigator.pop(context, false),
              child: const Text('从头播放'),
            ),
            FilledButton(
              onPressed: view.invalidated
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('继续观看'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == null) {
      Navigator.pop(context);
    } else {
      await current.choose(resume: choice);
    }
    resumeDialogOpen = false;
  }

  void entryStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) progressChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (animation != entryAnimation) {
      entryAnimation?.removeStatusListener(entryStatusChanged);
      entryAnimation = animation;
      entryAnimation?.addStatusListener(entryStatusChanged);
    }
    accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      if (_fadingOut) {
        controlsTimer?.cancel();
        controlsTimer = null;
        controlsVisible = false;
        _fadingOut = false;
      }
      _controlOpacity.value = controlsVisible ? 1 : 0;
    }
    _syncControls();
  }

  bool get canHideControls =>
      fullscreen &&
      foreground &&
      !accessibleNavigation &&
      !(progress?.blocked ?? false) &&
      player.state.playing &&
      player.state.wanted &&
      !player.state.buffering &&
      !player.state.recovering &&
      !player.state.ended &&
      player.state.error == null &&
      player.failure == null &&
      dragging == null &&
      !menuOpen &&
      pointersDown == 0;

  void updateControls({bool interacted = false, bool rebuild = false}) {
    if (!mounted) return;
    if (_syncControls(interacted: interacted) || rebuild) setState(() {});
  }

  // Dependency changes already schedule a build. Only event handlers need
  // to request another one when the controls become visible.
  bool _syncControls({bool interacted = false}) {
    var revealed = false;
    if (interacted || !canHideControls) {
      controlsTimer?.cancel();
      controlsTimer = null;
      if (!controlsVisible || _fadingOut) {
        controlsVisible = true;
        _fadingOut = false;
        if (_reducedMotion || !fullscreen) {
          _controlOpacity.value = 1;
        } else {
          _controlOpacity.animateTo(
            1,
            duration: AppMotion.segment,
            curve: AppMotion.fluidCurve,
          );
        }
        revealed = true;
      }
    }
    // Periodic native position updates must not restart the idle deadline.
    if (canHideControls && controlsVisible && controlsTimer == null) {
      // Finish the fade at the original idle deadline, even on a missed frame.
      controlsTimer = Timer(_idleDelay - _fadeOut, () {
        controlsTimer = Timer(_fadeOut, _hideControls);
        if (!_reducedMotion && canHideControls) {
          setState(() => _fadingOut = true);
          _controlOpacity.animateBack(
            0,
            duration: _fadeOut,
            curve: AppMotion.fluidCurve,
          );
        }
      });
    }
    return revealed;
  }

  void _hideControls() {
    controlsTimer?.cancel();
    controlsTimer = null;
    if (!mounted || !canHideControls) return;
    _controlOpacity.value = 0;
    setState(() {
      controlsVisible = false;
      _fadingOut = false;
    });
  }

  void setMenuOpen(bool value) {
    menuOpen = value;
    updateControls(interacted: true);
  }

  void endPointer() {
    if (pointersDown > 0) pointersDown--;
    updateControls(interacted: true);
  }

  void changed() {
    if (!mounted) return;
    final next = readPlayerView(playerView.views);
    if (next != playerView) {
      playerView = next;
      drawerViews.value = next.views;
      invalidateSliderDrag();
      updateControls(rebuild: true);
    }
    final position = player.state.position;
    playbackPosition.value = position;
    elapsedSeconds.value = position ~/ 1000;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = foreground;
    foreground = state == AppLifecycleState.resumed;
    invalidateSliderDrag();
    updateControls(rebuild: wasForeground != foreground);
    if (foreground) {
      progressChanged();
    } else if (player.state.live) {
      player.stopLiveForBackground();
    } else {
      unawaited(player.command('pause'));
      unawaited(progress?.save() ?? Future<void>.value());
    }
  }

  @override
  void dispose() {
    entryAnimation?.removeStatusListener(entryStatusChanged);
    controlsTimer?.cancel();
    _controlOpacity.dispose();
    WidgetsBinding.instance.removeObserver(this);
    player.removeListener(changed);
    progress?.removeListener(progressChanged);
    progress?.dispose();
    player.dispose();
    drawerViews.dispose();
    progressView.dispose();
    playbackPosition.dispose();
    elapsedSeconds.dispose();
    unawaited(restoreSystemUi().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> restoreSystemUi({bool portrait = false}) async {
    await SystemChrome.setPreferredOrientations(
      portrait ? [DeviceOrientation.portraitUp] : [],
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> toggleFullscreen() async {
    if (changingFullscreen) return;
    changingFullscreen = true;
    final next = !fullscreen;
    setState(() {
      dragging = null;
      draggingDuration = null;
      fullscreen = next;
    });
    updateControls(interacted: true);
    try {
      if (next) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        if (!mounted) {
          await restoreSystemUi();
          return;
        }
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        await restoreSystemUi(portrait: true);
      }
      if (!mounted) await restoreSystemUi();
    } catch (_) {
      if (mounted) setState(() => fullscreen = !next);
      try {
        if (!next && mounted) {
          await SystemChrome.setPreferredOrientations([
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
        } else {
          await restoreSystemUi(portrait: mounted);
        }
      } catch (_) {
        // A platform restriction must not leave the transition locked.
      }
    } finally {
      changingFullscreen = false;
      updateControls(rebuild: true);
    }
  }

  String time(int ms) => formatSeconds(ms ~/ 1000);

  String formatSeconds(int seconds) {
    final hour = seconds ~/ 3600;
    return '${hour > 0 ? '$hour:' : ''}${(seconds ~/ 60 % 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  bool _hasOtherStream(ClassroomPlayerState state) =>
      state.available.any((kind) => kind != state.main);

  void _selectView(String kind, {required bool small}) {
    final state = player.state;
    if (!state.available.contains(kind)) return;
    if (small) {
      if (kind == state.main) {
        if (state.small != null) layout(state.small!, state.main);
      } else if (kind != state.small) {
        layout(state.main, kind);
      }
    } else if (kind == state.small) {
      layout(kind, state.main);
    } else if (kind != state.main) {
      layout(kind, state.small);
    }
  }

  void layout(String main, String? small) {
    unawaited(player.command('layout', {'main': main, 'small': small}));
  }

  void closeSmall() {
    lastSmall = player.state.small;
    layout(player.state.main, null);
  }

  void showSmall() {
    final state = player.state;
    final choices = state.available
        .where((kind) => kind != state.main)
        .toList();
    if (choices.isEmpty) return;
    final kind = choices.contains(lastSmall)
        ? lastSmall!
        : choices.contains('teacher')
        ? 'teacher'
        : choices.first;
    layout(state.main, kind);
  }

  Future<void> showViewDrawer() async {
    setMenuOpen(true);
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: '关闭画面设置',
        barrierColor: Colors.black38,
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        transitionBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
        pageBuilder: (context, _, _) => SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: math.min(360.0, constraints.maxWidth * .5),
                height: constraints.maxHeight,
                child: Material(
                  key: const ValueKey('classroom-view-drawer'),
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppSpace.xl),
                          child: ValueListenableBuilder<_ClassroomViews>(
                            valueListenable: drawerViews,
                            builder: (context, current, _) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '切换课堂画面',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text('主画面'),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final kind in current.available)
                                        ChoiceChip(
                                          key: ValueKey('main-view-$kind'),
                                          label: Text(classroomViewName(kind)),
                                          selected: current.main == kind,
                                          onSelected: (selected) {
                                            if (selected) {
                                              _selectView(kind, small: false);
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  const Text('小窗'),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      ChoiceChip(
                                        key: const ValueKey('small-view-off'),
                                        label: const Text('关闭'),
                                        selected: current.small == null,
                                        onSelected: (selected) {
                                          if (selected) closeSmall();
                                        },
                                      ),
                                      for (final kind
                                          in current.available.where(
                                            (kind) => kind != current.main,
                                          ))
                                        ChoiceChip(
                                          key: ValueKey('small-view-$kind'),
                                          label: Text(classroomViewName(kind)),
                                          selected: current.small == kind,
                                          onSelected: (selected) {
                                            if (selected) {
                                              _selectView(kind, small: true);
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextButton.icon(
                                    onPressed: current.small == null
                                        ? null
                                        : () {
                                            final state = player.state;
                                            if (state.small != null) {
                                              layout(state.small!, state.main);
                                            }
                                          },
                                    icon: const AppIcon(
                                      AppIcons.swapHorizontal,
                                    ),
                                    label: const Text('交换主画面与小窗'),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.xl,
                          AppSpace.sm,
                          AppSpace.xl,
                          AppSpace.lg,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('完成'),
                          ),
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
    } finally {
      if (mounted) setMenuOpen(false);
    }
  }

  Widget picture(_ClassroomTexture? texture) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: AspectRatio(
        aspectRatio: texture?.ratio ?? 16 / 9,
        child: texture == null
            ? const SizedBox.shrink()
            : Texture(textureId: texture.id),
      ),
    ),
  );

  Widget viewport({double reservedBottom = 0}) {
    final state = player.state;
    final view = playerView;
    final connectingLive =
        state.live &&
        state.error == null &&
        player.failure == null &&
        !state.ended &&
        (state.recovering ||
            state.buffering ||
            (state.wanted && !state.playing));
    return LayoutBuilder(
      builder: (context, constraints) {
        final watermarkLeft = fullscreen ? 72.0 : 16.0;
        var reservedTop = fullscreen && controlsVisible ? 64.0 : 12.0;
        if (state.watermark.isNotEmpty) {
          final painter =
              TextPainter(
                text: TextSpan(
                  text: state.watermark,
                  style: DefaultTextStyle.of(
                    context,
                  ).style.merge(const TextStyle(fontSize: AppType.smallLabel)),
                ),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 4,
                ellipsis: '…',
              )..layout(
                maxWidth: math.max(
                  0,
                  constraints.maxWidth - watermarkLeft - (fullscreen ? 72 : 16),
                ),
              );
          reservedTop = math.max(reservedTop, 12 + painter.height + 8);
          painter.dispose();
        }
        final smallViewport = Size(
          constraints.maxWidth,
          math.max(0, constraints.maxHeight - reservedBottom),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: '${classroomViewName(state.main)}主画面',
              hint: state.live ? null : '左右滑动调整进度，松手跳转',
              child: state.live
                  ? picture(view.mainTexture)
                  : ClassroomSeekSurface(
                      readPosition: () => player.state.position,
                      duration: state.duration,
                      enabled: canScrub,
                      formatTime: time,
                      onSeek: (position) {
                        if (!canScrub ||
                            state.duration != player.state.duration) {
                          return;
                        }
                        unawaited(
                          player.command('seek', {'position': position}),
                        );
                      },
                      onInteraction: () => updateControls(interacted: true),
                      previewBottomInset: reservedBottom,
                      previewTopInset: reservedTop,
                      previewExclusion: state.small == null
                          ? null
                          : smallPlacement.resolve(smallViewport, reservedTop),
                      child: picture(view.mainTexture),
                    ),
            ),
            if (state.small != null)
              ClassroomSmallWindow(
                placement: smallPlacement,
                viewport: smallViewport,
                reservedTop: reservedTop,
                label: classroomViewName(state.small!),
                picture: picture(view.smallTexture),
                onSwap: () => layout(state.small!, state.main),
                onClose: closeSmall,
                onInteraction: () => updateControls(interacted: true),
                showControls: !fullscreen || controlsVisible,
              ),
            if (dragging != null && canScrub)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: ClassroomSeekPreview(
                      key: const ValueKey('classroom-slider-seek-preview'),
                      target: dragging!.toInt().clamp(0, state.duration),
                      duration: state.duration,
                      formatTime: time,
                    ),
                  ),
                ),
              ),
            if (state.watermark.isNotEmpty)
              Positioned(
                top: 12,
                left: watermarkLeft,
                right: fullscreen ? 72 : 16,
                child: IgnorePointer(
                  child: Text(
                    state.watermark,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: AppType.smallLabel,
                      shadows: [Shadow(color: Colors.black, blurRadius: 3)],
                    ),
                  ),
                ),
              ),
            if (connectingLive)
              Center(
                child: CircularProgressIndicator(
                  semanticsLabel: state.recovering ? '直播断线重连中' : '正在连接课堂直播',
                ),
              ),
            if (!state.live && state.buffering)
              const Center(
                child: CircularProgressIndicator(semanticsLabel: '正在缓冲课堂视频'),
              ),
          ],
        );
      },
    );
  }

  Widget viewMenu({required bool small}) {
    final state = player.state;
    final enabled = !state.live || !small || _hasOtherStream(state);
    final disabledColor = enabled ? null : Theme.of(context).disabledColor;
    final label = Text(
      '${small ? '小窗' : '主画面'} · ${small && state.small == null ? '已关闭' : classroomViewName(small ? state.small! : state.main)}',
      style: disabledColor == null ? null : TextStyle(color: disabledColor),
    );
    return PopupMenuButton<String>(
      tooltip: small ? '选择小窗画面' : '选择主画面',
      enabled: enabled,
      onOpened: () => setMenuOpen(true),
      onCanceled: () => setMenuOpen(false),
      onSelected: (kind) {
        setMenuOpen(false);
        _selectView(kind, small: small);
      },
      itemBuilder: (_) => [
        for (final kind in player.state.available)
          PopupMenuItem(value: kind, child: Text(classroomViewName(kind))),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: 14,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.live) Flexible(child: label) else label,
            const SizedBox(width: 4),
            AppIcon(AppIcons.chevronDown, size: 16, color: disabledColor),
          ],
        ),
      ),
    );
  }

  void seekBy(int offset) {
    final state = player.state;
    if (state.live ||
        state.duration <= 0 ||
        state.error != null ||
        player.failure != null ||
        (progress?.blocked ?? false)) {
      return;
    }
    unawaited(
      player.command('seek', {
        'position': (state.position + offset).clamp(0, state.duration),
      }),
    );
  }

  Widget seekSlider(int position) {
    final duration = player.state.duration;
    final max = duration > 0 ? duration.toDouble() : 1.0;
    return Slider(
      semanticFormatterCallback: (value) => time(value.toInt()),
      value: (dragging ?? position.toDouble()).clamp(0.0, max),
      max: max,
      onChanged: canScrub
          ? (value) {
              if (!canScrub || draggingDuration != player.state.duration) {
                return;
              }
              setState(() => dragging = value);
              updateControls(interacted: true);
            }
          : null,
      onChangeStart: canScrub
          ? (value) {
              if (!canScrub) return;
              setState(() {
                draggingDuration = player.state.duration;
                dragging = value;
              });
              updateControls(interacted: true);
            }
          : null,
      onChangeEnd: (value) {
        final valid =
            dragging != null &&
            draggingDuration == player.state.duration &&
            canScrub;
        setState(() {
          dragging = null;
          draggingDuration = null;
        });
        updateControls(interacted: true);
        if (valid) {
          unawaited(
            player.command('seek', {
              'position': value.toInt().clamp(0, player.state.duration),
            }),
          );
        }
      },
    );
  }

  Widget controls(BuildContext themeContext, {bool overlay = false}) {
    final state = player.state;
    if (state.live) return liveControls(themeContext, overlay: overlay);
    final totalTime = time(state.duration);
    final timeStyle = Theme.of(
      themeContext,
    ).textTheme.bodySmall?.copyWith(color: overlay ? Colors.white : null);
    final error =
        player.failure ??
        (state.error == null
            ? null
            : switch (state.error) {
                'AUTHENTICATION' => '学校会话已失效，请返回并重新登录。',
                'FORBIDDEN' => '学校暂未允许观看该录播。',
                'CERTIFICATE' => '学校媒体的安全连接未通过校验。',
                'UNTRUSTED' => '媒体地址超出已验证的学校范围，请返回重试。',
                _ => '课堂视频未能播放，请检查网络后返回重试。',
              });
    final canControl = error == null && !(progress?.blocked ?? false);
    final notices = <Widget>[
      if (progress != null &&
          progress!.blocked &&
          !progress!.invalidated &&
          progress!.choicePosition == null)
        const Padding(
          padding: EdgeInsets.all(AppSpace.md),
          child: Text('正在核对本机进度与视频时长…'),
        ),
      if (progress?.warning != null)
        Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Text(progress!.warning!),
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Text(error, semanticsLabel: error),
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!overlay) ...notices,
        ValueListenableBuilder<int>(
          valueListenable: playbackPosition,
          builder: (context, position, _) => seekSlider(position),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          child: Row(
            children: [
              playPauseButton(enabled: canControl),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: elapsedSeconds,
                  builder: (context, seconds, _) => Text(
                    '${formatSeconds(seconds)} / $totalTime',
                    style: timeStyle,
                  ),
                ),
              ),
              PopupMenuButton<double>(
                tooltip: '播放速度',
                initialValue: state.speed,
                onOpened: () => setMenuOpen(true),
                onCanceled: () => setMenuOpen(false),
                onSelected: (speed) {
                  setMenuOpen(false);
                  player.command('speed', {'speed': speed});
                },
                itemBuilder: (_) => [
                  for (final speed in [.75, 1.0, 1.25, 1.5, 2.0])
                    PopupMenuItem(value: speed, child: Text('$speed×')),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Text('${state.speed}×'),
                ),
              ),
              fullscreenButton(),
            ],
          ),
        ),
        if (overlay) ...notices,
        if (!overlay)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: '后退10秒',
                onPressed: canControl && state.duration > 0
                    ? () => seekBy(-10000)
                    : null,
                icon: const AppIcon(AppIcons.back10),
              ),
              IconButton(
                tooltip: '前进10秒',
                onPressed: canControl && state.duration > 0
                    ? () => seekBy(10000)
                    : null,
                icon: const AppIcon(AppIcons.forward10),
              ),
              ...viewButtons(),
            ],
          ),
      ],
    );
  }

  Widget playPauseButton({required bool enabled}) {
    final wanted = player.state.wanted;
    return IconButton(
      tooltip: wanted ? '暂停' : '播放',
      onPressed: enabled
          ? () => player.command(wanted ? 'pause' : 'play')
          : null,
      icon: AppIcon(wanted ? AppIcons.pause : AppIcons.play),
    );
  }

  Widget fullscreenButton() => IconButton(
    tooltip: fullscreen ? '退出全屏' : '全屏',
    onPressed: changingFullscreen ? null : toggleFullscreen,
    icon: AppIcon(fullscreen ? AppIcons.fullscreenExit : AppIcons.fullscreen),
  );

  List<Widget> viewButtons() {
    final state = player.state;
    return [
      viewMenu(small: false),
      viewMenu(small: true),
      if (state.small == null)
        TextButton.icon(
          onPressed: _hasOtherStream(state) ? showSmall : null,
          icon: const AppIcon(AppIcons.pictureInPicture),
          label: const Text('显示小窗'),
        ),
      IconButton(
        tooltip: '交换主画面与小窗',
        onPressed: state.small == null
            ? null
            : () => layout(state.small!, state.main),
        icon: const AppIcon(AppIcons.swapHorizontal),
      ),
    ];
  }

  Widget liveControls(BuildContext themeContext, {required bool overlay}) {
    final state = player.state;
    final error =
        player.failure ??
        switch (state.error) {
          null => null,
          'AUTHENTICATION' => '学校会话已失效，请返回并重新登录。',
          'FORBIDDEN' => '学校暂未允许观看该直播。',
          'PLAYLIST' => '直播清单暂未更新，请返回课堂重试。',
          'NETWORK' => '直播网络连接异常，请返回课堂重试。',
          'CERTIFICATE' => '学校媒体的安全连接未通过校验。',
          'UNTRUSTED' => '媒体地址超出已验证的学校范围，请返回重试。',
          _ => '课堂直播未能播放，请检查网络后返回重试。',
        };
    final (status, notice) = switch (state) {
      _ when error != null => ('暂不可播', error),
      _ when state.ended => ('已结束', '本节课堂直播已结束，请返回课程页。'),
      _ when state.recovering => ('重连中', '直播连接中断，正在尝试恢复…'),
      _ when state.playing => ('正在直播', null),
      _ when !state.wanted => ('已暂停', null),
      _ => ('连接中', null),
    };
    final colors = Theme.of(themeContext).colorScheme;
    final highContrast = MediaQuery.highContrastOf(themeContext);
    final canControl = error == null && !state.ended && !state.recovering;
    final errorColor = error == null ? null : colors.error;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.xs,
            children: [
              Semantics(
                key: const ValueKey('classroom-live-status'),
                liveRegion: true,
                child: Text(
                  status,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: errorColor,
                  ),
                ),
              ),
              playPauseButton(enabled: canControl),
              Tooltip(
                message: '回到实时进度',
                child: TextButton(
                  key: const ValueKey('classroom-live-edge'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size.square(AppLayout.minTap),
                    visualDensity: VisualDensity.standard,
                    foregroundColor: overlay ? Colors.white : null,
                    disabledForegroundColor: overlay ? Colors.white38 : null,
                    side: canControl
                        ? BorderSide(
                            color: overlay
                                ? Colors.white.withValues(
                                    alpha: highContrast ? .78 : .36,
                                  )
                                : highContrast
                                ? colors.outline
                                : colors.outlineVariant,
                          )
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                  ),
                  onPressed: canControl
                      ? () => player.command('liveEdge')
                      : null,
                  child: const Text(
                    '回到实时',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              fullscreenButton(),
            ],
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.all(AppSpace.sm),
              child: Text(
                notice,
                key: const ValueKey('classroom-live-notice'),
                textAlign: TextAlign.center,
                style: errorColor == null ? null : TextStyle(color: errorColor),
              ),
            ),
          if (!overlay)
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: viewButtons(),
            ),
        ],
      ),
    );
  }

  Widget _movingControl({required Widget child, bool bottom = false}) {
    return IgnorePointer(
      ignoring: _fadingOut,
      child: ExcludeFocus(
        excluding: _fadingOut,
        child: ExcludeSemantics(
          excluding: _fadingOut,
          child: FadeTransition(
            opacity: _controlOpacity,
            alwaysIncludeSemantics: true,
            child: AnimatedBuilder(
              animation: _controlOpacity,
              child: child,
              builder: (_, control) => Transform.translate(
                offset: Offset(
                  0,
                  (bottom ? 8 : -8) * (1 - _controlOpacity.value),
                ),
                child: control,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget fullscreenBody() => LayoutBuilder(
    builder: (context, constraints) {
      final panelLimit = math.min(160.0, constraints.maxHeight * .45);
      final baseTheme = Theme.of(context);
      final overlayColors = ColorScheme.fromSeed(
        seedColor: baseTheme.colorScheme.primary,
        brightness: Brightness.dark,
      ).copyWith(primary: baseTheme.colorScheme.primary);
      final overlayTheme = baseTheme.copyWith(
        brightness: Brightness.dark,
        colorScheme: overlayColors,
        iconTheme: const IconThemeData(
          color: Colors.white,
          shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
        ),
      );
      final highContrast = MediaQuery.highContrastOf(context);
      return Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: '轻点显示播放控制',
            button: true,
            onTap: () => updateControls(interacted: true),
            child: GestureDetector(
              key: const ValueKey('fullscreen-playback-surface'),
              behavior: HitTestBehavior.opaque,
              onTap: () => updateControls(interacted: true),
              child: viewport(reservedBottom: controlsVisible ? panelLimit : 0),
            ),
          ),
          if (controlsVisible) ...[
            Positioned(
              left: 8,
              top: 8,
              child: _movingControl(
                child: IconButton(
                  tooltip: '返回竖屏',
                  color: Colors.white,
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: changingFullscreen ? null : toggleFullscreen,
                  icon: const AppIcon(AppIcons.arrowBack),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: _movingControl(
                child: IconButton(
                  tooltip: '切换画面',
                  color: Colors.white,
                  onPressed: showViewDrawer,
                  icon: const AppIcon(
                    AppIcons.videoSettings,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _movingControl(
                bottom: true,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: panelLimit),
                  child: Theme(
                    data: overlayTheme,
                    child: DecoratedBox(
                      key: const ValueKey('fullscreen-live-scrim'),
                      decoration: player.state.live
                          ? BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(
                                    alpha: highContrast ? .86 : .72,
                                  ),
                                ],
                              ),
                            )
                          : const BoxDecoration(),
                      child: Material(
                        key: const ValueKey('fullscreen-transparent-controls'),
                        type: MaterialType.transparency,
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(
                            color: Colors.white,
                            shadows: [
                              Shadow(color: Colors.black87, blurRadius: 4),
                            ],
                          ),
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              overlayColor: Colors.transparent,
                              trackHeight: 3,
                              activeTrackColor:
                                  overlayTheme.colorScheme.primary,
                              inactiveTrackColor: Colors.white54,
                              thumbColor: Colors.white,
                            ),
                            child: Builder(
                              builder: (overlayContext) =>
                                  SingleChildScrollView(
                                    key: const ValueKey(
                                      'fullscreen-controls-panel',
                                    ),
                                    child: controls(
                                      overlayContext,
                                      overlay: true,
                                    ),
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !fullscreen && !changingFullscreen,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(toggleFullscreen());
    },
    child: Scaffold(
      appBar: fullscreen
          ? null
          : AppBar(
              title: Text(widget.title),
              actions: [
                TextButton.icon(
                  onPressed: changingFullscreen ? null : toggleFullscreen,
                  icon: const AppIcon(AppIcons.fullscreen),
                  label: const Text('全屏'),
                  style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                ),
              ],
            ),
      body: SafeArea(
        child: Listener(
          onPointerDown: (_) {
            pointersDown++;
            updateControls(interacted: true);
          },
          onPointerUp: (_) => endPointer(),
          onPointerCancel: (_) {
            setState(() {
              dragging = null;
              draggingDuration = null;
            });
            endPointer();
          },
          child: fullscreen
              ? fullscreenBody()
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final naturalHeight = constraints.maxWidth * 9 / 16;
                    final landscape =
                        constraints.maxWidth > constraints.maxHeight;
                    final viewportHeight = landscape
                        ? math.min(
                            naturalHeight,
                            math.max(160.0, constraints.maxHeight * .62),
                          )
                        : naturalHeight;
                    final dark =
                        Theme.of(context).brightness == Brightness.dark;
                    return ListView(
                      children: [
                        SizedBox(
                          key: const ValueKey('classroom-player-viewport'),
                          height: viewportHeight,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: dark
                                ? BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant
                                            .withValues(alpha: .55),
                                      ),
                                    ),
                                  )
                                : const BoxDecoration(),
                            child: viewport(),
                          ),
                        ),
                        controls(context),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.lg,
                            vertical: AppSpace.sm,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  player.state.live
                                      ? '退后台停止 · 未上报'
                                      : '进度仅存本机，未上报',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              AppInfoDisclosure(
                                label: '播放帮助',
                                content: [
                                  if (!player.state.live) '左右滑动主画面调整进度，松手跳转。',
                                  if (_hasOtherStream(player.state))
                                    '单指拖动、双指缩放小窗，点按可交换主画面。',
                                  if (player.state.live)
                                    '点击「回到实时」返回当前直播进度，退到后台将停止直播。',
                                  '学校观看记录尚未接入。本机进度不代表学校观看记录。',
                                ].join('\n'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ),
    ),
  );
}
