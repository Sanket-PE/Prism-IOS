import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart' show Either;
import '../../core/error/failures.dart';
import '../../core/utils/cancellation_token.dart';
import '../entities/entities.dart';

/// Abstract repository for music operations
/// This defines the contract for fetching music from multiple sources
/// (YouTube Music, Spotify metadata, local storage)
abstract class MusicRepository {
  // ============ SEARCH OPERATIONS ============
  
  /// Search for songs across all available sources
  /// Uses YouTube Music for audio, enhanced with Spotify metadata when available
  Future<Either<Failure, List<Song>>> searchSongs(
    String query, {
    int limit = 20,
    String? filter,
    int offset = 0,
  });

  /// Search for artists
  Future<Either<Failure, List<Artist>>> searchArtists(
    String query, {
    int limit = 20,
    int offset = 0,
  });

  /// Search for albums
  Future<Either<Failure, List<Album>>> searchAlbums(
    String query, {
    int limit = 20,
    int offset = 0,
  });

  /// Search for playlists
  Future<Either<Failure, List<Playlist>>> searchPlaylists(
    String query, {
    int limit = 20,
    int offset = 0,
  });

  /// Universal search - returns all types
  Future<Either<Failure, SearchResults>> searchAll(
    String query, {
    int limit = 10,
    int offset = 0,
  });

  // ============ STREAM OPERATIONS ============

  /// Get multiple stream options for a song (for quality selection)
  Future<Either<Failure, List<StreamInfo>>> getAvailableStreams(String videoId);

  // ============ CONTENT FETCHING ============

  /// Get song details by ID
  Future<Either<Failure, Song>> getSongDetails(String songId);

  /// Get artist details with their top songs
  Future<Either<Failure, ArtistDetails>> getArtistDetails(String artistId);

  /// Get album details with all tracks
  Future<Either<Failure, Album>> getAlbumDetails(String albumId);

  /// Get playlist details with all tracks
  Future<Either<Failure, Playlist>> getPlaylistDetails(
    String playlistId, {
    int page = 1,
  });

  // ============ RECOMMENDATIONS ============

  /// Get recommendations based on a song (YouTube's "Watch Next")
  Future<Either<Failure, List<Song>>> getRelatedSongs(
    String songId, {
    int limit = 20,
  });

  /// Get song suggestions from JioSaavn based on a song ID
  Future<Either<Failure, List<Song>>> getJioSaavnSuggestions(
    String songId, {
    int limit = 10,
  });

  /// Get personalized recommendations based on listening history
  /// Uses local listening history + hybrid algorithm
  Future<Either<Failure, List<Song>>> getRecommendations({
    int limit = 20,
  });

  /// Get "Fans Also Like" for an artist (from Spotify)
  Future<Either<Failure, List<Artist>>> getSimilarArtists(
    String artistId, {
    int limit = 10,
  });

  // ============ CHARTS & TRENDING ============

  /// Get Spotify Top 50 Global chart
  Future<Either<Failure, Chart>> getSpotifyTopChart({
    String region = 'global',
  });

  /// Get YouTube Music Top 100 chart
  Future<Either<Failure, Chart>> getYouTubeMusicChart({
    String region = 'global',
  });

  /// Get trending music
  Future<Either<Failure, List<Song>>> getTrending({
    String region = 'US',
    int limit = 50,
  });

  /// Get new releases
  Future<Either<Failure, List<Album>>> getNewReleases({
    int limit = 20,
  });

  // ============ PLAYLIST IMPORT ============

  /// Import a Spotify playlist by URL
  /// Converts Spotify tracks to playable streams using ISRC search, clean metadata
  /// matching, and MatchConfidenceEngine verification.
  /// [onProgress] reports (progress 0.0–1.0, currentTrack, totalTracks).
  /// [cancelToken] can be used to abort a long import cooperatively.
  Future<Either<Failure, ImportPlaylistResult>> importSpotifyPlaylist(
    String playlistUrl, {
    void Function(double progress, int current, int total)? onProgress,
    ImportCancellationToken? cancelToken,
  });

  /// Import an Apple Music playlist by URL
  /// Converts Apple Music tracks to playable streams using ISRC search, clean metadata
  /// matching, and MatchConfidenceEngine verification.
  /// [onProgress] reports (progress 0.0–1.0, currentTrack, totalTracks).
  /// [cancelToken] can be used to abort a long import cooperatively.
  Future<Either<Failure, ImportPlaylistResult>> importAppleMusicPlaylist(
    String playlistUrl, {
    void Function(double progress, int current, int total)? onProgress,
    ImportCancellationToken? cancelToken,
  });

  /// Import a YouTube playlist by URL
  Future<Either<Failure, Playlist>> importYouTubePlaylist(String playlistUrl);

  // ============ LYRICS ============

  /// Get lyrics for a song. Set [forceRefresh] to bypass the local cache.
  /// When [preferredProviderId] is specified, requests that provider specifically.
  Future<Either<Failure, Lyrics>> getLyrics(
    String songTitle,
    String artistName, {
    Duration? duration,
    bool forceRefresh = false,
    String? preferredProviderId,
    String? songId,
  });

  /// Retrieve available lyrics sources and their status for a song.
  Future<Either<Failure, List<LyricsSourceDescriptor>>> getAvailableLyricsSources(
    String songTitle,
    String artistName, {
    Duration? duration,
    String? songId,
  });

  /// Save user-corrected or custom lyrics locally.
  Future<void> saveCustomLyrics(
    String songId,
    String songTitle,
    String artistName, {
    String? plainLyrics,
    String? syncedLrc,
  });

  /// Clear user-corrected lyrics for a song and restore provider lyrics.
  Future<void> clearCustomLyrics(
    String songId,
    String songTitle,
    String artistName,
  );

  // ============ HELPER METHODS ============

  /// Convert a Spotify track to YouTube video ID
  Future<Either<Failure, String>> spotifyToYouTubeId(
    String trackTitle,
    String artistName,
  );
}

/// Search results containing all types
class SearchResults extends Equatable {
  final List<Song> songs;
  final List<Artist> artists;
  final List<Album> albums;
  final List<Playlist> playlists;

  const SearchResults({
    this.songs = const [],
    this.artists = const [],
    this.albums = const [],
    this.playlists = const [],
  });

  bool get isEmpty =>
      songs.isEmpty && artists.isEmpty && albums.isEmpty && playlists.isEmpty;

  SearchResults copyWith({
    List<Song>? songs,
    List<Artist>? artists,
    List<Album>? albums,
    List<Playlist>? playlists,
  }) {
    return SearchResults(
      songs: songs ?? this.songs,
      artists: artists ?? this.artists,
      albums: albums ?? this.albums,
      playlists: playlists ?? this.playlists,
    );
  }

  @override
  List<Object?> get props => [songs, artists, albums, playlists];
}

/// Extended artist details with songs and albums
class ArtistDetails {
  final Artist artist;
  final List<Song> topSongs;
  final List<Album> albums;
  final List<Song>? singles;

  const ArtistDetails({
    required this.artist,
    this.topSongs = const [],
    this.albums = const [],
    this.singles,
  });
}
