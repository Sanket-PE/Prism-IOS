import '../../../core/services/curated_playlists.dart';
import '../../../domain/entities/song.dart';
import 'home_mood_filter_bar.dart';

/// Filters [playlists] by [mood], falling back to the full list when no
/// playlist matches.
List<CuratedPlaylist> filterCuratedPlaylistsByMood(
  List<CuratedPlaylist> playlists,
  HomeMoodFilter mood,
) {
  if (mood == HomeMoodFilter.all) {
    return playlists;
  }
  final term = mood.name.toLowerCase();
  final matches = playlists.where((p) {
    final name = p.name.toLowerCase();
    final cat = p.category.toLowerCase();
    final tag = p.seasonalTag?.toLowerCase() ?? '';
    if (term == 'focus') {
      return name.contains('focus') ||
          name.contains('study') ||
          name.contains('lo-fi') ||
          tag.contains('lofi') ||
          tag.contains('lo-fi');
    }
    if (term == 'chill') {
      return name.contains('chill') ||
          name.contains('coffee') ||
          name.contains('relax') ||
          tag.contains('autumn');
    }
    if (term == 'workout') {
      return name.contains('workout') ||
          name.contains('dance') ||
          name.contains('party') ||
          name.contains('hitlist');
    }
    if (term == 'energy') {
      return name.contains('energy') ||
          name.contains('hit') ||
          name.contains('trending') ||
          name.contains('hotlist');
    }
    if (term == 'relax') {
      return name.contains('relax') ||
          name.contains('ragas') ||
          name.contains('calm') ||
          name.contains('lo-fi');
    }
    if (term == 'commute') {
      return name.contains('drive') ||
          name.contains('commute') ||
          name.contains('synthwave');
    }
    return name.contains(term) || cat.contains(term);
  }).toList();
  return matches.isNotEmpty ? matches : playlists;
}

/// Filters [songs] by [mood], falling back to the full list when no song
/// matches.
List<Song> filterSongsByMood(List<Song> songs, HomeMoodFilter mood) {
  if (mood == HomeMoodFilter.all) {
    return songs;
  }
  final term = mood.name.toLowerCase();
  final filtered = songs.where((song) {
    final title = song.title.toLowerCase();
    final artist = song.artist.toLowerCase();
    final album = song.album?.toLowerCase() ?? '';
    if (term == 'focus') {
      return title.contains('focus') ||
          title.contains('chill') ||
          title.contains('lofi') ||
          artist.contains('lo-fi');
    }
    if (term == 'chill') {
      return title.contains('chill') ||
          title.contains('slow') ||
          title.contains('acoustic') ||
          album.contains('chill');
    }
    if (term == 'workout') {
      return title.contains('workout') ||
          title.contains('beat') ||
          title.contains('remix') ||
          title.contains('dance');
    }
    if (term == 'energy') {
      return title.contains('remix') ||
          title.contains('party') ||
          title.contains('bass') ||
          title.contains('club');
    }
    if (term == 'relax') {
      return title.contains('relax') ||
          title.contains('sleep') ||
          title.contains('piano') ||
          title.contains('calm');
    }
    if (term == 'commute') {
      return title.contains('drive') ||
          title.contains('road') ||
          title.contains('trip');
    }
    return false;
  }).toList();
  return filtered.isNotEmpty ? filtered : songs;
}
