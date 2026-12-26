import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/music_sources/music_source_controller.dart';
import '../../core/music_sources/music_source_metadata_parser.dart';
import '../../core/device/device_profile.dart';
import '../../core/ui/car_display_layout.dart';
import '../../core/ui/content_padding.dart';
import '../../core/ui/discovery_focus.dart';
import '../shell/shell_bottom_area.dart';
import '../shell/widgets/scrolling_page_header.dart';
import 'widgets/settings_action.dart';
import '../../theme/app_typography.dart';

/// 局域网导入：手机扫码后在网页上传音源脚本/音乐文件或粘贴音源链接。
/// 音源（.js 脚本与脚本链接）会直接导入「设置 → 音源管理」，可立即启用。
class LanImportPage extends ConsumerStatefulWidget {
  const LanImportPage({super.key});

  @override
  ConsumerState<LanImportPage> createState() => _LanImportPageState();
}

class _LanImportPageState extends ConsumerState<LanImportPage> {
  HttpServer? _server;
  String? _url;
  final _lines = <String>[];
  var _starting = true;
  String? _error;
  bool _wantsInitialFocus = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (settingsThirdPageFocusRequested) {
      settingsThirdPageFocusRequested = false;
      _wantsInitialFocus = true;
    }
  }

  Future<void> _start() async {
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 8765);
      _server = server;
      final host = await _localIp();
      setState(() {
        _url = 'http://$host:8765';
        _starting = false;
      });
      unawaited(_serve(server));
    } catch (error) {
      setState(() {
        _error = '$error';
        _starting = false;
      });
    }
  }

  Future<String> _localIp() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    for (final i in interfaces) {
      for (final a in i.addresses) {
        if (!a.isLoopback) return a.address;
      }
    }
    return '127.0.0.1';
  }

  Future<void> _serve(HttpServer server) async {
    await for (final request in server) {
      try {
        if (request.method == 'POST' && request.uri.path == '/link') {
          final bytes = await request.fold<List<int>>(
            <int>[],
            (acc, chunk) => acc..addAll(chunk),
          );
          final body = utf8.decode(bytes, allowMalformed: true);
          final links = body
              .split(RegExp(r'[\r\n]+'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toSet();
          // 每条链接下载脚本内容后直接导入音源管理。
          var ok = 0;
          final fails = <String>[];
          for (final link in links) {
            try {
              if (!mounted) break;
              final response = await ref
                  .read(apiClientProvider)
                  .get<String>(
                    link,
                    options: Options(responseType: ResponseType.plain),
                  );
              await ref
                  .read(musicSourceControllerProvider.notifier)
                  .importScript(script: response.data ?? '', origin: link);
              ok++;
            } catch (error) {
              fails.add('$link → $error');
            }
          }
          _push(
            ok == links.length
                ? '已导入 $ok 个音源到音源管理'
                : '导入成功 $ok/${links.length} 个音源'
                      '${fails.isEmpty ? '' : '，失败 ${fails.length} 个'}',
          );
          for (final f in fails.take(3)) {
            _push('失败：$f');
          }
          request.response
            ..statusCode = 200
            ..write(fails.isEmpty ? 'ok $ok' : 'ok $ok，失败 ${fails.length}');
          await request.response.close();
          continue;
        }
        if (request.method == 'POST' && request.uri.path == '/upload') {
          final name = request.uri.queryParameters['name'] ?? 'upload.bin';
          final raw = await request.fold<List<int>>(
            <int>[],
            (acc, chunk) => acc..addAll(chunk),
          );
          if (name.toLowerCase().endsWith('.js')) {
            // 音源脚本：直接导入音源管理，可立即启用。
            try {
              if (raw.length > kMaxMusicSourceScriptBytes) {
                throw const FormatException('音源脚本不能超过 2 MB');
              }
              final script = utf8.decode(raw);
              if (mounted) {
                final record = await ref
                    .read(musicSourceControllerProvider.notifier)
                    .importScript(script: script, origin: '扫码导入：$name');
                _push('已导入音源「${record.name}」到音源管理');
              }
              request.response
                ..statusCode = 200
                ..write('ok');
            } catch (error) {
              _push('音源导入失败：$error');
              request.response
                ..statusCode = 500
                ..write('导入失败 $error');
            }
            await request.response.close();
            continue;
          }
          final dir = Directory('/storage/emulated/0/Download/CyShineImport');
          await dir.create(recursive: true);
          final file = File('${dir.path}/$name');
          await file.writeAsBytes(raw, flush: true);
          _push('已保存 $name');
          request.response
            ..statusCode = 200
            ..write('ok');
          await request.response.close();
          continue;
        }
        request.response
          ..headers.contentType = ContentType.html
          ..write(_page);
        await request.response.close();
      } catch (error) {
        try {
          request.response.statusCode = 500;
          await request.response.close();
        } catch (_) {}
      }
    }
  }

  void _push(String line) {
    if (!mounted) return;
    setState(() {
      _lines.insert(0, line);
      if (_lines.length > 30) _lines.removeLast();
    });
  }

  static const _page = '''
<!doctype html><meta name=viewport content="width=device-width,initial-scale=1">
<title>栖弦·G 导入</title>
<style>body{font-family:system-ui;margin:0;padding:24px;background:#111;color:#eee}
h1{font-size:20px}textarea,input,button{width:100%;box-sizing:border-box;margin:8px 0;padding:12px;border-radius:10px;border:1px solid #333;background:#1c1c1e;color:#eee;font-size:15px}
button{background:#5b6fae;border:0;color:#fff;font-weight:600}</style>
<h1>导入到栖弦·G</h1>
<p>音源脚本(.js)与音源链接会导入「音源管理」；音乐文件存到 下载/CyShineImport</p>
<input id=f type=file multiple><button onclick="up()">上传文件</button>
<textarea id=t rows=5 placeholder="粘贴音源链接，一行一个"></textarea>
<button onclick="send()">提交链接</button>
<script>
async function up(){const fs=document.getElementById('f').files;for(const f of fs){await fetch('/upload?name='+encodeURIComponent(f.name),{method:'POST',body:f});}alert('上传完成');}
async function send(){const v=document.getElementById('t').value;const r=await fetch('/link',{method:'POST',body:v});alert(await r.text());}
</script>''';

  @override
  void dispose() {
    _server?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        key: const PageStorageKey('lan-import-scroll'),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          const SliverToBoxAdapter(child: ScrollHeaderSpacer()),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              contentLeftPadding(context, portrait: 16),
              0,
              contentSidePadding(context, portrait: 16),
              ShellBottomArea.contentPadding(context, 118),
            ),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: CarDisplayLayout.contentConstraints(
                    context,
                    maxWidth: 640,
                  ),
                  child: _buildSettingsLayout(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 与二级设置页（音源管理）同款布局：
  /// - 竖屏 3 列格：第一格「返回上级」，其余留出两行格子高度，二维码、
  ///   局域网链接和提示词显示在第二行格子以下；
  /// - 横屏 4 列格：第一格「返回上级」，二维码占用第 1、2 排 × 第 2、3 列的
  ///   2×2 格块，链接和提示词放在第三行并沿二维码左右中线居中。
  Widget _buildSettingsLayout(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isTv = DeviceKindScope.maybeOf(context) == DeviceKind.tv;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = SettingsGroup.gap;
        final columns = landscape ? landscapeContentColumns : 3;
        final width = constraints.maxWidth;
        final cell = (width - gap * (columns - 1)) / columns;
        final block = cell * 2 + gap;
        final qrSide = landscape ? block : math.min(244.0, width);
        final qrArea = _buildQrArea(context, qrSide);
        final url = _url;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: block,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    width: cell,
                    height: cell,
                    child: SettingsBackTile(
                      autofocus: _wantsInitialFocus || isTv,
                      debugLabel: 'lan-import-back',
                      relayKey: 'lan-import-back',
                    ),
                  ),
                  if (landscape)
                    Positioned(
                      left: cell + gap,
                      top: 0,
                      width: block,
                      height: block,
                      child: qrArea,
                    ),
                ],
              ),
            ),
            if (!landscape) ...[
              const SizedBox(height: 10),
              Center(child: qrArea),
            ],
            if (url != null) ...[
              const SizedBox(height: 10),
              Center(
                child: SelectableText(
                  url,
                  style: TextStyle(
                    fontSize: AppFontSize.title,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  '手机连同一 Wi-Fi，扫码后即可上传音乐文件或粘贴音源链接',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: scheme.outline,
                  ),
                ),
              ),
            ],
            if (_lines.isNotEmpty) ...[
              const SizedBox(height: 20),
              for (final line in _lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    line,
                    style: const TextStyle(fontSize: AppFontSize.body),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildQrArea(BuildContext context, double side) {
    final scheme = Theme.of(context).colorScheme;
    if (_starting) {
      return SizedBox(
        width: side,
        height: side,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return SizedBox(
        width: side,
        height: side,
        child: Center(
          child: Text(
            '启动失败：$_error',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.error),
          ),
        ),
      );
    }
    final url = _url;
    if (url == null) return SizedBox(width: side, height: side);
    const padding = 12.0;
    return Container(
      width: side,
      height: side,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(color: Colors.white),
      child: QrImageView(data: url, size: math.max(0, side - padding * 2)),
    );
  }
}
