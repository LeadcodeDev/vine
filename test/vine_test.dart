import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';
import 'package:vine/vine.dart';

void main() {
  group('Vine.validate', () {
    test('is valid with direct validation without compile', () {
      final schema = vine.object({
        'name': vine.string(),
        'age': vine.number(),
      });

      final data = vine.validate({'name': 'John', 'age': 25}, schema);
      expect(data['name'], 'John');
      expect(data['age'], 25);
    });

    test('throws on invalid data with direct validation', () {
      final schema = vine.object({
        'name': vine.string(),
      });

      expect(() => vine.validate({'name': 123}, schema),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Validator.tryValidate', () {
    test('returns (null, data) on valid input', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
      }));

      final (error, data) = validator.tryValidate({'name': 'John'});
      expect(error, isNull);
      expect(data, isNotNull);
      expect((data as Map)['name'], 'John');
    });

    test('returns (exception, null) on invalid input', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
      }));

      final (error, data) = validator.tryValidate({'name': 123});
      expect(error, isA<VineValidationException>());
      expect(data, isNull);
    });

    test('returns the errors validate would throw', () {
      final validator = vine.compile(vine.object({'id': vine.string()}));

      Map<String, dynamic>? thrown;
      try {
        validator.validate({'id': 1});
      } on VineValidationException catch (exception) {
        thrown = exception.message;
      }
      final (error, _) = validator.tryValidate({'id': 1});

      expect(thrown, isNotNull);
      expect(error!.message, thrown);
    });

    test('throws an exception that is not a validation error', () {
      final validator = vine.compile(vine.object({
        'a': vine.string().transform((ctx, field) => throw StateError('boom')),
      }));

      expect(() => validator.tryValidate({'a': 'x'}), throwsStateError);
    });

    test('returns a validation error thrown while validating', () {
      final inner = vine.compile(vine.object({'x': vine.string()}));
      final validator = vine.compile(vine.object({
        'a': vine.any().transform((ctx, field) => inner.validate(field.value)),
      }));

      final (error, data) = validator.tryValidate({
        'a': {'x': 1}
      });

      expect(error, isA<VineValidationException>());
      expect(data, isNull);
    });

    test('throws what the reporter creates when it is not a validation error',
        () {
      vine.errorReporter = _FormatExceptionReporter.new;
      addTearDown(() => vine.errorReporter = SimpleErrorReporter.new);
      final validator = vine.compile(vine.object({'id': vine.string()}));

      expect(() => validator.tryValidate({'id': 1}), throwsFormatException);
    });

    test('returns an Error created by the reporter with its stack trace', () {
      vine.errorReporter = _ValidationErrorReporter.new;
      addTearDown(() => vine.errorReporter = SimpleErrorReporter.new);
      final validator = vine.compile(vine.object({'id': vine.string()}));

      final (error, _) = validator.tryValidate({'id': 1});

      expect((error as Error).stackTrace, isNotNull);
    });
  });

  group('Validator with a reporter that is not a SimpleErrorReporter', () {
    Validator nestedValidator() {
      vine.errorReporter = (errors) => _DelegatingReporter();
      addTearDown(() => vine.errorReporter = SimpleErrorReporter.new);
      return vine.compile(vine.object({
        'user': vine.object({'name': vine.string()}),
      }));
    }

    test('accepts a valid nested object', () {
      final data = {
        'user': {'name': 'a'}
      };

      expect(nestedValidator().validate(data), data);
    });

    test('rejects an invalid nested object', () {
      final (error, _) = nestedValidator().tryValidate({
        'user': {'name': 1}
      });

      expect(error, isA<VineValidationException>());
    });
  });

  group('Validator.validate multiple times', () {
    test('reporter is cleared between calls', () {
      final validator = vine.compile(vine.object({
        'name': vine.string().minLength(3),
      }));

      expect(() => validator.validate({'name': 'John'}), returnsNormally);
      expect(() => validator.validate({'name': 'Jane'}), returnsNormally);
    });

    test('accepts a valid value after a rejected one', () {
      final validator = vine.compile(vine.object({'id': vine.string()}));

      expect(() => validator.validate({'id': 1}),
          throwsA(isA<VineValidationException>()));
      expect(validator.validate({'id': 'ok'}), {'id': 'ok'});
    });

    test('tryValidate accepts a valid value after a rejected one', () {
      final validator = vine.compile(vine.object({'id': vine.string()}));

      final (firstError, _) = validator.tryValidate({'id': 1});
      expect(firstError, isA<VineValidationException>());

      final (error, data) = validator.tryValidate({'id': 'ok'});
      expect(error, isNull);
      expect(data, {'id': 'ok'});
    });

    test('keeps the errors of a previous exception', () {
      final validator = vine.compile(vine.object({'id': vine.string()}));

      final (first, _) = validator.tryValidate({'id': 1});
      validator.tryValidate({'id': 'ok'});

      expect(first!.message['errors'], hasLength(1));
    });

    test('reports only the errors of the current call', () {
      final validator = vine.compile(vine.object({
        'id': vine.string(),
        'name': vine.string(),
      }));

      final (first, _) = validator.tryValidate({'id': 1, 'name': 'John'});
      final (second, _) = validator.tryValidate({'id': 'ok', 'name': 2});

      List<String?> fields(VineValidationException? e) =>
          (e!.message['errors'] as List)
              .map((e) => e['field'] as String?)
              .toList();

      expect(fields(first), ['id']);
      expect(fields(second), ['name']);
    });

    test('reports a failing root union the same way on every call', () {
      final validator =
          vine.compile(vine.union([vine.string(), vine.number()]));

      final (first, _) = validator.tryValidate(true);
      final (second, _) = validator.tryValidate(true);

      expect(first!.message['errors'], hasLength(1));
      expect(second!.message['errors'], first.message['errors']);
    });
  });

  group('Validator.schema', () {
    test('returns the compiled schema', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
      }));

      expect(validator.schema, isNotNull);
    });
  });

  group('Vine.validate complex', () {
    test('is valid with complex nested schema', () {
      final schema = vine.object({
        'user': vine.object({
          'name': vine.string().minLength(2),
          'age': vine.number().min(0),
        }),
        'tags': vine.array(vine.string()),
      });

      final data = vine.validate({
        'user': {'name': 'John', 'age': 25},
        'tags': ['admin', 'user'],
      }, schema);

      expect((data['user'] as Map)['name'], 'John');
      expect((data['tags'] as List).length, 2);
    });

    test('throws on invalid nested field', () {
      final schema = vine.object({
        'user': vine.object({
          'name': vine.string(),
          'email': vine.string().email(),
        }),
      });

      expect(
          () => vine.validate({
                'user': {'name': 'John', 'email': 'not-an-email'}
              }, schema),
          throwsA(isA<VineValidationException>()));
    });
  });

  group('Validator.tryValidate detailed', () {
    test('returns data map on valid input', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
        'age': vine.number(),
      }));

      final (error, data) = validator.tryValidate({'name': 'Jane', 'age': 30});
      expect(error, isNull);
      expect(data, isNotNull);
      expect((data as Map)['name'], 'Jane');
      expect(data['age'], 30);
    });

    test('returns error with details on invalid input', () {
      final validator = vine.compile(vine.object({
        'name': vine.string().minLength(5),
        'age': vine.number(),
      }));

      final (error, data) = validator.tryValidate({'name': 'Jo', 'age': 30});
      expect(error, isA<VineValidationException>());
      expect(data, isNull);
      expect(error!.message['errors'], isNotEmpty);
    });
  });

  group('Validator reuse', () {
    test('compile once validate many valid payloads', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
      }));

      expect(() => validator.validate({'name': 'Alice'}), returnsNormally);
      expect(() => validator.validate({'name': 'Bob'}), returnsNormally);
      expect(() => validator.validate({'name': 'Charlie'}), returnsNormally);
    });

    test('compile once validate returns correct data each time', () {
      final validator = vine.compile(vine.object({
        'name': vine.string(),
        'age': vine.number(),
      }));

      final data1 = validator.validate({'name': 'Alice', 'age': 25});
      expect(data1['name'], 'Alice');
      expect(data1['age'], 25);

      final data2 = validator.validate({'name': 'Bob', 'age': 30});
      expect(data2['name'], 'Bob');
      expect(data2['age'], 30);
    });
  });

  group('Top-level schemas', () {
    test('validate top-level string', () {
      final validator = vine.compile(vine.string());
      expect(() => validator.validate('hello'), returnsNormally);
    });

    test('validate top-level number', () {
      final validator = vine.compile(vine.number());
      expect(() => validator.validate(42), returnsNormally);
    });
  });
}

class _DelegatingReporter implements VineErrorReporter {
  final _delegate = SimpleErrorReporter({});

  @override
  List<Map<String, Object>> get errors => _delegate.errors;

  @override
  bool get hasError => _delegate.hasError;

  @override
  set hasError(bool value) => _delegate.hasError = value;

  @override
  int get errorCount => _delegate.errorCount;

  @override
  bool hasErrorForField(String fieldName) =>
      _delegate.hasErrorForField(fieldName);

  @override
  String format(String rule, VineFieldContext field, String? message,
          Map<String, dynamic> options) =>
      _delegate.format(rule, field, message, options);

  @override
  void report(String rule, List<String> keys, String message) =>
      _delegate.report(rule, keys, message);

  @override
  void reportField(String rule, VineFieldContext field, String message) =>
      _delegate.reportField(rule, field, message);

  @override
  Exception createError(Map<String, dynamic> message) =>
      _delegate.createError(message);

  @override
  void clear() => _delegate.clear();

  @override
  void rollbackTo(int errorCount) => _delegate.rollbackTo(errorCount);
}

class _FormatExceptionReporter extends SimpleErrorReporter {
  _FormatExceptionReporter(super.errorMessages);

  @override
  Exception createError(Map<String, dynamic> message) =>
      FormatException('invalid');
}

class _ValidationError extends Error implements VineValidationException {
  @override
  String code = 'E_VALIDATION_ERROR';

  @override
  final int statusCode = 422;

  @override
  final Map<String, dynamic> message;

  _ValidationError(this.message);
}

class _ValidationErrorReporter extends SimpleErrorReporter {
  _ValidationErrorReporter(super.errorMessages);

  @override
  Exception createError(Map<String, dynamic> message) =>
      _ValidationError(message);
}
