const _space = 0x20;
const _at = 0x40;
const _dot = 0x2E;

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
