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
    this.description,
    this.currencyRow,
    this.currency,
    this.amountRow,
    this.amount,
    this.timestampRow,
    this.timestamp,
    this.flags = const <String>[],
  });

  /// Row ID citation for [description].
  final String? descriptionRow;

  /// Short human-readable summary of the transaction.
  final String? description;

  /// Row ID citation for [currency].
  final String? currencyRow;

  /// ISO 4217 currency code printed on the receipt, if visible.
  final String? currency;

  /// Row ID citation for [amount].
  final String? amountRow;

  /// Final total payable formatted as digits with an optional decimal point.
  final String? amount;

  /// Row ID citation for [timestamp].
  final String? timestampRow;

  /// Transaction timestamp as `YYYY-MM-DDTHH:MM`, `YYYY-MM-DD`, or `HH:MM`.
  final String? timestamp;

  /// Review flags reported by the model.
  ///
  /// Stored as plain strings so unexpected provider values do not break
  /// decoding. Known values are listed in [knownFlags].
  final List<String> flags;

  /// Flag values defined in `docs/ocr/receipt_extraction_prompt.md`.
  static const Set<String> knownFlags = <String>{
    'amount_uncertain',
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
      'currency_row',
      'currency',
      'amount_row',
      'amount',
      'timestamp_row',
      'timestamp',
      'flags',
    ],
    'properties': <String, Object?>{
      'description_row': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'description': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'currency_row': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'currency': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'amount_row': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'amount': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'timestamp_row': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'timestamp': <String, Object?>{
        'type': <String>['string', 'null'],
      },
      'flags': <String, Object?>{
        'type': 'array',
        'items': <String, Object?>{
          'type': 'string',
          'enum': <String>[
            'amount_uncertain',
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
  /// Throws a [FormatException] if any field has an unexpected non-null type.
  factory ParsedReceipt.fromJson(Map<String, Object?> json) {
    return ParsedReceipt(
      descriptionRow: _readNullableString(json, 'description_row'),
      description: _readNullableString(json, 'description'),
      currencyRow: _readNullableString(json, 'currency_row'),
      currency: _readNullableString(json, 'currency'),
      amountRow: _readNullableString(json, 'amount_row'),
      amount: _readNullableString(json, 'amount'),
      timestampRow: _readNullableString(json, 'timestamp_row'),
      timestamp: _readNullableString(json, 'timestamp'),
      flags: _readFlags(json),
    );
  }

  /// Parses a [ParsedReceipt] from a raw JSON string, optionally wrapped in
  /// markdown code fences (` ```json ... ``` ` or ` ``` ... ``` `).
  ///
  /// Throws a [FormatException] if the input is not valid JSON, the root value
  /// is not a JSON object, or any field has an unexpected non-null type.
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
    'currency_row': currencyRow,
    'currency': currency,
    'amount_row': amountRow,
    'amount': amount,
    'timestamp_row': timestampRow,
    'timestamp': timestamp,
    'flags': List<String>.of(flags),
  };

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
