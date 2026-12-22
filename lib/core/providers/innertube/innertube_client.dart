import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../utils/link_validation.dart';

/// Client persona context for InnerTube player requests.
enum InnerTubeClientContext {
  androidVr(
    clientId: 28,
    clientName: 'ANDROID_VR',
    clientVersion: '1.61.48',
    userAgent:
        'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12L; Quest 3 Build/SQ3A.220605.009.A1) gzip',
    isMobile: true,
    extraClientFields: {
      'deviceMake': 'Oculus',
      'deviceModel': 'Quest 3',
      'osName': 'Android',
      'osVersion': '12L',
      'androidSdkVersion': 32,
    },
  ),
  android(
    clientId: 3,
    clientName: 'ANDROID',
    clientVersion: '20.10.38',
    userAgent:
        'com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip',
    isMobile: true,
    extraClientFields: {
      'androidSdkVersion': 34,
    },
  ),
  ios(
    clientId: 5,
    clientName: 'IOS',
    clientVersion: '20.10.4',
    userAgent:
        'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_2_1 like Mac OS X)',
    isMobile: true,
    extraClientFields: {
      'deviceMake': 'Apple',
      'deviceModel': 'iPhone16,2',
      'osName': 'iOS',
      'osVersion': '18.2.1.22C161',
    },
  ),
  webRemix(
    clientId: 67,
    clientName: 'WEB_REMIX',
    clientVersion: '1.20260101.01.00',
    userAgent:
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  ),
  visionOS(
    clientId: 5,
    clientName: 'APPLE_VISION_PRO',
    clientVersion: '1.0.0',
    userAgent: 'Mozilla/5.0 (VisionOS; Mobile/21N307) AppleWebKit/605.1.15',
  ),
  tvSamsung(
    clientId: 7,
    clientName: 'TV_SAMSUNG',
    clientVersion: '2.1.2',
    userAgent: 'Mozilla/5.0 (SMART-TV; Linux; Tizen 5.0) AppleWebKit/538.1',
  );

  final int clientId;
  final String clientName;
  final String clientVersion;
  final String userAgent;
  final bool isMobile;
  final Map<String, Object> extraClientFields;

  const InnerTubeClientContext({
    required this.clientId,
    required this.clientName,
    required this.clientVersion,
    required this.userAgent,
    this.isMobile = false,
    this.extraClientFields = const {},
  });

  /// HTTP headers matching this InnerTube client for downstream media range requests.
  Map<String, String> get playbackHeaders => {'User-Agent': userAgent};
}

/// Extracted audio format from InnerTube response.
class InnerTubeAudioFormat {
  final int itag;
  final String url;
  final String mimeType;
  final int bitrate;
  final int? contentLength;
  final String? audioQuality;
  final int? sampleRate;
  final int? audioChannels;
  final String clientContextName;

  const InnerTubeAudioFormat({
    required this.itag,
    required this.url,
    required this.mimeType,
    required this.bitrate,
    this.contentLength,
    this.audioQuality,
    this.sampleRate,
    this.audioChannels,
    required this.clientContextName,
  });

  bool get isAudioOnly => mimeType.startsWith('audio/');
  int get bitrateKbps => (bitrate / 1000).round();
}

/// Pure clean-room InnerTube client that queries YouTube's player API across
/// multiple client contexts without external scraping binaries.
class InnerTubeClient {
  static const String _playerEndpoint =
      'https://www.youtube.com/youtubei/v1/player';

  final http.Client _httpClient;
  final bool _ownsClient;

  InnerTubeClient({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  /// Requests playback stream formats for a video ID using specified [context].
  Future<List<InnerTubeAudioFormat>> fetchAudioFormats(
    String videoId, {
    InnerTubeClientContext context = InnerTubeClientContext.android,
    Duration timeout = const Duration(milliseconds: 3500),
  }) async {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty || cleanId.contains(RegExp(r'[\s/?#\\]'))) {
      return const [];
    }

    final payload = <String, dynamic>{
      'context': {
        'client': {
          'clientName': context.clientName,
          'clientVersion': context.clientVersion,
          'hl': 'en',
          'gl': 'US',
          ...context.extraClientFields,
        },
      },
      'videoId': cleanId,
      'contentCheckOk': true,
      'racyCheckOk': true,
      if (!context.isMobile)
        'playbackContext': {
          'contentPlaybackContext': {
            'html5Preference': 'HTML5_PREF_WANTS',
            'signatureTimestamp': 19800,
          },
        },
    };

    final uri = Uri.parse(_playerEndpoint);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'User-Agent': context.userAgent,
      'X-YouTube-Client-Name': '${context.clientId}',
      'X-YouTube-Client-Version': context.clientVersion,
      if (!context.isMobile) ...{
        'Origin': 'https://www.youtube.com',
        'Referer': 'https://www.youtube.com/',
      },
    };

    final response = await _httpClient
        .post(
          uri,
          headers: headers,
          body: json.encode(payload),
        )
        .timeout(timeout);

    if (response.statusCode != 200) {
      throw Exception(
        'InnerTube request failed with status ${response.statusCode} for context ${context.clientName}',
      );
    }

    final decoded = json.decode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('InnerTube returned unexpected payload type');
    }
    final streamingData = decoded['streamingData'];
    if (streamingData is! Map<String, dynamic>) {
      final playability = decoded['playabilityStatus'];
      final status = playability is Map ? playability['status']?.toString() : null;
      final reason = playability is Map ? playability['reason']?.toString() : null;
      throw Exception('InnerTube streamingData unavailable: $status ($reason)');
    }

    final adaptiveFormats =
        (streamingData['adaptiveFormats'] as List?)
            ?.whereType<Map<String, dynamic>>() ??
        const <Map<String, dynamic>>[];

    final results = <InnerTubeAudioFormat>[];
    for (final fmt in adaptiveFormats) {
      final mime = fmt['mimeType']?.toString() ?? '';
      if (!mime.startsWith('audio/')) continue;

      final url = fmt['url']?.toString();
      if (url == null || url.isEmpty || !isSafePublicHttpsUrl(url)) {
        // Formats requiring JS signature deciphering or unsafe URLs are skipped.
        continue;
      }

      final itag = (fmt['itag'] as num?)?.toInt() ?? 0;
      final bitrate = (fmt['bitrate'] as num?)?.toInt() ?? 0;
      final contentLength = int.tryParse(fmt['contentLength']?.toString() ?? '');
      final audioQuality = fmt['audioQuality']?.toString();
      final sampleRate = int.tryParse(fmt['audioSampleRate']?.toString() ?? '');
      final channels = (fmt['audioChannels'] as num?)?.toInt();

      results.add(
        InnerTubeAudioFormat(
          itag: itag,
          url: url,
          mimeType: mime,
          bitrate: bitrate,
          contentLength: contentLength,
          audioQuality: audioQuality,
          sampleRate: sampleRate,
          audioChannels: channels,
          clientContextName: context.clientName,
        ),
      );
    }

    // Sort by bitrate descending (highest quality first)
    results.sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return results;
  }
}
