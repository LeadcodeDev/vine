import 'package:vine/src/contracts/rule.dart';
import 'package:vine/src/contracts/vine.dart';

bool _isAbsent(VineFieldContext field) =>
    field.value == null || field.value is MissingValue;

final class VineNullableRule implements VineRule {
  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    if (field.value == null) {
      field.canBeContinue = false;
    }
  }
}

final class VineOptionalRule implements VineRule {
  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    if (field.value is MissingValue) {
      field.canBeContinue = false;
    }
  }
}

final class VineRequiredIfExistRule implements VineRule {
  final List<String> values;

  const VineRequiredIfExistRule(this.values);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final currentContext = ctx.getFieldContext(field.customKeys);
    List<bool> matchs = [];

    for (final value in values) {
      matchs.add(currentContext.containsKey(value));
    }

    if (!matchs.contains(false) && _isAbsent(field)) {
      final error =
          ctx.errorReporter.format('requiredIfExists', field, null, {});
      ctx.errorReporter.reportField('requiredIfExists', field, error);

      field.canBeContinue = false;
    }
  }
}

final class VineRequiredIfAnyExistRule implements VineRule {
  final List<String> values;

  const VineRequiredIfAnyExistRule(this.values);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final currentContext = ctx.getFieldContext(field.customKeys);
    bool hasMatch = false;

    for (final value in values) {
      if (currentContext.containsKey(value)) {
        hasMatch = true;
        break;
      }
    }

    if (hasMatch && _isAbsent(field)) {
      final error =
          ctx.errorReporter.format('requiredIfExistsAny', field, null, {});
      ctx.errorReporter.reportField('requiredIfExistsAny', field, error);

      field.canBeContinue = false;
    }
  }
}

final class VineRequiredIfMissingRule implements VineRule {
  final List<String> values;

  const VineRequiredIfMissingRule(this.values);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final currentContext = ctx.getFieldContext(field.customKeys);
    List<bool> matchs = [];

    for (final value in values) {
      matchs.add(currentContext.containsKey(value));
    }

    if (!matchs.contains(true) && _isAbsent(field)) {
      final error =
          ctx.errorReporter.format('requiredIfMissing', field, null, {});
      ctx.errorReporter.reportField('requiredIfMissing', field, error);

      field.canBeContinue = false;
    }
  }
}

final class VineRequiredIfAnyMissingRule implements VineRule {
  final List<String> values;

  const VineRequiredIfAnyMissingRule(this.values);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final currentContext = ctx.getFieldContext(field.customKeys);
    bool hasMatch = false;

    for (final value in values) {
      if (currentContext.containsKey(value)) {
        hasMatch = true;
        break;
      }
    }

    if (!hasMatch && _isAbsent(field)) {
      final error =
          ctx.errorReporter.format('requiredIfMissingAny', field, null, {});
      ctx.errorReporter.reportField('requiredIfMissingAny', field, error);

      field.canBeContinue = false;
    }
  }
}

final class VineTransformRule implements VineRule {
  final Function(VineValidationContext, VineFieldContext) fn;

  const VineTransformRule(this.fn);

  @override
  void handle(VineValidationContext ctx, VineFieldContext field) {
    final result = fn(ctx, field);
    field.mutate(result);
  }
}
