import 'package:test/test.dart';
import 'package:vine/src/rules/group_object_rule.dart';
import 'package:vine/vine.dart';

void main() {
  final flat = vine.compile(vine.object({
    'name': vine.string(),
    'age': vine.number(),
    'active': vine.boolean(),
  }));

  final optionalKeys = vine.compile(vine.object({
    'name': vine.string(),
    'age': vine.number().optional(),
    'score': vine.number().nullable(),
  }));

  final nested = vine.compile(vine.object({
    'id': vine.number(),
    'address': vine.object({'zip': vine.number(), 'city': vine.string()}),
    'tags': vine.array(vine.number()),
  }));

  final rows = vine.compile(vine.array(vine.object({'id': vine.number()})));

  final nullableObject = vine.compile(vine.object({
    'owner': vine.object({
      'id': vine.number(),
      'name': vine.string().optional(),
    }).nullable(),
  }));

  final sameAs = vine.compile(vine.object({
    'id': vine.number(),
    'a': vine.string(),
    'b': vine.string().sameAs('a'),
  }));

  group('Unchanged data is returned without a copy', () {
    void expectSame(Validator validator, Object data) {
      expect(validator.validate(data), same(data));
    }

    test('flat object', () {
      expectSame(
          flat, <String, dynamic>{'name': 'a', 'age': 1, 'active': true});
    });

    test('object with optional and nullable keys', () {
      expectSame(optionalKeys, <String, dynamic>{'name': 'a', 'score': null});
      expectSame(
          optionalKeys, <String, dynamic>{'name': 'a', 'age': 1, 'score': 2.5});
    });

    test('nested object and list', () {
      expectSame(nested, <String, dynamic>{
        'id': 1,
        'address': <String, dynamic>{'zip': 75001, 'city': 'Paris'},
        'tags': [1, 2],
      });
    });

    test('list of objects', () {
      expectSame(rows, [
        <String, dynamic>{'id': 1},
        <String, dynamic>{'id': 2},
      ]);
    });

    test('nullable object', () {
      expectSame(nullableObject, <String, dynamic>{
        'owner': <String, dynamic>{'id': 1, 'name': 'a'},
      });
      expectSame(nullableObject, <String, dynamic>{'owner': null});
    });

    test('object with a rule that reads another field', () {
      expectSame(sameAs, <String, dynamic>{'id': 1, 'a': 'x', 'b': 'x'});
    });
  });

  group('A converted value goes to a copy', () {
    test('at every position of a flat object', () {
      final all = vine.compile(vine.object({
        'a': vine.number(),
        'b': vine.number(),
        'c': vine.number(),
      }));
      for (final converted in ['a', 'b', 'c']) {
        final data = <String, dynamic>{'a': 1, 'b': 1, 'c': 1, converted: '1'};
        final before = Map.of(data);
        expect(all.validate(data), {'a': 1, 'b': 1, 'c': 1});
        expect(data, before);
      }
    });

    test('two converted values', () {
      final data = <String, dynamic>{'name': 'a', 'age': '1', 'score': '2'};
      expect(optionalKeys.validate(data), {'name': 'a', 'age': 1, 'score': 2});
      expect(data, {'name': 'a', 'age': '1', 'score': '2'});
    });

    test('a missing optional key stays missing', () {
      final result = optionalKeys
          .validate<Map<String, dynamic>>({'name': 'a', 'score': '2'});
      expect(result, {'name': 'a', 'score': 2});
      expect(result.containsKey('age'), isFalse);
    });

    test('inside a nested object, without touching the input', () {
      final address = <String, dynamic>{'zip': '75001', 'city': 'Paris'};
      final data = <String, dynamic>{
        'id': 1,
        'address': address,
        'tags': [1, 2],
      };
      expect(nested.validate(data), {
        'id': 1,
        'address': {'zip': 75001, 'city': 'Paris'},
        'tags': [1, 2],
      });
      expect(address['zip'], '75001');
      expect(data['address'], same(address));
    });

    test('inside a list, at every position', () {
      final numbers = vine.compile(vine.array(vine.number()));
      for (int i = 0; i < 3; i++) {
        final data = <dynamic>[1, 1, 1];
        data[i] = '1';
        expect(numbers.validate(data), [1, 1, 1]);
        expect(data[i], '1');
      }
    });

    test('inside a nullable object', () {
      final data = <String, dynamic>{
        'owner': <String, dynamic>{'id': '1', 'name': 'a'},
      };
      expect(nullableObject.validate(data), {
        'owner': {'id': 1, 'name': 'a'},
      });
      expect(data['owner']['id'], '1');
    });
  });

  group('Unknown keys are left out and stay in the input', () {
    void expectWithoutExtra(Validator validator, Map<String, dynamic> valid) {
      final data = <String, dynamic>{...valid, 'extra': 1};
      final result = validator.validate<Map<String, dynamic>>(data);
      expect(result, valid);
      expect(data.containsKey('extra'), isTrue);
    }

    test('flat object', () {
      expectWithoutExtra(flat, {'name': 'a', 'age': 1, 'active': true});
    });

    test('unknown key in place of a missing optional key', () {
      expectWithoutExtra(optionalKeys, {'name': 'a', 'score': 1});
    });

    test('nested object', () {
      expectWithoutExtra(nested, {
        'id': 1,
        'address': {'zip': 1, 'city': 'a'},
        'tags': [1],
      });
      final result = nested.validate<Map<String, dynamic>>({
        'id': 1,
        'address': {'zip': 1, 'city': 'a', 'extra': 1},
        'tags': [1],
      });
      expect(result['address'], {'zip': 1, 'city': 'a'});
    });

    test('unknown key in place of a missing nested optional key', () {
      final validator = vine.compile(vine.object({
        'note': vine.string().optional(),
        'tags': vine.array(vine.number()),
      }));
      expectWithoutExtra(validator, {
        'tags': [1],
      });
    });

    test('nullable object', () {
      final result = nullableObject.validate<Map<String, dynamic>>({
        'owner': {'id': 1, 'extra': 1},
      });
      expect(result, {
        'owner': {'id': 1},
      });
    });

    test('object with a rule that reads another field', () {
      expectWithoutExtra(sameAs, {'id': 1, 'a': 'x', 'b': 'x'});
      final optionalSameAs = vine.compile(vine.object({
        'id': vine.number().optional(),
        'a': vine.string(),
        'b': vine.string().sameAs('a'),
      }));
      expectWithoutExtra(optionalSameAs, {'a': 'x', 'b': 'x'});
    });
  });

  group('A map with other key types is copied to string keys', () {
    void expectStringKeys(Validator validator, Map<dynamic, dynamic> data) {
      final result = validator.validate(data);
      expect(result, isA<Map<String, dynamic>>());
      expect(result, data);
    }

    test('flat object', () {
      expectStringKeys(flat, {'name': 'a', 'age': 1, 'active': true});
    });

    test('object with optional keys', () {
      expectStringKeys(optionalKeys, {'name': 'a', 'age': 1, 'score': 1});
    });

    test('nested object', () {
      expectStringKeys(nested, {
        'id': 1,
        'address': <String, dynamic>{'zip': 1, 'city': 'a'},
        'tags': [1],
      });
    });

    test('nullable object', () {
      final validator =
          vine.compile(vine.object({'id': vine.number()}).nullable());
      expectStringKeys(validator, {'id': 1});
    });

    test('object with a union', () {
      final validator = vine.compile(vine.object({
        'id': vine.number(),
        'code': vine.union([vine.string(), vine.number()]),
      }));
      expectStringKeys(validator, {'id': 1, 'code': 'x'});
    });
  });

  test('an unknown key is left out when another value is converted', () {
    final withAny =
        vine.compile(vine.object({'id': vine.number(), 'any': vine.any()}));
    expect(
        withAny.validate(<String, dynamic>{'id': '1', 'extra': 1}), {'id': 1});
    expect(
        optionalKeys
            .validate(<String, dynamic>{'name': 'a', 'score': '1', 'extra': 1}),
        {'name': 'a', 'score': 1});

    final data = <String, dynamic>{'id': '1', 'extra': 1};
    final note = vine.string().optional();
    final id = vine.number();
    expect(
        vine
            .compile(vine.object({'id': id, 'note': note}).nullable())
            .validate(data),
        {'id': 1});
    expect(
        vine
            .compile(vine.object({
          'id': id,
          'note': note,
          'code': vine.union([vine.string(), id]),
        }))
            .validate(<String, dynamic>{...data, 'code': 'x'}),
        {'id': 1, 'code': 'x'});
    expect(
        vine
            .compile(vine.object({
          'id': id,
          'note': note,
          'tags': vine.array(id),
        }))
            .validate(<String, dynamic>{
          ...data,
          'tags': [1]
        }),
        {
          'id': 1,
          'tags': [1]
        });
  });

  test('a null any() field is left out of the result', () {
    final validator =
        vine.compile(vine.object({'any': vine.any(), 'id': vine.number()}));
    expect(
        validator.validate(<String, dynamic>{'any': null, 'id': 1}), {'id': 1});
  });

  test('a transform on an object receives its own copy', () {
    final validator =
        vine.compile(vine.object({'id': vine.number()}).transform((ctx, field) {
      field.value['id'] = 2;
      return field.value;
    }));
    final data = <String, dynamic>{'id': 1};
    expect(validator.validate(data), {'id': 2});
    expect(data, {'id': 1});
  });

  test('a group on an object writes to its own copy', () {
    final properties = <String, VineSchema>{'id': vine.number()};
    final validator = vine.compile(VineObjectSchema(properties, [
      VineObjectRule(properties, null),
      VineObjectGroupRule((data) => data['id'] == 1, {'code': vine.number()}),
    ]));
    final data = <String, dynamic>{'id': 1, 'code': '3'};
    expect(validator.validate(data), {'id': 1, 'code': 3});
    expect(data, {'id': 1, 'code': '3'});
  });

  test('a group still runs when the object itself needs no copy', () {
    final properties = <String, VineSchema>{'id': vine.number()};
    final validator = vine.compile(VineObjectSchema(properties, [
      VineObjectRule(properties, null),
      VineObjectGroupRule((data) => data['id'] == 1, {'code': vine.number()}),
    ]));
    expect(validator.tryValidate(<String, dynamic>{'id': 1}).$1, isNotNull);
    expect(validator.validate(<String, dynamic>{'id': 2}), {'id': 2});
  });

  test('a validator gives the right result after an invalid payload', () {
    expect(nested.tryValidate({'id': 1, 'address': 1}).$1, isNotNull);
    expect(
        nested.validate({
          'id': '1',
          'address': {'zip': 1, 'city': 'a'},
          'tags': ['1'],
        }),
        {
          'id': 1,
          'address': {'zip': 1, 'city': 'a'},
          'tags': [1],
        });
  });
}
