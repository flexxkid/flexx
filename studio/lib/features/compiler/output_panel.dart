import 'package:flutter/material.dart';

import '../../core/theme/studio_theme.dart';

class OutputPanel extends StatefulWidget {
  final String output;
  final bool running;

  final VoidCallback onClear;
  final ValueChanged<String> onInput;

  const OutputPanel({
    super.key,
    required this.output,
    required this.running,
    required this.onClear,
    required this.onInput,
  });

  @override
  State<OutputPanel> createState() => _OutputPanelState();
}

class _OutputPanelState extends State<OutputPanel> {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();

  @override
  void didUpdateWidget(covariant OutputPanel oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.output != widget.output) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  void _submit() {
    if (!widget.running) return;

    widget.onInput(_inputController.text);
    _inputController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              const SizedBox(width: 12),
              if (widget.running)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(Icons.check_circle_outline, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.running ? 'Program running' : 'Compiler output',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              IconButton(
                tooltip: 'Clear output',
                onPressed: widget.onClear,
                icon: const Icon(Icons.delete_outline, size: 16),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SelectionArea(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  widget.output.isEmpty
                      ? 'Compiler output will appear here.'
                      : widget.output,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.5,
                    color: StudioTheme.muted(context),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.running)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    onSubmitted: (_) => _submit(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Program input...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Send input',
                  onPressed: _submit,
                  icon: const Icon(Icons.send, size: 18),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();

    super.dispose();
  }
}
