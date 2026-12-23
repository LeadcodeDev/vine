import 'package:test/test.dart';
import 'package:vine/vine.dart';

enum _Color implements VineEnumerable<String> {
  red('red');

  @override
  final String value;

  const _Color(this.value);
}

void main() {
  final modes =
      <String, Map<String, dynamic> Function(VineSchema, Map<String, dynamic>)>{
    'compiled': (schema, data) => vine.compile(schema).validate(data),
    'direct': (schema, data) => vine.validate(data, schema),
  };

  final types = <String, (dynamic Function(), Object)>{
    'string': (() => vine.string(), 'x'),
    'string with a rule': (() => vine.string().minLength(1), 'x'),
    'number': (() => vine.number(), 1),
    'boolean': (() => vine.boolean(), true),
    'date': (() => vine.date(), DateTime(2024)),
    'enum': (() => vine.enumerate(_Color.values), 'red'),
    'any': (() => vine.any(), 'x'),
    'array': (() => vine.array(vine.string()), ['x']),
    'union': (() => vine.union([vine.string(), vine.number()]), 'x'),
    'object': (
      () => vine.object({'k': vine.string()}),
      <String, dynamic>{'k': 'x'}
    ),
  };

  const present = {'a': 'x', 'b': 'x'};
  final conditions = <String,
      (dynamic Function(dynamic), Map<String, dynamic>, Map<String, dynamic>)>{
    'requiredIfExists': (
      (schema) => schema.requiredIfExist(['a', 'b']),
      present,
      {'a': 'x'}
    ),
    'requiredIfExistsAny': (
      (schema) => schema.requiredIfAnyExist(['a', 'b']),
      {'a': 'x'},
      {}
    ),
    'requiredIfMissing': (
      (schema) => schema.requiredIfMissing(['a', 'b']),
      {},
      {'a': 'x'}
    ),
    'requiredIfMissingAny': (
      (schema) => schema.requiredIfAnyMissing(['a', 'b']),
      {'a': 'x'},
      present
    ),
  };

  for (final MapEntry(key: mode, value: run) in modes.entries) {
    List<Object?> errorsOf(dynamic field, Map<String, dynamic> data) {
      final schema = vine.object({
        'a': vine.string().optional(),
        'b': vine.string().optional(),
        'f': field as VineSchema,
      });
      try {
        run(schema, {...data});
      } on VineValidationException catch (error) {
        return [
          for (final item in error.message['errors'])
            '${item['rule']} ${item['field']}'
        ];
      }
      return [];
    }

    for (final MapEntry(key: type, value: (build, value)) in types.entries) {
      for (final MapEntry(key: rule, value: (require, applies, spares))
          in conditions.entries) {
        test('$rule on an optional $type ($mode)', () {
          final orders = [
            () => require(build().optional()),
            () => require(build()).optional(),
          ];

          for (final field in orders) {
            expect(errorsOf(field(), applies), ['$rule f']);
            expect(errorsOf(field(), {...applies, 'f': null}), ['$rule f']);
            expect(errorsOf(field(), {...applies, 'f': value}), isEmpty);
            expect(errorsOf(field(), spares), isEmpty);
          }
        });
      }

      test('a $type that is not optional is still required ($mode)', () {
        final field = build().requiredIfExist(['a']);

        expect(errorsOf(field, {'a': 'x'}).last, 'requiredIfExists f');
        if (type != 'any') expect(errorsOf(field, {}), isNotEmpty);
      });
    }

    test('requiredIfAnyMissing applies from the first missing field ($mode)',
        () {
      VineString field() =>
          vine.string().optional().requiredIfAnyMissing(['a', 'b']);

      expect(errorsOf(field(), {}), ['requiredIfMissingAny f']);
      expect(errorsOf(field(), {'a': 'x'}), ['requiredIfMissingAny f']);
      expect(errorsOf(field(), {'b': 'x'}), ['requiredIfMissingAny f']);
      expect(errorsOf(field(), present), isEmpty);
    });

    test('requiredIfExist applies to an absent field in a list ($mode)', () {
      final schema = vine.object({
        'rows': vine.array(vine.object({
          'a': vine.string(),
          'f': vine.string().optional().requiredIfExist(['a']),
        }))
      });

      expect(
          () => run(schema, {
                'rows': [
                  {'a': 'x'}
                ]
              }),
          throwsA(isA<VineValidationException>()));
    });
  }
}
