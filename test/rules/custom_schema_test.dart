import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';
import 'package:vine/vine.dart';

final class _EvenOnly implements VineSchema {
  @override
  void parse(VineValidationContext ctx, VineFieldContext field) {
    final value = field.value;
    if (value is! int || value.isOdd) {
      ctx.errorReporter
          .report('even', [...field.customKeys, field.name], 'must be even');
    }
  }

  @override
  VineSchema clone() => _EvenOnly();

  @override
  Map<String, dynamic> introspect({String? name}) => {'type': 'integer'};
}

final class _Doubler implements VineSchema {
  @override
  void parse(VineValidationContext ctx, VineFieldContext field) {
    field.mutate((field.value as int) * 2);
  }

  @override
  VineSchema clone() => _Doubler();

  @override
  Map<String, dynamic> introspect({String? name}) => {'type': 'integer'};
}

void main() {
  group('Custom schema in a compiled object', () {
    List<String> errorFields(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return [
        for (final item in error!.message['errors']) item['field'] as String
      ];
    }

    test('rejects an invalid value in a nested object', () {
      final validator = vine.compile(vine.object({
        'user': vine.object({'name': vine.string(), 'age': _EvenOnly()}),
      }));

      final fields = errorFields(validator, {
        'user': {'name': 'a', 'age': 3}
      });

      expect(fields, ['user.age']);
    });

    test('accepts a valid value in a nested object', () {
      final validator = vine.compile(vine.object({
        'user': vine.object({'name': vine.string(), 'age': _EvenOnly()}),
      }));
      final data = {
        'user': {'name': 'a', 'age': 4}
      };

      expect(validator.validate(data), data);
    });

    test('returns the value the schema wrote', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
        'count': _Doubler(),
      }));

      expect(validator.validate({'name': 'a', 'count': 2}),
          {'name': 'a', 'count': 4});
    });

    test('gives the schema the index of its list element', () {
      final validator = vine.compile(vine.array(vine.object({
        'name': vine.string(),
        'age': _EvenOnly(),
      })));

      final fields = errorFields(validator, [
        {'name': 'a', 'age': 2},
        {'name': 'b', 'age': 3},
      ]);

      expect(fields, ['1.age']);
    });

    test('returns each value written by the schema of a list element', () {
      final validator = vine.compile(vine.array(_Doubler()));

      expect(validator.validate([1, 2, 3]), [2, 4, 6]);
    });
  });
}
