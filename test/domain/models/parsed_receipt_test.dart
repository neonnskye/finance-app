import 'package:finance_app/domain/models/parsed_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const List<String> expectedKeys = <String>[
    'description_row',
    'description',
    'currency_row',
    'currency',
    'amount_row',
    'amount',
    'timestamp_row',
    'timestamp',
    'flags',
  ];

  group('ParsedReceipt', () {
    test('fromJson parses all populated fields', () {
      final ParsedReceipt receipt = ParsedReceipt.fromJson(<String, Object?>{
        'description_row': 'r1',
        'description': 'Coffee at Barista',
        'currency_row': 'r8',
        'currency': 'LKR',
        'amount_row': 'r8',
        'amount': '1450.00',
        'timestamp_row': 'r3',
        'timestamp': '2026-04-06T14:35',
        'flags': <String>['date_ambiguous'],
      });

      expect(receipt.descriptionRow, 'r1');
      expect(receipt.description, 'Coffee at Barista');
      expect(receipt.currencyRow, 'r8');
      expect(receipt.currency, 'LKR');
      expect(receipt.amountRow, 'r8');
      expect(receipt.amount, '1450.00');
      expect(receipt.timestampRow, 'r3');
      expect(receipt.timestamp, '2026-04-06T14:35');
      expect(receipt.flags, <String>['date_ambiguous']);
      expect(() => receipt.flags.add('other'), throwsUnsupportedError);
    });

    test('fromRawJson parses all populated fields', () {
      const String raw = '''
{
  "description_row": "r1",
  "description": "Groceries at Keells",
  "currency_row": "r12",
  "currency": "LKR",
  "amount_row": "r12",
  "amount": "3200.50",
  "timestamp_row": "r2",
  "timestamp": "2026-04-15",
  "flags": ["amount_uncertain", "partial_document"]
}
''';

      final ParsedReceipt receipt = ParsedReceipt.fromRawJson(raw);

      expect(receipt.descriptionRow, 'r1');
      expect(receipt.description, 'Groceries at Keells');
      expect(receipt.currencyRow, 'r12');
      expect(receipt.currency, 'LKR');
      expect(receipt.amountRow, 'r12');
      expect(receipt.amount, '3200.50');
      expect(receipt.timestampRow, 'r2');
      expect(receipt.timestamp, '2026-04-15');
      expect(receipt.flags, <String>['amount_uncertain', 'partial_document']);
    });

    test('fromJson handles nullable fields as null', () {
      final ParsedReceipt receipt = ParsedReceipt.fromJson(<String, Object?>{
        'description_row': null,
        'description': null,
        'currency_row': null,
        'currency': null,
        'amount_row': null,
        'amount': null,
        'timestamp_row': null,
        'timestamp': null,
        'flags': <String>[],
      });

      expect(receipt.descriptionRow, isNull);
      expect(receipt.description, isNull);
      expect(receipt.currencyRow, isNull);
      expect(receipt.currency, isNull);
      expect(receipt.amountRow, isNull);
      expect(receipt.amount, isNull);
      expect(receipt.timestampRow, isNull);
      expect(receipt.timestamp, isNull);
      expect(receipt.flags, isEmpty);
    });

    test('fromRawJson strips json and plain markdown code fences', () {
      const String jsonFenced = '''
  ```json
  {
    "description_row": "r1",
    "description": "Fuel at Lanka IOC",
    "currency_row": null,
    "currency": null,
    "amount_row": "r5",
    "amount": "5000",
    "timestamp_row": null,
    "timestamp": null,
    "flags": []
  }
  ```
''';
      const String plainFenced = '''
```
{
  "description_row": "r2",
  "description": "Lunch at Perera",
  "currency_row": "r7",
  "currency": "LKR",
  "amount_row": "r7",
  "amount": "950.00",
  "timestamp_row": "r3",
  "timestamp": "12:15",
  "flags": []
}
```
''';

      final ParsedReceipt first = ParsedReceipt.fromRawJson(jsonFenced);
      final ParsedReceipt second = ParsedReceipt.fromRawJson(plainFenced);

      expect(first.description, 'Fuel at Lanka IOC');
      expect(first.currency, isNull);
      expect(first.amount, '5000');

      expect(second.description, 'Lunch at Perera');
      expect(second.currency, 'LKR');
      expect(second.timestamp, '12:15');
    });

    test('flags supports empty, known, and unknown values', () {
      final ParsedReceipt empty = ParsedReceipt.fromJson(<String, Object?>{
        'flags': <String>[],
      });
      final ParsedReceipt mixed = ParsedReceipt.fromJson(<String, Object?>{
        'flags': <String>[
          'amount_uncertain',
          'date_ambiguous',
          'partial_document',
          'provider_extra_flag',
        ],
      });

      expect(empty.flags, isEmpty);
      expect(ParsedReceipt.knownFlags, <String>{
        'amount_uncertain',
        'date_ambiguous',
        'partial_document',
      });
      expect(mixed.flags, <String>[
        'amount_uncertain',
        'date_ambiguous',
        'partial_document',
        'provider_extra_flag',
      ]);
      expect(() => mixed.flags.clear(), throwsUnsupportedError);
    });

    test('toJson emits all 9 keys in exact prompt order', () {
      const ParsedReceipt receipt = ParsedReceipt(
        descriptionRow: 'r1',
        description: 'Tea at Dilmah',
        currencyRow: 'r4',
        currency: 'LKR',
        amountRow: 'r4',
        amount: '600',
        timestampRow: 'r2',
        timestamp: '2026-01-02T09:00',
        flags: <String>['date_ambiguous'],
      );

      final Map<String, Object?> json = receipt.toJson();

      expect(json.keys.toList(), expectedKeys);
      expect(json['description_row'], 'r1');
      expect(json['description'], 'Tea at Dilmah');
      expect(json['currency_row'], 'r4');
      expect(json['currency'], 'LKR');
      expect(json['amount_row'], 'r4');
      expect(json['amount'], '600');
      expect(json['timestamp_row'], 'r2');
      expect(json['timestamp'], '2026-01-02T09:00');
      expect(json['flags'], <String>['date_ambiguous']);
    });

    test(
      'fromRawJson throws FormatException on invalid or non-object JSON',
      () {
        expect(
          () => ParsedReceipt.fromRawJson('not json'),
          throwsFormatException,
        );
        expect(
          () => ParsedReceipt.fromRawJson('["a", "b"]'),
          throwsFormatException,
        );
        expect(
          () => ParsedReceipt.fromRawJson('"hello"'),
          throwsFormatException,
        );
        expect(() => ParsedReceipt.fromRawJson('42'), throwsFormatException);
        expect(() => ParsedReceipt.fromRawJson('null'), throwsFormatException);
      },
    );

    test('fromJson throws FormatException on unexpected field types', () {
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{'description_row': 123}),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{'amount': 1450.0}),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{'currency': true}),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'flags': 'date_ambiguous',
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'flags': <Object?>['amount_uncertain', 7],
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'flags': <Object?>[null],
        }),
        throwsFormatException,
      );
    });

    test('jsonSchema enforces strict object schema with exact keys', () {
      expect(ParsedReceipt.jsonSchema['type'], 'object');
      expect(ParsedReceipt.jsonSchema['additionalProperties'], isFalse);
      expect(ParsedReceipt.jsonSchema['required'], expectedKeys);

      final Map<String, Object?> properties =
          ParsedReceipt.jsonSchema['properties']! as Map<String, Object?>;
      expect(properties.keys.toList(), expectedKeys);

      for (final String key in expectedKeys.where((String k) => k != 'flags')) {
        expect(properties[key], <String, Object?>{
          'type': <String>['string', 'null'],
        }, reason: 'Unexpected schema for "$key"');
      }

      expect(properties['flags'], <String, Object?>{
        'type': 'array',
        'items': <String, Object?>{
          'type': 'string',
          'enum': <String>[
            'amount_uncertain',
            'date_ambiguous',
            'partial_document',
          ],
        },
      });
    });
  });
}
