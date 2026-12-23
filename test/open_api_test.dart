import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';
import 'package:vine/vine.dart';

enum MyEnum implements VineEnumerable {
  foo('foo'),
  bar('bar');

  @override
  final String value;

  const MyEnum(this.value);
}

void main() async {
  test('generate openapi schema', () {
    final schema = vine.object({
      'stringField': vine.string().minLength(3).maxLength(20),
      'emailField': vine.string().email(),
      'numberField': vine.number().min(18).max(100),
      'booleanField': vine.boolean(),
      'enumField': vine.enumerate(MyEnum.values),
      'arrayField':
          vine.array(vine.string().minLength(3).maxLength(20)).minLength(1),
      'unionField': vine.union([
        vine.string().minLength(3).maxLength(20),
        vine.number().min(10).max(20),
      ]),
    });

    expect(() => vine.openApi.report(schemas: {'MySchema': schema}),
        returnsNormally);
    expect(
        vine.openApi.report(schemas: {'MySchema': schema}),
        allOf({
          "openapi": "3.1.0",
          "components": {
            "schemas": {
              "MySchema": {
                "title": "MySchema",
                "type": "object",
                "properties": {
                  "stringField": {
                    "type": "string",
                    "example": "foo",
                    "minLength": 3
                  },
                  "emailField": {
                    "type": "string",
                    "format": "email",
                    "example": "user@example.com"
                  },
                  "numberField": {
                    "type": "number",
                    "example": 99.5,
                    "minimum": 18,
                    "maximum": 100
                  },
                  "booleanField": {"type": "boolean", "example": true},
                  "enumField": {
                    "type": "string",
                    "enum": ["foo", "bar"],
                    "example": "foo"
                  },
                  "arrayField": {
                    "type": "array",
                    "items": {"type": "string", "minLength": 3},
                    "minItems": 1,
                    "example": ["foo"]
                  },
                  "unionField": {
                    "oneOf": [
                      {
                        "type": "string",
                        "example": "foo",
                        "minLength": 3,
                        "title": "StringRule"
                      },
                      {
                        "type": "number",
                        "example": 19.5,
                        "minimum": 10,
                        "maximum": 20,
                        "title": "NumberRule"
                      }
                    ],
                    "examples": ["foo", 19.5]
                  }
                },
                "required": [
                  "stringField",
                  "emailField",
                  "numberField",
                  "booleanField",
                  "enumField",
                  "arrayField"
                ],
                "additionalProperties": false,
                "example": {
                  "stringField": "foo",
                  "emailField": "user@example.com",
                  "numberField": 99.5,
                  "booleanField": true,
                  "enumField": "foo",
                  "arrayField": ["foo"],
                  "unionField": "foo"
                }
              }
            }
          }
        }));
  });

  group('required fields', () {
    Map<String, dynamic> schemaOf(VineSchema schema) =>
        vine.openApi.report(schemas: {'S': schema})['components']['schemas']
            ['S'];

    test('optional fields are not listed as required', () {
      final optionals = <String, VineSchema>{
        'string': vine.string().optional(),
        'number': vine.number().optional(),
        'boolean': vine.boolean().optional(),
        'any': vine.any().optional(),
        'date': vine.date().optional(),
        'enum': vine.enumerate(MyEnum.values).optional(),
        'array': vine.array(vine.string()).optional(),
        'object': vine.object({'k': vine.string()}).optional(),
      };
      final result =
          schemaOf(vine.object({...optionals, 'name': vine.string()}));

      expect(result['required'], ['name']);
      for (final key in optionals.keys.where((key) => key != 'object')) {
        expect(result['properties'][key], isNot(contains('required')),
            reason: key);
      }
      expect(result['properties']['object']['required'], ['k']);
    });

    test('optional fields stay optional in a compiled validator', () {
      final validator = vine.compile(vine.object({
        'name': vine.string().optional(),
        'id': vine.number(),
      }));

      expect(schemaOf(validator.schema)['required'], ['id']);
    });

    test('a nested object is required and keeps its own required fields', () {
      final result = schemaOf(vine.object({
        'user': vine.object({
          'name': vine.string(),
          'address': vine.object({'city': vine.string()}),
          'age': vine.number().optional(),
        }),
        'empty': vine.object({}),
      }));

      expect(result['required'], ['user', 'empty']);
      final user = result['properties']['user'];
      expect(user['required'], ['name', 'address']);
      expect(user['properties']['address']['required'], ['city']);
      expect(result['example'], {
        'user': {
          'name': 'foo',
          'address': {'city': 'foo'},
          'age': 0,
        },
        'empty': {},
      });
    });

    test('objects in a list or a union keep their required fields', () {
      final item = vine.object({'k': vine.string()});
      final result = schemaOf(vine.object({
        'list': vine.array(item),
        'union': vine.union([item, vine.string()]),
      }));

      expect(result['properties']['list']['items']['required'], ['k']);
      final variants = result['properties']['union']['oneOf'] as List;
      expect(variants.first['required'], ['k']);
      expect(variants.last, isNot(contains('required')));
    });
  });

  test('a number with a single bound has a valid example', () {
    expect(vine.number().min(3).introspect(),
        {'type': 'number', 'required': true, 'example': 3.5, 'minimum': 3});
    expect(vine.number().max(3).introspect(),
        {'type': 'number', 'required': true, 'example': 2.5, 'maximum': 3});
    expect(vine.number().integer().min(3).introspect()['example'], 4);
  });
}
