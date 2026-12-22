import 'package:test/test.dart';
import 'package:vine/vine.dart';

final class SilentReporter extends SimpleErrorReporter {
  final List<String> seen = [];

  SilentReporter() : super({});

  @override
  void reportField(String rule, VineFieldContext field, String message) {
    seen.add('$rule:${field.value}');
  }
}

List<Object?> rulesOf(VineSchema schema, Object? value) {
  final (error, _) = vine.compile(schema).tryValidate(value);
  if (error == null) return [];
  final errors = error.message['errors'] as List;
  return errors.map((item) => (item as Map)['rule']).toList();
}

List<String> rulesSeenWithoutStopping(VineSchema schema, Object? value) {
  final original = vine.errorReporter;
  final reporter = SilentReporter();
  vine.errorReporter = (_) => reporter;
  addTearDown(() => vine.errorReporter = original);
  vine.compile(schema).validate(value);
  return reporter.seen;
}

void main() {
  group('String chain', () {
    VineString name() => vine.string().minLength(3).maxLength(5).alpha();

    test('returns the value that satisfies every rule', () {
      expect(vine.compile(name()).validate('abcd'), 'abcd');
    });

    test('reports only the first rule that fails', () {
      expect(rulesOf(name(), '1'), ['minLength']);
      expect(rulesOf(name(), '123456'), ['maxLength']);
      expect(rulesOf(name(), '1234'), ['alpha']);
    });

    test('accepts lengths equal to the bounds', () {
      expect(rulesOf(name(), 'abc'), isEmpty);
      expect(rulesOf(name(), 'abcde'), isEmpty);
    });

    test('reports only the type of a value that is not a string', () {
      expect(rulesOf(name(), 12), ['string']);
      expect(rulesOf(name(), null), ['string']);
      expect(rulesOf(name().inList(['abc']), 12), ['string']);
    });

    test('lets null through only when nullable', () {
      expect(rulesOf(name().nullable(), null), isEmpty);
      expect(rulesOf(name().nullable(), 'a'), ['minLength']);
      expect(rulesOf(name().optional(), null), ['string']);
    });

    test('lets a missing key through only when optional', () {
      final data = <String, dynamic>{};
      expect(rulesOf(vine.object({'n': name().optional()}), data), isEmpty);
      expect(rulesOf(vine.object({'n': name().nullable()}), data), ['string']);
    });

    test('accepts both null and a missing key when nullable and optional', () {
      final schema = vine.object({'n': name().nullable().optional()});
      expect(rulesOf(schema, <String, dynamic>{}), isEmpty);
      expect(rulesOf(schema, {'n': null}), isEmpty);
      expect(rulesOf(schema, {'n': 1}), ['string']);
    });

    test('checks the list of values after the other rules', () {
      final schema = vine.string().minLength(2).inList(['aa']);
      expect(rulesOf(schema, 'aa'), isEmpty);
      expect(rulesOf(schema, 'bb'), ['inList']);
      expect(rulesOf(vine.string().minLength(2).notInList(['aa']), 'aa'),
          ['notInList']);
    });

    test('checks a converted value, not the original one', () {
      expect(rulesOf(vine.string().trim().minLength(3), ' ab '), ['minLength']);
      expect(rulesOf(vine.string().maxLength(3).trim(), ' ab '), ['maxLength']);
      expect(
          rulesOf(vine.string().toUpperCase().inList(['AB']), 'ab'), isEmpty);
      expect(
          rulesOf(vine.string().toLowerCase().inList(['ab']), 'AB'), isEmpty);
    });

    test('applies the conversions in order', () {
      final schema =
          vine.string().trim().toUpperCase().minLength(2).toLowerCase();
      expect(vine.compile(schema).validate(' Ab '), 'ab');
    });

    test('normalizes an email between two rules', () {
      final schema = vine.string().email().normalizeEmail().maxLength(12);
      expect(vine.compile(schema).validate('J.D@GMAIL.com'), 'jd@gmail.com');
    });

    test('checks the rules placed after a custom transformation', () {
      final schema = vine
          .string()
          .minLength(1)
          .transform((ctx, field) => '${field.value}!')
          .minLength(3)
          .endsWith('!');
      expect(vine.compile(schema).validate('ab'), 'ab!');
      expect(rulesOf(schema, 'a'), ['minLength']);
    });

    test('runs no later rule on a value let through by nullable', () {
      final schema = vine
          .string()
          .minLength(2)
          .transform((ctx, field) => 'changed')
          .nullable();
      expect(vine.compile(schema).validate(null), isNull);
      expect(vine.compile(schema).validate('ab'), 'changed');
    });

    test('runs no transformation once a rule has failed', () {
      int calls = 0;
      String count(VineValidationContext ctx, VineFieldContext field) {
        calls++;
        return field.value;
      }

      expect(rulesOf(vine.string().minLength(3).transform(count), 'a'),
          ['minLength']);
      expect(
          rulesOf(vine.string().minLength(3).transform(count).transform(count),
              'a'),
          ['minLength']);
      expect(calls, 0);
    });

    test('rejects a length on either side of the fixed one', () {
      final schema = vine.string().fixedLength(3);
      expect(rulesOf(schema, 'ab'), ['fixedLength']);
      expect(rulesOf(schema, 'abc'), isEmpty);
      expect(rulesOf(schema, 'abcd'), ['fixedLength']);
    });

    test('uses the phone pattern of the caller', () {
      final schema = vine.string().phone(match: RegExp(r'^0\d{3}$'));
      expect(rulesOf(schema, '0123'), isEmpty);
      expect(rulesOf(schema, '+33612345678'), ['phone']);
    });

    test('rejects a value refused by the hex color rule', () {
      final schema =
          VineStringSchema([VineStringRule(null), VineHexColorRule(null)]);
      expect(rulesOf(schema, '#ff0000'), isEmpty);
      expect(rulesOf(schema, 'red!'), ['hexColor']);
    });

    test('compares with another field after the other rules', () {
      final schema = vine.object({
        'a': vine.string(),
        'b': vine.string().minLength(2).sameAs('a'),
      });
      expect(rulesOf(schema, {'a': 'xx', 'b': 'xx'}), isEmpty);
      expect(rulesOf(schema, {'a': 'xx', 'b': 'yy'}), ['sameAs']);
      expect(rulesOf(schema, {'a': 'x', 'b': 'x'}), ['minLength']);
    });
  });

  group('Number chain', () {
    VineNumber age() => vine.number().min(2).max(9).integer();

    test('returns the value that satisfies every rule', () {
      expect(vine.compile(age()).validate(2), 2);
      expect(vine.compile(age()).validate(9), 9);
    });

    test('reports only the first rule that fails', () {
      expect(rulesOf(age(), 1), ['min']);
      expect(rulesOf(age(), 10), ['max']);
      expect(rulesOf(age(), 2.5), ['integer']);
    });

    test('checks and returns the number written in a string', () {
      expect(vine.compile(age()).validate('5'), 5);
      expect(rulesOf(age(), '1'), ['min']);
    });

    test('reports only the type of a value that is not a finite number', () {
      expect(rulesOf(age(), 'x'), ['number']);
      expect(rulesOf(age(), double.nan), ['number']);
      expect(rulesOf(age(), 'Infinity'), ['number']);
      expect(rulesOf(age(), null), ['number']);
    });

    test('lets null through only when nullable', () {
      expect(rulesOf(age().nullable(), null), isEmpty);
      expect(rulesOf(age().optional(), null), ['number']);
    });

    test('lets a missing key through only when optional', () {
      final data = <String, dynamic>{};
      expect(rulesOf(vine.object({'n': age().optional()}), data), isEmpty);
      expect(rulesOf(vine.object({'n': age().nullable()}), data), ['number']);
    });

    test('checks the sign, the list and the type', () {
      expect(rulesOf(vine.number().negative(), 1), ['negative']);
      expect(rulesOf(vine.number().positive(), -1), ['positive']);
      expect(rulesOf(vine.number().range([1, 2]), 3), ['range']);
      expect(rulesOf(vine.number().range([1, 2]), 2), isEmpty);
      expect(rulesOf(vine.number().double(), 1), ['double']);
    });
  });

  group('Chain with a reporter that records no error', () {
    test('goes on to the next string rule', () {
      final schema = vine.string().minLength(3).trim().fixedLength(9);
      expect(rulesSeenWithoutStopping(schema, 'a '),
          ['minLength:a ', 'fixedLength:a']);
    });

    test('still compares a value that is not a string with the list', () {
      final schema = vine.string().minLength(3).inList(['abc']);
      expect(rulesSeenWithoutStopping(schema, 12), ['string:12', 'inList:12']);
    });

    test('goes on to the next number rule', () {
      final schema = vine.number().min(5).max(1);
      expect(rulesSeenWithoutStopping(schema, 3), ['min:3', 'max:3']);
      expect(rulesSeenWithoutStopping(schema, 'x'), ['number:x']);
    });
  });
}
