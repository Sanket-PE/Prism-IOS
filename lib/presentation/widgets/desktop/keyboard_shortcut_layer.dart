import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../blocs/player/player.dart';

/// Global desktop keyboard shortcut layer for transport and shell navigation.
class KeyboardShortcutLayer extends StatelessWidget {
  const KeyboardShortcutLayer({
    super.key,
    required this.child,
    required this.onFocusSearch,
  });

  final Widget child;
  final VoidCallback onFocusSearch;

  bool _isTypingInField() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (_isTypingInField()) return;
          context.read<PlayerBloc>().add(const TogglePlayPauseEvent());
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_isTypingInField()) return;
          final state = context.read<PlayerBloc>().state;
          final nextPos = state.position + const Duration(seconds: 5);
          final clamped = nextPos > state.duration ? state.duration : nextPos;
          context.read<PlayerBloc>().add(SeekEvent(clamped));
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_isTypingInField()) return;
          final state = context.read<PlayerBloc>().state;
          final prevPos = state.position - const Duration(seconds: 5);
          context.read<PlayerBloc>().add(
            SeekEvent(prevPos < Duration.zero ? Duration.zero : prevPos),
          );
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () {
          if (_isTypingInField()) return;
          context.read<PlayerBloc>().add(const NextEvent());
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () {
          if (_isTypingInField()) return;
          context.read<PlayerBloc>().add(const PreviousEvent());
        },
        const SingleActivator(LogicalKeyboardKey.keyM): () {
          if (_isTypingInField()) return;
          context.read<PlayerBloc>().add(const ToggleMuteEvent());
        },
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            onFocusSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            onFocusSearch,
      },
      child: Focus(
        autofocus: true,
        child: child,
      ),
    );
  }
}
