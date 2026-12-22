import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../domain/entities/song.dart';

/// Kids Mode Service: provides hard profanity filtering, child-safe curated content,
/// and secure 4-digit PIN protection to prevent unauthorized exit.
class KidsModeService extends ChangeNotifier {
  static final KidsModeService _instance = KidsModeService._internal();
  static KidsModeService get instance => _instance;

  KidsModeService._internal();

  static const String _boxName = 'kids_mode_box';
  static const String _kEnabledKey = 'kids_mode_enabled';
  static const String _kBlockExplicitKey = 'kids_block_explicit';
  static const String _kMaskLyricsKey = 'kids_mask_lyrics';
  static const String _kPinHashKey = 'kids_mode_pin_hash';
  static const String _kSaltKey = 'kids_mode_salt';
  static const String _kHasPinFlagKey = 'kids_mode_has_pin';
  static const String _kFailedAttemptsKey = 'kids_mode_failed_attempts';
  static const String _kLockoutUntilKey = 'kids_mode_lockout_until';

  static final RegExp _pinRegex = RegExp(r'^\d{4}$');

  Box? _box;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  bool _isEnabled = false;
  bool _blockExplicitTracks = true;
  bool _maskExplicitLyrics = true;
  bool _hasPinSetFlag = false;
  String? _pinHash;
  String? _salt;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  bool get isEnabled => _isEnabled;
  bool get blockExplicitTracks => _isEnabled ? _blockExplicitTracks : false;
  bool get maskExplicitLyrics => _isEnabled ? _maskExplicitLyrics : false;
  bool get hasPin => _hasPinSetFlag || (_pinHash != null && _pinHash!.isNotEmpty);
  bool get isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);
  Duration get remainingLockout =>
      isLockedOut ? _lockoutUntil!.difference(DateTime.now()) : Duration.zero;

  // Profanity wordlist for hard title and lyrics filtering
  static final Set<String> _explicitKeywords = {
    'fuck',
    'shit',
    'bitch',
    'asshole',
    'dick',
    'pussy',
    'cunt',
    'nigger',
    'nigga',
    'whore',
    'slut',
    'bastard',
    'cock',
    'motherfucker',
    'fucker',
    'explicit',
  };

  static final List<RegExp> _explicitPatterns = _explicitKeywords
      .map((w) => RegExp('\\b$w\\b', caseSensitive: false))
      .toList();

  static bool _constantTimeEquals(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ab.length != bb.length) return false;
    var diff = 0;
    for (var i = 0; i < ab.length; i++) {
      diff |= ab[i] ^ bb[i];
    }
    return diff == 0;
  }

  /// Initialize Kids Mode persistence
  Future<void> initialize() async {
    try {
      _pinHash = null;
      _salt = null;
      _hasPinSetFlag = false;
      _failedAttempts = 0;
      _lockoutUntil = null;

      _box = await Hive.openBox(_boxName);
      _isEnabled = _box?.get(_kEnabledKey, defaultValue: false) as bool? ?? false;
      _blockExplicitTracks =
          _box?.get(_kBlockExplicitKey, defaultValue: true) as bool? ?? true;
      _maskExplicitLyrics =
          _box?.get(_kMaskLyricsKey, defaultValue: true) as bool? ?? true;
      _hasPinSetFlag =
          _box?.get(_kHasPinFlagKey, defaultValue: false) as bool? ?? false;
      _failedAttempts =
          (_box?.get(_kFailedAttemptsKey, defaultValue: 0) as num?)?.toInt() ?? 0;
      final lockoutMs = _box?.get(_kLockoutUntilKey) as int?;
      _lockoutUntil = lockoutMs != null
          ? DateTime.fromMillisecondsSinceEpoch(lockoutMs)
          : null;

      try {
        _pinHash = await _secureStorage.read(key: _kPinHashKey);
        _salt = await _secureStorage.read(key: _kSaltKey);
        if (_pinHash != null && _pinHash!.isNotEmpty) {
          _hasPinSetFlag = true;
          await _box?.put(_kHasPinFlagKey, true);
        }
      } catch (e) {
        if (e is! MissingPluginException) {
          debugPrint('KidsModeService secure storage read error: $e');
        }
      }

      // Migrate legacy plaintext Hive PIN entries into secure storage
      final legacyHash = _box?.get(_kPinHashKey) as String?;
      final legacySalt = _box?.get(_kSaltKey) as String?;
      if ((_pinHash == null || _pinHash!.isEmpty) &&
          legacyHash != null &&
          legacyHash.isNotEmpty) {
        _pinHash = legacyHash;
        _salt = legacySalt;
        try {
          await _secureStorage.write(key: _kPinHashKey, value: legacyHash);
          if (legacySalt != null) {
            await _secureStorage.write(key: _kSaltKey, value: legacySalt);
          }
          await _box?.delete(_kPinHashKey);
          await _box?.delete(_kSaltKey);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('KidsModeService initialization error: $e');
    }
  }

  Future<void> setBlockExplicitTracks(bool enabled, {String? pin}) async {
    if (_isEnabled && hasPin && !enabled && (pin == null || !verifyPin(pin))) {
      throw StateError('Kids Mode PIN verification is required to weaken explicit track filter.');
    }
    _blockExplicitTracks = enabled;
    await _box?.put(_kBlockExplicitKey, enabled);
    notifyListeners();
  }

  Future<void> setMaskExplicitLyrics(bool enabled, {String? pin}) async {
    if (_isEnabled && hasPin && !enabled && (pin == null || !verifyPin(pin))) {
      throw StateError('Kids Mode PIN verification is required to weaken explicit lyrics filter.');
    }
    _maskExplicitLyrics = enabled;
    await _box?.put(_kMaskLyricsKey, enabled);
    notifyListeners();
  }

  /// Sets a new 4-digit PIN and enables Kids Mode
  Future<bool> setupPinAndEnable(String pin, {String? currentPin}) async {
    if (!_pinRegex.hasMatch(pin)) return false;
    if (hasPin) {
      if (currentPin == null || !verifyPin(currentPin)) return false;
    }

    final rand = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rand.nextInt(256));
    final salt = saltBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final hash = _hashPin(pin, salt);

    try {
      await _secureStorage.write(key: _kPinHashKey, value: hash);
      await _secureStorage.write(key: _kSaltKey, value: salt);
      await _box?.delete(_kPinHashKey);
      await _box?.delete(_kSaltKey);
    } on MissingPluginException {
      // Headless unit test environment without platform secure storage plugin
      await _box?.put(_kPinHashKey, hash);
      await _box?.put(_kSaltKey, salt);
    } catch (e) {
      debugPrint('KidsModeService secure storage write error: $e');
      return false;
    }

    _pinHash = hash;
    _salt = salt;
    _hasPinSetFlag = true;
    _isEnabled = true;
    _failedAttempts = 0;
    _lockoutUntil = null;
    await _box?.put(_kEnabledKey, true);
    await _box?.put(_kHasPinFlagKey, true);
    await _box?.put(_kFailedAttemptsKey, 0);
    await _box?.delete(_kLockoutUntilKey);

    notifyListeners();
    return true;
  }

  /// Disables Kids Mode after verifying 4-digit PIN (lockout-enforced)
  Future<bool> verifyPinAndDisable(String pin) async {
    if (isLockedOut) return false;
    if (!verifyPin(pin)) {
      return false;
    }

    _failedAttempts = 0;
    _lockoutUntil = null;
    _isEnabled = false;
    await _box?.put(_kEnabledKey, false);
    await _box?.put(_kFailedAttemptsKey, 0);
    await _box?.delete(_kLockoutUntilKey);

    notifyListeners();
    return true;
  }

  void _recordFailedPinAttempt() {
    _failedAttempts++;
    unawaited(_box?.put(_kFailedAttemptsKey, _failedAttempts));
    if (_failedAttempts >= 5) {
      final backoffSec =
          (30 * (1 << (_failedAttempts - 5).clamp(0, 10))).clamp(30, 900);
      _lockoutUntil = DateTime.now().add(Duration(seconds: backoffSec));
      unawaited(
        _box?.put(_kLockoutUntilKey, _lockoutUntil!.millisecondsSinceEpoch),
      );
    }
    notifyListeners();
  }

  void _resetPinAttempts() {
    if (_failedAttempts != 0 || _lockoutUntil != null) {
      _failedAttempts = 0;
      _lockoutUntil = null;
      unawaited(_box?.put(_kFailedAttemptsKey, 0));
      unawaited(_box?.delete(_kLockoutUntilKey));
    }
  }

  /// Sets Kids Mode enabled state directly (requires verifyPinAndDisable when a PIN is set)
  Future<void> setKidsModeEnabled(bool enabled) async {
    if (!enabled && hasPin) {
      throw StateError('Kids Mode PIN verification is required to disable Kids Mode.');
    }
    _isEnabled = enabled;
    await _box?.put(_kEnabledKey, enabled);
    notifyListeners();
  }

  /// Alias for setKidsModeEnabled
  Future<void> setEnabledWithoutPin(bool enabled) => setKidsModeEnabled(enabled);

  /// Verifies entered PIN against stored cryptographic hash.
  /// Fail-closed if a PIN is flagged as configured but secure storage failed.
  /// Enforces brute-force lockout across ALL PIN-gated entry points.
  bool verifyPin(String pin) {
    if (isLockedOut) return false;
    if (_pinHash == null || _salt == null) {
      if (_hasPinSetFlag) {
        // Fail closed when secure storage read failed for an existing PIN
        return false;
      }
      return true; // No PIN configured yet
    }
    if (!_pinRegex.hasMatch(pin)) {
      _recordFailedPinAttempt();
      return false;
    }
    final hash = _hashPin(pin, _salt!);
    if (_constantTimeEquals(hash, _pinHash!)) {
      _resetPinAttempts();
      return true;
    }

    final legacyHash = _legacyHashPin(pin, _salt!);
    if (_constantTimeEquals(legacyHash, _pinHash!)) {
      _pinHash = hash;
      _resetPinAttempts();
      unawaited(_persistUpgradedHash(hash, _salt!));
      return true;
    }
    _recordFailedPinAttempt();
    return false;
  }

  Future<void> _persistUpgradedHash(String hash, String salt) async {
    try {
      await _secureStorage.write(key: _kPinHashKey, value: hash);
      await _secureStorage.write(key: _kSaltKey, value: salt);
    } on MissingPluginException {
      await _box?.put(_kPinHashKey, hash);
      await _box?.put(_kSaltKey, salt);
    } catch (_) {}
  }

  String _hashPin(String pin, String salt) {
    var digest = sha256.convert(utf8.encode('$pin:$salt:prism_kids_safety')).bytes;
    for (var i = 0; i < 10000; i++) {
      digest = sha256.convert([...digest, ...utf8.encode(salt)]).bytes;
    }
    return digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _legacyHashPin(String pin, String salt) {
    final bytes = utf8.encode('$pin:$salt:prism_kids_safety');
    return sha256.convert(bytes).toString();
  }

  /// Returns true if a song is safe for children (not explicit)
  bool isSongChildSafe(Song song) {
    if (!_isEnabled || !_blockExplicitTracks) return true;
    if (song.isExplicit) return false;

    final title = song.title;
    final artist = song.artist;
    final album = song.album ?? '';

    for (final pattern in _explicitPatterns) {
      if (pattern.hasMatch(title) ||
          pattern.hasMatch(artist) ||
          pattern.hasMatch(album)) {
        return false;
      }
    }

    return true;
  }

  /// Filters a list of songs to only include child-safe songs
  List<Song> filterChildSafeSongs(List<Song> songs) {
    if (!_isEnabled) return songs;
    return songs.where(isSongChildSafe).toList();
  }

  /// Sanitizes text (e.g. lyrics or title) by masking profanity
  String sanitizeText(String text) {
    if (!_isEnabled || !_maskExplicitLyrics) return text;

    String clean = text;
    for (final regex in _explicitPatterns) {
      clean = clean.replaceAllMapped(regex, (match) {
        final w = match.group(0)!;
        return w[0] + ('*' * (w.length - 1));
      });
    }
    return clean;
  }
}
