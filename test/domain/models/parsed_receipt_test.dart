import 'package:finance_app/domain/models/parsed_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const List<String> expectedKeys = <String>[
    'description_row',
    'description',
    'merchant_row',
    'merchant',
    'currency_row',
    'currency',
    'amount_row',
    'amount',
    'timestamp_row',
    'timestamp',
    'notes',
    'flags',
  ];

  group('ParsedReceipt', () {
    test('fromJson parses all populated fields', () {
      final ParsedReceipt receipt = ParsedReceipt.fromJson(<String, Object?>{
        'description_row': 'r1',
        'description': 'Coffee and pastry',
        'merchant_row': 'r0',
        'merchant': 'Barista',
        'currency_row': 'r8',
        'currency': 'LKR',
        'amount_row': 'r8',
        'amount': '1450.00',
        'timestamp_row': 'r3',
        'timestamp': '2026-04-06T14:35',
        'notes': 'Latte x1 950.00; Croissant x1 500.00; Card',
        'flags': <String>['date_ambiguous'],
      });

      expect(receipt.descriptionRow, 'r1');
      expect(receipt.description, 'Coffee and pastry');
      expect(receipt.merchantRow, 'r0');
      expect(receipt.merchant, 'Barista');
      expect(receipt.currencyRow, 'r8');
      expect(receipt.currency, 'LKR');
      expect(receipt.amountRow, 'r8');
      expect(receipt.amount, '1450.00');
      expect(receipt.timestampRow, 'r3');
      expect(receipt.timestamp, '2026-04-06T14:35');
      expect(receipt.notes, 'Latte x1 950.00; Croissant x1 500.00; Card');
      expect(receipt.flags, <String>['date_ambiguous']);
      expect(() => receipt.flags.add('other'), throwsUnsupportedError);
    });

    test('fromRawJson parses all populated fields', () {
      const String raw = '''
{
  "description_row": "r4",
  "description": "Grocery items",
  "merchant_row": "r1",
  "merchant": "Keells",
  "currency_row": "r12",
  "currency": "LKR",
  "amount_row": "r12",
  "amount": "3200.50",
  "timestamp_row": "r2",
  "timestamp": "2026-04-15",
  "notes": "Rice 5kg 1250.00; Milk powder 400g 1100.00",
  "flags": ["amount_uncertain", "partial_document"]
}
''';

      final ParsedReceipt receipt = ParsedReceipt.fromRawJson(raw);

      expect(receipt.descriptionRow, 'r4');
      expect(receipt.description, 'Grocery items');
      expect(receipt.merchantRow, 'r1');
      expect(receipt.merchant, 'Keells');
      expect(receipt.currencyRow, 'r12');
      expect(receipt.currency, 'LKR');
      expect(receipt.amountRow, 'r12');
      expect(receipt.amount, '3200.50');
      expect(receipt.timestampRow, 'r2');
      expect(receipt.timestamp, '2026-04-15');
      expect(receipt.notes, 'Rice 5kg 1250.00; Milk powder 400g 1100.00');
      expect(receipt.flags, <String>['amount_uncertain', 'partial_document']);
    });

    test('fromJson handles nullable fields as null', () {
      final ParsedReceipt receipt = ParsedReceipt.fromJson(<String, Object?>{
        'description_row': null,
        'description': 'Unknown payment',
        'merchant_row': null,
        'merchant': null,
        'currency_row': null,
        'currency': null,
        'amount_row': null,
        'amount': null,
        'timestamp_row': null,
        'timestamp': null,
        'notes': null,
        'flags': <String>[],
      });

      expect(receipt.descriptionRow, isNull);
      expect(receipt.description, 'Unknown payment');
      expect(receipt.merchantRow, isNull);
      expect(receipt.merchant, isNull);
      expect(receipt.currencyRow, isNull);
      expect(receipt.currency, isNull);
      expect(receipt.amountRow, isNull);
      expect(receipt.amount, isNull);
      expect(receipt.timestampRow, isNull);
      expect(receipt.timestamp, isNull);
      expect(receipt.notes, isNull);
      expect(receipt.flags, isEmpty);
    });

    test('fromRawJson strips json and plain markdown code fences', () {
      const String jsonFenced = '''
  ```json
  {
    "description_row": "r3",
    "description": "Fuel refill",
    "merchant_row": "r1",
    "merchant": "Lanka IOC",
    "currency_row": null,
    "currency": null,
    "amount_row": "r5",
    "amount": "5000",
    "timestamp_row": null,
    "timestamp": null,
    "notes": "Petrol 92 15L",
    "flags": []
  }
  ```
''';
      const String plainFenced = '''
```
{
  "description_row": "r4",
  "description": "Lunch meal",
  "merchant_row": "r2",
  "merchant": "Perera",
  "currency_row": "r7",
  "currency": "LKR",
  "amount_row": "r7",
  "amount": "950.00",
  "timestamp_row": "r3",
  "timestamp": "12:15",
  "notes": null,
  "flags": []
}
```
''';

      final ParsedReceipt first = ParsedReceipt.fromRawJson(jsonFenced);
      final ParsedReceipt second = ParsedReceipt.fromRawJson(plainFenced);

      expect(first.description, 'Fuel refill');
      expect(first.merchant, 'Lanka IOC');
      expect(first.currency, isNull);
      expect(first.amount, '5000');
      expect(first.notes, 'Petrol 92 15L');

      expect(second.description, 'Lunch meal');
      expect(second.merchant, 'Perera');
      expect(second.currency, 'LKR');
      expect(second.timestamp, '12:15');
      expect(second.notes, isNull);
    });

    test('flags supports empty, known, and unknown values', () {
      final ParsedReceipt empty = ParsedReceipt.fromJson(<String, Object?>{
        'description': 'Grocery items',
        'flags': <String>[],
      });
      final ParsedReceipt mixed = ParsedReceipt.fromJson(<String, Object?>{
        'description': 'Grocery items',
        'flags': <String>[
          'amount_uncertain',
          'currency_assumed',
          'date_ambiguous',
          'partial_document',
          'provider_extra_flag',
        ],
      });

      expect(empty.flags, isEmpty);
      expect(ParsedReceipt.knownFlags, <String>{
        'amount_uncertain',
        'currency_assumed',
        'date_ambiguous',
        'partial_document',
      });
      expect(mixed.flags, <String>[
        'amount_uncertain',
        'currency_assumed',
        'date_ambiguous',
        'partial_document',
        'provider_extra_flag',
      ]);
      expect(() => mixed.flags.clear(), throwsUnsupportedError);
    });

    test('toJson emits all 12 keys in exact prompt order', () {
      const ParsedReceipt receipt = ParsedReceipt(
        descriptionRow: 'r3',
        description: 'Tea and snacks',
        merchantRow: 'r1',
        merchant: 'Dilmah',
        currencyRow: 'r4',
        currency: 'LKR',
        amountRow: 'r4',
        amount: '600',
        timestampRow: 'r2',
        timestamp: '2026-01-02T09:00',
        notes: 'Ceylon tea x2 600.00',
        flags: <String>['date_ambiguous'],
      );

      final Map<String, Object?> json = receipt.toJson();

      expect(json.keys.toList(), expectedKeys);
      expect(json['description_row'], 'r3');
      expect(json['description'], 'Tea and snacks');
      expect(json['merchant_row'], 'r1');
      expect(json['merchant'], 'Dilmah');
      expect(json['currency_row'], 'r4');
      expect(json['currency'], 'LKR');
      expect(json['amount_row'], 'r4');
      expect(json['amount'], '600');
      expect(json['timestamp_row'], 'r2');
      expect(json['timestamp'], '2026-01-02T09:00');
      expect(json['notes'], 'Ceylon tea x2 600.00');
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

    test('fromJson throws FormatException when description is missing, null, '
        'or wrong type', () {
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{}),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{'description': null}),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{'description': 123}),
        throwsFormatException,
      );
    });

    test('fromJson throws FormatException on unexpected field types', () {
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'description_row': 123,
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'merchant_row': 99,
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'merchant': false,
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'amount': 1450.0,
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'currency': true,
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'notes': <String>['item'],
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'flags': 'date_ambiguous',
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
          'flags': <Object?>['amount_uncertain', 7],
        }),
        throwsFormatException,
      );
      expect(
        () => ParsedReceipt.fromJson(<String, Object?>{
          'description': 'Grocery items',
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

      final Map<String, Object?> descriptionProp =
          properties['description']! as Map<String, Object?>;
      expect(descriptionProp['type'], 'string');
      expect(
        descriptionProp['description'],
        isA<String>().having((String s) => s.trim(), 'trimmed', isNotEmpty),
      );
      expect(descriptionProp.keys.toSet(), <String>{'type', 'description'});

      for (final String key in expectedKeys.where(
        (String k) => k != 'description' && k != 'flags',
      )) {
        final Map<String, Object?> prop =
            properties[key]! as Map<String, Object?>;
        expect(prop['type'], <String>[
          'string',
          'null',
        ], reason: 'Unexpected type for "$key"');
        expect(
          prop['description'],
          isA<String>().having((String s) => s.trim(), 'trimmed', isNotEmpty),
          reason: 'Expected non-empty description for "$key"',
        );
        expect(prop.keys.toSet(), <String>{'type', 'description'});
      }

      final Map<String, Object?> flagsProp =
          properties['flags']! as Map<String, Object?>;
      expect(flagsProp['type'], 'array');
      expect(
        flagsProp['description'],
        isA<String>().having((String s) => s.trim(), 'trimmed', isNotEmpty),
      );
      expect(flagsProp['items'], <String, Object?>{
        'type': 'string',
        'enum': <String>[
          'amount_uncertain',
          'currency_assumed',
          'date_ambiguous',
          'partial_document',
        ],
      });
      expect(flagsProp.keys.toSet(), <String>{'type', 'description', 'items'});
    });
  });
}
