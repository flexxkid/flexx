import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/models/optimization_report.dart';
import '../../core/services/optimization_service.dart';

class OptimizationDialog extends StatefulWidget {
  final String sourcePath;
  final OptimizationService? service;

  const OptimizationDialog({super.key, required this.sourcePath, this.service});

  @override
  State<OptimizationDialog> createState() => _OptimizationDialogState();
}

class _OptimizationDialogState extends State<OptimizationDialog> {
  late final service = widget.service ?? OptimizationService();

  OptimizationReport? report;

  bool busy = false;
  bool cancelling = false;

  String? error;
  String? artifactPath;

  int? artifactSize;

  String output = '';

  @override
  void initState() {
    super.initState();

    unawaited(_analyze());
  }

  Future<void> _analyze() async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
      report = null;
      output = '';
      artifactPath = null;
      artifactSize = null;
    });

    try {
      final result = await service.analyze(widget.sourcePath);

      if (!mounted) return;

      setState(() {
        report = result;
      });
    } catch (exception) {
      if (!mounted) return;

      setState(() {
        error = exception.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          cancelling = false;
        });
      }
    }
  }

  Future<bool> _confirmOverwrite(String destination) async {
    if (!await File(destination).exists()) {
      return true;
    }

    if (!mounted) return false;

    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace artifact?'),
            content: Text(
              'The following file already exists:\n\n'
              '$destination\n\n'
              'Replace it with the optimized artifact?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _buildArtifact() async {
    final version = report?.inputVersion;
    if (busy || version == null) return;

    setState(() {
      busy = true;
      error = null;
    });

    try {
      final source = File(widget.sourcePath);

      final filename = source.uri.pathSegments.last;

      final stem = filename.replaceFirst(
        RegExp(r'\.(flexx|fxb)$', caseSensitive: false),
        '',
      );

      const artifactType = XTypeGroup(
        label: 'Flexx bytecode artifact',
        extensions: ['fxb'],
      );

      final location = await getSaveLocation(
        initialDirectory: source.parent.path,
        suggestedName: '$stem.optimized.fxb',
        acceptedTypeGroups: [artifactType],
        confirmButtonText: 'Save artifact',
      );

      if (!mounted || location == null) return;

      var destination = location.path;

      if (!destination.toLowerCase().endsWith('.fxb')) {
        destination += '.fxb';
      }

      if (!await _confirmOverwrite(destination)) {
        return;
      }

      if (!mounted) return;

      final result = await service.build(
        widget.sourcePath,
        destination,
        inputVersion: version,
      );

      final size = await File(destination).length();

      if (!mounted) return;

      setState(() {
        artifactPath = destination;
        artifactSize = size;
        output = result;
      });
    } catch (exception) {
      if (!mounted) return;
      setState(() {
        error = exception.toString();
        report = null;
        artifactPath = null;
        artifactSize = null;
        output = '';
      });
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          cancelling = false;
        });
      }
    }
  }

  Future<void> _cancel() async {
    if (!busy || cancelling) return;

    setState(() {
      cancelling = true;
    });

    await service.cancel();

    if (mounted) {
      setState(() {
        cancelling = false;
      });
    }
  }

  Widget _metric(
    String title,
    String value, {
    String? description,
    IconData? icon,
  }) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null)
              Icon(icon, color: theme.colorScheme.primary, size: 24),
            const SizedBox(height: 8),
            Text(title, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 6),
              Text(description, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _comparison(String title, int original, int optimized) {
    final ratio = original == 0
        ? 0.0
        : (optimized / original).clamp(0.0, 1.0).toDouble();

    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          Text('Original: $original'),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: original == 0 ? 0 : 1,
            minHeight: 10,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text('Optimized: $optimized'),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 10,
            color: theme.colorScheme.primary,
          ),
        ],
      ),
    );
  }

  Widget _reportContent(OptimizationReport result) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 650 ? 3 : 2;

        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: width,
                  child: _metric(
                    'Instructions saved',
                    '${result.instructionsSaved}',
                    description:
                        '${result.instructionReduction.toStringAsFixed(2)}%'
                        ' reduction',
                    icon: Icons.speed,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _metric(
                    'Constants saved',
                    '${result.constantsSaved}',
                    description:
                        '${result.constantReduction.toStringAsFixed(2)}%'
                        ' reduction',
                    icon: Icons.memory,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _metric(
                    'Optimization passes',
                    '${result.passes}',
                    icon: Icons.repeat,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _metric(
                    'Folded expressions',
                    '${result.foldedExpressions}',
                    icon: Icons.calculate_outlined,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _metric(
                    'Removed instructions',
                    '${result.removedInstructions}',
                    icon: Icons.compress,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _metric(
                    'Optimized instructions',
                    '${result.optimizedInstructions}',
                    icon: Icons.code,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _comparison(
              'Bytecode instructions',
              result.originalInstructions,
              result.optimizedInstructions,
            ),
            _comparison(
              'Constant pool',
              result.originalConstants,
              result.optimizedConstants,
            ),
            const SizedBox(height: 12),
            const Text(
              'Optimization preserves supported program '
              'semantics and source debugging metadata. '
              'Execution speed must be measured separately.',
            ),
          ],
        );
      },
    );
  }

  Widget _artifactContent() {
    final path = artifactPath;

    if (path == null) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle_outline),
                SizedBox(width: 8),
                Expanded(child: Text('Optimized artifact generated')),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(path),
            const SizedBox(height: 8),
            Text('Artifact size: $artifactSize bytes'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: !busy,
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 760),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.speed, color: theme.colorScheme.primary),
                title: const Text('Flexx Bytecode Optimizer'),
                subtitle: Text(
                  widget.sourcePath,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Close optimizer',
                  onPressed: busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (busy && report == null)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('Analyzing bytecode...')),
                        ),
                      if (report != null && report!.inputVersion == null)
                        const Text(
                          'Update the Flexx compiler to save artifacts from this preview.',
                        ),
                      if (error != null)
                        Card(
                          color: theme.colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: SelectableText(error!),
                          ),
                        ),
                      if (report != null) _reportContent(report!),
                      _artifactContent(),
                      if (output.isNotEmpty)
                        ExpansionTile(
                          title: const Text('Compiler output'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: SelectableText(
                                output,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(12),
                child: OverflowBar(
                  spacing: 8,
                  overflowSpacing: 8,
                  alignment: MainAxisAlignment.end,
                  children: [
                    if (busy && service.busy)
                      TextButton(
                        onPressed: cancelling ? null : _cancel,
                        child: const Text('Cancel'),
                      ),
                    TextButton.icon(
                      onPressed: busy ? null : _analyze,
                      icon: const Icon(Icons.refresh),
                      label: Text(report == null ? 'Analyze' : 'Analyze Again'),
                    ),
                    FilledButton.icon(
                      onPressed: busy || report?.inputVersion == null
                          ? null
                          : _buildArtifact,
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Save Optimized Artifact'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (widget.service == null) service.dispose();

    super.dispose();
  }
}
