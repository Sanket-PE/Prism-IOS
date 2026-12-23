import 'audio_stream_resolver.dart';

/// Order in which sources are tried for a song: YouTube first, JioSaavn as the
/// backup, and the public YouTube relays last because they are often down.
const List<String> _youtubeFirstOrder = [
  'youtube_explode',
  'innertube_ladder',
  'jiosaavn',
  'piped',
  'invidious',
];

/// Returns [resolvers] sorted YouTube first. Unknown resolvers go last, in
/// their original order.
List<AudioStreamResolver> youtubeFirst(List<AudioStreamResolver> resolvers) => [
      for (final name in _youtubeFirstOrder)
        ...resolvers.where((r) => r.resolverName == name),
      ...resolvers.where((r) => !_youtubeFirstOrder.contains(r.resolverName)),
    ];
