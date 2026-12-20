enum SearchCategory {
  songs('歌曲'),
  artists('艺人'),
  playlists('歌单'),
  albums('专辑');

  const SearchCategory(this.label);
  final String label;
}
