import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/music_api.dart';
import '../../core/device/device_profile.dart';
import '../../core/models/enums.dart';
import '../../core/models/music_info.dart';
import '../../core/models/playlist_info.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/app_navigation_button.dart';
import '../../core/ui/widgets/header_control_style.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/scrolling_page_header.dart';
import '../downloads/download_progress.dart';
import '../music_sources/music_source_action_guard.dart';
import '../player/player_controller.dart';
import '../search/widgets/quality_picker_sheet.dart';
import '../search/widgets/search_result_tile.dart';
import 'playlist_cover_image.dart';
import 'playlist_store.dart';
import 'widgets/add_music_to_playlist.dart';
import '../../core/ui/app_corner.dart';
import '../../theme/app_typography.dart';

class _OnlinePlaylistDraft {
  const _OnlinePlaylistDraft({
    this.input = '',
    this.source = MusicSource.all,
    this.playlist,
  });

  final String input;
  final MusicSource source;
  final PlaylistInfo? playlist;
}

final _onlinePlaylistDraftProvider = StateProvider<_OnlinePlaylistDraft>(
  (ref) => const _OnlinePlaylistDraft(),
);

class OnlinePlaylistImportPage extends ConsumerStatefulWidget {
  const OnlinePlaylistImportPage({
    super.key,
    this.asWindow = false,
    this.onBack,
    this.onOpenDestination,
  });

  /// true：作为歌单管理悬浮窗口的下一级内容渲染，不再套页面 Scaffold 和顶栏。
  final bool asWindow;

  /// 窗口内返回歌单管理列表。
  final VoidCallback? onBack;

  /// 窗口内保存成功后关闭窗口并跳转到目标地址。
  final ValueChanged<String>? onOpenDestination;

  @override
  ConsumerState<OnlinePlaylistImportPage> createState() =>
      _OnlinePlaylistImportPageState();
}

class _OnlinePlaylistImportPageState
    extends ConsumerState<OnlinePlaylistImportPage> {
  final TextEditingController _inputController = TextEditingController();
  MusicSource _source = MusicSource.all;
  PlaylistInfo? _playlist;
  String? _error;
  bool _loading = false;
  bool _saving = false;
  Object? _requestToken;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(_onlinePlaylistDraftProvider);
    _inputController.text = draft.input;
    _source = draft.source;
    _playlist = draft.playlist;
  }

  @override
  void dispose() {
    _requestToken = null;
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final embedded = widget.asWindow;
    final scrollView = CustomScrollView(
      primary: embedded ? false : null,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        if (!embedded) const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            embedded ? 12 : contentSidePadding(context, portrait: 16),
            2,
            embedded ? 12 : contentSidePadding(context, portrait: 16),
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: CarDisplayLayout.contentConstraints(
                  context,
                  maxWidth: 760,
                ),
                child: _ImportForm(
                  controller: _inputController,
                  source: _source,
                  loading: _loading,
                  onSourceChanged: (source) {
                    setState(() {
                      _source = source;
                      _playlist = null;
                      _error = null;
                    });
                    _rememberDraft(playlist: null);
                  },
                  onInputChanged: _handleInputChanged,
                  onClear: _clearInput,
                  onParse: _parse,
                  autofocusFirst: embedded,
                ),
              ),
            ),
          ),
        ),
        if (_loading)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _ImportLoading(
              bottomInset: embedded
                  ? 24
                  : ShellBottomArea.contentPadding(context, 108),
            ),
          )
        else if (_error != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _ImportError(
              message: _error!,
              onRetry: _parse,
              bottomInset: embedded
                  ? 24
                  : ShellBottomArea.contentPadding(context, 108),
            ),
          )
        else if (_playlist == null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _ImportIdle(
              bottomInset: embedded
                  ? 24
                  : ShellBottomArea.contentPadding(context, 108),
            ),
          )
        else ...[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              embedded ? 12 : contentSidePadding(context, portrait: 16),
              12,
              embedded ? 12 : contentSidePadding(context, portrait: 16),
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: CarDisplayLayout.contentConstraints(
                    context,
                    maxWidth: 760,
                  ),
                  child: _ParsedPlaylistHeader(
                    playlist: _playlist!,
                    saving: _saving,
                    onSave: _savePlaylist,
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              embedded ? 12 : contentSidePadding(context, portrait: 16),
              12,
              embedded ? 12 : contentSidePadding(context, portrait: 16),
              embedded ? 16 : ShellBottomArea.contentPadding(context, 120),
            ),
            sliver: SliverList.separated(
              itemCount: _playlist!.tracks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final music = _playlist!.tracks[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: CarDisplayLayout.contentConstraints(
                      context,
                      maxWidth: 760,
                    ),
                    child: _OnlineTrackTile(
                      music: music,
                      onDownload: () => showQualityPickerSheet(context, music),
                      onPlay: () => _play(music),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );

    if (!embedded) {
      return Scaffold(body: scrollView);
    }

    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack?.call();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.onBack != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: [
                  AppNavigationButton.back(
                    tooltip: '返回歌单管理',
                    onPressed: widget.onBack,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '导入歌单',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: scrollView),
        ],
      ),
    );
  }

  Future<void> _parse() async {
    if (DeviceKindScope.maybeOf(context) != DeviceKind.tv) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    final input = _inputController.text.trim();
    if (input.isEmpty) {
      showAppToast(context, '请输入歌单链接或 ID', type: AppToastType.warning);
      return;
    }
    final request = Object();
    _requestToken = request;
    setState(() {
      _loading = true;
      _playlist = null;
      _error = null;
    });
    _rememberDraft(playlist: null);
    try {
      final playlist = await ref
          .read(musicApiProvider)
          .parsePlaylist(input: input, source: _source);
      if (!mounted || !identical(_requestToken, request)) return;
      setState(() {
        _loading = false;
        _playlist = playlist;
      });
      _rememberDraft(playlist: playlist);
    } catch (error) {
      if (!mounted || !identical(_requestToken, request)) return;
      setState(() {
        _loading = false;
        _error = describeDioError(error);
      });
      _rememberDraft(playlist: null);
    }
  }

  Future<void> _savePlaylist() async {
    final playlist = _playlist;
    if (playlist == null || _saving) return;
    setState(() => _saving = true);
    try {
      final local = await ref
          .read(localPlaylistsProvider.notifier)
          .importOnline(playlist);
      if (!mounted) return;
      showAppToast(context, '歌单已保存到本地', type: AppToastType.success);
      ref.read(_onlinePlaylistDraftProvider.notifier).state =
          const _OnlinePlaylistDraft();
      final destination = Uri(
        path: '/playlists/${local.id}',
        queryParameters: const {'from': 'manage'},
      ).toString();
      if (widget.onOpenDestination case final open?) {
        open(destination);
      } else {
        context.go(destination);
      }
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '保存失败：$error', type: AppToastType.error);
      setState(() => _saving = false);
    }
  }

  Future<void> _play(MusicInfo music) async {
    final available = await ensureOnlineMusicSourcesAvailable(context, [
      music.source,
    ]);
    if (!available || !mounted) return;
    await ref.read(playerControllerProvider.notifier).playFromMusic(music);
  }

  void _clearInput() {
    _requestToken = null;
    _inputController.clear();
    setState(() {
      _playlist = null;
      _error = null;
    });
    ref.read(_onlinePlaylistDraftProvider.notifier).state =
        _OnlinePlaylistDraft(source: _source);
  }

  void _handleInputChanged(String _) {
    if (_playlist != null || _error != null) {
      setState(() {
        _playlist = null;
        _error = null;
      });
    }
    _rememberDraft(playlist: null);
  }

  void _rememberDraft({PlaylistInfo? playlist}) {
    ref
        .read(_onlinePlaylistDraftProvider.notifier)
        .state = _OnlinePlaylistDraft(
      input: _inputController.text,
      source: _source,
      playlist: playlist ?? _playlist,
    );
  }
}

class _ImportForm extends StatefulWidget {
  const _ImportForm({
    required this.controller,
    required this.source,
    required this.loading,
    required this.onSourceChanged,
    required this.onInputChanged,
    required this.onClear,
    required this.onParse,
    this.autofocusFirst = false,
  });

  final TextEditingController controller;
  final MusicSource source;
  final bool loading;
  final ValueChanged<MusicSource> onSourceChanged;
  final ValueChanged<String> onInputChanged;
  final VoidCallback onClear;
  final VoidCallback onParse;

  /// 电视遥控：进入窗口子页后把首焦点落到第一个平台胶囊。
  final bool autofocusFirst;

  @override
  State<_ImportForm> createState() => _ImportFormState();
}

class _ImportFormState extends State<_ImportForm> {
  final FocusNode _inputFocusNode = FocusNode(
    debugLabel: 'online-import-input',
  );
  final FocusNode _parseFocusNode = FocusNode(
    debugLabel: 'online-import-parse',
  );
  final FocusNode _clearFocusNode = FocusNode(
    debugLabel: 'online-import-clear',
  );
  final Map<MusicSource, FocusNode> _sourceFocusNodes = {
    for (final source in MusicSource.values)
      source: FocusNode(debugLabel: 'online-import-source-${source.code}'),
  };

  @override
  void dispose() {
    _inputFocusNode.dispose();
    _parseFocusNode.dispose();
    _clearFocusNode.dispose();
    for (final node in _sourceFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loading = widget.loading;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(appRectRadius),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final option in MusicSource.values)
                _SourceCapsuleButton(
                  label: option.label,
                  selected: option == widget.source,
                  enabled: !loading,
                  autofocus:
                      widget.autofocusFirst &&
                      option == MusicSource.values.first,
                  focusNode: _sourceFocusNodes[option],
                  focusTargets: {LogicalKeyboardKey.arrowDown: _inputFocusNode},
                  onTap: () => widget.onSourceChanged(option),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TvTextFocusEscape(
            downFocusNode: _parseFocusNode,
            child: TextField(
              controller: widget.controller,
              focusNode: _inputFocusNode,
              enabled: !loading,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              maxLines: 2,
              minLines: 1,
              decoration: InputDecoration(
                labelText: '歌单链接或 ID',
                hintText: '粘贴歌单链接或完整分享文字',
                prefixIcon: const Icon(Icons.link_rounded),
                suffixIcon: TvButtonFocus(
                  onPressed: loading ? null : widget.onClear,
                  focusNode: _clearFocusNode,
                  debugLabel: 'online-import-clear',
                  borderRadius: pillBorderRadius,
                  child: IconButton(
                    tooltip: '清空',
                    onPressed: loading ? null : widget.onClear,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ),
              onChanged: widget.onInputChanged,
              onSubmitted: (_) => widget.onParse(),
            ),
          ),
          const SizedBox(height: 12),
          TvButtonFocus(
            onPressed: loading ? null : widget.onParse,
            // 解析中保留焦点，避免退出加载态后遥控器丢失落点。
            focusable: loading,
            focusNode: _parseFocusNode,
            debugLabel: 'online-import-parse',
            focusTargets: {LogicalKeyboardKey.arrowUp: _inputFocusNode},
            borderRadius: pillBorderRadius,
            child: SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: loading ? null : widget.onParse,
                style: capsulePrimaryButtonStyle(context),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: loading
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: scheme.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('解析中'),
                          ],
                        )
                      : const Text('解析歌单'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceCapsuleButton extends StatelessWidget {
  const _SourceCapsuleButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.autofocus = false,
    this.focusNode,
    this.focusTargets,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final bool autofocus;
  final FocusNode? focusNode;
  final Map<LogicalKeyboardKey, FocusNode>? focusTargets;

  @override
  Widget build(BuildContext context) {
    final onPressed = enabled ? onTap : null;
    final baseStyle = selected
        ? capsulePrimaryButtonStyle(context)
        : capsuleSecondaryButtonStyle(context);
    final style = baseStyle.copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return TvButtonFocus(
      onPressed: onPressed,
      focusNode: focusNode,
      focusTargets: focusTargets,
      autofocus: autofocus,
      debugLabel: 'online-import-source-$label',
      borderRadius: pillBorderRadius,
      child: SizedBox(
        height: 40,
        child: selected
            ? FilledButton(
                onPressed: onPressed,
                style: style,
                child: Text(label, maxLines: 1),
              )
            : OutlinedButton(
                onPressed: onPressed,
                style: style,
                child: Text(label, maxLines: 1),
              ),
      ),
    );
  }
}

class _ParsedPlaylistHeader extends StatelessWidget {
  const _ParsedPlaylistHeader({
    required this.playlist,
    required this.saving,
    required this.onSave,
  });

  final PlaylistInfo playlist;
  final bool saving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(appRectRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _OnlinePlaylistCover(url: playlist.coverUrl),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      [
                        playlist.source.label,
                        '${playlist.tracks.length} 首',
                        if (playlist.creator?.trim().isNotEmpty == true)
                          playlist.creator!.trim(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.76,
                        ),
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          TvButtonFocus(
            onPressed: saving ? null : onSave,
            focusable: saving,
            debugLabel: 'online-import-save',
            borderRadius: pillBorderRadius,
            child: SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: saving ? null : onSave,
                style: capsulePrimaryButtonStyle(context),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: saving
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: scheme.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('保存中'),
                          ],
                        )
                      : const Text('保存到本地歌单'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnlinePlaylistCover extends StatelessWidget {
  const _OnlinePlaylistCover({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: 76,
      height: 76,
      color: scheme.secondaryContainer,
      alignment: Alignment.center,
      child: Icon(
        Icons.queue_music_rounded,
        color: scheme.onSecondaryContainer,
        size: 32,
      ),
    );
    return PlaylistCoverImage(
      url: url,
      size: 76,
      radius: appRectRadius,
      placeholder: placeholder,
    );
  }
}

class _OnlineTrackTile extends ConsumerWidget {
  const _OnlineTrackTile({
    required this.music,
    required this.onDownload,
    required this.onPlay,
  });

  final MusicInfo music;
  final VoidCallback onDownload;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(
      downloadProgressProvider.select(
        (value) => value.latestTaskForMusic(music.id),
      ),
    );
    return SearchResultTile(
      music: music,
      onDownload: onDownload,
      onAddToPlaylist: () => showAddMusicToPlaylist(context, ref, music),
      onPlay: onPlay,
      downloadTask: task,
    );
  }
}

class _ImportLoading extends StatelessWidget {
  const _ImportLoading({required this.bottomInset});

  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: scheme.primary),
          const SizedBox(height: 16),
          Text(
            '正在读取歌单',
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AppFontSize.title,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportIdle extends StatelessWidget {
  const _ImportIdle({required this.bottomInset});

  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Center(
        child: Icon(
          Icons.cloud_download_outlined,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.62),
          size: 54,
        ),
      ),
    );
  }
}

class _ImportError extends StatelessWidget {
  const _ImportError({
    required this.message,
    required this.onRetry,
    required this.bottomInset,
  });

  final String message;
  final VoidCallback onRetry;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 20, 28, bottomInset),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.link_off_rounded, color: scheme.error, size: 48),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AppFontSize.body,
              fontWeight: FontWeight.w400,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          TvButtonFocus(
            onPressed: onRetry,
            debugLabel: 'online-import-retry',
            borderRadius: pillBorderRadius,
            child: FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重试'),
            ),
          ),
        ],
      ),
    );
  }
}
