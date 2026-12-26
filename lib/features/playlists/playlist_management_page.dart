import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:prism_ui/icons/prism_glyphs.dart' as prism_glyphs;
import 'package:prism_ui/icons/icons.dart' as glyph;

import '../../core/models/enums.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/storage_browser_service.dart';
import '../../core/ui/app_floating_dialog.dart';
import '../../core/ui/app_scrollbar.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/focusable_tap.dart';
import '../../core/ui/widgets/app_navigation_button.dart';
import '../../core/ui/widgets/header_control_style.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/music_action_glyphs.dart';
import '../settings/widgets/storage_folder_picker_sheet.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'lx_playlist_import.dart';
import 'online_playlist_import_page.dart';
import 'online_playlist_updater.dart';
import 'playlist_cover_resolver.dart';
import 'playlist_name_dialog.dart';
import 'playlist_models.dart';
import 'playlist_store.dart';
import 'widgets/playlist_artwork.dart';
import 'widgets/playlist_management_menu.dart';
import '../../core/ui/app_corner.dart';
import '../../theme/app_typography.dart';
import '../songs/widgets/song_row_actions.dart';
import '../songs/widgets/song_row_chrome.dart';

/// 歌单管理统一使用悬浮窗口控制：从列表页「歌单管理」按钮或空歌单入口打开，
/// 新建、导入、重命名、更新、删除都在窗口内完成；点开某个歌单后再关闭窗口
/// 进入详情。窗口返回值是离开窗口后要跳转的地址（歌单详情或在线导入页）。
Future<String?> showPlaylistManagementWindow(BuildContext context) {
  return showAppFloatingDialog<String>(
    context: context,
    maxWidth: 460,
    maxHeightFactor: 0.78,
    builder: (_) => const PlaylistManagementPage(asWindow: true),
  );
}

class PlaylistManagementPage extends ConsumerStatefulWidget {
  const PlaylistManagementPage({super.key, this.asWindow = false});

  /// true：作为悬浮窗口内容渲染（无 Scaffold，自带标题栏和操作栏）。
  final bool asWindow;

  @override
  ConsumerState<PlaylistManagementPage> createState() =>
      _PlaylistManagementPageState();
}

class _PlaylistManagementPageState
    extends ConsumerState<PlaylistManagementPage> {
  final ScrollController _scrollController = ScrollController();
  final Object _menuOwner = Object();
  late final _menuState = ref.read(playlistManagementMenuProvider.notifier);

  void _syncMenu() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _menuState.state = PlaylistManagementMenuState(
        owner: _menuOwner,
        onCreate: () => unawaited(_createPlaylist(context, ref)),
        onImportLx: _importingLx ? null : () => unawaited(_importLxPlaylist()),
        importLabel: _importingLx ? _lxImportProgress ?? '正在导入' : '洛雪导入',
      );
    });
  }

  bool _importingLx = false;
  bool _showingOnlineImport = false;
  String? _lxImportProgress;
  final Set<String> _updatingPlaylistIds = <String>{};

  @override
  void dispose() {
    if (!widget.asWindow) {
      final menuState = _menuState;
      scheduleMicrotask(() {
        if (menuState.mounted && identical(menuState.state.owner, _menuOwner)) {
          menuState.state = const PlaylistManagementMenuState();
        }
      });
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _openOnlineImport() {
    if (_showingOnlineImport) return;
    setState(() => _showingOnlineImport = true);
  }

  /// 窗口模式下关闭窗口并携带目标地址；页面模式仍直接替换路由。
  void _leaveTo(BuildContext context, String destination) {
    if (widget.asWindow) {
      Navigator.of(context, rootNavigator: true).pop(destination);
    } else {
      context.go(destination);
    }
  }

  ButtonStyle _windowActionStyle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = prism.LiquidGlassScope.of(context);
    return FilledButton.styleFrom(
      backgroundColor: glass ? Colors.transparent : capsuleControlFill(context),
      disabledBackgroundColor: glass
          ? Colors.transparent
          : capsuleControlFill(context),
      foregroundColor: scheme.onSurface,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontSize: AppFontSize.title,
        fontWeight: FontWeight.w600,
      ),
    ).copyWith(
      side: WidgetStatePropertyAll(
        glass ? BorderSide.none : miniPlayerSurfaceBorder(context),
      ),
    );
  }

  Widget _windowActionButton(
    BuildContext context, {
    required VoidCallback? onPressed,
    required Widget icon,
    required String label,
  }) {
    return FilledButton(
      onPressed: onPressed,
      style: _windowActionStyle(context),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [icon, const SizedBox(width: 8), Text(label, maxLines: 1)],
        ),
      ),
    );
  }

  Widget _buildWindow(BuildContext context, List<LocalPlaylist> playlists) {
    final scheme = Theme.of(context).colorScheme;
    final imported = playlists
        .where((playlist) => playlist.isOnlineImport)
        .length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 10, 8),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  color: scheme.onSecondaryContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '歌单管理',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      imported == 0
                          ? '${playlists.length} 个歌单'
                          : '${playlists.length} 个歌单 · $imported 个收藏',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              TvButtonFocus(
                borderRadius: pillBorderRadius,
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).pop(),
                child: AppNavigationButton.close(
                  onPressed: () =>
                      Navigator.of(context, rootNavigator: true).pop(),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: TvButtonFocus(
                  autofocus: true,
                  debugLabel: 'playlist-management-create',
                  borderRadius: pillBorderRadius,
                  onPressed: () => unawaited(_createPlaylist(context, ref)),
                  child: _windowActionButton(
                    context,
                    onPressed: () => unawaited(_createPlaylist(context, ref)),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: '新建歌单',
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TvButtonFocus(
                  debugLabel: 'playlist-management-online-import',
                  borderRadius: pillBorderRadius,
                  onPressed: _openOnlineImport,
                  child: _windowActionButton(
                    context,
                    onPressed: _openOnlineImport,
                    icon: const Icon(Icons.cloud_download_outlined, size: 18),
                    label: '在线导入',
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TvButtonFocus(
                  debugLabel: 'playlist-management-lx-import',
                  borderRadius: pillBorderRadius,
                  onPressed: _importingLx
                      ? null
                      : () => unawaited(_importLxPlaylist()),
                  focusable: _importingLx,
                  child: _windowActionButton(
                    context,
                    onPressed: _importingLx
                        ? null
                        : () => unawaited(_importLxPlaylist()),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: _importingLx ? _lxImportProgress ?? '导入中' : '洛雪导入',
                  ),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: _showingOnlineImport
              ? OnlinePlaylistImportPage(
                  asWindow: true,
                  onBack: () => setState(() => _showingOnlineImport = false),
                  onOpenDestination: (destination) =>
                      _leaveTo(context, destination),
                )
              : playlists.isEmpty
              ? const SingleChildScrollView(
                  child: _EmptyManagement(compact: true),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                  itemCount: playlists.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistManagementTile(
                      playlist: playlist,
                      onOpen: () => _leaveTo(
                        context,
                        _managementDetailLocation(playlist.id),
                      ),
                      onRename: () => _renamePlaylist(context, ref, playlist),
                      onUpdate: playlist.isOnlineImport
                          ? () => _updatePlaylist(playlist)
                          : null,
                      updating: _updatingPlaylistIds.contains(playlist.id),
                      onDelete: () => _deletePlaylist(context, ref, playlist),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(localPlaylistsProvider);
    if (widget.asWindow) return _buildWindow(context, playlists);
    _syncMenu();
    return Scaffold(
      body: AppScrollbar(
        controller: _scrollController,
        child: CustomScrollView(
          controller: _scrollController,
          key: const PageStorageKey('playlists-manage-scroll'),
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
            if (playlists.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyManagement(),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  contentSidePadding(context, portrait: 16),
                  12,
                  contentSidePadding(context, portrait: 16),
                  ShellBottomArea.contentPadding(context, 116),
                ),
                sliver: SliverList.separated(
                  itemCount: playlists.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return Center(
                      child: ConstrainedBox(
                        constraints: CarDisplayLayout.contentConstraints(
                          context,
                          maxWidth: 760,
                        ),
                        child: _PlaylistManagementTile(
                          playlist: playlist,
                          onOpen: () => _leaveTo(
                            context,
                            _managementDetailLocation(playlist.id),
                          ),
                          onRename: () =>
                              _renamePlaylist(context, ref, playlist),
                          onUpdate: playlist.isOnlineImport
                              ? () => _updatePlaylist(playlist)
                              : null,
                          updating: _updatingPlaylistIds.contains(playlist.id),
                          onDelete: () =>
                              _deletePlaylist(context, ref, playlist),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
    final name = await showPlaylistNameDialog(
      context,
      title: '新建歌单',
      actionLabel: '创建',
    );
    if (name == null || !context.mounted) return;
    try {
      final playlist = await ref
          .read(localPlaylistsProvider.notifier)
          .create(name);
      if (!context.mounted) return;
      showAppToast(
        context,
        '歌单“${playlist.name}”已创建',
        type: AppToastType.success,
      );
      _leaveTo(context, _managementDetailLocation(playlist.id));
    } on PlaylistStoreException catch (error) {
      if (context.mounted) {
        showAppToast(context, error.message, type: AppToastType.warning);
      }
    }
  }

  Future<void> _importLxPlaylist() async {
    if (_importingLx) return;
    setState(() => _importingLx = true);
    try {
      LxPlaylistPickedFile? picked;
      final browser = ref.read(storageBrowserServiceProvider);
      if (browser.isSupported) {
        if (!await PermissionService.hasExternalStorageWrite()) {
          if (!mounted) return;
          showAppToast(
            context,
            '无法打开内置目录，请在「设置→权限与下载」中授予存储权限',
            type: AppToastType.warning,
          );
          return;
        }
        if (!mounted) return;
        final path = await showStorageFolderPickerSheet(
          context,
          title: '选择洛雪歌单文件（.lxmc / .json）',
          fileExtensions: const {'lxmc', 'json'},
          service: browser,
        );
        if (path == null || !mounted) return;
        final name = path.split(Platform.pathSeparator).last;
        if (!isSupportedLxPlaylistFileName(name)) {
          throw const LxPlaylistImportException('请选择 .lxmc 或 .json 歌单文件');
        }
        final bytes = await File(path).readAsBytes();
        if (!mounted) return;
        picked = LxPlaylistPickedFile(name: name, bytes: bytes);
      } else {
        picked = await ref.read(lxPlaylistFilePickerProvider)();
      }
      if (picked == null || !mounted) return;

      final document = parseLxPlaylistFile(picked.bytes, fileName: picked.name);
      final coverResolution = await resolveLxPlaylistCovers(
        document.playlists,
        ref.read(playlistCoverResolverProvider),
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() => _lxImportProgress = '封面 $completed/$total');
        },
      );
      if (!mounted) return;
      final imported = await ref
          .read(localPlaylistsProvider.notifier)
          .importLxPlaylists(coverResolution.playlists);
      if (!mounted) return;

      final trackCount = imported.fold<int>(
        0,
        (total, playlist) => total + playlist.tracks.length,
      );
      final skipped = document.skippedTrackCount;
      final message = imported.length == 1
          ? '已导入“${imported.single.name}”，共 $trackCount 首'
          : '已导入 ${imported.length} 个洛雪歌单，共 $trackCount 首';
      final coverMessage = coverResolution.resolvedCount > 0
          ? '，补全 ${coverResolution.resolvedCount} 张封面'
          : '';
      final skippedParts = <String>[
        if (document.skippedPlaylistCount > 0)
          '${document.skippedPlaylistCount} 个无效歌单',
        if (skipped > 0) '$skipped 首无效或不支持的歌曲',
      ];
      showAppToast(
        context,
        skippedParts.isEmpty
            ? '$message$coverMessage'
            : '$message$coverMessage，跳过 ${skippedParts.join('、')}',
        type: AppToastType.success,
      );
    } on LxPlaylistImportException catch (error) {
      if (mounted) {
        showAppToast(context, error.message, type: AppToastType.warning);
      }
    } catch (_) {
      if (mounted) {
        showAppToast(context, '读取洛雪歌单文件失败', type: AppToastType.error);
      }
    } finally {
      if (mounted) {
        setState(() {
          _importingLx = false;
          _lxImportProgress = null;
        });
      }
    }
  }

  Future<void> _renamePlaylist(
    BuildContext context,
    WidgetRef ref,
    LocalPlaylist playlist,
  ) async {
    final name = await showPlaylistNameDialog(
      context,
      title: '重命名歌单',
      actionLabel: '保存',
      initialValue: playlist.name,
    );
    if (name == null || !context.mounted) return;
    try {
      await ref.read(localPlaylistsProvider.notifier).rename(playlist.id, name);
      if (context.mounted) {
        showAppToast(context, '歌单名称已更新', type: AppToastType.success);
      }
    } on PlaylistStoreException catch (error) {
      if (context.mounted) {
        showAppToast(context, error.message, type: AppToastType.warning);
      }
    }
  }

  Future<void> _updatePlaylist(LocalPlaylist playlist) async {
    if (_updatingPlaylistIds.contains(playlist.id)) return;
    setState(() => _updatingPlaylistIds.add(playlist.id));
    try {
      final result = await ref
          .read(onlinePlaylistUpdaterProvider)
          .update(
            playlist: playlist,
            store: ref.read(localPlaylistsProvider.notifier),
          );
      if (!mounted) return;
      showAppToast(
        context,
        onlinePlaylistUpdateMessage(result),
        type: AppToastType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, '更新歌单失败：$error', type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _updatingPlaylistIds.remove(playlist.id));
    }
  }

  Future<void> _deletePlaylist(
    BuildContext context,
    WidgetRef ref,
    LocalPlaylist playlist,
  ) async {
    try {
      final removed = await ref
          .read(localPlaylistsProvider.notifier)
          .delete(playlist.id);
      if (!context.mounted) return;
      if (removed) {
        showAppToast(context, '歌单已删除', type: AppToastType.success);
      } else {
        showAppToast(context, '歌单不存在或已删除', type: AppToastType.warning);
      }
    } catch (error) {
      if (!context.mounted) return;
      showAppToast(context, '删除歌单失败：$error', type: AppToastType.error);
    }
  }
}

String _managementDetailLocation(String playlistId) {
  return Uri(
    path: '/playlists/$playlistId',
    queryParameters: const {'from': 'manage'},
  ).toString();
}

class _PlaylistManagementTile extends StatelessWidget {
  const _PlaylistManagementTile({
    required this.playlist,
    required this.onOpen,
    required this.onRename,
    required this.onUpdate,
    required this.updating,
    required this.onDelete,
  });

  final LocalPlaylist playlist;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback? onUpdate;
  final bool updating;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final importedSource = MusicSource.fromCode(
      playlist.originSourceCode ?? '',
    );
    final sourceLabel = playlist.isOnlineImport ? importedSource.label : '本地';
    return SongRowLayout(
      card: SongRowCard(
        cover: PlaylistCover(
          playlist: playlist,
          size: kSongRowCoverSize,
          radius: kSongRowCoverSize / 2,
          placeholder: Container(
            width: kSongRowCoverSize,
            height: kSongRowCoverSize,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              playlist.isOnlineImport
                  ? Icons.cloud_done_outlined
                  : Icons.music_note_rounded,
              color: scheme.onSecondaryContainer,
              size: 19,
            ),
          ),
        ),
        title: playlist.name,
        subtitle: '${playlist.tracks.length} 首歌曲',
        sourceLabel: sourceLabel,
        onTap: onOpen,
        semanticHint: '轻触打开歌单',
      ),
      trailing: SongRowActionButtons(
        // 对外从左到右为 删除、重命名、更新歌单；参数按从右向左传入。
        actions: [
          if (onUpdate != null)
            SongRowAction(
              tooltip: updating ? '正在更新' : '更新歌单',
              icon: glyph.GlyphIcon(prism_glyphs.AppGlyphs.refresh, size: 18),
              onPressed: updating ? null : onUpdate,
            ),
          SongRowAction(
            tooltip: '重命名',
            icon: glyph.GlyphIcon(prism_glyphs.AppGlyphs.edit, size: 18),
            onPressed: onRename,
          ),
          SongRowAction(
            tooltip: '删除',
            icon: glyph.GlyphIcon(
              MusicActionGlyphs.trash,
              size: 18,
              color: scheme.error,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _EmptyManagement extends StatelessWidget {
  const _EmptyManagement({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        28,
        compact ? 18 : 26,
        28,
        compact ? 28 : ShellBottomArea.contentPadding(context, 108),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(appRectRadius),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.playlist_add_rounded,
              color: scheme.onSecondaryContainer,
              size: 38,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '从第一个歌单开始',
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AppFontSize.title,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '新建空歌单，或从酷我、酷狗、QQ、网易云和咪咕导入公开歌单。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AppFontSize.body,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
