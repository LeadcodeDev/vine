import 'package:vine/src/contracts/vine.dart';
import 'package:vine/src/exceptions/validation_exception.dart';
import 'package:vine/src/field.dart';
import 'package:vine/src/mapped_errors.dart';

class SimpleErrorReporter implements VineErrorReporter {
  final Map<String, String> _errorMessages;

  @override
  final List<Map<String, Object>> errors = [];

  final Set<String> _errorFieldNames = {};

  SimpleErrorReporter(this._errorMessages);

  @override
  bool hasError = false;

  @override
  int errorCount = 0;

  @override
  bool hasErrorForField(String fieldName) =>
      _errorFieldNames.contains(fieldName);

  @override
  String format(String rule, VineFieldContext field, String? message,
      Map<String, dynamic> options) {
    final name = VineField.labelOf(field);
    final String template =
        message ?? _errorMessages[name] ?? mappedErrors[rule]!;

    int open = template.indexOf('{');
    if (open == -1) return template;

    String text = '';
    int copied = 0;
    while (open != -1) {
      final close = _placeholderEnd(template, open + 1);
      if (close == -1) {
        open = template.indexOf('{', open + 1);
        continue;
      }

      final key = template.substring(open + 1, close);
      final isOption = options.containsKey(key);
      if (isOption || key == 'name' || key == 'value') {
        final content = isOption
            ? options[key]
            : key == 'name'
                ? name
                : field.value;
        text = '$text${template.substring(copied, open)}$content';
        copied = close + 1;
      }
      open = template.indexOf('{', close + 1);
    }

    return '$text${template.substring(copied)}';
  }

  static int _placeholderEnd(String template, int start) {
    for (int i = start; i < template.length; i++) {
      final codeUnit = template.codeUnitAt(i);
      if (codeUnit == 0x7D) return i == start ? -1 : i;
      if (!_isWordText(codeUnit)) return -1;
    }
    return -1;
  }

  static bool _isWordText(int codeUnit) =>
      (codeUnit >= 0x61 && codeUnit <= 0x7A) ||
      (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
      (codeUnit >= 0x30 && codeUnit <= 0x39) ||
      codeUnit == 0x5F;

  @override
  void report(String rule, List<String> keys, String message) {
    hasError = true;
    errorCount++;
    final fieldPath = keys.isNotEmpty ? keys.join('.') : null;
    if (fieldPath != null) _errorFieldNames.add(fieldPath);
    errors.add({
      'message': message,
      'rule': rule,
      if (fieldPath != null) 'field': fieldPath,
    });
  }

  @override
  void reportField(String rule, VineFieldContext field, String message) {
    hasError = true;
    errorCount++;
    final keys = field.customKeys;
    final name = field.name;

    String fieldPath;
    if (keys.isEmpty) {
      fieldPath = name;
    } else {
      final buffer = StringBuffer();
      for (int i = 0; i < keys.length; i++) {
        buffer.write(keys[i]);
        buffer.write('.');
      }
      buffer.write(name);
      fieldPath = buffer.toString();
    }

    _errorFieldNames.add(fieldPath);
    errors.add({
      'message': message,
      'rule': rule,
      'field': fieldPath,
    });
  }

  @override
  Exception createError(Map<String, dynamic> message) {
    return VineValidationException(message);
  }

  @override
  void rollbackTo(int targetCount) {
    while (errors.length > targetCount) {
      final removed = errors.removeLast();
      final field = removed['field'];
      if (field is String) {
        _errorFieldNames.remove(field);
      }
    }
    errorCount = errors.length;
    if (errors.isEmpty) {
      hasError = false;
    }
  }

  @override
  @pragma('vm:prefer-inline')
  void clear() {
    if (hasError) {
      errors.clear();
      _errorFieldNames.clear();
      hasError = false;
      errorCount = 0;
    }
  }
}
