import 'dart:convert';

/// Structured extraction result returned by the receipt parsing LLM.
///
/// Field names, nullability, and key ordering match
/// `docs/ocr/receipt_extraction_prompt.md`.
class ParsedReceipt {
  /// Creates an immutable [ParsedReceipt].
  ///
  /// When passing [flags] directly to this constructor, prefer an unmodifiable
  /// list to preserve immutability. [ParsedReceipt.fromJson] always wraps
  /// [flags] in an unmodifiable list.
  const ParsedReceipt({
    this.descriptionRow,
    required this.description,
    this.merchantRow,
    this.merchant,
    this.currencyRow,
    this.currency,
    this.amountRow,
    this.amount,
    this.timestampRow,
    this.timestamp,
    this.notes,
    this.flags = const <String>[],
  });

  /// Row ID citation for [description], or null if no row cites it.
  final String? descriptionRow;

  /// Two to four words describing what was bought or paid for, without the
  /// business name.
  final String description;

  /// Row ID citation for [merchant].
  final String? merchantRow;

  /// Short name of the business that was paid, if shown in the document text.
  final String? merchant;

  /// Row ID citation for [currency], or null if currency is null or assumed.
  final String? currencyRow;

  /// ISO 4217 currency code printed on the receipt, or assumed `LKR` when
  /// plausible and nothing suggests another country.
  final String? currency;

  /// Row ID citation for [amount].
  final String? amountRow;

  /// Final total payable formatted as digits with an optional decimal point.
  final String? amount;

  /// Row ID citation for [timestamp].
  final String? timestampRow;

  /// Transaction timestamp as `YYYY-MM-DDTHH:MM`, `YYYY-MM-DD`, or `HH:MM`.
  final String? timestamp;

  /// One-line `; `-separated summary of useful body detail omitted by other
  /// fields, or null if none.
  final String? notes;

  /// Review flags reported by the model.
  ///
  /// Stored as plain strings so unexpected provider values do not break
  /// decoding. Known values are listed in [knownFlags].
  final List<String> flags;

  /// Flag values defined in `docs/ocr/receipt_extraction_prompt.md`.
  static const Set<String> knownFlags = <String>{
    'amount_uncertain',
    'currency_assumed',
    'date_ambiguous',
    'partial_document',
  };

  /// Strict JSON Schema matching `docs/ocr/receipt_extraction_prompt.md` for
  /// OpenAI/OpenRouter structured outputs.
  static const Map<String, Object?> jsonSchema = <String, Object?>{
    'type': 'object',
    'additionalProperties': false,
    'required': <String>[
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
    ],
    'properties': <String, Object?>{
      'description_row': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Row ID showing the main item or kind of purchase '
            '(comma-separated if multiple); null if no row does.',
      },
      'description': <String, Object?>{
        'type': 'string',
        'description':
            'Two to four words saying what was bought or paid for, without '
            'the business name (e.g. Grocery items, Electricity bill). Never '
            'null; describe the payment or document kind if unclear.',
      },
      'merchant_row': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Row ID naming the business '
            '(comma-separated if multiple); null if merchant is null.',
      },
      'merchant': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Short name of the business that was paid, only if shown in the '
            'document text; null if you cannot tell who was paid.',
      },
      'currency_row': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Row ID holding the printed currency '
            '(comma-separated if multiple); null if currency is null or '
            'assumed.',
      },
      'currency': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'ISO 4217 code of the currency of the amount (e.g. Rs -> LKR). '
            'If no currency is printed, assume LKR when amounts are plausible '
            'rupee prices and nothing suggests another country (set '
            'currency_row to null and add currency_assumed); otherwise null.',
      },
      'amount_row': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Row ID holding the amount value itself, not its label '
            '(comma-separated if multiple); null if amount is null.',
      },
      'amount': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Final total payable as digits with an optional decimal point, '
            'without commas or currency. If the total is ambiguous, report '
            'the largest readable payable money amount and add '
            'amount_uncertain; null only if no readable qualifying amount '
            'exists.',
      },
      'timestamp_row': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Row ID holding the timestamp value itself, not its label '
            '(comma-separated if multiple); null if timestamp is null.',
      },
      'timestamp': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'Transaction timestamp in 24-hour time without seconds as '
            'YYYY-MM-DDTHH:MM, YYYY-MM-DD, or HH:MM; null if unreadable.',
      },
      'notes': <String, Object?>{
        'type': <String>['string', 'null'],
        'description':
            'One-line "; "-separated summary (about 300 chars max) of useful '
            'body detail omitted by other fields (items with quantities and '
            'prices, usage/fuel/service/journey details, service charges, '
            'discounts, payment method); end with "and more" if truncated, '
            'null if none. Not row-cited.',
      },
      'flags': <String, Object?>{
        'type': 'array',
        'description':
            'Review flags that apply to the extraction; empty list if none '
            'apply.',
        'items': <String, Object?>{
          'type': 'string',
          'enum': <String>[
            'amount_uncertain',
            'currency_assumed',
            'date_ambiguous',
            'partial_document',
          ],
        },
      },
    },
  };

  static final RegExp _codeFencePattern = RegExp(
    r'^```(?:json)?\s*([\s\S]*?)\s*```$',
    caseSensitive: false,
  );

  /// Parses a [ParsedReceipt] from a decoded JSON object map.
  ///
  /// Throws a [FormatException] if `description` is missing or null, or if any
  /// field has an unexpected type.
  factory ParsedReceipt.fromJson(Map<String, Object?> json) {
    return ParsedReceipt(
      descriptionRow: _readNullableString(json, 'description_row'),
      description: _readRequiredString(json, 'description'),
      merchantRow: _readNullableString(json, 'merchant_row'),
      merchant: _readNullableString(json, 'merchant'),
      currencyRow: _readNullableString(json, 'currency_row'),
      currency: _readNullableString(json, 'currency'),
      amountRow: _readNullableString(json, 'amount_row'),
      amount: _readNullableString(json, 'amount'),
      timestampRow: _readNullableString(json, 'timestamp_row'),
      timestamp: _readNullableString(json, 'timestamp'),
      notes: _readNullableString(json, 'notes'),
      flags: _readFlags(json),
    );
  }

  /// Parses a [ParsedReceipt] from a raw JSON string, optionally wrapped in
  /// markdown code fences (` ```json ... ``` ` or ` ``` ... ``` `).
  ///
  /// Throws a [FormatException] if the input is not valid JSON, the root value
  /// is not a JSON object, `description` is missing or null, or any field has
  /// an unexpected type.
  factory ParsedReceipt.fromRawJson(String raw) {
    final String trimmed = raw.trim();
    final RegExpMatch? match = _codeFencePattern.firstMatch(trimmed);
    final String unwrapped = match != null ? match.group(1)!.trim() : trimmed;

    final Object? decoded = jsonDecode(unwrapped);
    if (decoded is! Map<String, Object?>) {
      throw FormatException(
        'Expected a JSON object at root, got ${decoded.runtimeType}.',
      );
    }
    return ParsedReceipt.fromJson(decoded);
  }

  /// Serializes this receipt using the exact key order from
  /// `docs/ocr/receipt_extraction_prompt.md`.
  Map<String, Object?> toJson() => <String, Object?>{
    'description_row': descriptionRow,
    'description': description,
    'merchant_row': merchantRow,
    'merchant': merchant,
    'currency_row': currencyRow,
    'currency': currency,
    'amount_row': amountRow,
    'amount': amount,
    'timestamp_row': timestampRow,
    'timestamp': timestamp,
    'notes': notes,
    'flags': List<String>.of(flags),
  };

  static String _readRequiredString(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is String) {
      return value;
    }
    throw FormatException(
      'Expected "$key" to be a non-null string, got ${value.runtimeType}.',
    );
  }

  static String? _readNullableString(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    throw FormatException(
      'Expected "$key" to be a string or null, got ${value.runtimeType}.',
    );
  }

  static List<String> _readFlags(Map<String, Object?> json) {
    final Object? value = json['flags'];
    if (value == null) {
      return const <String>[];
    }
    if (value is! List<Object?>) {
      throw FormatException(
        'Expected "flags" to be a list of strings, got ${value.runtimeType}.',
      );
    }
    final List<String> result = <String>[];
    for (int i = 0; i < value.length; i++) {
      final Object? item = value[i];
      if (item is! String) {
        throw FormatException(
          'Expected "flags[$i]" to be a string, got ${item.runtimeType}.',
        );
      }
      result.add(item);
    }
    return List<String>.unmodifiable(result);
  }
}
