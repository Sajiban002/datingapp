import 'dart:io';

const _keepKeywords = [
  'ignore:',
  'ignore_for_file:',
];

bool _isLinterDirective(String line) {
  for (final kw in _keepKeywords) {
    if (line.contains(kw)) return true;
  }
  return false;
}

String _stripBlockComments(String src) {
  final buf = StringBuffer();
  var i = 0;
  var inSingle = false;
  var inDouble = false;
  var inTriple = false;
  while (i < src.length) {
    final c = src[i];
    final next = i + 1 < src.length ? src[i + 1] : '';

    if (!inSingle && !inDouble && i + 2 < src.length &&
        src.substring(i, i + 3) == '"""') {
      inTriple = !inTriple;
      buf.write(src.substring(i, i + 3));
      i += 3;
      continue;
    }
    if (inTriple) {
      buf.write(c);
      i++;
      continue;
    }

    if (!inSingle && !inDouble && c == r'\\') {
      buf.write(c);
      if (i + 1 < src.length) {
        buf.write(src[i + 1]);
        i += 2;
        continue;
      }
      i++;
      continue;
    }
    if (c == "'" && !inDouble) inSingle = !inSingle;
    if (c == '"' && !inSingle) inDouble = !inDouble;

    if (!inSingle && !inDouble && c == '/' && next == '*') {
      final end = src.indexOf('*/', i + 2);
      if (end == -1) break;
      i = end + 2;
      continue;
    }
    buf.write(c);
    i++;
  }
  return buf.toString();
}

int _findLineCommentStart(String line) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < line.length - 1; i++) {
    final c = line[i];
    if (c == r'\\') {
      i++;
      continue;
    }
    if (c == "'" && !inDouble) inSingle = !inSingle;
    if (c == '"' && !inSingle) inDouble = !inDouble;
    if (!inSingle && !inDouble && c == '/' && line[i + 1] == '/') {
      return i;
    }
  }
  return -1;
}

String _stripLineComments(String src) {
  final lines = src.split('\n');
  final out = <String>[];
  for (final line in lines) {
    final trimmed = line.trimLeft();

    if (trimmed.startsWith('//')) {
      if (_isLinterDirective(line)) {
        out.add(line);
      }
      continue;
    }

    final idx = _findLineCommentStart(line);
    if (idx != -1) {
      final commentPart = line.substring(idx);
      if (_isLinterDirective(commentPart)) {
        out.add(line);
      } else {
        final keep = line.substring(0, idx).trimRight();
        if (keep.isNotEmpty) out.add(keep);
      }
      continue;
    }

    out.add(line);
  }
  return out.join('\n');
}

String _collapseEmptyLines(String src) {
  return src.replaceAll(RegExp(r'\n{3,}'), '\n\n');
}

Future<void> _processFile(File f) async {
  final src = await f.readAsString();
  var out = _stripBlockComments(src);
  out = _stripLineComments(out);
  out = _collapseEmptyLines(out);
  if (out != src) {
    await f.writeAsString(out);
    stdout.writeln('cleaned: ${f.path}');
  }
}

Future<void> main() async {
  final roots = ['lib', 'tools'];
  for (final root in roots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        if (entity.path.endsWith('strip_comments.dart')) continue;
        await _processFile(entity);
      }
    }
  }
  stdout.writeln('done.');
}
