import 'package:test/test.dart';
import 'package:vine/vine.dart';

typedef _Run = Map<String, dynamic> Function(
    VineSchema schema, Map<String, dynamic> data);

final Map<String, _Run> _modes = {
  'compiled': (schema, data) => vine.compile(schema).validate(data),
  'direct': (schema, data) => vine.validate(data, schema),
};

void main() {
  for (final MapEntry(key: mode, value: run) in _modes.entries) {
    group('$mode: fields after a null nullable field', () {
      test('date then string keeps the following field', () {
        final schema = vine.object({
          'at': vine.date().nullable(),
          'after': vine.string(),
        });

        expect(run(schema, {'at': null, 'after': 'x'}),
            {'at': null, 'after': 'x'});
      });

      test('number then nullable string keeps the following field', () {
        final schema = vine.object({
          'a': vine.number(),
          'n': vine.string().nullable(),
          'after': vine.string(),
        });

        expect(run(schema, {'a': 1, 'n': null, 'after': 'x'}),
            {'a': 1, 'n': null, 'after': 'x'});
      });

      test('string then nullable number keeps the following field', () {
        final schema = vine.object({
          'a': vine.string(),
          'n': vine.number().nullable(),
          'after': vine.string(),
        });

        expect(run(schema, {'a': 'y', 'n': null, 'after': 'x'}),
            {'a': 'y', 'n': null, 'after': 'x'});
      });

      test('pure nullable string still validates the following field', () {
        final schema = vine.object({
          'n': vine.string().minLength(1).nullable(),
          'after': vine.string(),
        });

        expect(() => run(schema, {'n': null, 'after': 1}),
            throwsA(isA<VineValidationException>()));
      });

      test('nested pure object still validates the following field', () {
        final schema = vine.object({
          'obj': vine.object({
            'n': vine.string().minLength(1).nullable(),
            'after': vine.string(),
          }),
        });

        expect(
            () => run(schema, {
                  'obj': {'n': null, 'after': 1}
                }),
            throwsA(isA<VineValidationException>()));
      });

      test('object with transform keeps the following field', () {
        final schema = vine.object({
          'at': vine.date().nullable(),
          'after': vine.string(),
        }).transform((ctx, field) => field.value);

        expect(run(schema, {'at': null, 'after': 'x'}),
            {'at': null, 'after': 'x'});
      });
    });

    group('$mode: optional field left out', () {
      final cases = <String, VineSchema>{
        'string': vine.string().optional(),
        'array': vine.array(vine.string()).optional(),
        'object': vine.object({'k': vine.string()}).optional(),
        'any': vine.any().optional(),
      };

      for (final MapEntry(key: kind, value: optional) in cases.entries) {
        test('$kind is absent from the result and keeps later fields', () {
          final schema = vine.object({
            'a': vine.number(),
            's': optional,
            'after': vine.string(),
          });

          expect(run(schema, {'a': 1, 'after': 'x'}), {'a': 1, 'after': 'x'});
        });
      }

      test('pure optional string still validates the following field', () {
        final schema = vine.object({
          's': vine.string().minLength(1).optional(),
          'after': vine.string(),
        });

        expect(() => run(schema, {'after': 1}),
            throwsA(isA<VineValidationException>()));
      });

      test('nested optional does not remove a root key of the same name', () {
        final schema = vine.object({
          'name': vine.string(),
          'sub': vine.object({
            'name': vine.string().minLength(2).optional(),
          }),
        });
        final input = <String, dynamic>{
          'name': 'root',
          'sub': <String, dynamic>{},
        };

        expect(run(schema, input), {'name': 'root', 'sub': {}});
        expect(input, {'name': 'root', 'sub': {}});
      });
    });

    group('$mode: optional object', () {
      VineObject address() =>
          vine.object({'city': vine.string(), 'zip': vine.number()}).optional();

      Object? rulesOf(VineSchema schema, Map<String, dynamic> data) {
        try {
          run(schema, data);
          return null;
        } on VineValidationException catch (error) {
          return (error.message['errors'] as List)
              .map((item) => (item as Map)['rule'])
              .toList();
        }
      }

      test('is absent from the result when left out', () {
        final schema = vine.object({'address': address()});
        expect(run(schema, {}), {});
      });

      test('still validates and converts a present value', () {
        final schema = vine.object({'address': address()});
        expect(
            run(schema, {
              'address': {'city': 'Paris', 'zip': '75001'}
            }),
            {
              'address': {'city': 'Paris', 'zip': 75001}
            });
        expect(
            rulesOf(schema, {
              'address': {'city': 1, 'zip': 1}
            }),
            ['string']);
        expect(rulesOf(schema, {'address': 'Paris'}), ['object']);
      });

      test('rejects null unless it is also nullable', () {
        expect(rulesOf(vine.object({'address': address()}), {'address': null}),
            ['object']);

        final both = vine.object({'address': address().nullable()});
        expect(run(both, {'address': null}), {'address': null});
        expect(run(both, {}), {});
      });

      test('can be left out of a transformed object', () {
        final schema = vine.object({
          'address': address(),
          'after': vine.string(),
        }).transform((ctx, field) => field.value);
        expect(run(schema, {'after': 'x'}), {'after': 'x'});
        expect(rulesOf(schema, {'after': 1}), ['string']);
      });

      test('can be left out of a nested object and of a list element', () {
        final schema = vine.object({
          'user': vine.object({'name': vine.string(), 'address': address()}),
          'rows': vine.array(vine.object({'address': address()})),
        });
        final data = <String, dynamic>{
          'user': <String, dynamic>{'name': 'a'},
          'rows': [<String, dynamic>{}],
        };
        expect(run(schema, data), data);
      });

      test('can contain another optional object', () {
        final schema = vine.object({
          'user': vine.object({'address': address()}).optional(),
        });
        expect(run(schema, {}), {});
        expect(run(schema, {'user': <String, dynamic>{}}), {'user': {}});
      });

      test('fields that follow the missing object are still validated', () {
        final schema = vine.object({
          'user': vine.object({
            'name': vine.string(),
            'home': vine.object({'city': vine.string()}),
          }).optional(),
          'other': vine.object({'id': vine.string()}),
          'after': vine.string(),
        });
        expect(
            run(schema, {
              'other': {'id': 'x'},
              'after': 'y'
            }),
            {
              'other': {'id': 'x'},
              'after': 'y'
            });
        expect(
            rulesOf(schema, {
              'other': {'id': 1},
              'after': 'y'
            }),
            ['string']);
        expect(
            rulesOf(schema, {
              'user': {'name': 'a'},
              'other': {'id': 'x'},
              'after': 'y'
            }),
            contains('object'));
        expect(rulesOf(schema, {'user': null, 'other': {}, 'after': 'y'}),
            ['object']);
      });

      test('works with the object used on its own', () {
        expect(
            run(address(), {'city': 'a', 'zip': '1'}), {'city': 'a', 'zip': 1});
      });

      test('a required object left out is still rejected', () {
        VineObject parent() => vine.object({
              'address': vine.object({'city': vine.string()}),
            });
        expect(rulesOf(parent(), {}), contains('object'));
        expect(rulesOf(parent().transform((ctx, field) => field.value), {}),
            ['object', 'object']);
        expect(
            rulesOf(
                vine.object({
                  'address': vine.object({'city': vine.string()}).nullable()
                }),
                {}),
            contains('object'));
      });
    });

    group('$mode: nullable object', () {
      test('nullable object accepts null and keeps later fields', () {
        final schema = vine.object({
          'n': vine.object({'k': vine.string()}).nullable(),
          'after': vine.string(),
        });

        expect(
            run(schema, {'n': null, 'after': 'x'}), {'n': null, 'after': 'x'});
      });

      test('nullable object still validates a present value', () {
        final schema = vine.object({
          'n': vine.object({'k': vine.string()}).nullable(),
        });

        expect(
            () => run(schema, {
                  'n': {'k': 1}
                }),
            throwsA(isA<VineValidationException>()));
      });

      test('nullable object accepts null inside a transformed object', () {
        final schema = vine.object({
          'n': vine.object({'k': vine.string()}).nullable(),
          'after': vine.string(),
        }).transform((ctx, field) => field.value);

        expect(
            run(schema, {'n': null, 'after': 'x'}), {'n': null, 'after': 'x'});
      });

      test('object without nullable still rejects null', () {
        final schema = vine.object({
          'n': vine.object({'k': vine.string()}),
          'after': vine.string(),
        });

        expect(() => run(schema, {'n': null, 'after': 'x'}),
            throwsA(isA<VineValidationException>()));
      });
    });
  }

  test('a compiled optional object of strings is returned without a copy', () {
    final address = vine.object({'city': vine.string()}).optional();
    final data = <String, dynamic>{'city': 'Paris'};
    expect(vine.compile(address).validate(data), same(data));
  });
}
