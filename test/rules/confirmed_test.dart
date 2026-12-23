import 'package:test/test.dart';
import 'package:vine/vine.dart';

void main() {
  final modes = <String, Map<String, dynamic> Function(VineSchema, Map)>{
    'compiled': (schema, data) => vine.compile(schema).validate(data),
    'direct': (schema, data) =>
        vine.validate(data as Map<String, dynamic>, schema),
  };

  Map<String, dynamic> account(Object? confirmation) =>
      {'pw': 'x', 'pw_confirmation': confirmation};

  final places = <String,
      (VineSchema Function(VineObject), Map<String, dynamic> Function(Map))>{
    'at the root': ((schema) => schema, (data) => data as Map<String, dynamic>),
    'in a nested object': (
      (schema) => vine.object({'user': schema}),
      (data) => {'user': data}
    ),
    'in a list': (
      (schema) => vine.object({'users': vine.array(schema)}),
      (data) => {
            'users': [data]
          }
    ),
  };

  for (final MapEntry(key: mode, value: run) in modes.entries) {
    group('confirmed ($mode)', () {
      List<Object?> rulesOf(VineSchema schema, Map<String, dynamic> data) {
        try {
          run(schema, data);
        } on VineValidationException catch (error) {
          return [for (final item in error.message['errors']) item['rule']];
        }
        return [];
      }

      for (final MapEntry(key: place, value: (wrap, put)) in places.entries) {
        VineSchema schema({bool include = false}) => wrap(
            vine.object({'pw': vine.string().confirmed(include: include)}));

        test('accepts the same value $place', () {
          expect(rulesOf(schema(), put(account('x'))), isEmpty);
        });

        test('rejects another value $place', () {
          expect(rulesOf(schema(), put(account('y'))), ['confirmed']);
        });

        test('rejects a missing confirmation $place', () {
          expect(rulesOf(schema(), put(<String, dynamic>{'pw': 'x'})),
              ['missingProperty', 'confirmed']);
        });

        test('removes the confirmation, unless include is true, $place', () {
          final removed = account('x');
          final kept = account('x');

          run(schema(), put(removed));
          run(schema(include: true), put(kept));

          expect(removed, {'pw': 'x'});
          expect(kept, account('x'));
        });
      }

      test('reads the given property next to the field', () {
        final schema = vine.object({
          'user':
              vine.object({'pw': vine.string().confirmed(property: 'again')})
        });

        expect(
            rulesOf(schema, {
              'user': <String, dynamic>{'pw': 'x', 'again': 'x'}
            }),
            isEmpty);
      });

      test('ignores a confirmation placed at the root', () {
        final schema = vine.object({
          'user': vine.object({'pw': vine.string().confirmed()})
        });

        expect(
            rulesOf(schema, {
              'user': {'pw': 'x'},
              'pw_confirmation': 'x'
            }),
            ['missingProperty', 'confirmed']);
      });
    });
  }

  test('confirmed rejects the elements of a list at the root', () {
    final (error, _) =
        vine.compile(vine.array(vine.string().confirmed())).tryValidate(['x']);

    expect([for (final item in error!.message['errors']) item['rule']],
        ['missingProperty', 'confirmed']);
  });
}
