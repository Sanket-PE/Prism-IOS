import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/curated_playlists.dart';
import 'package:prism_music/domain/entities/entities.dart';
import 'package:prism_music/presentation/widgets/home/home_mood_filter_bar.dart';
import 'package:prism_music/presentation/widgets/home/home_mood_matcher.dart';

CuratedPlaylist _playlist(String id, String name, {String? seasonalTag}) =>
    CuratedPlaylist(
      id: id,
      name: name,
      playlistId: id,
      category: 'Mood',
      gradient: const [Color(0xFF111111), Color(0xFF222222)],
      icon: Icons.music_note_rounded,
      seasonalTag: seasonalTag,
    );

Song _song(String id, String title, {String artist = 'Artist', String? album}) =>
    Song(
      id: id,
      title: title,
      artist: artist,
      album: album,
      duration: const Duration(seconds: 180),
      thumbnails: const Thumbnails(),
    );

void main() {
  group('filterCuratedPlaylistsByMood', () {
    final playlists = [
      _playlist('1', 'Deep Focus Study'),
      _playlist('2', 'Morning Coffee Chill'),
      _playlist('3', 'Gym Workout Hits'),
      _playlist('4', 'High Energy Party'),
      _playlist('5', 'Calm Evening Ragas'),
      _playlist('6', 'Night Drive Synthwave'),
    ];

    test('returns all playlists for HomeMoodFilter.all', () {
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.all),
        hasLength(6),
      );
    });

    test('matches focus, chill, workout, energy, relax, commute', () {
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.focus)
            .map((p) => p.id),
        ['1'],
      );
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.chill)
            .map((p) => p.id),
        ['2'],
      );
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.workout)
            .map((p) => p.id),
        ['3', '4'],
      );
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.energy)
            .map((p) => p.id),
        ['3', '4'],
      );
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.relax)
            .map((p) => p.id),
        ['5'],
      );
      expect(
        filterCuratedPlaylistsByMood(playlists, HomeMoodFilter.commute)
            .map((p) => p.id),
        ['6'],
      );
    });

    test('falls back to full list when no playlist matches', () {
      final unrelated = [_playlist('u1', 'Classical Essentials')];
      expect(
        filterCuratedPlaylistsByMood(unrelated, HomeMoodFilter.workout),
        equals(unrelated),
      );
    });
  });

  group('filterSongsByMood', () {
    final songs = [
      _song('s1', 'Deep Focus Study'),
      _song('s2', 'Sunday Acoustic'),
      _song('s3', 'Workout Anthem'),
      _song('s4', 'Club Bass Remix'),
      _song('s5', 'Sleep Piano'),
      _song('s6', 'Midnight Drive'),
    ];

    test('matches focus, chill, workout, energy, relax, commute', () {
      expect(
        filterSongsByMood(songs, HomeMoodFilter.focus).map((s) => s.id),
        ['s1'],
      );
      expect(
        filterSongsByMood(songs, HomeMoodFilter.chill).map((s) => s.id),
        ['s2'],
      );
      expect(
        filterSongsByMood(songs, HomeMoodFilter.workout).map((s) => s.id),
        ['s3', 's4'],
      );
      expect(
        filterSongsByMood(songs, HomeMoodFilter.energy).map((s) => s.id),
        ['s4'],
      );
      expect(
        filterSongsByMood(songs, HomeMoodFilter.relax).map((s) => s.id),
        ['s5'],
      );
      expect(
        filterSongsByMood(songs, HomeMoodFilter.commute).map((s) => s.id),
        ['s6'],
      );
    });

    test('falls back to full list when no song matches', () {
      final unrelated = [_song('u1', 'Symphony No. 5')];
      expect(
        filterSongsByMood(unrelated, HomeMoodFilter.commute),
        equals(unrelated),
      );
    });
  });
}
