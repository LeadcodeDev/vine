import 'package:vine/src/contracts/vine.dart';

final class VineValidatorContext<T extends VineErrorReporter>
    implements VineValidationContext<T> {
  @override
  final T errorReporter;

  @override
  dynamic data;

  @override
  Map<String, dynamic> getFieldContext(List<String> keys) {
    dynamic current = data;
    Map context = current is Map ? current : const {};
    for (final key in keys) {
      current = switch (current) {
        List values => values.elementAtOrNull(int.tryParse(key) ?? -1),
        Map values => values[key],
        _ => null,
      };
      if (current is Map) context = current;
    }

    return context is Map<String, dynamic> ? context : context.cast();
  }

  VineValidatorContext(this.errorReporter, this.data);
}

final class VineField implements VineFieldContext {
  List<String> _customKeys = [];
  VineFieldContext? _parent;
  bool _isLocatedByParent = false;

  String? _name;
  int _index = 0;
  bool _isListElement = false;

  @override
  List<String> get customKeys {
    if (_isLocatedByParent) {
      _customKeys = _pathOf(_parent!);
      _isLocatedByParent = false;
    }
    return _customKeys;
  }

  set customKeys(List<String> keys) {
    _isLocatedByParent = false;
    _customKeys = keys;
  }

  @override
  String get name => _name ??= _index.toString();

  @override
  set name(String name) {
    _name = name;
    _isListElement = false;
  }

  static String labelOf(VineFieldContext field) {
    if (field is! VineField || !field._isListElement) return field.name;
    return labelOf(field._parent!);
  }

  @override
  dynamic value;

  @override
  bool canBeContinue = true;

  @override
  bool isUnion = false;

  VineField(String this._name, this.value);

  VineField.sameLocation(VineField other)
      : _customKeys = other._customKeys,
        _parent = other._parent,
        _isLocatedByParent = other._isLocatedByParent,
        _name = other._name,
        _index = other._index,
        _isListElement = other._isListElement,
        value = other.value;

  @pragma('vm:prefer-inline')
  void enter(VineFieldContext parent) {
    _parent = parent;
    _isLocatedByParent = true;
  }

  @pragma('vm:prefer-inline')
  void moveToIndex(int index) {
    _index = index;
    _name = null;
    _isListElement = true;
  }

  @pragma('vm:prefer-inline')
  void reset(String name, dynamic value) {
    this.name = name;
    this.value = value;
    canBeContinue = true;
    isUnion = false;
    _isLocatedByParent = false;
    if (_customKeys.isNotEmpty) _customKeys = [];
  }

  @override
  void mutate(dynamic value) {
    this.value = value;
  }

  static List<String> _pathOf(VineFieldContext field) {
    final isRoot = field.name.isEmpty && field.customKeys.isEmpty;
    return isRoot ? [] : [...field.customKeys, field.name];
  }
}
