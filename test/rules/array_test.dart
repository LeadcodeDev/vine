import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';
import 'package:vine/vine.dart';

void main() {
  group('VineArray', () {
    test('is support array validation on top level', () {
      final validator = vine.compile(vine.array(vine.string()));
      expect(() => validator.validate(['foo', 'bar']), returnsNormally);
    });

    test('is support array validation on top level with object', () {
      final validator =
          vine.compile(vine.array(vine.object({'value': vine.string()})));

      final payload = [
        {'value': 'foo'},
        {'value': 'bar'}
      ];

      expect(() => validator.validate(payload), returnsNormally);
    });

    test('is valid when value is string', () {
      final validator = vine.compile(
          vine.object({'value': vine.array(vine.string().minLength(2))}));

      expect(
          () => validator.validate({
                'value': ['foo']
              }),
          returnsNormally);
    });

    test('is valid when value is number', () {
      final validator =
          vine.compile(vine.object({'value': vine.array(vine.number())}));

      expect(
          () => validator.validate({
                'value': [1, 1.1]
              }),
          returnsNormally);
    });

    test('is valid when value is double', () {
      final validator = vine
          .compile(vine.object({'value': vine.array(vine.number().double())}));

      expect(
          () => validator.validate({
                'value': [1.1, 1.2]
              }),
          returnsNormally);
    });

    test('is valid when value is integer', () {
      final validator = vine
          .compile(vine.object({'value': vine.array(vine.number().integer())}));

      expect(
          () => validator.validate({
                'value': [1, 2]
              }),
          returnsNormally);
    });

    test('is valid when value is boolean', () {
      final validator =
          vine.compile(vine.object({'value': vine.array(vine.boolean())}));

      expect(
          () => validator.validate({
                'value': [true, false]
              }),
          returnsNormally);
    });

    test('is valid when value is dynamic', () {
      final validator =
          vine.compile(vine.object({'value': vine.array(vine.any())}));

      expect(
          () => validator.validate({
                'value': ['str', 1, true]
              }),
          returnsNormally);
    });

    test('is invalid when value is many type', () {
      final validator =
          vine.compile(vine.object({'value': vine.array(vine.string())}));

      expect(
          () => validator.validate({
                'value': ['foo', 1, true]
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is not array', () {
      final validator =
          vine.compile(vine.object({'value': vine.array(vine.string())}));

      expect(() => validator.validate({'value': 'foo'}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.minLength', () {
    test('is valid when value is greater than min length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).minLength(2)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is valid when value is equal to min length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).minLength(2)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is invalid when value is less than min length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).minLength(2)}));

      expect(
          () => validator.validate({
                'array': ['foo']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.maxLength', () {
    test('is valid when value is less than max length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).maxLength(3)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is valid when value is equal to max length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).maxLength(2)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is invalid when value exceeds max length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).maxLength(1)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.fixedLength', () {
    test('is valid when value has exact length', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).fixedLength(2)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is invalid when value is too short', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).fixedLength(3)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is too long', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).fixedLength(1)}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.unique', () {
    test('is valid when all values are unique', () {
      final validator = vine
          .compile(vine.object({'array': vine.array(vine.string()).unique()}));

      expect(
          () => validator.validate({
                'array': ['foo', 'bar', 'baz']
              }),
          returnsNormally);
    });

    test('is valid when array is empty', () {
      final validator = vine
          .compile(vine.object({'array': vine.array(vine.string()).unique()}));

      expect(() => validator.validate({'array': <String>[]}), returnsNormally);
    });
  });

  group('VineArray.nullable', () {
    test('is valid when value is null', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).nullable()}));

      expect(() => validator.validate({'array': null}), returnsNormally);
    });

    test('is valid when value is a valid array', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).nullable()}));

      expect(
          () => validator.validate({
                'array': ['foo']
              }),
          returnsNormally);
    });
  });

  group('VineArray.optional', () {
    test('is valid when value is absent', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).optional()}));

      expect(() => validator.validate(<String, dynamic>{}), returnsNormally);
    });

    test('is valid when value is present', () {
      final validator = vine.compile(
          vine.object({'array': vine.array(vine.string()).optional()}));

      expect(
          () => validator.validate({
                'array': ['foo']
              }),
          returnsNormally);
    });
  });

  group('VineArray.transform', () {
    test('is valid when transform is applied', () {
      final validator = vine.compile(vine.object({
        'array': vine.array(vine.number()).transform((ctx, field) {
          final list = field.value as List;
          return list.map((e) => (e as num) * 2).toList();
        }),
      }));

      final data = validator.validate({
        'array': [1, 2, 3]
      });
      expect(data['array'], [2, 4, 6]);
    });
  });

  group('VineArray.requiredIfExist', () {
    test('is valid when dependency exists and value is present', () {
      final validator = vine.compile(vine.object({
        'field': vine.string(),
        'array': vine.array(vine.string()).requiredIfExist(['field']),
      }));

      expect(
          () => validator.validate({
                'field': 'foo',
                'array': ['bar']
              }),
          returnsNormally);
    });

    test('is invalid when dependency exists and value is missing', () {
      final validator = vine.compile(vine.object({
        'field': vine.string(),
        'array': vine.array(vine.string()).requiredIfExist(['field']),
      }));

      expect(() => validator.validate({'field': 'foo'}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.requiredIfMissing', () {
    test('is valid when dependency is missing and value is present', () {
      final validator = vine.compile(vine.object({
        'field': vine.string().optional(),
        'array': vine.array(vine.string()).requiredIfMissing(['field']),
      }));

      expect(
          () => validator.validate({
                'array': ['bar']
              }),
          returnsNormally);
    });

    test('is invalid when dependency is missing and value is null', () {
      final validator = vine.compile(vine.object({
        'field': vine.string().optional(),
        'array': vine.array(vine.string()).requiredIfMissing(['field']),
      }));

      expect(() => validator.validate({'array': null}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray of objects', () {
    test('is valid when array contains valid objects', () {
      final validator = vine.compile(vine.object({
        'items': vine
            .array(vine.object({'name': vine.string(), 'age': vine.number()})),
      }));

      expect(
          () => validator.validate({
                'items': [
                  {'name': 'Alice', 'age': 30},
                  {'name': 'Bob', 'age': 25},
                ]
              }),
          returnsNormally);
    });

    test('is invalid when one object in array has missing required field', () {
      final validator = vine.compile(vine.object({
        'items': vine
            .array(vine.object({'name': vine.string(), 'age': vine.number()})),
      }));

      expect(
          () => validator.validate({
                'items': [
                  {'name': 'Alice', 'age': 30},
                  {'name': 'Bob'},
                ]
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('is valid when array of objects is empty', () {
      final validator = vine.compile(vine.object({
        'items': vine.array(vine.object({'name': vine.string()})),
      }));

      expect(() => validator.validate({'items': []}), returnsNormally);
    });
  });

  group('VineArray of numbers', () {
    test('is valid when array contains only integers', () {
      final validator = vine
          .compile(vine.object({'nums': vine.array(vine.number().integer())}));

      expect(
          () => validator.validate({
                'nums': [1, 2, 3, 4, 5]
              }),
          returnsNormally);
    });

    test('is valid when array contains only doubles', () {
      final validator = vine
          .compile(vine.object({'nums': vine.array(vine.number().double())}));

      expect(
          () => validator.validate({
                'nums': [1.1, 2.2, 3.3]
              }),
          returnsNormally);
    });

    test('is invalid when array of numbers contains a string', () {
      final validator =
          vine.compile(vine.object({'nums': vine.array(vine.number())}));

      expect(
          () => validator.validate({
                'nums': [1, 2, 'three']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray of booleans', () {
    test('is valid when array contains only booleans', () {
      final validator =
          vine.compile(vine.object({'flags': vine.array(vine.boolean())}));

      expect(
          () => validator.validate({
                'flags': [true, false, true, true]
              }),
          returnsNormally);
    });

    test('is invalid when array of booleans contains a non-boolean', () {
      final validator =
          vine.compile(vine.object({'flags': vine.array(vine.boolean())}));

      expect(
          () => validator.validate({
                'flags': [true, 'yes', false]
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray nested arrays', () {
    test('is valid when nested array contains correct types', () {
      final validator = vine.compile(vine.object({
        'matrix': vine.array(vine.array(vine.string())),
      }));

      expect(
          () => validator.validate({
                'matrix': [
                  ['a', 'b'],
                  ['c', 'd'],
                ]
              }),
          returnsNormally);
    });

    test('is invalid when nested array contains wrong type', () {
      final validator = vine.compile(vine.object({
        'matrix': vine.array(vine.array(vine.string())),
      }));

      expect(
          () => validator.validate({
                'matrix': [
                  ['a', 'b'],
                  ['c', 123],
                ]
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.minLength edge cases', () {
    test('is valid when array length is exactly at min boundary', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).minLength(3)}));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c']
              }),
          returnsNormally);
    });

    test('is valid when array length is well above min', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).minLength(1)}));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c', 'd', 'e']
              }),
          returnsNormally);
    });

    test('is invalid when array is empty with minLength 1', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).minLength(1)}));

      expect(() => validator.validate({'arr': <String>[]}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.maxLength edge cases', () {
    test('is valid when array length is exactly at max boundary', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).maxLength(3)}));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c']
              }),
          returnsNormally);
    });

    test('is invalid when array length is one over max', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).maxLength(2)}));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c']
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('is valid when array is empty with maxLength 5', () {
      final validator = vine.compile(
          vine.object({'arr': vine.array(vine.string()).maxLength(5)}));

      expect(() => validator.validate({'arr': <String>[]}), returnsNormally);
    });
  });

  group('VineArray.fixedLength with element validation', () {
    test('is valid when fixed length matches and elements are valid', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string().minLength(2)).fixedLength(2),
      }));

      expect(
          () => validator.validate({
                'arr': ['foo', 'bar']
              }),
          returnsNormally);
    });

    test('is invalid when fixed length matches but element is invalid', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string().minLength(5)).fixedLength(2),
      }));

      expect(
          () => validator.validate({
                'arr': ['hi', 'ok']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.nullable with minLength', () {
    test('is valid when value is null and nullable with minLength', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).minLength(2).nullable(),
      }));

      expect(() => validator.validate({'arr': null}), returnsNormally);
    });

    test('is valid when array meets minLength with nullable', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).minLength(2).nullable(),
      }));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c']
              }),
          returnsNormally);
    });

    test('is invalid when array is below minLength with nullable', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).minLength(3).nullable(),
      }));

      expect(
          () => validator.validate({
                'arr': ['a']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.optional with maxLength', () {
    test('is valid when value is absent and optional with maxLength', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).maxLength(3).optional(),
      }));

      expect(() => validator.validate(<String, dynamic>{}), returnsNormally);
    });

    test('is valid when array is below maxLength with optional', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).maxLength(5).optional(),
      }));

      expect(
          () => validator.validate({
                'arr': ['a', 'b']
              }),
          returnsNormally);
    });

    test('is invalid when array exceeds maxLength with optional', () {
      final validator = vine.compile(vine.object({
        'arr': vine.array(vine.string()).maxLength(2).optional(),
      }));

      expect(
          () => validator.validate({
                'arr': ['a', 'b', 'c', 'd']
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineArray.transform with filtering and mapping', () {
    test('transform can filter elements from array', () {
      final validator = vine.compile(vine.object({
        'nums': vine.array(vine.number()).transform((ctx, field) {
          final list = field.value as List;
          return list.where((e) => (e as num) > 2).toList();
        }),
      }));

      final data = validator.validate({
        'nums': [1, 2, 3, 4, 5]
      });
      expect(data['nums'], [3, 4, 5]);
    });

    test('transform can map elements to new values', () {
      final validator = vine.compile(vine.object({
        'words': vine.array(vine.string()).transform((ctx, field) {
          final list = field.value as List;
          return list.map((e) => (e as String).toUpperCase()).toList();
        }),
      }));

      final data = validator.validate({
        'words': ['hello', 'world']
      });
      expect(data['words'], ['HELLO', 'WORLD']);
    });
  });

  group('VineArray empty array validation', () {
    test('is valid when empty array is passed for basic string schema', () {
      final validator =
          vine.compile(vine.object({'arr': vine.array(vine.string())}));

      expect(() => validator.validate({'arr': <String>[]}), returnsNormally);
    });

    test('is valid when empty array is passed with nullable elements', () {
      final validator = vine
          .compile(vine.object({'arr': vine.array(vine.string().nullable())}));

      expect(() => validator.validate({'arr': []}), returnsNormally);
    });
  });

  group('VineArray length rules on a value that is not a list', () {
    final schemas = <String, VineArray Function()>{
      'minLength': () => vine.array(vine.string()).minLength(1),
      'maxLength': () => vine.array(vine.string()).maxLength(3),
      'fixedLength': () => vine.array(vine.string()).fixedLength(2),
    };
    final payloads = <String, Map<String, dynamic>>{
      'a string': {'tags': 'x'},
      'a number': {'tags': 42},
      'null': {'tags': null},
      'a missing key': {},
    };

    for (final MapEntry(key: rule, value: schema) in schemas.entries) {
      for (final MapEntry(key: label, value: payload) in payloads.entries) {
        test('$rule reports an array error for $label', () {
          final validator = vine.compile(vine.object({'tags': schema()}));

          final (error, _) = validator.tryValidate(payload);

          expect([for (final item in error!.message['errors']) item['rule']],
              ['array']);
        });
      }
    }

    test('minLength reports an array error for a top-level string', () {
      final validator = vine.compile(vine.array(vine.string()).minLength(2));

      final (error, _) = validator.tryValidate('str');

      expect([for (final item in error!.message['errors']) item['rule']],
          ['array']);
    });
  });

  group('VineArray element errors', () {
    List<List<String>> errorPaths(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return [
        for (final item in error!.message['errors'])
          (item['field'] as String).split('.')
      ];
    }

    test('reports each invalid element with its own index', () {
      final validator = vine.compile(vine.array(vine.string()));

      final paths = errorPaths(validator, ['a', 1, 'b', 2]);

      expect(paths.map((path) => path.first), ['1', '3']);
    });

    test('reports each invalid number with its own index', () {
      final validator = vine.compile(vine.array(vine.number()));

      final paths = errorPaths(validator, [1, 'x', '2', 'y']);

      expect(paths.map((path) => path.first), ['1', '3']);
    });

    test('returns each number at its own position', () {
      final validator = vine.compile(vine.array(vine.number()));

      expect(validator.validate([1, '2', 3.5]), [1, 2, 3.5]);
    });

    test('reports the index of the current call on a reused validator', () {
      final validator = vine.compile(vine.array(vine.string()));

      errorPaths(validator, ['a', 'b', 'c', 3]);
      final paths = errorPaths(validator, [0]);

      expect(paths.map((path) => path.first), ['0']);
    });

    test('reports an invalid element after an empty list was validated', () {
      final validator = vine.compile(vine.array(vine.string()));

      expect(validator.validate([]), []);
      final paths = errorPaths(validator, ['a', 1]);

      expect(paths.map((path) => path.first), ['1']);
    });

    test('reports both indexes of an invalid element of a nested list', () {
      final validator = vine.compile(vine.array(vine.array(vine.string())));

      final paths = errorPaths(validator, [
        ['a'],
        ['b', 'c'],
        ['d', 2]
      ]);

      expect(paths.map((path) => path.take(2)), [
        ['2', '1']
      ]);
    });

    test('reports both indexes for each inner list of strings with a rule', () {
      final validator =
          vine.compile(vine.array(vine.array(vine.string().minLength(2))));

      final paths = errorPaths(validator, [
        ['ab', 'c'],
        ['ab', 'cd', 'e']
      ]);

      expect(paths.map((path) => path.take(2)), [
        ['0', '1'],
        ['1', '2']
      ]);
    });

    test('ends the path of a string with a rule with the key of its list', () {
      final validator = vine.compile(
          vine.object({'tags': vine.array(vine.string().minLength(2))}));

      final paths = errorPaths(validator, {
        'tags': ['ab', 'c']
      });

      expect(paths, [
        ['1', 'tags']
      ]);
    });

    test('reports each invalid union element with its own index', () {
      final validator =
          vine.compile(vine.array(vine.union([vine.string(), vine.number()])));

      final paths = errorPaths(validator, ['a', true, 1, false]);

      expect(paths.map((path) => path.first), ['1', '3']);
      expect(paths.map((path) => path.length).toSet(), hasLength(1));
    });

    test('reports union elements the same way on every call', () {
      final validator =
          vine.compile(vine.array(vine.union([vine.string(), vine.number()])));

      final first = errorPaths(validator, ['a', true, 1, false]);
      final second = errorPaths(validator, ['a', true, 1, false]);

      expect(second, first);
    });

    test('reports each invalid element of a list held by an object', () {
      final validator =
          vine.compile(vine.object({'tags': vine.array(vine.string())}));

      final paths = errorPaths(validator, {
        'tags': ['a', 1, 'b', 2]
      });

      expect(paths.map((path) => path.first), ['1', '3']);
      expect(paths.map((path) => path.last), ['tags', 'tags']);
    });
  });

  group('VineArray of strings', () {
    List<Map<String, Object>> errorsOf(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return List<Map<String, Object>>.from(error!.message['errors']);
    }

    List<String> fieldsOf(Validator validator, dynamic data) =>
        [for (final item in errorsOf(validator, data)) item['field'] as String];

    test('returns the list unchanged', () {
      final validator = vine.compile(vine.array(vine.string()));
      final data = ['a', 'b'];

      expect(validator.validate(data), data);
    });

    test('reports the message, the rule and the path of an invalid element',
        () {
      final validator =
          vine.compile(vine.array(vine.string(message: 'text only')));

      expect(errorsOf(validator, ['a', 1]), [
        {'message': 'text only', 'rule': 'string', 'field': '1.'}
      ]);
    });

    test('rejects null at its index', () {
      final validator = vine.compile(vine.array(vine.string()));

      expect(fieldsOf(validator, ['a', null, 'b']), ['1.']);
    });

    test('reports an element whose index is 300', () {
      final validator = vine.compile(vine.array(vine.string()));
      final data = [for (var i = 0; i <= 300; i++) i == 300 ? 0 : 'x'];

      expect(fieldsOf(validator, data), ['300.']);
    });

    test('puts the keys of the parent objects before the index', () {
      final validator = vine.compile(vine.object({
        'profile': vine.object({'tags': vine.array(vine.string())})
      }));

      final fields = fieldsOf(validator, {
        'profile': {
          'tags': ['a', 1, 2]
        }
      });

      expect(fields, ['profile.1.tags', 'profile.2.tags']);
    });

    test('puts the index of the outer list before the index of the inner one',
        () {
      final validator = vine.compile(vine.array(vine.array(vine.string())));

      final fields = fieldsOf(validator, [
        ['a'],
        ['b', 2, 'c', 3]
      ]);

      expect(fields, ['1.1.', '1.3.']);
    });

    test('reports the index of each call when a valid call comes between', () {
      final validator = vine.compile(vine.array(vine.string()));

      final first = fieldsOf(validator, ['a', 'b', 2]);
      validator.validate(['a', 'b', 'c']);
      final second = fieldsOf(validator, [0, 'b']);

      expect([
        first,
        second
      ], [
        ['2.'],
        ['0.']
      ]);
    });

    test('reports only the list when a list rule fails', () {
      final validator = vine.compile(vine.array(vine.string()).minLength(3));

      final errors = errorsOf(validator, ['a', 1]);

      expect(errors.map((item) => item['rule']), ['array.minLength']);
    });

    test('applies the rules of an element that has some', () {
      final validator = vine.compile(vine.array(vine.string().minLength(2)));

      final errors = errorsOf(validator, ['ab', 'c']);

      expect(errors.map((item) => (item['rule'], item['field'])),
          [('minLength', '1.')]);
    });

    test('accepts null when the element is nullable', () {
      final validator = vine.compile(vine.array(vine.string().nullable()));
      final data = ['a', null];

      expect(validator.validate(data), data);
    });
  });

  group('VineArray of objects that change no value', () {
    List<Map<String, Object>> errorsOf(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return List<Map<String, Object>>.from(error!.message['errors']);
    }

    List<Object?> rulesOf(Validator validator, dynamic data) =>
        [for (final item in errorsOf(validator, data)) item['rule']];

    List<Object?> fieldsOfObjectErrors(Validator validator, dynamic data) => [
          for (final item in errorsOf(validator, data))
            if (item['rule'] == 'object') item['field']
        ];

    VineSchema people() => vine.array(vine.object({'n': vine.string()}));

    test('returns the list unchanged', () {
      final validator = vine.compile(people());
      final data = [
        {'n': 'a'},
        {'n': 'b'}
      ];

      expect(validator.validate(data), data);
    });

    test('reports a value that is not a list', () {
      final validator = vine.compile(people());

      expect(rulesOf(validator, {'n': 'a'}), ['array']);
    });

    test('reports only the list when a list rule fails', () {
      final validator = vine
          .compile(vine.array(vine.object({'n': vine.string()})).minLength(2));

      expect(rulesOf(validator, [5]), ['array.minLength']);
    });

    test('reports an element that is not an object at its index', () {
      final validator = vine.compile(people());

      final fields = fieldsOfObjectErrors(validator, [
        {'n': 'a'},
        3,
        {'n': 'b'},
        null
      ]);

      expect(fields, ['1.', '3.']);
    });

    test('reports the elements in order, whatever is wrong with each', () {
      final validator = vine.compile(people());

      final rules = rulesOf(validator, [
        3,
        {'n': 1},
        4
      ]);

      expect(rules, ['object', 'string', 'object']);
    });

    test('puts the keys of the parent objects before the index', () {
      final validator = vine.compile(vine.object({
        'team': vine.object({'users': people()})
      }));

      final fields = fieldsOfObjectErrors(validator, {
        'team': {
          'users': [
            {'n': 'a'},
            7
          ]
        }
      });

      expect(fields, ['team.1.users']);
    });

    test('puts the indexes of the outer lists before the index', () {
      final validator = vine.compile(vine.array(vine.array(people())));

      final fields = fieldsOfObjectErrors(validator, [
        [
          [
            {'n': 'a'},
            1
          ]
        ]
      ]);

      expect(fields, ['0.0.1.']);
    });

    test('reports the index of each call when a valid call comes between', () {
      final validator = vine.compile(people());

      final first = fieldsOfObjectErrors(validator, [
        {'n': 'a'},
        {'n': 'b'},
        2
      ]);
      validator.validate([
        {'n': 'a'}
      ]);
      final second = fieldsOfObjectErrors(validator, [
        0,
        {'n': 'b'}
      ]);

      expect([
        first,
        second
      ], [
        ['2.'],
        ['0.']
      ]);
    });

    test('reports a field of an element by its key alone', () {
      final validator = vine.compile(people());

      final errors = errorsOf(validator, [
        7,
        {'n': 1}
      ]);

      expect(errors.map((item) => item['field']), ['0.', 'n']);
    });

    test('applies the rule of a field', () {
      final validator = vine
          .compile(vine.array(vine.object({'n': vine.string().minLength(2)})));

      final rules = rulesOf(validator, [
        {'n': 'ab'},
        {'n': 'c'},
        5
      ]);

      expect(rules, ['minLength', 'object']);
    });

    test('accepts an element that leaves an optional field out', () {
      final validator = vine
          .compile(vine.array(vine.object({'n': vine.string().optional()})));
      final data = [
        <String, dynamic>{},
        {'n': 'a'}
      ];

      expect(validator.validate(data), data);
    });

    test('rejects an optional field that is not a string', () {
      final validator = vine
          .compile(vine.array(vine.object({'n': vine.string().optional()})));

      final rules = rulesOf(validator, [
        {'n': 1},
        'x'
      ]);

      expect(rules, ['string', 'object']);
    });

    test('keeps the index in the path of a field of a nested object', () {
      final validator = vine.compile(vine.array(vine.object({
        'a': vine.object({'b': vine.string()})
      })));

      final errors = errorsOf(validator, [
        {
          'a': {'b': 'x'}
        },
        {
          'a': {'b': 1}
        }
      ]);

      expect(errors.map((item) => item['field']), ['1.a.b']);
    });

    test('converts the number of each element', () {
      final validator =
          vine.compile(vine.array(vine.object({'n': vine.number()})));

      final result = validator.validate([
        {'n': '1'},
        {'n': 2}
      ]);

      expect(result, [
        {'n': 1},
        {'n': 2}
      ]);
    });
  });
}
