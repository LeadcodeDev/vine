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
  }
}
