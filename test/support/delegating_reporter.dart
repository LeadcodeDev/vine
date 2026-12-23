import 'package:vine/vine.dart';

class DelegatingReporter implements VineErrorReporter {
  final _delegate = SimpleErrorReporter({});

  @override
  List<Map<String, Object>> get errors => _delegate.errors;

  @override
  bool get hasError => _delegate.hasError;

  @override
  set hasError(bool value) => _delegate.hasError = value;

  @override
  int get errorCount => _delegate.errorCount;

  @override
  bool hasErrorForField(String fieldName) =>
      _delegate.hasErrorForField(fieldName);

  @override
  String format(String rule, VineFieldContext field, String? message,
          Map<String, dynamic> options) =>
      _delegate.format(rule, field, message, options);

  @override
  void report(String rule, List<String> keys, String message) =>
      _delegate.report(rule, keys, message);

  @override
  void reportField(String rule, VineFieldContext field, String message) =>
      _delegate.reportField(rule, field, message);

  @override
  Exception createError(Map<String, dynamic> message) =>
      _delegate.createError(message);

  @override
  void clear() => _delegate.clear();

  @override
  void rollbackTo(int errorCount) => _delegate.rollbackTo(errorCount);
}
