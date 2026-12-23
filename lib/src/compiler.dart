import 'package:vine/src/contracts/vine.dart';
import 'package:vine/src/error_reporter.dart';
import 'package:vine/src/field.dart';
import 'package:vine/src/helper.dart';
import 'package:vine/src/mapped_errors.dart';
import 'package:vine/src/rules/any_rule.dart';
import 'package:vine/src/rules/array_rule.dart';
import 'package:vine/src/rules/basic_rule.dart';
import 'package:vine/src/rules/boolean_rule.dart';
import 'package:vine/src/rules/date_rule.dart';
import 'package:vine/src/rules/enum_rule.dart';
import 'package:vine/src/rules/group_object_rule.dart';
import 'package:vine/src/rules/number_rule.dart';
import 'package:vine/src/rules/object_rule.dart';
import 'package:vine/src/rules/string_rule.dart';
import 'package:vine/src/rules/union_rule.dart';
import 'package:vine/src/contracts/rule.dart';
import 'package:vine/src/contracts/schema.dart';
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
import 'package:string_validator/string_validator.dart';

typedef CompiledValidatorFn = void Function(
    VineValidationContext ctx, VineFieldContext field);

class SchemaCompiler {
  static CompiledValidatorFn compile(VineSchema schema,
      [SimpleErrorReporter? reporter]) {
    return _compileSchema(schema, reporter);
  }

  static CompiledValidatorFn _compileSchema(VineSchema schema,
      [SimpleErrorReporter? reporter]) {
    return switch (schema) {
      VineObjectSchema() => _compileObject(schema, reporter),
      VineArraySchema() => _compileArray(schema, reporter),
      VineUnionSchema() => _compileUnion(schema, reporter),
      VineGroupSchema() => _compileGroup(schema, reporter),
      VineStringSchema() => _compileRules(schema.rules),
      VineNumberSchema() => _compileRules(schema.rules),
      VineBooleanSchema() => _compileRules(schema.rules),
      VineDateSchema() => _compileRules(schema.rules),
      VineEnumSchema() => _compileRules(schema.rules),
      VineAnySchema() => _compileRules(schema.rules),
      _ => (ctx, field) => schema.parse(ctx, field),
    };
  }

  // ---------------------------------------------------------------------------
  // Object compilation
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileObject(VineObjectSchema schema,
      [SimpleErrorReporter? reporter, _ObjectShape? shape]) {
    final properties = schema.properties;
    final int length = properties.length;
    final keys = properties.keys.toList(growable: false);
    final schemas = properties.values.toList(growable: false);
    final compiledChildren = List<CompiledValidatorFn>.generate(
      length,
      (i) => _compileSchema(schemas[i], reporter),
      growable: false,
    );
    // Pre-compute child types for customKeys handling (mirrors VineObjectRule behavior)
    // 0 = normal, 1 = VineArray, 2 = VineObject
    final childTypes = List<int>.generate(length, (i) {
      final s = schemas[i];
      if (s is VineArraySchema) return 1;
      if (s is VineObjectSchema) return 2;
      return 0;
    }, growable: false);

    // Check if any child has a non-zero type (needs customKeys handling)
    final hasComplexChildren = childTypes.any((t) => t != 0);

    // Find object rule for custom message
    final objectRule = schema.rules.whereType<VineObjectRule>().firstOrNull;
    final objectMsg = objectRule?.message ?? mappedErrors['object']!;

    // Compile group rules
    final groupRules = schema.rules.whereType<VineObjectGroupRule>().toList();
    final compiledGroups = groupRules.isNotEmpty
        ? groupRules.map(_compileGroupRule).toList(growable: false)
        : const <_CompiledGroupRule>[];
    final otherwiseRule =
        schema.rules.whereType<VineObjectOtherwiseRule>().firstOrNull;

    // Pre-compile any prepended rules (nullable, optional, requiredIf*)
    final prependedRules = <CompiledValidatorFn>[];
    for (final rule in schema.rules) {
      if (rule is VineNullableRule ||
          rule is VineOptionalRule ||
          rule is VineRequiredIfExistRule ||
          rule is VineRequiredIfAnyExistRule ||
          rule is VineRequiredIfMissingRule ||
          rule is VineRequiredIfAnyMissingRule) {
        prependedRules.add(_compileRule(rule));
      }
    }

    // Compile any transform rules
    final transformRules = schema.rules
        .whereType<VineTransformRule>()
        .map(_compileRule)
        .toList(growable: false);

    final hasPrepended = prependedRules.isNotEmpty;
    final hasGroups = compiledGroups.isNotEmpty;
    final hasTransforms = transformRules.isNotEmpty;

    // Pre-allocate a reusable VineField (captured in closure, reused across calls)
    final currentField = VineField('', null);

    // Fast path: simple flat object with no groups, no transforms, no prepended rules, no complex children
    if (!hasPrepended && !hasGroups && !hasTransforms && !hasComplexChildren) {
      // Pre-allocate a result map template with known keys
      final templateMap = <String, dynamic>{for (final k in keys) k: null};

      // Check if ALL children are simple leaf schemas (string/number/boolean/date/enum/any)
      // that don't need customKeys on the happy path
      final allLeafChildren = !schemas.any((s) =>
          s is VineObjectSchema ||
          s is VineArraySchema ||
          s is VineUnionSchema ||
          s is VineGroupSchema);

      if (allLeafChildren) {
        // Check if any child rule needs field context (sameAs, notSameAs, confirmed, etc.)
        bool needsCustomKeys = false;
        for (final s in schemas) {
          final rules = _builtInLeafRules(s);
          if (rules == null) {
            needsCustomKeys = true;
            break;
          }
          for (final r in rules) {
            if (r is VineSameAsRule ||
                r is VineNotSameAsRule ||
                r is VineConfirmedRule ||
                r is VineRequiredIfExistRule ||
                r is VineRequiredIfAnyExistRule ||
                r is VineRequiredIfMissingRule ||
                r is VineRequiredIfAnyMissingRule) {
              needsCustomKeys = true;
              break;
            }
          }
          if (needsCustomKeys) break;
        }

        if (!needsCustomKeys) {
          // Check if any child has nullable/optional (need safe null handling)
          bool anyChildNullSensitive = false;
          for (final s in schemas) {
            final rules = _getRulesFromLeafSchema(s);
            if (rules
                .any((r) => r is VineNullableRule || r is VineOptionalRule)) {
              anyChildNullSensitive = true;
              break;
            }
          }

          // Check if all children are pure (no mutations)
          bool childrenArePure = true;
          for (final s in schemas) {
            final rules = _getRulesFromLeafSchema(s);
            if (!rules.every(_isNonMutatingRule)) {
              childrenArePure = false;
              break;
            }
          }

          if (childrenArePure) {
            final inlineKinds = List<_InlineKind>.generate(
                length, (i) => _getInlineKind(schemas[i]),
                growable: false);
            final inlineMsgs = List<String?>.generate(
                length, (i) => _getInlineMsg(schemas[i]),
                growable: false);
            shape?.ignoresPathWhenValueIsMap = true;
            return _compileMonomorphicFlatPure(
                keys,
                compiledChildren,
                length,
                objectMsg,
                !anyChildNullSensitive,
                inlineKinds,
                inlineMsgs,
                reporter);
          }

          return _compileMonomorphicFlat(keys, compiledChildren, length,
              objectMsg, !anyChildNullSensitive);
        }
      }

      return (VineValidationContext ctx, VineFieldContext field) {
        final fieldValue = field.value;
        if (fieldValue is! Map) {
          ctx.errorReporter.reportField('object', field, objectMsg);
          return;
        }

        final reusable = _isReusable(fieldValue, length);
        var copy = reusable ? null : Map<String, dynamic>.of(templateMap);
        int knownKeys = 0;
        final parentKeys = field.customKeys;

        for (int i = 0; i < length; i++) {
          final key = keys[i];
          final raw = _read(fieldValue, key);
          if (!identical(raw, _missingValue)) knownKeys++;
          currentField.name = key;
          currentField.value = raw;
          currentField.canBeContinue = true;

          _copyKeys(currentField.customKeys, parentKeys);

          compiledChildren[i](ctx, currentField);
          final value = currentField.value;
          if (copy != null) {
            _store(copy, key, value);
          } else if (!identical(value, raw)) {
            copy = _copyWithChange(fieldValue, key, value);
          }

          if (ctx.errorReporter.hasError) break;
        }

        if (reusable && fieldValue.length != knownKeys) {
          copy = _copyKnownKeys(copy ?? fieldValue, templateMap, keys);
        }
        if (copy != null) field.mutate(copy);
      };
    }

    // Semi-fast path: no groups, no transforms, no prepended, but has complex children
    if (!hasPrepended && !hasGroups && !hasTransforms) {
      // Check if recursively pure (all children at all levels are non-mutating)
      if (schemas.every(_isRecursivelyPure)) {
        // Try flattening nested pure objects into a single closure
        if (!childTypes.contains(1)) {
          final flatFields = _flattenPureObject(schema, 0, const []);
          if (flatFields != null) {
            return _compileFlattenedPure(flatFields, objectMsg, reporter);
          }
        }
        final semiFastChildNeedsSafeNull = List<bool>.generate(length, (i) {
          if (schemas[i] is VineObjectSchema || schemas[i] is VineArraySchema) {
            return true;
          }
          final rules = _getRulesFromLeafSchema(schemas[i]);
          return rules
              .any((r) => r is VineNullableRule || r is VineOptionalRule);
        }, growable: false);
        return _compileSemiFastPure(keys, compiledChildren, childTypes, length,
            objectMsg, semiFastChildNeedsSafeNull);
      }

      final templateMap = <String, dynamic>{for (final k in keys) k: null};

      return (VineValidationContext ctx, VineFieldContext field) {
        final fieldValue = field.value;
        if (fieldValue is! Map) {
          ctx.errorReporter.reportField('object', field, objectMsg);
          return;
        }

        final reusable = _isReusable(fieldValue, length);
        var copy = reusable ? null : Map<String, dynamic>.of(templateMap);
        int knownKeys = 0;
        final parentKeysLength = field.customKeys.length;

        for (int i = 0; i < length; i++) {
          final key = keys[i];
          final raw = _read(fieldValue, key);
          if (!identical(raw, _missingValue)) knownKeys++;
          currentField.name = key;
          currentField.value = raw;
          currentField.canBeContinue = true;
          _copyKeys(currentField.customKeys, field.customKeys);

          final childType = childTypes[i];
          if (childType == 1) {
            field.customKeys.add(key);
          } else if (childType == 2) {
            currentField.customKeys.add(key);
            field.customKeys.add(key);
          }

          compiledChildren[i](ctx, currentField);
          final value = currentField.value;
          if (copy != null) {
            _store(copy, key, value);
          } else if (!identical(value, raw)) {
            copy = _copyWithChange(fieldValue, key, value);
          }

          if (ctx.errorReporter.hasError) break;
        }

        _resizeKeys(field.customKeys, parentKeysLength);
        if (reusable && fieldValue.length != knownKeys) {
          copy = _copyKnownKeys(copy ?? fieldValue, templateMap, keys);
        }
        if (copy != null) field.mutate(copy);
      };
    }

    // Generic path: with prepended rules, groups, or transforms
    final genericTemplateMap = <String, dynamic>{for (final k in keys) k: null};
    final alwaysCopies = hasGroups || hasTransforms;

    return (VineValidationContext ctx, VineFieldContext field) {
      // Run prepended rules (nullable, optional, requiredIf*)
      for (int p = 0; p < prependedRules.length; p++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        prependedRules[p](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      final fieldValue = field.value;
      if (fieldValue is! Map) {
        ctx.errorReporter.reportField('object', field, objectMsg);
        return;
      }

      final reusable = !alwaysCopies && _isReusable(fieldValue, length);
      var copy = reusable ? null : Map<String, dynamic>.of(genericTemplateMap);
      int knownKeys = 0;
      final parentKeysLength = field.customKeys.length;

      for (int i = 0; i < length; i++) {
        final key = keys[i];
        final raw = _read(fieldValue, key);
        if (!identical(raw, _missingValue)) knownKeys++;
        currentField.name = key;
        currentField.value = raw;
        currentField.canBeContinue = true;
        currentField.isUnion = false;
        _copyKeys(currentField.customKeys, field.customKeys);

        final childType = childTypes[i];
        if (childType == 1) {
          // VineArray: add key to parent customKeys
          field.customKeys.add(key);
        } else if (childType == 2) {
          // VineObject: add key to both currentField and parent customKeys
          if (!fieldValue.containsKey(key)) {
            ctx.errorReporter.reportField('object', field, objectMsg);
          }
          currentField.customKeys.add(key);
          field.customKeys.add(key);
        }

        compiledChildren[i](ctx, currentField);
        final value = currentField.value;
        if (copy != null) {
          _store(copy, key, value);
        } else if (!identical(value, raw)) {
          copy = _copyWithChange(fieldValue, key, value);
        }

        if (ctx.errorReporter.hasError) break;
      }

      _resizeKeys(field.customKeys, parentKeysLength);

      if (reusable && fieldValue.length != knownKeys) {
        copy = _copyKnownKeys(copy ?? fieldValue, genericTemplateMap, keys);
      }
      if (copy == null) return;

      // Run compiled group rules
      for (int g = 0; g < compiledGroups.length; g++) {
        final group = compiledGroups[g];
        if (group.condition(ctx.data as Map<String, dynamic>)) {
          final groupKeys = group.keys;
          final groupChildren = group.compiledChildren;
          for (int j = 0; j < groupKeys.length; j++) {
            final key = groupKeys[j];
            final raw = fieldValue[key];
            currentField.name = key;
            currentField.value = (raw == null && !fieldValue.containsKey(key))
                ? _missingValue
                : raw;
            currentField.canBeContinue = true;
            currentField.isUnion = false;
            _copyKeys(currentField.customKeys, field.customKeys);

            groupChildren[j](ctx, currentField);
            _store(copy, key, currentField.value);

            if (ctx.errorReporter.hasError) {
              break;
            }
          }
        } else if (otherwiseRule != null && g == compiledGroups.length - 1) {
          otherwiseRule.fn(ctx, field);
        }
      }

      field.mutate(copy);

      // Run transform rules
      for (int t = 0; t < transformRules.length; t++) {
        transformRules[t](ctx, field);
      }
    };
  }

  static final _missingValue = MissingValue();

  @pragma('vm:prefer-inline')
  static dynamic _read(Map source, String key) {
    final value = source[key];
    return value == null && !source.containsKey(key) ? _missingValue : value;
  }

  @pragma('vm:prefer-inline')
  static bool _isReusable(Map source, int knownKeys) =>
      source.length <= knownKeys && source is Map<String, dynamic>;

  static Map<String, dynamic> _copyWithChange(
      Map source, String key, dynamic value) {
    final copy = Map<String, dynamic>.of(source as Map<String, dynamic>);
    _store(copy, key, value);
    return copy;
  }

  static Map<String, dynamic> _copyKnownKeys(
      Map source, Map<String, dynamic> template, List<String> keys) {
    final copy = Map<String, dynamic>.of(template);
    for (final key in keys) {
      _store(copy, key, _read(source, key));
    }
    return copy;
  }

  static void _store(Map<String, dynamic> map, String key, dynamic value) {
    if (value is MissingValue) {
      map.remove(key);
    } else {
      map[key] = value;
    }
  }

  @pragma('vm:prefer-inline')
  static void _copyKeys(List<String> target, List<String> source) {
    final length = source.length;
    if (target.length != length) {
      target.clear();
      target.addAll(source);
      return;
    }
    for (int i = 0; i < length; i++) {
      target[i] = source[i];
    }
  }

  @pragma('vm:prefer-inline')
  static void _resizeKeys(List<String> keys, int length) {
    if (keys.length != length) keys.length = length;
  }

  @pragma('vm:prefer-inline')
  static void _setPathKeys(
      List<String> target, List<String> parentKeys, List<String> prefix) {
    final parentLength = parentKeys.length;
    final prefixLength = prefix.length;
    if (target.length != parentLength + prefixLength) {
      target.clear();
      target.addAll(parentKeys);
      target.addAll(prefix);
      return;
    }
    for (int i = 0; i < parentLength; i++) {
      target[i] = parentKeys[i];
    }
    for (int i = 0; i < prefixLength; i++) {
      target[parentLength + i] = prefix[i];
    }
  }

  // ---------------------------------------------------------------------------
  // Helper: get rules from a leaf schema
  // ---------------------------------------------------------------------------
  static List<VineRule>? _builtInLeafRules(VineSchema s) {
    return switch (s) {
      VineStringSchema() => s.rules,
      VineNumberSchema() => s.rules,
      VineBooleanSchema() => s.rules,
      VineDateSchema() => s.rules,
      VineEnumSchema() => s.rules,
      VineAnySchema() => s.rules,
      _ => null,
    };
  }

  static List<VineRule> _getRulesFromLeafSchema(VineSchema s) {
    return _builtInLeafRules(s) ?? const <VineRule>[];
  }

  // ---------------------------------------------------------------------------
  // Helper: check if a rule never mutates field.value
  // ---------------------------------------------------------------------------
  static bool _isNonMutatingRule(VineRule r) {
    return r is VineStringRule ||
        r is VineMinLengthRule ||
        r is VineMaxLengthRule ||
        r is VineFixedLengthRule ||
        r is VineEmailRule ||
        r is VinePhoneRule ||
        r is VineIpAddressRule ||
        r is VineRegexRule ||
        r is VineHexColorRule ||
        r is VineUrlRule ||
        r is VineAlphaRule ||
        r is VineAlphaNumericRule ||
        r is VineStartWithRule ||
        r is VineEndWithRule ||
        r is VineUuidRule ||
        r is VineCreditCardRule ||
        r is VineSameAsRule ||
        r is VineNotSameAsRule ||
        r is VineInListRule ||
        r is VineNotInListRule ||
        r is VineMinRule ||
        r is VineMaxRule ||
        r is VineRangeRule ||
        r is VineNegativeRule ||
        r is VinePositiveRule ||
        r is VineDoubleRule ||
        r is VineIntegerRule ||
        r is VineAnyRule ||
        r is VineNullableRule ||
        r is VineOptionalRule;
  }

  // ---------------------------------------------------------------------------
  // Helper: check if a schema is recursively pure (no mutations at any level)
  // ---------------------------------------------------------------------------
  static bool _isRecursivelyPure(VineSchema schema) {
    return switch (schema) {
      VineObjectSchema() => _isObjectRecursivelyPure(schema),
      VineArraySchema() => false,
      VineUnionSchema() => false,
      VineGroupSchema() => false,
      _ => _builtInLeafRules(schema)?.every(_isNonMutatingRule) ?? false,
    };
  }

  static bool _isObjectRecursivelyPure(VineObjectSchema schema) {
    if (schema.rules.any((r) => r is VineTransformRule)) return false;
    if (schema.rules.any((r) =>
        r is VineNullableRule ||
        r is VineOptionalRule ||
        r is VineRequiredIfExistRule ||
        r is VineRequiredIfAnyExistRule ||
        r is VineRequiredIfMissingRule ||
        r is VineRequiredIfAnyMissingRule)) {
      return false;
    }
    if (schema.rules.any((r) => r is VineObjectGroupRule)) return false;
    for (final child in schema.properties.values) {
      if (!_isRecursivelyPure(child)) return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Semi-fast pure: zero-copy for objects with complex children (all pure)
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileSemiFastPure(
    List<String> keys,
    List<CompiledValidatorFn> compiledChildren,
    List<int> childTypes,
    int length,
    String objectMsg,
    List<bool> childNeedsSafeNull,
  ) {
    final currentField = VineField('', null);

    return (VineValidationContext ctx, VineFieldContext field) {
      final fieldValue = field.value;
      if (fieldValue is! Map) {
        ctx.errorReporter.reportField('object', field, objectMsg);
        return;
      }

      final parentKeysLength = field.customKeys.length;

      for (int i = 0; i < length; i++) {
        final key = keys[i];
        currentField.name = key;
        if (childNeedsSafeNull[i]) {
          final raw = fieldValue[key];
          currentField.value = (raw == null && !fieldValue.containsKey(key))
              ? _missingValue
              : raw;
        } else {
          currentField.value = fieldValue[key] ?? _missingValue;
        }
        currentField.canBeContinue = true;

        final childType = childTypes[i];
        if (childType == 0) {
          // Leaf child: just clear (no parent keys to copy for error path)
          currentField.customKeys.clear();
          if (parentKeysLength > 0) {
            currentField.customKeys.addAll(field.customKeys);
          }
        } else {
          currentField.customKeys.clear();
          currentField.customKeys.addAll(field.customKeys);
          if (childType == 2) {
            currentField.customKeys.add(key);
            field.customKeys.add(key);
          }
        }

        compiledChildren[i](ctx, currentField);

        if (ctx.errorReporter.hasError) {
          field.customKeys.length = parentKeysLength;
          field.mutate(fieldValue);
          return;
        }
      }

      field.customKeys.length = parentKeysLength;
      field.mutate(fieldValue);
    };
  }

  // ---------------------------------------------------------------------------
  // Monomorphic flat object compilation — zero-copy (pure children)
  // When no child rule mutates values, return the input map directly.
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // Helper: determine if a leaf schema can be inlined as a simple type-check
  // ---------------------------------------------------------------------------
  static _InlineKind _getInlineKind(VineSchema schema) {
    if (schema is VineStringSchema) {
      final rules = schema.rules;
      if (rules.length == 1 && rules[0] is VineStringRule) {
        return _InlineKind.stringCheck;
      }
      if (rules.length == 2) {
        if (rules[0] is VineOptionalRule && rules[1] is VineStringRule) {
          return _InlineKind.optionalString;
        }
        if (rules[0] is VineNullableRule && rules[1] is VineStringRule) {
          return _InlineKind.nullableString;
        }
      }
    }
    return _InlineKind.closureCall;
  }

  /// Returns the pre-computed error message for an inlinable schema, or null.
  static String? _getInlineMsg(VineSchema schema) {
    if (schema is VineStringSchema) {
      final rules = schema.rules;
      for (final r in rules) {
        if (r is VineStringRule) {
          return r.message ?? mappedErrors['string']!;
        }
      }
    }
    return null;
  }

  static CompiledValidatorFn _compileMonomorphicFlatPure(
    List<String> keys,
    List<CompiledValidatorFn> compiledChildren,
    int length,
    String objectMsg,
    bool canUseFastNull,
    List<_InlineKind> inlineKinds,
    List<String?> inlineMsgs,
    SimpleErrorReporter? reporter,
  ) {
    final currentField = VineField('', null);

    // Check if ALL children are inlinable (no closure calls needed at all)
    final allInlinable = !inlineKinds.contains(_InlineKind.closureCall);

    if (canUseFastNull && allInlinable) {
      if (reporter != null) {
        // Fastest path with direct reporter access (no virtual dispatch)
        return (VineValidationContext ctx, VineFieldContext field) {
          final fv = field.value;
          if (fv is! Map) {
            reporter.reportField('object', field, objectMsg);
            return;
          }

          for (int i = 0; i < length; i++) {
            final v = fv[keys[i]] ?? _missingValue;
            if (v is! String) {
              currentField.name = keys[i];
              currentField.value = v;
              reporter.reportField('string', currentField, inlineMsgs[i]!);
              return;
            }
          }
        };
      }
      // Fallback without reporter
      return (VineValidationContext ctx, VineFieldContext field) {
        final fv = field.value;
        if (fv is! Map) {
          ctx.errorReporter.reportField('object', field, objectMsg);
          return;
        }

        for (int i = 0; i < length; i++) {
          final v = fv[keys[i]] ?? _missingValue;
          if (v is! String) {
            currentField.name = keys[i];
            currentField.value = v;
            ctx.errorReporter
                .reportField('string', currentField, inlineMsgs[i]!);
            return;
          }
        }
      };
    }

    if (canUseFastNull) {
      if (reporter != null) {
        return (VineValidationContext ctx, VineFieldContext field) {
          final fv = field.value;
          if (fv is! Map) {
            reporter.reportField('object', field, objectMsg);
            return;
          }

          for (int i = 0; i < length; i++) {
            final key = keys[i];
            final v = fv[key] ?? _missingValue;

            switch (inlineKinds[i]) {
              case _InlineKind.stringCheck:
                if (v is! String) {
                  currentField.name = key;
                  currentField.value = v;
                  reporter.reportField('string', currentField, inlineMsgs[i]!);
                  return;
                }
              case _InlineKind.closureCall:
                currentField.name = key;
                currentField.value = v;
                currentField.canBeContinue = true;
                compiledChildren[i](ctx, currentField);
                if (reporter.hasError) {
                  return;
                }
              default:
                currentField.name = key;
                currentField.value = v;
                currentField.canBeContinue = true;
                compiledChildren[i](ctx, currentField);
                if (reporter.hasError) {
                  return;
                }
            }
          }
        };
      }
      return (VineValidationContext ctx, VineFieldContext field) {
        final fv = field.value;
        if (fv is! Map) {
          ctx.errorReporter.reportField('object', field, objectMsg);
          return;
        }

        for (int i = 0; i < length; i++) {
          final key = keys[i];
          final v = fv[key] ?? _missingValue;

          switch (inlineKinds[i]) {
            case _InlineKind.stringCheck:
              if (v is! String) {
                currentField.name = key;
                currentField.value = v;
                ctx.errorReporter
                    .reportField('string', currentField, inlineMsgs[i]!);
                return;
              }
            case _InlineKind.closureCall:
              currentField.name = key;
              currentField.value = v;
              currentField.canBeContinue = true;
              compiledChildren[i](ctx, currentField);
              if (ctx.errorReporter.hasError) {
                return;
              }
            default:
              currentField.name = key;
              currentField.value = v;
              currentField.canBeContinue = true;
              compiledChildren[i](ctx, currentField);
              if (ctx.errorReporter.hasError) {
                return;
              }
          }
        }
      };
    }

    // Safe null path (nullable/optional children)
    if (reporter != null) {
      return (VineValidationContext ctx, VineFieldContext field) {
        final fv = field.value;
        if (fv is! Map) {
          reporter.reportField('object', field, objectMsg);
          return;
        }

        for (int i = 0; i < length; i++) {
          final key = keys[i];

          switch (inlineKinds[i]) {
            case _InlineKind.stringCheck:
              final v = fv[key] ?? _missingValue;
              if (v is! String) {
                currentField.name = key;
                currentField.value = v;
                reporter.reportField('string', currentField, inlineMsgs[i]!);
                return;
              }
            case _InlineKind.optionalString:
              final raw = fv[key];
              if (raw == null && !fv.containsKey(key)) {
                continue;
              }
              if (raw is! String) {
                currentField.name = key;
                currentField.value = raw;
                reporter.reportField('string', currentField, inlineMsgs[i]!);
                return;
              }
            case _InlineKind.nullableString:
              final raw = fv[key];
              if (raw == null && fv.containsKey(key)) {
                continue;
              }
              if (raw is! String) {
                currentField.name = key;
                currentField.value =
                    (raw == null && !fv.containsKey(key)) ? _missingValue : raw;
                reporter.reportField('string', currentField, inlineMsgs[i]!);
                return;
              }
            case _InlineKind.closureCall:
              final raw = fv[key];
              currentField.name = key;
              currentField.value =
                  (raw == null && !fv.containsKey(key)) ? _missingValue : raw;
              currentField.canBeContinue = true;
              compiledChildren[i](ctx, currentField);
              if (reporter.hasError) {
                return;
              }
          }
        }
      };
    }

    return (VineValidationContext ctx, VineFieldContext field) {
      final fv = field.value;
      if (fv is! Map) {
        ctx.errorReporter.reportField('object', field, objectMsg);
        return;
      }

      for (int i = 0; i < length; i++) {
        final key = keys[i];

        switch (inlineKinds[i]) {
          case _InlineKind.stringCheck:
            final v = fv[key] ?? _missingValue;
            if (v is! String) {
              currentField.name = key;
              currentField.value = v;
              ctx.errorReporter
                  .reportField('string', currentField, inlineMsgs[i]!);
              return;
            }
          case _InlineKind.optionalString:
            final raw = fv[key];
            if (raw == null && !fv.containsKey(key)) {
              continue;
            }
            if (raw is! String) {
              currentField.name = key;
              currentField.value = raw;
              ctx.errorReporter
                  .reportField('string', currentField, inlineMsgs[i]!);
              return;
            }
          case _InlineKind.nullableString:
            final raw = fv[key];
            if (raw == null && fv.containsKey(key)) {
              continue;
            }
            if (raw is! String) {
              currentField.name = key;
              currentField.value =
                  (raw == null && !fv.containsKey(key)) ? _missingValue : raw;
              ctx.errorReporter
                  .reportField('string', currentField, inlineMsgs[i]!);
              return;
            }
          case _InlineKind.closureCall:
            final raw = fv[key];
            currentField.name = key;
            currentField.value =
                (raw == null && !fv.containsKey(key)) ? _missingValue : raw;
            currentField.canBeContinue = true;
            compiledChildren[i](ctx, currentField);
            if (ctx.errorReporter.hasError) {
              return;
            }
        }
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Monomorphic flat object compilation
  // Per-child VineField, single lookup, deferred map construction
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileMonomorphicFlat(
    List<String> keys,
    List<CompiledValidatorFn> compiledChildren,
    int length,
    String objectMsg,
    bool canUseFastNull,
  ) {
    // Shared VineField (reused across calls, better cache locality)
    final currentField = VineField('', null);
    // Pre-allocate template map for fast cloning
    final templateMap = <String, dynamic>{for (final k in keys) k: null};

    if (canUseFastNull) {
      // Fast null path: single lookup with ?? _missingValue
      return (VineValidationContext ctx, VineFieldContext field) {
        final fv = field.value;
        if (fv is! Map) {
          ctx.errorReporter.reportField('object', field, objectMsg);
          return;
        }

        final reusable = _isReusable(fv, length);
        var copy = reusable ? null : Map<String, dynamic>.of(templateMap);
        int knownKeys = 0;

        for (int i = 0; i < length; i++) {
          final key = keys[i];
          final raw = fv[key] ?? _missingValue;
          if (!identical(raw, _missingValue)) knownKeys++;
          currentField.name = key;
          currentField.value = raw;
          currentField.canBeContinue = true;

          compiledChildren[i](ctx, currentField);
          final value = currentField.value;
          if (copy != null) {
            _store(copy, key, value);
          } else if (!identical(value, raw) || identical(raw, _missingValue)) {
            copy = _copyWithChange(fv, key, value);
          }

          if (ctx.errorReporter.hasError) return;
        }

        if (reusable && fv.length != knownKeys) {
          copy = _copyKnownKeys(copy ?? fv, templateMap, keys);
        }
        if (copy != null) field.mutate(copy);
      };
    }

    // Safe null path: distinguish null values from missing keys
    return (VineValidationContext ctx, VineFieldContext field) {
      final fv = field.value;
      if (fv is! Map) {
        ctx.errorReporter.reportField('object', field, objectMsg);
        return;
      }

      final reusable = _isReusable(fv, length);
      var copy = reusable ? null : Map<String, dynamic>.of(templateMap);
      int knownKeys = 0;

      for (int i = 0; i < length; i++) {
        final key = keys[i];
        final raw = _read(fv, key);
        if (!identical(raw, _missingValue)) knownKeys++;
        currentField.name = key;
        currentField.value = raw;
        currentField.canBeContinue = true;

        compiledChildren[i](ctx, currentField);
        final value = currentField.value;
        if (copy != null) {
          _store(copy, key, value);
        } else if (!identical(value, raw)) {
          copy = _copyWithChange(fv, key, value);
        }

        if (ctx.errorReporter.hasError) return;
      }

      if (reusable && fv.length != knownKeys) {
        copy = _copyKnownKeys(copy ?? fv, templateMap, keys);
      }
      if (copy != null) field.mutate(copy);
    };
  }

  // ---------------------------------------------------------------------------
  // Array compilation
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileArray(VineArraySchema schema,
      [SimpleErrorReporter? reporter]) {
    final arrayRule = schema.rules.whereType<VineArrayRule>().first;
    final elementSchema = arrayRule.schema;
    final elementShape = _ObjectShape();
    final compiledElement = elementSchema is VineObjectSchema
        ? _compileObject(elementSchema, reporter, elementShape)
        : _compileSchema(elementSchema, reporter);

    // Compile additional rules (minLength, maxLength, unique, etc.)
    final additionalRules = schema.rules
        .where((r) => r is! VineArrayRule)
        .map(_compileRule)
        .toList(growable: false);

    final arrayErrorMsg = mappedErrors['array']!;

    // Check if element schema is recursively pure (no mutations)
    if (_isRecursivelyPure(arrayRule.schema)) {
      if (_getInlineKind(arrayRule.schema) == _InlineKind.stringCheck) {
        return _compileArrayOfPlainStrings(
            compiledElement, additionalRules, arrayErrorMsg);
      }
      if (elementShape.ignoresPathWhenValueIsMap) {
        return _compileArrayOfFlatPureObjects(
            compiledElement, additionalRules, arrayErrorMsg);
      }
      return _compileArrayPure(compiledElement, additionalRules, arrayErrorMsg);
    }

    // Pre-allocate reusable VineField
    final currentField = VineField('', null);

    return (VineValidationContext ctx, VineFieldContext field) {
      // Run prepended rules first (nullable, optional)
      for (int a = 0; a < additionalRules.length; a++) {
        final rule = additionalRules[a];
        final errorsBefore = ctx.errorReporter.errorCount;
        rule(ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      if (field.value case List values) {
        List<dynamic>? copy;
        final parentKeys = field.customKeys;
        final baseLength = parentKeys.length;
        final elementKeys = currentField.customKeys;
        if (elementKeys.length == baseLength + 1) {
          for (int k = 0; k < baseLength; k++) {
            elementKeys[k] = parentKeys[k];
          }
        } else {
          elementKeys.clear();
          elementKeys.addAll(parentKeys);
        }

        for (int i = 0; i < values.length; i++) {
          currentField.name = field.name;
          final raw = values[i];
          currentField.value = raw;
          currentField.canBeContinue = true;
          currentField.isUnion = false;
          final keys = currentField.customKeys;
          final keysLength = keys.length;
          if (keysLength > baseLength) {
            if (keysLength != baseLength + 1) keys.length = baseLength + 1;
            keys[baseLength] = _indexToString(i);
          } else {
            keys.length = baseLength;
            keys.add(_indexToString(i));
          }

          compiledElement(ctx, currentField);
          final value = currentField.value;
          if (copy != null) {
            copy[i] = value;
          } else if (!identical(value, raw)) {
            copy = List<dynamic>.of(values, growable: false)..[i] = value;
          }
        }
        if (copy != null) field.mutate(copy);
        return;
      }

      ctx.errorReporter.reportField('array', field, arrayErrorMsg);
    };
  }

  // ---------------------------------------------------------------------------
  // Array compilation — zero-copy (pure elements)
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileArrayPure(
    CompiledValidatorFn compiledElement,
    List<CompiledValidatorFn> additionalRules,
    String arrayErrorMsg,
  ) {
    final currentField = VineField('', null);

    return (VineValidationContext ctx, VineFieldContext field) {
      for (int a = 0; a < additionalRules.length; a++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        additionalRules[a](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      if (field.value case List values) {
        final parentKeys = field.customKeys;
        final baseLength = parentKeys.length;
        final elementKeys = currentField.customKeys;
        if (elementKeys.length == baseLength + 1) {
          for (int k = 0; k < baseLength; k++) {
            elementKeys[k] = parentKeys[k];
          }
        } else {
          elementKeys.clear();
          elementKeys.addAll(parentKeys);
        }

        for (int i = 0; i < values.length; i++) {
          currentField.name = field.name;
          currentField.value = values[i];
          currentField.canBeContinue = true;
          final keys = currentField.customKeys;
          final keysLength = keys.length;
          if (keysLength > baseLength) {
            if (keysLength != baseLength + 1) keys.length = baseLength + 1;
            keys[baseLength] = _indexToString(i);
          } else {
            keys.length = baseLength;
            keys.add(_indexToString(i));
          }

          compiledElement(ctx, currentField);
        }
        // Zero-copy: return input list directly (no element was mutated)
        return;
      }

      ctx.errorReporter.reportField('array', field, arrayErrorMsg);
    };
  }

  static CompiledValidatorFn _compileArrayOfPlainStrings(
    CompiledValidatorFn compiledElement,
    List<CompiledValidatorFn> additionalRules,
    String arrayErrorMsg,
  ) {
    final currentField = VineField('', null);

    return (VineValidationContext ctx, VineFieldContext field) {
      for (int a = 0; a < additionalRules.length; a++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        additionalRules[a](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      final values = field.value;
      if (values is! List) {
        ctx.errorReporter.reportField('array', field, arrayErrorMsg);
        return;
      }

      for (int i = 0; i < values.length; i++) {
        final value = values[i];
        if (value is String) continue;

        _setElementPath(currentField, field, i);
        currentField.value = value;
        compiledElement(ctx, currentField);
      }
    };
  }

  static CompiledValidatorFn _compileArrayOfFlatPureObjects(
    CompiledValidatorFn compiledElement,
    List<CompiledValidatorFn> additionalRules,
    String arrayErrorMsg,
  ) {
    final currentField = VineField('', null);

    return (VineValidationContext ctx, VineFieldContext field) {
      for (int a = 0; a < additionalRules.length; a++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        additionalRules[a](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      final values = field.value;
      if (values is! List) {
        ctx.errorReporter.reportField('array', field, arrayErrorMsg);
        return;
      }

      for (int i = 0; i < values.length; i++) {
        final value = values[i];
        if (value is! Map) _setElementPath(currentField, field, i);
        currentField.value = value;
        compiledElement(ctx, currentField);
      }
    };
  }

  @pragma('vm:prefer-inline')
  static void _setElementPath(
      VineField element, VineFieldContext array, int index) {
    final parentKeys = array.customKeys;
    final baseLength = parentKeys.length;
    final keys = element.customKeys;
    if (keys.length == baseLength + 1) {
      for (int k = 0; k < baseLength; k++) {
        keys[k] = parentKeys[k];
      }
      keys[baseLength] = _indexToString(index);
    } else {
      keys.clear();
      keys.addAll(parentKeys);
      keys.add(_indexToString(index));
    }
    element.name = array.name;
  }

  // ---------------------------------------------------------------------------
  // Union compilation
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileUnion(VineUnionSchema schema,
      [SimpleErrorReporter? reporter]) {
    // Access the internal schemas through the union rule
    final unionRule = schema.rules.whereType<VineUnionRule>().first;
    final compiledSchemas = unionRule.schemas
        .map((s) => _compileSchema(s, reporter))
        .toList(growable: false);
    final schemaTypes = unionRule.schemas
        .map((s) => s.runtimeType.toString().replaceFirst('Schema', ''))
        .join(', ');

    // Compile prepended rules (nullable, optional, requiredIf*)
    final prependedRules = <CompiledValidatorFn>[];
    for (final rule in schema.rules) {
      if (rule is VineNullableRule ||
          rule is VineOptionalRule ||
          rule is VineRequiredIfExistRule ||
          rule is VineRequiredIfAnyExistRule ||
          rule is VineRequiredIfMissingRule ||
          rule is VineRequiredIfAnyMissingRule) {
        prependedRules.add(_compileRule(rule));
      }
    }

    // Compile post-rules (transform, etc.)
    final postRules = <CompiledValidatorFn>[];
    for (final rule in schema.rules) {
      if (rule is VineTransformRule) {
        postRules.add(_compileRule(rule));
      }
    }

    return (VineValidationContext ctx, VineFieldContext field) {
      // Run prepended rules
      for (int p = 0; p < prependedRules.length; p++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        prependedRules[p](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }

      field.customKeys.add(field.name);
      final currentField = VineField(field.name, field.value);
      currentField.isUnion = true;

      int failCount = 0;

      for (int i = 0; i < compiledSchemas.length; i++) {
        final errorsBeforeAttempt = ctx.errorReporter.errorCount;
        compiledSchemas[i](ctx, currentField);

        if (ctx.errorReporter.errorCount > errorsBeforeAttempt) {
          ctx.errorReporter.rollbackTo(errorsBeforeAttempt);
          failCount++;
        } else {
          break;
        }
      }

      currentField.isUnion = false;

      if (failCount == compiledSchemas.length) {
        final error = ctx.errorReporter.format('union', field, null, {
          'types': schemaTypes,
        });
        ctx.errorReporter.report('union', field.customKeys, error);
      } else {
        field.mutate(currentField.value);

        // Run post-rules (transform, etc.)
        for (int t = 0; t < postRules.length; t++) {
          final errorsBefore = ctx.errorReporter.errorCount;
          postRules[t](ctx, field);
          if (!field.canBeContinue) return;
          if (ctx.errorReporter.errorCount > errorsBefore) return;
        }
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Group compilation
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileGroup(VineGroupSchema schema,
      [SimpleErrorReporter? reporter]) {
    final compiledRules =
        schema.rules.map(_compileRule).toList(growable: false);

    return (VineValidationContext ctx, VineFieldContext field) {
      for (int i = 0; i < compiledRules.length; i++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        compiledRules[i](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }
    };
  }

  static _CompiledGroupRule _compileGroupRule(VineObjectGroupRule rule) {
    final entries = rule.object.entries.toList();
    final keys = entries.map((e) => e.key).toList(growable: false);
    final compiledChildren =
        entries.map((e) => _compileSchema(e.value)).toList(growable: false);

    return _CompiledGroupRule(rule.fn, keys, compiledChildren);
  }

  // ---------------------------------------------------------------------------
  // Rules compilation — transforms a list of VineRule into a single closure
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileRules(List<VineRule> rules) {
    if (rules.isEmpty) return _noop;
    if (rules.length == 1) return _compileRule(rules[0]);

    final steps = <CompiledValidatorFn>[];
    final typeIndex = rules
        .indexWhere((r) => r is! VineOptionalRule && r is! VineNullableRule);
    final chainStart = typeIndex + 1;
    int next = 0;
    if (typeIndex != -1) {
      final guards = rules.sublist(0, typeIndex);
      switch (rules[typeIndex]) {
        case VineStringRule(:final message):
          final stringSteps = _leading(rules, chainStart, _stringStep);
          next = chainStart + stringSteps.length;
          steps.add(stringSteps.isEmpty && guards.isEmpty
              ? _compileStringTypeCheck(message)
              : _compileStringChain(
                  stringSteps,
                  _ChainType('string', message ?? mappedErrors['string']!,
                      guards, rules.sublist(chainStart, next))));
        case VineNumberRule(:final message):
          final constraints = _leading(rules, chainStart, _numberConstraint);
          next = chainStart + constraints.length;
          steps.add(constraints.isEmpty && guards.isEmpty
              ? _compileNumberTypeCheck(message)
              : _compileNumberChain(
                  constraints,
                  _ChainType('number', message ?? mappedErrors['number']!,
                      guards, rules.sublist(chainStart, next))));
        default:
      }
    }

    for (int i = next; i < rules.length; i++) {
      steps.add(_compileRule(rules[i]));
    }

    return _compileSteps(steps);
  }

  static List<T> _leading<T>(
      List<VineRule> rules, int start, T? Function(VineRule rule) convert) {
    final converted = <T>[];
    for (int i = start; i < rules.length; i++) {
      final item = convert(rules[i]);
      if (item == null) break;
      converted.add(item);
    }
    return converted;
  }

  static CompiledValidatorFn _compileStringChain(
      List<_StringStep> steps, _ChainType type) {
    final int length = steps.length;

    final onlyConstraint = length == 1 ? steps[0].constraint : null;
    if (onlyConstraint != null) {
      final accepts = onlyConstraint.accepts;
      return (VineValidationContext ctx, VineFieldContext field) {
        final value = field.value;
        if (value is! String) {
          _handleOtherType(ctx, field, type);
          return;
        }
        if (accepts(value)) return;
        ctx.errorReporter
            .reportField(onlyConstraint.rule, field, onlyConstraint.message);
      };
    }

    return (VineValidationContext ctx, VineFieldContext field) {
      final raw = field.value;
      if (raw is! String) {
        _handleOtherType(ctx, field, type);
        return;
      }

      String value = raw;
      for (int i = 0; i < length; i++) {
        final step = steps[i];
        final convert = step.convert;
        if (convert != null) {
          value = convert(value);
          field.mutate(value);
          continue;
        }
        final constraint = step.constraint!;
        if (constraint.accepts(value)) continue;
        if (_reportsError(ctx, field, constraint.rule, constraint.message)) {
          return;
        }
      }
    };
  }

  static CompiledValidatorFn _compileNumberChain(
      List<_NumberConstraint> constraints, _ChainType type) {
    final int length = constraints.length;

    return (VineValidationContext ctx, VineFieldContext field) {
      final raw = field.value;
      final value = raw is num
          ? raw
          : raw is String
              ? num.tryParse(raw)
              : null;
      if (value == null || !value.isFinite) {
        _handleOtherType(ctx, field, type);
        return;
      }
      if (raw is! num) field.mutate(value);

      for (int i = 0; i < length; i++) {
        final constraint = constraints[i];
        if (constraint.accepts(value)) continue;
        if (_reportsError(ctx, field, constraint.rule, constraint.message)) {
          return;
        }
      }
    };
  }

  static void _handleOtherType(
      VineValidationContext ctx, VineFieldContext field, _ChainType type) {
    final value = field.value;
    if ((type.isOptional && value is MissingValue) ||
        (type.isNullable && value == null)) {
      field.canBeContinue = false;
      return;
    }
    if (_reportsError(ctx, field, type.rule, type.message)) return;
    _compileRules(type.chainedRules)(ctx, field);
  }

  static bool _reportsError(VineValidationContext ctx, VineFieldContext field,
      String rule, String message) {
    final reporter = ctx.errorReporter;
    final errorsBefore = reporter.errorCount;
    reporter.reportField(rule, field, message);
    return reporter.errorCount > errorsBefore;
  }

  static CompiledValidatorFn _compileSteps(List<CompiledValidatorFn> steps) {
    final int length = steps.length;

    if (length == 1) return steps[0];

    if (length == 2) {
      final first = steps[0];
      final second = steps[1];
      return (VineValidationContext ctx, VineFieldContext field) {
        final eb0 = ctx.errorReporter.errorCount;
        first(ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > eb0) return;
        second(ctx, field);
      };
    }

    return (VineValidationContext ctx, VineFieldContext field) {
      for (int i = 0; i < length; i++) {
        final errorsBefore = ctx.errorReporter.errorCount;
        steps[i](ctx, field);
        if (!field.canBeContinue) return;
        if (ctx.errorReporter.errorCount > errorsBefore) return;
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Individual rule compilation — each VineRule becomes a specialized closure
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileRule(VineRule rule) {
    return switch (rule) {
      // === String rules ===
      VineStringRule() => _compileStringTypeCheck(rule.message),
      VineConfirmedRule() =>
        _compileConfirmed(rule.targetField, rule.include, rule.message),
      VineTrimRule() => _trim,
      VineUpperCaseRule() => _upperCase,
      VineLowerCaseRule() => _lowerCase,
      VineToCamelCaseRule() => _toCamelCase,
      VineToKebabCaseRule() => _toKebabCase,
      VineToSnakeCaseRule() => _toSnakeCase,
      VineToPascalCaseRule() => _toPascalCase,
      VineToTitleCaseRule() => _toTitleCase,
      VineToSentenceCaseRule() => _toSentenceCase,
      VineToCapitalCaseRule() => _toCapitalCase,
      VineToConstantCaseRule() => _toConstantCase,
      VineToDotCaseRule() => _toDotCase,
      VineSameAsRule() => _compileSameAs(rule.value, rule.message),
      VineNotSameAsRule() => _compileNotSameAs(rule.value, rule.message),
      VineInListRule() => _compileInList(rule.values, rule.message),
      VineNotInListRule() => _compileNotInList(rule.values, rule.message),
      VineNormalizeEmailRule() => (ctx, field) => rule.handle(ctx, field),

      // === Number rules ===
      VineNumberRule() => _compileNumberTypeCheck(rule.message),
      VineRangeRule() => _compileRange(rule.values, rule.message),

      // === Boolean rules ===
      VineBooleanRule() => _compileBooleanTypeCheck(rule.literal, rule.message),

      // === Date rules ===
      VineDateRule() => _compileDateTypeCheck(rule.message),
      VineDateBeforeRule() => _compileDateBefore(rule.date, rule.message),
      VineDateAfterRule() => _compileDateAfter(rule.date, rule.message),
      VineDateBetweenRule() =>
        _compileDateBetween(rule.start, rule.end, rule.message),
      VineDateBeforeFieldRule() => (ctx, field) => rule.handle(ctx, field),
      VineDateAfterFieldRule() => (ctx, field) => rule.handle(ctx, field),
      VineDateBetweenFieldRule() => (ctx, field) => rule.handle(ctx, field),

      // === Enum rules ===
      VineEnumRule() => _compileEnum(rule.source),

      // === Any rules ===
      VineAnyRule() => _noop,

      // === Array rules ===
      VineArrayRule() => (ctx, field) => rule.handle(ctx, field),
      VineArrayUniqueRule() => _compileArrayUnique(rule.message),
      VineArrayMinLengthRule() =>
        _compileArrayMinLength(rule.minValue, rule.message),
      VineArrayMaxLengthRule() =>
        _compileArrayMaxLength(rule.maxValue, rule.message),
      VineArrayFixedLengthRule() =>
        _compileArrayFixedLength(rule.count, rule.message),

      // === Basic rules (prepended) ===
      VineNullableRule() => (ctx, field) {
          if (field.value == null) field.canBeContinue = false;
        },
      VineOptionalRule() => (ctx, field) {
          if (field.value is MissingValue) {
            field.canBeContinue = false;
          }
        },
      VineRequiredIfExistRule() => (ctx, field) => rule.handle(ctx, field),
      VineRequiredIfAnyExistRule() => (ctx, field) => rule.handle(ctx, field),
      VineRequiredIfMissingRule() => (ctx, field) => rule.handle(ctx, field),
      VineRequiredIfAnyMissingRule() => (ctx, field) => rule.handle(ctx, field),
      VineTransformRule() => (ctx, field) {
          field.mutate(rule.fn(ctx, field));
        },

      // === Object/Group rules ===
      VineObjectRule() => (ctx, field) => rule.handle(ctx, field),
      VineObjectGroupRule() => (ctx, field) => rule.handle(ctx, field),
      VineObjectOtherwiseRule() => (ctx, field) => rule.handle(ctx, field),
      VineUnionRule() => (ctx, field) => rule.handle(ctx, field),

      // === Fallback ===
      _ => _compileConstraint(rule) ?? (ctx, field) => rule.handle(ctx, field),
    };
  }

  static CompiledValidatorFn? _compileConstraint(VineRule rule) {
    if (_stringConstraint(rule) case _StringConstraint constraint) {
      return (VineValidationContext ctx, VineFieldContext field) {
        if (field.value case String value when !constraint.accepts(value)) {
          ctx.errorReporter
              .reportField(constraint.rule, field, constraint.message);
        }
      };
    }
    if (_numberConstraint(rule) case _NumberConstraint constraint) {
      return (VineValidationContext ctx, VineFieldContext field) {
        if (field.value case num value when !constraint.accepts(value)) {
          ctx.errorReporter
              .reportField(constraint.rule, field, constraint.message);
        }
      };
    }
    return null;
  }

  static _StringStep? _stringStep(VineRule rule) {
    switch (rule) {
      case VineTrimRule():
        return _StringStep.convert((value) => value.trim());
      case VineUpperCaseRule():
        return _StringStep.convert((value) => value.toUpperCase());
      case VineLowerCaseRule():
        return _StringStep.convert((value) => value.toLowerCase());
      case VineNormalizeEmailRule(:final lowerCase):
        return _StringStep.convert(
            (value) => normalizeEmailAddress(value, lowercase: lowerCase));
      default:
        final constraint = _stringConstraint(rule);
        return constraint == null ? null : _StringStep.check(constraint);
    }
  }

  static _StringConstraint? _stringConstraint(VineRule rule) {
    switch (rule) {
      case VineMinLengthRule(:final minValue, :final message):
        return _StringConstraint(
            'minLength',
            message ??
                mappedErrors['minLength']!.replaceAll('{min}', '$minValue'),
            (value) => value.length >= minValue);
      case VineMaxLengthRule(:final maxValue, :final message):
        return _StringConstraint(
            'maxLength',
            message ??
                mappedErrors['maxLength']!.replaceAll('{max}', '$maxValue'),
            (value) => value.length <= maxValue);
      case VineFixedLengthRule(:final count, :final message):
        return _StringConstraint(
            'fixedLength',
            message ??
                mappedErrors['fixedLength']!.replaceAll('{length}', '$count'),
            (value) => value.length == count);
      case VineEmailRule(:final message):
        return _StringConstraint(
            'email', message ?? mappedErrors['email']!, isEmailSimd);
      case VinePhoneRule(:final regex, :final message):
        return _StringConstraint('phone', message ?? mappedErrors['phone']!,
            (regex ?? europeanPhoneRegex).hasMatch);
      case VineIpAddressRule(:final version, :final message):
        return _StringConstraint(
            'ipAddress',
            message ?? mappedErrors['ipAddress']!,
            (value) => value.isIP(version?.value));
      case VineRegexRule(:final regex, :final message):
        return _StringConstraint(
            'regex',
            message ??
                mappedErrors['regex']!.replaceAll('{pattern}', regex.pattern),
            regex.hasMatch);
      case VineHexColorRule(:final message):
        return _StringConstraint('hexColor',
            message ?? mappedErrors['hexColor']!, (value) => value.isHexColor);
      case VineUrlRule(:final message):
        final options = {
          'protocols': rule.protocols,
          'requireTld': rule.requireTld,
          'requireProtocol': rule.requireProtocol,
          'allowUnderscores': rule.allowUnderscores,
        };
        return _StringConstraint('url', message ?? mappedErrors['url']!,
            (value) => value.isURL(options));
      case VineAlphaRule(:final message):
        return _StringConstraint('alpha', message ?? mappedErrors['alpha']!,
            (value) => value.isAlpha);
      case VineAlphaNumericRule(:final message):
        return _StringConstraint(
            'alphaNumeric',
            message ?? mappedErrors['alphaNumeric']!,
            (value) => value.isAlphanumeric);
      case VineStartWithRule(:final attemptedValue, :final message):
        return _StringConstraint(
            'startWith',
            message ??
                mappedErrors['startWith']!
                    .replaceAll('{value}', attemptedValue),
            (value) => value.startsWith(attemptedValue));
      case VineEndWithRule(:final attemptedValue, :final message):
        return _StringConstraint(
            'endWith',
            message ??
                mappedErrors['endWith']!.replaceAll('{value}', attemptedValue),
            (value) => value.endsWith(attemptedValue));
      case VineUuidRule(:final message):
        return _StringConstraint('uuid', message ?? mappedErrors['uuid']!,
            (value) => value.isUUID());
      case VineCreditCardRule(:final message):
        return _StringConstraint(
            'creditCard',
            message ?? mappedErrors['creditCard']!,
            (value) => value.isCreditCard);
      case VineInListRule(:final values, :final message):
        return _StringConstraint(
            'inList', message ?? mappedErrors['inList']!, values.contains);
      case VineNotInListRule(:final values, :final message):
        return _StringConstraint(
            'notInList',
            message ?? mappedErrors['notInList']!,
            (value) => !values.contains(value));
      default:
        return null;
    }
  }

  static _NumberConstraint? _numberConstraint(VineRule rule) {
    switch (rule) {
      case VineMinRule(:final minValue, :final message):
        return _NumberConstraint(
            'min',
            message ?? mappedErrors['min']!.replaceAll('{min}', '$minValue'),
            (value) => !(value.isNegative || value < minValue));
      case VineMaxRule(:final maxValue, :final message):
        return _NumberConstraint(
            'max',
            message ?? mappedErrors['max']!.replaceAll('{max}', '$maxValue'),
            (value) => !(value.isNegative || value > maxValue));
      case VineRangeRule(:final values, :final message):
        return _NumberConstraint(
            'range', message ?? mappedErrors['range']!, values.contains);
      case VineNegativeRule(:final message):
        return _NumberConstraint('negative',
            message ?? mappedErrors['negative']!, (value) => value.isNegative);
      case VinePositiveRule(:final message):
        return _NumberConstraint('positive',
            message ?? mappedErrors['positive']!, (value) => !value.isNegative);
      case VineDoubleRule(:final message):
        return _NumberConstraint('double', message ?? mappedErrors['double']!,
            (value) => value is double);
      case VineIntegerRule(:final message):
        return _NumberConstraint('integer', message ?? mappedErrors['integer']!,
            (value) => value is int);
      default:
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for string rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileStringTypeCheck(String? customMsg) {
    final msg = customMsg ?? mappedErrors['string']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value is! String) {
        ctx.errorReporter.reportField('string', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileConfirmed(
      String? targetField, bool include, String? customMsg) {
    return (VineValidationContext ctx, VineFieldContext field) {
      final confirmedKey = targetField ?? '${field.name}_confirmation';
      final hasKey = ctx.data.containsKey(confirmedKey);

      if (!hasKey) {
        final msg = customMsg ??
            mappedErrors['missingProperty']!
                .replaceAll('{field}', confirmedKey);
        ctx.errorReporter.reportField('missingProperty', field, msg);
      }

      final currentValue = ctx.data[confirmedKey];
      if ((field.value as String) != currentValue) {
        final msg = customMsg ??
            mappedErrors['confirmed']!
                .replaceAll('{attemptedName}', confirmedKey);
        ctx.errorReporter.reportField('confirmed', field, msg);
      }

      if (!include) {
        ctx.data.remove(confirmedKey);
      }
    };
  }

  static CompiledValidatorFn _compileSameAs(String value, String? customMsg) {
    return (VineValidationContext ctx, VineFieldContext field) {
      final currentContext = ctx.getFieldContext(field.customKeys);
      if (currentContext[value] != field.value) {
        final error = ctx.errorReporter
            .format('sameAs', field, customMsg, {'field': value});
        ctx.errorReporter.reportField('sameAs', field, error);
      }
    };
  }

  static CompiledValidatorFn _compileNotSameAs(
      String value, String? customMsg) {
    return (VineValidationContext ctx, VineFieldContext field) {
      final currentContext = ctx.getFieldContext(field.customKeys);
      if (currentContext[value] == field.value) {
        final error = ctx.errorReporter
            .format('notSameAs', field, customMsg, {'field': value});
        ctx.errorReporter.reportField('notSameAs', field, error);
      }
    };
  }

  static CompiledValidatorFn _compileInList(
      List<String> values, String? customMsg) {
    final msg = customMsg ?? mappedErrors['inList']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (!values.contains(field.value)) {
        ctx.errorReporter.reportField('inList', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileNotInList(
      List<String> values, String? customMsg) {
    final msg = customMsg ?? mappedErrors['notInList']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (values.contains(field.value)) {
        ctx.errorReporter.reportField('notInList', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileNormalizeEmail(bool lowerCase) {
    final options = <String, bool>{'lowercase': lowerCase};
    return (VineValidationContext ctx, VineFieldContext field) {
      field.mutate((field.value as String).normalizeEmail(options));
    };
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for number rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileNumberTypeCheck(String? customMsg) {
    final msg = customMsg ?? mappedErrors['number']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      final value = field.value;
      if (value is num) {
        if (!value.isFinite) {
          ctx.errorReporter.reportField('number', field, msg);
        }
        return;
      }
      if (value is! String) {
        ctx.errorReporter.reportField('number', field, msg);
        return;
      }
      final parsed = num.tryParse(value);
      if (parsed == null || !parsed.isFinite) {
        ctx.errorReporter.reportField('number', field, msg);
        return;
      }
      field.mutate(parsed);
    };
  }

  static CompiledValidatorFn _compileRange(
      List<num> values, String? customMsg) {
    final msg = customMsg ?? mappedErrors['range']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (!values.contains(field.value as num)) {
        ctx.errorReporter.reportField('range', field, msg);
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for boolean rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileBooleanTypeCheck(
      bool literal, String? customMsg) {
    final msg = customMsg ?? mappedErrors['boolean']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      final bool? content = !literal
          ? switch (field.value) {
              String() => bool.tryParse(field.value.toString()),
              bool() => field.value,
              _ => null
            }
          : switch (field.value) {
              '0' || 0 => false,
              '1' || 1 => true,
              String() => bool.tryParse(field.value),
              bool() => field.value,
              _ => null,
            };

      if (content == null) {
        ctx.errorReporter.reportField('boolean', field, msg);
      } else {
        field.mutate(content);
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for date rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileDateTypeCheck(String? customMsg) {
    final msg = customMsg ?? mappedErrors['date']!;
    final requiredMsg = customMsg ?? mappedErrors['date.required']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value is MissingValue) {
        ctx.errorReporter.reportField('date.required', field, requiredMsg);
        return;
      }
      final date = dateOrNull(field.value);
      if (date != null) {
        field.mutate(date);
        return;
      }
      ctx.errorReporter.reportField('date', field, msg);
    };
  }

  static CompiledValidatorFn _compileDateBefore(
      DateTime date, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['date.before']!.replaceAll('{date}', date.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case DateTime value when !value.isBefore(date)) {
        ctx.errorReporter.reportField('date.before', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileDateAfter(
      DateTime date, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['date.after']!.replaceAll('{date}', date.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case DateTime value when !value.isAfter(date)) {
        ctx.errorReporter.reportField('date.after', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileDateBetween(
      DateTime start, DateTime end, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['date.between']!
            .replaceAll('{start}', start.toString())
            .replaceAll('{end}', end.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case DateTime value
          when !(value.isAfter(start) && value.isBefore(end))) {
        ctx.errorReporter.reportField('date.between', field, msg);
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for enum rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileEnum(List<VineEnumerable> source) {
    final msg = mappedErrors['enum']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value == null) return;
      for (final element in source) {
        if (element.value == field.value) return;
      }
      ctx.errorReporter.reportField('enum', field, msg);
    };
  }

  // ---------------------------------------------------------------------------
  // Pre-compiled closures for array rules
  // ---------------------------------------------------------------------------

  static CompiledValidatorFn _compileArrayUnique(String? customMsg) {
    final msg = customMsg ?? mappedErrors['unique']!;
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value is! List) {
        ctx.errorReporter.reportField('array.unique', field, msg);
        return;
      }
      final values = field.value as List;
      final seen = <dynamic>{};
      for (final item in values) {
        if (!seen.add(item)) {
          ctx.errorReporter.reportField('array.unique', field, msg);
          return;
        }
      }
    };
  }

  static CompiledValidatorFn _compileArrayMinLength(
      int minValue, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['array.minLength']!
            .replaceAll('{min}', minValue.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case List values when values.length < minValue) {
        ctx.errorReporter.reportField('array.minLength', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileArrayMaxLength(
      int maxValue, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['array.maxLength']!
            .replaceAll('{max}', maxValue.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case List values when values.length > maxValue) {
        ctx.errorReporter.reportField('array.maxLength', field, msg);
      }
    };
  }

  static CompiledValidatorFn _compileArrayFixedLength(
      int count, String? customMsg) {
    final msg = customMsg ??
        mappedErrors['array.fixedLength']!
            .replaceAll('{length}', count.toString());
    return (VineValidationContext ctx, VineFieldContext field) {
      if (field.value case List values when values.length != count) {
        ctx.errorReporter.reportField('array.fixedLength', field, msg);
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Static transform closures (singleton — no allocation per compile)
  // ---------------------------------------------------------------------------

  static final _wordSeparatorRegex = RegExp(r'[_\s-]');

  static void _noop(VineValidationContext ctx, VineFieldContext field) {}

  static void _trim(VineValidationContext ctx, VineFieldContext field) {
    field.mutate((field.value as String).trim());
  }

  static void _upperCase(VineValidationContext ctx, VineFieldContext field) {
    field.mutate((field.value as String).toUpperCase());
  }

  static void _lowerCase(VineValidationContext ctx, VineFieldContext field) {
    field.mutate((field.value as String).toLowerCase());
  }

  static void _toCamelCase(VineValidationContext ctx, VineFieldContext field) {
    if (field.value case String value) {
      final buffer = StringBuffer();
      final parts = value.split(_wordSeparatorRegex);
      buffer.write(parts.first.toLowerCase());
      for (final part in parts.skip(1)) {
        buffer.write(part[0].toUpperCase());
        buffer.write(part.substring(1).toLowerCase());
      }
      field.mutate(buffer.toString());
    }
  }

  static void _toKebabCase(VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    buffer.write(parts.first.toLowerCase());
    for (final part in parts.skip(1)) {
      buffer.write('-');
      buffer.write(part.toLowerCase());
    }
    field.mutate(buffer.toString());
  }

  static void _toSnakeCase(VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    buffer.write(parts.first.toLowerCase());
    for (final part in parts.skip(1)) {
      buffer.write('_');
      buffer.write(part.toLowerCase());
    }
    field.mutate(buffer.toString());
  }

  static void _toPascalCase(VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    for (final part in parts) {
      buffer.write(part[0].toUpperCase());
      buffer.write(part.substring(1).toLowerCase());
    }
    field.mutate(buffer.toString());
  }

  static void _toTitleCase(VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    for (final part in parts) {
      buffer.write(part[0].toUpperCase());
      buffer.write(part.substring(1).toLowerCase());
      buffer.write(' ');
    }
    field.mutate(buffer.toString().trim());
  }

  static void _toSentenceCase(
      VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    buffer.write(parts.first[0].toUpperCase());
    buffer.write(parts.first.substring(1).toLowerCase());
    for (final part in parts.skip(1)) {
      buffer.write(' ');
      buffer.write(part.toLowerCase());
    }
    field.mutate(buffer.toString());
  }

  static void _toCapitalCase(
      VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    for (final part in parts) {
      buffer.write(part[0].toUpperCase());
      buffer.write(part.substring(1).toLowerCase());
      buffer.write(' ');
    }
    field.mutate(buffer.toString().trim());
  }

  static void _toConstantCase(
      VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    buffer.write(parts.first.toUpperCase());
    for (final part in parts.skip(1)) {
      buffer.write('_');
      buffer.write(part.toUpperCase());
    }
    field.mutate(buffer.toString());
  }

  static void _toDotCase(VineValidationContext ctx, VineFieldContext field) {
    final buffer = StringBuffer();
    final parts = (field.value as String).split(_wordSeparatorRegex);
    buffer.write(parts.first.toLowerCase());
    for (final part in parts.skip(1)) {
      buffer.write('.');
      buffer.write(part.toLowerCase());
    }
    field.mutate(buffer.toString());
  }

  // ---------------------------------------------------------------------------
  // Flattened pure object: flatten nested pure objects into a single closure
  // ---------------------------------------------------------------------------
  static CompiledValidatorFn _compileFlattenedPure(
    List<_FlatField> fields,
    String rootObjectMsg,
    SimpleErrorReporter? reporter,
  ) {
    final currentField = VineField('', null);
    final int totalFields = fields.length;
    final maxDepth = fields.fold<int>(0, (m, f) => f.depth > m ? f.depth : m);
    final mapStack = List<Map>.filled(maxDepth + 2, const {});

    // Pre-extract into parallel arrays for cache-friendly iteration
    final fKeys = List<String>.generate(totalFields, (i) => fields[i].key,
        growable: false);
    final fDepths = List<int>.generate(totalFields, (i) => fields[i].depth,
        growable: false);
    final fIsObject = List<bool>.generate(
        totalFields, (i) => fields[i].isObjectCheck,
        growable: false);
    final fNeedsSafe = List<bool>.generate(
        totalFields, (i) => fields[i].needsSafeNull,
        growable: false);
    final fValidators = List<CompiledValidatorFn?>.generate(
        totalFields, (i) => fields[i].validator,
        growable: false);
    final fObjectMsgs = List<String?>.generate(
        totalFields, (i) => fields[i].objectMsg,
        growable: false);
    final fPrefixes = List<List<String>>.generate(
        totalFields, (i) => fields[i].errorPrefix,
        growable: false);
    final fInlineKinds = List<_InlineKind>.generate(
        totalFields, (i) => fields[i].inlineKind,
        growable: false);
    final fInlineMsgs = List<String?>.generate(
        totalFields, (i) => fields[i].inlineMsg,
        growable: false);

    // Resolve reporter: use captured reporter for direct access, or fall back to ctx
    final SimpleErrorReporter? rp = reporter;

    return (VineValidationContext ctx, VineFieldContext field) {
      final VineErrorReporter er = rp ?? ctx.errorReporter;
      final data = field.value;
      if (data is! Map) {
        er.reportField('object', field, rootObjectMsg);
        return;
      }

      mapStack[0] = data;

      for (int i = 0; i < totalFields; i++) {
        final depth = fDepths[i];
        final key = fKeys[i];

        if (fIsObject[i]) {
          final raw = mapStack[depth][key];
          if (raw is! Map) {
            currentField.name = key;
            _setPathKeys(
                currentField.customKeys, field.customKeys, fPrefixes[i]);
            er.reportField('object', currentField, fObjectMsgs[i]!);
            return;
          }
          mapStack[depth + 1] = raw;
          continue;
        }

        final map = mapStack[depth];

        switch (fInlineKinds[i]) {
          case _InlineKind.stringCheck:
            final v = map[key] ?? _missingValue;
            if (v is! String) {
              currentField.name = key;
              currentField.value = v;
              _setPathKeys(
                  currentField.customKeys, field.customKeys, fPrefixes[i]);
              er.reportField('string', currentField, fInlineMsgs[i]!);
              return;
            }
          case _InlineKind.optionalString:
            final raw = map[key];
            if (raw == null && !map.containsKey(key)) {
              continue;
            }
            if (raw is! String) {
              currentField.name = key;
              currentField.value = raw;
              _setPathKeys(
                  currentField.customKeys, field.customKeys, fPrefixes[i]);
              er.reportField('string', currentField, fInlineMsgs[i]!);
              return;
            }
          case _InlineKind.nullableString:
            final raw = map[key];
            if (raw == null && map.containsKey(key)) {
              continue;
            }
            if (raw is! String) {
              currentField.name = key;
              currentField.value =
                  (raw == null && !map.containsKey(key)) ? _missingValue : raw;
              _setPathKeys(
                  currentField.customKeys, field.customKeys, fPrefixes[i]);
              er.reportField('string', currentField, fInlineMsgs[i]!);
              return;
            }
          case _InlineKind.closureCall:
            currentField.name = key;
            if (fNeedsSafe[i]) {
              final raw = map[key];
              currentField.value =
                  (raw == null && !map.containsKey(key)) ? _missingValue : raw;
            } else {
              currentField.value = map[key] ?? _missingValue;
            }
            _setPathKeys(
                currentField.customKeys, field.customKeys, fPrefixes[i]);
            currentField.canBeContinue = true;
            fValidators[i]!(ctx, currentField);
            if (er.hasError) {
              return;
            }
        }
      }
    };
  }

  static List<_FlatField>? _flattenPureObject(
    VineObjectSchema schema,
    int depth,
    List<String> parentErrorPrefix,
  ) {
    final result = <_FlatField>[];
    for (final entry in schema.properties.entries) {
      final key = entry.key;
      final child = entry.value;

      if (child is VineObjectSchema) {
        if (!_isObjectRecursivelyPure(child)) return null;

        final objectRule = child.rules.whereType<VineObjectRule>().firstOrNull;
        final objectMsg = objectRule?.message ?? mappedErrors['object']!;
        result.add(_FlatField.objectCheck(
            key, depth, objectMsg, List.of(parentErrorPrefix)));

        final innerPrefix = [...parentErrorPrefix, key];
        final nested = _flattenPureObject(child, depth + 1, innerPrefix);
        if (nested == null) return null;
        result.addAll(nested);
      } else if (child is VineArraySchema ||
          child is VineUnionSchema ||
          child is VineGroupSchema) {
        return null;
      } else {
        final rules = _getRulesFromLeafSchema(child);
        final needsSafeNull =
            rules.any((r) => r is VineNullableRule || r is VineOptionalRule);
        final compiledChild = _compileRules(rules);
        final inlineKind = _getInlineKind(child);
        final inlineMsg = _getInlineMsg(child);
        result.add(_FlatField.leaf(key, depth, compiledChild, needsSafeNull,
            List.of(parentErrorPrefix), inlineKind, inlineMsg));
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Array index cache (shared with array_rule.dart pattern)
  // ---------------------------------------------------------------------------
  static const _maxCachedIndex = 256;
  static final _indexStrings =
      List.generate(_maxCachedIndex, (i) => i.toString());
  static String _indexToString(int i) =>
      i < _maxCachedIndex ? _indexStrings[i] : i.toString();
}

class _ObjectShape {
  bool ignoresPathWhenValueIsMap = false;
}

class _ChainType {
  final String rule;
  final String message;
  final bool isOptional;
  final bool isNullable;
  final List<VineRule> chainedRules;

  _ChainType(this.rule, this.message, List<VineRule> guards, this.chainedRules)
      : isOptional = guards.any((r) => r is VineOptionalRule),
        isNullable = guards.any((r) => r is VineNullableRule);
}

class _StringConstraint {
  final String rule;
  final String message;
  final bool Function(String value) accepts;

  const _StringConstraint(this.rule, this.message, this.accepts);
}

class _StringStep {
  final _StringConstraint? constraint;
  final String Function(String value)? convert;

  const _StringStep.check(this.constraint) : convert = null;
  const _StringStep.convert(this.convert) : constraint = null;
}

class _NumberConstraint {
  final String rule;
  final String message;
  final bool Function(num value) accepts;

  const _NumberConstraint(this.rule, this.message, this.accepts);
}

class _CompiledGroupRule {
  final bool Function(Map<String, dynamic> data) condition;
  final List<String> keys;
  final List<CompiledValidatorFn> compiledChildren;

  const _CompiledGroupRule(this.condition, this.keys, this.compiledChildren);
}

class _FlatField {
  final String key;
  final int depth;
  final CompiledValidatorFn? validator;
  final bool needsSafeNull;
  final bool isObjectCheck;
  final String? objectMsg;
  final List<String> errorPrefix;
  final _InlineKind inlineKind;
  final String? inlineMsg;

  _FlatField.leaf(this.key, this.depth, this.validator, this.needsSafeNull,
      this.errorPrefix, this.inlineKind, this.inlineMsg)
      : isObjectCheck = false,
        objectMsg = null;

  _FlatField.objectCheck(this.key, this.depth, this.objectMsg, this.errorPrefix)
      : validator = null,
        needsSafeNull = true,
        isObjectCheck = true,
        inlineKind = _InlineKind.closureCall,
        inlineMsg = null;
}

/// Inline-able type-check kinds for pure leaf schemas.
/// When a leaf schema is just a type-check (optionally with optional/nullable),
/// we can inline the check directly instead of calling a closure.
enum _InlineKind {
  stringCheck, // vine.string() — just `is! String`
  optionalString, // vine.string().optional() — MissingValue → skip, else is! String
  nullableString, // vine.string().nullable() — null → skip, else is! String
  closureCall, // anything else — call the compiled closure
}
