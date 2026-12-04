import 'package:flutter/material.dart';

import '../../core/models/editor_document.dart';
import 'document_search.dart';

class SearchDialog extends StatefulWidget {
  final EditorDocument document;
  final bool replaceMode;

  const SearchDialog({
    super.key,
    required this.document,
    this.replaceMode = false,
  });

  @override
  State<SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<SearchDialog> {
  final _query = TextEditingController();
  final _replacement = TextEditingController();

  bool _caseSensitive = false;
  String _message = '';

  TextEditingController get _editor => widget.document.controller;

  void _findNext() {
    final query = _query.text;

    if (query.isEmpty) return;

    final offset = DocumentSearch.next(
      _editor.text,
      query,
      _editor.selection.end.clamp(0, _editor.text.length).toInt(),
      caseSensitive: _caseSensitive,
    );

    final matches = DocumentSearch.matches(
      _editor.text,
      query,
      caseSensitive: _caseSensitive,
    );

    if (offset < 0) {
      setState(() => _message = 'No matches found.');
      return;
    }

    _editor.selection = TextSelection(
      baseOffset: offset,
      extentOffset: offset + query.length,
    );

    setState(() {
      _message =
          '${matches.indexOf(offset) + 1} of '
          '${matches.length} matches';
    });
  }

  void _replaceOne() {
    final query = _query.text;

    if (query.isEmpty) return;

    final selection = _editor.selection;

    final selected = selection.isValid
        ? selection.textInside(_editor.text)
        : '';

    final matches = DocumentSearch.matches(
      selected,
      query,
      caseSensitive: _caseSensitive,
    );

    if (selected.length != query.length || matches.isEmpty) {
      _findNext();
      return;
    }

    final replacement = _replacement.text;

    _editor.value = TextEditingValue(
      text: _editor.text.replaceRange(
        selection.start,
        selection.end,
        replacement,
      ),
      selection: TextSelection.collapsed(
        offset: selection.start + replacement.length,
      ),
    );

    _findNext();
  }

  void _replaceAll() {
    final query = _query.text;

    if (query.isEmpty) return;

    final matches = DocumentSearch.matches(
      _editor.text,
      query,
      caseSensitive: _caseSensitive,
    );

    _editor.text = DocumentSearch.replaceAll(
      _editor.text,
      query,
      _replacement.text,
      caseSensitive: _caseSensitive,
    );

    setState(() {
      _message = 'Replaced ${matches.length} occurrences.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.replaceMode ? 'Find and replace' : 'Find in document'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              onSubmitted: (_) => _findNext(),
              decoration: const InputDecoration(
                labelText: 'Find',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            if (widget.replaceMode) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _replacement,
                decoration: const InputDecoration(
                  labelText: 'Replace with',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Match case'),
              value: _caseSensitive,
              onChanged: (value) {
                setState(() {
                  _caseSensitive = value ?? false;
                });
              },
            ),
            Align(alignment: Alignment.centerLeft, child: Text(_message)),
          ],
        ),
      ),
      actions: [
        if (widget.replaceMode) ...[
          TextButton(onPressed: _replaceOne, child: const Text('Replace')),
          TextButton(onPressed: _replaceAll, child: const Text('Replace all')),
        ],
        FilledButton(onPressed: _findNext, child: const Text('Find next')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _query.dispose();
    _replacement.dispose();

    super.dispose();
  }
}
