import 'package:test/test.dart';
import 'package:vine/vine.dart';

import '../support/delegating_reporter.dart';

typedef Run = Object? Function(VineSchema schema, Object? data);

void main() {
  final modes = <String, Run>{
    'compiled': (schema, data) => vine.compile(schema).validate(data),
    'compiled, custom reporter': (schema, data) {
      vine.errorReporter = (_) => DelegatingReporter();
      addTearDown(() => vine.errorReporter = SimpleErrorReporter.new);
      return vine.compile(schema).validate(data);
    },
    'direct': (schema, data) =>
        vine.validate(data as Map<String, dynamic>, schema),
  };

  group('A list at the root', () {
    List<Object?> fieldsOf(VineSchema schema, Object data) {
      final (error, _) = vine.compile(schema).tryValidate(data);
      return [for (final item in error?.message['errors'] ?? []) item['field']];
    }

    test('starts the path with the index', () {
      final rows = vine.array(vine.object({'k': vine.number()}));

      expect(fieldsOf(vine.array(vine.string()), ['a', 1]), ['1']);
      expect(
          fieldsOf(vine.array(vine.array(vine.number())), [
            [1, 'a']
          ]),
          ['0.1']);
      expect(
          fieldsOf(rows, [
            {'k': 1},
            {'k': 'a'}
          ]),
          ['1.k']);
    });

    test('compares siblings in an element', () {
      final rows = vine.array(
          vine.object({'a': vine.string(), 'b': vine.string().sameAs('a')}));

      expect(
          fieldsOf(rows, [
            {'a': 'x', 'b': 'x'}
          ]),
          isEmpty);
      expect(
          fieldsOf(rows, [
            {'a': 'x', 'b': 'x'},
            {'a': 'x', 'b': 'y'}
          ]),
          ['1.b']);
    });
  });

  for (final MapEntry(key: mode, value: run) in modes.entries) {
    List<Map<String, Object>> errorsOf(VineSchema schema, Object? data) {
      try {
        run(schema, data);
      } on VineValidationException catch (error) {
        return List<Map<String, Object>>.from(error.message['errors'] as List);
      }
      return [];
    }

    Object? fieldOf(VineSchema schema, Object? data) =>
        errorsOf(schema, data).last['field'];

    Object? ruleOf(VineSchema schema, Object? data) =>
        errorsOf(schema, data).last['rule'];

    group('The location of an error ($mode)', () {
      VineObject number() => vine.object({'k': vine.number()});
      VineObject text() => vine.object({'k': vine.string()});

      test('is the key of a nested object that is not an object', () {
        for (final child in [number(), text(), number().nullable()]) {
          expect(fieldOf(vine.object({'f': child}), {'f': 1}), 'f');
        }
      });

      test('is the full path of a field in a nested object', () {
        for (final child in [number(), text(), number().nullable()]) {
          expect(
              fieldOf(vine.object({'f': child}), {
                'f': {'k': true}
              }),
              'f.k');
        }
      });

      test('is the full path through three objects', () {
        for (final child in [number(), text()]) {
          final schema = vine.object({
            'a': vine.object({'b': child})
          });

          expect(
              fieldOf(schema, {
                'a': {'b': 1}
              }),
              'a.b');
          expect(
              fieldOf(schema, {
                'a': {
                  'b': {'k': true}
                }
              }),
              'a.b.k');
        }
      });

      final shapes = <String, VineObject Function()>{
        'strings': () => vine.object({'k': vine.string()}),
        'string with a rule': () =>
            vine.object({'k': vine.string().minLength(2)}),
        'string and number': () =>
            vine.object({'n': vine.number(), 'k': vine.string()}),
        'optional string': () => vine.object({'k': vine.string().optional()}),
        'nullable string': () => vine.object({'k': vine.string().nullable()}),
        'optional number': () =>
            vine.object({'n': vine.number().optional(), 'k': vine.string()}),
        'nullable number': () => vine.object({'k': vine.number().nullable()}),
        'string that changes': () => vine.object({'k': vine.string().trim()}),
        'string that changes and optional number': () => vine
            .object({'n': vine.number().optional(), 'k': vine.string().trim()}),
        'union': () => vine.object({
              'k': vine.union([vine.string(), vine.number()])
            }),
        'transformed object': () =>
            vine.object({'k': vine.string()}).transform((_, f) => f.value),
      };

      for (final MapEntry(key: shape, value: object) in shapes.entries) {
        test('is the same for an object and for a list: $shape', () {
          const bad = {'n': 1, 'k': true};
          final schemas = [
            vine.object({'f': object()}),
            vine.object({'f': object(), 'z': vine.number()}),
            vine.object({'f': object(), 'z': vine.string().trim()}),
            vine.object({'f': object().nullable()}),
          ];

          for (final schema in schemas) {
            expect(fieldOf(schema, {'f': bad, 'z': 1}), 'f.k');
            expect(fieldOf(schema, {'f': 1, 'z': 1}), 'f');
          }
          expect(
              fieldOf(vine.object({'rows': vine.array(object())}), {
                'rows': [bad]
              }),
              'rows.0.k');
        });
      }

      test('is the full path of a field in a group', () {
        final schema = vine.object({
          'f': vine
              .group((group) => group.when((_) => true, {'k': vine.string()}))
        });

        expect(
            fieldOf(schema, {
              'f': {'k': 1}
            }),
            'f.k');
      });

      test('ignores the objects and lists placed before the field', () {
        final schema = vine.object({
          'o': number(),
          'l': vine.array(vine.number()),
          'p': number(),
          'z': vine.string(),
        });
        Map<String, dynamic> data(Object p, Object z) => {
              'o': {'k': 1},
              'l': [1],
              'p': {'k': p},
              'z': z
            };

        expect(fieldOf(schema, data(true, 'z')), 'p.k');
        expect(fieldOf(schema, data(1, 1)), 'z');
      });

      test('ends with the index of an element', () {
        final nested =
            vine.object({'grid': vine.array(vine.array(vine.number()))});

        expect(
            fieldOf(nested, {
              'grid': [
                [1, 'a']
              ]
            }),
            'grid.0.1');
        expect(
            fieldOf(vine.object({'tags': vine.array(vine.number())}), {
              'tags': [1, 'a']
            }),
            'tags.1');
      });

      test('has the index before the key of a field of an element', () {
        for (final row in [number(), text(), number().nullable()]) {
          final schema = vine.object({'rows': vine.array(row)});

          expect(
              fieldOf(schema, {
                'rows': [7]
              }),
              'rows.0');
          expect(
              fieldOf(schema, {
                'rows': [
                  {'k': true}
                ]
              }),
              'rows.0.k');
        }
      });

      test('is the path of a union', () {
        final union = vine.union([vine.string(), vine.number()]);

        expect(
            fieldOf(
                vine.object({
                  'f': vine.object({'u': union})
                }),
                {
                  'f': {'u': true}
                }),
            'f.u');
        expect(
            fieldOf(vine.object({'l': vine.array(union)}), {
              'l': ['a', true]
            }),
            'l.1');
      });

      test('keeps the name of the list in the message of an element', () {
        final schema = vine.object({
          'tags': vine.array(vine.union([vine.string(), vine.number()]))
        });

        expect(
            errorsOf(schema, {
              'tags': ['ab', true]
            }).single['message'],
            contains('tags'));
      });

      test('is the container and the name in a callback', () {
        final seen = <String>[];
        VineAny probe() => vine.any().transform((_, field) {
              seen.add([...field.customKeys, field.name].join('.'));
              return field.value;
            });

        run(
            vine.object({
              'f': probe(),
              'o': vine.object({'f': probe()}),
              'l': vine.array(probe()),
            }),
            <String, dynamic>{
              'f': 1,
              'o': {'f': 1},
              'l': [1, 2]
            });

        expect(seen, ['f', 'o.f', 'l.0', 'l.1']);
      });
    });

    group('A rule that reads another field ($mode)', () {
      VineObject pair() =>
          vine.object({'a': vine.string(), 'b': vine.string().sameAs('a')});
      VineObject distinct() =>
          vine.object({'a': vine.string(), 'b': vine.string().notSameAs('a')});
      const equal = {'a': 'x', 'b': 'x'};
      const different = {'a': 'x', 'b': 'y'};

      final places =
          <String, (VineSchema Function(VineObject), Object Function(Map))>{
        'in a nested object': (
          (schema) => vine.object({'f': schema}),
          (data) => <String, dynamic>{'f': data}
        ),
        'in a list': (
          (schema) => vine.object({'rows': vine.array(schema)}),
          (data) => <String, dynamic>{
                'rows': [data, data]
              }
        ),
      };

      for (final MapEntry(key: place, value: (wrap, put)) in places.entries) {
        test('compares siblings $place', () {
          expect(errorsOf(wrap(pair()), put(equal)), isEmpty);
          expect(ruleOf(wrap(pair()), put(different)), 'sameAs');
          expect(errorsOf(wrap(distinct()), put(different)), isEmpty);
          expect(ruleOf(wrap(distinct()), put(equal)), 'notSameAs');
        });
      }

      for (final (kind, schema, value)
          in <(String, VineSchema Function(), Object)>[
        ('an object', () => vine.object({'a': vine.string()}), {'a': 'other'}),
        ('a list', () => vine.array(vine.string()), ['other']),
      ]) {
        test('compares siblings placed after $kind', () {
          VineObject after(VineString b) =>
              vine.object({'first': schema(), 'a': vine.string(), 'b': b});
          Map<String, dynamic> data(Map<String, String> pair) =>
              {'first': value, ...pair};

          expect(
              errorsOf(after(vine.string().sameAs('a')), data(equal)), isEmpty);
          expect(ruleOf(after(vine.string().notSameAs('a')), data(equal)),
              'notSameAs');
        });
      }

      test('compares dates in a list', () {
        final schema = vine.object({
          'rows': vine.array(vine.object({
            'start': vine.string(),
            'end': vine.date().afterField('start'),
          }))
        });

        expect(
            errorsOf(schema, {
              'rows': [
                {'start': '2024-01-01', 'end': '2024-02-01'}
              ]
            }),
            isEmpty);
        expect(
            ruleOf(schema, {
              'rows': [
                {'start': '2024-01-01', 'end': '2023-02-01'}
              ]
            }),
            'date.afterField');
      });

      test('compares siblings from a union in a list', () {
        final schema = vine.object({
          'rows': vine.array(vine.object({
            'a': vine.string(),
            'b': vine.union([vine.string().sameAs('a'), vine.number()]),
          }))
        });

        expect(
            errorsOf(schema, {
              'rows': [equal]
            }),
            isEmpty);
        expect(
            ruleOf(schema, {
              'rows': [different]
            }),
            'union');
      });

      test('compares siblings in a map with other key types', () {
        final data = <String, dynamic>{
          'f': <dynamic, dynamic>{'a': 'x', 'b': 'x'}
        };

        expect(errorsOf(vine.object({'f': pair()}), data), isEmpty);
      });

      test('confirms an element with the name of its list', () {
        final schema =
            vine.object({'pw': vine.array(vine.string().confirmed())});

        expect(
            errorsOf(schema, <String, dynamic>{
              'pw': ['x'],
              'pw_confirmation': 'x'
            }),
            isEmpty);
        expect(
            errorsOf(
                vine.object({
                  'pw': vine.array(vine.union([vine.string().confirmed()]))
                }),
                <String, dynamic>{
                  'pw': ['x'],
                  'pw_confirmation': 'x'
                }),
            isEmpty);
      });
    });

    group('requiredIf on an object ($mode)', () {
      VineObject child() => vine.object({'k': vine.string()}).nullable();

      final cases = <(String, VineObject Function(), Map<String, dynamic>)>[
        (
          'requiredIfExists',
          () => child().requiredIfExist(['a']),
          {'a': 'x', 'f': null}
        ),
        (
          'requiredIfExistsAny',
          () => child().requiredIfAnyExist(['a', 'b']),
          {'a': 'x', 'f': null}
        ),
        (
          'requiredIfMissing',
          () => child().requiredIfMissing(['a']),
          {'f': null}
        ),
        (
          'requiredIfMissingAny',
          () => child().requiredIfAnyMissing(['a', 'b']),
          {'f': null}
        ),
      ];

      for (final (rule, object, data) in cases) {
        VineObject schema() =>
            vine.object({'a': vine.string().optional(), 'f': object()});

        test('$rule reports a null object', () {
          final error = errorsOf(schema(), data).single;

          expect((error['rule'], error['field']), (rule, 'f'));
        });

        test('$rule reports a missing object and leaves the input as it is',
            () {
          final input = {...data}..remove('f');
          final before = {...input};

          expect(ruleOf(schema(), input), 'object');
          expect(input, before);
        });

        test('$rule accepts an object that is present', () {
          final input = {
            ...data,
            'f': <String, dynamic>{'k': 'v'}
          };

          expect(errorsOf(schema(), input), isEmpty);
        });
      }

      test('reports the field of a leaf', () {
        final schema = vine.object({
          'a': vine.string(),
          'f': vine.string().nullable().requiredIfExist(['a']),
        });

        expect(fieldOf(schema, <String, dynamic>{'a': 'x', 'f': null}), 'f');
      });
    });
  }
}
