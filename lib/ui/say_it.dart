import 'package:flutter/material.dart';

import '../core/words.dart';
import 'editor.dart';

/// Lets the owner type a change, or say it with the keyboard's microphone.
Future<void> sayIt(BuildContext context, Editor editor) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      barrierColor: const Color(0x33000000),
      builder: (_) => _SayIt(editor),
    );

class _SayIt extends StatefulWidget {
  const _SayIt(this.editor);
  final Editor editor;

  @override
  State<_SayIt> createState() => _SayItState();
}

class _SayItState extends State<_SayIt> {
  final _words = TextEditingController(), _focus = FocusNode();
  String? _answer;
  bool _good = true;

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(String text) {
    final e = widget.editor, r = follow(e.plan, e.level, text);
    if (r.plan != null) {
      e.pick = null;
      e.apply(r.plan);
      e.level = r.level;
      _words.clear();
    }
    setState(() {
      _good = r.plan != null;
      _answer = r.answer;
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Tell us what to change', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('English or Hinglish. To speak, use the microphone on your keyboard.'),
            const SizedBox(height: 12),
            TextField(
              controller: _words,
              focusNode: _focus,
              autofocus: true,
              textInputAction: TextInputAction.send,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: _go,
              decoration: InputDecoration(
                hintText: 'Make the kitchen bigger',
                suffixIcon: IconButton(tooltip: 'Change it', icon: const Icon(Icons.send), onPressed: () => _go(_words.text)),
              ),
            ),
            if (_answer != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(_good ? Icons.check_circle : Icons.info_outline, size: 20, color: _good ? const Color(0xFF2E7D57) : null),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_answer!)),
                    if (_good) TextButton(onPressed: widget.editor.canUndo ? () {
                      widget.editor.undo();
                      setState(() => _answer = null);
                    } : null, child: const Text('Undo')),
                  ]),
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: wordExamples.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ActionChip(label: Text(wordExamples[i]), onPressed: () => _words.text = wordExamples[i]),
              ),
            ),
          ]),
          ),
        ),
      );
}
