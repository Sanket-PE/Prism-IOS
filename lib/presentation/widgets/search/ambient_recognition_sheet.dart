import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/services/audio_recognition_service.dart';
import '../prism/prism_sheet.dart';

/// Shows the song finder / lyrics identification bottom sheet.
Future<void> showAmbientRecognitionSheet({
  required BuildContext context,
  required ValueChanged<String> onRecognized,
}) {
  return showPrismSheet(
    context: context,
    builder: (_) => AmbientRecognitionSheet(onRecognized: onRecognized),
  );
}

enum _FinderState { input, analyzing, matchFound, noMatch }

/// Honest song identification sheet supporting lyrics, title, or artist search.
///
/// Live microphone recording is not simulated when no audio-capture plugin is
/// bundled; instead, users can immediately search by remembered lyrics or words.
class AmbientRecognitionSheet extends StatefulWidget {
  const AmbientRecognitionSheet({super.key, required this.onRecognized});

  final ValueChanged<String> onRecognized;

  @override
  State<AmbientRecognitionSheet> createState() =>
      _AmbientRecognitionSheetState();
}

class _AmbientRecognitionSheetState extends State<AmbientRecognitionSheet> {
  final TextEditingController _queryController = TextEditingController();
  _FinderState _state = _FinderState.input;
  String? _recognizedTitle;
  Timer? _matchPopTimer;

  Future<void> _submitQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    setState(() => _state = _FinderState.analyzing);

    final result = await AudioRecognitionService.instance.recognizeFromQuery(trimmed);
    if (!mounted) return;

    if (result != null) {
      setState(() {
        _state = _FinderState.matchFound;
        _recognizedTitle = '${result.song.title} - ${result.song.artist}';
      });
      _matchPopTimer?.cancel();
      _matchPopTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) {
          Navigator.of(context).pop();
          widget.onRecognized(result.song.title);
        }
      });
    } else {
      setState(() => _state = _FinderState.noMatch);
    }
  }

  @override
  void dispose() {
    _matchPopTimer?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Find a Song',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _getStatusSubtitle(),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              if (_state == _FinderState.analyzing)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: CircularProgressIndicator(
                    color: theme.colorScheme.primary,
                  ),
                )
              else if (_state == _FinderState.matchFound)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _recognizedTitle ?? 'Best text match found',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                TextField(
                  controller: _queryController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Type lyrics, song title, or artist…',
                    prefixIcon: const Icon(Icons.music_note_rounded),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward_rounded),
                      tooltip: 'Search',
                      onPressed: () => _submitQuery(_queryController.text),
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: _submitQuery,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.mic_off_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Live microphone fingerprinting is unavailable in this build. Results come from text and lyrics search.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getStatusSubtitle() {
    switch (_state) {
      case _FinderState.input:
        return 'Search by remembered lyrics, song title, or artist:';
      case _FinderState.analyzing:
        return 'Searching catalog for the closest match…';
      case _FinderState.matchFound:
        return 'Closest catalog match selected:';
      case _FinderState.noMatch:
        return 'No match found. Try different lyrics, title, or artist words:';
    }
  }
}
