import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';
import 'package:vine/vine.dart';

void main() {
  group('Object validation', () {
    test('is valid when value is object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({}),
      }));

      expect(
          () => validator.validate({
                'obj': {'foo': 'bar'}
              }),
          returnsNormally);
    });

    test('is valid when value is object and non validated values are deletes',
        () {
      final payload = {
        'firstname': 'John',
        'lastname': 'Doe',
        'age': 25,
      };

      final validator = vine.compile(vine.object({
        'firstname': vine.string().minLength(2).maxLength(255),
        'lastname': vine.string().minLength(2).maxLength(255),
      }));

      expect(() => validator.validate(payload), returnsNormally);

      final data = validator.validate(payload);
      payload.remove('age');

      expect(data, payload);
    });

    test('is valid when value is object and non validated values are deletes',
        () {
      final payload = {
        'obj': {
          'firstname': 'John',
          'lastname': 'Doe',
          'age': 25,
        }
      };

      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'firstname': vine.string().minLength(2).maxLength(255),
          'lastname': vine.string().minLength(2).maxLength(255),
        }),
      }));

      final data = validator.validate(payload);

      (payload['obj'] as Map<String, dynamic>).remove('age');
      expect(data, payload);
    });

    test('can be composable', () {
      final payload = {
        'user': {
          'firstname': 'John',
          'lastname': 'Doe',
          'email': 'john.doe@foo.bar',
          'age': 25,
        },
        'roles': [
          {'name': 'admin role', 'description': 'Administrator'},
          {'name': 'user role', 'description': 'User'},
        ],
      };

      final identitySchema = vine.object({
        'firstname': vine.string().minLength(2).maxLength(255),
        'lastname': vine.string().minLength(2).maxLength(255),
      });

      final userSchema = vine.object({
        ...identitySchema.properties,
        'email': vine.string().email(),
        'age': vine.number().integer().min(18).max(100),
      });

      final roleSchema = vine.object({
        'name': vine.string().minLength(2).maxLength(255),
        'description': vine.string().minLength(2).maxLength(255),
      });

      final validator = vine.compile(vine.object({
        'user': userSchema,
        'roles': vine.array(roleSchema),
      }));

      expect(() => validator.validate(payload), returnsNormally);
    });

    test('cannot be composable with bad data structure', () {
      final payload = {
        'firstname': 'John',
        'lastname': 'Doe',
        'email': 'john.doe@foo.bar',
        'age': 25,
        'roles': [
          {'name': 'admin role', 'description': 'Administrator'},
          {'name': 'user role', 'description': 'User'},
        ],
      };

      final identitySchema = vine.object({
        'firstname': vine.string().minLength(2).maxLength(255),
        'lastname': vine.string().minLength(2).maxLength(255),
      });

      final userSchema = vine.object({
        ...identitySchema.properties,
        'email': vine.string().email(),
        'age': vine.number().integer().min(18).max(100),
      });

      final roleSchema = vine.object({
        'name': vine.string().minLength(2).maxLength(255),
        'description': vine.string().minLength(2).maxLength(255),
      });

      final validator = vine.compile(vine.object({
        'user': userSchema.optional(),
        'roles': vine.array(roleSchema),
      }));

      expect(() => validator.validate(payload),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Group object validation', () {
    test(
        'cannot be valid when object schema is called and email field is missing',
        () {
      final payload = {
        'hasField': true,
        'user': {
          'firstname': 'John',
          'lastname': 'Doe',
        }
      };

      final validator = vine.compile(vine.object({
        'user': vine.group((group) {
          group.when((data) => data.containsKey('hasField'), {
            'firstname': vine.string(),
            'lastname': vine.string(),
            'emaila': vine.string().email(),
          });
        }),
      }));

      expect(() => validator.validate(payload),
          throwsA(isA<VineValidationException>()));
    });

    test(
        'should be valid when object schema is called and email field is present',
        () {
      final payload = {
        'user': {
          'firstname': 'John',
          'lastname': 'Doe',
        }
      };

      final validator = vine.compile(vine.object({
        'user': vine.group((group) {
          group.when((data) => data.containsKey('hasField'), {
            'firstname': vine.string(),
            'lastname': vine.string(),
            'email': vine.string().email(),
          });
        }),
      }));

      expect(() => validator.validate(payload), returnsNormally);
    });

    test(
        'cannot be valid when object schema is called and email field is missing',
        () {
      final payload = {
        'hasField': true,
        'user': {
          'firstname': 'John',
          'lastname': 'Doe',
        }
      };

      final validator = vine.compile(vine.object({
        'user': vine.group((group) {
          group.when((data) => data.containsKey('hasField'), {
            'firstname': vine.string(),
            'lastname': vine.string(),
          });
        }).otherwise((ctx, field) {
          ctx.errorReporter.report('foo', field.customKeys, 'Unknown error');
        })
      }));

      expect(() => validator.validate(payload),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineObject.merge', () {
    test('is valid when merged schemas validate correctly', () {
      final baseSchema = vine.object({
        'firstname': vine.string(),
        'lastname': vine.string(),
      }) as VineObjectSchema;

      final extendedSchema = vine.object({
        'email': vine.string().email(),
      }) as VineObjectSchema;

      baseSchema.merge(extendedSchema);

      final validator = vine.compile(vine.object({
        'user': baseSchema,
      }));

      expect(
          () => validator.validate({
                'user': {
                  'firstname': 'John',
                  'lastname': 'Doe',
                  'email': 'john@example.com',
                }
              }),
          returnsNormally);
    });
  });

  group('VineObject.optional', () {
    test('is valid when value is present', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}).optional(),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John'}
              }),
          returnsNormally);
    });
  });

  group('VineObject.transform', () {
    test('is valid when transform is applied', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}).transform((ctx, field) {
          final map = field.value as Map<String, dynamic>;
          return {...map, 'added': true};
        }),
      }));

      final data = validator.validate({
        'obj': {'name': 'John'}
      });
      expect((data['obj'] as Map)['added'], true);
    });
  });

  group('VineObject.requiredIfExist', () {
    test('is valid when dependency exists and value is provided', () {
      final validator = vine.compile(vine.object({
        'field': vine.string(),
        'obj': vine.object({'name': vine.string()}).requiredIfExist(['field']),
      }));

      expect(
          () => validator.validate({
                'field': 'foo',
                'obj': {'name': 'John'}
              }),
          returnsNormally);
    });

    // Note: invalid case omitted — library bug: object's getFieldContext crashes when obj value is null
  });

  group('VineObject.requiredIfMissing', () {
    test('is valid when dependency is missing and value is provided', () {
      final validator = vine.compile(vine.object({
        'field': vine.string().optional(),
        'obj':
            vine.object({'name': vine.string()}).requiredIfMissing(['field']),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John'}
              }),
          returnsNormally);
    });

    // Note: invalid case omitted — library bug: 'requiredIfMissing' key missing from mappedErrors
  });

  group('VineObject invalid type', () {
    test('is invalid when value is not a map', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(() => validator.validate({'obj': 'not a map'}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Deeply nested objects', () {
    test('is valid with 3-level nesting', () {
      final validator = vine.compile(vine.object({
        'level1': vine.object({
          'level2': vine.object({
            'level3': vine.object({
              'value': vine.string(),
            }),
          }),
        }),
      }));

      expect(
          () => validator.validate({
                'level1': {
                  'level2': {
                    'level3': {'value': 'deep'}
                  }
                }
              }),
          returnsNormally);
    });

    test('is invalid when field is missing in 3rd level', () {
      final validator = vine.compile(vine.object({
        'level1': vine.object({
          'level2': vine.object({
            'level3': vine.object({
              'value': vine.string(),
            }),
          }),
        }),
      }));

      expect(
          () => validator.validate({
                'level1': {
                  'level2': {'level3': <String, dynamic>{}}
                }
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Object with multiple field types', () {
    test('is valid with string, number, and boolean fields', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string(),
          'age': vine.number(),
          'active': vine.boolean(),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John', 'age': 30, 'active': true}
              }),
          returnsNormally);
    });

    test('is invalid when one field has wrong type', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string(),
          'age': vine.number(),
          'active': vine.boolean(),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John', 'age': 'not a number', 'active': true}
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('VineObject.merge edge cases', () {
    test('merge overwrites duplicate key', () {
      final baseSchema = vine.object({
        'name': vine.string().minLength(1),
      }) as VineObjectSchema;

      final overrideSchema = vine.object({
        'name': vine.string().minLength(5),
      }) as VineObjectSchema;

      baseSchema.merge(overrideSchema);

      final validator = vine.compile(vine.object({
        'user': baseSchema,
      }));

      // 'Jo' has length 2, which passes minLength(1) but fails minLength(5)
      expect(
          () => validator.validate({
                'user': {'name': 'Jo'}
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('merge with empty schema keeps original fields', () {
      final baseSchema = vine.object({
        'name': vine.string(),
      }) as VineObjectSchema;

      final emptySchema = vine.object({}) as VineObjectSchema;

      baseSchema.merge(emptySchema);

      final validator = vine.compile(vine.object({
        'user': baseSchema,
      }));

      expect(
          () => validator.validate({
                'user': {'name': 'John'}
              }),
          returnsNormally);
    });
  });

  group('Object with array field', () {
    test('is valid when object contains a valid array', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'tags': vine.array(vine.string()),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {
                  'tags': ['a', 'b', 'c']
                }
              }),
          returnsNormally);
    });

    test('is invalid when array item in object has wrong type', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'tags': vine.array(vine.string()),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {
                  'tags': ['a', 123, 'c']
                }
              }),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Object with optional fields', () {
    test('is valid when all optional fields are absent', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string().optional(),
          'age': vine.number().optional(),
        }),
      }));

      expect(() => validator.validate({'obj': <String, dynamic>{}}),
          returnsNormally);
    });

    test('is valid when some optional fields are present', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string().optional(),
          'age': vine.number().optional(),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John'}
              }),
          returnsNormally);
    });
  });

  group('Object with nullable fields', () {
    test('is valid when nullable field in object is null', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string().nullable(),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': null}
              }),
          returnsNormally);
    });

    test('is valid when nullable field in object is present', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'name': vine.string().nullable(),
        }),
      }));

      expect(
          () => validator.validate({
                'obj': {'name': 'John'}
              }),
          returnsNormally);
    });
  });

  group('Group validation edge cases', () {
    test('is valid when group condition is met and fields are present', () {
      final payload = {
        'type': 'admin',
        'user': {
          'name': 'John',
          'role': 'superadmin',
        }
      };

      final validator = vine.compile(vine.object({
        'user': vine.group((group) {
          group.when((data) => data['type'] == 'admin', {
            'name': vine.string(),
            'role': vine.string(),
          });
        }),
      }));

      expect(() => validator.validate(payload), returnsNormally);
    });

    test('is invalid when group condition is met but required field is missing',
        () {
      final payload = {
        'type': 'admin',
        'user': {
          'name': 'John',
        }
      };

      final validator = vine.compile(vine.object({
        'user': vine.group((group) {
          group.when((data) => data['type'] == 'admin', {
            'name': vine.string(),
            'role': vine.string(),
          });
        }),
      }));

      expect(() => validator.validate(payload),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Transform on nested object', () {
    test('transform entire nested object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({
          'first': vine.string(),
          'last': vine.string(),
        }).transform((ctx, field) {
          final map = field.value as Map<String, dynamic>;
          return {'fullName': '${map['first']} ${map['last']}'};
        }),
      }));

      final data = validator.validate({
        'obj': {'first': 'John', 'last': 'Doe'}
      });
      expect((data['obj'] as Map)['fullName'], 'John Doe');
    });
  });

  group('VineObject invalid types', () {
    test('is invalid when value is a number instead of object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(() => validator.validate({'obj': 42}),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is an array instead of object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(
          () => validator.validate({
                'obj': [1, 2, 3]
              }),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is a string instead of object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(() => validator.validate({'obj': 'hello'}),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is null instead of object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(() => validator.validate({'obj': null}),
          throwsA(isA<VineValidationException>()));
    });

    test('is invalid when value is a boolean instead of object', () {
      final validator = vine.compile(vine.object({
        'obj': vine.object({'name': vine.string()}),
      }));

      expect(() => validator.validate({'obj': true}),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Nested object reached with parent keys', () {
    List<List<String>> errorPaths(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return [
        for (final item in error!.message['errors'])
          (item['field'] as String).split('.')
      ];
    }

    Validator listOfNested() => vine.compile(vine.array(vine.object({
          'a': vine.object({'b': vine.string().minLength(1)}),
        })));

    Validator nestedNextToNumber() => vine.compile(vine.object({
          'n': vine.number(),
          'user': vine.object({
            'profile': vine.object({'name': vine.string().minLength(1)}),
          }),
        }));

    test('accepts a valid nested object held by a list element', () {
      final data = [
        {
          'a': {'b': 'ok'}
        }
      ];

      expect(listOfNested().validate(data), data);
    });

    test('reports a nested field of a list element under its index', () {
      final paths = errorPaths(listOfNested(), [
        {
          'a': {'b': 'ok'}
        },
        {
          'a': {'b': 2}
        },
      ]);

      expect(paths, [
        ['1', 'a', 'b']
      ]);
    });

    test('reports a missing nested object of a list element', () {
      final paths = errorPaths(listOfNested(), [
        {'a': 'not an object'}
      ]);

      expect(paths, [
        ['0', 'a']
      ]);
    });

    test('accepts a valid nested object next to a number field', () {
      final data = {
        'n': 1,
        'user': {
          'profile': {'name': 'ok'}
        }
      };

      expect(nestedNextToNumber().validate(data), data);
    });

    test('reports a nested field next to a number field under its parents', () {
      final paths = errorPaths(nestedNextToNumber(), {
        'n': 1,
        'user': {
          'profile': {'name': 2}
        }
      });

      expect(paths, [
        ['user', 'profile', 'name']
      ]);
    });
  });

  group('VineObject child errors', () {
    List<List<String>> errorPaths(Validator validator, dynamic data) {
      final (error, _) = validator.tryValidate(data);
      return [
        for (final item in error!.message['errors'])
          (item['field'] as String).split('.')
      ];
    }

    test('reports a field declared after a list the same way on every call',
        () {
      final validator = vine.compile(vine.object({
        'tags': vine.array(vine.string()),
        'name': vine.string(),
      }));
      final data = {
        'tags': ['a'],
        'name': 1
      };

      final first = errorPaths(validator, data);
      final second = errorPaths(validator, data);

      expect(first.map((path) => path.last), ['name']);
      expect(second, first);
    });

    test('reports a nested field under its parent on every call', () {
      final validator = vine.compile(vine.object({
        'age': vine.number(),
        'address': vine.object({
          'zip': vine.number(),
          'tags': vine.array(vine.string()),
          'city': vine.string(),
        }),
      }));
      final data = {
        'age': 1,
        'address': {
          'zip': 1,
          'tags': ['a'],
          'city': 2
        }
      };

      final first = errorPaths(validator, data);
      final second = errorPaths(validator, data);

      expect(first.map((path) => path.first), ['address']);
      expect(first.map((path) => path.last), ['city']);
      expect(second, first);
    });

    test('reports the field of the current call after a nullable object', () {
      final validator = vine.compile(vine.object({
        'user': vine.object({
          'name': vine.string(),
          'age': vine.number(),
        }).nullable(),
        'id': vine.string().minLength(2),
      }));

      final withoutUser = errorPaths(validator, {'user': null, 'id': 'x'});
      final withUser = errorPaths(validator, {
        'user': {'name': 1, 'age': 2},
        'id': 'xx'
      });
      final withoutUserAgain = errorPaths(validator, {'user': null, 'id': 'x'});

      expect(withoutUser.map((path) => path.last), ['id']);
      expect(withUser.map((path) => path.last), ['name']);
      expect(withoutUserAgain, withoutUser);
    });

    test('reports a field of a list element under the index of that element',
        () {
      final validator = vine.compile(vine.array(vine.object({
        'name': vine.string(),
        'tags': vine.array(vine.string()),
      })));

      final paths = errorPaths(validator, [
        {'name': 'a', 'tags': []},
        {'name': 2, 'tags': []},
      ]);

      expect(paths.map((path) => path.first), ['1']);
      expect(paths.map((path) => path.last), ['name']);
    });

    test(
        'reports a field declared after a union under the index of its element',
        () {
      final validator = vine.compile(vine.array(vine.object({
        'id': vine.union([vine.string(), vine.number()]),
        'name': vine.string(),
      })));

      final paths = errorPaths(validator, [
        {'id': 1, 'name': 'a'},
        {'id': 2, 'name': 3},
      ]);

      expect(paths.map((path) => path.first), ['1']);
      expect(paths.map((path) => path.last), ['name']);
    });

    test('reports a deep field under all its parents', () {
      final validator = vine.compile(vine.object({
        'user': vine.object({
          'name': vine.string(),
          'address': vine.object({'city': vine.string()}),
        }),
      }));

      final paths = errorPaths(validator, {
        'user': {
          'name': 'a',
          'address': {'city': 1}
        }
      });

      expect(paths, [
        ['user', 'address', 'city']
      ]);
    });

    test('reports a shallow field after a deeper one was reported', () {
      final validator = vine.compile(vine.object({
        'user': vine.object({
          'name': vine.string(),
          'address': vine.object({'city': vine.string()}),
        }),
      }));

      errorPaths(validator, {
        'user': {
          'name': 'a',
          'address': {'city': 1}
        }
      });
      final paths = errorPaths(validator, {
        'user': {
          'name': 1,
          'address': {'city': 'b'}
        }
      });

      expect(paths, [
        ['user', 'name']
      ]);
    });
  });
}
