class InputTracker {
  static bool isComplete(String source) {
    var braces = 0;
    var parentheses = 0;
    var brackets = 0;

    var inString = false;
    var escaped = false;
    var lineComment = false;
    var blockComment = false;

    for (var index = 0; index < source.length; index++) {
      final current = source[index];

      final next = index + 1 < source.length ? source[index + 1] : '';

      if (lineComment) {
        if (current == '\n') {
          lineComment = false;
        }

        continue;
      }

      if (blockComment) {
        if (current == '*' && next == '/') {
          blockComment = false;
          index++;
        }

        continue;
      }

      if (inString) {
        if (escaped) {
          escaped = false;
          continue;
        }

        if (current == '\\') {
          escaped = true;
          continue;
        }

        if (current == '"') {
          inString = false;
        }

        continue;
      }

      if (current == '/' && next == '/') {
        lineComment = true;
        index++;
        continue;
      }

      if (current == '/' && next == '*') {
        blockComment = true;
        index++;
        continue;
      }

      if (current == '"') {
        inString = true;
        continue;
      }

      switch (current) {
        case '{':
          braces++;
          break;
        case '}':
          braces--;
          break;
        case '(':
          parentheses++;
          break;
        case ')':
          parentheses--;
          break;
        case '[':
          brackets++;
          break;
        case ']':
          brackets--;
          break;
      }

      if (braces < 0 || parentheses < 0 || brackets < 0) {
        return true;
      }
    }

    return !inString &&
        !blockComment &&
        braces == 0 &&
        parentheses == 0 &&
        brackets == 0;
  }
}
