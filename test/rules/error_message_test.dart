import 'package:test/test.dart';
import 'package:vine/vine.dart';

import '../support/delegating_reporter.dart';

enum _Color implements VineEnumerable<String> {
  red('red'),
  blue('blue');

  @override
  final String value;

  const _Color(this.value);
}

void main() {
  List<Object?> messagesOf(void Function() validate) {
    try {
      validate();
    } on VineValidationException catch (error) {
      return [for (final item in error.message['errors']) item['message']];
    }
    return [];
  }

  List<Object?> compiled(VineSchema schema, Map<String, dynamic> data) =>
      messagesOf(() => vine.compile(schema).validate({...data}));

  List<Object?> direct(VineSchema schema, Map<String, dynamic> data) =>
      messagesOf(() => vine.validate({...data}, schema));

  final date = DateTime(2024);
  final cases = <(String, VineSchema Function(), Object?, String)>[
    ('string', () => vine.string(), 1, 'The field f must be a string'),
    (
      'minLength',
      () => vine.string().minLength(3),
      'a',
      'The field f must be at least 3 characters long'
    ),
    (
      'maxLength',
      () => vine.string().maxLength(1),
      'abc',
      'The field f must be at most 1 characters long'
    ),
    (
      'fixedLength',
      () => vine.string().fixedLength(2),
      'abc',
      'The field f must be exactly 2 characters long'
    ),
    (
      'startsWith',
      () => vine.string().startsWith('x'),
      'abc',
      'The field f must start with x'
    ),
    (
      'ipAddress',
      () => vine.string().ipAddress(),
      'abc',
      'The field f must be a valid IP address'
    ),
    (
      'ipAddress with a version',
      () => vine.string().ipAddress(version: IpAddressVersion.v4),
      'abc',
      'The field f must be a valid IPv4 address'
    ),
    (
      'inList',
      () => vine.string().inList(['a', 'b']),
      'c',
      'The field f must be one of the specified values [a, b]'
    ),
    (
      'notInList',
      () => vine.string().notInList(['a', 'b']),
      'a',
      'The field f must not be one of the specified values [a, b]'
    ),
    ('number', () => vine.number(), 'a', 'The field f must be a number'),
    ('min', () => vine.number().min(3), 1, 'The field f must be at least 3'),
    (
      'range',
      () => vine.number().range([1, 2]),
      3,
      'The field f must be between [1, 2]'
    ),
    ('boolean', () => vine.boolean(), 'a', 'The field f must be a boolean'),
    ('date', () => vine.date(), 'a', 'The field f must be a valid date'),
    (
      'date.before',
      () => vine.date().before(date),
      '2025-01-01',
      'The field f must be before $date'
    ),
    (
      'enum',
      () => vine.enumerate(_Color.values),
      'green',
      'The field f must be one of [red, blue]'
    ),
    ('array', () => vine.array(vine.any()), 1, 'The field f must be an array'),
    (
      'array.minLength',
      () => vine.array(vine.any()).minLength(2),
      [1],
      'The field f must have at least 2 items'
    ),
    (
      'array.unique',
      () => vine.array(vine.any()).unique(),
      [1, 1],
      'The field f must be unique'
    ),
    (
      'object',
      () => vine.object({'k': vine.string()}),
      1,
      'The field f must be an object'
    ),
    (
      'object with a number',
      () => vine.object({'k': vine.number()}),
      1,
      'The field f must be an object'
    ),
    (
      'element of a list',
      () => vine.array(vine.string()),
      [1],
      'The field f must be a string'
    ),
    (
      'field of a nested object',
      () => vine.object({'k': vine.string()}),
      {'k': 1},
      'The field k must be a string'
    ),
    (
      'custom message',
      () => vine.string(message: '{name} is not {value}: {other} {'),
      1,
      'f is not 1: {other} {'
    ),
  ];

  for (final (name, build, value, expected) in cases) {
    test('The message of $name is complete in both modes', () {
      final schemas = [
        vine.object({'f': build()}),
        vine.object({'n': vine.number(), 'f': build()}),
      ];

      for (final schema in schemas) {
        final data = {'n': 1, 'f': value};

        expect(compiled(schema, data), [expected]);
        expect(direct(schema, data), [expected]);
      }
    });
  }

  test('A reporter that writes its own messages is used by a compiled schema',
      () {
    vine.errorReporter = (_) => _RuleNameReporter();
    addTearDown(() => vine.errorReporter = SimpleErrorReporter.new);
    final schema = vine.object({'f': vine.string().minLength(3)});

    expect(compiled(schema, {'f': 'a'}), ['minLength of f']);
    expect(direct(schema, {'f': 'a'}), ['minLength of f']);
  });
}

class _RuleNameReporter extends DelegatingReporter {
  @override
  String format(String rule, VineFieldContext field, String? message,
          Map<String, dynamic> options) =>
      '$rule of ${field.name}';
}
