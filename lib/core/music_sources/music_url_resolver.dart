import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import '../models/music_info.dart';
import '../models/music_url.dart';
import '../services/app_logger.dart';
import 'music_source_controller.dart';
import 'music_source_models.dart';
import 'music_source_runtime.dart';
import 'music_source_store.dart';

typedef MusicSourceUrlConsumer<T> =
    Future<T> Function(MusicSourceRecord source, MusicUrl url);

abstract interface class MusicUrlResolver {
  Future<MusicUrl> resolve({
    required MusicInfo music,
    required Quality quality,
  });

  Future<Quality> highestQualityFor(MusicInfo music);

  /// 提前把某一首的可用地址解析好（「主动加载下一首」用）。
  Future<void> warm({required MusicInfo music, required Quality quality});

  Future<MusicSourceFallbackResult<T>> useFirstAvailable<T>({
    required MusicInfo music,
    required Quality quality,
    required MusicSourceUrlConsumer<T> use,
    Set<String> excludedSourceIds = const <String>{},
    bool Function()? isCancelled,
    bool Function(Object error)? shouldFallbackOnConsumerError,
  });
}

class LocalMusicUrlResolver implements MusicUrlResolver {
  const LocalMusicUrlResolver(this._ref);

  final Ref _ref;

  @override
  Future<MusicUrl> resolve({
    required MusicInfo music,
    required Quality quality,
  }) async {
    final result = await useFirstAvailable<MusicUrl>(
      music: music,
      quality: quality,
      use: (_, url) async => url,
    );
    return result.value;
  }

  @override
  Future<Quality> highestQualityFor(MusicInfo music) async {
    final sourceState = await _ref.read(musicSourceControllerProvider.future);
    final enabled = sourceState.enabledRecords;
    if (enabled.isEmpty) {
      throw const MusicSourceRuntimeException('请先在设置中导入并启用音源');
    }
    final candidates = sourceState.enabledFor(music.source);
    if (candidates.isEmpty) {
      throw MusicSourceRuntimeException('已启用的音源均不支持${music.source.label}');
    }
    return highestMusicSourceQuality(
      sourceQualities: candidates.expand(
        (source) => source.qualitiesFor(music.source),
      ),
      trackQualities: music.sortedQualities.map((item) => item.type),
    );
  }

  @override
  Future<void> warm({
    required MusicInfo music,
    required Quality quality,
  }) async {
    final cache = _ref.read(musicUrlPrefetchCacheProvider);
    final key = musicUrlPrefetchKey(music, quality);
    if (cache.lookup(key) != null) return;
    try {
      await useFirstAvailable<MusicUrl>(
        music: music,
        quality: quality,
        use: (source, url) async {
          cache.put(key, source, url);
          unawaited(warmUpRemoteUrl(url.url));
          return url;
        },
      );
    } catch (_) {
      // 预载失败不影响当前播放。
    }
  }

  @override
  Future<MusicSourceFallbackResult<T>> useFirstAvailable<T>({
    required MusicInfo music,
    required Quality quality,
    required MusicSourceUrlConsumer<T> use,
    Set<String> excludedSourceIds = const <String>{},
    bool Function()? isCancelled,
    bool Function(Object error)? shouldFallbackOnConsumerError,
  }) async {
    final cache = _ref.read(musicUrlPrefetchCacheProvider);
    final cacheKey = musicUrlPrefetchKey(music, quality);
    final preloaded = cache.lookup(cacheKey);
    if (preloaded != null) {
      try {
        final value = await use(preloaded.source, preloaded.url);
        if (isCancelled?.call() ?? false) {
          throw const MusicSourceFallbackCancelledException();
        }
        return MusicSourceFallbackResult(
          source: preloaded.source,
          value: value,
          attemptedSourceIds: [preloaded.source.id],
        );
      } on MusicSourceFallbackCancelledException {
        rethrow;
      } catch (_) {
        // 预解析的地址可能已过期，丢掉后按正常流程重新解析。
        cache.remove(cacheKey);
      }
    }
    final sourceState = await _ref.read(musicSourceControllerProvider.future);
    if (sourceState.enabledRecords.isEmpty) {
      throw const MusicSourceRuntimeException('请先在设置中导入并启用音源');
    }
    final supported = sourceState.enabledFor(music.source);
    if (supported.isEmpty) {
      throw MusicSourceRuntimeException('已启用的音源均不支持${music.source.label}');
    }
    final sources = supported;

    final failures = <MusicSourceAttemptFailure>[];
    final qualityCandidates = musicSourceQualityFallbacks(
      requested: quality,
      sourceQualities: sources.expand(
        (source) => source.qualitiesFor(music.source),
      ),
    );
    final scripts = <String, String>{};
    for (final resolvedQuality in qualityCandidates) {
      final attemptedSourceIds = <String>[];
      for (final source in sources) {
        // A late playback failure excludes this source only at the quality
        // that just failed. The same source must remain eligible after the
        // resolver downgrades to the next quality.
        if (resolvedQuality == quality &&
            excludedSourceIds.contains(source.id)) {
          continue;
        }
        final sourceQualities = source.qualitiesFor(music.source);
        final supportsQuality = sourceQualities.isEmpty
            ? resolvedQuality == quality
            : sourceQualities.contains(resolvedQuality);
        if (!supportsQuality) continue;
        if (isCancelled?.call() ?? false) {
          throw const MusicSourceFallbackCancelledException();
        }
        attemptedSourceIds.add(source.id);
        var consumerStarted = false;
        try {
          var script = scripts[source.id];
          if (script == null) {
            script = await _ref
                .read(musicSourceStoreProvider)
                .readScript(source.id);
            scripts[source.id] = script;
          }
          final url = await _ref
              .read(musicSourceRuntimeProvider)
              .resolveWithSource(
                record: source,
                script: script,
                music: music,
                quality: resolvedQuality,
              );
          if (isCancelled?.call() ?? false) {
            throw const MusicSourceFallbackCancelledException();
          }
          consumerStarted = true;
          final value = await use(source, url);
          if (isCancelled?.call() ?? false) {
            throw const MusicSourceFallbackCancelledException();
          }
          return MusicSourceFallbackResult(
            source: source,
            value: value,
            attemptedSourceIds: List.unmodifiable(attemptedSourceIds),
          );
        } on MusicSourceFallbackCancelledException {
          rethrow;
        } catch (error, stackTrace) {
          if (consumerStarted &&
              shouldFallbackOnConsumerError != null &&
              !shouldFallbackOnConsumerError(error)) {
            rethrow;
          }
          failures.add(
            MusicSourceAttemptFailure(
              source: source,
              quality: resolvedQuality,
              error: error,
            ),
          );
          await AppLogger.write(
            'music-source',
            'fallback failed source=${source.name} '
                'quality=${resolvedQuality.code} song=${music.name}: $error\n'
                '$stackTrace',
          );
          if (isCancelled?.call() ?? false) {
            throw const MusicSourceFallbackCancelledException();
          }
        }
      }
    }
    throw MusicSourceFallbackException(failures);
  }
}

class MusicSourceFallbackResult<T> {
  const MusicSourceFallbackResult({
    required this.source,
    required this.value,
    this.attemptedSourceIds = const [],
  });

  final MusicSourceRecord source;
  final T value;
  final List<String> attemptedSourceIds;
}

class MusicSourceAttemptFailure {
  const MusicSourceAttemptFailure({
    required this.source,
    required this.error,
    this.quality,
  });

  final MusicSourceRecord source;
  final Object error;
  final Quality? quality;
}

class MusicSourceFallbackException implements Exception {
  const MusicSourceFallbackException(this.failures);

  final List<MusicSourceAttemptFailure> failures;

  @override
  String toString() {
    if (failures.isEmpty) return '所有已启用音源均无法播放这首歌';
    final last = failures.last;
    final quality = last.quality;
    final suffix = quality == null ? '' : ' ${quality.code}';
    return '所有已启用音源均无法播放这首歌（已尝试 ${failures.length} 次）：'
        '${last.source.name}$suffix：${last.error}';
  }
}

class MusicSourceFallbackCancelledException implements Exception {
  const MusicSourceFallbackCancelledException();
}

Quality chooseMusicSourceQuality({
  required Quality requested,
  required Iterable<Quality> sourceQualities,
  required Iterable<Quality> trackQualities,
}) {
  final rankedSupported = rankMusicSourceQualities(sourceQualities);
  if (rankedSupported.isEmpty) return requested;
  final supported = rankedSupported.toSet();

  // The active source is the authority for requests it explicitly supports.
  // Search metadata is often incomplete and must not silently downgrade one.
  if (supported.contains(requested)) return requested;

  final available = trackQualities.toSet();
  final candidates = [
    for (final quality in rankedSupported)
      if (available.isEmpty || available.contains(quality)) quality,
  ];
  if (candidates.isEmpty) {
    throw const MusicSourceRuntimeException('歌曲与音源没有可用的共同音质');
  }
  final requestedRank = kQualityRank.indexOf(requested);
  for (final quality in candidates) {
    if (kQualityRank.indexOf(quality) >= requestedRank) return quality;
  }
  return candidates.first;
}

List<Quality> musicSourceQualityFallbacks({
  required Quality requested,
  required Iterable<Quality> sourceQualities,
}) {
  final supported = sourceQualities.toSet();
  final requestedRank = kQualityRank.indexOf(requested);
  return List<Quality>.unmodifiable([
    requested,
    for (var index = requestedRank + 1; index < kQualityRank.length; index++)
      if (supported.contains(kQualityRank[index])) kQualityRank[index],
  ]);
}

Quality highestMusicSourceQuality({
  required Iterable<Quality> sourceQualities,
  required Iterable<Quality> trackQualities,
}) {
  final rankedSource = rankMusicSourceQualities(sourceQualities);
  if (rankedSource.isNotEmpty) return rankedSource.first;

  final rankedTrack = rankMusicSourceQualities(trackQualities);
  return rankedTrack.isEmpty ? Quality.k128 : rankedTrack.first;
}

List<Quality> rankMusicSourceQualities(Iterable<Quality> qualities) {
  final values = qualities.toSet();
  return [
    for (final quality in kQualityRank)
      if (values.contains(quality)) quality,
  ];
}

final musicUrlResolverProvider = Provider<MusicUrlResolver>(
  LocalMusicUrlResolver.new,
);

MusicUrlResolver readMusicUrlResolverForTrack(Ref ref, MusicSource source) {
  return ref.read(musicUrlResolverProvider);
}

/// 预解析结果的有效期：地址带签名，放久了会失效。
const Duration musicUrlPrefetchTtl = Duration(minutes: 6);

String musicUrlPrefetchKey(MusicInfo music, Quality quality) =>
    '${music.source.code}:${music.id}:${quality.code}';

class PrefetchedMusicUrl {
  const PrefetchedMusicUrl(this.source, this.url, this.createdAt);

  final MusicSourceRecord source;
  final MusicUrl url;
  final DateTime createdAt;
}

/// 「主动加载下一首」用的预解析地址缓存，命中后切歌可以跳过音源脚本解析。
class MusicUrlPrefetchCache {
  final Map<String, PrefetchedMusicUrl> _entries =
      <String, PrefetchedMusicUrl>{};

  PrefetchedMusicUrl? lookup(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.createdAt) > musicUrlPrefetchTtl) {
      _entries.remove(key);
      return null;
    }
    return entry;
  }

  void put(String key, MusicSourceRecord source, MusicUrl url) {
    if (url.url.trim().isEmpty) return;
    _entries[key] = PrefetchedMusicUrl(source, url, DateTime.now());
    if (_entries.length > 12) {
      _entries.remove(_entries.keys.first);
    }
  }

  void remove(String key) => _entries.remove(key);
}

final musicUrlPrefetchCacheProvider = Provider<MusicUrlPrefetchCache>(
  (ref) => MusicUrlPrefetchCache(),
);

/// 只读一小段把 DNS/TLS 和 CDN 节点预热，真正的缓冲交给播放器。
Future<void> warmUpRemoteUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) return;
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..autoUncompress = true;
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-131071');
    final response = await request.close();
    var received = 0;
    await for (final chunk in response) {
      received += chunk.length;
      if (received >= 131072) break;
    }
  } catch (_) {
    // 预热失败无副作用。
  } finally {
    client.close(force: true);
  }
}
