import 'enums.dart';

class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.source,
    this.coverUrl,
    this.creator,
    this.description,
    this.trackCount,
    this.playCount,
  });

  final String id;
  final String name;
  final MusicSource source;
  final String? coverUrl;
  final String? creator;
  final String? description;
  final int? trackCount;
  final int? playCount;

  String get key => '${source.code}:$id';

  PlaylistSummary copyWith({
    String? name,
    String? coverUrl,
    String? creator,
    String? description,
    int? trackCount,
    int? playCount,
  }) => PlaylistSummary(
    id: id,
    name: name ?? this.name,
    source: source,
    coverUrl: coverUrl ?? this.coverUrl,
    creator: creator ?? this.creator,
    description: description ?? this.description,
    trackCount: trackCount ?? this.trackCount,
    playCount: playCount ?? this.playCount,
  );
}
