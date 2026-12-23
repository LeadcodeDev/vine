import 'package:vine/vine.dart';

final class VineObjectRule implements VineRule {
  final Map<String, VineSchema> payload;
  final String? message;

  const VineObjectRule(this.payload, this.message);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final fieldValue = field.value;
    if (fieldValue is! Map) {
      final error = ctx.errorReporter.format('object', field, message, {});
      _reportObject(ctx, field, error);

      return;
    }

    final Map<String, dynamic> resultMap = {};
    bool shouldBreak = false;
    final currentField = VineField('', null);

    for (final entry in payload.entries) {
      if (shouldBreak) break;

      final key = entry.key;
      final schema = entry.value;

      currentField.reset(
          key, fieldValue.containsKey(key) ? fieldValue[key] : MissingValue());
      final isRequiredObject = schema is VineObject &&
          !(schema is VineObjectSchema && schema.isOptional);
      currentField.enter(field);

      if (isRequiredObject && !fieldValue.containsKey(key)) {
        final error = ctx.errorReporter.format('object', field, message, {});
        _reportObject(ctx, field, error);
      }

      schema.parse(ctx, currentField);
      if (currentField.value is! MissingValue) {
        resultMap[key] = currentField.value;
      }

      shouldBreak = ctx.errorReporter.hasError;
    }

    field.mutate(resultMap);
  }

  static void _reportObject(
      VineValidationContext ctx, VineFieldContext field, String error) {
    if (field.name.isEmpty && field.customKeys.isEmpty) {
      ctx.errorReporter.report('object', const [], error);
    } else {
      ctx.errorReporter.reportField('object', field, error);
    }
  }
}
