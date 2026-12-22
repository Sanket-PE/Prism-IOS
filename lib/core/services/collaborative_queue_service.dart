import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../domain/entities/song.dart';
import '../../domain/repositories/music_repository.dart';
import '../utils/link_validation.dart';
import '../utils/logger.dart';

/// Represents a song submission by a party guest.
class PartyActivityEntry {
  final String guestName;
  final String songTitle;
  final String artist;
  final DateTime timestamp;

  const PartyActivityEntry({
    required this.guestName,
    required this.songTitle,
    required this.artist,
    required this.timestamp,
  });
}

/// Service that spins up an embedded local HTTP server, enabling anyone on the
/// same Wi-Fi / local network to search and queue tracks to Prism Music via a
/// responsive web interface or JSON API.
class CollaborativeQueueService {
  CollaborativeQueueService._();
  static final CollaborativeQueueService instance = CollaborativeQueueService._();

  HttpServer? _server;
  String? _localIp;
  int _port = 8088;
  String _pin = 'PR7K';
  MusicRepository? _musicRepository;
  void Function(Song song, String guestName)? _onSongQueued;
  Song? Function()? _nowPlayingProvider;
  List<Song> Function()? _queueProvider;

  final List<PartyActivityEntry> _activityLog = [];
  final StreamController<List<PartyActivityEntry>> _activityController =
      StreamController<List<PartyActivityEntry>>.broadcast();

  final Map<String, List<DateTime>> _failedAttemptsByIp = {};
  final Map<String, List<DateTime>> _searchRequestsByIp = {};
  final Map<String, List<DateTime>> _queueAddsByIp = {};
  final LinkedHashMap<String, Song> _searchCache = LinkedHashMap();

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  bool _constantTimeEquals(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ab.length != bb.length) return false;
    var diff = 0;
    for (var i = 0; i < ab.length; i++) {
      diff |= ab[i] ^ bb[i];
    }
    return diff == 0;
  }

  bool _isAllowedClientIp(String ip) {
    return ip == '127.0.0.1' || ip == '::1' || isPrivateLanIpv4(ip);
  }

  bool _isWindowExceeded(
    Map<String, List<DateTime>> store,
    String ip,
    int maxPerMinute,
  ) {
    final now = DateTime.now();
    final attempts = store[ip];
    if (attempts == null) return false;
    attempts.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    return attempts.length >= maxPerMinute;
  }

  void _recordWindowEvent(Map<String, List<DateTime>> store, String ip) {
    final now = DateTime.now();
    if (store.length > 200) {
      store.removeWhere((_, list) =>
          list.every((t) => now.difference(t) > const Duration(minutes: 1)));
      // Evict oldest single non-locked entries (never wipe active lockouts)
      while (store.length > 200) {
        String? oldestKey;
        DateTime? oldestTime;
        for (final entry in store.entries) {
          if (entry.value.isEmpty) {
            oldestKey = entry.key;
            break;
          }
          final last = entry.value.last;
          if (entry.value.length < 5 &&
              (oldestTime == null || last.isBefore(oldestTime))) {
            oldestTime = last;
            oldestKey = entry.key;
          }
        }
        if (oldestKey == null) break;
        store.remove(oldestKey);
      }
    }
    final attempts = store.putIfAbsent(ip, () => []);
    attempts.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    attempts.add(now);
  }

  bool _isIpRateLimited(String ip) =>
      _isWindowExceeded(_failedAttemptsByIp, ip, 5);

  void _recordFailedAttempt(String ip) =>
      _recordWindowEvent(_failedAttemptsByIp, ip);

  bool get isRunning => _server != null;
  String? get localIp => _localIp;
  int get port => _port;
  String get pin => _pin;
  String get serverUrl => Uri(scheme: 'http', host: _localIp ?? 'localhost', port: _port).toString();
  List<PartyActivityEntry> get activityLog => List.unmodifiable(_activityLog);
  Stream<List<PartyActivityEntry>> get activityStream => _activityController.stream;

  void configure({
    required MusicRepository musicRepository,
    required void Function(Song song, String guestName) onSongQueued,
    Song? Function()? nowPlayingProvider,
    List<Song> Function()? queueProvider,
  }) {
    _musicRepository = musicRepository;
    _onSongQueued = onSongQueued;
    _nowPlayingProvider = nowPlayingProvider;
    _queueProvider = queueProvider;
  }

  /// Starts the party mode server on the local network.
  Future<bool> startServer({int port = 8088}) async {
    if (isRunning) return true;

    try {
      _port = port;
      _pin = _generateRandomPin();
      _localIp = await _findLocalIpAddress();

      _server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        _port,
        shared: false,
      );
      _server!.idleTimeout = const Duration(seconds: 15);

      logDebug('Party Mode server started at port $_port on host $_localIp');

      _server!.listen(
        _handleRequest,
        onError: (e) {
          logError('Party Mode server error: $e');
        },
      );
      return true;
    } catch (e) {
      logError('Failed to start CollaborativeQueueService: $e');
      await stopServer();
      return false;
    }
  }

  /// Stops the running party mode server.
  Future<void> stopServer() async {
    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;
    _searchCache.clear();
    _failedAttemptsByIp.clear();
    _searchRequestsByIp.clear();
    _queueAddsByIp.clear();
    logDebug('Party Mode server stopped');
  }

  Future<void> dispose() async {
    await stopServer();
    await _activityController.close();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.headers.set('X-Frame-Options', 'DENY');
    request.response.headers.set('Referrer-Policy', 'no-referrer');

    final clientIp = request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
    if (!_isAllowedClientIp(clientIp)) {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.write(jsonEncode({'error': 'LAN/loopback access only'}));
      await request.response.close();
      return;
    }

    // DNS rebinding guard: validate Host header against exact allowed hosts
    final hostHeader = request.headers.value(HttpHeaders.hostHeader)?.toLowerCase();
    final allowedHosts = <String>{
      if (_localIp != null) '${_localIp!.toLowerCase()}:$_port',
      '127.0.0.1:$_port',
      'localhost:$_port',
      if (_localIp != null) _localIp!.toLowerCase(),
      '127.0.0.1',
      'localhost',
    };
    if (hostHeader != null && !allowedHosts.contains(hostHeader)) {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'error': 'Invalid Host header'}));
      await request.response.close();
      return;
    }

    final origin = request.headers.value('origin');
    final allowedOrigins = <String>{
      if (_localIp != null)
        Uri(scheme: 'http', host: _localIp, port: _port).toString(),
      Uri(scheme: 'http', host: '127.0.0.1', port: _port).toString(),
      Uri(scheme: 'http', host: 'localhost', port: _port).toString(),
    };
    if (origin != null) {
      if (!allowedOrigins.contains(origin)) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'error': 'Cross-origin request rejected'}));
        await request.response.close();
        return;
      }
      request.response.headers.add('Access-Control-Allow-Origin', origin);
      request.response.headers.add('Vary', 'Origin');
    }
    request.response.headers.add('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    request.response.headers.add('Access-Control-Allow-Headers', 'Content-Type, X-Party-Pin');

    if (request.method == 'OPTIONS') {
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
      return;
    }

    final path = request.uri.path;

    try {
      if (path == '/' || path == '/index.html' || path == '/party') {
        if (request.method != 'GET') {
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
        }
        await _serveWebClient(request);
      } else if (path == '/api/session') {
        if (request.method != 'GET') {
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
        }
        await _serveSessionState(request);
      } else if (path == '/api/search') {
        if (request.method != 'GET') {
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
        }
        await _handleSearch(request);
      } else if (path == '/api/queue/add') {
        if (request.method != 'POST') {
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
        }
        await _handleQueueAdd(request);
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write('Not Found');
        await request.response.close();
      }
    } catch (e) {
      logError('Error handling HTTP request $path: $e');
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'error': 'An internal error occurred'}));
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _serveSessionState(HttpRequest request) async {
    final clientIp = request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
    if (_isIpRateLimited(clientIp)) {
      request.response.statusCode = HttpStatus.tooManyRequests;
      request.response.write(jsonEncode({'error': 'Too many failed attempts. Please wait.'}));
      await request.response.close();
      return;
    }

    final reqPin = request.headers.value('x-party-pin')?.trim().toUpperCase() ?? '';
    if (!_constantTimeEquals(reqPin, _pin)) {
      _recordFailedAttempt(clientIp);
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.write(jsonEncode({'error': 'Valid party PIN required'}));
      await request.response.close();
      return;
    }

    final nowPlaying = _nowPlayingProvider?.call();
    final queue = _queueProvider?.call() ?? const <Song>[];

    final payload = {
      'status': 'ok',
      'nowPlaying': nowPlaying != null
          ? {
              'id': nowPlaying.id,
              'title': nowPlaying.title,
              'artist': nowPlaying.artist,
              'thumbnail': nowPlaying.thumbnailUrl,
            }
          : null,
      'queue': queue
          .take(20)
          .map((s) => {
                'id': s.id,
                'title': s.title,
                'artist': s.artist,
                'thumbnail': s.thumbnailUrl,
              })
          .toList(),
    };

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(payload));
    await request.response.close();
  }

  Future<void> _handleSearch(HttpRequest request) async {
    final clientIp = request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
    if (_isIpRateLimited(clientIp)) {
      request.response.statusCode = HttpStatus.tooManyRequests;
      request.response.write(jsonEncode({'error': 'Too many failed attempts. Please wait.'}));
      await request.response.close();
      return;
    }

    final reqPin = request.headers.value('x-party-pin')?.trim().toUpperCase() ?? '';
    if (!_constantTimeEquals(reqPin, _pin)) {
      _recordFailedAttempt(clientIp);
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.write(jsonEncode({'error': 'Valid party PIN required for search'}));
      await request.response.close();
      return;
    }

    if (_isWindowExceeded(_searchRequestsByIp, clientIp, 12)) {
      request.response.statusCode = HttpStatus.tooManyRequests;
      request.response.write(jsonEncode({'error': 'Search rate limit exceeded. Please wait.'}));
      await request.response.close();
      return;
    }
    _recordWindowEvent(_searchRequestsByIp, clientIp);

    final query = request.uri.queryParameters['q']?.trim() ?? '';
    if (query.isEmpty) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'results': []}));
      await request.response.close();
      return;
    }

    if (_musicRepository == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      request.response.write(jsonEncode({'error': 'Music repository not configured'}));
      await request.response.close();
      return;
    }

    final searchResult = await _musicRepository!.searchSongs(query, limit: 10);
    final songs = searchResult.fold((_) => <Song>[], (list) => list);

    for (final s in songs) {
      _searchCache[s.id] = s;
      while (_searchCache.length > 200) {
        _searchCache.remove(_searchCache.keys.first);
      }
    }

    final payload = {
      'results': songs
          .map((s) => {
                'id': s.id,
                'title': s.title,
                'artist': s.artist,
                'album': s.album,
                'duration': s.duration.inSeconds,
                'thumbnail': s.thumbnailUrl,
                'youtubeId': s.youtubeId,
                'jioSaavnId': s.jioSaavnId,
              })
          .toList(),
    };

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(payload));
    await request.response.close();
  }

  Future<void> _handleQueueAdd(HttpRequest request) async {
    final clientIp = request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
    if (_isIpRateLimited(clientIp)) {
      request.response.statusCode = HttpStatus.tooManyRequests;
      request.response.write(jsonEncode({'error': 'Too many failed attempts. Please wait.'}));
      await request.response.close();
      return;
    }

    const maxBodyBytes = 64 * 1024;
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > maxBodyBytes) {
        request.response.statusCode = HttpStatus.requestEntityTooLarge;
        request.response.write(jsonEncode({'error': 'Request body too large'}));
        await request.response.close();
        return;
      }
    }
    final bodyStr = utf8.decode(bytes, allowMalformed: false);
    final dynamic body;
    try {
      body = jsonDecode(bodyStr);
    } on FormatException {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(jsonEncode({'error': 'Malformed JSON body'}));
      await request.response.close();
      return;
    }

    if (body is! Map) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(jsonEncode({'error': 'Invalid JSON body'}));
      await request.response.close();
      return;
    }

    final reqPin = body['pin']?.toString().trim().toUpperCase() ?? '';
    if (!_constantTimeEquals(reqPin, _pin)) {
      _recordFailedAttempt(clientIp);
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.write(jsonEncode({'error': 'Incorrect party PIN'}));
      await request.response.close();
      return;
    }

    if (_isWindowExceeded(_queueAddsByIp, clientIp, 10)) {
      request.response.statusCode = HttpStatus.tooManyRequests;
      request.response.write(jsonEncode({'error': 'Queue rate limit exceeded. Please wait.'}));
      await request.response.close();
      return;
    }
    _recordWindowEvent(_queueAddsByIp, clientIp);

    final id = body['id']?.toString().trim() ?? '';
    final cachedSong = _searchCache[id];
    if (cachedSong == null) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.write(
        jsonEncode({'error': 'Track must be selected from recent search results'}),
      );
      await request.response.close();
      return;
    }

    var rawGuest =
        (body['guestName']?.toString() ?? '').replaceAll(_controlChars, '').trim();
    if (rawGuest.length > 32) {
      rawGuest = rawGuest.substring(0, 32);
    }
    final guestName = rawGuest.isNotEmpty ? rawGuest : 'Guest';

    final song = cachedSong.copyWith(
      recommendationReason: 'Added by $guestName in Party Mode',
    );

    // Record activity entry
    final entry = PartyActivityEntry(
      guestName: guestName,
      songTitle: song.title,
      artist: song.artist,
      timestamp: DateTime.now(),
    );
    _activityLog.insert(0, entry);
    if (_activityLog.length > 50) _activityLog.removeLast();
    _activityController.add(List.unmodifiable(_activityLog));

    _onSongQueued?.call(song, guestName);

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({'status': 'ok', 'queued': song.title}));
    await request.response.close();
  }

  Future<void> _serveWebClient(HttpRequest request) async {
    request.response.headers.contentType = ContentType.html;
    request.response.headers.set(
      'Content-Security-Policy',
      "default-src 'self'; img-src https: data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",
    );
    request.response.write(_embeddedPartyWebHtml);
    await request.response.close();
  }

  Future<String> _findLocalIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback &&
              (addr.address.startsWith('192.168.') ||
                  addr.address.startsWith('10.') ||
                  addr.address.startsWith('172.'))) {
            return addr.address;
          }
        }
      }
      if (interfaces.isNotEmpty && interfaces.first.addresses.isNotEmpty) {
        return interfaces.first.addresses.first.address;
      }
    } catch (_) {}
    return '127.0.0.1';
  }

  String _generateRandomPin() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  static const String _embeddedPartyWebHtml = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
  <title>Prism Party Mode</title>
  <style>
    :root {
      --bg: #0f1015;
      --card: #181920;
      --card-alt: #22242e;
      --primary: #9d7bff;
      --primary-hover: #b499ff;
      --text: #ffffff;
      --subtext: #8e919e;
      --border: #2e303c;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    body { background-color: var(--bg); color: var(--text); padding: 18px; max-width: 520px; margin: 0 auto; min-height: 100vh; }
    h1 { font-size: 24px; font-weight: 800; color: var(--primary); display: flex; align-items: center; gap: 8px; margin-bottom: 4px; }
    .subtitle { color: var(--subtext); font-size: 13px; margin-bottom: 20px; }
    .card { background: var(--card); border: 1px solid var(--border); border-radius: 14px; padding: 14px; margin-bottom: 16px; }
    .now-playing { display: flex; align-items: center; gap: 12px; }
    .art { width: 48px; height: 48px; border-radius: 8px; background: #282a36; object-fit: cover; }
    .np-info { overflow: hidden; flex: 1; }
    .np-title { font-weight: 700; font-size: 14px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .np-artist { font-size: 12px; color: var(--subtext); margin-top: 2px; }
    .badge { font-size: 10px; text-transform: uppercase; letter-spacing: 0.8px; font-weight: 700; color: var(--primary); margin-bottom: 4px; }
    input, button { width: 100%; border-radius: 10px; border: 1px solid var(--border); background: var(--card-alt); color: #fff; font-size: 14px; padding: 12px 14px; outline: none; margin-bottom: 8px; }
    input:focus { border-color: var(--primary); }
    button { background: var(--primary); font-weight: 700; cursor: pointer; border: none; transition: background 0.15s; }
    button:hover { background: var(--primary-hover); }
    .search-row { display: flex; gap: 8px; }
    .search-row input { flex: 1; }
    .search-row button { width: auto; padding: 0 16px; }
    .result-item { display: flex; align-items: center; gap: 10px; padding: 10px; border-bottom: 1px solid var(--border); cursor: pointer; border-radius: 8px; }
    .result-item:hover { background: var(--card-alt); }
    .result-item:last-child { border-bottom: none; }
    .add-btn { width: auto; padding: 6px 12px; font-size: 12px; background: transparent; border: 1px solid var(--primary); color: var(--primary); margin: 0; }
    .add-btn:hover { background: var(--primary); color: #fff; }
    .toast { position: fixed; bottom: 20px; left: 50%; transform: translateX(-50%); background: #22c55e; color: #fff; font-weight: 600; padding: 10px 18px; border-radius: 20px; font-size: 13px; display: none; }
  </style>
</head>
<body>
  <h1>🎉 Prism Party</h1>
  <div class="subtitle">Search and add tracks to the live host queue</div>

  <div class="card">
    <div class="badge">NOW PLAYING</div>
    <div class="now-playing">
      <img id="np-art" class="art" src="" style="display:none;" />
      <div class="np-info">
        <div id="np-title" class="np-title">No track playing</div>
        <div id="np-artist" class="np-artist">Connected to host</div>
      </div>
    </div>
  </div>

  <div class="card">
    <div style="display: flex; gap: 8px; margin-bottom: 8px;">
      <input id="guest-name" type="text" placeholder="Your Name (e.g. Alex)" style="margin-bottom:0;" />
      <input id="guest-pin" type="text" placeholder="PIN" style="width: 80px; text-transform: uppercase; margin-bottom:0;" />
    </div>
    <div class="search-row">
      <input id="search-input" type="text" placeholder="Search songs or artists..." onkeydown="if(event.key==='Enter') searchMusic()" />
      <button onclick="searchMusic()">Search</button>
    </div>
  </div>

  <div id="results-card" class="card" style="display:none;">
    <div class="badge">SEARCH RESULTS</div>
    <div id="results-list"></div>
  </div>

  <div id="toast" class="toast">Added to queue!</div>

  <script>
    const hashParams = new URLSearchParams(window.location.hash.replace(/^#/, ''));
    if (hashParams.get('pin')) {
      document.getElementById('guest-pin').value = hashParams.get('pin');
      history.replaceState(null, '', window.location.pathname);
    }

    async function loadSession() {
      const pin = document.getElementById('guest-pin').value.trim();
      if (!pin) return;
      try {
        const res = await fetch('/api/session', {
          headers: { 'X-Party-Pin': pin }
        });
        if (!res.ok) return;
        const data = await res.json();
        if (data.nowPlaying) {
          document.getElementById('np-title').innerText = data.nowPlaying.title;
          document.getElementById('np-artist').innerText = data.nowPlaying.artist;
          if (data.nowPlaying.thumbnail) {
            const art = document.getElementById('np-art');
            art.src = data.nowPlaying.thumbnail;
            art.style.display = 'block';
          }
        }
      } catch (e) {}
    }

    async function searchMusic() {
      const q = document.getElementById('search-input').value.trim();
      const pin = document.getElementById('guest-pin').value.trim();
      if (!q) return;
      if (!pin) {
        alert('Please enter the party PIN to search');
        return;
      }
      try {
        const res = await fetch('/api/search?q=' + encodeURIComponent(q), {
          headers: { 'X-Party-Pin': pin }
        });
        if (res.status === 401) {
          alert('Incorrect or missing party PIN');
          return;
        }
        if (res.status === 429) {
          alert('Too many attempts. Please wait a moment.');
          return;
        }
        const data = await res.json();
        const list = document.getElementById('results-list');
        list.innerHTML = '';
        if (!data.results || data.results.length === 0) {
          list.innerHTML = '<div style="color:var(--subtext);font-size:13px;padding:8px;">No songs found</div>';
        } else {
          data.results.forEach(s => {
            const item = document.createElement('div');
            item.className = 'result-item';

            const infoDiv = document.createElement('div');
            infoDiv.style.cssText = 'flex:1;overflow:hidden;';

            const titleDiv = document.createElement('div');
            titleDiv.style.cssText = 'font-weight:600;font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;';
            titleDiv.textContent = s.title || '';

            const artistDiv = document.createElement('div');
            artistDiv.style.cssText = 'font-size:12px;color:var(--subtext);';
            artistDiv.textContent = s.artist || '';

            infoDiv.appendChild(titleDiv);
            infoDiv.appendChild(artistDiv);

            const btn = document.createElement('button');
            btn.className = 'add-btn';
            btn.textContent = '+ Queue';
            btn.onclick = () => addToQueue(s);

            item.appendChild(infoDiv);
            item.appendChild(btn);
            list.appendChild(item);
          });
        }
        document.getElementById('results-card').style.display = 'block';
      } catch (e) {
        alert('Search failed');
      }
    }

    async function addToQueue(song) {
      const pin = document.getElementById('guest-pin').value.trim();
      const guestName = document.getElementById('guest-name').value.trim() || 'Guest';
      try {
        const res = await fetch('/api/queue/add', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            pin: pin,
            guestName: guestName,
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            thumbnail: song.thumbnail,
            duration: song.duration,
            youtubeId: song.youtubeId
          })
        });
        const resp = await res.json();
        if (res.ok) {
          showToast('Added "' + song.title + '" to queue!');
        } else {
          alert(resp.error || 'Failed to add song');
        }
      } catch (e) {
        alert('Connection error');
      }
    }

    function showToast(msg) {
      const t = document.getElementById('toast');
      t.innerText = msg;
      t.style.display = 'block';
      setTimeout(() => { t.style.display = 'none'; }, 2500);
    }

    loadSession();
    setInterval(loadSession, 5000);
  </script>
</body>
</html>
''';
}
