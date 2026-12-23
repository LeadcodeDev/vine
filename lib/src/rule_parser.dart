import 'package:vine/vine.dart';

abstract interface class RuleParserContract {
  List<VineRule> get rules;
}

class RuleParser implements RuleParserContract {
  @override
  List<VineRule> rules;

  bool isNullable = false;
  bool isOptional = false;

  RuleParser(this.rules);

  void makeOptional() {
    final afterRequired = rules.lastIndexWhere(_isRequiredRule) + 1;
    rules = [
      ...rules.take(afterRequired),
      VineOptionalRule(),
      ...rules.skip(afterRequired),
    ];
    isOptional = true;
  }

  static bool _isRequiredRule(VineRule rule) =>
      rule is VineRequiredIfExistRule ||
      rule is VineRequiredIfAnyExistRule ||
      rule is VineRequiredIfMissingRule ||
      rule is VineRequiredIfAnyMissingRule;

  VineFieldContext parse(VineValidationContext ctx, VineFieldContext field) {
    for (int i = 0; i < rules.length; i++) {
      final rule = rules[i];
      final errorsBefore = ctx.errorReporter.errorCount;
      rule.handle(ctx, field);

      if (!field.canBeContinue) break;
      if (ctx.errorReporter.errorCount > errorsBefore) break;
    }

    return field;
  }
}
