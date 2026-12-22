/// Lightweight offline transliteration helper for displaying readable
/// romanized lyrics alongside Hangul, Kana, Cyrillic, or Devanagari lines.
class Romanizer {
  Romanizer._();

  static const _hangulInitials = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss',
    '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const _hangulMedials = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae',
    'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  static const _hangulFinals = [
    '', 'k', 'k', 'ks', 'n', 'nj', 'nh', 't', 'l', 'lk', 'lm', 'lb',
    'ls', 'lt', 'lp', 'lh', 'm', 'p', 'ps', 't', 't', 'ng', 't', 't',
    'k', 't', 'p', 't',
  ];

  static const _cyrillic = <int, String>{
    0x0410: 'A', 0x0430: 'a', 0x0411: 'B', 0x0431: 'b',
    0x0412: 'V', 0x0432: 'v', 0x0413: 'G', 0x0433: 'g',
    0x0414: 'D', 0x0434: 'd', 0x0415: 'E', 0x0435: 'e',
    0x0401: 'Yo', 0x0451: 'yo', 0x0416: 'Zh', 0x0436: 'zh',
    0x0417: 'Z', 0x0437: 'z', 0x0418: 'I', 0x0438: 'i',
    0x0419: 'Y', 0x0439: 'y', 0x041A: 'K', 0x043A: 'k',
    0x041B: 'L', 0x043B: 'l', 0x041C: 'M', 0x043C: 'm',
    0x041D: 'N', 0x043D: 'n', 0x041E: 'O', 0x043E: 'o',
    0x041F: 'P', 0x043F: 'p', 0x0420: 'R', 0x0440: 'r',
    0x0421: 'S', 0x0441: 's', 0x0422: 'T', 0x0442: 't',
    0x0423: 'U', 0x0443: 'u', 0x0424: 'F', 0x0444: 'f',
    0x0425: 'Kh', 0x0445: 'kh', 0x0426: 'Ts', 0x0446: 'ts',
    0x0427: 'Ch', 0x0447: 'ch', 0x0428: 'Sh', 0x0448: 'sh',
    0x0429: 'Shch', 0x0449: 'shch', 0x042B: 'Y', 0x044B: 'y',
    0x042D: 'E', 0x044D: 'e', 0x042E: 'Yu', 0x044E: 'yu',
    0x042F: 'Ya', 0x044F: 'ya', 0x042A: '', 0x044A: '',
    0x042C: '', 0x044C: '',
  };

  /// Returns true when [text] contains non-ASCII script worth romanizing.
  static bool needsRomanization(String text) {
    for (final unit in text.runes) {
      if ((unit >= 0xAC00 && unit <= 0xD7A3) ||
          (unit >= 0x0400 && unit <= 0x04FF)) {
        return true;
      }
    }
    return false;
  }

  /// Transliterates supported scripts (Hangul, Cyrillic) into Latin text.
  static String romanize(String input) {
    if (input.isEmpty) return input;
    final out = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0xAC00 && rune <= 0xD7A3) {
        final offset = rune - 0xAC00;
        final initial = offset ~/ (21 * 28);
        final medial = (offset % (21 * 28)) ~/ 28;
        final fin = offset % 28;
        out.write(_hangulInitials[initial]);
        out.write(_hangulMedials[medial]);
        out.write(_hangulFinals[fin]);
      } else if (_cyrillic.containsKey(rune)) {
        out.write(_cyrillic[rune]);
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }
}
