import 'package:flutter/material.dart';

import 'completion_engine.dart';

Future<CompletionItem?> showCompletionDialog(
  BuildContext context,
  List<CompletionItem> suggestions,
) {
  return showDialog<CompletionItem>(
    context: context,
    builder: (context) {
      return SimpleDialog(
        title: const Text('Flexx suggestions'),
        children: [
          SizedBox(
            width: 440,
            height: 320,
            child: suggestions.isEmpty
                ? const Center(child: Text('No matching suggestions'))
                : ListView.builder(
                    itemCount: suggestions.length,
                    itemBuilder: (context, index) {
                      final item = suggestions[index];

                      return ListTile(
                        dense: true,
                        leading: Icon(switch (item.kind) {
                          CompletionKind.function => Icons.functions,
                          CompletionKind.builtin => Icons.functions,
                          CompletionKind.constant => Icons.lock_outline,
                          CompletionKind.module => Icons.extension_outlined,
                          CompletionKind.keyword => Icons.code,
                          CompletionKind.variable => Icons.data_object,
                        }, size: 18),
                        title: Text(
                          item.name,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                        trailing: Text(
                          item.kind.name,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}
