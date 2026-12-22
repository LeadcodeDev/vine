import 'package:vine/src/compiler.dart';
import 'package:vine/src/contracts/rule.dart';
import 'package:vine/src/contracts/schema.dart';
import 'package:vine/src/contracts/vine.dart';
import 'package:vine/src/error_reporter.dart';
import 'package:vine/src/exceptions/validation_exception.dart';
import 'package:vine/src/field.dart';
import 'package:vine/src/introspection.dart';
import 'package:vine/src/rules/any_rule.dart';
import 'package:vine/src/rules/array_rule.dart';
import 'package:vine/src/rules/boolean_rule.dart';
import 'package:vine/src/rules/date_rule.dart';
import 'package:vine/src/rules/enum_rule.dart';
import 'package:vine/src/rules/number_rule.dart';
import 'package:vine/src/rules/object_rule.dart';
import 'package:vine/src/rules/string_rule.dart';
import 'package:vine/src/rules/union_rule.dart';
import 'package:vine/src/schema/any_schema.dart';
import 'package:vine/src/schema/array_schema.dart';
import 'package:vine/src/schema/boolean_schema.dart';
import 'package:vine/src/schema/date_schema.dart';
import 'package:vine/src/schema/enum_schema.dart';
import 'package:vine/src/schema/number_schema.dart';
import 'package:vine/src/schema/object/group_schema.dart';
import 'package:vine/src/schema/object/object_schema.dart';
import 'package:vine/src/schema/string_schema.dart';
import 'package:vine/src/schema/union_schema.dart';

final class Vine {
  VineErrorReporter Function(Map<String, String> errors) errorReporter =
      SimpleErrorReporter.new;

  VineObject object(Map<String, VineSchema> payload, {String? message}) {
    final List<VineRule> rules = [];
    rules.add(VineObjectRule(payload, message));
    return VineObjectSchema(payload, rules);
  }

  VineGroup group(Function(VineGroupSchema) builder) {
    final List<VineRule> rules = [];
    final group = VineGroupSchema(rules);

    builder(group);
    return group;
  }

  VineString string({String? message}) {
    final List<VineRule> rules = [];
    rules.add(VineStringRule(message));

    return VineStringSchema(rules);
  }

  VineNumber number({String? message}) {
    final List<VineRule> rules = [];
    rules.add(VineNumberRule(message));

    return VineNumberSchema(rules);
  }

  VineBoolean boolean({bool includeLiteral = false, String? message}) {
    final List<VineRule> rules = [];

    rules.add(VineBooleanRule(includeLiteral, message));
    return VineBooleanSchema(rules);
  }

  VineAny any() {
    final List<VineRule> rules = [];

    rules.add(VineAnyRule());
    return VineAnySchema(rules);
  }

  VineEnum enumerate<T extends VineEnumerable>(List<T> source) {
    final List<VineRule> rules = [];

    rules.add(VineEnumRule<T>(source));
    return VineEnumSchema<T>(rules, source);
  }

  VineArray array(VineSchema schema) {
    final List<VineRule> rules = [];

    rules.add(VineArrayRule(schema));
    return VineArraySchema(rules);
  }

  VineUnion union(List<VineSchema> schemas) {
    final List<VineRule> rules = [];
    rules.add(VineUnionRule(schemas));

    return VineUnionSchema(rules, schemas);
  }

  VineDate date({String? message}) {
    final List<VineRule> rules = [];

    rules.add(VineDateRule(message));
    return VineDateSchema(rules);
  }

  Validator compile(VineSchema schema,
      {Map<String, String> errors = const {}}) {
    return Validator(schema.clone(), errors);
  }

  Map<String, dynamic> validate(Map<String, dynamic> data, VineSchema schema) {
    final reporter = errorReporter({});

    final validatorContext = VineValidatorContext(reporter, data);
    final field = VineField('', data);
    schema.parse(validatorContext, field);

    if (reporter.hasError) {
      throw reporter.createError({'errors': reporter.errors});
    }

    return field.value;
  }

  OpenApiReporter get openApi => OpenApiReporter();
}

final class Validator implements VineValidatorContract {
  final VineSchema _schema;
  final Map<String, String> errors;
  final reporter = vine.errorReporter({});
  late final _validatorContext = VineValidatorContext(reporter, null);
  final _rootField = VineField('', null);
  late final CompiledValidatorFn _compiled;

  Validator(this._schema, this.errors) {
    final r = reporter;
    _compiled =
        SchemaCompiler.compile(_schema, r is SimpleErrorReporter ? r : null);
  }

  VineSchema get schema => _schema;

  (VineValidationException?, T?) tryValidate<T>(dynamic data) {
    try {
      reporter.clear();
      _validatorContext.data = data;
      _rootField.reset('', data);

      _compiled(_validatorContext, _rootField);

      if (reporter.hasError) {
        final error =
            reporter.createError({'errors': List.of(reporter.errors)});
        final needsStackTrace = error is Error;
        if (error is VineValidationException && !needsStackTrace) {
          return (error, null);
        }
        throw error;
      }

      final result = _rootField.value;
      return (null, result);
    } on VineValidationException catch (exception) {
      return (exception, null);
    }
  }

  T validate<T>(dynamic data) {
    reporter.clear();
    _validatorContext.data = data;
    _rootField.reset('', data);

    _compiled(_validatorContext, _rootField);

    if (reporter.hasError) {
      throw reporter.createError({'errors': List.of(reporter.errors)});
    }

    return _rootField.value;
  }
}

final vine = Vine();
