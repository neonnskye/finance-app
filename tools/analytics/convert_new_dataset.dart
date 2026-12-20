import 'dart:convert';
import 'dart:io';

/// Converts the flat CSV in `New Data Set.zip` (`personal_finance_tracking.csv`)
/// into FinPulse's normalized `assets/mock/*.json` format:
/// - Treats all 1,000 rows as completed (no pending state in FinPulse)
/// - Money treated as LKR without FX conversion, stored as integer cents
/// - Date-only strings (`YYYY-MM-DD`) converted to Colombo noon (`T06:30:00Z`)
/// - Deterministic UUIDs, named categories (`shopping`, `utilities`, `food`,
///   `transportation`, `grocery`, `goal_savings`) with raw CSV category in `note`
/// - Maps any `savings` / `goal_savings` rows to `goal_savings` (never invents
///   synthetic transactions)
/// - Creates ONE goal in `goals.json` from the CSV's `savings_goal` column
void main(List<String> args) {
  final String defaultInput =
      '${Platform.environment['TEMP']}\\finpulse_new_dataset_inspect\\personal_finance_tracking.csv';
  final String inputPath = _argValue(args, '--input') ?? defaultInput;
  final String outputDir = _argValue(args, '--output') ?? 'assets/mock';

  final File inputFile = File(inputPath);
  if (!inputFile.existsSync()) {
    stderr.writeln('Input CSV not found: $inputPath');
    exitCode = 1;
    return;
  }

  final List<Map<String, String>> rows = _readCsv(inputFile.readAsStringSync());

  // 1. Named FinPulse categories (no generic "custom" category).
  const List<String> categoryNames = <String>[
    'shopping',
    'utilities',
    'food',
    'transportation',
    'grocery',
    'goal_savings',
  ];
  final Map<String, String> categoryIds = <String, String>{
    for (final String name in categoryNames)
      name: _deterministicUuid('finpulse:category:$name'),
  };
  final List<Map<String, Object?>> categoriesJson = <Map<String, Object?>>[
    for (final String name in categoryNames)
      <String, Object?>{'id': categoryIds[name], 'name': name},
  ];

  // 2. Accounts discovered from `account_type`.
  final Set<String> accountTypes = <String>{};
  for (final Map<String, String> row in rows) {
    final String acct = (row['account_type'] ?? '').trim();
    if (acct.isNotEmpty) {
      accountTypes.add(acct);
    }
  }
  final List<String> sortedAccountTypes = accountTypes.toList()..sort();
  final Map<String, String> accountIds = <String, String>{
    for (final String acct in sortedAccountTypes)
      acct: _deterministicUuid('finpulse:account:${acct.toLowerCase()}'),
  };
  final List<Map<String, Object?>> accountsJson = <Map<String, Object?>>[
    for (final String acct in sortedAccountTypes)
      <String, Object?>{
        'id': accountIds[acct],
        'name': '$acct Account',
        'type': acct.toLowerCase(),
      },
  ];

  // 3. Single goal derived from CSV `savings_goal` column (no extra goals or
  // synthetic transactions invented).
  final String singleGoalId = _deterministicUuid('finpulse:goal:savings_goal');
  int goalTargetCents = 0;
  String? earliestDate;
  String? latestDate;
  for (final Map<String, String> row in rows) {
    final String txDate = (row['transaction_date'] ?? '').trim();
    if (txDate.isNotEmpty) {
      if (earliestDate == null || txDate.compareTo(earliestDate) < 0) {
        earliestDate = txDate;
      }
      if (latestDate == null || txDate.compareTo(latestDate) > 0) {
        latestDate = txDate;
      }
    }
    if (goalTargetCents == 0) {
      final String rawGoal = (row['savings_goal'] ?? '').trim();
      if (rawGoal.isNotEmpty) {
        goalTargetCents = (double.parse(rawGoal) * 100).round();
      }
    }
  }
  final String startYear = (earliestDate ?? '2025-01-01').substring(0, 4);
  final String endYear = (latestDate ?? '2025-12-31').substring(0, 4);
  final List<Map<String, Object?>> goalsJson = goalTargetCents > 0
      ? <Map<String, Object?>>[
          <String, Object?>{
            'id': singleGoalId,
            'name': 'Savings Goal',
            'target_amount': goalTargetCents,
            'deadline': '$endYear-12-31T06:30:00Z',
            'created_at': '$startYear-01-01T06:30:00Z',
          },
        ]
      : const <Map<String, Object?>>[];

  // 4. Convert ALL rows as completed (assume no pending state).
  final List<Map<String, Object?>> incomeEntries = <Map<String, Object?>>[];
  final List<Map<String, Object?>> expenseEntries = <Map<String, Object?>>[];
  final Map<String, int> unmappedCategories = <String, int>{};

  for (final Map<String, String> row in rows) {
    final String txId = (row['transaction_id'] ?? '').trim();
    final String txDate = (row['transaction_date'] ?? '').trim();
    final String txType = (row['transaction_type'] ?? '').trim();
    final String rawCategory = (row['category'] ?? '').trim();
    final String rawSubcategory = (row['subcategory'] ?? '').trim();
    final String rawAmount = (row['amount'] ?? '0').trim();
    final String rawPaymentMethod = (row['payment_method'] ?? '').trim();
    final String merchant = (row['merchant'] ?? '').trim();
    final String accountType = (row['account_type'] ?? '').trim();
    final String rawNote = (row['notes'] ?? '').trim();

    final int amountCents = (double.parse(rawAmount) * 100).round();
    // Colombo noon (12:00+05:30) = 06:30:00Z on the exact same calendar date.
    final String utcIso = '${txDate}T06:30:00Z';
    final String uuid = _deterministicUuid('finpulse:tx:$txId');
    final String accountId = accountIds[accountType]!;
    final String rawCategoryLabel = rawSubcategory.isEmpty
        ? rawCategory
        : '$rawCategory/$rawSubcategory';

    if (txType.toLowerCase() == 'income') {
      final String method = rawCategory.isNotEmpty
          ? rawCategory.toLowerCase().replaceAll(RegExp(r'\s+'), '_')
          : 'other';
      final String note =
          'raw_category: $rawCategoryLabel'
          '${rawPaymentMethod.isNotEmpty ? ' | payment_method: $rawPaymentMethod' : ''}'
          '${rawNote.isNotEmpty ? ' | $rawNote' : ''}';
      incomeEntries.add(<String, Object?>{
        'id': uuid,
        'account_id': accountId,
        'method': method,
        'amount': amountCents,
        'received_at': utcIso,
        'note': note,
      });
    } else {
      final String mappedCategory = _mapExpenseCategory(
        rawCategory,
        rawSubcategory,
        unmappedCategories,
      );
      final bool isGoalSavings = mappedCategory == 'goal_savings';
      final String note =
          'raw_category: $rawCategoryLabel'
          '${rawNote.isNotEmpty ? ' | $rawNote' : ''}';
      expenseEntries.add(<String, Object?>{
        'id': uuid,
        'account_id': accountId,
        'category_id': categoryIds[mappedCategory],
        'goal_id': isGoalSavings && goalsJson.isNotEmpty ? singleGoalId : null,
        'merchant': merchant.isEmpty ? 'Unknown' : merchant,
        'amount': amountCents,
        'spent_at': utcIso,
        'note': note,
      });
    }
  }

  incomeEntries.sort((a, b) {
    final int cmp = (a['received_at']! as String).compareTo(
      b['received_at']! as String,
    );
    return cmp != 0 ? cmp : (a['id']! as String).compareTo(b['id']! as String);
  });

  expenseEntries.sort((a, b) {
    final int cmp = (a['spent_at']! as String).compareTo(
      b['spent_at']! as String,
    );
    return cmp != 0 ? cmp : (a['id']! as String).compareTo(b['id']! as String);
  });

  Directory(outputDir).createSync(recursive: true);

  const JsonEncoder encoder = JsonEncoder.withIndent('  ');
  File('$outputDir/categories.json')
      .writeAsStringSync('${encoder.convert(categoriesJson)}\n');
  File('$outputDir/accounts.json')
      .writeAsStringSync('${encoder.convert(accountsJson)}\n');
  File('$outputDir/goals.json')
      .writeAsStringSync('${encoder.convert(goalsJson)}\n');
  File('$outputDir/income_entries.json')
      .writeAsStringSync('${encoder.convert(incomeEntries)}\n');
  File('$outputDir/expense_entries.json')
      .writeAsStringSync('${encoder.convert(expenseEntries)}\n');

  stdout.writeln('Converted CSV -> $outputDir (all rows treated as completed)');
  stdout.writeln('  Total input rows: ${rows.length}');
  stdout.writeln('  income_entries: ${incomeEntries.length}');
  stdout.writeln('  expense_entries: ${expenseEntries.length}');
  stdout.writeln('  Categories: ${categoriesJson.length}');
  stdout.writeln('  Accounts: ${accountsJson.length}');
  stdout.writeln(
    '  Goals: ${goalsJson.length} (target: $goalTargetCents cents)',
  );
  stdout.writeln('  Unmapped categories: $unmappedCategories');
}

String _mapExpenseCategory(
  String rawCategory,
  String rawSubcategory,
  Map<String, int> unmappedCounter,
) {
  final String cat = rawCategory.toLowerCase();
  final String sub = rawSubcategory.toLowerCase();

  if (cat == 'savings' || cat == 'goal_savings' || sub == 'savings') {
    return 'goal_savings';
  }
  if (cat == 'bills') {
    return 'utilities';
  }
  if (cat == 'food') {
    if (sub == 'groceries') {
      return 'grocery';
    }
    if (sub == 'restaurant') {
      return 'food';
    }
    return 'food';
  }
  if (cat == 'transport') {
    return 'transportation';
  }
  if (cat == 'shopping') {
    return 'shopping';
  }

  final String key = rawSubcategory.isEmpty
      ? rawCategory
      : '$rawCategory/$rawSubcategory';
  unmappedCounter[key] = (unmappedCounter[key] ?? 0) + 1;
  return 'shopping';
}

String? _argValue(List<String> args, String flag) {
  for (int i = 0; i < args.length - 1; i++) {
    if (args[i] == flag) {
      return args[i + 1];
    }
  }
  return null;
}

/// Minimal RFC-4180 CSV parser (handles quoted fields and BOM).
List<Map<String, String>> _readCsv(String raw) {
  final String cleaned = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
  final List<List<String>> table = <List<String>>[];
  List<String> currentRow = <String>[];
  final StringBuffer field = StringBuffer();
  bool inQuotes = false;

  for (int i = 0; i < cleaned.length; i++) {
    final String ch = cleaned[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < cleaned.length && cleaned[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(field.toString());
        field.clear();
      } else if (ch == '\r') {
        // Ignore CR; handle on LF.
      } else if (ch == '\n') {
        currentRow.add(field.toString());
        field.clear();
        if (currentRow.any((String cell) => cell.isNotEmpty)) {
          table.add(currentRow);
        }
        currentRow = <String>[];
      } else {
        field.write(ch);
      }
    }
  }
  if (field.isNotEmpty || currentRow.isNotEmpty) {
    currentRow.add(field.toString());
    if (currentRow.any((String cell) => cell.isNotEmpty)) {
      table.add(currentRow);
    }
  }

  if (table.isEmpty) {
    return const <Map<String, String>>[];
  }
  final List<String> headers = table.first;
  final List<Map<String, String>> result = <Map<String, String>>[];
  for (int r = 1; r < table.length; r++) {
    final List<String> cells = table[r];
    final Map<String, String> map = <String, String>{};
    for (int c = 0; c < headers.length; c++) {
      map[headers[c]] = c < cells.length ? cells[c] : '';
    }
    result.add(map);
  }
  return result;
}

/// Deterministic UUID (version-5 formatted) derived via 4 independent 32-bit
/// FNV-1a hashes so re-running the script always yields the exact same IDs.
String _deterministicUuid(String seed) {
  final List<int> bytes = utf8.encode(seed);
  final int h0 = _fnv1a32(bytes, 0x811c9dc5);
  final int h1 = _fnv1a32(bytes, 0x9e3779b9);
  final int h2 = _fnv1a32(bytes, 0x85ebca6b);
  final int h3 = _fnv1a32(bytes, 0xc2b2ae35);

  final List<int> raw = <int>[
    (h0 >> 24) & 0xff,
    (h0 >> 16) & 0xff,
    (h0 >> 8) & 0xff,
    h0 & 0xff,
    (h1 >> 24) & 0xff,
    (h1 >> 16) & 0xff,
    (((h1 >> 8) & 0x0f) | 0x50),
    h1 & 0xff,
    (((h2 >> 24) & 0x3f) | 0x80),
    (h2 >> 16) & 0xff,
    (h2 >> 8) & 0xff,
    h2 & 0xff,
    (h3 >> 24) & 0xff,
    (h3 >> 16) & 0xff,
    (h3 >> 8) & 0xff,
    h3 & 0xff,
  ];
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  final String full = raw.map(hex).join();
  return '${full.substring(0, 8)}-'
      '${full.substring(8, 12)}-'
      '${full.substring(12, 16)}-'
      '${full.substring(16, 20)}-'
      '${full.substring(20, 32)}';
}

int _fnv1a32(List<int> bytes, int basis) {
  int hash = basis;
  for (final int b in bytes) {
    hash ^= b;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}
