class DocumentSearch {
  static List<int> matches(
    String source,
    String query, {
    bool caseSensitive = false,
  }) {
    if (query.isEmpty) return [];

    final pattern = RegExp(RegExp.escape(query), caseSensitive: caseSensitive);

    return pattern.allMatches(source).map((match) => match.start).toList();
  }

  static int next(
    String source,
    String query,
    int offset, {
    bool caseSensitive = false,
  }) {
    final results = matches(source, query, caseSensitive: caseSensitive);

    if (results.isEmpty) return -1;

    for (final index in results) {
      if (index >= offset) return index;
    }

    return results.first;
  }

  static String replaceAll(
    String source,
    String query,
    String replacement, {
    bool caseSensitive = false,
  }) {
    if (query.isEmpty) return source;

    return source.replaceAllMapped(
      RegExp(RegExp.escape(query), caseSensitive: caseSensitive),
      (_) => replacement,
    );
  }

  static int lineOffset(String source, int line) {
    final lines = source.split('\n');

    final target = line.clamp(1, lines.length).toInt();

    var offset = 0;

    for (var index = 0; index < target - 1; index++) {
      offset += lines[index].length + 1;
    }

    return offset;
  }
}
