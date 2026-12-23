const _tab = 0x09;
const _lineFeed = 0x0A;
const _carriageReturn = 0x0D;
const _space = 0x20;
const _doubleQuote = 0x22;
const _hyphen = 0x2D;
const _dot = 0x2E;
const _at = 0x40;
const _backslash = 0x5C;
const _underscore = 0x5F;
const _tilde = 0x7E;

final _atomSymbols = "!#\$%&'*+-/=?^_`{|}~".codeUnits.toSet();

String capitalize(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1).toLowerCase();
}

bool isEmailSimd(String input) {
  final length = input.length;
  int atIndex = -1;
  bool hasDotAfterAt = false;

  for (int i = 0; i < length; i++) {
    final codeUnit = input.codeUnitAt(i);
    if (codeUnit == _space) return false;
    if (atIndex == -1) {
      if (codeUnit == _at) atIndex = i;
    } else if (codeUnit == _dot) {
      hasDotAfterAt = true;
    }
  }

  return atIndex > 0 && hasDotAfterAt;
}

String normalizeEmailAddress(String email, {required bool lowercase}) {
  if (!_isEmailAddress(email)) return '';

  final parts = email.split('@');
  parts[1] = parts[1].toLowerCase();
  if (lowercase) parts[0] = parts[0].toLowerCase();

  if (parts[1] == 'gmail.com' || parts[1] == 'googlemail.com') {
    if (!lowercase) parts[0] = parts[0].toLowerCase();
    parts[0] = parts[0].replaceAll('.', '').split('+')[0];
    parts[1] = 'gmail.com';
  }

  return parts.join('@');
}

bool _isEmailAddress(String input) {
  final text = input.toLowerCase();
  final localEnd =
      text.startsWith('"') ? _quotedLocalEnd(text) : _dotAtomEnd(text);
  if (localEnd < 0 || localEnd >= text.length) return false;
  if (text.codeUnitAt(localEnd) != _at) return false;

  return _isDomain(text, localEnd + 1);
}

int _dotAtomEnd(String text) {
  final length = text.length;
  int i = 0;

  while (true) {
    final atomStart = i;
    while (i < length && _isAtomText(text.codeUnitAt(i))) {
      i++;
    }
    if (i == atomStart) return -1;
    if (i == length || text.codeUnitAt(i) != _dot) return i;
    i++;
  }
}

int _quotedLocalEnd(String text) {
  final length = text.length;
  int i = 1;

  while (i < length) {
    i = _foldingWhitespaceEnd(text, i);
    if (i < 0 || i == length) return -1;

    final codeUnit = text.codeUnitAt(i);
    if (codeUnit == _doubleQuote) return i + 1;
    if (codeUnit == _backslash) {
      if (i + 1 == length || !_isQuotedPairText(text.codeUnitAt(i + 1))) {
        return -1;
      }
      i += 2;
    } else if (_isQuotedText(codeUnit)) {
      i++;
    } else {
      return -1;
    }
  }

  return -1;
}

int _foldingWhitespaceEnd(String text, int start) {
  final length = text.length;
  int i = start;
  while (i < length && _isBlank(text.codeUnitAt(i))) {
    i++;
  }

  final hasLineBreak = i + 1 < length &&
      text.codeUnitAt(i) == _carriageReturn &&
      text.codeUnitAt(i + 1) == _lineFeed;
  if (!hasLineBreak) return i;

  final afterLineBreak = i + 2;
  i = afterLineBreak;
  while (i < length && _isBlank(text.codeUnitAt(i))) {
    i++;
  }

  return i == afterLineBreak ? -1 : i;
}

bool _isDomain(String text, int start) {
  final length = text.length;
  if (start >= length) return false;
  if (!_isLabelEdge(text.codeUnitAt(start))) return false;
  if (!_isTopLevelEdge(text.codeUnitAt(length - 1))) return false;

  bool hasLabelSeparator = false;
  for (int i = start; i < length; i++) {
    final codeUnit = text.codeUnitAt(i);
    if (!_isDomainText(codeUnit)) return false;
    if (codeUnit == _dot &&
        i > start &&
        i + 1 < length &&
        _isLabelEdge(text.codeUnitAt(i - 1)) &&
        _isTopLevelEdge(text.codeUnitAt(i + 1))) {
      hasLabelSeparator = true;
    }
  }

  return hasLabelSeparator;
}

bool _isBlank(int codeUnit) => codeUnit == _space || codeUnit == _tab;

bool _isLowerLetter(int codeUnit) => codeUnit >= 0x61 && codeUnit <= 0x7A;

bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

bool _isWideText(int codeUnit) =>
    (codeUnit >= 0xA0 && codeUnit <= 0xD7FF) ||
    (codeUnit >= 0xF900 && codeUnit <= 0xFDCF) ||
    (codeUnit >= 0xFDF0 && codeUnit <= 0xFFEF);

bool _isAtomText(int codeUnit) =>
    _isLowerLetter(codeUnit) ||
    _isDigit(codeUnit) ||
    _isWideText(codeUnit) ||
    _atomSymbols.contains(codeUnit);

bool _isQuotedText(int codeUnit) =>
    (codeUnit >= 0x01 && codeUnit <= 0x08) ||
    codeUnit == 0x0B ||
    codeUnit == 0x0C ||
    (codeUnit >= 0x0E && codeUnit <= 0x1F) ||
    codeUnit == 0x21 ||
    (codeUnit >= 0x23 && codeUnit <= 0x5B) ||
    (codeUnit >= 0x5D && codeUnit <= 0x7F) ||
    _isWideText(codeUnit);

bool _isQuotedPairText(int codeUnit) =>
    (codeUnit >= 0x01 && codeUnit <= 0x09) ||
    codeUnit == 0x0B ||
    codeUnit == 0x0C ||
    (codeUnit >= 0x0D && codeUnit <= 0x7F) ||
    _isWideText(codeUnit);

bool _isTopLevelEdge(int codeUnit) =>
    _isLowerLetter(codeUnit) || _isWideText(codeUnit);

bool _isLabelEdge(int codeUnit) =>
    _isTopLevelEdge(codeUnit) || _isDigit(codeUnit);

bool _isDomainText(int codeUnit) =>
    _isLabelEdge(codeUnit) ||
    codeUnit == _hyphen ||
    codeUnit == _dot ||
    codeUnit == _underscore ||
    codeUnit == _tilde;
