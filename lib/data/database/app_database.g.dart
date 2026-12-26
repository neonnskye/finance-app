// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $AccountEntriesTable extends AccountEntries
    with TableInfo<$AccountEntriesTable, AccountEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subtitleMeta = const VerificationMeta(
    'subtitle',
  );
  @override
  late final GeneratedColumn<String> subtitle = GeneratedColumn<String>(
    'subtitle',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<int> color = GeneratedColumn<int>(
    'color',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _balanceMeta = const VerificationMeta(
    'balance',
  );
  @override
  late final GeneratedColumn<double> balance = GeneratedColumn<double>(
    'balance',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _balanceMinorMeta = const VerificationMeta(
    'balanceMinor',
  );
  @override
  late final GeneratedColumn<int> balanceMinor = GeneratedColumn<int>(
    'balance_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _transactionCountMeta = const VerificationMeta(
    'transactionCount',
  );
  @override
  late final GeneratedColumn<int> transactionCount = GeneratedColumn<int>(
    'transaction_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isPrimaryMeta = const VerificationMeta(
    'isPrimary',
  );
  @override
  late final GeneratedColumn<bool> isPrimary = GeneratedColumn<bool>(
    'is_primary',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_primary" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    subtitle,
    color,
    balance,
    balanceMinor,
    currency,
    type,
    transactionCount,
    isPrimary,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('subtitle')) {
      context.handle(
        _subtitleMeta,
        subtitle.isAcceptableOrUnknown(data['subtitle']!, _subtitleMeta),
      );
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    } else if (isInserting) {
      context.missing(_colorMeta);
    }
    if (data.containsKey('balance')) {
      context.handle(
        _balanceMeta,
        balance.isAcceptableOrUnknown(data['balance']!, _balanceMeta),
      );
    } else if (isInserting) {
      context.missing(_balanceMeta);
    }
    if (data.containsKey('balance_minor')) {
      context.handle(
        _balanceMinorMeta,
        balanceMinor.isAcceptableOrUnknown(
          data['balance_minor']!,
          _balanceMinorMeta,
        ),
      );
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('transaction_count')) {
      context.handle(
        _transactionCountMeta,
        transactionCount.isAcceptableOrUnknown(
          data['transaction_count']!,
          _transactionCountMeta,
        ),
      );
    }
    if (data.containsKey('is_primary')) {
      context.handle(
        _isPrimaryMeta,
        isPrimary.isAcceptableOrUnknown(data['is_primary']!, _isPrimaryMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AccountEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      subtitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subtitle'],
      ),
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color'],
      )!,
      balance: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}balance'],
      )!,
      balanceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}balance_minor'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      transactionCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}transaction_count'],
      )!,
      isPrimary: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_primary'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AccountEntriesTable createAlias(String alias) {
    return $AccountEntriesTable(attachedDatabase, alias);
  }
}

class AccountEntry extends DataClass implements Insertable<AccountEntry> {
  final String id;
  final String name;
  final String? subtitle;
  final int color;
  final double balance;
  final int balanceMinor;
  final String currency;
  final String type;
  final int transactionCount;
  final bool isPrimary;
  final int createdAt;
  const AccountEntry({
    required this.id,
    required this.name,
    this.subtitle,
    required this.color,
    required this.balance,
    required this.balanceMinor,
    required this.currency,
    required this.type,
    required this.transactionCount,
    required this.isPrimary,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || subtitle != null) {
      map['subtitle'] = Variable<String>(subtitle);
    }
    map['color'] = Variable<int>(color);
    map['balance'] = Variable<double>(balance);
    map['balance_minor'] = Variable<int>(balanceMinor);
    map['currency'] = Variable<String>(currency);
    map['type'] = Variable<String>(type);
    map['transaction_count'] = Variable<int>(transactionCount);
    map['is_primary'] = Variable<bool>(isPrimary);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AccountEntriesCompanion toCompanion(bool nullToAbsent) {
    return AccountEntriesCompanion(
      id: Value(id),
      name: Value(name),
      subtitle: subtitle == null && nullToAbsent
          ? const Value.absent()
          : Value(subtitle),
      color: Value(color),
      balance: Value(balance),
      balanceMinor: Value(balanceMinor),
      currency: Value(currency),
      type: Value(type),
      transactionCount: Value(transactionCount),
      isPrimary: Value(isPrimary),
      createdAt: Value(createdAt),
    );
  }

  factory AccountEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountEntry(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      subtitle: serializer.fromJson<String?>(json['subtitle']),
      color: serializer.fromJson<int>(json['color']),
      balance: serializer.fromJson<double>(json['balance']),
      balanceMinor: serializer.fromJson<int>(json['balanceMinor']),
      currency: serializer.fromJson<String>(json['currency']),
      type: serializer.fromJson<String>(json['type']),
      transactionCount: serializer.fromJson<int>(json['transactionCount']),
      isPrimary: serializer.fromJson<bool>(json['isPrimary']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'subtitle': serializer.toJson<String?>(subtitle),
      'color': serializer.toJson<int>(color),
      'balance': serializer.toJson<double>(balance),
      'balanceMinor': serializer.toJson<int>(balanceMinor),
      'currency': serializer.toJson<String>(currency),
      'type': serializer.toJson<String>(type),
      'transactionCount': serializer.toJson<int>(transactionCount),
      'isPrimary': serializer.toJson<bool>(isPrimary),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AccountEntry copyWith({
    String? id,
    String? name,
    Value<String?> subtitle = const Value.absent(),
    int? color,
    double? balance,
    int? balanceMinor,
    String? currency,
    String? type,
    int? transactionCount,
    bool? isPrimary,
    int? createdAt,
  }) => AccountEntry(
    id: id ?? this.id,
    name: name ?? this.name,
    subtitle: subtitle.present ? subtitle.value : this.subtitle,
    color: color ?? this.color,
    balance: balance ?? this.balance,
    balanceMinor: balanceMinor ?? this.balanceMinor,
    currency: currency ?? this.currency,
    type: type ?? this.type,
    transactionCount: transactionCount ?? this.transactionCount,
    isPrimary: isPrimary ?? this.isPrimary,
    createdAt: createdAt ?? this.createdAt,
  );
  AccountEntry copyWithCompanion(AccountEntriesCompanion data) {
    return AccountEntry(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      subtitle: data.subtitle.present ? data.subtitle.value : this.subtitle,
      color: data.color.present ? data.color.value : this.color,
      balance: data.balance.present ? data.balance.value : this.balance,
      balanceMinor: data.balanceMinor.present
          ? data.balanceMinor.value
          : this.balanceMinor,
      currency: data.currency.present ? data.currency.value : this.currency,
      type: data.type.present ? data.type.value : this.type,
      transactionCount: data.transactionCount.present
          ? data.transactionCount.value
          : this.transactionCount,
      isPrimary: data.isPrimary.present ? data.isPrimary.value : this.isPrimary,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountEntry(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('subtitle: $subtitle, ')
          ..write('color: $color, ')
          ..write('balance: $balance, ')
          ..write('balanceMinor: $balanceMinor, ')
          ..write('currency: $currency, ')
          ..write('type: $type, ')
          ..write('transactionCount: $transactionCount, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    subtitle,
    color,
    balance,
    balanceMinor,
    currency,
    type,
    transactionCount,
    isPrimary,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountEntry &&
          other.id == this.id &&
          other.name == this.name &&
          other.subtitle == this.subtitle &&
          other.color == this.color &&
          other.balance == this.balance &&
          other.balanceMinor == this.balanceMinor &&
          other.currency == this.currency &&
          other.type == this.type &&
          other.transactionCount == this.transactionCount &&
          other.isPrimary == this.isPrimary &&
          other.createdAt == this.createdAt);
}

class AccountEntriesCompanion extends UpdateCompanion<AccountEntry> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> subtitle;
  final Value<int> color;
  final Value<double> balance;
  final Value<int> balanceMinor;
  final Value<String> currency;
  final Value<String> type;
  final Value<int> transactionCount;
  final Value<bool> isPrimary;
  final Value<int> createdAt;
  final Value<int> rowid;
  const AccountEntriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.subtitle = const Value.absent(),
    this.color = const Value.absent(),
    this.balance = const Value.absent(),
    this.balanceMinor = const Value.absent(),
    this.currency = const Value.absent(),
    this.type = const Value.absent(),
    this.transactionCount = const Value.absent(),
    this.isPrimary = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountEntriesCompanion.insert({
    required String id,
    required String name,
    this.subtitle = const Value.absent(),
    required int color,
    required double balance,
    this.balanceMinor = const Value.absent(),
    required String currency,
    required String type,
    this.transactionCount = const Value.absent(),
    this.isPrimary = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       color = Value(color),
       balance = Value(balance),
       currency = Value(currency),
       type = Value(type),
       createdAt = Value(createdAt);
  static Insertable<AccountEntry> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? subtitle,
    Expression<int>? color,
    Expression<double>? balance,
    Expression<int>? balanceMinor,
    Expression<String>? currency,
    Expression<String>? type,
    Expression<int>? transactionCount,
    Expression<bool>? isPrimary,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (subtitle != null) 'subtitle': subtitle,
      if (color != null) 'color': color,
      if (balance != null) 'balance': balance,
      if (balanceMinor != null) 'balance_minor': balanceMinor,
      if (currency != null) 'currency': currency,
      if (type != null) 'type': type,
      if (transactionCount != null) 'transaction_count': transactionCount,
      if (isPrimary != null) 'is_primary': isPrimary,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? subtitle,
    Value<int>? color,
    Value<double>? balance,
    Value<int>? balanceMinor,
    Value<String>? currency,
    Value<String>? type,
    Value<int>? transactionCount,
    Value<bool>? isPrimary,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return AccountEntriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      color: color ?? this.color,
      balance: balance ?? this.balance,
      balanceMinor: balanceMinor ?? this.balanceMinor,
      currency: currency ?? this.currency,
      type: type ?? this.type,
      transactionCount: transactionCount ?? this.transactionCount,
      isPrimary: isPrimary ?? this.isPrimary,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (subtitle.present) {
      map['subtitle'] = Variable<String>(subtitle.value);
    }
    if (color.present) {
      map['color'] = Variable<int>(color.value);
    }
    if (balance.present) {
      map['balance'] = Variable<double>(balance.value);
    }
    if (balanceMinor.present) {
      map['balance_minor'] = Variable<int>(balanceMinor.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (transactionCount.present) {
      map['transaction_count'] = Variable<int>(transactionCount.value);
    }
    if (isPrimary.present) {
      map['is_primary'] = Variable<bool>(isPrimary.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountEntriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('subtitle: $subtitle, ')
          ..write('color: $color, ')
          ..write('balance: $balance, ')
          ..write('balanceMinor: $balanceMinor, ')
          ..write('currency: $currency, ')
          ..write('type: $type, ')
          ..write('transactionCount: $transactionCount, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SmsSyncSettingEntriesTable extends SmsSyncSettingEntries
    with TableInfo<$SmsSyncSettingEntriesTable, SmsSyncSettingEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SmsSyncSettingEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isEnabledMeta = const VerificationMeta(
    'isEnabled',
  );
  @override
  late final GeneratedColumn<bool> isEnabled = GeneratedColumn<bool>(
    'is_enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _syncModeMeta = const VerificationMeta(
    'syncMode',
  );
  @override
  late final GeneratedColumn<String> syncMode = GeneratedColumn<String>(
    'sync_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('review'),
  );
  static const VerificationMeta _minAutoSyncConfidenceMeta =
      const VerificationMeta('minAutoSyncConfidence');
  @override
  late final GeneratedColumn<double> minAutoSyncConfidence =
      GeneratedColumn<double>(
        'min_auto_sync_confidence',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.85),
      );
  static const VerificationMeta _bocEnabledMeta = const VerificationMeta(
    'bocEnabled',
  );
  @override
  late final GeneratedColumn<bool> bocEnabled = GeneratedColumn<bool>(
    'boc_enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("boc_enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _showPostRecordAlertsMeta =
      const VerificationMeta('showPostRecordAlerts');
  @override
  late final GeneratedColumn<bool> showPostRecordAlerts = GeneratedColumn<bool>(
    'show_post_record_alerts',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_post_record_alerts" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _rawSmsRetentionDaysMeta =
      const VerificationMeta('rawSmsRetentionDays');
  @override
  late final GeneratedColumn<int> rawSmsRetentionDays = GeneratedColumn<int>(
    'raw_sms_retention_days',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(7),
  );
  static const VerificationMeta _lastProcessedAtMeta = const VerificationMeta(
    'lastProcessedAt',
  );
  @override
  late final GeneratedColumn<int> lastProcessedAt = GeneratedColumn<int>(
    'last_processed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    isEnabled,
    syncMode,
    minAutoSyncConfidence,
    bocEnabled,
    showPostRecordAlerts,
    rawSmsRetentionDays,
    lastProcessedAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sms_sync_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SmsSyncSettingEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('is_enabled')) {
      context.handle(
        _isEnabledMeta,
        isEnabled.isAcceptableOrUnknown(data['is_enabled']!, _isEnabledMeta),
      );
    }
    if (data.containsKey('sync_mode')) {
      context.handle(
        _syncModeMeta,
        syncMode.isAcceptableOrUnknown(data['sync_mode']!, _syncModeMeta),
      );
    }
    if (data.containsKey('min_auto_sync_confidence')) {
      context.handle(
        _minAutoSyncConfidenceMeta,
        minAutoSyncConfidence.isAcceptableOrUnknown(
          data['min_auto_sync_confidence']!,
          _minAutoSyncConfidenceMeta,
        ),
      );
    }
    if (data.containsKey('boc_enabled')) {
      context.handle(
        _bocEnabledMeta,
        bocEnabled.isAcceptableOrUnknown(data['boc_enabled']!, _bocEnabledMeta),
      );
    }
    if (data.containsKey('show_post_record_alerts')) {
      context.handle(
        _showPostRecordAlertsMeta,
        showPostRecordAlerts.isAcceptableOrUnknown(
          data['show_post_record_alerts']!,
          _showPostRecordAlertsMeta,
        ),
      );
    }
    if (data.containsKey('raw_sms_retention_days')) {
      context.handle(
        _rawSmsRetentionDaysMeta,
        rawSmsRetentionDays.isAcceptableOrUnknown(
          data['raw_sms_retention_days']!,
          _rawSmsRetentionDaysMeta,
        ),
      );
    }
    if (data.containsKey('last_processed_at')) {
      context.handle(
        _lastProcessedAtMeta,
        lastProcessedAt.isAcceptableOrUnknown(
          data['last_processed_at']!,
          _lastProcessedAtMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SmsSyncSettingEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SmsSyncSettingEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      isEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_enabled'],
      )!,
      syncMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_mode'],
      )!,
      minAutoSyncConfidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}min_auto_sync_confidence'],
      )!,
      bocEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}boc_enabled'],
      )!,
      showPostRecordAlerts: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_post_record_alerts'],
      )!,
      rawSmsRetentionDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}raw_sms_retention_days'],
      )!,
      lastProcessedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_processed_at'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SmsSyncSettingEntriesTable createAlias(String alias) {
    return $SmsSyncSettingEntriesTable(attachedDatabase, alias);
  }
}

class SmsSyncSettingEntry extends DataClass
    implements Insertable<SmsSyncSettingEntry> {
  final String id;
  final bool isEnabled;
  final String syncMode;
  final double minAutoSyncConfidence;
  final bool bocEnabled;
  final bool showPostRecordAlerts;
  final int rawSmsRetentionDays;
  final int? lastProcessedAt;
  final int updatedAt;
  const SmsSyncSettingEntry({
    required this.id,
    required this.isEnabled,
    required this.syncMode,
    required this.minAutoSyncConfidence,
    required this.bocEnabled,
    required this.showPostRecordAlerts,
    required this.rawSmsRetentionDays,
    this.lastProcessedAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['is_enabled'] = Variable<bool>(isEnabled);
    map['sync_mode'] = Variable<String>(syncMode);
    map['min_auto_sync_confidence'] = Variable<double>(minAutoSyncConfidence);
    map['boc_enabled'] = Variable<bool>(bocEnabled);
    map['show_post_record_alerts'] = Variable<bool>(showPostRecordAlerts);
    map['raw_sms_retention_days'] = Variable<int>(rawSmsRetentionDays);
    if (!nullToAbsent || lastProcessedAt != null) {
      map['last_processed_at'] = Variable<int>(lastProcessedAt);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  SmsSyncSettingEntriesCompanion toCompanion(bool nullToAbsent) {
    return SmsSyncSettingEntriesCompanion(
      id: Value(id),
      isEnabled: Value(isEnabled),
      syncMode: Value(syncMode),
      minAutoSyncConfidence: Value(minAutoSyncConfidence),
      bocEnabled: Value(bocEnabled),
      showPostRecordAlerts: Value(showPostRecordAlerts),
      rawSmsRetentionDays: Value(rawSmsRetentionDays),
      lastProcessedAt: lastProcessedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastProcessedAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory SmsSyncSettingEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SmsSyncSettingEntry(
      id: serializer.fromJson<String>(json['id']),
      isEnabled: serializer.fromJson<bool>(json['isEnabled']),
      syncMode: serializer.fromJson<String>(json['syncMode']),
      minAutoSyncConfidence: serializer.fromJson<double>(
        json['minAutoSyncConfidence'],
      ),
      bocEnabled: serializer.fromJson<bool>(json['bocEnabled']),
      showPostRecordAlerts: serializer.fromJson<bool>(
        json['showPostRecordAlerts'],
      ),
      rawSmsRetentionDays: serializer.fromJson<int>(
        json['rawSmsRetentionDays'],
      ),
      lastProcessedAt: serializer.fromJson<int?>(json['lastProcessedAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'isEnabled': serializer.toJson<bool>(isEnabled),
      'syncMode': serializer.toJson<String>(syncMode),
      'minAutoSyncConfidence': serializer.toJson<double>(minAutoSyncConfidence),
      'bocEnabled': serializer.toJson<bool>(bocEnabled),
      'showPostRecordAlerts': serializer.toJson<bool>(showPostRecordAlerts),
      'rawSmsRetentionDays': serializer.toJson<int>(rawSmsRetentionDays),
      'lastProcessedAt': serializer.toJson<int?>(lastProcessedAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  SmsSyncSettingEntry copyWith({
    String? id,
    bool? isEnabled,
    String? syncMode,
    double? minAutoSyncConfidence,
    bool? bocEnabled,
    bool? showPostRecordAlerts,
    int? rawSmsRetentionDays,
    Value<int?> lastProcessedAt = const Value.absent(),
    int? updatedAt,
  }) => SmsSyncSettingEntry(
    id: id ?? this.id,
    isEnabled: isEnabled ?? this.isEnabled,
    syncMode: syncMode ?? this.syncMode,
    minAutoSyncConfidence: minAutoSyncConfidence ?? this.minAutoSyncConfidence,
    bocEnabled: bocEnabled ?? this.bocEnabled,
    showPostRecordAlerts: showPostRecordAlerts ?? this.showPostRecordAlerts,
    rawSmsRetentionDays: rawSmsRetentionDays ?? this.rawSmsRetentionDays,
    lastProcessedAt: lastProcessedAt.present
        ? lastProcessedAt.value
        : this.lastProcessedAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SmsSyncSettingEntry copyWithCompanion(SmsSyncSettingEntriesCompanion data) {
    return SmsSyncSettingEntry(
      id: data.id.present ? data.id.value : this.id,
      isEnabled: data.isEnabled.present ? data.isEnabled.value : this.isEnabled,
      syncMode: data.syncMode.present ? data.syncMode.value : this.syncMode,
      minAutoSyncConfidence: data.minAutoSyncConfidence.present
          ? data.minAutoSyncConfidence.value
          : this.minAutoSyncConfidence,
      bocEnabled: data.bocEnabled.present
          ? data.bocEnabled.value
          : this.bocEnabled,
      showPostRecordAlerts: data.showPostRecordAlerts.present
          ? data.showPostRecordAlerts.value
          : this.showPostRecordAlerts,
      rawSmsRetentionDays: data.rawSmsRetentionDays.present
          ? data.rawSmsRetentionDays.value
          : this.rawSmsRetentionDays,
      lastProcessedAt: data.lastProcessedAt.present
          ? data.lastProcessedAt.value
          : this.lastProcessedAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SmsSyncSettingEntry(')
          ..write('id: $id, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('syncMode: $syncMode, ')
          ..write('minAutoSyncConfidence: $minAutoSyncConfidence, ')
          ..write('bocEnabled: $bocEnabled, ')
          ..write('showPostRecordAlerts: $showPostRecordAlerts, ')
          ..write('rawSmsRetentionDays: $rawSmsRetentionDays, ')
          ..write('lastProcessedAt: $lastProcessedAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    isEnabled,
    syncMode,
    minAutoSyncConfidence,
    bocEnabled,
    showPostRecordAlerts,
    rawSmsRetentionDays,
    lastProcessedAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SmsSyncSettingEntry &&
          other.id == this.id &&
          other.isEnabled == this.isEnabled &&
          other.syncMode == this.syncMode &&
          other.minAutoSyncConfidence == this.minAutoSyncConfidence &&
          other.bocEnabled == this.bocEnabled &&
          other.showPostRecordAlerts == this.showPostRecordAlerts &&
          other.rawSmsRetentionDays == this.rawSmsRetentionDays &&
          other.lastProcessedAt == this.lastProcessedAt &&
          other.updatedAt == this.updatedAt);
}

class SmsSyncSettingEntriesCompanion
    extends UpdateCompanion<SmsSyncSettingEntry> {
  final Value<String> id;
  final Value<bool> isEnabled;
  final Value<String> syncMode;
  final Value<double> minAutoSyncConfidence;
  final Value<bool> bocEnabled;
  final Value<bool> showPostRecordAlerts;
  final Value<int> rawSmsRetentionDays;
  final Value<int?> lastProcessedAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const SmsSyncSettingEntriesCompanion({
    this.id = const Value.absent(),
    this.isEnabled = const Value.absent(),
    this.syncMode = const Value.absent(),
    this.minAutoSyncConfidence = const Value.absent(),
    this.bocEnabled = const Value.absent(),
    this.showPostRecordAlerts = const Value.absent(),
    this.rawSmsRetentionDays = const Value.absent(),
    this.lastProcessedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SmsSyncSettingEntriesCompanion.insert({
    required String id,
    this.isEnabled = const Value.absent(),
    this.syncMode = const Value.absent(),
    this.minAutoSyncConfidence = const Value.absent(),
    this.bocEnabled = const Value.absent(),
    this.showPostRecordAlerts = const Value.absent(),
    this.rawSmsRetentionDays = const Value.absent(),
    this.lastProcessedAt = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       updatedAt = Value(updatedAt);
  static Insertable<SmsSyncSettingEntry> custom({
    Expression<String>? id,
    Expression<bool>? isEnabled,
    Expression<String>? syncMode,
    Expression<double>? minAutoSyncConfidence,
    Expression<bool>? bocEnabled,
    Expression<bool>? showPostRecordAlerts,
    Expression<int>? rawSmsRetentionDays,
    Expression<int>? lastProcessedAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (isEnabled != null) 'is_enabled': isEnabled,
      if (syncMode != null) 'sync_mode': syncMode,
      if (minAutoSyncConfidence != null)
        'min_auto_sync_confidence': minAutoSyncConfidence,
      if (bocEnabled != null) 'boc_enabled': bocEnabled,
      if (showPostRecordAlerts != null)
        'show_post_record_alerts': showPostRecordAlerts,
      if (rawSmsRetentionDays != null)
        'raw_sms_retention_days': rawSmsRetentionDays,
      if (lastProcessedAt != null) 'last_processed_at': lastProcessedAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SmsSyncSettingEntriesCompanion copyWith({
    Value<String>? id,
    Value<bool>? isEnabled,
    Value<String>? syncMode,
    Value<double>? minAutoSyncConfidence,
    Value<bool>? bocEnabled,
    Value<bool>? showPostRecordAlerts,
    Value<int>? rawSmsRetentionDays,
    Value<int?>? lastProcessedAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return SmsSyncSettingEntriesCompanion(
      id: id ?? this.id,
      isEnabled: isEnabled ?? this.isEnabled,
      syncMode: syncMode ?? this.syncMode,
      minAutoSyncConfidence:
          minAutoSyncConfidence ?? this.minAutoSyncConfidence,
      bocEnabled: bocEnabled ?? this.bocEnabled,
      showPostRecordAlerts: showPostRecordAlerts ?? this.showPostRecordAlerts,
      rawSmsRetentionDays: rawSmsRetentionDays ?? this.rawSmsRetentionDays,
      lastProcessedAt: lastProcessedAt ?? this.lastProcessedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (isEnabled.present) {
      map['is_enabled'] = Variable<bool>(isEnabled.value);
    }
    if (syncMode.present) {
      map['sync_mode'] = Variable<String>(syncMode.value);
    }
    if (minAutoSyncConfidence.present) {
      map['min_auto_sync_confidence'] = Variable<double>(
        minAutoSyncConfidence.value,
      );
    }
    if (bocEnabled.present) {
      map['boc_enabled'] = Variable<bool>(bocEnabled.value);
    }
    if (showPostRecordAlerts.present) {
      map['show_post_record_alerts'] = Variable<bool>(
        showPostRecordAlerts.value,
      );
    }
    if (rawSmsRetentionDays.present) {
      map['raw_sms_retention_days'] = Variable<int>(rawSmsRetentionDays.value);
    }
    if (lastProcessedAt.present) {
      map['last_processed_at'] = Variable<int>(lastProcessedAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SmsSyncSettingEntriesCompanion(')
          ..write('id: $id, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('syncMode: $syncMode, ')
          ..write('minAutoSyncConfidence: $minAutoSyncConfidence, ')
          ..write('bocEnabled: $bocEnabled, ')
          ..write('showPostRecordAlerts: $showPostRecordAlerts, ')
          ..write('rawSmsRetentionDays: $rawSmsRetentionDays, ')
          ..write('lastProcessedAt: $lastProcessedAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SmsAccountMappingsTable extends SmsAccountMappings
    with TableInfo<$SmsAccountMappingsTable, SmsAccountMappingEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SmsAccountMappingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bankFormatMeta = const VerificationMeta(
    'bankFormat',
  );
  @override
  late final GeneratedColumn<String> bankFormat = GeneratedColumn<String>(
    'bank_format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountReferenceNormalizedMeta =
      const VerificationMeta('accountReferenceNormalized');
  @override
  late final GeneratedColumn<String> accountReferenceNormalized =
      GeneratedColumn<String>(
        'account_reference_normalized',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_entries (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _targetAccountTypeMeta = const VerificationMeta(
    'targetAccountType',
  );
  @override
  late final GeneratedColumn<String> targetAccountType =
      GeneratedColumn<String>(
        'target_account_type',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _allowAutoSyncMeta = const VerificationMeta(
    'allowAutoSync',
  );
  @override
  late final GeneratedColumn<bool> allowAutoSync = GeneratedColumn<bool>(
    'allow_auto_sync',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_auto_sync" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bankFormat,
    accountReferenceNormalized,
    accountId,
    targetAccountType,
    allowAutoSync,
    isActive,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sms_account_mappings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SmsAccountMappingEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('bank_format')) {
      context.handle(
        _bankFormatMeta,
        bankFormat.isAcceptableOrUnknown(data['bank_format']!, _bankFormatMeta),
      );
    } else if (isInserting) {
      context.missing(_bankFormatMeta);
    }
    if (data.containsKey('account_reference_normalized')) {
      context.handle(
        _accountReferenceNormalizedMeta,
        accountReferenceNormalized.isAcceptableOrUnknown(
          data['account_reference_normalized']!,
          _accountReferenceNormalizedMeta,
        ),
      );
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('target_account_type')) {
      context.handle(
        _targetAccountTypeMeta,
        targetAccountType.isAcceptableOrUnknown(
          data['target_account_type']!,
          _targetAccountTypeMeta,
        ),
      );
    }
    if (data.containsKey('allow_auto_sync')) {
      context.handle(
        _allowAutoSyncMeta,
        allowAutoSync.isAcceptableOrUnknown(
          data['allow_auto_sync']!,
          _allowAutoSyncMeta,
        ),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {bankFormat, accountReferenceNormalized},
  ];
  @override
  SmsAccountMappingEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SmsAccountMappingEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bankFormat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_format'],
      )!,
      accountReferenceNormalized: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_reference_normalized'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      targetAccountType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_account_type'],
      ),
      allowAutoSync: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_auto_sync'],
      )!,
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $SmsAccountMappingsTable createAlias(String alias) {
    return $SmsAccountMappingsTable(attachedDatabase, alias);
  }
}

class SmsAccountMappingEntry extends DataClass
    implements Insertable<SmsAccountMappingEntry> {
  final String id;
  final String bankFormat;
  final String accountReferenceNormalized;
  final String? accountId;
  final String? targetAccountType;
  final bool allowAutoSync;
  final bool isActive;
  final int createdAt;
  const SmsAccountMappingEntry({
    required this.id,
    required this.bankFormat,
    required this.accountReferenceNormalized,
    this.accountId,
    this.targetAccountType,
    required this.allowAutoSync,
    required this.isActive,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['bank_format'] = Variable<String>(bankFormat);
    map['account_reference_normalized'] = Variable<String>(
      accountReferenceNormalized,
    );
    if (!nullToAbsent || accountId != null) {
      map['account_id'] = Variable<String>(accountId);
    }
    if (!nullToAbsent || targetAccountType != null) {
      map['target_account_type'] = Variable<String>(targetAccountType);
    }
    map['allow_auto_sync'] = Variable<bool>(allowAutoSync);
    map['is_active'] = Variable<bool>(isActive);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  SmsAccountMappingsCompanion toCompanion(bool nullToAbsent) {
    return SmsAccountMappingsCompanion(
      id: Value(id),
      bankFormat: Value(bankFormat),
      accountReferenceNormalized: Value(accountReferenceNormalized),
      accountId: accountId == null && nullToAbsent
          ? const Value.absent()
          : Value(accountId),
      targetAccountType: targetAccountType == null && nullToAbsent
          ? const Value.absent()
          : Value(targetAccountType),
      allowAutoSync: Value(allowAutoSync),
      isActive: Value(isActive),
      createdAt: Value(createdAt),
    );
  }

  factory SmsAccountMappingEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SmsAccountMappingEntry(
      id: serializer.fromJson<String>(json['id']),
      bankFormat: serializer.fromJson<String>(json['bankFormat']),
      accountReferenceNormalized: serializer.fromJson<String>(
        json['accountReferenceNormalized'],
      ),
      accountId: serializer.fromJson<String?>(json['accountId']),
      targetAccountType: serializer.fromJson<String?>(
        json['targetAccountType'],
      ),
      allowAutoSync: serializer.fromJson<bool>(json['allowAutoSync']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bankFormat': serializer.toJson<String>(bankFormat),
      'accountReferenceNormalized': serializer.toJson<String>(
        accountReferenceNormalized,
      ),
      'accountId': serializer.toJson<String?>(accountId),
      'targetAccountType': serializer.toJson<String?>(targetAccountType),
      'allowAutoSync': serializer.toJson<bool>(allowAutoSync),
      'isActive': serializer.toJson<bool>(isActive),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  SmsAccountMappingEntry copyWith({
    String? id,
    String? bankFormat,
    String? accountReferenceNormalized,
    Value<String?> accountId = const Value.absent(),
    Value<String?> targetAccountType = const Value.absent(),
    bool? allowAutoSync,
    bool? isActive,
    int? createdAt,
  }) => SmsAccountMappingEntry(
    id: id ?? this.id,
    bankFormat: bankFormat ?? this.bankFormat,
    accountReferenceNormalized:
        accountReferenceNormalized ?? this.accountReferenceNormalized,
    accountId: accountId.present ? accountId.value : this.accountId,
    targetAccountType: targetAccountType.present
        ? targetAccountType.value
        : this.targetAccountType,
    allowAutoSync: allowAutoSync ?? this.allowAutoSync,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt ?? this.createdAt,
  );
  SmsAccountMappingEntry copyWithCompanion(SmsAccountMappingsCompanion data) {
    return SmsAccountMappingEntry(
      id: data.id.present ? data.id.value : this.id,
      bankFormat: data.bankFormat.present
          ? data.bankFormat.value
          : this.bankFormat,
      accountReferenceNormalized: data.accountReferenceNormalized.present
          ? data.accountReferenceNormalized.value
          : this.accountReferenceNormalized,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      targetAccountType: data.targetAccountType.present
          ? data.targetAccountType.value
          : this.targetAccountType,
      allowAutoSync: data.allowAutoSync.present
          ? data.allowAutoSync.value
          : this.allowAutoSync,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SmsAccountMappingEntry(')
          ..write('id: $id, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('accountReferenceNormalized: $accountReferenceNormalized, ')
          ..write('accountId: $accountId, ')
          ..write('targetAccountType: $targetAccountType, ')
          ..write('allowAutoSync: $allowAutoSync, ')
          ..write('isActive: $isActive, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    bankFormat,
    accountReferenceNormalized,
    accountId,
    targetAccountType,
    allowAutoSync,
    isActive,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SmsAccountMappingEntry &&
          other.id == this.id &&
          other.bankFormat == this.bankFormat &&
          other.accountReferenceNormalized == this.accountReferenceNormalized &&
          other.accountId == this.accountId &&
          other.targetAccountType == this.targetAccountType &&
          other.allowAutoSync == this.allowAutoSync &&
          other.isActive == this.isActive &&
          other.createdAt == this.createdAt);
}

class SmsAccountMappingsCompanion
    extends UpdateCompanion<SmsAccountMappingEntry> {
  final Value<String> id;
  final Value<String> bankFormat;
  final Value<String> accountReferenceNormalized;
  final Value<String?> accountId;
  final Value<String?> targetAccountType;
  final Value<bool> allowAutoSync;
  final Value<bool> isActive;
  final Value<int> createdAt;
  final Value<int> rowid;
  const SmsAccountMappingsCompanion({
    this.id = const Value.absent(),
    this.bankFormat = const Value.absent(),
    this.accountReferenceNormalized = const Value.absent(),
    this.accountId = const Value.absent(),
    this.targetAccountType = const Value.absent(),
    this.allowAutoSync = const Value.absent(),
    this.isActive = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SmsAccountMappingsCompanion.insert({
    required String id,
    required String bankFormat,
    this.accountReferenceNormalized = const Value.absent(),
    this.accountId = const Value.absent(),
    this.targetAccountType = const Value.absent(),
    this.allowAutoSync = const Value.absent(),
    this.isActive = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bankFormat = Value(bankFormat),
       createdAt = Value(createdAt);
  static Insertable<SmsAccountMappingEntry> custom({
    Expression<String>? id,
    Expression<String>? bankFormat,
    Expression<String>? accountReferenceNormalized,
    Expression<String>? accountId,
    Expression<String>? targetAccountType,
    Expression<bool>? allowAutoSync,
    Expression<bool>? isActive,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bankFormat != null) 'bank_format': bankFormat,
      if (accountReferenceNormalized != null)
        'account_reference_normalized': accountReferenceNormalized,
      if (accountId != null) 'account_id': accountId,
      if (targetAccountType != null) 'target_account_type': targetAccountType,
      if (allowAutoSync != null) 'allow_auto_sync': allowAutoSync,
      if (isActive != null) 'is_active': isActive,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SmsAccountMappingsCompanion copyWith({
    Value<String>? id,
    Value<String>? bankFormat,
    Value<String>? accountReferenceNormalized,
    Value<String?>? accountId,
    Value<String?>? targetAccountType,
    Value<bool>? allowAutoSync,
    Value<bool>? isActive,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return SmsAccountMappingsCompanion(
      id: id ?? this.id,
      bankFormat: bankFormat ?? this.bankFormat,
      accountReferenceNormalized:
          accountReferenceNormalized ?? this.accountReferenceNormalized,
      accountId: accountId ?? this.accountId,
      targetAccountType: targetAccountType ?? this.targetAccountType,
      allowAutoSync: allowAutoSync ?? this.allowAutoSync,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (bankFormat.present) {
      map['bank_format'] = Variable<String>(bankFormat.value);
    }
    if (accountReferenceNormalized.present) {
      map['account_reference_normalized'] = Variable<String>(
        accountReferenceNormalized.value,
      );
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (targetAccountType.present) {
      map['target_account_type'] = Variable<String>(targetAccountType.value);
    }
    if (allowAutoSync.present) {
      map['allow_auto_sync'] = Variable<bool>(allowAutoSync.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SmsAccountMappingsCompanion(')
          ..write('id: $id, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('accountReferenceNormalized: $accountReferenceNormalized, ')
          ..write('accountId: $accountId, ')
          ..write('targetAccountType: $targetAccountType, ')
          ..write('allowAutoSync: $allowAutoSync, ')
          ..write('isActive: $isActive, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PendingSmsTransactionsTable extends PendingSmsTransactions
    with TableInfo<$PendingSmsTransactionsTable, PendingSmsTransactionEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PendingSmsTransactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _exactFingerprintMeta = const VerificationMeta(
    'exactFingerprint',
  );
  @override
  late final GeneratedColumn<String> exactFingerprint = GeneratedColumn<String>(
    'exact_fingerprint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _notificationKeyMeta = const VerificationMeta(
    'notificationKey',
  );
  @override
  late final GeneratedColumn<String> notificationKey = GeneratedColumn<String>(
    'notification_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _senderMeta = const VerificationMeta('sender');
  @override
  late final GeneratedColumn<String> sender = GeneratedColumn<String>(
    'sender',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bankFormatMeta = const VerificationMeta(
    'bankFormat',
  );
  @override
  late final GeneratedColumn<String> bankFormat = GeneratedColumn<String>(
    'bank_format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bankNameMeta = const VerificationMeta(
    'bankName',
  );
  @override
  late final GeneratedColumn<String> bankName = GeneratedColumn<String>(
    'bank_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _transactionTypeMeta = const VerificationMeta(
    'transactionType',
  );
  @override
  late final GeneratedColumn<String> transactionType = GeneratedColumn<String>(
    'transaction_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountReferenceMeta = const VerificationMeta(
    'accountReference',
  );
  @override
  late final GeneratedColumn<String> accountReference = GeneratedColumn<String>(
    'account_reference',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _availableBalanceMinorMeta =
      const VerificationMeta('availableBalanceMinor');
  @override
  late final GeneratedColumn<int> availableBalanceMinor = GeneratedColumn<int>(
    'available_balance_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rawSmsMeta = const VerificationMeta('rawSms');
  @override
  late final GeneratedColumn<String> rawSms = GeneratedColumn<String>(
    'raw_sms',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _confidenceMeta = const VerificationMeta(
    'confidence',
  );
  @override
  late final GeneratedColumn<double> confidence = GeneratedColumn<double>(
    'confidence',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _validationErrorsJsonMeta =
      const VerificationMeta('validationErrorsJson');
  @override
  late final GeneratedColumn<String> validationErrorsJson =
      GeneratedColumn<String>(
        'validation_errors_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _validationWarningsJsonMeta =
      const VerificationMeta('validationWarningsJson');
  @override
  late final GeneratedColumn<String> validationWarningsJson =
      GeneratedColumn<String>(
        'validation_warnings_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _matchedAccountIdMeta = const VerificationMeta(
    'matchedAccountId',
  );
  @override
  late final GeneratedColumn<String> matchedAccountId = GeneratedColumn<String>(
    'matched_account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_entries (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _matchConfidenceMeta = const VerificationMeta(
    'matchConfidence',
  );
  @override
  late final GeneratedColumn<String> matchConfidence = GeneratedColumn<String>(
    'match_confidence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isPossibleDuplicateMeta =
      const VerificationMeta('isPossibleDuplicate');
  @override
  late final GeneratedColumn<bool> isPossibleDuplicate = GeneratedColumn<bool>(
    'is_possible_duplicate',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_possible_duplicate" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _possibleDuplicateOfIdMeta =
      const VerificationMeta('possibleDuplicateOfId');
  @override
  late final GeneratedColumn<String> possibleDuplicateOfId =
      GeneratedColumn<String>(
        'possible_duplicate_of_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _parsingSourceMeta = const VerificationMeta(
    'parsingSource',
  );
  @override
  late final GeneratedColumn<String> parsingSource = GeneratedColumn<String>(
    'parsing_source',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  @override
  late final GeneratedColumn<String> templateId = GeneratedColumn<String>(
    'template_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateVersionMeta = const VerificationMeta(
    'templateVersion',
  );
  @override
  late final GeneratedColumn<int> templateVersion = GeneratedColumn<int>(
    'template_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notificationReceivedAtMeta =
      const VerificationMeta('notificationReceivedAt');
  @override
  late final GeneratedColumn<int> notificationReceivedAt = GeneratedColumn<int>(
    'notification_received_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resolvedAtMeta = const VerificationMeta(
    'resolvedAt',
  );
  @override
  late final GeneratedColumn<int> resolvedAt = GeneratedColumn<int>(
    'resolved_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    exactFingerprint,
    notificationKey,
    sender,
    bankFormat,
    bankName,
    transactionType,
    amountMinor,
    currency,
    accountReference,
    availableBalanceMinor,
    description,
    occurredAt,
    rawSms,
    confidence,
    validationErrorsJson,
    validationWarningsJson,
    matchedAccountId,
    matchConfidence,
    isPossibleDuplicate,
    possibleDuplicateOfId,
    status,
    parsingSource,
    templateId,
    templateVersion,
    notificationReceivedAt,
    createdAt,
    resolvedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pending_sms_transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<PendingSmsTransactionEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('exact_fingerprint')) {
      context.handle(
        _exactFingerprintMeta,
        exactFingerprint.isAcceptableOrUnknown(
          data['exact_fingerprint']!,
          _exactFingerprintMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_exactFingerprintMeta);
    }
    if (data.containsKey('notification_key')) {
      context.handle(
        _notificationKeyMeta,
        notificationKey.isAcceptableOrUnknown(
          data['notification_key']!,
          _notificationKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_notificationKeyMeta);
    }
    if (data.containsKey('sender')) {
      context.handle(
        _senderMeta,
        sender.isAcceptableOrUnknown(data['sender']!, _senderMeta),
      );
    } else if (isInserting) {
      context.missing(_senderMeta);
    }
    if (data.containsKey('bank_format')) {
      context.handle(
        _bankFormatMeta,
        bankFormat.isAcceptableOrUnknown(data['bank_format']!, _bankFormatMeta),
      );
    } else if (isInserting) {
      context.missing(_bankFormatMeta);
    }
    if (data.containsKey('bank_name')) {
      context.handle(
        _bankNameMeta,
        bankName.isAcceptableOrUnknown(data['bank_name']!, _bankNameMeta),
      );
    } else if (isInserting) {
      context.missing(_bankNameMeta);
    }
    if (data.containsKey('transaction_type')) {
      context.handle(
        _transactionTypeMeta,
        transactionType.isAcceptableOrUnknown(
          data['transaction_type']!,
          _transactionTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_transactionTypeMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('account_reference')) {
      context.handle(
        _accountReferenceMeta,
        accountReference.isAcceptableOrUnknown(
          data['account_reference']!,
          _accountReferenceMeta,
        ),
      );
    }
    if (data.containsKey('available_balance_minor')) {
      context.handle(
        _availableBalanceMinorMeta,
        availableBalanceMinor.isAcceptableOrUnknown(
          data['available_balance_minor']!,
          _availableBalanceMinorMeta,
        ),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_descriptionMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('raw_sms')) {
      context.handle(
        _rawSmsMeta,
        rawSms.isAcceptableOrUnknown(data['raw_sms']!, _rawSmsMeta),
      );
    }
    if (data.containsKey('confidence')) {
      context.handle(
        _confidenceMeta,
        confidence.isAcceptableOrUnknown(data['confidence']!, _confidenceMeta),
      );
    } else if (isInserting) {
      context.missing(_confidenceMeta);
    }
    if (data.containsKey('validation_errors_json')) {
      context.handle(
        _validationErrorsJsonMeta,
        validationErrorsJson.isAcceptableOrUnknown(
          data['validation_errors_json']!,
          _validationErrorsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_validationErrorsJsonMeta);
    }
    if (data.containsKey('validation_warnings_json')) {
      context.handle(
        _validationWarningsJsonMeta,
        validationWarningsJson.isAcceptableOrUnknown(
          data['validation_warnings_json']!,
          _validationWarningsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_validationWarningsJsonMeta);
    }
    if (data.containsKey('matched_account_id')) {
      context.handle(
        _matchedAccountIdMeta,
        matchedAccountId.isAcceptableOrUnknown(
          data['matched_account_id']!,
          _matchedAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('match_confidence')) {
      context.handle(
        _matchConfidenceMeta,
        matchConfidence.isAcceptableOrUnknown(
          data['match_confidence']!,
          _matchConfidenceMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_matchConfidenceMeta);
    }
    if (data.containsKey('is_possible_duplicate')) {
      context.handle(
        _isPossibleDuplicateMeta,
        isPossibleDuplicate.isAcceptableOrUnknown(
          data['is_possible_duplicate']!,
          _isPossibleDuplicateMeta,
        ),
      );
    }
    if (data.containsKey('possible_duplicate_of_id')) {
      context.handle(
        _possibleDuplicateOfIdMeta,
        possibleDuplicateOfId.isAcceptableOrUnknown(
          data['possible_duplicate_of_id']!,
          _possibleDuplicateOfIdMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('parsing_source')) {
      context.handle(
        _parsingSourceMeta,
        parsingSource.isAcceptableOrUnknown(
          data['parsing_source']!,
          _parsingSourceMeta,
        ),
      );
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    }
    if (data.containsKey('template_version')) {
      context.handle(
        _templateVersionMeta,
        templateVersion.isAcceptableOrUnknown(
          data['template_version']!,
          _templateVersionMeta,
        ),
      );
    }
    if (data.containsKey('notification_received_at')) {
      context.handle(
        _notificationReceivedAtMeta,
        notificationReceivedAt.isAcceptableOrUnknown(
          data['notification_received_at']!,
          _notificationReceivedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('resolved_at')) {
      context.handle(
        _resolvedAtMeta,
        resolvedAt.isAcceptableOrUnknown(data['resolved_at']!, _resolvedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PendingSmsTransactionEntry map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PendingSmsTransactionEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      exactFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exact_fingerprint'],
      )!,
      notificationKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notification_key'],
      )!,
      sender: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sender'],
      )!,
      bankFormat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_format'],
      )!,
      bankName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_name'],
      )!,
      transactionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transaction_type'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      accountReference: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_reference'],
      ),
      availableBalanceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}available_balance_minor'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      rawSms: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}raw_sms'],
      ),
      confidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}confidence'],
      )!,
      validationErrorsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}validation_errors_json'],
      )!,
      validationWarningsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}validation_warnings_json'],
      )!,
      matchedAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}matched_account_id'],
      ),
      matchConfidence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}match_confidence'],
      )!,
      isPossibleDuplicate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_possible_duplicate'],
      )!,
      possibleDuplicateOfId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}possible_duplicate_of_id'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      parsingSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parsing_source'],
      ),
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_id'],
      ),
      templateVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}template_version'],
      ),
      notificationReceivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}notification_received_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      resolvedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}resolved_at'],
      ),
    );
  }

  @override
  $PendingSmsTransactionsTable createAlias(String alias) {
    return $PendingSmsTransactionsTable(attachedDatabase, alias);
  }
}

class PendingSmsTransactionEntry extends DataClass
    implements Insertable<PendingSmsTransactionEntry> {
  final String id;
  final String exactFingerprint;
  final String notificationKey;
  final String sender;
  final String bankFormat;
  final String bankName;
  final String transactionType;
  final int amountMinor;
  final String currency;
  final String? accountReference;
  final int? availableBalanceMinor;
  final String description;
  final int occurredAt;
  final String? rawSms;
  final double confidence;
  final String validationErrorsJson;
  final String validationWarningsJson;
  final String? matchedAccountId;
  final String matchConfidence;
  final bool isPossibleDuplicate;
  final String? possibleDuplicateOfId;
  final String status;
  final String? parsingSource;
  final String? templateId;
  final int? templateVersion;
  final int? notificationReceivedAt;
  final int createdAt;
  final int? resolvedAt;
  const PendingSmsTransactionEntry({
    required this.id,
    required this.exactFingerprint,
    required this.notificationKey,
    required this.sender,
    required this.bankFormat,
    required this.bankName,
    required this.transactionType,
    required this.amountMinor,
    required this.currency,
    this.accountReference,
    this.availableBalanceMinor,
    required this.description,
    required this.occurredAt,
    this.rawSms,
    required this.confidence,
    required this.validationErrorsJson,
    required this.validationWarningsJson,
    this.matchedAccountId,
    required this.matchConfidence,
    required this.isPossibleDuplicate,
    this.possibleDuplicateOfId,
    required this.status,
    this.parsingSource,
    this.templateId,
    this.templateVersion,
    this.notificationReceivedAt,
    required this.createdAt,
    this.resolvedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['exact_fingerprint'] = Variable<String>(exactFingerprint);
    map['notification_key'] = Variable<String>(notificationKey);
    map['sender'] = Variable<String>(sender);
    map['bank_format'] = Variable<String>(bankFormat);
    map['bank_name'] = Variable<String>(bankName);
    map['transaction_type'] = Variable<String>(transactionType);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['currency'] = Variable<String>(currency);
    if (!nullToAbsent || accountReference != null) {
      map['account_reference'] = Variable<String>(accountReference);
    }
    if (!nullToAbsent || availableBalanceMinor != null) {
      map['available_balance_minor'] = Variable<int>(availableBalanceMinor);
    }
    map['description'] = Variable<String>(description);
    map['occurred_at'] = Variable<int>(occurredAt);
    if (!nullToAbsent || rawSms != null) {
      map['raw_sms'] = Variable<String>(rawSms);
    }
    map['confidence'] = Variable<double>(confidence);
    map['validation_errors_json'] = Variable<String>(validationErrorsJson);
    map['validation_warnings_json'] = Variable<String>(validationWarningsJson);
    if (!nullToAbsent || matchedAccountId != null) {
      map['matched_account_id'] = Variable<String>(matchedAccountId);
    }
    map['match_confidence'] = Variable<String>(matchConfidence);
    map['is_possible_duplicate'] = Variable<bool>(isPossibleDuplicate);
    if (!nullToAbsent || possibleDuplicateOfId != null) {
      map['possible_duplicate_of_id'] = Variable<String>(possibleDuplicateOfId);
    }
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || parsingSource != null) {
      map['parsing_source'] = Variable<String>(parsingSource);
    }
    if (!nullToAbsent || templateId != null) {
      map['template_id'] = Variable<String>(templateId);
    }
    if (!nullToAbsent || templateVersion != null) {
      map['template_version'] = Variable<int>(templateVersion);
    }
    if (!nullToAbsent || notificationReceivedAt != null) {
      map['notification_received_at'] = Variable<int>(notificationReceivedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    if (!nullToAbsent || resolvedAt != null) {
      map['resolved_at'] = Variable<int>(resolvedAt);
    }
    return map;
  }

  PendingSmsTransactionsCompanion toCompanion(bool nullToAbsent) {
    return PendingSmsTransactionsCompanion(
      id: Value(id),
      exactFingerprint: Value(exactFingerprint),
      notificationKey: Value(notificationKey),
      sender: Value(sender),
      bankFormat: Value(bankFormat),
      bankName: Value(bankName),
      transactionType: Value(transactionType),
      amountMinor: Value(amountMinor),
      currency: Value(currency),
      accountReference: accountReference == null && nullToAbsent
          ? const Value.absent()
          : Value(accountReference),
      availableBalanceMinor: availableBalanceMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(availableBalanceMinor),
      description: Value(description),
      occurredAt: Value(occurredAt),
      rawSms: rawSms == null && nullToAbsent
          ? const Value.absent()
          : Value(rawSms),
      confidence: Value(confidence),
      validationErrorsJson: Value(validationErrorsJson),
      validationWarningsJson: Value(validationWarningsJson),
      matchedAccountId: matchedAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(matchedAccountId),
      matchConfidence: Value(matchConfidence),
      isPossibleDuplicate: Value(isPossibleDuplicate),
      possibleDuplicateOfId: possibleDuplicateOfId == null && nullToAbsent
          ? const Value.absent()
          : Value(possibleDuplicateOfId),
      status: Value(status),
      parsingSource: parsingSource == null && nullToAbsent
          ? const Value.absent()
          : Value(parsingSource),
      templateId: templateId == null && nullToAbsent
          ? const Value.absent()
          : Value(templateId),
      templateVersion: templateVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(templateVersion),
      notificationReceivedAt: notificationReceivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(notificationReceivedAt),
      createdAt: Value(createdAt),
      resolvedAt: resolvedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(resolvedAt),
    );
  }

  factory PendingSmsTransactionEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PendingSmsTransactionEntry(
      id: serializer.fromJson<String>(json['id']),
      exactFingerprint: serializer.fromJson<String>(json['exactFingerprint']),
      notificationKey: serializer.fromJson<String>(json['notificationKey']),
      sender: serializer.fromJson<String>(json['sender']),
      bankFormat: serializer.fromJson<String>(json['bankFormat']),
      bankName: serializer.fromJson<String>(json['bankName']),
      transactionType: serializer.fromJson<String>(json['transactionType']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      currency: serializer.fromJson<String>(json['currency']),
      accountReference: serializer.fromJson<String?>(json['accountReference']),
      availableBalanceMinor: serializer.fromJson<int?>(
        json['availableBalanceMinor'],
      ),
      description: serializer.fromJson<String>(json['description']),
      occurredAt: serializer.fromJson<int>(json['occurredAt']),
      rawSms: serializer.fromJson<String?>(json['rawSms']),
      confidence: serializer.fromJson<double>(json['confidence']),
      validationErrorsJson: serializer.fromJson<String>(
        json['validationErrorsJson'],
      ),
      validationWarningsJson: serializer.fromJson<String>(
        json['validationWarningsJson'],
      ),
      matchedAccountId: serializer.fromJson<String?>(json['matchedAccountId']),
      matchConfidence: serializer.fromJson<String>(json['matchConfidence']),
      isPossibleDuplicate: serializer.fromJson<bool>(
        json['isPossibleDuplicate'],
      ),
      possibleDuplicateOfId: serializer.fromJson<String?>(
        json['possibleDuplicateOfId'],
      ),
      status: serializer.fromJson<String>(json['status']),
      parsingSource: serializer.fromJson<String?>(json['parsingSource']),
      templateId: serializer.fromJson<String?>(json['templateId']),
      templateVersion: serializer.fromJson<int?>(json['templateVersion']),
      notificationReceivedAt: serializer.fromJson<int?>(
        json['notificationReceivedAt'],
      ),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      resolvedAt: serializer.fromJson<int?>(json['resolvedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'exactFingerprint': serializer.toJson<String>(exactFingerprint),
      'notificationKey': serializer.toJson<String>(notificationKey),
      'sender': serializer.toJson<String>(sender),
      'bankFormat': serializer.toJson<String>(bankFormat),
      'bankName': serializer.toJson<String>(bankName),
      'transactionType': serializer.toJson<String>(transactionType),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'currency': serializer.toJson<String>(currency),
      'accountReference': serializer.toJson<String?>(accountReference),
      'availableBalanceMinor': serializer.toJson<int?>(availableBalanceMinor),
      'description': serializer.toJson<String>(description),
      'occurredAt': serializer.toJson<int>(occurredAt),
      'rawSms': serializer.toJson<String?>(rawSms),
      'confidence': serializer.toJson<double>(confidence),
      'validationErrorsJson': serializer.toJson<String>(validationErrorsJson),
      'validationWarningsJson': serializer.toJson<String>(
        validationWarningsJson,
      ),
      'matchedAccountId': serializer.toJson<String?>(matchedAccountId),
      'matchConfidence': serializer.toJson<String>(matchConfidence),
      'isPossibleDuplicate': serializer.toJson<bool>(isPossibleDuplicate),
      'possibleDuplicateOfId': serializer.toJson<String?>(
        possibleDuplicateOfId,
      ),
      'status': serializer.toJson<String>(status),
      'parsingSource': serializer.toJson<String?>(parsingSource),
      'templateId': serializer.toJson<String?>(templateId),
      'templateVersion': serializer.toJson<int?>(templateVersion),
      'notificationReceivedAt': serializer.toJson<int?>(notificationReceivedAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'resolvedAt': serializer.toJson<int?>(resolvedAt),
    };
  }

  PendingSmsTransactionEntry copyWith({
    String? id,
    String? exactFingerprint,
    String? notificationKey,
    String? sender,
    String? bankFormat,
    String? bankName,
    String? transactionType,
    int? amountMinor,
    String? currency,
    Value<String?> accountReference = const Value.absent(),
    Value<int?> availableBalanceMinor = const Value.absent(),
    String? description,
    int? occurredAt,
    Value<String?> rawSms = const Value.absent(),
    double? confidence,
    String? validationErrorsJson,
    String? validationWarningsJson,
    Value<String?> matchedAccountId = const Value.absent(),
    String? matchConfidence,
    bool? isPossibleDuplicate,
    Value<String?> possibleDuplicateOfId = const Value.absent(),
    String? status,
    Value<String?> parsingSource = const Value.absent(),
    Value<String?> templateId = const Value.absent(),
    Value<int?> templateVersion = const Value.absent(),
    Value<int?> notificationReceivedAt = const Value.absent(),
    int? createdAt,
    Value<int?> resolvedAt = const Value.absent(),
  }) => PendingSmsTransactionEntry(
    id: id ?? this.id,
    exactFingerprint: exactFingerprint ?? this.exactFingerprint,
    notificationKey: notificationKey ?? this.notificationKey,
    sender: sender ?? this.sender,
    bankFormat: bankFormat ?? this.bankFormat,
    bankName: bankName ?? this.bankName,
    transactionType: transactionType ?? this.transactionType,
    amountMinor: amountMinor ?? this.amountMinor,
    currency: currency ?? this.currency,
    accountReference: accountReference.present
        ? accountReference.value
        : this.accountReference,
    availableBalanceMinor: availableBalanceMinor.present
        ? availableBalanceMinor.value
        : this.availableBalanceMinor,
    description: description ?? this.description,
    occurredAt: occurredAt ?? this.occurredAt,
    rawSms: rawSms.present ? rawSms.value : this.rawSms,
    confidence: confidence ?? this.confidence,
    validationErrorsJson: validationErrorsJson ?? this.validationErrorsJson,
    validationWarningsJson:
        validationWarningsJson ?? this.validationWarningsJson,
    matchedAccountId: matchedAccountId.present
        ? matchedAccountId.value
        : this.matchedAccountId,
    matchConfidence: matchConfidence ?? this.matchConfidence,
    isPossibleDuplicate: isPossibleDuplicate ?? this.isPossibleDuplicate,
    possibleDuplicateOfId: possibleDuplicateOfId.present
        ? possibleDuplicateOfId.value
        : this.possibleDuplicateOfId,
    status: status ?? this.status,
    parsingSource: parsingSource.present
        ? parsingSource.value
        : this.parsingSource,
    templateId: templateId.present ? templateId.value : this.templateId,
    templateVersion: templateVersion.present
        ? templateVersion.value
        : this.templateVersion,
    notificationReceivedAt: notificationReceivedAt.present
        ? notificationReceivedAt.value
        : this.notificationReceivedAt,
    createdAt: createdAt ?? this.createdAt,
    resolvedAt: resolvedAt.present ? resolvedAt.value : this.resolvedAt,
  );
  PendingSmsTransactionEntry copyWithCompanion(
    PendingSmsTransactionsCompanion data,
  ) {
    return PendingSmsTransactionEntry(
      id: data.id.present ? data.id.value : this.id,
      exactFingerprint: data.exactFingerprint.present
          ? data.exactFingerprint.value
          : this.exactFingerprint,
      notificationKey: data.notificationKey.present
          ? data.notificationKey.value
          : this.notificationKey,
      sender: data.sender.present ? data.sender.value : this.sender,
      bankFormat: data.bankFormat.present
          ? data.bankFormat.value
          : this.bankFormat,
      bankName: data.bankName.present ? data.bankName.value : this.bankName,
      transactionType: data.transactionType.present
          ? data.transactionType.value
          : this.transactionType,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      currency: data.currency.present ? data.currency.value : this.currency,
      accountReference: data.accountReference.present
          ? data.accountReference.value
          : this.accountReference,
      availableBalanceMinor: data.availableBalanceMinor.present
          ? data.availableBalanceMinor.value
          : this.availableBalanceMinor,
      description: data.description.present
          ? data.description.value
          : this.description,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      rawSms: data.rawSms.present ? data.rawSms.value : this.rawSms,
      confidence: data.confidence.present
          ? data.confidence.value
          : this.confidence,
      validationErrorsJson: data.validationErrorsJson.present
          ? data.validationErrorsJson.value
          : this.validationErrorsJson,
      validationWarningsJson: data.validationWarningsJson.present
          ? data.validationWarningsJson.value
          : this.validationWarningsJson,
      matchedAccountId: data.matchedAccountId.present
          ? data.matchedAccountId.value
          : this.matchedAccountId,
      matchConfidence: data.matchConfidence.present
          ? data.matchConfidence.value
          : this.matchConfidence,
      isPossibleDuplicate: data.isPossibleDuplicate.present
          ? data.isPossibleDuplicate.value
          : this.isPossibleDuplicate,
      possibleDuplicateOfId: data.possibleDuplicateOfId.present
          ? data.possibleDuplicateOfId.value
          : this.possibleDuplicateOfId,
      status: data.status.present ? data.status.value : this.status,
      parsingSource: data.parsingSource.present
          ? data.parsingSource.value
          : this.parsingSource,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      templateVersion: data.templateVersion.present
          ? data.templateVersion.value
          : this.templateVersion,
      notificationReceivedAt: data.notificationReceivedAt.present
          ? data.notificationReceivedAt.value
          : this.notificationReceivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      resolvedAt: data.resolvedAt.present
          ? data.resolvedAt.value
          : this.resolvedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PendingSmsTransactionEntry(')
          ..write('id: $id, ')
          ..write('exactFingerprint: $exactFingerprint, ')
          ..write('notificationKey: $notificationKey, ')
          ..write('sender: $sender, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('bankName: $bankName, ')
          ..write('transactionType: $transactionType, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currency: $currency, ')
          ..write('accountReference: $accountReference, ')
          ..write('availableBalanceMinor: $availableBalanceMinor, ')
          ..write('description: $description, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('rawSms: $rawSms, ')
          ..write('confidence: $confidence, ')
          ..write('validationErrorsJson: $validationErrorsJson, ')
          ..write('validationWarningsJson: $validationWarningsJson, ')
          ..write('matchedAccountId: $matchedAccountId, ')
          ..write('matchConfidence: $matchConfidence, ')
          ..write('isPossibleDuplicate: $isPossibleDuplicate, ')
          ..write('possibleDuplicateOfId: $possibleDuplicateOfId, ')
          ..write('status: $status, ')
          ..write('parsingSource: $parsingSource, ')
          ..write('templateId: $templateId, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('notificationReceivedAt: $notificationReceivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('resolvedAt: $resolvedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    exactFingerprint,
    notificationKey,
    sender,
    bankFormat,
    bankName,
    transactionType,
    amountMinor,
    currency,
    accountReference,
    availableBalanceMinor,
    description,
    occurredAt,
    rawSms,
    confidence,
    validationErrorsJson,
    validationWarningsJson,
    matchedAccountId,
    matchConfidence,
    isPossibleDuplicate,
    possibleDuplicateOfId,
    status,
    parsingSource,
    templateId,
    templateVersion,
    notificationReceivedAt,
    createdAt,
    resolvedAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PendingSmsTransactionEntry &&
          other.id == this.id &&
          other.exactFingerprint == this.exactFingerprint &&
          other.notificationKey == this.notificationKey &&
          other.sender == this.sender &&
          other.bankFormat == this.bankFormat &&
          other.bankName == this.bankName &&
          other.transactionType == this.transactionType &&
          other.amountMinor == this.amountMinor &&
          other.currency == this.currency &&
          other.accountReference == this.accountReference &&
          other.availableBalanceMinor == this.availableBalanceMinor &&
          other.description == this.description &&
          other.occurredAt == this.occurredAt &&
          other.rawSms == this.rawSms &&
          other.confidence == this.confidence &&
          other.validationErrorsJson == this.validationErrorsJson &&
          other.validationWarningsJson == this.validationWarningsJson &&
          other.matchedAccountId == this.matchedAccountId &&
          other.matchConfidence == this.matchConfidence &&
          other.isPossibleDuplicate == this.isPossibleDuplicate &&
          other.possibleDuplicateOfId == this.possibleDuplicateOfId &&
          other.status == this.status &&
          other.parsingSource == this.parsingSource &&
          other.templateId == this.templateId &&
          other.templateVersion == this.templateVersion &&
          other.notificationReceivedAt == this.notificationReceivedAt &&
          other.createdAt == this.createdAt &&
          other.resolvedAt == this.resolvedAt);
}

class PendingSmsTransactionsCompanion
    extends UpdateCompanion<PendingSmsTransactionEntry> {
  final Value<String> id;
  final Value<String> exactFingerprint;
  final Value<String> notificationKey;
  final Value<String> sender;
  final Value<String> bankFormat;
  final Value<String> bankName;
  final Value<String> transactionType;
  final Value<int> amountMinor;
  final Value<String> currency;
  final Value<String?> accountReference;
  final Value<int?> availableBalanceMinor;
  final Value<String> description;
  final Value<int> occurredAt;
  final Value<String?> rawSms;
  final Value<double> confidence;
  final Value<String> validationErrorsJson;
  final Value<String> validationWarningsJson;
  final Value<String?> matchedAccountId;
  final Value<String> matchConfidence;
  final Value<bool> isPossibleDuplicate;
  final Value<String?> possibleDuplicateOfId;
  final Value<String> status;
  final Value<String?> parsingSource;
  final Value<String?> templateId;
  final Value<int?> templateVersion;
  final Value<int?> notificationReceivedAt;
  final Value<int> createdAt;
  final Value<int?> resolvedAt;
  final Value<int> rowid;
  const PendingSmsTransactionsCompanion({
    this.id = const Value.absent(),
    this.exactFingerprint = const Value.absent(),
    this.notificationKey = const Value.absent(),
    this.sender = const Value.absent(),
    this.bankFormat = const Value.absent(),
    this.bankName = const Value.absent(),
    this.transactionType = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.currency = const Value.absent(),
    this.accountReference = const Value.absent(),
    this.availableBalanceMinor = const Value.absent(),
    this.description = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.rawSms = const Value.absent(),
    this.confidence = const Value.absent(),
    this.validationErrorsJson = const Value.absent(),
    this.validationWarningsJson = const Value.absent(),
    this.matchedAccountId = const Value.absent(),
    this.matchConfidence = const Value.absent(),
    this.isPossibleDuplicate = const Value.absent(),
    this.possibleDuplicateOfId = const Value.absent(),
    this.status = const Value.absent(),
    this.parsingSource = const Value.absent(),
    this.templateId = const Value.absent(),
    this.templateVersion = const Value.absent(),
    this.notificationReceivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PendingSmsTransactionsCompanion.insert({
    required String id,
    required String exactFingerprint,
    required String notificationKey,
    required String sender,
    required String bankFormat,
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    this.accountReference = const Value.absent(),
    this.availableBalanceMinor = const Value.absent(),
    required String description,
    required int occurredAt,
    this.rawSms = const Value.absent(),
    required double confidence,
    required String validationErrorsJson,
    required String validationWarningsJson,
    this.matchedAccountId = const Value.absent(),
    required String matchConfidence,
    this.isPossibleDuplicate = const Value.absent(),
    this.possibleDuplicateOfId = const Value.absent(),
    this.status = const Value.absent(),
    this.parsingSource = const Value.absent(),
    this.templateId = const Value.absent(),
    this.templateVersion = const Value.absent(),
    this.notificationReceivedAt = const Value.absent(),
    required int createdAt,
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       exactFingerprint = Value(exactFingerprint),
       notificationKey = Value(notificationKey),
       sender = Value(sender),
       bankFormat = Value(bankFormat),
       bankName = Value(bankName),
       transactionType = Value(transactionType),
       amountMinor = Value(amountMinor),
       currency = Value(currency),
       description = Value(description),
       occurredAt = Value(occurredAt),
       confidence = Value(confidence),
       validationErrorsJson = Value(validationErrorsJson),
       validationWarningsJson = Value(validationWarningsJson),
       matchConfidence = Value(matchConfidence),
       createdAt = Value(createdAt);
  static Insertable<PendingSmsTransactionEntry> custom({
    Expression<String>? id,
    Expression<String>? exactFingerprint,
    Expression<String>? notificationKey,
    Expression<String>? sender,
    Expression<String>? bankFormat,
    Expression<String>? bankName,
    Expression<String>? transactionType,
    Expression<int>? amountMinor,
    Expression<String>? currency,
    Expression<String>? accountReference,
    Expression<int>? availableBalanceMinor,
    Expression<String>? description,
    Expression<int>? occurredAt,
    Expression<String>? rawSms,
    Expression<double>? confidence,
    Expression<String>? validationErrorsJson,
    Expression<String>? validationWarningsJson,
    Expression<String>? matchedAccountId,
    Expression<String>? matchConfidence,
    Expression<bool>? isPossibleDuplicate,
    Expression<String>? possibleDuplicateOfId,
    Expression<String>? status,
    Expression<String>? parsingSource,
    Expression<String>? templateId,
    Expression<int>? templateVersion,
    Expression<int>? notificationReceivedAt,
    Expression<int>? createdAt,
    Expression<int>? resolvedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (exactFingerprint != null) 'exact_fingerprint': exactFingerprint,
      if (notificationKey != null) 'notification_key': notificationKey,
      if (sender != null) 'sender': sender,
      if (bankFormat != null) 'bank_format': bankFormat,
      if (bankName != null) 'bank_name': bankName,
      if (transactionType != null) 'transaction_type': transactionType,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (currency != null) 'currency': currency,
      if (accountReference != null) 'account_reference': accountReference,
      if (availableBalanceMinor != null)
        'available_balance_minor': availableBalanceMinor,
      if (description != null) 'description': description,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (rawSms != null) 'raw_sms': rawSms,
      if (confidence != null) 'confidence': confidence,
      if (validationErrorsJson != null)
        'validation_errors_json': validationErrorsJson,
      if (validationWarningsJson != null)
        'validation_warnings_json': validationWarningsJson,
      if (matchedAccountId != null) 'matched_account_id': matchedAccountId,
      if (matchConfidence != null) 'match_confidence': matchConfidence,
      if (isPossibleDuplicate != null)
        'is_possible_duplicate': isPossibleDuplicate,
      if (possibleDuplicateOfId != null)
        'possible_duplicate_of_id': possibleDuplicateOfId,
      if (status != null) 'status': status,
      if (parsingSource != null) 'parsing_source': parsingSource,
      if (templateId != null) 'template_id': templateId,
      if (templateVersion != null) 'template_version': templateVersion,
      if (notificationReceivedAt != null)
        'notification_received_at': notificationReceivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (resolvedAt != null) 'resolved_at': resolvedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PendingSmsTransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? exactFingerprint,
    Value<String>? notificationKey,
    Value<String>? sender,
    Value<String>? bankFormat,
    Value<String>? bankName,
    Value<String>? transactionType,
    Value<int>? amountMinor,
    Value<String>? currency,
    Value<String?>? accountReference,
    Value<int?>? availableBalanceMinor,
    Value<String>? description,
    Value<int>? occurredAt,
    Value<String?>? rawSms,
    Value<double>? confidence,
    Value<String>? validationErrorsJson,
    Value<String>? validationWarningsJson,
    Value<String?>? matchedAccountId,
    Value<String>? matchConfidence,
    Value<bool>? isPossibleDuplicate,
    Value<String?>? possibleDuplicateOfId,
    Value<String>? status,
    Value<String?>? parsingSource,
    Value<String?>? templateId,
    Value<int?>? templateVersion,
    Value<int?>? notificationReceivedAt,
    Value<int>? createdAt,
    Value<int?>? resolvedAt,
    Value<int>? rowid,
  }) {
    return PendingSmsTransactionsCompanion(
      id: id ?? this.id,
      exactFingerprint: exactFingerprint ?? this.exactFingerprint,
      notificationKey: notificationKey ?? this.notificationKey,
      sender: sender ?? this.sender,
      bankFormat: bankFormat ?? this.bankFormat,
      bankName: bankName ?? this.bankName,
      transactionType: transactionType ?? this.transactionType,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      accountReference: accountReference ?? this.accountReference,
      availableBalanceMinor:
          availableBalanceMinor ?? this.availableBalanceMinor,
      description: description ?? this.description,
      occurredAt: occurredAt ?? this.occurredAt,
      rawSms: rawSms ?? this.rawSms,
      confidence: confidence ?? this.confidence,
      validationErrorsJson: validationErrorsJson ?? this.validationErrorsJson,
      validationWarningsJson:
          validationWarningsJson ?? this.validationWarningsJson,
      matchedAccountId: matchedAccountId ?? this.matchedAccountId,
      matchConfidence: matchConfidence ?? this.matchConfidence,
      isPossibleDuplicate: isPossibleDuplicate ?? this.isPossibleDuplicate,
      possibleDuplicateOfId:
          possibleDuplicateOfId ?? this.possibleDuplicateOfId,
      status: status ?? this.status,
      parsingSource: parsingSource ?? this.parsingSource,
      templateId: templateId ?? this.templateId,
      templateVersion: templateVersion ?? this.templateVersion,
      notificationReceivedAt:
          notificationReceivedAt ?? this.notificationReceivedAt,
      createdAt: createdAt ?? this.createdAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (exactFingerprint.present) {
      map['exact_fingerprint'] = Variable<String>(exactFingerprint.value);
    }
    if (notificationKey.present) {
      map['notification_key'] = Variable<String>(notificationKey.value);
    }
    if (sender.present) {
      map['sender'] = Variable<String>(sender.value);
    }
    if (bankFormat.present) {
      map['bank_format'] = Variable<String>(bankFormat.value);
    }
    if (bankName.present) {
      map['bank_name'] = Variable<String>(bankName.value);
    }
    if (transactionType.present) {
      map['transaction_type'] = Variable<String>(transactionType.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (accountReference.present) {
      map['account_reference'] = Variable<String>(accountReference.value);
    }
    if (availableBalanceMinor.present) {
      map['available_balance_minor'] = Variable<int>(
        availableBalanceMinor.value,
      );
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (rawSms.present) {
      map['raw_sms'] = Variable<String>(rawSms.value);
    }
    if (confidence.present) {
      map['confidence'] = Variable<double>(confidence.value);
    }
    if (validationErrorsJson.present) {
      map['validation_errors_json'] = Variable<String>(
        validationErrorsJson.value,
      );
    }
    if (validationWarningsJson.present) {
      map['validation_warnings_json'] = Variable<String>(
        validationWarningsJson.value,
      );
    }
    if (matchedAccountId.present) {
      map['matched_account_id'] = Variable<String>(matchedAccountId.value);
    }
    if (matchConfidence.present) {
      map['match_confidence'] = Variable<String>(matchConfidence.value);
    }
    if (isPossibleDuplicate.present) {
      map['is_possible_duplicate'] = Variable<bool>(isPossibleDuplicate.value);
    }
    if (possibleDuplicateOfId.present) {
      map['possible_duplicate_of_id'] = Variable<String>(
        possibleDuplicateOfId.value,
      );
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (parsingSource.present) {
      map['parsing_source'] = Variable<String>(parsingSource.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<String>(templateId.value);
    }
    if (templateVersion.present) {
      map['template_version'] = Variable<int>(templateVersion.value);
    }
    if (notificationReceivedAt.present) {
      map['notification_received_at'] = Variable<int>(
        notificationReceivedAt.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (resolvedAt.present) {
      map['resolved_at'] = Variable<int>(resolvedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PendingSmsTransactionsCompanion(')
          ..write('id: $id, ')
          ..write('exactFingerprint: $exactFingerprint, ')
          ..write('notificationKey: $notificationKey, ')
          ..write('sender: $sender, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('bankName: $bankName, ')
          ..write('transactionType: $transactionType, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currency: $currency, ')
          ..write('accountReference: $accountReference, ')
          ..write('availableBalanceMinor: $availableBalanceMinor, ')
          ..write('description: $description, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('rawSms: $rawSms, ')
          ..write('confidence: $confidence, ')
          ..write('validationErrorsJson: $validationErrorsJson, ')
          ..write('validationWarningsJson: $validationWarningsJson, ')
          ..write('matchedAccountId: $matchedAccountId, ')
          ..write('matchConfidence: $matchConfidence, ')
          ..write('isPossibleDuplicate: $isPossibleDuplicate, ')
          ..write('possibleDuplicateOfId: $possibleDuplicateOfId, ')
          ..write('status: $status, ')
          ..write('parsingSource: $parsingSource, ')
          ..write('templateId: $templateId, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('notificationReceivedAt: $notificationReceivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('resolvedAt: $resolvedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TransactionEntriesTable extends TransactionEntries
    with TableInfo<$TransactionEntriesTable, TransactionEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_entries (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _transactionTypeMeta = const VerificationMeta(
    'transactionType',
  );
  @override
  late final GeneratedColumn<String> transactionType = GeneratedColumn<String>(
    'transaction_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bankNameMeta = const VerificationMeta(
    'bankName',
  );
  @override
  late final GeneratedColumn<String> bankName = GeneratedColumn<String>(
    'bank_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountReferenceMeta = const VerificationMeta(
    'accountReference',
  );
  @override
  late final GeneratedColumn<String> accountReference = GeneratedColumn<String>(
    'account_reference',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _availableBalanceMinorMeta =
      const VerificationMeta('availableBalanceMinor');
  @override
  late final GeneratedColumn<int> availableBalanceMinor = GeneratedColumn<int>(
    'available_balance_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('bills'),
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pendingSmsIdMeta = const VerificationMeta(
    'pendingSmsId',
  );
  @override
  late final GeneratedColumn<String> pendingSmsId = GeneratedColumn<String>(
    'pending_sms_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'UNIQUE REFERENCES pending_sms_transactions (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _smsDedupKeyMeta = const VerificationMeta(
    'smsDedupKey',
  );
  @override
  late final GeneratedColumn<String> smsDedupKey = GeneratedColumn<String>(
    'sms_dedup_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _parsingSourceMeta = const VerificationMeta(
    'parsingSource',
  );
  @override
  late final GeneratedColumn<String> parsingSource = GeneratedColumn<String>(
    'parsing_source',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  @override
  late final GeneratedColumn<String> templateId = GeneratedColumn<String>(
    'template_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateVersionMeta = const VerificationMeta(
    'templateVersion',
  );
  @override
  late final GeneratedColumn<int> templateVersion = GeneratedColumn<int>(
    'template_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notificationReceivedAtMeta =
      const VerificationMeta('notificationReceivedAt');
  @override
  late final GeneratedColumn<int> notificationReceivedAt = GeneratedColumn<int>(
    'notification_received_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    accountId,
    transactionType,
    amountMinor,
    currency,
    bankName,
    accountReference,
    availableBalanceMinor,
    description,
    category,
    occurredAt,
    source,
    pendingSmsId,
    smsDedupKey,
    parsingSource,
    templateId,
    templateVersion,
    notificationReceivedAt,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('transaction_type')) {
      context.handle(
        _transactionTypeMeta,
        transactionType.isAcceptableOrUnknown(
          data['transaction_type']!,
          _transactionTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_transactionTypeMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('bank_name')) {
      context.handle(
        _bankNameMeta,
        bankName.isAcceptableOrUnknown(data['bank_name']!, _bankNameMeta),
      );
    } else if (isInserting) {
      context.missing(_bankNameMeta);
    }
    if (data.containsKey('account_reference')) {
      context.handle(
        _accountReferenceMeta,
        accountReference.isAcceptableOrUnknown(
          data['account_reference']!,
          _accountReferenceMeta,
        ),
      );
    }
    if (data.containsKey('available_balance_minor')) {
      context.handle(
        _availableBalanceMinorMeta,
        availableBalanceMinor.isAcceptableOrUnknown(
          data['available_balance_minor']!,
          _availableBalanceMinorMeta,
        ),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_descriptionMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('pending_sms_id')) {
      context.handle(
        _pendingSmsIdMeta,
        pendingSmsId.isAcceptableOrUnknown(
          data['pending_sms_id']!,
          _pendingSmsIdMeta,
        ),
      );
    }
    if (data.containsKey('sms_dedup_key')) {
      context.handle(
        _smsDedupKeyMeta,
        smsDedupKey.isAcceptableOrUnknown(
          data['sms_dedup_key']!,
          _smsDedupKeyMeta,
        ),
      );
    }
    if (data.containsKey('parsing_source')) {
      context.handle(
        _parsingSourceMeta,
        parsingSource.isAcceptableOrUnknown(
          data['parsing_source']!,
          _parsingSourceMeta,
        ),
      );
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    }
    if (data.containsKey('template_version')) {
      context.handle(
        _templateVersionMeta,
        templateVersion.isAcceptableOrUnknown(
          data['template_version']!,
          _templateVersionMeta,
        ),
      );
    }
    if (data.containsKey('notification_received_at')) {
      context.handle(
        _notificationReceivedAtMeta,
        notificationReceivedAt.isAcceptableOrUnknown(
          data['notification_received_at']!,
          _notificationReceivedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransactionEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      transactionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transaction_type'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      bankName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_name'],
      )!,
      accountReference: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_reference'],
      ),
      availableBalanceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}available_balance_minor'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      pendingSmsId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pending_sms_id'],
      ),
      smsDedupKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sms_dedup_key'],
      ),
      parsingSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parsing_source'],
      ),
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_id'],
      ),
      templateVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}template_version'],
      ),
      notificationReceivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}notification_received_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $TransactionEntriesTable createAlias(String alias) {
    return $TransactionEntriesTable(attachedDatabase, alias);
  }
}

class TransactionEntry extends DataClass
    implements Insertable<TransactionEntry> {
  final String id;
  final String accountId;
  final String transactionType;
  final int amountMinor;
  final String currency;
  final String bankName;
  final String? accountReference;
  final int? availableBalanceMinor;
  final String description;
  final String category;
  final int occurredAt;
  final String source;
  final String? pendingSmsId;
  final String? smsDedupKey;
  final String? parsingSource;
  final String? templateId;
  final int? templateVersion;
  final int? notificationReceivedAt;
  final int createdAt;
  final int updatedAt;
  const TransactionEntry({
    required this.id,
    required this.accountId,
    required this.transactionType,
    required this.amountMinor,
    required this.currency,
    required this.bankName,
    this.accountReference,
    this.availableBalanceMinor,
    required this.description,
    required this.category,
    required this.occurredAt,
    required this.source,
    this.pendingSmsId,
    this.smsDedupKey,
    this.parsingSource,
    this.templateId,
    this.templateVersion,
    this.notificationReceivedAt,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['account_id'] = Variable<String>(accountId);
    map['transaction_type'] = Variable<String>(transactionType);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['currency'] = Variable<String>(currency);
    map['bank_name'] = Variable<String>(bankName);
    if (!nullToAbsent || accountReference != null) {
      map['account_reference'] = Variable<String>(accountReference);
    }
    if (!nullToAbsent || availableBalanceMinor != null) {
      map['available_balance_minor'] = Variable<int>(availableBalanceMinor);
    }
    map['description'] = Variable<String>(description);
    map['category'] = Variable<String>(category);
    map['occurred_at'] = Variable<int>(occurredAt);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || pendingSmsId != null) {
      map['pending_sms_id'] = Variable<String>(pendingSmsId);
    }
    if (!nullToAbsent || smsDedupKey != null) {
      map['sms_dedup_key'] = Variable<String>(smsDedupKey);
    }
    if (!nullToAbsent || parsingSource != null) {
      map['parsing_source'] = Variable<String>(parsingSource);
    }
    if (!nullToAbsent || templateId != null) {
      map['template_id'] = Variable<String>(templateId);
    }
    if (!nullToAbsent || templateVersion != null) {
      map['template_version'] = Variable<int>(templateVersion);
    }
    if (!nullToAbsent || notificationReceivedAt != null) {
      map['notification_received_at'] = Variable<int>(notificationReceivedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  TransactionEntriesCompanion toCompanion(bool nullToAbsent) {
    return TransactionEntriesCompanion(
      id: Value(id),
      accountId: Value(accountId),
      transactionType: Value(transactionType),
      amountMinor: Value(amountMinor),
      currency: Value(currency),
      bankName: Value(bankName),
      accountReference: accountReference == null && nullToAbsent
          ? const Value.absent()
          : Value(accountReference),
      availableBalanceMinor: availableBalanceMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(availableBalanceMinor),
      description: Value(description),
      category: Value(category),
      occurredAt: Value(occurredAt),
      source: Value(source),
      pendingSmsId: pendingSmsId == null && nullToAbsent
          ? const Value.absent()
          : Value(pendingSmsId),
      smsDedupKey: smsDedupKey == null && nullToAbsent
          ? const Value.absent()
          : Value(smsDedupKey),
      parsingSource: parsingSource == null && nullToAbsent
          ? const Value.absent()
          : Value(parsingSource),
      templateId: templateId == null && nullToAbsent
          ? const Value.absent()
          : Value(templateId),
      templateVersion: templateVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(templateVersion),
      notificationReceivedAt: notificationReceivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(notificationReceivedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory TransactionEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionEntry(
      id: serializer.fromJson<String>(json['id']),
      accountId: serializer.fromJson<String>(json['accountId']),
      transactionType: serializer.fromJson<String>(json['transactionType']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      currency: serializer.fromJson<String>(json['currency']),
      bankName: serializer.fromJson<String>(json['bankName']),
      accountReference: serializer.fromJson<String?>(json['accountReference']),
      availableBalanceMinor: serializer.fromJson<int?>(
        json['availableBalanceMinor'],
      ),
      description: serializer.fromJson<String>(json['description']),
      category: serializer.fromJson<String>(json['category']),
      occurredAt: serializer.fromJson<int>(json['occurredAt']),
      source: serializer.fromJson<String>(json['source']),
      pendingSmsId: serializer.fromJson<String?>(json['pendingSmsId']),
      smsDedupKey: serializer.fromJson<String?>(json['smsDedupKey']),
      parsingSource: serializer.fromJson<String?>(json['parsingSource']),
      templateId: serializer.fromJson<String?>(json['templateId']),
      templateVersion: serializer.fromJson<int?>(json['templateVersion']),
      notificationReceivedAt: serializer.fromJson<int?>(
        json['notificationReceivedAt'],
      ),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'accountId': serializer.toJson<String>(accountId),
      'transactionType': serializer.toJson<String>(transactionType),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'currency': serializer.toJson<String>(currency),
      'bankName': serializer.toJson<String>(bankName),
      'accountReference': serializer.toJson<String?>(accountReference),
      'availableBalanceMinor': serializer.toJson<int?>(availableBalanceMinor),
      'description': serializer.toJson<String>(description),
      'category': serializer.toJson<String>(category),
      'occurredAt': serializer.toJson<int>(occurredAt),
      'source': serializer.toJson<String>(source),
      'pendingSmsId': serializer.toJson<String?>(pendingSmsId),
      'smsDedupKey': serializer.toJson<String?>(smsDedupKey),
      'parsingSource': serializer.toJson<String?>(parsingSource),
      'templateId': serializer.toJson<String?>(templateId),
      'templateVersion': serializer.toJson<int?>(templateVersion),
      'notificationReceivedAt': serializer.toJson<int?>(notificationReceivedAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  TransactionEntry copyWith({
    String? id,
    String? accountId,
    String? transactionType,
    int? amountMinor,
    String? currency,
    String? bankName,
    Value<String?> accountReference = const Value.absent(),
    Value<int?> availableBalanceMinor = const Value.absent(),
    String? description,
    String? category,
    int? occurredAt,
    String? source,
    Value<String?> pendingSmsId = const Value.absent(),
    Value<String?> smsDedupKey = const Value.absent(),
    Value<String?> parsingSource = const Value.absent(),
    Value<String?> templateId = const Value.absent(),
    Value<int?> templateVersion = const Value.absent(),
    Value<int?> notificationReceivedAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => TransactionEntry(
    id: id ?? this.id,
    accountId: accountId ?? this.accountId,
    transactionType: transactionType ?? this.transactionType,
    amountMinor: amountMinor ?? this.amountMinor,
    currency: currency ?? this.currency,
    bankName: bankName ?? this.bankName,
    accountReference: accountReference.present
        ? accountReference.value
        : this.accountReference,
    availableBalanceMinor: availableBalanceMinor.present
        ? availableBalanceMinor.value
        : this.availableBalanceMinor,
    description: description ?? this.description,
    category: category ?? this.category,
    occurredAt: occurredAt ?? this.occurredAt,
    source: source ?? this.source,
    pendingSmsId: pendingSmsId.present ? pendingSmsId.value : this.pendingSmsId,
    smsDedupKey: smsDedupKey.present ? smsDedupKey.value : this.smsDedupKey,
    parsingSource: parsingSource.present
        ? parsingSource.value
        : this.parsingSource,
    templateId: templateId.present ? templateId.value : this.templateId,
    templateVersion: templateVersion.present
        ? templateVersion.value
        : this.templateVersion,
    notificationReceivedAt: notificationReceivedAt.present
        ? notificationReceivedAt.value
        : this.notificationReceivedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  TransactionEntry copyWithCompanion(TransactionEntriesCompanion data) {
    return TransactionEntry(
      id: data.id.present ? data.id.value : this.id,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      transactionType: data.transactionType.present
          ? data.transactionType.value
          : this.transactionType,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      currency: data.currency.present ? data.currency.value : this.currency,
      bankName: data.bankName.present ? data.bankName.value : this.bankName,
      accountReference: data.accountReference.present
          ? data.accountReference.value
          : this.accountReference,
      availableBalanceMinor: data.availableBalanceMinor.present
          ? data.availableBalanceMinor.value
          : this.availableBalanceMinor,
      description: data.description.present
          ? data.description.value
          : this.description,
      category: data.category.present ? data.category.value : this.category,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      source: data.source.present ? data.source.value : this.source,
      pendingSmsId: data.pendingSmsId.present
          ? data.pendingSmsId.value
          : this.pendingSmsId,
      smsDedupKey: data.smsDedupKey.present
          ? data.smsDedupKey.value
          : this.smsDedupKey,
      parsingSource: data.parsingSource.present
          ? data.parsingSource.value
          : this.parsingSource,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      templateVersion: data.templateVersion.present
          ? data.templateVersion.value
          : this.templateVersion,
      notificationReceivedAt: data.notificationReceivedAt.present
          ? data.notificationReceivedAt.value
          : this.notificationReceivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionEntry(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('transactionType: $transactionType, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currency: $currency, ')
          ..write('bankName: $bankName, ')
          ..write('accountReference: $accountReference, ')
          ..write('availableBalanceMinor: $availableBalanceMinor, ')
          ..write('description: $description, ')
          ..write('category: $category, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('source: $source, ')
          ..write('pendingSmsId: $pendingSmsId, ')
          ..write('smsDedupKey: $smsDedupKey, ')
          ..write('parsingSource: $parsingSource, ')
          ..write('templateId: $templateId, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('notificationReceivedAt: $notificationReceivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    transactionType,
    amountMinor,
    currency,
    bankName,
    accountReference,
    availableBalanceMinor,
    description,
    category,
    occurredAt,
    source,
    pendingSmsId,
    smsDedupKey,
    parsingSource,
    templateId,
    templateVersion,
    notificationReceivedAt,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionEntry &&
          other.id == this.id &&
          other.accountId == this.accountId &&
          other.transactionType == this.transactionType &&
          other.amountMinor == this.amountMinor &&
          other.currency == this.currency &&
          other.bankName == this.bankName &&
          other.accountReference == this.accountReference &&
          other.availableBalanceMinor == this.availableBalanceMinor &&
          other.description == this.description &&
          other.category == this.category &&
          other.occurredAt == this.occurredAt &&
          other.source == this.source &&
          other.pendingSmsId == this.pendingSmsId &&
          other.smsDedupKey == this.smsDedupKey &&
          other.parsingSource == this.parsingSource &&
          other.templateId == this.templateId &&
          other.templateVersion == this.templateVersion &&
          other.notificationReceivedAt == this.notificationReceivedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class TransactionEntriesCompanion extends UpdateCompanion<TransactionEntry> {
  final Value<String> id;
  final Value<String> accountId;
  final Value<String> transactionType;
  final Value<int> amountMinor;
  final Value<String> currency;
  final Value<String> bankName;
  final Value<String?> accountReference;
  final Value<int?> availableBalanceMinor;
  final Value<String> description;
  final Value<String> category;
  final Value<int> occurredAt;
  final Value<String> source;
  final Value<String?> pendingSmsId;
  final Value<String?> smsDedupKey;
  final Value<String?> parsingSource;
  final Value<String?> templateId;
  final Value<int?> templateVersion;
  final Value<int?> notificationReceivedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const TransactionEntriesCompanion({
    this.id = const Value.absent(),
    this.accountId = const Value.absent(),
    this.transactionType = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.currency = const Value.absent(),
    this.bankName = const Value.absent(),
    this.accountReference = const Value.absent(),
    this.availableBalanceMinor = const Value.absent(),
    this.description = const Value.absent(),
    this.category = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.source = const Value.absent(),
    this.pendingSmsId = const Value.absent(),
    this.smsDedupKey = const Value.absent(),
    this.parsingSource = const Value.absent(),
    this.templateId = const Value.absent(),
    this.templateVersion = const Value.absent(),
    this.notificationReceivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionEntriesCompanion.insert({
    required String id,
    required String accountId,
    required String transactionType,
    required int amountMinor,
    required String currency,
    required String bankName,
    this.accountReference = const Value.absent(),
    this.availableBalanceMinor = const Value.absent(),
    required String description,
    this.category = const Value.absent(),
    required int occurredAt,
    required String source,
    this.pendingSmsId = const Value.absent(),
    this.smsDedupKey = const Value.absent(),
    this.parsingSource = const Value.absent(),
    this.templateId = const Value.absent(),
    this.templateVersion = const Value.absent(),
    this.notificationReceivedAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       accountId = Value(accountId),
       transactionType = Value(transactionType),
       amountMinor = Value(amountMinor),
       currency = Value(currency),
       bankName = Value(bankName),
       description = Value(description),
       occurredAt = Value(occurredAt),
       source = Value(source),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<TransactionEntry> custom({
    Expression<String>? id,
    Expression<String>? accountId,
    Expression<String>? transactionType,
    Expression<int>? amountMinor,
    Expression<String>? currency,
    Expression<String>? bankName,
    Expression<String>? accountReference,
    Expression<int>? availableBalanceMinor,
    Expression<String>? description,
    Expression<String>? category,
    Expression<int>? occurredAt,
    Expression<String>? source,
    Expression<String>? pendingSmsId,
    Expression<String>? smsDedupKey,
    Expression<String>? parsingSource,
    Expression<String>? templateId,
    Expression<int>? templateVersion,
    Expression<int>? notificationReceivedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (accountId != null) 'account_id': accountId,
      if (transactionType != null) 'transaction_type': transactionType,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (currency != null) 'currency': currency,
      if (bankName != null) 'bank_name': bankName,
      if (accountReference != null) 'account_reference': accountReference,
      if (availableBalanceMinor != null)
        'available_balance_minor': availableBalanceMinor,
      if (description != null) 'description': description,
      if (category != null) 'category': category,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (source != null) 'source': source,
      if (pendingSmsId != null) 'pending_sms_id': pendingSmsId,
      if (smsDedupKey != null) 'sms_dedup_key': smsDedupKey,
      if (parsingSource != null) 'parsing_source': parsingSource,
      if (templateId != null) 'template_id': templateId,
      if (templateVersion != null) 'template_version': templateVersion,
      if (notificationReceivedAt != null)
        'notification_received_at': notificationReceivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? accountId,
    Value<String>? transactionType,
    Value<int>? amountMinor,
    Value<String>? currency,
    Value<String>? bankName,
    Value<String?>? accountReference,
    Value<int?>? availableBalanceMinor,
    Value<String>? description,
    Value<String>? category,
    Value<int>? occurredAt,
    Value<String>? source,
    Value<String?>? pendingSmsId,
    Value<String?>? smsDedupKey,
    Value<String?>? parsingSource,
    Value<String?>? templateId,
    Value<int?>? templateVersion,
    Value<int?>? notificationReceivedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return TransactionEntriesCompanion(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      transactionType: transactionType ?? this.transactionType,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      bankName: bankName ?? this.bankName,
      accountReference: accountReference ?? this.accountReference,
      availableBalanceMinor:
          availableBalanceMinor ?? this.availableBalanceMinor,
      description: description ?? this.description,
      category: category ?? this.category,
      occurredAt: occurredAt ?? this.occurredAt,
      source: source ?? this.source,
      pendingSmsId: pendingSmsId ?? this.pendingSmsId,
      smsDedupKey: smsDedupKey ?? this.smsDedupKey,
      parsingSource: parsingSource ?? this.parsingSource,
      templateId: templateId ?? this.templateId,
      templateVersion: templateVersion ?? this.templateVersion,
      notificationReceivedAt:
          notificationReceivedAt ?? this.notificationReceivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (transactionType.present) {
      map['transaction_type'] = Variable<String>(transactionType.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (bankName.present) {
      map['bank_name'] = Variable<String>(bankName.value);
    }
    if (accountReference.present) {
      map['account_reference'] = Variable<String>(accountReference.value);
    }
    if (availableBalanceMinor.present) {
      map['available_balance_minor'] = Variable<int>(
        availableBalanceMinor.value,
      );
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (pendingSmsId.present) {
      map['pending_sms_id'] = Variable<String>(pendingSmsId.value);
    }
    if (smsDedupKey.present) {
      map['sms_dedup_key'] = Variable<String>(smsDedupKey.value);
    }
    if (parsingSource.present) {
      map['parsing_source'] = Variable<String>(parsingSource.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<String>(templateId.value);
    }
    if (templateVersion.present) {
      map['template_version'] = Variable<int>(templateVersion.value);
    }
    if (notificationReceivedAt.present) {
      map['notification_received_at'] = Variable<int>(
        notificationReceivedAt.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionEntriesCompanion(')
          ..write('id: $id, ')
          ..write('accountId: $accountId, ')
          ..write('transactionType: $transactionType, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currency: $currency, ')
          ..write('bankName: $bankName, ')
          ..write('accountReference: $accountReference, ')
          ..write('availableBalanceMinor: $availableBalanceMinor, ')
          ..write('description: $description, ')
          ..write('category: $category, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('source: $source, ')
          ..write('pendingSmsId: $pendingSmsId, ')
          ..write('smsDedupKey: $smsDedupKey, ')
          ..write('parsingSource: $parsingSource, ')
          ..write('templateId: $templateId, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('notificationReceivedAt: $notificationReceivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CategoryEntriesTable extends CategoryEntries
    with TableInfo<$CategoryEntriesTable, CategoryEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subtitleMeta = const VerificationMeta(
    'subtitle',
  );
  @override
  late final GeneratedColumn<String> subtitle = GeneratedColumn<String>(
    'subtitle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _iconNameMeta = const VerificationMeta(
    'iconName',
  );
  @override
  late final GeneratedColumn<String> iconName = GeneratedColumn<String>(
    'icon_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _badgeBackgroundHexMeta =
      const VerificationMeta('badgeBackgroundHex');
  @override
  late final GeneratedColumn<String> badgeBackgroundHex =
      GeneratedColumn<String>(
        'badge_background_hex',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _iconColorHexMeta = const VerificationMeta(
    'iconColorHex',
  );
  @override
  late final GeneratedColumn<String> iconColorHex = GeneratedColumn<String>(
    'icon_color_hex',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    subtitle,
    iconName,
    colorHex,
    badgeBackgroundHex,
    iconColorHex,
    type,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'category_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<CategoryEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('subtitle')) {
      context.handle(
        _subtitleMeta,
        subtitle.isAcceptableOrUnknown(data['subtitle']!, _subtitleMeta),
      );
    }
    if (data.containsKey('icon_name')) {
      context.handle(
        _iconNameMeta,
        iconName.isAcceptableOrUnknown(data['icon_name']!, _iconNameMeta),
      );
    } else if (isInserting) {
      context.missing(_iconNameMeta);
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    } else if (isInserting) {
      context.missing(_colorHexMeta);
    }
    if (data.containsKey('badge_background_hex')) {
      context.handle(
        _badgeBackgroundHexMeta,
        badgeBackgroundHex.isAcceptableOrUnknown(
          data['badge_background_hex']!,
          _badgeBackgroundHexMeta,
        ),
      );
    }
    if (data.containsKey('icon_color_hex')) {
      context.handle(
        _iconColorHexMeta,
        iconColorHex.isAcceptableOrUnknown(
          data['icon_color_hex']!,
          _iconColorHexMeta,
        ),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CategoryEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CategoryEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      subtitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subtitle'],
      )!,
      iconName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_name'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      )!,
      badgeBackgroundHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}badge_background_hex'],
      ),
      iconColorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_color_hex'],
      ),
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $CategoryEntriesTable createAlias(String alias) {
    return $CategoryEntriesTable(attachedDatabase, alias);
  }
}

class CategoryEntry extends DataClass implements Insertable<CategoryEntry> {
  final String id;
  final String name;
  final String subtitle;
  final String iconName;
  final String colorHex;
  final String? badgeBackgroundHex;
  final String? iconColorHex;
  final String type;
  final int sortOrder;
  const CategoryEntry({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.iconName,
    required this.colorHex,
    this.badgeBackgroundHex,
    this.iconColorHex,
    required this.type,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['subtitle'] = Variable<String>(subtitle);
    map['icon_name'] = Variable<String>(iconName);
    map['color_hex'] = Variable<String>(colorHex);
    if (!nullToAbsent || badgeBackgroundHex != null) {
      map['badge_background_hex'] = Variable<String>(badgeBackgroundHex);
    }
    if (!nullToAbsent || iconColorHex != null) {
      map['icon_color_hex'] = Variable<String>(iconColorHex);
    }
    map['type'] = Variable<String>(type);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  CategoryEntriesCompanion toCompanion(bool nullToAbsent) {
    return CategoryEntriesCompanion(
      id: Value(id),
      name: Value(name),
      subtitle: Value(subtitle),
      iconName: Value(iconName),
      colorHex: Value(colorHex),
      badgeBackgroundHex: badgeBackgroundHex == null && nullToAbsent
          ? const Value.absent()
          : Value(badgeBackgroundHex),
      iconColorHex: iconColorHex == null && nullToAbsent
          ? const Value.absent()
          : Value(iconColorHex),
      type: Value(type),
      sortOrder: Value(sortOrder),
    );
  }

  factory CategoryEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CategoryEntry(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      subtitle: serializer.fromJson<String>(json['subtitle']),
      iconName: serializer.fromJson<String>(json['iconName']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      badgeBackgroundHex: serializer.fromJson<String?>(
        json['badgeBackgroundHex'],
      ),
      iconColorHex: serializer.fromJson<String?>(json['iconColorHex']),
      type: serializer.fromJson<String>(json['type']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'subtitle': serializer.toJson<String>(subtitle),
      'iconName': serializer.toJson<String>(iconName),
      'colorHex': serializer.toJson<String>(colorHex),
      'badgeBackgroundHex': serializer.toJson<String?>(badgeBackgroundHex),
      'iconColorHex': serializer.toJson<String?>(iconColorHex),
      'type': serializer.toJson<String>(type),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  CategoryEntry copyWith({
    String? id,
    String? name,
    String? subtitle,
    String? iconName,
    String? colorHex,
    Value<String?> badgeBackgroundHex = const Value.absent(),
    Value<String?> iconColorHex = const Value.absent(),
    String? type,
    int? sortOrder,
  }) => CategoryEntry(
    id: id ?? this.id,
    name: name ?? this.name,
    subtitle: subtitle ?? this.subtitle,
    iconName: iconName ?? this.iconName,
    colorHex: colorHex ?? this.colorHex,
    badgeBackgroundHex: badgeBackgroundHex.present
        ? badgeBackgroundHex.value
        : this.badgeBackgroundHex,
    iconColorHex: iconColorHex.present ? iconColorHex.value : this.iconColorHex,
    type: type ?? this.type,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  CategoryEntry copyWithCompanion(CategoryEntriesCompanion data) {
    return CategoryEntry(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      subtitle: data.subtitle.present ? data.subtitle.value : this.subtitle,
      iconName: data.iconName.present ? data.iconName.value : this.iconName,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      badgeBackgroundHex: data.badgeBackgroundHex.present
          ? data.badgeBackgroundHex.value
          : this.badgeBackgroundHex,
      iconColorHex: data.iconColorHex.present
          ? data.iconColorHex.value
          : this.iconColorHex,
      type: data.type.present ? data.type.value : this.type,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CategoryEntry(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('subtitle: $subtitle, ')
          ..write('iconName: $iconName, ')
          ..write('colorHex: $colorHex, ')
          ..write('badgeBackgroundHex: $badgeBackgroundHex, ')
          ..write('iconColorHex: $iconColorHex, ')
          ..write('type: $type, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    subtitle,
    iconName,
    colorHex,
    badgeBackgroundHex,
    iconColorHex,
    type,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CategoryEntry &&
          other.id == this.id &&
          other.name == this.name &&
          other.subtitle == this.subtitle &&
          other.iconName == this.iconName &&
          other.colorHex == this.colorHex &&
          other.badgeBackgroundHex == this.badgeBackgroundHex &&
          other.iconColorHex == this.iconColorHex &&
          other.type == this.type &&
          other.sortOrder == this.sortOrder);
}

class CategoryEntriesCompanion extends UpdateCompanion<CategoryEntry> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> subtitle;
  final Value<String> iconName;
  final Value<String> colorHex;
  final Value<String?> badgeBackgroundHex;
  final Value<String?> iconColorHex;
  final Value<String> type;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const CategoryEntriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.subtitle = const Value.absent(),
    this.iconName = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.badgeBackgroundHex = const Value.absent(),
    this.iconColorHex = const Value.absent(),
    this.type = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoryEntriesCompanion.insert({
    required String id,
    required String name,
    this.subtitle = const Value.absent(),
    required String iconName,
    required String colorHex,
    this.badgeBackgroundHex = const Value.absent(),
    this.iconColorHex = const Value.absent(),
    required String type,
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       iconName = Value(iconName),
       colorHex = Value(colorHex),
       type = Value(type);
  static Insertable<CategoryEntry> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? subtitle,
    Expression<String>? iconName,
    Expression<String>? colorHex,
    Expression<String>? badgeBackgroundHex,
    Expression<String>? iconColorHex,
    Expression<String>? type,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (subtitle != null) 'subtitle': subtitle,
      if (iconName != null) 'icon_name': iconName,
      if (colorHex != null) 'color_hex': colorHex,
      if (badgeBackgroundHex != null)
        'badge_background_hex': badgeBackgroundHex,
      if (iconColorHex != null) 'icon_color_hex': iconColorHex,
      if (type != null) 'type': type,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoryEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? subtitle,
    Value<String>? iconName,
    Value<String>? colorHex,
    Value<String?>? badgeBackgroundHex,
    Value<String?>? iconColorHex,
    Value<String>? type,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return CategoryEntriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      iconName: iconName ?? this.iconName,
      colorHex: colorHex ?? this.colorHex,
      badgeBackgroundHex: badgeBackgroundHex ?? this.badgeBackgroundHex,
      iconColorHex: iconColorHex ?? this.iconColorHex,
      type: type ?? this.type,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (subtitle.present) {
      map['subtitle'] = Variable<String>(subtitle.value);
    }
    if (iconName.present) {
      map['icon_name'] = Variable<String>(iconName.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (badgeBackgroundHex.present) {
      map['badge_background_hex'] = Variable<String>(badgeBackgroundHex.value);
    }
    if (iconColorHex.present) {
      map['icon_color_hex'] = Variable<String>(iconColorHex.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('subtitle: $subtitle, ')
          ..write('iconName: $iconName, ')
          ..write('colorHex: $colorHex, ')
          ..write('badgeBackgroundHex: $badgeBackgroundHex, ')
          ..write('iconColorHex: $iconColorHex, ')
          ..write('type: $type, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnedSmsTemplatesTable extends LearnedSmsTemplates
    with TableInfo<$LearnedSmsTemplatesTable, LearnedSmsTemplateEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnedSmsTemplatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerUserIdMeta = const VerificationMeta(
    'ownerUserId',
  );
  @override
  late final GeneratedColumn<String> ownerUserId = GeneratedColumn<String>(
    'owner_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local_user'),
  );
  static const VerificationMeta _associatedAccountIdMeta =
      const VerificationMeta('associatedAccountId');
  @override
  late final GeneratedColumn<String> associatedAccountId =
      GeneratedColumn<String>(
        'associated_account_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES account_entries (id) ON DELETE SET NULL',
        ),
      );
  static const VerificationMeta _templateFingerprintMeta =
      const VerificationMeta('templateFingerprint');
  @override
  late final GeneratedColumn<String> templateFingerprint =
      GeneratedColumn<String>(
        'template_fingerprint',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _bankFormatMeta = const VerificationMeta(
    'bankFormat',
  );
  @override
  late final GeneratedColumn<String> bankFormat = GeneratedColumn<String>(
    'bank_format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _extractionSpecJsonMeta =
      const VerificationMeta('extractionSpecJson');
  @override
  late final GeneratedColumn<String> extractionSpecJson =
      GeneratedColumn<String>(
        'extraction_spec_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _structuralPreviewMeta = const VerificationMeta(
    'structuralPreview',
  );
  @override
  late final GeneratedColumn<String> structuralPreview =
      GeneratedColumn<String>(
        'structural_preview',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _templateVersionMeta = const VerificationMeta(
    'templateVersion',
  );
  @override
  late final GeneratedColumn<int> templateVersion = GeneratedColumn<int>(
    'template_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _templateGroupIdMeta = const VerificationMeta(
    'templateGroupId',
  );
  @override
  late final GeneratedColumn<String> templateGroupId = GeneratedColumn<String>(
    'template_group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _supersededTemplateIdMeta =
      const VerificationMeta('supersededTemplateId');
  @override
  late final GeneratedColumn<String> supersededTemplateId =
      GeneratedColumn<String>(
        'superseded_template_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lifecycleStatusMeta = const VerificationMeta(
    'lifecycleStatus',
  );
  @override
  late final GeneratedColumn<String> lifecycleStatus = GeneratedColumn<String>(
    'lifecycle_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('candidate'),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('learned_template'),
  );
  static const VerificationMeta _successCountMeta = const VerificationMeta(
    'successCount',
  );
  @override
  late final GeneratedColumn<int> successCount = GeneratedColumn<int>(
    'success_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _failureCountMeta = const VerificationMeta(
    'failureCount',
  );
  @override
  late final GeneratedColumn<int> failureCount = GeneratedColumn<int>(
    'failure_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _consecutiveFailureCountMeta =
      const VerificationMeta('consecutiveFailureCount');
  @override
  late final GeneratedColumn<int> consecutiveFailureCount =
      GeneratedColumn<int>(
        'consecutive_failure_count',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant(0),
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _approvedAtMeta = const VerificationMeta(
    'approvedAt',
  );
  @override
  late final GeneratedColumn<int> approvedAt = GeneratedColumn<int>(
    'approved_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _suspendedAtMeta = const VerificationMeta(
    'suspendedAt',
  );
  @override
  late final GeneratedColumn<int> suspendedAt = GeneratedColumn<int>(
    'suspended_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _retiredAtMeta = const VerificationMeta(
    'retiredAt',
  );
  @override
  late final GeneratedColumn<int> retiredAt = GeneratedColumn<int>(
    'retired_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    ownerUserId,
    associatedAccountId,
    templateFingerprint,
    bankFormat,
    extractionSpecJson,
    structuralPreview,
    templateVersion,
    templateGroupId,
    supersededTemplateId,
    lifecycleStatus,
    source,
    successCount,
    failureCount,
    consecutiveFailureCount,
    createdAt,
    updatedAt,
    approvedAt,
    suspendedAt,
    retiredAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learned_sms_templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<LearnedSmsTemplateEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('owner_user_id')) {
      context.handle(
        _ownerUserIdMeta,
        ownerUserId.isAcceptableOrUnknown(
          data['owner_user_id']!,
          _ownerUserIdMeta,
        ),
      );
    }
    if (data.containsKey('associated_account_id')) {
      context.handle(
        _associatedAccountIdMeta,
        associatedAccountId.isAcceptableOrUnknown(
          data['associated_account_id']!,
          _associatedAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('template_fingerprint')) {
      context.handle(
        _templateFingerprintMeta,
        templateFingerprint.isAcceptableOrUnknown(
          data['template_fingerprint']!,
          _templateFingerprintMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_templateFingerprintMeta);
    }
    if (data.containsKey('bank_format')) {
      context.handle(
        _bankFormatMeta,
        bankFormat.isAcceptableOrUnknown(data['bank_format']!, _bankFormatMeta),
      );
    } else if (isInserting) {
      context.missing(_bankFormatMeta);
    }
    if (data.containsKey('extraction_spec_json')) {
      context.handle(
        _extractionSpecJsonMeta,
        extractionSpecJson.isAcceptableOrUnknown(
          data['extraction_spec_json']!,
          _extractionSpecJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_extractionSpecJsonMeta);
    }
    if (data.containsKey('structural_preview')) {
      context.handle(
        _structuralPreviewMeta,
        structuralPreview.isAcceptableOrUnknown(
          data['structural_preview']!,
          _structuralPreviewMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_structuralPreviewMeta);
    }
    if (data.containsKey('template_version')) {
      context.handle(
        _templateVersionMeta,
        templateVersion.isAcceptableOrUnknown(
          data['template_version']!,
          _templateVersionMeta,
        ),
      );
    }
    if (data.containsKey('template_group_id')) {
      context.handle(
        _templateGroupIdMeta,
        templateGroupId.isAcceptableOrUnknown(
          data['template_group_id']!,
          _templateGroupIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_templateGroupIdMeta);
    }
    if (data.containsKey('superseded_template_id')) {
      context.handle(
        _supersededTemplateIdMeta,
        supersededTemplateId.isAcceptableOrUnknown(
          data['superseded_template_id']!,
          _supersededTemplateIdMeta,
        ),
      );
    }
    if (data.containsKey('lifecycle_status')) {
      context.handle(
        _lifecycleStatusMeta,
        lifecycleStatus.isAcceptableOrUnknown(
          data['lifecycle_status']!,
          _lifecycleStatusMeta,
        ),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('success_count')) {
      context.handle(
        _successCountMeta,
        successCount.isAcceptableOrUnknown(
          data['success_count']!,
          _successCountMeta,
        ),
      );
    }
    if (data.containsKey('failure_count')) {
      context.handle(
        _failureCountMeta,
        failureCount.isAcceptableOrUnknown(
          data['failure_count']!,
          _failureCountMeta,
        ),
      );
    }
    if (data.containsKey('consecutive_failure_count')) {
      context.handle(
        _consecutiveFailureCountMeta,
        consecutiveFailureCount.isAcceptableOrUnknown(
          data['consecutive_failure_count']!,
          _consecutiveFailureCountMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('approved_at')) {
      context.handle(
        _approvedAtMeta,
        approvedAt.isAcceptableOrUnknown(data['approved_at']!, _approvedAtMeta),
      );
    }
    if (data.containsKey('suspended_at')) {
      context.handle(
        _suspendedAtMeta,
        suspendedAt.isAcceptableOrUnknown(
          data['suspended_at']!,
          _suspendedAtMeta,
        ),
      );
    }
    if (data.containsKey('retired_at')) {
      context.handle(
        _retiredAtMeta,
        retiredAt.isAcceptableOrUnknown(data['retired_at']!, _retiredAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {ownerUserId, templateFingerprint},
    {ownerUserId, templateGroupId, templateVersion},
  ];
  @override
  LearnedSmsTemplateEntry map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LearnedSmsTemplateEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      ownerUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_user_id'],
      )!,
      associatedAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}associated_account_id'],
      ),
      templateFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_fingerprint'],
      )!,
      bankFormat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bank_format'],
      )!,
      extractionSpecJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extraction_spec_json'],
      )!,
      structuralPreview: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}structural_preview'],
      )!,
      templateVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}template_version'],
      )!,
      templateGroupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_group_id'],
      )!,
      supersededTemplateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}superseded_template_id'],
      ),
      lifecycleStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lifecycle_status'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      successCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}success_count'],
      )!,
      failureCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}failure_count'],
      )!,
      consecutiveFailureCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}consecutive_failure_count'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      approvedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}approved_at'],
      ),
      suspendedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}suspended_at'],
      ),
      retiredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retired_at'],
      ),
    );
  }

  @override
  $LearnedSmsTemplatesTable createAlias(String alias) {
    return $LearnedSmsTemplatesTable(attachedDatabase, alias);
  }
}

class LearnedSmsTemplateEntry extends DataClass
    implements Insertable<LearnedSmsTemplateEntry> {
  final String id;
  final String ownerUserId;
  final String? associatedAccountId;
  final String templateFingerprint;
  final String bankFormat;
  final String extractionSpecJson;
  final String structuralPreview;
  final int templateVersion;
  final String templateGroupId;
  final String? supersededTemplateId;
  final String lifecycleStatus;
  final String source;
  final int successCount;
  final int failureCount;
  final int consecutiveFailureCount;
  final int createdAt;
  final int updatedAt;
  final int? approvedAt;
  final int? suspendedAt;
  final int? retiredAt;
  const LearnedSmsTemplateEntry({
    required this.id,
    required this.ownerUserId,
    this.associatedAccountId,
    required this.templateFingerprint,
    required this.bankFormat,
    required this.extractionSpecJson,
    required this.structuralPreview,
    required this.templateVersion,
    required this.templateGroupId,
    this.supersededTemplateId,
    required this.lifecycleStatus,
    required this.source,
    required this.successCount,
    required this.failureCount,
    required this.consecutiveFailureCount,
    required this.createdAt,
    required this.updatedAt,
    this.approvedAt,
    this.suspendedAt,
    this.retiredAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['owner_user_id'] = Variable<String>(ownerUserId);
    if (!nullToAbsent || associatedAccountId != null) {
      map['associated_account_id'] = Variable<String>(associatedAccountId);
    }
    map['template_fingerprint'] = Variable<String>(templateFingerprint);
    map['bank_format'] = Variable<String>(bankFormat);
    map['extraction_spec_json'] = Variable<String>(extractionSpecJson);
    map['structural_preview'] = Variable<String>(structuralPreview);
    map['template_version'] = Variable<int>(templateVersion);
    map['template_group_id'] = Variable<String>(templateGroupId);
    if (!nullToAbsent || supersededTemplateId != null) {
      map['superseded_template_id'] = Variable<String>(supersededTemplateId);
    }
    map['lifecycle_status'] = Variable<String>(lifecycleStatus);
    map['source'] = Variable<String>(source);
    map['success_count'] = Variable<int>(successCount);
    map['failure_count'] = Variable<int>(failureCount);
    map['consecutive_failure_count'] = Variable<int>(consecutiveFailureCount);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || approvedAt != null) {
      map['approved_at'] = Variable<int>(approvedAt);
    }
    if (!nullToAbsent || suspendedAt != null) {
      map['suspended_at'] = Variable<int>(suspendedAt);
    }
    if (!nullToAbsent || retiredAt != null) {
      map['retired_at'] = Variable<int>(retiredAt);
    }
    return map;
  }

  LearnedSmsTemplatesCompanion toCompanion(bool nullToAbsent) {
    return LearnedSmsTemplatesCompanion(
      id: Value(id),
      ownerUserId: Value(ownerUserId),
      associatedAccountId: associatedAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(associatedAccountId),
      templateFingerprint: Value(templateFingerprint),
      bankFormat: Value(bankFormat),
      extractionSpecJson: Value(extractionSpecJson),
      structuralPreview: Value(structuralPreview),
      templateVersion: Value(templateVersion),
      templateGroupId: Value(templateGroupId),
      supersededTemplateId: supersededTemplateId == null && nullToAbsent
          ? const Value.absent()
          : Value(supersededTemplateId),
      lifecycleStatus: Value(lifecycleStatus),
      source: Value(source),
      successCount: Value(successCount),
      failureCount: Value(failureCount),
      consecutiveFailureCount: Value(consecutiveFailureCount),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      approvedAt: approvedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(approvedAt),
      suspendedAt: suspendedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(suspendedAt),
      retiredAt: retiredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(retiredAt),
    );
  }

  factory LearnedSmsTemplateEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LearnedSmsTemplateEntry(
      id: serializer.fromJson<String>(json['id']),
      ownerUserId: serializer.fromJson<String>(json['ownerUserId']),
      associatedAccountId: serializer.fromJson<String?>(
        json['associatedAccountId'],
      ),
      templateFingerprint: serializer.fromJson<String>(
        json['templateFingerprint'],
      ),
      bankFormat: serializer.fromJson<String>(json['bankFormat']),
      extractionSpecJson: serializer.fromJson<String>(
        json['extractionSpecJson'],
      ),
      structuralPreview: serializer.fromJson<String>(json['structuralPreview']),
      templateVersion: serializer.fromJson<int>(json['templateVersion']),
      templateGroupId: serializer.fromJson<String>(json['templateGroupId']),
      supersededTemplateId: serializer.fromJson<String?>(
        json['supersededTemplateId'],
      ),
      lifecycleStatus: serializer.fromJson<String>(json['lifecycleStatus']),
      source: serializer.fromJson<String>(json['source']),
      successCount: serializer.fromJson<int>(json['successCount']),
      failureCount: serializer.fromJson<int>(json['failureCount']),
      consecutiveFailureCount: serializer.fromJson<int>(
        json['consecutiveFailureCount'],
      ),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      approvedAt: serializer.fromJson<int?>(json['approvedAt']),
      suspendedAt: serializer.fromJson<int?>(json['suspendedAt']),
      retiredAt: serializer.fromJson<int?>(json['retiredAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'ownerUserId': serializer.toJson<String>(ownerUserId),
      'associatedAccountId': serializer.toJson<String?>(associatedAccountId),
      'templateFingerprint': serializer.toJson<String>(templateFingerprint),
      'bankFormat': serializer.toJson<String>(bankFormat),
      'extractionSpecJson': serializer.toJson<String>(extractionSpecJson),
      'structuralPreview': serializer.toJson<String>(structuralPreview),
      'templateVersion': serializer.toJson<int>(templateVersion),
      'templateGroupId': serializer.toJson<String>(templateGroupId),
      'supersededTemplateId': serializer.toJson<String?>(supersededTemplateId),
      'lifecycleStatus': serializer.toJson<String>(lifecycleStatus),
      'source': serializer.toJson<String>(source),
      'successCount': serializer.toJson<int>(successCount),
      'failureCount': serializer.toJson<int>(failureCount),
      'consecutiveFailureCount': serializer.toJson<int>(
        consecutiveFailureCount,
      ),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'approvedAt': serializer.toJson<int?>(approvedAt),
      'suspendedAt': serializer.toJson<int?>(suspendedAt),
      'retiredAt': serializer.toJson<int?>(retiredAt),
    };
  }

  LearnedSmsTemplateEntry copyWith({
    String? id,
    String? ownerUserId,
    Value<String?> associatedAccountId = const Value.absent(),
    String? templateFingerprint,
    String? bankFormat,
    String? extractionSpecJson,
    String? structuralPreview,
    int? templateVersion,
    String? templateGroupId,
    Value<String?> supersededTemplateId = const Value.absent(),
    String? lifecycleStatus,
    String? source,
    int? successCount,
    int? failureCount,
    int? consecutiveFailureCount,
    int? createdAt,
    int? updatedAt,
    Value<int?> approvedAt = const Value.absent(),
    Value<int?> suspendedAt = const Value.absent(),
    Value<int?> retiredAt = const Value.absent(),
  }) => LearnedSmsTemplateEntry(
    id: id ?? this.id,
    ownerUserId: ownerUserId ?? this.ownerUserId,
    associatedAccountId: associatedAccountId.present
        ? associatedAccountId.value
        : this.associatedAccountId,
    templateFingerprint: templateFingerprint ?? this.templateFingerprint,
    bankFormat: bankFormat ?? this.bankFormat,
    extractionSpecJson: extractionSpecJson ?? this.extractionSpecJson,
    structuralPreview: structuralPreview ?? this.structuralPreview,
    templateVersion: templateVersion ?? this.templateVersion,
    templateGroupId: templateGroupId ?? this.templateGroupId,
    supersededTemplateId: supersededTemplateId.present
        ? supersededTemplateId.value
        : this.supersededTemplateId,
    lifecycleStatus: lifecycleStatus ?? this.lifecycleStatus,
    source: source ?? this.source,
    successCount: successCount ?? this.successCount,
    failureCount: failureCount ?? this.failureCount,
    consecutiveFailureCount:
        consecutiveFailureCount ?? this.consecutiveFailureCount,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    approvedAt: approvedAt.present ? approvedAt.value : this.approvedAt,
    suspendedAt: suspendedAt.present ? suspendedAt.value : this.suspendedAt,
    retiredAt: retiredAt.present ? retiredAt.value : this.retiredAt,
  );
  LearnedSmsTemplateEntry copyWithCompanion(LearnedSmsTemplatesCompanion data) {
    return LearnedSmsTemplateEntry(
      id: data.id.present ? data.id.value : this.id,
      ownerUserId: data.ownerUserId.present
          ? data.ownerUserId.value
          : this.ownerUserId,
      associatedAccountId: data.associatedAccountId.present
          ? data.associatedAccountId.value
          : this.associatedAccountId,
      templateFingerprint: data.templateFingerprint.present
          ? data.templateFingerprint.value
          : this.templateFingerprint,
      bankFormat: data.bankFormat.present
          ? data.bankFormat.value
          : this.bankFormat,
      extractionSpecJson: data.extractionSpecJson.present
          ? data.extractionSpecJson.value
          : this.extractionSpecJson,
      structuralPreview: data.structuralPreview.present
          ? data.structuralPreview.value
          : this.structuralPreview,
      templateVersion: data.templateVersion.present
          ? data.templateVersion.value
          : this.templateVersion,
      templateGroupId: data.templateGroupId.present
          ? data.templateGroupId.value
          : this.templateGroupId,
      supersededTemplateId: data.supersededTemplateId.present
          ? data.supersededTemplateId.value
          : this.supersededTemplateId,
      lifecycleStatus: data.lifecycleStatus.present
          ? data.lifecycleStatus.value
          : this.lifecycleStatus,
      source: data.source.present ? data.source.value : this.source,
      successCount: data.successCount.present
          ? data.successCount.value
          : this.successCount,
      failureCount: data.failureCount.present
          ? data.failureCount.value
          : this.failureCount,
      consecutiveFailureCount: data.consecutiveFailureCount.present
          ? data.consecutiveFailureCount.value
          : this.consecutiveFailureCount,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      approvedAt: data.approvedAt.present
          ? data.approvedAt.value
          : this.approvedAt,
      suspendedAt: data.suspendedAt.present
          ? data.suspendedAt.value
          : this.suspendedAt,
      retiredAt: data.retiredAt.present ? data.retiredAt.value : this.retiredAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LearnedSmsTemplateEntry(')
          ..write('id: $id, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('associatedAccountId: $associatedAccountId, ')
          ..write('templateFingerprint: $templateFingerprint, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('extractionSpecJson: $extractionSpecJson, ')
          ..write('structuralPreview: $structuralPreview, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('templateGroupId: $templateGroupId, ')
          ..write('supersededTemplateId: $supersededTemplateId, ')
          ..write('lifecycleStatus: $lifecycleStatus, ')
          ..write('source: $source, ')
          ..write('successCount: $successCount, ')
          ..write('failureCount: $failureCount, ')
          ..write('consecutiveFailureCount: $consecutiveFailureCount, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('approvedAt: $approvedAt, ')
          ..write('suspendedAt: $suspendedAt, ')
          ..write('retiredAt: $retiredAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    ownerUserId,
    associatedAccountId,
    templateFingerprint,
    bankFormat,
    extractionSpecJson,
    structuralPreview,
    templateVersion,
    templateGroupId,
    supersededTemplateId,
    lifecycleStatus,
    source,
    successCount,
    failureCount,
    consecutiveFailureCount,
    createdAt,
    updatedAt,
    approvedAt,
    suspendedAt,
    retiredAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LearnedSmsTemplateEntry &&
          other.id == this.id &&
          other.ownerUserId == this.ownerUserId &&
          other.associatedAccountId == this.associatedAccountId &&
          other.templateFingerprint == this.templateFingerprint &&
          other.bankFormat == this.bankFormat &&
          other.extractionSpecJson == this.extractionSpecJson &&
          other.structuralPreview == this.structuralPreview &&
          other.templateVersion == this.templateVersion &&
          other.templateGroupId == this.templateGroupId &&
          other.supersededTemplateId == this.supersededTemplateId &&
          other.lifecycleStatus == this.lifecycleStatus &&
          other.source == this.source &&
          other.successCount == this.successCount &&
          other.failureCount == this.failureCount &&
          other.consecutiveFailureCount == this.consecutiveFailureCount &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.approvedAt == this.approvedAt &&
          other.suspendedAt == this.suspendedAt &&
          other.retiredAt == this.retiredAt);
}

class LearnedSmsTemplatesCompanion
    extends UpdateCompanion<LearnedSmsTemplateEntry> {
  final Value<String> id;
  final Value<String> ownerUserId;
  final Value<String?> associatedAccountId;
  final Value<String> templateFingerprint;
  final Value<String> bankFormat;
  final Value<String> extractionSpecJson;
  final Value<String> structuralPreview;
  final Value<int> templateVersion;
  final Value<String> templateGroupId;
  final Value<String?> supersededTemplateId;
  final Value<String> lifecycleStatus;
  final Value<String> source;
  final Value<int> successCount;
  final Value<int> failureCount;
  final Value<int> consecutiveFailureCount;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> approvedAt;
  final Value<int?> suspendedAt;
  final Value<int?> retiredAt;
  final Value<int> rowid;
  const LearnedSmsTemplatesCompanion({
    this.id = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.associatedAccountId = const Value.absent(),
    this.templateFingerprint = const Value.absent(),
    this.bankFormat = const Value.absent(),
    this.extractionSpecJson = const Value.absent(),
    this.structuralPreview = const Value.absent(),
    this.templateVersion = const Value.absent(),
    this.templateGroupId = const Value.absent(),
    this.supersededTemplateId = const Value.absent(),
    this.lifecycleStatus = const Value.absent(),
    this.source = const Value.absent(),
    this.successCount = const Value.absent(),
    this.failureCount = const Value.absent(),
    this.consecutiveFailureCount = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.approvedAt = const Value.absent(),
    this.suspendedAt = const Value.absent(),
    this.retiredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnedSmsTemplatesCompanion.insert({
    required String id,
    this.ownerUserId = const Value.absent(),
    this.associatedAccountId = const Value.absent(),
    required String templateFingerprint,
    required String bankFormat,
    required String extractionSpecJson,
    required String structuralPreview,
    this.templateVersion = const Value.absent(),
    required String templateGroupId,
    this.supersededTemplateId = const Value.absent(),
    this.lifecycleStatus = const Value.absent(),
    this.source = const Value.absent(),
    this.successCount = const Value.absent(),
    this.failureCount = const Value.absent(),
    this.consecutiveFailureCount = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.approvedAt = const Value.absent(),
    this.suspendedAt = const Value.absent(),
    this.retiredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       templateFingerprint = Value(templateFingerprint),
       bankFormat = Value(bankFormat),
       extractionSpecJson = Value(extractionSpecJson),
       structuralPreview = Value(structuralPreview),
       templateGroupId = Value(templateGroupId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LearnedSmsTemplateEntry> custom({
    Expression<String>? id,
    Expression<String>? ownerUserId,
    Expression<String>? associatedAccountId,
    Expression<String>? templateFingerprint,
    Expression<String>? bankFormat,
    Expression<String>? extractionSpecJson,
    Expression<String>? structuralPreview,
    Expression<int>? templateVersion,
    Expression<String>? templateGroupId,
    Expression<String>? supersededTemplateId,
    Expression<String>? lifecycleStatus,
    Expression<String>? source,
    Expression<int>? successCount,
    Expression<int>? failureCount,
    Expression<int>? consecutiveFailureCount,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? approvedAt,
    Expression<int>? suspendedAt,
    Expression<int>? retiredAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (ownerUserId != null) 'owner_user_id': ownerUserId,
      if (associatedAccountId != null)
        'associated_account_id': associatedAccountId,
      if (templateFingerprint != null)
        'template_fingerprint': templateFingerprint,
      if (bankFormat != null) 'bank_format': bankFormat,
      if (extractionSpecJson != null)
        'extraction_spec_json': extractionSpecJson,
      if (structuralPreview != null) 'structural_preview': structuralPreview,
      if (templateVersion != null) 'template_version': templateVersion,
      if (templateGroupId != null) 'template_group_id': templateGroupId,
      if (supersededTemplateId != null)
        'superseded_template_id': supersededTemplateId,
      if (lifecycleStatus != null) 'lifecycle_status': lifecycleStatus,
      if (source != null) 'source': source,
      if (successCount != null) 'success_count': successCount,
      if (failureCount != null) 'failure_count': failureCount,
      if (consecutiveFailureCount != null)
        'consecutive_failure_count': consecutiveFailureCount,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (approvedAt != null) 'approved_at': approvedAt,
      if (suspendedAt != null) 'suspended_at': suspendedAt,
      if (retiredAt != null) 'retired_at': retiredAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnedSmsTemplatesCompanion copyWith({
    Value<String>? id,
    Value<String>? ownerUserId,
    Value<String?>? associatedAccountId,
    Value<String>? templateFingerprint,
    Value<String>? bankFormat,
    Value<String>? extractionSpecJson,
    Value<String>? structuralPreview,
    Value<int>? templateVersion,
    Value<String>? templateGroupId,
    Value<String?>? supersededTemplateId,
    Value<String>? lifecycleStatus,
    Value<String>? source,
    Value<int>? successCount,
    Value<int>? failureCount,
    Value<int>? consecutiveFailureCount,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? approvedAt,
    Value<int?>? suspendedAt,
    Value<int?>? retiredAt,
    Value<int>? rowid,
  }) {
    return LearnedSmsTemplatesCompanion(
      id: id ?? this.id,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      associatedAccountId: associatedAccountId ?? this.associatedAccountId,
      templateFingerprint: templateFingerprint ?? this.templateFingerprint,
      bankFormat: bankFormat ?? this.bankFormat,
      extractionSpecJson: extractionSpecJson ?? this.extractionSpecJson,
      structuralPreview: structuralPreview ?? this.structuralPreview,
      templateVersion: templateVersion ?? this.templateVersion,
      templateGroupId: templateGroupId ?? this.templateGroupId,
      supersededTemplateId: supersededTemplateId ?? this.supersededTemplateId,
      lifecycleStatus: lifecycleStatus ?? this.lifecycleStatus,
      source: source ?? this.source,
      successCount: successCount ?? this.successCount,
      failureCount: failureCount ?? this.failureCount,
      consecutiveFailureCount:
          consecutiveFailureCount ?? this.consecutiveFailureCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      approvedAt: approvedAt ?? this.approvedAt,
      suspendedAt: suspendedAt ?? this.suspendedAt,
      retiredAt: retiredAt ?? this.retiredAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (ownerUserId.present) {
      map['owner_user_id'] = Variable<String>(ownerUserId.value);
    }
    if (associatedAccountId.present) {
      map['associated_account_id'] = Variable<String>(
        associatedAccountId.value,
      );
    }
    if (templateFingerprint.present) {
      map['template_fingerprint'] = Variable<String>(templateFingerprint.value);
    }
    if (bankFormat.present) {
      map['bank_format'] = Variable<String>(bankFormat.value);
    }
    if (extractionSpecJson.present) {
      map['extraction_spec_json'] = Variable<String>(extractionSpecJson.value);
    }
    if (structuralPreview.present) {
      map['structural_preview'] = Variable<String>(structuralPreview.value);
    }
    if (templateVersion.present) {
      map['template_version'] = Variable<int>(templateVersion.value);
    }
    if (templateGroupId.present) {
      map['template_group_id'] = Variable<String>(templateGroupId.value);
    }
    if (supersededTemplateId.present) {
      map['superseded_template_id'] = Variable<String>(
        supersededTemplateId.value,
      );
    }
    if (lifecycleStatus.present) {
      map['lifecycle_status'] = Variable<String>(lifecycleStatus.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (successCount.present) {
      map['success_count'] = Variable<int>(successCount.value);
    }
    if (failureCount.present) {
      map['failure_count'] = Variable<int>(failureCount.value);
    }
    if (consecutiveFailureCount.present) {
      map['consecutive_failure_count'] = Variable<int>(
        consecutiveFailureCount.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (approvedAt.present) {
      map['approved_at'] = Variable<int>(approvedAt.value);
    }
    if (suspendedAt.present) {
      map['suspended_at'] = Variable<int>(suspendedAt.value);
    }
    if (retiredAt.present) {
      map['retired_at'] = Variable<int>(retiredAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnedSmsTemplatesCompanion(')
          ..write('id: $id, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('associatedAccountId: $associatedAccountId, ')
          ..write('templateFingerprint: $templateFingerprint, ')
          ..write('bankFormat: $bankFormat, ')
          ..write('extractionSpecJson: $extractionSpecJson, ')
          ..write('structuralPreview: $structuralPreview, ')
          ..write('templateVersion: $templateVersion, ')
          ..write('templateGroupId: $templateGroupId, ')
          ..write('supersededTemplateId: $supersededTemplateId, ')
          ..write('lifecycleStatus: $lifecycleStatus, ')
          ..write('source: $source, ')
          ..write('successCount: $successCount, ')
          ..write('failureCount: $failureCount, ')
          ..write('consecutiveFailureCount: $consecutiveFailureCount, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('approvedAt: $approvedAt, ')
          ..write('suspendedAt: $suspendedAt, ')
          ..write('retiredAt: $retiredAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MonthlyBudgetPlansTable extends MonthlyBudgetPlans
    with TableInfo<$MonthlyBudgetPlansTable, MonthlyBudgetPlanEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MonthlyBudgetPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _monthKeyMeta = const VerificationMeta(
    'monthKey',
  );
  @override
  late final GeneratedColumn<String> monthKey = GeneratedColumn<String>(
    'month_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  @override
  late final GeneratedColumn<int> year = GeneratedColumn<int>(
    'year',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<int> month = GeneratedColumn<int>(
    'month',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('LKR'),
  );
  static const VerificationMeta _monthlyIncomeMinorMeta =
      const VerificationMeta('monthlyIncomeMinor');
  @override
  late final GeneratedColumn<int> monthlyIncomeMinor = GeneratedColumn<int>(
    'monthly_income_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    monthKey,
    year,
    month,
    currencyCode,
    monthlyIncomeMinor,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'monthly_budget_plans';
  @override
  VerificationContext validateIntegrity(
    Insertable<MonthlyBudgetPlanEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('month_key')) {
      context.handle(
        _monthKeyMeta,
        monthKey.isAcceptableOrUnknown(data['month_key']!, _monthKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_monthKeyMeta);
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    } else if (isInserting) {
      context.missing(_yearMeta);
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    } else if (isInserting) {
      context.missing(_monthMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('monthly_income_minor')) {
      context.handle(
        _monthlyIncomeMinorMeta,
        monthlyIncomeMinor.isAcceptableOrUnknown(
          data['monthly_income_minor']!,
          _monthlyIncomeMinorMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {monthKey};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {year, month},
  ];
  @override
  MonthlyBudgetPlanEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MonthlyBudgetPlanEntry(
      monthKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month_key'],
      )!,
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}year'],
      )!,
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}month'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      monthlyIncomeMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}monthly_income_minor'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $MonthlyBudgetPlansTable createAlias(String alias) {
    return $MonthlyBudgetPlansTable(attachedDatabase, alias);
  }
}

class MonthlyBudgetPlanEntry extends DataClass
    implements Insertable<MonthlyBudgetPlanEntry> {
  final String monthKey;
  final int year;
  final int month;
  final String currencyCode;
  final int? monthlyIncomeMinor;
  final int createdAt;
  final int updatedAt;
  const MonthlyBudgetPlanEntry({
    required this.monthKey,
    required this.year,
    required this.month,
    required this.currencyCode,
    this.monthlyIncomeMinor,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['month_key'] = Variable<String>(monthKey);
    map['year'] = Variable<int>(year);
    map['month'] = Variable<int>(month);
    map['currency_code'] = Variable<String>(currencyCode);
    if (!nullToAbsent || monthlyIncomeMinor != null) {
      map['monthly_income_minor'] = Variable<int>(monthlyIncomeMinor);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  MonthlyBudgetPlansCompanion toCompanion(bool nullToAbsent) {
    return MonthlyBudgetPlansCompanion(
      monthKey: Value(monthKey),
      year: Value(year),
      month: Value(month),
      currencyCode: Value(currencyCode),
      monthlyIncomeMinor: monthlyIncomeMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(monthlyIncomeMinor),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory MonthlyBudgetPlanEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MonthlyBudgetPlanEntry(
      monthKey: serializer.fromJson<String>(json['monthKey']),
      year: serializer.fromJson<int>(json['year']),
      month: serializer.fromJson<int>(json['month']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      monthlyIncomeMinor: serializer.fromJson<int?>(json['monthlyIncomeMinor']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'monthKey': serializer.toJson<String>(monthKey),
      'year': serializer.toJson<int>(year),
      'month': serializer.toJson<int>(month),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'monthlyIncomeMinor': serializer.toJson<int?>(monthlyIncomeMinor),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  MonthlyBudgetPlanEntry copyWith({
    String? monthKey,
    int? year,
    int? month,
    String? currencyCode,
    Value<int?> monthlyIncomeMinor = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => MonthlyBudgetPlanEntry(
    monthKey: monthKey ?? this.monthKey,
    year: year ?? this.year,
    month: month ?? this.month,
    currencyCode: currencyCode ?? this.currencyCode,
    monthlyIncomeMinor: monthlyIncomeMinor.present
        ? monthlyIncomeMinor.value
        : this.monthlyIncomeMinor,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MonthlyBudgetPlanEntry copyWithCompanion(MonthlyBudgetPlansCompanion data) {
    return MonthlyBudgetPlanEntry(
      monthKey: data.monthKey.present ? data.monthKey.value : this.monthKey,
      year: data.year.present ? data.year.value : this.year,
      month: data.month.present ? data.month.value : this.month,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      monthlyIncomeMinor: data.monthlyIncomeMinor.present
          ? data.monthlyIncomeMinor.value
          : this.monthlyIncomeMinor,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyBudgetPlanEntry(')
          ..write('monthKey: $monthKey, ')
          ..write('year: $year, ')
          ..write('month: $month, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('monthlyIncomeMinor: $monthlyIncomeMinor, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    monthKey,
    year,
    month,
    currencyCode,
    monthlyIncomeMinor,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MonthlyBudgetPlanEntry &&
          other.monthKey == this.monthKey &&
          other.year == this.year &&
          other.month == this.month &&
          other.currencyCode == this.currencyCode &&
          other.monthlyIncomeMinor == this.monthlyIncomeMinor &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class MonthlyBudgetPlansCompanion
    extends UpdateCompanion<MonthlyBudgetPlanEntry> {
  final Value<String> monthKey;
  final Value<int> year;
  final Value<int> month;
  final Value<String> currencyCode;
  final Value<int?> monthlyIncomeMinor;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const MonthlyBudgetPlansCompanion({
    this.monthKey = const Value.absent(),
    this.year = const Value.absent(),
    this.month = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.monthlyIncomeMinor = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MonthlyBudgetPlansCompanion.insert({
    required String monthKey,
    required int year,
    required int month,
    this.currencyCode = const Value.absent(),
    this.monthlyIncomeMinor = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : monthKey = Value(monthKey),
       year = Value(year),
       month = Value(month),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MonthlyBudgetPlanEntry> custom({
    Expression<String>? monthKey,
    Expression<int>? year,
    Expression<int>? month,
    Expression<String>? currencyCode,
    Expression<int>? monthlyIncomeMinor,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (monthKey != null) 'month_key': monthKey,
      if (year != null) 'year': year,
      if (month != null) 'month': month,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (monthlyIncomeMinor != null)
        'monthly_income_minor': monthlyIncomeMinor,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MonthlyBudgetPlansCompanion copyWith({
    Value<String>? monthKey,
    Value<int>? year,
    Value<int>? month,
    Value<String>? currencyCode,
    Value<int?>? monthlyIncomeMinor,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return MonthlyBudgetPlansCompanion(
      monthKey: monthKey ?? this.monthKey,
      year: year ?? this.year,
      month: month ?? this.month,
      currencyCode: currencyCode ?? this.currencyCode,
      monthlyIncomeMinor: monthlyIncomeMinor ?? this.monthlyIncomeMinor,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (monthKey.present) {
      map['month_key'] = Variable<String>(monthKey.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (month.present) {
      map['month'] = Variable<int>(month.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (monthlyIncomeMinor.present) {
      map['monthly_income_minor'] = Variable<int>(monthlyIncomeMinor.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyBudgetPlansCompanion(')
          ..write('monthKey: $monthKey, ')
          ..write('year: $year, ')
          ..write('month: $month, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('monthlyIncomeMinor: $monthlyIncomeMinor, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MonthlyCategoryAllocationsTable extends MonthlyCategoryAllocations
    with
        TableInfo<
          $MonthlyCategoryAllocationsTable,
          MonthlyCategoryAllocationEntry
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MonthlyCategoryAllocationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _monthKeyMeta = const VerificationMeta(
    'monthKey',
  );
  @override
  late final GeneratedColumn<String> monthKey = GeneratedColumn<String>(
    'month_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES monthly_budget_plans (month_key) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES category_entries (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _assignedMinorMeta = const VerificationMeta(
    'assignedMinor',
  );
  @override
  late final GeneratedColumn<int> assignedMinor = GeneratedColumn<int>(
    'assigned_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    monthKey,
    categoryId,
    assignedMinor,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'monthly_category_allocations';
  @override
  VerificationContext validateIntegrity(
    Insertable<MonthlyCategoryAllocationEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('month_key')) {
      context.handle(
        _monthKeyMeta,
        monthKey.isAcceptableOrUnknown(data['month_key']!, _monthKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_monthKeyMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('assigned_minor')) {
      context.handle(
        _assignedMinorMeta,
        assignedMinor.isAcceptableOrUnknown(
          data['assigned_minor']!,
          _assignedMinorMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {monthKey, categoryId};
  @override
  MonthlyCategoryAllocationEntry map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MonthlyCategoryAllocationEntry(
      monthKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month_key'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      )!,
      assignedMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}assigned_minor'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $MonthlyCategoryAllocationsTable createAlias(String alias) {
    return $MonthlyCategoryAllocationsTable(attachedDatabase, alias);
  }
}

class MonthlyCategoryAllocationEntry extends DataClass
    implements Insertable<MonthlyCategoryAllocationEntry> {
  final String monthKey;
  final String categoryId;
  final int assignedMinor;
  final int updatedAt;
  const MonthlyCategoryAllocationEntry({
    required this.monthKey,
    required this.categoryId,
    required this.assignedMinor,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['month_key'] = Variable<String>(monthKey);
    map['category_id'] = Variable<String>(categoryId);
    map['assigned_minor'] = Variable<int>(assignedMinor);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  MonthlyCategoryAllocationsCompanion toCompanion(bool nullToAbsent) {
    return MonthlyCategoryAllocationsCompanion(
      monthKey: Value(monthKey),
      categoryId: Value(categoryId),
      assignedMinor: Value(assignedMinor),
      updatedAt: Value(updatedAt),
    );
  }

  factory MonthlyCategoryAllocationEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MonthlyCategoryAllocationEntry(
      monthKey: serializer.fromJson<String>(json['monthKey']),
      categoryId: serializer.fromJson<String>(json['categoryId']),
      assignedMinor: serializer.fromJson<int>(json['assignedMinor']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'monthKey': serializer.toJson<String>(monthKey),
      'categoryId': serializer.toJson<String>(categoryId),
      'assignedMinor': serializer.toJson<int>(assignedMinor),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  MonthlyCategoryAllocationEntry copyWith({
    String? monthKey,
    String? categoryId,
    int? assignedMinor,
    int? updatedAt,
  }) => MonthlyCategoryAllocationEntry(
    monthKey: monthKey ?? this.monthKey,
    categoryId: categoryId ?? this.categoryId,
    assignedMinor: assignedMinor ?? this.assignedMinor,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MonthlyCategoryAllocationEntry copyWithCompanion(
    MonthlyCategoryAllocationsCompanion data,
  ) {
    return MonthlyCategoryAllocationEntry(
      monthKey: data.monthKey.present ? data.monthKey.value : this.monthKey,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      assignedMinor: data.assignedMinor.present
          ? data.assignedMinor.value
          : this.assignedMinor,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyCategoryAllocationEntry(')
          ..write('monthKey: $monthKey, ')
          ..write('categoryId: $categoryId, ')
          ..write('assignedMinor: $assignedMinor, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(monthKey, categoryId, assignedMinor, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MonthlyCategoryAllocationEntry &&
          other.monthKey == this.monthKey &&
          other.categoryId == this.categoryId &&
          other.assignedMinor == this.assignedMinor &&
          other.updatedAt == this.updatedAt);
}

class MonthlyCategoryAllocationsCompanion
    extends UpdateCompanion<MonthlyCategoryAllocationEntry> {
  final Value<String> monthKey;
  final Value<String> categoryId;
  final Value<int> assignedMinor;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const MonthlyCategoryAllocationsCompanion({
    this.monthKey = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.assignedMinor = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MonthlyCategoryAllocationsCompanion.insert({
    required String monthKey,
    required String categoryId,
    this.assignedMinor = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : monthKey = Value(monthKey),
       categoryId = Value(categoryId),
       updatedAt = Value(updatedAt);
  static Insertable<MonthlyCategoryAllocationEntry> custom({
    Expression<String>? monthKey,
    Expression<String>? categoryId,
    Expression<int>? assignedMinor,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (monthKey != null) 'month_key': monthKey,
      if (categoryId != null) 'category_id': categoryId,
      if (assignedMinor != null) 'assigned_minor': assignedMinor,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MonthlyCategoryAllocationsCompanion copyWith({
    Value<String>? monthKey,
    Value<String>? categoryId,
    Value<int>? assignedMinor,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return MonthlyCategoryAllocationsCompanion(
      monthKey: monthKey ?? this.monthKey,
      categoryId: categoryId ?? this.categoryId,
      assignedMinor: assignedMinor ?? this.assignedMinor,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (monthKey.present) {
      map['month_key'] = Variable<String>(monthKey.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (assignedMinor.present) {
      map['assigned_minor'] = Variable<int>(assignedMinor.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyCategoryAllocationsCompanion(')
          ..write('monthKey: $monthKey, ')
          ..write('categoryId: $categoryId, ')
          ..write('assignedMinor: $assignedMinor, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MonthlyFixedBillsTable extends MonthlyFixedBills
    with TableInfo<$MonthlyFixedBillsTable, MonthlyFixedBillEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MonthlyFixedBillsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _monthKeyMeta = const VerificationMeta(
    'monthKey',
  );
  @override
  late final GeneratedColumn<String> monthKey = GeneratedColumn<String>(
    'month_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES monthly_budget_plans (month_key) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _billerNameMeta = const VerificationMeta(
    'billerName',
  );
  @override
  late final GeneratedColumn<String> billerName = GeneratedColumn<String>(
    'biller_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _dueDayOfMonthMeta = const VerificationMeta(
    'dueDayOfMonth',
  );
  @override
  late final GeneratedColumn<int> dueDayOfMonth = GeneratedColumn<int>(
    'due_day_of_month',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _categoryLabelMeta = const VerificationMeta(
    'categoryLabel',
  );
  @override
  late final GeneratedColumn<String> categoryLabel = GeneratedColumn<String>(
    'category_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Other'),
  );
  static const VerificationMeta _iconNameMeta = const VerificationMeta(
    'iconName',
  );
  @override
  late final GeneratedColumn<String> iconName = GeneratedColumn<String>(
    'icon_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _badgeBackgroundHexMeta =
      const VerificationMeta('badgeBackgroundHex');
  @override
  late final GeneratedColumn<String> badgeBackgroundHex =
      GeneratedColumn<String>(
        'badge_background_hex',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _iconColorHexMeta = const VerificationMeta(
    'iconColorHex',
  );
  @override
  late final GeneratedColumn<String> iconColorHex = GeneratedColumn<String>(
    'icon_color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    monthKey,
    id,
    name,
    billerName,
    dueDayOfMonth,
    categoryLabel,
    iconName,
    colorHex,
    badgeBackgroundHex,
    iconColorHex,
    amountMinor,
    sortOrder,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'monthly_fixed_bills';
  @override
  VerificationContext validateIntegrity(
    Insertable<MonthlyFixedBillEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('month_key')) {
      context.handle(
        _monthKeyMeta,
        monthKey.isAcceptableOrUnknown(data['month_key']!, _monthKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_monthKeyMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('biller_name')) {
      context.handle(
        _billerNameMeta,
        billerName.isAcceptableOrUnknown(data['biller_name']!, _billerNameMeta),
      );
    }
    if (data.containsKey('due_day_of_month')) {
      context.handle(
        _dueDayOfMonthMeta,
        dueDayOfMonth.isAcceptableOrUnknown(
          data['due_day_of_month']!,
          _dueDayOfMonthMeta,
        ),
      );
    }
    if (data.containsKey('category_label')) {
      context.handle(
        _categoryLabelMeta,
        categoryLabel.isAcceptableOrUnknown(
          data['category_label']!,
          _categoryLabelMeta,
        ),
      );
    }
    if (data.containsKey('icon_name')) {
      context.handle(
        _iconNameMeta,
        iconName.isAcceptableOrUnknown(data['icon_name']!, _iconNameMeta),
      );
    } else if (isInserting) {
      context.missing(_iconNameMeta);
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    } else if (isInserting) {
      context.missing(_colorHexMeta);
    }
    if (data.containsKey('badge_background_hex')) {
      context.handle(
        _badgeBackgroundHexMeta,
        badgeBackgroundHex.isAcceptableOrUnknown(
          data['badge_background_hex']!,
          _badgeBackgroundHexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_badgeBackgroundHexMeta);
    }
    if (data.containsKey('icon_color_hex')) {
      context.handle(
        _iconColorHexMeta,
        iconColorHex.isAcceptableOrUnknown(
          data['icon_color_hex']!,
          _iconColorHexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_iconColorHexMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {monthKey, id};
  @override
  MonthlyFixedBillEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MonthlyFixedBillEntry(
      monthKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}month_key'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      billerName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}biller_name'],
      )!,
      dueDayOfMonth: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_day_of_month'],
      )!,
      categoryLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_label'],
      )!,
      iconName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_name'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      )!,
      badgeBackgroundHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}badge_background_hex'],
      )!,
      iconColorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_color_hex'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $MonthlyFixedBillsTable createAlias(String alias) {
    return $MonthlyFixedBillsTable(attachedDatabase, alias);
  }
}

class MonthlyFixedBillEntry extends DataClass
    implements Insertable<MonthlyFixedBillEntry> {
  final String monthKey;
  final String id;
  final String name;
  final String billerName;
  final int dueDayOfMonth;
  final String categoryLabel;
  final String iconName;
  final String colorHex;
  final String badgeBackgroundHex;
  final String iconColorHex;
  final int amountMinor;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  const MonthlyFixedBillEntry({
    required this.monthKey,
    required this.id,
    required this.name,
    required this.billerName,
    required this.dueDayOfMonth,
    required this.categoryLabel,
    required this.iconName,
    required this.colorHex,
    required this.badgeBackgroundHex,
    required this.iconColorHex,
    required this.amountMinor,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['month_key'] = Variable<String>(monthKey);
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['biller_name'] = Variable<String>(billerName);
    map['due_day_of_month'] = Variable<int>(dueDayOfMonth);
    map['category_label'] = Variable<String>(categoryLabel);
    map['icon_name'] = Variable<String>(iconName);
    map['color_hex'] = Variable<String>(colorHex);
    map['badge_background_hex'] = Variable<String>(badgeBackgroundHex);
    map['icon_color_hex'] = Variable<String>(iconColorHex);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  MonthlyFixedBillsCompanion toCompanion(bool nullToAbsent) {
    return MonthlyFixedBillsCompanion(
      monthKey: Value(monthKey),
      id: Value(id),
      name: Value(name),
      billerName: Value(billerName),
      dueDayOfMonth: Value(dueDayOfMonth),
      categoryLabel: Value(categoryLabel),
      iconName: Value(iconName),
      colorHex: Value(colorHex),
      badgeBackgroundHex: Value(badgeBackgroundHex),
      iconColorHex: Value(iconColorHex),
      amountMinor: Value(amountMinor),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory MonthlyFixedBillEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MonthlyFixedBillEntry(
      monthKey: serializer.fromJson<String>(json['monthKey']),
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      billerName: serializer.fromJson<String>(json['billerName']),
      dueDayOfMonth: serializer.fromJson<int>(json['dueDayOfMonth']),
      categoryLabel: serializer.fromJson<String>(json['categoryLabel']),
      iconName: serializer.fromJson<String>(json['iconName']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      badgeBackgroundHex: serializer.fromJson<String>(
        json['badgeBackgroundHex'],
      ),
      iconColorHex: serializer.fromJson<String>(json['iconColorHex']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'monthKey': serializer.toJson<String>(monthKey),
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'billerName': serializer.toJson<String>(billerName),
      'dueDayOfMonth': serializer.toJson<int>(dueDayOfMonth),
      'categoryLabel': serializer.toJson<String>(categoryLabel),
      'iconName': serializer.toJson<String>(iconName),
      'colorHex': serializer.toJson<String>(colorHex),
      'badgeBackgroundHex': serializer.toJson<String>(badgeBackgroundHex),
      'iconColorHex': serializer.toJson<String>(iconColorHex),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  MonthlyFixedBillEntry copyWith({
    String? monthKey,
    String? id,
    String? name,
    String? billerName,
    int? dueDayOfMonth,
    String? categoryLabel,
    String? iconName,
    String? colorHex,
    String? badgeBackgroundHex,
    String? iconColorHex,
    int? amountMinor,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
  }) => MonthlyFixedBillEntry(
    monthKey: monthKey ?? this.monthKey,
    id: id ?? this.id,
    name: name ?? this.name,
    billerName: billerName ?? this.billerName,
    dueDayOfMonth: dueDayOfMonth ?? this.dueDayOfMonth,
    categoryLabel: categoryLabel ?? this.categoryLabel,
    iconName: iconName ?? this.iconName,
    colorHex: colorHex ?? this.colorHex,
    badgeBackgroundHex: badgeBackgroundHex ?? this.badgeBackgroundHex,
    iconColorHex: iconColorHex ?? this.iconColorHex,
    amountMinor: amountMinor ?? this.amountMinor,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MonthlyFixedBillEntry copyWithCompanion(MonthlyFixedBillsCompanion data) {
    return MonthlyFixedBillEntry(
      monthKey: data.monthKey.present ? data.monthKey.value : this.monthKey,
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      billerName: data.billerName.present
          ? data.billerName.value
          : this.billerName,
      dueDayOfMonth: data.dueDayOfMonth.present
          ? data.dueDayOfMonth.value
          : this.dueDayOfMonth,
      categoryLabel: data.categoryLabel.present
          ? data.categoryLabel.value
          : this.categoryLabel,
      iconName: data.iconName.present ? data.iconName.value : this.iconName,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      badgeBackgroundHex: data.badgeBackgroundHex.present
          ? data.badgeBackgroundHex.value
          : this.badgeBackgroundHex,
      iconColorHex: data.iconColorHex.present
          ? data.iconColorHex.value
          : this.iconColorHex,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyFixedBillEntry(')
          ..write('monthKey: $monthKey, ')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('billerName: $billerName, ')
          ..write('dueDayOfMonth: $dueDayOfMonth, ')
          ..write('categoryLabel: $categoryLabel, ')
          ..write('iconName: $iconName, ')
          ..write('colorHex: $colorHex, ')
          ..write('badgeBackgroundHex: $badgeBackgroundHex, ')
          ..write('iconColorHex: $iconColorHex, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    monthKey,
    id,
    name,
    billerName,
    dueDayOfMonth,
    categoryLabel,
    iconName,
    colorHex,
    badgeBackgroundHex,
    iconColorHex,
    amountMinor,
    sortOrder,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MonthlyFixedBillEntry &&
          other.monthKey == this.monthKey &&
          other.id == this.id &&
          other.name == this.name &&
          other.billerName == this.billerName &&
          other.dueDayOfMonth == this.dueDayOfMonth &&
          other.categoryLabel == this.categoryLabel &&
          other.iconName == this.iconName &&
          other.colorHex == this.colorHex &&
          other.badgeBackgroundHex == this.badgeBackgroundHex &&
          other.iconColorHex == this.iconColorHex &&
          other.amountMinor == this.amountMinor &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class MonthlyFixedBillsCompanion
    extends UpdateCompanion<MonthlyFixedBillEntry> {
  final Value<String> monthKey;
  final Value<String> id;
  final Value<String> name;
  final Value<String> billerName;
  final Value<int> dueDayOfMonth;
  final Value<String> categoryLabel;
  final Value<String> iconName;
  final Value<String> colorHex;
  final Value<String> badgeBackgroundHex;
  final Value<String> iconColorHex;
  final Value<int> amountMinor;
  final Value<int> sortOrder;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const MonthlyFixedBillsCompanion({
    this.monthKey = const Value.absent(),
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.billerName = const Value.absent(),
    this.dueDayOfMonth = const Value.absent(),
    this.categoryLabel = const Value.absent(),
    this.iconName = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.badgeBackgroundHex = const Value.absent(),
    this.iconColorHex = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MonthlyFixedBillsCompanion.insert({
    required String monthKey,
    required String id,
    required String name,
    this.billerName = const Value.absent(),
    this.dueDayOfMonth = const Value.absent(),
    this.categoryLabel = const Value.absent(),
    required String iconName,
    required String colorHex,
    required String badgeBackgroundHex,
    required String iconColorHex,
    this.amountMinor = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : monthKey = Value(monthKey),
       id = Value(id),
       name = Value(name),
       iconName = Value(iconName),
       colorHex = Value(colorHex),
       badgeBackgroundHex = Value(badgeBackgroundHex),
       iconColorHex = Value(iconColorHex),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MonthlyFixedBillEntry> custom({
    Expression<String>? monthKey,
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? billerName,
    Expression<int>? dueDayOfMonth,
    Expression<String>? categoryLabel,
    Expression<String>? iconName,
    Expression<String>? colorHex,
    Expression<String>? badgeBackgroundHex,
    Expression<String>? iconColorHex,
    Expression<int>? amountMinor,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (monthKey != null) 'month_key': monthKey,
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (billerName != null) 'biller_name': billerName,
      if (dueDayOfMonth != null) 'due_day_of_month': dueDayOfMonth,
      if (categoryLabel != null) 'category_label': categoryLabel,
      if (iconName != null) 'icon_name': iconName,
      if (colorHex != null) 'color_hex': colorHex,
      if (badgeBackgroundHex != null)
        'badge_background_hex': badgeBackgroundHex,
      if (iconColorHex != null) 'icon_color_hex': iconColorHex,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MonthlyFixedBillsCompanion copyWith({
    Value<String>? monthKey,
    Value<String>? id,
    Value<String>? name,
    Value<String>? billerName,
    Value<int>? dueDayOfMonth,
    Value<String>? categoryLabel,
    Value<String>? iconName,
    Value<String>? colorHex,
    Value<String>? badgeBackgroundHex,
    Value<String>? iconColorHex,
    Value<int>? amountMinor,
    Value<int>? sortOrder,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return MonthlyFixedBillsCompanion(
      monthKey: monthKey ?? this.monthKey,
      id: id ?? this.id,
      name: name ?? this.name,
      billerName: billerName ?? this.billerName,
      dueDayOfMonth: dueDayOfMonth ?? this.dueDayOfMonth,
      categoryLabel: categoryLabel ?? this.categoryLabel,
      iconName: iconName ?? this.iconName,
      colorHex: colorHex ?? this.colorHex,
      badgeBackgroundHex: badgeBackgroundHex ?? this.badgeBackgroundHex,
      iconColorHex: iconColorHex ?? this.iconColorHex,
      amountMinor: amountMinor ?? this.amountMinor,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (monthKey.present) {
      map['month_key'] = Variable<String>(monthKey.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (billerName.present) {
      map['biller_name'] = Variable<String>(billerName.value);
    }
    if (dueDayOfMonth.present) {
      map['due_day_of_month'] = Variable<int>(dueDayOfMonth.value);
    }
    if (categoryLabel.present) {
      map['category_label'] = Variable<String>(categoryLabel.value);
    }
    if (iconName.present) {
      map['icon_name'] = Variable<String>(iconName.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (badgeBackgroundHex.present) {
      map['badge_background_hex'] = Variable<String>(badgeBackgroundHex.value);
    }
    if (iconColorHex.present) {
      map['icon_color_hex'] = Variable<String>(iconColorHex.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MonthlyFixedBillsCompanion(')
          ..write('monthKey: $monthKey, ')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('billerName: $billerName, ')
          ..write('dueDayOfMonth: $dueDayOfMonth, ')
          ..write('categoryLabel: $categoryLabel, ')
          ..write('iconName: $iconName, ')
          ..write('colorHex: $colorHex, ')
          ..write('badgeBackgroundHex: $badgeBackgroundHex, ')
          ..write('iconColorHex: $iconColorHex, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $AccountEntriesTable accountEntries = $AccountEntriesTable(this);
  late final $SmsSyncSettingEntriesTable smsSyncSettingEntries =
      $SmsSyncSettingEntriesTable(this);
  late final $SmsAccountMappingsTable smsAccountMappings =
      $SmsAccountMappingsTable(this);
  late final $PendingSmsTransactionsTable pendingSmsTransactions =
      $PendingSmsTransactionsTable(this);
  late final $TransactionEntriesTable transactionEntries =
      $TransactionEntriesTable(this);
  late final $CategoryEntriesTable categoryEntries = $CategoryEntriesTable(
    this,
  );
  late final $LearnedSmsTemplatesTable learnedSmsTemplates =
      $LearnedSmsTemplatesTable(this);
  late final $MonthlyBudgetPlansTable monthlyBudgetPlans =
      $MonthlyBudgetPlansTable(this);
  late final $MonthlyCategoryAllocationsTable monthlyCategoryAllocations =
      $MonthlyCategoryAllocationsTable(this);
  late final $MonthlyFixedBillsTable monthlyFixedBills =
      $MonthlyFixedBillsTable(this);
  late final Index idxTxnAccountOccurred = Index(
    'idx_txn_account_occurred',
    'CREATE INDEX idx_txn_account_occurred ON transaction_entries (account_id, occurred_at)',
  );
  late final Index idxLearnedTemplatesOwnerBankStatus = Index(
    'idx_learned_templates_owner_bank_status',
    'CREATE INDEX idx_learned_templates_owner_bank_status ON learned_sms_templates (owner_user_id, bank_format, lifecycle_status)',
  );
  late final Index idxLearnedTemplatesBankStatus = Index(
    'idx_learned_templates_bank_status',
    'CREATE INDEX idx_learned_templates_bank_status ON learned_sms_templates (bank_format, lifecycle_status)',
  );
  late final Index idxLearnedTemplatesGroupVersion = Index(
    'idx_learned_templates_group_version',
    'CREATE INDEX idx_learned_templates_group_version ON learned_sms_templates (template_group_id, template_version)',
  );
  late final Index idxBudgetAllocationsMonth = Index(
    'idx_budget_allocations_month',
    'CREATE INDEX idx_budget_allocations_month ON monthly_category_allocations (month_key)',
  );
  late final Index idxBudgetFixedBillsMonth = Index(
    'idx_budget_fixed_bills_month',
    'CREATE INDEX idx_budget_fixed_bills_month ON monthly_fixed_bills (month_key)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    accountEntries,
    smsSyncSettingEntries,
    smsAccountMappings,
    pendingSmsTransactions,
    transactionEntries,
    categoryEntries,
    learnedSmsTemplates,
    monthlyBudgetPlans,
    monthlyCategoryAllocations,
    monthlyFixedBills,
    idxTxnAccountOccurred,
    idxLearnedTemplatesOwnerBankStatus,
    idxLearnedTemplatesBankStatus,
    idxLearnedTemplatesGroupVersion,
    idxBudgetAllocationsMonth,
    idxBudgetFixedBillsMonth,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'account_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('sms_account_mappings', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'account_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('pending_sms_transactions', kind: UpdateKind.update),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'pending_sms_transactions',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('transaction_entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'account_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('learned_sms_templates', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'monthly_budget_plans',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('monthly_category_allocations', kind: UpdateKind.delete),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'category_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('monthly_category_allocations', kind: UpdateKind.delete),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'monthly_budget_plans',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('monthly_fixed_bills', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$AccountEntriesTableCreateCompanionBuilder =
    AccountEntriesCompanion Function({
      required String id,
      required String name,
      Value<String?> subtitle,
      required int color,
      required double balance,
      Value<int> balanceMinor,
      required String currency,
      required String type,
      Value<int> transactionCount,
      Value<bool> isPrimary,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$AccountEntriesTableUpdateCompanionBuilder =
    AccountEntriesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String?> subtitle,
      Value<int> color,
      Value<double> balance,
      Value<int> balanceMinor,
      Value<String> currency,
      Value<String> type,
      Value<int> transactionCount,
      Value<bool> isPrimary,
      Value<int> createdAt,
      Value<int> rowid,
    });

final class $$AccountEntriesTableReferences
    extends BaseReferences<_$AppDatabase, $AccountEntriesTable, AccountEntry> {
  $$AccountEntriesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $SmsAccountMappingsTable,
    List<SmsAccountMappingEntry>
  >
  _smsAccountMappingsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.smsAccountMappings,
        aliasName: 'account_entries__id__sms_account_mappings__account_id',
      );

  $$SmsAccountMappingsTableProcessedTableManager get smsAccountMappingsRefs {
    final manager = $$SmsAccountMappingsTableTableManager(
      $_db,
      $_db.smsAccountMappings,
    ).filter((f) => f.accountId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _smsAccountMappingsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $PendingSmsTransactionsTable,
    List<PendingSmsTransactionEntry>
  >
  _pendingSmsTransactionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.pendingSmsTransactions,
        aliasName:
            'account_entries__id__pending_sms_transactions__matched_account_id',
      );

  $$PendingSmsTransactionsTableProcessedTableManager
  get pendingSmsTransactionsRefs {
    final manager =
        $$PendingSmsTransactionsTableTableManager(
          $_db,
          $_db.pendingSmsTransactions,
        ).filter(
          (f) => f.matchedAccountId.id.sqlEquals($_itemColumn<String>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _pendingSmsTransactionsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionEntriesTable, List<TransactionEntry>>
  _transactionEntriesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactionEntries,
        aliasName: 'account_entries__id__transaction_entries__account_id',
      );

  $$TransactionEntriesTableProcessedTableManager get transactionEntriesRefs {
    final manager = $$TransactionEntriesTableTableManager(
      $_db,
      $_db.transactionEntries,
    ).filter((f) => f.accountId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionEntriesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $LearnedSmsTemplatesTable,
    List<LearnedSmsTemplateEntry>
  >
  _learnedSmsTemplatesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.learnedSmsTemplates,
        aliasName:
            'account_entries__id__learned_sms_templates__associated_account_id',
      );

  $$LearnedSmsTemplatesTableProcessedTableManager get learnedSmsTemplatesRefs {
    final manager =
        $$LearnedSmsTemplatesTableTableManager(
          $_db,
          $_db.learnedSmsTemplates,
        ).filter(
          (f) =>
              f.associatedAccountId.id.sqlEquals($_itemColumn<String>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _learnedSmsTemplatesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $AccountEntriesTable> {
  $$AccountEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get balance => $composableBuilder(
    column: $table.balance,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get transactionCount => $composableBuilder(
    column: $table.transactionCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> smsAccountMappingsRefs(
    Expression<bool> Function($$SmsAccountMappingsTableFilterComposer f) f,
  ) {
    final $$SmsAccountMappingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.smsAccountMappings,
      getReferencedColumn: (t) => t.accountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SmsAccountMappingsTableFilterComposer(
            $db: $db,
            $table: $db.smsAccountMappings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> pendingSmsTransactionsRefs(
    Expression<bool> Function($$PendingSmsTransactionsTableFilterComposer f) f,
  ) {
    final $$PendingSmsTransactionsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.pendingSmsTransactions,
          getReferencedColumn: (t) => t.matchedAccountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$PendingSmsTransactionsTableFilterComposer(
                $db: $db,
                $table: $db.pendingSmsTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<bool> transactionEntriesRefs(
    Expression<bool> Function($$TransactionEntriesTableFilterComposer f) f,
  ) {
    final $$TransactionEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionEntries,
      getReferencedColumn: (t) => t.accountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionEntriesTableFilterComposer(
            $db: $db,
            $table: $db.transactionEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> learnedSmsTemplatesRefs(
    Expression<bool> Function($$LearnedSmsTemplatesTableFilterComposer f) f,
  ) {
    final $$LearnedSmsTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learnedSmsTemplates,
      getReferencedColumn: (t) => t.associatedAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearnedSmsTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.learnedSmsTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountEntriesTable> {
  $$AccountEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get balance => $composableBuilder(
    column: $table.balance,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get transactionCount => $composableBuilder(
    column: $table.transactionCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AccountEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountEntriesTable> {
  $$AccountEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get subtitle =>
      $composableBuilder(column: $table.subtitle, builder: (column) => column);

  GeneratedColumn<int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<double> get balance =>
      $composableBuilder(column: $table.balance, builder: (column) => column);

  GeneratedColumn<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get transactionCount => $composableBuilder(
    column: $table.transactionCount,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isPrimary =>
      $composableBuilder(column: $table.isPrimary, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> smsAccountMappingsRefs<T extends Object>(
    Expression<T> Function($$SmsAccountMappingsTableAnnotationComposer a) f,
  ) {
    final $$SmsAccountMappingsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.smsAccountMappings,
          getReferencedColumn: (t) => t.accountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$SmsAccountMappingsTableAnnotationComposer(
                $db: $db,
                $table: $db.smsAccountMappings,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> pendingSmsTransactionsRefs<T extends Object>(
    Expression<T> Function($$PendingSmsTransactionsTableAnnotationComposer a) f,
  ) {
    final $$PendingSmsTransactionsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.pendingSmsTransactions,
          getReferencedColumn: (t) => t.matchedAccountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$PendingSmsTransactionsTableAnnotationComposer(
                $db: $db,
                $table: $db.pendingSmsTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> transactionEntriesRefs<T extends Object>(
    Expression<T> Function($$TransactionEntriesTableAnnotationComposer a) f,
  ) {
    final $$TransactionEntriesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionEntries,
          getReferencedColumn: (t) => t.accountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionEntriesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionEntries,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> learnedSmsTemplatesRefs<T extends Object>(
    Expression<T> Function($$LearnedSmsTemplatesTableAnnotationComposer a) f,
  ) {
    final $$LearnedSmsTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.learnedSmsTemplates,
          getReferencedColumn: (t) => t.associatedAccountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$LearnedSmsTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.learnedSmsTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$AccountEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountEntriesTable,
          AccountEntry,
          $$AccountEntriesTableFilterComposer,
          $$AccountEntriesTableOrderingComposer,
          $$AccountEntriesTableAnnotationComposer,
          $$AccountEntriesTableCreateCompanionBuilder,
          $$AccountEntriesTableUpdateCompanionBuilder,
          (AccountEntry, $$AccountEntriesTableReferences),
          AccountEntry,
          PrefetchHooks Function({
            bool smsAccountMappingsRefs,
            bool pendingSmsTransactionsRefs,
            bool transactionEntriesRefs,
            bool learnedSmsTemplatesRefs,
          })
        > {
  $$AccountEntriesTableTableManager(
    _$AppDatabase db,
    $AccountEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> subtitle = const Value.absent(),
                Value<int> color = const Value.absent(),
                Value<double> balance = const Value.absent(),
                Value<int> balanceMinor = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<int> transactionCount = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountEntriesCompanion(
                id: id,
                name: name,
                subtitle: subtitle,
                color: color,
                balance: balance,
                balanceMinor: balanceMinor,
                currency: currency,
                type: type,
                transactionCount: transactionCount,
                isPrimary: isPrimary,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> subtitle = const Value.absent(),
                required int color,
                required double balance,
                Value<int> balanceMinor = const Value.absent(),
                required String currency,
                required String type,
                Value<int> transactionCount = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AccountEntriesCompanion.insert(
                id: id,
                name: name,
                subtitle: subtitle,
                color: color,
                balance: balance,
                balanceMinor: balanceMinor,
                currency: currency,
                type: type,
                transactionCount: transactionCount,
                isPrimary: isPrimary,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountEntriesTable, AccountEntry>(table),
                  $$AccountEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                smsAccountMappingsRefs = false,
                pendingSmsTransactionsRefs = false,
                transactionEntriesRefs = false,
                learnedSmsTemplatesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (smsAccountMappingsRefs) db.smsAccountMappings,
                    if (pendingSmsTransactionsRefs) db.pendingSmsTransactions,
                    if (transactionEntriesRefs) db.transactionEntries,
                    if (learnedSmsTemplatesRefs) db.learnedSmsTemplates,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (smsAccountMappingsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountEntry,
                          $AccountEntriesTable,
                          SmsAccountMappingEntry,
                          $SmsAccountMappingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountEntriesTableReferences
                              ._smsAccountMappingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).smsAccountMappingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'account_id',
                          typedResults: items,
                        ),
                      if (pendingSmsTransactionsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountEntry,
                          $AccountEntriesTable,
                          PendingSmsTransactionEntry,
                          $PendingSmsTransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountEntriesTableReferences
                              ._pendingSmsTransactionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).pendingSmsTransactionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'matched_account_id',
                          typedResults: items,
                        ),
                      if (transactionEntriesRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountEntry,
                          $AccountEntriesTable,
                          TransactionEntry,
                          $TransactionEntriesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountEntriesTableReferences
                              ._transactionEntriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).transactionEntriesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'account_id',
                          typedResults: items,
                        ),
                      if (learnedSmsTemplatesRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountEntry,
                          $AccountEntriesTable,
                          LearnedSmsTemplateEntry,
                          $LearnedSmsTemplatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountEntriesTableReferences
                              ._learnedSmsTemplatesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).learnedSmsTemplatesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'associated_account_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$AccountEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountEntriesTable,
      AccountEntry,
      $$AccountEntriesTableFilterComposer,
      $$AccountEntriesTableOrderingComposer,
      $$AccountEntriesTableAnnotationComposer,
      $$AccountEntriesTableCreateCompanionBuilder,
      $$AccountEntriesTableUpdateCompanionBuilder,
      (AccountEntry, $$AccountEntriesTableReferences),
      AccountEntry,
      PrefetchHooks Function({
        bool smsAccountMappingsRefs,
        bool pendingSmsTransactionsRefs,
        bool transactionEntriesRefs,
        bool learnedSmsTemplatesRefs,
      })
    >;
typedef $$SmsSyncSettingEntriesTableCreateCompanionBuilder =
    SmsSyncSettingEntriesCompanion Function({
      required String id,
      Value<bool> isEnabled,
      Value<String> syncMode,
      Value<double> minAutoSyncConfidence,
      Value<bool> bocEnabled,
      Value<bool> showPostRecordAlerts,
      Value<int> rawSmsRetentionDays,
      Value<int?> lastProcessedAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$SmsSyncSettingEntriesTableUpdateCompanionBuilder =
    SmsSyncSettingEntriesCompanion Function({
      Value<String> id,
      Value<bool> isEnabled,
      Value<String> syncMode,
      Value<double> minAutoSyncConfidence,
      Value<bool> bocEnabled,
      Value<bool> showPostRecordAlerts,
      Value<int> rawSmsRetentionDays,
      Value<int?> lastProcessedAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$SmsSyncSettingEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $SmsSyncSettingEntriesTable> {
  $$SmsSyncSettingEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncMode => $composableBuilder(
    column: $table.syncMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get minAutoSyncConfidence => $composableBuilder(
    column: $table.minAutoSyncConfidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get bocEnabled => $composableBuilder(
    column: $table.bocEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showPostRecordAlerts => $composableBuilder(
    column: $table.showPostRecordAlerts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rawSmsRetentionDays => $composableBuilder(
    column: $table.rawSmsRetentionDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastProcessedAt => $composableBuilder(
    column: $table.lastProcessedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SmsSyncSettingEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $SmsSyncSettingEntriesTable> {
  $$SmsSyncSettingEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncMode => $composableBuilder(
    column: $table.syncMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get minAutoSyncConfidence => $composableBuilder(
    column: $table.minAutoSyncConfidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get bocEnabled => $composableBuilder(
    column: $table.bocEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showPostRecordAlerts => $composableBuilder(
    column: $table.showPostRecordAlerts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rawSmsRetentionDays => $composableBuilder(
    column: $table.rawSmsRetentionDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastProcessedAt => $composableBuilder(
    column: $table.lastProcessedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SmsSyncSettingEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SmsSyncSettingEntriesTable> {
  $$SmsSyncSettingEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<bool> get isEnabled =>
      $composableBuilder(column: $table.isEnabled, builder: (column) => column);

  GeneratedColumn<String> get syncMode =>
      $composableBuilder(column: $table.syncMode, builder: (column) => column);

  GeneratedColumn<double> get minAutoSyncConfidence => $composableBuilder(
    column: $table.minAutoSyncConfidence,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get bocEnabled => $composableBuilder(
    column: $table.bocEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get showPostRecordAlerts => $composableBuilder(
    column: $table.showPostRecordAlerts,
    builder: (column) => column,
  );

  GeneratedColumn<int> get rawSmsRetentionDays => $composableBuilder(
    column: $table.rawSmsRetentionDays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastProcessedAt => $composableBuilder(
    column: $table.lastProcessedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SmsSyncSettingEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SmsSyncSettingEntriesTable,
          SmsSyncSettingEntry,
          $$SmsSyncSettingEntriesTableFilterComposer,
          $$SmsSyncSettingEntriesTableOrderingComposer,
          $$SmsSyncSettingEntriesTableAnnotationComposer,
          $$SmsSyncSettingEntriesTableCreateCompanionBuilder,
          $$SmsSyncSettingEntriesTableUpdateCompanionBuilder,
          (
            SmsSyncSettingEntry,
            BaseReferences<
              _$AppDatabase,
              $SmsSyncSettingEntriesTable,
              SmsSyncSettingEntry
            >,
          ),
          SmsSyncSettingEntry,
          PrefetchHooks Function()
        > {
  $$SmsSyncSettingEntriesTableTableManager(
    _$AppDatabase db,
    $SmsSyncSettingEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SmsSyncSettingEntriesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$SmsSyncSettingEntriesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$SmsSyncSettingEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<bool> isEnabled = const Value.absent(),
                Value<String> syncMode = const Value.absent(),
                Value<double> minAutoSyncConfidence = const Value.absent(),
                Value<bool> bocEnabled = const Value.absent(),
                Value<bool> showPostRecordAlerts = const Value.absent(),
                Value<int> rawSmsRetentionDays = const Value.absent(),
                Value<int?> lastProcessedAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SmsSyncSettingEntriesCompanion(
                id: id,
                isEnabled: isEnabled,
                syncMode: syncMode,
                minAutoSyncConfidence: minAutoSyncConfidence,
                bocEnabled: bocEnabled,
                showPostRecordAlerts: showPostRecordAlerts,
                rawSmsRetentionDays: rawSmsRetentionDays,
                lastProcessedAt: lastProcessedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<bool> isEnabled = const Value.absent(),
                Value<String> syncMode = const Value.absent(),
                Value<double> minAutoSyncConfidence = const Value.absent(),
                Value<bool> bocEnabled = const Value.absent(),
                Value<bool> showPostRecordAlerts = const Value.absent(),
                Value<int> rawSmsRetentionDays = const Value.absent(),
                Value<int?> lastProcessedAt = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SmsSyncSettingEntriesCompanion.insert(
                id: id,
                isEnabled: isEnabled,
                syncMode: syncMode,
                minAutoSyncConfidence: minAutoSyncConfidence,
                bocEnabled: bocEnabled,
                showPostRecordAlerts: showPostRecordAlerts,
                rawSmsRetentionDays: rawSmsRetentionDays,
                lastProcessedAt: lastProcessedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SmsSyncSettingEntriesTable, SmsSyncSettingEntry>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $SmsSyncSettingEntriesTable,
                    SmsSyncSettingEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SmsSyncSettingEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SmsSyncSettingEntriesTable,
      SmsSyncSettingEntry,
      $$SmsSyncSettingEntriesTableFilterComposer,
      $$SmsSyncSettingEntriesTableOrderingComposer,
      $$SmsSyncSettingEntriesTableAnnotationComposer,
      $$SmsSyncSettingEntriesTableCreateCompanionBuilder,
      $$SmsSyncSettingEntriesTableUpdateCompanionBuilder,
      (
        SmsSyncSettingEntry,
        BaseReferences<
          _$AppDatabase,
          $SmsSyncSettingEntriesTable,
          SmsSyncSettingEntry
        >,
      ),
      SmsSyncSettingEntry,
      PrefetchHooks Function()
    >;
typedef $$SmsAccountMappingsTableCreateCompanionBuilder =
    SmsAccountMappingsCompanion Function({
      required String id,
      required String bankFormat,
      Value<String> accountReferenceNormalized,
      Value<String?> accountId,
      Value<String?> targetAccountType,
      Value<bool> allowAutoSync,
      Value<bool> isActive,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$SmsAccountMappingsTableUpdateCompanionBuilder =
    SmsAccountMappingsCompanion Function({
      Value<String> id,
      Value<String> bankFormat,
      Value<String> accountReferenceNormalized,
      Value<String?> accountId,
      Value<String?> targetAccountType,
      Value<bool> allowAutoSync,
      Value<bool> isActive,
      Value<int> createdAt,
      Value<int> rowid,
    });

final class $$SmsAccountMappingsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $SmsAccountMappingsTable,
          SmsAccountMappingEntry
        > {
  $$SmsAccountMappingsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountEntriesTable _accountIdTable(_$AppDatabase db) => db
      .accountEntries
      .createAlias('sms_account_mappings__account_id__account_entries__id');

  $$AccountEntriesTableProcessedTableManager? get accountId {
    final $_column = $_itemColumn<String>('account_id');
    if ($_column == null) return null;
    final manager = $$AccountEntriesTableTableManager(
      $_db,
      $_db.accountEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SmsAccountMappingsTableFilterComposer
    extends Composer<_$AppDatabase, $SmsAccountMappingsTable> {
  $$SmsAccountMappingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountReferenceNormalized => $composableBuilder(
    column: $table.accountReferenceNormalized,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetAccountType => $composableBuilder(
    column: $table.targetAccountType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowAutoSync => $composableBuilder(
    column: $table.allowAutoSync,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountEntriesTableFilterComposer get accountId {
    final $$AccountEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableFilterComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SmsAccountMappingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SmsAccountMappingsTable> {
  $$SmsAccountMappingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountReferenceNormalized => $composableBuilder(
    column: $table.accountReferenceNormalized,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetAccountType => $composableBuilder(
    column: $table.targetAccountType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowAutoSync => $composableBuilder(
    column: $table.allowAutoSync,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountEntriesTableOrderingComposer get accountId {
    final $$AccountEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SmsAccountMappingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SmsAccountMappingsTable> {
  $$SmsAccountMappingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountReferenceNormalized => $composableBuilder(
    column: $table.accountReferenceNormalized,
    builder: (column) => column,
  );

  GeneratedColumn<String> get targetAccountType => $composableBuilder(
    column: $table.targetAccountType,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowAutoSync => $composableBuilder(
    column: $table.allowAutoSync,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$AccountEntriesTableAnnotationComposer get accountId {
    final $$AccountEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SmsAccountMappingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SmsAccountMappingsTable,
          SmsAccountMappingEntry,
          $$SmsAccountMappingsTableFilterComposer,
          $$SmsAccountMappingsTableOrderingComposer,
          $$SmsAccountMappingsTableAnnotationComposer,
          $$SmsAccountMappingsTableCreateCompanionBuilder,
          $$SmsAccountMappingsTableUpdateCompanionBuilder,
          (SmsAccountMappingEntry, $$SmsAccountMappingsTableReferences),
          SmsAccountMappingEntry,
          PrefetchHooks Function({bool accountId})
        > {
  $$SmsAccountMappingsTableTableManager(
    _$AppDatabase db,
    $SmsAccountMappingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SmsAccountMappingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SmsAccountMappingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SmsAccountMappingsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bankFormat = const Value.absent(),
                Value<String> accountReferenceNormalized = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> targetAccountType = const Value.absent(),
                Value<bool> allowAutoSync = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SmsAccountMappingsCompanion(
                id: id,
                bankFormat: bankFormat,
                accountReferenceNormalized: accountReferenceNormalized,
                accountId: accountId,
                targetAccountType: targetAccountType,
                allowAutoSync: allowAutoSync,
                isActive: isActive,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bankFormat,
                Value<String> accountReferenceNormalized = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> targetAccountType = const Value.absent(),
                Value<bool> allowAutoSync = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => SmsAccountMappingsCompanion.insert(
                id: id,
                bankFormat: bankFormat,
                accountReferenceNormalized: accountReferenceNormalized,
                accountId: accountId,
                targetAccountType: targetAccountType,
                allowAutoSync: allowAutoSync,
                isActive: isActive,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SmsAccountMappingsTable, SmsAccountMappingEntry>(
                    table,
                  ),
                  $$SmsAccountMappingsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({accountId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (accountId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.accountId,
                        referencedTable: $$SmsAccountMappingsTableReferences
                            ._accountIdTable(db),
                        referencedColumn: $$SmsAccountMappingsTableReferences
                            ._accountIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SmsAccountMappingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SmsAccountMappingsTable,
      SmsAccountMappingEntry,
      $$SmsAccountMappingsTableFilterComposer,
      $$SmsAccountMappingsTableOrderingComposer,
      $$SmsAccountMappingsTableAnnotationComposer,
      $$SmsAccountMappingsTableCreateCompanionBuilder,
      $$SmsAccountMappingsTableUpdateCompanionBuilder,
      (SmsAccountMappingEntry, $$SmsAccountMappingsTableReferences),
      SmsAccountMappingEntry,
      PrefetchHooks Function({bool accountId})
    >;
typedef $$PendingSmsTransactionsTableCreateCompanionBuilder =
    PendingSmsTransactionsCompanion Function({
      required String id,
      required String exactFingerprint,
      required String notificationKey,
      required String sender,
      required String bankFormat,
      required String bankName,
      required String transactionType,
      required int amountMinor,
      required String currency,
      Value<String?> accountReference,
      Value<int?> availableBalanceMinor,
      required String description,
      required int occurredAt,
      Value<String?> rawSms,
      required double confidence,
      required String validationErrorsJson,
      required String validationWarningsJson,
      Value<String?> matchedAccountId,
      required String matchConfidence,
      Value<bool> isPossibleDuplicate,
      Value<String?> possibleDuplicateOfId,
      Value<String> status,
      Value<String?> parsingSource,
      Value<String?> templateId,
      Value<int?> templateVersion,
      Value<int?> notificationReceivedAt,
      required int createdAt,
      Value<int?> resolvedAt,
      Value<int> rowid,
    });
typedef $$PendingSmsTransactionsTableUpdateCompanionBuilder =
    PendingSmsTransactionsCompanion Function({
      Value<String> id,
      Value<String> exactFingerprint,
      Value<String> notificationKey,
      Value<String> sender,
      Value<String> bankFormat,
      Value<String> bankName,
      Value<String> transactionType,
      Value<int> amountMinor,
      Value<String> currency,
      Value<String?> accountReference,
      Value<int?> availableBalanceMinor,
      Value<String> description,
      Value<int> occurredAt,
      Value<String?> rawSms,
      Value<double> confidence,
      Value<String> validationErrorsJson,
      Value<String> validationWarningsJson,
      Value<String?> matchedAccountId,
      Value<String> matchConfidence,
      Value<bool> isPossibleDuplicate,
      Value<String?> possibleDuplicateOfId,
      Value<String> status,
      Value<String?> parsingSource,
      Value<String?> templateId,
      Value<int?> templateVersion,
      Value<int?> notificationReceivedAt,
      Value<int> createdAt,
      Value<int?> resolvedAt,
      Value<int> rowid,
    });

final class $$PendingSmsTransactionsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $PendingSmsTransactionsTable,
          PendingSmsTransactionEntry
        > {
  $$PendingSmsTransactionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountEntriesTable _matchedAccountIdTable(_$AppDatabase db) =>
      db.accountEntries.createAlias(
        'pending_sms_transactions__matched_account_id__account_entries__id',
      );

  $$AccountEntriesTableProcessedTableManager? get matchedAccountId {
    final $_column = $_itemColumn<String>('matched_account_id');
    if ($_column == null) return null;
    final manager = $$AccountEntriesTableTableManager(
      $_db,
      $_db.accountEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_matchedAccountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$TransactionEntriesTable, List<TransactionEntry>>
  _transactionEntriesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactionEntries,
        aliasName:
            'pending_sms_transactions__id__transaction_entries__pending_sms_id',
      );

  $$TransactionEntriesTableProcessedTableManager get transactionEntriesRefs {
    final manager = $$TransactionEntriesTableTableManager(
      $_db,
      $_db.transactionEntries,
    ).filter((f) => f.pendingSmsId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionEntriesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PendingSmsTransactionsTableFilterComposer
    extends Composer<_$AppDatabase, $PendingSmsTransactionsTable> {
  $$PendingSmsTransactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exactFingerprint => $composableBuilder(
    column: $table.exactFingerprint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sender => $composableBuilder(
    column: $table.sender,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bankName => $composableBuilder(
    column: $table.bankName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rawSms => $composableBuilder(
    column: $table.rawSms,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get validationErrorsJson => $composableBuilder(
    column: $table.validationErrorsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get validationWarningsJson => $composableBuilder(
    column: $table.validationWarningsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get matchConfidence => $composableBuilder(
    column: $table.matchConfidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPossibleDuplicate => $composableBuilder(
    column: $table.isPossibleDuplicate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get possibleDuplicateOfId => $composableBuilder(
    column: $table.possibleDuplicateOfId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountEntriesTableFilterComposer get matchedAccountId {
    final $$AccountEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableFilterComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> transactionEntriesRefs(
    Expression<bool> Function($$TransactionEntriesTableFilterComposer f) f,
  ) {
    final $$TransactionEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionEntries,
      getReferencedColumn: (t) => t.pendingSmsId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionEntriesTableFilterComposer(
            $db: $db,
            $table: $db.transactionEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PendingSmsTransactionsTableOrderingComposer
    extends Composer<_$AppDatabase, $PendingSmsTransactionsTable> {
  $$PendingSmsTransactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exactFingerprint => $composableBuilder(
    column: $table.exactFingerprint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sender => $composableBuilder(
    column: $table.sender,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bankName => $composableBuilder(
    column: $table.bankName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rawSms => $composableBuilder(
    column: $table.rawSms,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get validationErrorsJson => $composableBuilder(
    column: $table.validationErrorsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get validationWarningsJson => $composableBuilder(
    column: $table.validationWarningsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get matchConfidence => $composableBuilder(
    column: $table.matchConfidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPossibleDuplicate => $composableBuilder(
    column: $table.isPossibleDuplicate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get possibleDuplicateOfId => $composableBuilder(
    column: $table.possibleDuplicateOfId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountEntriesTableOrderingComposer get matchedAccountId {
    final $$AccountEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PendingSmsTransactionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PendingSmsTransactionsTable> {
  $$PendingSmsTransactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get exactFingerprint => $composableBuilder(
    column: $table.exactFingerprint,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sender =>
      $composableBuilder(column: $table.sender, builder: (column) => column);

  GeneratedColumn<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bankName =>
      $composableBuilder(column: $table.bankName, builder: (column) => column);

  GeneratedColumn<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => column,
  );

  GeneratedColumn<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rawSms =>
      $composableBuilder(column: $table.rawSms, builder: (column) => column);

  GeneratedColumn<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get validationErrorsJson => $composableBuilder(
    column: $table.validationErrorsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get validationWarningsJson => $composableBuilder(
    column: $table.validationWarningsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get matchConfidence => $composableBuilder(
    column: $table.matchConfidence,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isPossibleDuplicate => $composableBuilder(
    column: $table.isPossibleDuplicate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get possibleDuplicateOfId => $composableBuilder(
    column: $table.possibleDuplicateOfId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => column,
  );

  $$AccountEntriesTableAnnotationComposer get matchedAccountId {
    final $$AccountEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> transactionEntriesRefs<T extends Object>(
    Expression<T> Function($$TransactionEntriesTableAnnotationComposer a) f,
  ) {
    final $$TransactionEntriesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionEntries,
          getReferencedColumn: (t) => t.pendingSmsId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionEntriesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionEntries,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$PendingSmsTransactionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PendingSmsTransactionsTable,
          PendingSmsTransactionEntry,
          $$PendingSmsTransactionsTableFilterComposer,
          $$PendingSmsTransactionsTableOrderingComposer,
          $$PendingSmsTransactionsTableAnnotationComposer,
          $$PendingSmsTransactionsTableCreateCompanionBuilder,
          $$PendingSmsTransactionsTableUpdateCompanionBuilder,
          (PendingSmsTransactionEntry, $$PendingSmsTransactionsTableReferences),
          PendingSmsTransactionEntry,
          PrefetchHooks Function({
            bool matchedAccountId,
            bool transactionEntriesRefs,
          })
        > {
  $$PendingSmsTransactionsTableTableManager(
    _$AppDatabase db,
    $PendingSmsTransactionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PendingSmsTransactionsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$PendingSmsTransactionsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PendingSmsTransactionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> exactFingerprint = const Value.absent(),
                Value<String> notificationKey = const Value.absent(),
                Value<String> sender = const Value.absent(),
                Value<String> bankFormat = const Value.absent(),
                Value<String> bankName = const Value.absent(),
                Value<String> transactionType = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String?> accountReference = const Value.absent(),
                Value<int?> availableBalanceMinor = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String?> rawSms = const Value.absent(),
                Value<double> confidence = const Value.absent(),
                Value<String> validationErrorsJson = const Value.absent(),
                Value<String> validationWarningsJson = const Value.absent(),
                Value<String?> matchedAccountId = const Value.absent(),
                Value<String> matchConfidence = const Value.absent(),
                Value<bool> isPossibleDuplicate = const Value.absent(),
                Value<String?> possibleDuplicateOfId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> parsingSource = const Value.absent(),
                Value<String?> templateId = const Value.absent(),
                Value<int?> templateVersion = const Value.absent(),
                Value<int?> notificationReceivedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingSmsTransactionsCompanion(
                id: id,
                exactFingerprint: exactFingerprint,
                notificationKey: notificationKey,
                sender: sender,
                bankFormat: bankFormat,
                bankName: bankName,
                transactionType: transactionType,
                amountMinor: amountMinor,
                currency: currency,
                accountReference: accountReference,
                availableBalanceMinor: availableBalanceMinor,
                description: description,
                occurredAt: occurredAt,
                rawSms: rawSms,
                confidence: confidence,
                validationErrorsJson: validationErrorsJson,
                validationWarningsJson: validationWarningsJson,
                matchedAccountId: matchedAccountId,
                matchConfidence: matchConfidence,
                isPossibleDuplicate: isPossibleDuplicate,
                possibleDuplicateOfId: possibleDuplicateOfId,
                status: status,
                parsingSource: parsingSource,
                templateId: templateId,
                templateVersion: templateVersion,
                notificationReceivedAt: notificationReceivedAt,
                createdAt: createdAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String exactFingerprint,
                required String notificationKey,
                required String sender,
                required String bankFormat,
                required String bankName,
                required String transactionType,
                required int amountMinor,
                required String currency,
                Value<String?> accountReference = const Value.absent(),
                Value<int?> availableBalanceMinor = const Value.absent(),
                required String description,
                required int occurredAt,
                Value<String?> rawSms = const Value.absent(),
                required double confidence,
                required String validationErrorsJson,
                required String validationWarningsJson,
                Value<String?> matchedAccountId = const Value.absent(),
                required String matchConfidence,
                Value<bool> isPossibleDuplicate = const Value.absent(),
                Value<String?> possibleDuplicateOfId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> parsingSource = const Value.absent(),
                Value<String?> templateId = const Value.absent(),
                Value<int?> templateVersion = const Value.absent(),
                Value<int?> notificationReceivedAt = const Value.absent(),
                required int createdAt,
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingSmsTransactionsCompanion.insert(
                id: id,
                exactFingerprint: exactFingerprint,
                notificationKey: notificationKey,
                sender: sender,
                bankFormat: bankFormat,
                bankName: bankName,
                transactionType: transactionType,
                amountMinor: amountMinor,
                currency: currency,
                accountReference: accountReference,
                availableBalanceMinor: availableBalanceMinor,
                description: description,
                occurredAt: occurredAt,
                rawSms: rawSms,
                confidence: confidence,
                validationErrorsJson: validationErrorsJson,
                validationWarningsJson: validationWarningsJson,
                matchedAccountId: matchedAccountId,
                matchConfidence: matchConfidence,
                isPossibleDuplicate: isPossibleDuplicate,
                possibleDuplicateOfId: possibleDuplicateOfId,
                status: status,
                parsingSource: parsingSource,
                templateId: templateId,
                templateVersion: templateVersion,
                notificationReceivedAt: notificationReceivedAt,
                createdAt: createdAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $PendingSmsTransactionsTable,
                    PendingSmsTransactionEntry
                  >(table),
                  $$PendingSmsTransactionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({matchedAccountId = false, transactionEntriesRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionEntriesRefs) db.transactionEntries,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (matchedAccountId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.matchedAccountId,
                            referencedTable:
                                $$PendingSmsTransactionsTableReferences
                                    ._matchedAccountIdTable(db),
                            referencedColumn:
                                $$PendingSmsTransactionsTableReferences
                                    ._matchedAccountIdTable(db)
                                    .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionEntriesRefs)
                        await $_getPrefetchedDataByColumns<
                          PendingSmsTransactionEntry,
                          $PendingSmsTransactionsTable,
                          TransactionEntry,
                          $TransactionEntriesTable
                        >(
                          currentTable: table,
                          referencedTable:
                              $$PendingSmsTransactionsTableReferences
                                  ._transactionEntriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PendingSmsTransactionsTableReferences(
                                db,
                                table,
                                p0,
                              ).transactionEntriesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'pending_sms_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$PendingSmsTransactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PendingSmsTransactionsTable,
      PendingSmsTransactionEntry,
      $$PendingSmsTransactionsTableFilterComposer,
      $$PendingSmsTransactionsTableOrderingComposer,
      $$PendingSmsTransactionsTableAnnotationComposer,
      $$PendingSmsTransactionsTableCreateCompanionBuilder,
      $$PendingSmsTransactionsTableUpdateCompanionBuilder,
      (PendingSmsTransactionEntry, $$PendingSmsTransactionsTableReferences),
      PendingSmsTransactionEntry,
      PrefetchHooks Function({
        bool matchedAccountId,
        bool transactionEntriesRefs,
      })
    >;
typedef $$TransactionEntriesTableCreateCompanionBuilder =
    TransactionEntriesCompanion Function({
      required String id,
      required String accountId,
      required String transactionType,
      required int amountMinor,
      required String currency,
      required String bankName,
      Value<String?> accountReference,
      Value<int?> availableBalanceMinor,
      required String description,
      Value<String> category,
      required int occurredAt,
      required String source,
      Value<String?> pendingSmsId,
      Value<String?> smsDedupKey,
      Value<String?> parsingSource,
      Value<String?> templateId,
      Value<int?> templateVersion,
      Value<int?> notificationReceivedAt,
      required int createdAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$TransactionEntriesTableUpdateCompanionBuilder =
    TransactionEntriesCompanion Function({
      Value<String> id,
      Value<String> accountId,
      Value<String> transactionType,
      Value<int> amountMinor,
      Value<String> currency,
      Value<String> bankName,
      Value<String?> accountReference,
      Value<int?> availableBalanceMinor,
      Value<String> description,
      Value<String> category,
      Value<int> occurredAt,
      Value<String> source,
      Value<String?> pendingSmsId,
      Value<String?> smsDedupKey,
      Value<String?> parsingSource,
      Value<String?> templateId,
      Value<int?> templateVersion,
      Value<int?> notificationReceivedAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$TransactionEntriesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TransactionEntriesTable,
          TransactionEntry
        > {
  $$TransactionEntriesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountEntriesTable _accountIdTable(_$AppDatabase db) => db
      .accountEntries
      .createAlias('transaction_entries__account_id__account_entries__id');

  $$AccountEntriesTableProcessedTableManager get accountId {
    final $_column = $_itemColumn<String>('account_id')!;

    final manager = $$AccountEntriesTableTableManager(
      $_db,
      $_db.accountEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PendingSmsTransactionsTable _pendingSmsIdTable(_$AppDatabase db) =>
      db.pendingSmsTransactions.createAlias(
        'transaction_entries__pending_sms_id__pending_sms_transactions__id',
      );

  $$PendingSmsTransactionsTableProcessedTableManager? get pendingSmsId {
    final $_column = $_itemColumn<String>('pending_sms_id');
    if ($_column == null) return null;
    final manager = $$PendingSmsTransactionsTableTableManager(
      $_db,
      $_db.pendingSmsTransactions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_pendingSmsIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TransactionEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionEntriesTable> {
  $$TransactionEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bankName => $composableBuilder(
    column: $table.bankName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get smsDedupKey => $composableBuilder(
    column: $table.smsDedupKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountEntriesTableFilterComposer get accountId {
    final $$AccountEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableFilterComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PendingSmsTransactionsTableFilterComposer get pendingSmsId {
    final $$PendingSmsTransactionsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.pendingSmsId,
          referencedTable: $db.pendingSmsTransactions,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$PendingSmsTransactionsTableFilterComposer(
                $db: $db,
                $table: $db.pendingSmsTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$TransactionEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionEntriesTable> {
  $$TransactionEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bankName => $composableBuilder(
    column: $table.bankName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get smsDedupKey => $composableBuilder(
    column: $table.smsDedupKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountEntriesTableOrderingComposer get accountId {
    final $$AccountEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PendingSmsTransactionsTableOrderingComposer get pendingSmsId {
    final $$PendingSmsTransactionsTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.pendingSmsId,
          referencedTable: $db.pendingSmsTransactions,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$PendingSmsTransactionsTableOrderingComposer(
                $db: $db,
                $table: $db.pendingSmsTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$TransactionEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionEntriesTable> {
  $$TransactionEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get transactionType => $composableBuilder(
    column: $table.transactionType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get bankName =>
      $composableBuilder(column: $table.bankName, builder: (column) => column);

  GeneratedColumn<String> get accountReference => $composableBuilder(
    column: $table.accountReference,
    builder: (column) => column,
  );

  GeneratedColumn<int> get availableBalanceMinor => $composableBuilder(
    column: $table.availableBalanceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get smsDedupKey => $composableBuilder(
    column: $table.smsDedupKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get parsingSource => $composableBuilder(
    column: $table.parsingSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get notificationReceivedAt => $composableBuilder(
    column: $table.notificationReceivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$AccountEntriesTableAnnotationComposer get accountId {
    final $$AccountEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PendingSmsTransactionsTableAnnotationComposer get pendingSmsId {
    final $$PendingSmsTransactionsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.pendingSmsId,
          referencedTable: $db.pendingSmsTransactions,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$PendingSmsTransactionsTableAnnotationComposer(
                $db: $db,
                $table: $db.pendingSmsTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$TransactionEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionEntriesTable,
          TransactionEntry,
          $$TransactionEntriesTableFilterComposer,
          $$TransactionEntriesTableOrderingComposer,
          $$TransactionEntriesTableAnnotationComposer,
          $$TransactionEntriesTableCreateCompanionBuilder,
          $$TransactionEntriesTableUpdateCompanionBuilder,
          (TransactionEntry, $$TransactionEntriesTableReferences),
          TransactionEntry,
          PrefetchHooks Function({bool accountId, bool pendingSmsId})
        > {
  $$TransactionEntriesTableTableManager(
    _$AppDatabase db,
    $TransactionEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransactionEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> transactionType = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String> bankName = const Value.absent(),
                Value<String?> accountReference = const Value.absent(),
                Value<int?> availableBalanceMinor = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> pendingSmsId = const Value.absent(),
                Value<String?> smsDedupKey = const Value.absent(),
                Value<String?> parsingSource = const Value.absent(),
                Value<String?> templateId = const Value.absent(),
                Value<int?> templateVersion = const Value.absent(),
                Value<int?> notificationReceivedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionEntriesCompanion(
                id: id,
                accountId: accountId,
                transactionType: transactionType,
                amountMinor: amountMinor,
                currency: currency,
                bankName: bankName,
                accountReference: accountReference,
                availableBalanceMinor: availableBalanceMinor,
                description: description,
                category: category,
                occurredAt: occurredAt,
                source: source,
                pendingSmsId: pendingSmsId,
                smsDedupKey: smsDedupKey,
                parsingSource: parsingSource,
                templateId: templateId,
                templateVersion: templateVersion,
                notificationReceivedAt: notificationReceivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String accountId,
                required String transactionType,
                required int amountMinor,
                required String currency,
                required String bankName,
                Value<String?> accountReference = const Value.absent(),
                Value<int?> availableBalanceMinor = const Value.absent(),
                required String description,
                Value<String> category = const Value.absent(),
                required int occurredAt,
                required String source,
                Value<String?> pendingSmsId = const Value.absent(),
                Value<String?> smsDedupKey = const Value.absent(),
                Value<String?> parsingSource = const Value.absent(),
                Value<String?> templateId = const Value.absent(),
                Value<int?> templateVersion = const Value.absent(),
                Value<int?> notificationReceivedAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => TransactionEntriesCompanion.insert(
                id: id,
                accountId: accountId,
                transactionType: transactionType,
                amountMinor: amountMinor,
                currency: currency,
                bankName: bankName,
                accountReference: accountReference,
                availableBalanceMinor: availableBalanceMinor,
                description: description,
                category: category,
                occurredAt: occurredAt,
                source: source,
                pendingSmsId: pendingSmsId,
                smsDedupKey: smsDedupKey,
                parsingSource: parsingSource,
                templateId: templateId,
                templateVersion: templateVersion,
                notificationReceivedAt: notificationReceivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransactionEntriesTable, TransactionEntry>(
                    table,
                  ),
                  $$TransactionEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({accountId = false, pendingSmsId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (accountId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.accountId,
                        referencedTable: $$TransactionEntriesTableReferences
                            ._accountIdTable(db),
                        referencedColumn: $$TransactionEntriesTableReferences
                            ._accountIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (pendingSmsId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.pendingSmsId,
                        referencedTable: $$TransactionEntriesTableReferences
                            ._pendingSmsIdTable(db),
                        referencedColumn: $$TransactionEntriesTableReferences
                            ._pendingSmsIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TransactionEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionEntriesTable,
      TransactionEntry,
      $$TransactionEntriesTableFilterComposer,
      $$TransactionEntriesTableOrderingComposer,
      $$TransactionEntriesTableAnnotationComposer,
      $$TransactionEntriesTableCreateCompanionBuilder,
      $$TransactionEntriesTableUpdateCompanionBuilder,
      (TransactionEntry, $$TransactionEntriesTableReferences),
      TransactionEntry,
      PrefetchHooks Function({bool accountId, bool pendingSmsId})
    >;
typedef $$CategoryEntriesTableCreateCompanionBuilder =
    CategoryEntriesCompanion Function({
      required String id,
      required String name,
      Value<String> subtitle,
      required String iconName,
      required String colorHex,
      Value<String?> badgeBackgroundHex,
      Value<String?> iconColorHex,
      required String type,
      Value<int> sortOrder,
      Value<int> rowid,
    });
typedef $$CategoryEntriesTableUpdateCompanionBuilder =
    CategoryEntriesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> subtitle,
      Value<String> iconName,
      Value<String> colorHex,
      Value<String?> badgeBackgroundHex,
      Value<String?> iconColorHex,
      Value<String> type,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$CategoryEntriesTableReferences
    extends
        BaseReferences<_$AppDatabase, $CategoryEntriesTable, CategoryEntry> {
  $$CategoryEntriesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $MonthlyCategoryAllocationsTable,
    List<MonthlyCategoryAllocationEntry>
  >
  _monthlyCategoryAllocationsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.monthlyCategoryAllocations,
        aliasName:
            'category_entries__id__monthly_category_allocations__category_id',
      );

  $$MonthlyCategoryAllocationsTableProcessedTableManager
  get monthlyCategoryAllocationsRefs {
    final manager = $$MonthlyCategoryAllocationsTableTableManager(
      $_db,
      $_db.monthlyCategoryAllocations,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _monthlyCategoryAllocationsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CategoryEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $CategoryEntriesTable> {
  $$CategoryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> monthlyCategoryAllocationsRefs(
    Expression<bool> Function($$MonthlyCategoryAllocationsTableFilterComposer f)
    f,
  ) {
    final $$MonthlyCategoryAllocationsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.monthlyCategoryAllocations,
          getReferencedColumn: (t) => t.categoryId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyCategoryAllocationsTableFilterComposer(
                $db: $db,
                $table: $db.monthlyCategoryAllocations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CategoryEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $CategoryEntriesTable> {
  $$CategoryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CategoryEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CategoryEntriesTable> {
  $$CategoryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get subtitle =>
      $composableBuilder(column: $table.subtitle, builder: (column) => column);

  GeneratedColumn<String> get iconName =>
      $composableBuilder(column: $table.iconName, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  Expression<T> monthlyCategoryAllocationsRefs<T extends Object>(
    Expression<T> Function(
      $$MonthlyCategoryAllocationsTableAnnotationComposer a,
    )
    f,
  ) {
    final $$MonthlyCategoryAllocationsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.monthlyCategoryAllocations,
          getReferencedColumn: (t) => t.categoryId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyCategoryAllocationsTableAnnotationComposer(
                $db: $db,
                $table: $db.monthlyCategoryAllocations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CategoryEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CategoryEntriesTable,
          CategoryEntry,
          $$CategoryEntriesTableFilterComposer,
          $$CategoryEntriesTableOrderingComposer,
          $$CategoryEntriesTableAnnotationComposer,
          $$CategoryEntriesTableCreateCompanionBuilder,
          $$CategoryEntriesTableUpdateCompanionBuilder,
          (CategoryEntry, $$CategoryEntriesTableReferences),
          CategoryEntry,
          PrefetchHooks Function({bool monthlyCategoryAllocationsRefs})
        > {
  $$CategoryEntriesTableTableManager(
    _$AppDatabase db,
    $CategoryEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> subtitle = const Value.absent(),
                Value<String> iconName = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<String?> badgeBackgroundHex = const Value.absent(),
                Value<String?> iconColorHex = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoryEntriesCompanion(
                id: id,
                name: name,
                subtitle: subtitle,
                iconName: iconName,
                colorHex: colorHex,
                badgeBackgroundHex: badgeBackgroundHex,
                iconColorHex: iconColorHex,
                type: type,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> subtitle = const Value.absent(),
                required String iconName,
                required String colorHex,
                Value<String?> badgeBackgroundHex = const Value.absent(),
                Value<String?> iconColorHex = const Value.absent(),
                required String type,
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoryEntriesCompanion.insert(
                id: id,
                name: name,
                subtitle: subtitle,
                iconName: iconName,
                colorHex: colorHex,
                badgeBackgroundHex: badgeBackgroundHex,
                iconColorHex: iconColorHex,
                type: type,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoryEntriesTable, CategoryEntry>(table),
                  $$CategoryEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({monthlyCategoryAllocationsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (monthlyCategoryAllocationsRefs)
                  db.monthlyCategoryAllocations,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (monthlyCategoryAllocationsRefs)
                    await $_getPrefetchedDataByColumns<
                      CategoryEntry,
                      $CategoryEntriesTable,
                      MonthlyCategoryAllocationEntry,
                      $MonthlyCategoryAllocationsTable
                    >(
                      currentTable: table,
                      referencedTable: $$CategoryEntriesTableReferences
                          ._monthlyCategoryAllocationsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CategoryEntriesTableReferences(
                            db,
                            table,
                            p0,
                          ).monthlyCategoryAllocationsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'category_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CategoryEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CategoryEntriesTable,
      CategoryEntry,
      $$CategoryEntriesTableFilterComposer,
      $$CategoryEntriesTableOrderingComposer,
      $$CategoryEntriesTableAnnotationComposer,
      $$CategoryEntriesTableCreateCompanionBuilder,
      $$CategoryEntriesTableUpdateCompanionBuilder,
      (CategoryEntry, $$CategoryEntriesTableReferences),
      CategoryEntry,
      PrefetchHooks Function({bool monthlyCategoryAllocationsRefs})
    >;
typedef $$LearnedSmsTemplatesTableCreateCompanionBuilder =
    LearnedSmsTemplatesCompanion Function({
      required String id,
      Value<String> ownerUserId,
      Value<String?> associatedAccountId,
      required String templateFingerprint,
      required String bankFormat,
      required String extractionSpecJson,
      required String structuralPreview,
      Value<int> templateVersion,
      required String templateGroupId,
      Value<String?> supersededTemplateId,
      Value<String> lifecycleStatus,
      Value<String> source,
      Value<int> successCount,
      Value<int> failureCount,
      Value<int> consecutiveFailureCount,
      required int createdAt,
      required int updatedAt,
      Value<int?> approvedAt,
      Value<int?> suspendedAt,
      Value<int?> retiredAt,
      Value<int> rowid,
    });
typedef $$LearnedSmsTemplatesTableUpdateCompanionBuilder =
    LearnedSmsTemplatesCompanion Function({
      Value<String> id,
      Value<String> ownerUserId,
      Value<String?> associatedAccountId,
      Value<String> templateFingerprint,
      Value<String> bankFormat,
      Value<String> extractionSpecJson,
      Value<String> structuralPreview,
      Value<int> templateVersion,
      Value<String> templateGroupId,
      Value<String?> supersededTemplateId,
      Value<String> lifecycleStatus,
      Value<String> source,
      Value<int> successCount,
      Value<int> failureCount,
      Value<int> consecutiveFailureCount,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> approvedAt,
      Value<int?> suspendedAt,
      Value<int?> retiredAt,
      Value<int> rowid,
    });

final class $$LearnedSmsTemplatesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $LearnedSmsTemplatesTable,
          LearnedSmsTemplateEntry
        > {
  $$LearnedSmsTemplatesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountEntriesTable _associatedAccountIdTable(_$AppDatabase db) =>
      db.accountEntries.createAlias(
        'learned_sms_templates__associated_account_id__account_entries__id',
      );

  $$AccountEntriesTableProcessedTableManager? get associatedAccountId {
    final $_column = $_itemColumn<String>('associated_account_id');
    if ($_column == null) return null;
    final manager = $$AccountEntriesTableTableManager(
      $_db,
      $_db.accountEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_associatedAccountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$LearnedSmsTemplatesTableFilterComposer
    extends Composer<_$AppDatabase, $LearnedSmsTemplatesTable> {
  $$LearnedSmsTemplatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateFingerprint => $composableBuilder(
    column: $table.templateFingerprint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extractionSpecJson => $composableBuilder(
    column: $table.extractionSpecJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get structuralPreview => $composableBuilder(
    column: $table.structuralPreview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateGroupId => $composableBuilder(
    column: $table.templateGroupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get supersededTemplateId => $composableBuilder(
    column: $table.supersededTemplateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lifecycleStatus => $composableBuilder(
    column: $table.lifecycleStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get consecutiveFailureCount => $composableBuilder(
    column: $table.consecutiveFailureCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retiredAt => $composableBuilder(
    column: $table.retiredAt,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountEntriesTableFilterComposer get associatedAccountId {
    final $$AccountEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.associatedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableFilterComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LearnedSmsTemplatesTableOrderingComposer
    extends Composer<_$AppDatabase, $LearnedSmsTemplatesTable> {
  $$LearnedSmsTemplatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateFingerprint => $composableBuilder(
    column: $table.templateFingerprint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extractionSpecJson => $composableBuilder(
    column: $table.extractionSpecJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get structuralPreview => $composableBuilder(
    column: $table.structuralPreview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateGroupId => $composableBuilder(
    column: $table.templateGroupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get supersededTemplateId => $composableBuilder(
    column: $table.supersededTemplateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lifecycleStatus => $composableBuilder(
    column: $table.lifecycleStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get consecutiveFailureCount => $composableBuilder(
    column: $table.consecutiveFailureCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retiredAt => $composableBuilder(
    column: $table.retiredAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountEntriesTableOrderingComposer get associatedAccountId {
    final $$AccountEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.associatedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LearnedSmsTemplatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LearnedSmsTemplatesTable> {
  $$LearnedSmsTemplatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateFingerprint => $composableBuilder(
    column: $table.templateFingerprint,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bankFormat => $composableBuilder(
    column: $table.bankFormat,
    builder: (column) => column,
  );

  GeneratedColumn<String> get extractionSpecJson => $composableBuilder(
    column: $table.extractionSpecJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get structuralPreview => $composableBuilder(
    column: $table.structuralPreview,
    builder: (column) => column,
  );

  GeneratedColumn<int> get templateVersion => $composableBuilder(
    column: $table.templateVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateGroupId => $composableBuilder(
    column: $table.templateGroupId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get supersededTemplateId => $composableBuilder(
    column: $table.supersededTemplateId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lifecycleStatus => $composableBuilder(
    column: $table.lifecycleStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get consecutiveFailureCount => $composableBuilder(
    column: $table.consecutiveFailureCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get retiredAt =>
      $composableBuilder(column: $table.retiredAt, builder: (column) => column);

  $$AccountEntriesTableAnnotationComposer get associatedAccountId {
    final $$AccountEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.associatedAccountId,
      referencedTable: $db.accountEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.accountEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LearnedSmsTemplatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnedSmsTemplatesTable,
          LearnedSmsTemplateEntry,
          $$LearnedSmsTemplatesTableFilterComposer,
          $$LearnedSmsTemplatesTableOrderingComposer,
          $$LearnedSmsTemplatesTableAnnotationComposer,
          $$LearnedSmsTemplatesTableCreateCompanionBuilder,
          $$LearnedSmsTemplatesTableUpdateCompanionBuilder,
          (LearnedSmsTemplateEntry, $$LearnedSmsTemplatesTableReferences),
          LearnedSmsTemplateEntry,
          PrefetchHooks Function({bool associatedAccountId})
        > {
  $$LearnedSmsTemplatesTableTableManager(
    _$AppDatabase db,
    $LearnedSmsTemplatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LearnedSmsTemplatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LearnedSmsTemplatesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LearnedSmsTemplatesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> ownerUserId = const Value.absent(),
                Value<String?> associatedAccountId = const Value.absent(),
                Value<String> templateFingerprint = const Value.absent(),
                Value<String> bankFormat = const Value.absent(),
                Value<String> extractionSpecJson = const Value.absent(),
                Value<String> structuralPreview = const Value.absent(),
                Value<int> templateVersion = const Value.absent(),
                Value<String> templateGroupId = const Value.absent(),
                Value<String?> supersededTemplateId = const Value.absent(),
                Value<String> lifecycleStatus = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> successCount = const Value.absent(),
                Value<int> failureCount = const Value.absent(),
                Value<int> consecutiveFailureCount = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> approvedAt = const Value.absent(),
                Value<int?> suspendedAt = const Value.absent(),
                Value<int?> retiredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnedSmsTemplatesCompanion(
                id: id,
                ownerUserId: ownerUserId,
                associatedAccountId: associatedAccountId,
                templateFingerprint: templateFingerprint,
                bankFormat: bankFormat,
                extractionSpecJson: extractionSpecJson,
                structuralPreview: structuralPreview,
                templateVersion: templateVersion,
                templateGroupId: templateGroupId,
                supersededTemplateId: supersededTemplateId,
                lifecycleStatus: lifecycleStatus,
                source: source,
                successCount: successCount,
                failureCount: failureCount,
                consecutiveFailureCount: consecutiveFailureCount,
                createdAt: createdAt,
                updatedAt: updatedAt,
                approvedAt: approvedAt,
                suspendedAt: suspendedAt,
                retiredAt: retiredAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> ownerUserId = const Value.absent(),
                Value<String?> associatedAccountId = const Value.absent(),
                required String templateFingerprint,
                required String bankFormat,
                required String extractionSpecJson,
                required String structuralPreview,
                Value<int> templateVersion = const Value.absent(),
                required String templateGroupId,
                Value<String?> supersededTemplateId = const Value.absent(),
                Value<String> lifecycleStatus = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> successCount = const Value.absent(),
                Value<int> failureCount = const Value.absent(),
                Value<int> consecutiveFailureCount = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> approvedAt = const Value.absent(),
                Value<int?> suspendedAt = const Value.absent(),
                Value<int?> retiredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnedSmsTemplatesCompanion.insert(
                id: id,
                ownerUserId: ownerUserId,
                associatedAccountId: associatedAccountId,
                templateFingerprint: templateFingerprint,
                bankFormat: bankFormat,
                extractionSpecJson: extractionSpecJson,
                structuralPreview: structuralPreview,
                templateVersion: templateVersion,
                templateGroupId: templateGroupId,
                supersededTemplateId: supersededTemplateId,
                lifecycleStatus: lifecycleStatus,
                source: source,
                successCount: successCount,
                failureCount: failureCount,
                consecutiveFailureCount: consecutiveFailureCount,
                createdAt: createdAt,
                updatedAt: updatedAt,
                approvedAt: approvedAt,
                suspendedAt: suspendedAt,
                retiredAt: retiredAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LearnedSmsTemplatesTable,
                    LearnedSmsTemplateEntry
                  >(table),
                  $$LearnedSmsTemplatesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({associatedAccountId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (associatedAccountId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.associatedAccountId,
                        referencedTable: $$LearnedSmsTemplatesTableReferences
                            ._associatedAccountIdTable(db),
                        referencedColumn: $$LearnedSmsTemplatesTableReferences
                            ._associatedAccountIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$LearnedSmsTemplatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnedSmsTemplatesTable,
      LearnedSmsTemplateEntry,
      $$LearnedSmsTemplatesTableFilterComposer,
      $$LearnedSmsTemplatesTableOrderingComposer,
      $$LearnedSmsTemplatesTableAnnotationComposer,
      $$LearnedSmsTemplatesTableCreateCompanionBuilder,
      $$LearnedSmsTemplatesTableUpdateCompanionBuilder,
      (LearnedSmsTemplateEntry, $$LearnedSmsTemplatesTableReferences),
      LearnedSmsTemplateEntry,
      PrefetchHooks Function({bool associatedAccountId})
    >;
typedef $$MonthlyBudgetPlansTableCreateCompanionBuilder =
    MonthlyBudgetPlansCompanion Function({
      required String monthKey,
      required int year,
      required int month,
      Value<String> currencyCode,
      Value<int?> monthlyIncomeMinor,
      required int createdAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$MonthlyBudgetPlansTableUpdateCompanionBuilder =
    MonthlyBudgetPlansCompanion Function({
      Value<String> monthKey,
      Value<int> year,
      Value<int> month,
      Value<String> currencyCode,
      Value<int?> monthlyIncomeMinor,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$MonthlyBudgetPlansTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $MonthlyBudgetPlansTable,
          MonthlyBudgetPlanEntry
        > {
  $$MonthlyBudgetPlansTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $MonthlyCategoryAllocationsTable,
    List<MonthlyCategoryAllocationEntry>
  >
  _monthlyCategoryAllocationsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.monthlyCategoryAllocations,
        aliasName: 'monthly_budget_plans__month_key__monthly_category_allocations__month_key',
      );

  $$MonthlyCategoryAllocationsTableProcessedTableManager
  get monthlyCategoryAllocationsRefs {
    final manager =
        $$MonthlyCategoryAllocationsTableTableManager(
          $_db,
          $_db.monthlyCategoryAllocations,
        ).filter(
          (f) =>
              f.monthKey.monthKey.sqlEquals($_itemColumn<String>('month_key')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _monthlyCategoryAllocationsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $MonthlyFixedBillsTable,
    List<MonthlyFixedBillEntry>
  >
  _monthlyFixedBillsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.monthlyFixedBills,
        aliasName:
            'monthly_budget_plans__month_key__monthly_fixed_bills__month_key',
      );

  $$MonthlyFixedBillsTableProcessedTableManager get monthlyFixedBillsRefs {
    final manager =
        $$MonthlyFixedBillsTableTableManager(
          $_db,
          $_db.monthlyFixedBills,
        ).filter(
          (f) =>
              f.monthKey.monthKey.sqlEquals($_itemColumn<String>('month_key')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _monthlyFixedBillsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MonthlyBudgetPlansTableFilterComposer
    extends Composer<_$AppDatabase, $MonthlyBudgetPlansTable> {
  $$MonthlyBudgetPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get monthKey => $composableBuilder(
    column: $table.monthKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get monthlyIncomeMinor => $composableBuilder(
    column: $table.monthlyIncomeMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> monthlyCategoryAllocationsRefs(
    Expression<bool> Function($$MonthlyCategoryAllocationsTableFilterComposer f)
    f,
  ) {
    final $$MonthlyCategoryAllocationsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.monthKey,
          referencedTable: $db.monthlyCategoryAllocations,
          getReferencedColumn: (t) => t.monthKey,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyCategoryAllocationsTableFilterComposer(
                $db: $db,
                $table: $db.monthlyCategoryAllocations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<bool> monthlyFixedBillsRefs(
    Expression<bool> Function($$MonthlyFixedBillsTableFilterComposer f) f,
  ) {
    final $$MonthlyFixedBillsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.monthKey,
      referencedTable: $db.monthlyFixedBills,
      getReferencedColumn: (t) => t.monthKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MonthlyFixedBillsTableFilterComposer(
            $db: $db,
            $table: $db.monthlyFixedBills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MonthlyBudgetPlansTableOrderingComposer
    extends Composer<_$AppDatabase, $MonthlyBudgetPlansTable> {
  $$MonthlyBudgetPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get monthKey => $composableBuilder(
    column: $table.monthKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get monthlyIncomeMinor => $composableBuilder(
    column: $table.monthlyIncomeMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MonthlyBudgetPlansTableAnnotationComposer
    extends Composer<_$AppDatabase, $MonthlyBudgetPlansTable> {
  $$MonthlyBudgetPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get monthKey =>
      $composableBuilder(column: $table.monthKey, builder: (column) => column);

  GeneratedColumn<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<int> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get monthlyIncomeMinor => $composableBuilder(
    column: $table.monthlyIncomeMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> monthlyCategoryAllocationsRefs<T extends Object>(
    Expression<T> Function(
      $$MonthlyCategoryAllocationsTableAnnotationComposer a,
    )
    f,
  ) {
    final $$MonthlyCategoryAllocationsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.monthKey,
          referencedTable: $db.monthlyCategoryAllocations,
          getReferencedColumn: (t) => t.monthKey,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyCategoryAllocationsTableAnnotationComposer(
                $db: $db,
                $table: $db.monthlyCategoryAllocations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> monthlyFixedBillsRefs<T extends Object>(
    Expression<T> Function($$MonthlyFixedBillsTableAnnotationComposer a) f,
  ) {
    final $$MonthlyFixedBillsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.monthKey,
          referencedTable: $db.monthlyFixedBills,
          getReferencedColumn: (t) => t.monthKey,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyFixedBillsTableAnnotationComposer(
                $db: $db,
                $table: $db.monthlyFixedBills,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$MonthlyBudgetPlansTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MonthlyBudgetPlansTable,
          MonthlyBudgetPlanEntry,
          $$MonthlyBudgetPlansTableFilterComposer,
          $$MonthlyBudgetPlansTableOrderingComposer,
          $$MonthlyBudgetPlansTableAnnotationComposer,
          $$MonthlyBudgetPlansTableCreateCompanionBuilder,
          $$MonthlyBudgetPlansTableUpdateCompanionBuilder,
          (MonthlyBudgetPlanEntry, $$MonthlyBudgetPlansTableReferences),
          MonthlyBudgetPlanEntry,
          PrefetchHooks Function({
            bool monthlyCategoryAllocationsRefs,
            bool monthlyFixedBillsRefs,
          })
        > {
  $$MonthlyBudgetPlansTableTableManager(
    _$AppDatabase db,
    $MonthlyBudgetPlansTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MonthlyBudgetPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MonthlyBudgetPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MonthlyBudgetPlansTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> monthKey = const Value.absent(),
                Value<int> year = const Value.absent(),
                Value<int> month = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<int?> monthlyIncomeMinor = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MonthlyBudgetPlansCompanion(
                monthKey: monthKey,
                year: year,
                month: month,
                currencyCode: currencyCode,
                monthlyIncomeMinor: monthlyIncomeMinor,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String monthKey,
                required int year,
                required int month,
                Value<String> currencyCode = const Value.absent(),
                Value<int?> monthlyIncomeMinor = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MonthlyBudgetPlansCompanion.insert(
                monthKey: monthKey,
                year: year,
                month: month,
                currencyCode: currencyCode,
                monthlyIncomeMinor: monthlyIncomeMinor,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MonthlyBudgetPlansTable, MonthlyBudgetPlanEntry>(
                    table,
                  ),
                  $$MonthlyBudgetPlansTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                monthlyCategoryAllocationsRefs = false,
                monthlyFixedBillsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (monthlyCategoryAllocationsRefs)
                      db.monthlyCategoryAllocations,
                    if (monthlyFixedBillsRefs) db.monthlyFixedBills,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (monthlyCategoryAllocationsRefs)
                        await $_getPrefetchedDataByColumns<
                          MonthlyBudgetPlanEntry,
                          $MonthlyBudgetPlansTable,
                          MonthlyCategoryAllocationEntry,
                          $MonthlyCategoryAllocationsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MonthlyBudgetPlansTableReferences
                              ._monthlyCategoryAllocationsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MonthlyBudgetPlansTableReferences(
                                db,
                                table,
                                p0,
                              ).monthlyCategoryAllocationsRefs,
                          currentColumn: 'month_key',
                          referencedColumn: 'month_key',
                          typedResults: items,
                        ),
                      if (monthlyFixedBillsRefs)
                        await $_getPrefetchedDataByColumns<
                          MonthlyBudgetPlanEntry,
                          $MonthlyBudgetPlansTable,
                          MonthlyFixedBillEntry,
                          $MonthlyFixedBillsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MonthlyBudgetPlansTableReferences
                              ._monthlyFixedBillsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MonthlyBudgetPlansTableReferences(
                                db,
                                table,
                                p0,
                              ).monthlyFixedBillsRefs,
                          currentColumn: 'month_key',
                          referencedColumn: 'month_key',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MonthlyBudgetPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MonthlyBudgetPlansTable,
      MonthlyBudgetPlanEntry,
      $$MonthlyBudgetPlansTableFilterComposer,
      $$MonthlyBudgetPlansTableOrderingComposer,
      $$MonthlyBudgetPlansTableAnnotationComposer,
      $$MonthlyBudgetPlansTableCreateCompanionBuilder,
      $$MonthlyBudgetPlansTableUpdateCompanionBuilder,
      (MonthlyBudgetPlanEntry, $$MonthlyBudgetPlansTableReferences),
      MonthlyBudgetPlanEntry,
      PrefetchHooks Function({
        bool monthlyCategoryAllocationsRefs,
        bool monthlyFixedBillsRefs,
      })
    >;
typedef $$MonthlyCategoryAllocationsTableCreateCompanionBuilder =
    MonthlyCategoryAllocationsCompanion Function({
      required String monthKey,
      required String categoryId,
      Value<int> assignedMinor,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$MonthlyCategoryAllocationsTableUpdateCompanionBuilder =
    MonthlyCategoryAllocationsCompanion Function({
      Value<String> monthKey,
      Value<String> categoryId,
      Value<int> assignedMinor,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$MonthlyCategoryAllocationsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $MonthlyCategoryAllocationsTable,
          MonthlyCategoryAllocationEntry
        > {
  $$MonthlyCategoryAllocationsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MonthlyBudgetPlansTable _monthKeyTable(
    _$AppDatabase db,
  ) => db.monthlyBudgetPlans.createAlias(
    'monthly_category_allocations__month_key__monthly_budget_plans__month_key',
  );

  $$MonthlyBudgetPlansTableProcessedTableManager get monthKey {
    final $_column = $_itemColumn<String>('month_key')!;

    final manager = $$MonthlyBudgetPlansTableTableManager(
      $_db,
      $_db.monthlyBudgetPlans,
    ).filter((f) => f.monthKey.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_monthKeyTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CategoryEntriesTable _categoryIdTable(_$AppDatabase db) =>
      db.categoryEntries.createAlias(
        'monthly_category_allocations__category_id__category_entries__id',
      );

  $$CategoryEntriesTableProcessedTableManager get categoryId {
    final $_column = $_itemColumn<String>('category_id')!;

    final manager = $$CategoryEntriesTableTableManager(
      $_db,
      $_db.categoryEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MonthlyCategoryAllocationsTableFilterComposer
    extends Composer<_$AppDatabase, $MonthlyCategoryAllocationsTable> {
  $$MonthlyCategoryAllocationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get assignedMinor => $composableBuilder(
    column: $table.assignedMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$MonthlyBudgetPlansTableFilterComposer get monthKey {
    final $$MonthlyBudgetPlansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.monthKey,
      referencedTable: $db.monthlyBudgetPlans,
      getReferencedColumn: (t) => t.monthKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MonthlyBudgetPlansTableFilterComposer(
            $db: $db,
            $table: $db.monthlyBudgetPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoryEntriesTableFilterComposer get categoryId {
    final $$CategoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.categoryEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MonthlyCategoryAllocationsTableOrderingComposer
    extends Composer<_$AppDatabase, $MonthlyCategoryAllocationsTable> {
  $$MonthlyCategoryAllocationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get assignedMinor => $composableBuilder(
    column: $table.assignedMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$MonthlyBudgetPlansTableOrderingComposer get monthKey {
    final $$MonthlyBudgetPlansTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.monthKey,
      referencedTable: $db.monthlyBudgetPlans,
      getReferencedColumn: (t) => t.monthKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MonthlyBudgetPlansTableOrderingComposer(
            $db: $db,
            $table: $db.monthlyBudgetPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoryEntriesTableOrderingComposer get categoryId {
    final $$CategoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.categoryEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MonthlyCategoryAllocationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MonthlyCategoryAllocationsTable> {
  $$MonthlyCategoryAllocationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get assignedMinor => $composableBuilder(
    column: $table.assignedMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$MonthlyBudgetPlansTableAnnotationComposer get monthKey {
    final $$MonthlyBudgetPlansTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.monthKey,
          referencedTable: $db.monthlyBudgetPlans,
          getReferencedColumn: (t) => t.monthKey,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyBudgetPlansTableAnnotationComposer(
                $db: $db,
                $table: $db.monthlyBudgetPlans,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  $$CategoryEntriesTableAnnotationComposer get categoryId {
    final $$CategoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categoryEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categoryEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MonthlyCategoryAllocationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MonthlyCategoryAllocationsTable,
          MonthlyCategoryAllocationEntry,
          $$MonthlyCategoryAllocationsTableFilterComposer,
          $$MonthlyCategoryAllocationsTableOrderingComposer,
          $$MonthlyCategoryAllocationsTableAnnotationComposer,
          $$MonthlyCategoryAllocationsTableCreateCompanionBuilder,
          $$MonthlyCategoryAllocationsTableUpdateCompanionBuilder,
          (
            MonthlyCategoryAllocationEntry,
            $$MonthlyCategoryAllocationsTableReferences,
          ),
          MonthlyCategoryAllocationEntry,
          PrefetchHooks Function({bool monthKey, bool categoryId})
        > {
  $$MonthlyCategoryAllocationsTableTableManager(
    _$AppDatabase db,
    $MonthlyCategoryAllocationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MonthlyCategoryAllocationsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$MonthlyCategoryAllocationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$MonthlyCategoryAllocationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> monthKey = const Value.absent(),
                Value<String> categoryId = const Value.absent(),
                Value<int> assignedMinor = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MonthlyCategoryAllocationsCompanion(
                monthKey: monthKey,
                categoryId: categoryId,
                assignedMinor: assignedMinor,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String monthKey,
                required String categoryId,
                Value<int> assignedMinor = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MonthlyCategoryAllocationsCompanion.insert(
                monthKey: monthKey,
                categoryId: categoryId,
                assignedMinor: assignedMinor,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $MonthlyCategoryAllocationsTable,
                    MonthlyCategoryAllocationEntry
                  >(table),
                  $$MonthlyCategoryAllocationsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({monthKey = false, categoryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (monthKey) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.monthKey,
                        referencedTable:
                            $$MonthlyCategoryAllocationsTableReferences
                                ._monthKeyTable(db),
                        referencedColumn:
                            $$MonthlyCategoryAllocationsTableReferences
                                ._monthKeyTable(db)
                                .monthKey,
                      ) as T;
                    }
                    if (categoryId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.categoryId,
                        referencedTable:
                            $$MonthlyCategoryAllocationsTableReferences
                                ._categoryIdTable(db),
                        referencedColumn:
                            $$MonthlyCategoryAllocationsTableReferences
                                ._categoryIdTable(db)
                                .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MonthlyCategoryAllocationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MonthlyCategoryAllocationsTable,
      MonthlyCategoryAllocationEntry,
      $$MonthlyCategoryAllocationsTableFilterComposer,
      $$MonthlyCategoryAllocationsTableOrderingComposer,
      $$MonthlyCategoryAllocationsTableAnnotationComposer,
      $$MonthlyCategoryAllocationsTableCreateCompanionBuilder,
      $$MonthlyCategoryAllocationsTableUpdateCompanionBuilder,
      (
        MonthlyCategoryAllocationEntry,
        $$MonthlyCategoryAllocationsTableReferences,
      ),
      MonthlyCategoryAllocationEntry,
      PrefetchHooks Function({bool monthKey, bool categoryId})
    >;
typedef $$MonthlyFixedBillsTableCreateCompanionBuilder =
    MonthlyFixedBillsCompanion Function({
      required String monthKey,
      required String id,
      required String name,
      Value<String> billerName,
      Value<int> dueDayOfMonth,
      Value<String> categoryLabel,
      required String iconName,
      required String colorHex,
      required String badgeBackgroundHex,
      required String iconColorHex,
      Value<int> amountMinor,
      Value<int> sortOrder,
      required int createdAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$MonthlyFixedBillsTableUpdateCompanionBuilder =
    MonthlyFixedBillsCompanion Function({
      Value<String> monthKey,
      Value<String> id,
      Value<String> name,
      Value<String> billerName,
      Value<int> dueDayOfMonth,
      Value<String> categoryLabel,
      Value<String> iconName,
      Value<String> colorHex,
      Value<String> badgeBackgroundHex,
      Value<String> iconColorHex,
      Value<int> amountMinor,
      Value<int> sortOrder,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$MonthlyFixedBillsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $MonthlyFixedBillsTable,
          MonthlyFixedBillEntry
        > {
  $$MonthlyFixedBillsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MonthlyBudgetPlansTable _monthKeyTable(_$AppDatabase db) =>
      db.monthlyBudgetPlans.createAlias(
        'monthly_fixed_bills__month_key__monthly_budget_plans__month_key',
      );

  $$MonthlyBudgetPlansTableProcessedTableManager get monthKey {
    final $_column = $_itemColumn<String>('month_key')!;

    final manager = $$MonthlyBudgetPlansTableTableManager(
      $_db,
      $_db.monthlyBudgetPlans,
    ).filter((f) => f.monthKey.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_monthKeyTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MonthlyFixedBillsTableFilterComposer
    extends Composer<_$AppDatabase, $MonthlyFixedBillsTable> {
  $$MonthlyFixedBillsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get billerName => $composableBuilder(
    column: $table.billerName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueDayOfMonth => $composableBuilder(
    column: $table.dueDayOfMonth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryLabel => $composableBuilder(
    column: $table.categoryLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$MonthlyBudgetPlansTableFilterComposer get monthKey {
    final $$MonthlyBudgetPlansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.monthKey,
      referencedTable: $db.monthlyBudgetPlans,
      getReferencedColumn: (t) => t.monthKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MonthlyBudgetPlansTableFilterComposer(
            $db: $db,
            $table: $db.monthlyBudgetPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MonthlyFixedBillsTableOrderingComposer
    extends Composer<_$AppDatabase, $MonthlyFixedBillsTable> {
  $$MonthlyFixedBillsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get billerName => $composableBuilder(
    column: $table.billerName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueDayOfMonth => $composableBuilder(
    column: $table.dueDayOfMonth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryLabel => $composableBuilder(
    column: $table.categoryLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$MonthlyBudgetPlansTableOrderingComposer get monthKey {
    final $$MonthlyBudgetPlansTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.monthKey,
      referencedTable: $db.monthlyBudgetPlans,
      getReferencedColumn: (t) => t.monthKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MonthlyBudgetPlansTableOrderingComposer(
            $db: $db,
            $table: $db.monthlyBudgetPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MonthlyFixedBillsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MonthlyFixedBillsTable> {
  $$MonthlyFixedBillsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get billerName => $composableBuilder(
    column: $table.billerName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueDayOfMonth => $composableBuilder(
    column: $table.dueDayOfMonth,
    builder: (column) => column,
  );

  GeneratedColumn<String> get categoryLabel => $composableBuilder(
    column: $table.categoryLabel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconName =>
      $composableBuilder(column: $table.iconName, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<String> get badgeBackgroundHex => $composableBuilder(
    column: $table.badgeBackgroundHex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconColorHex => $composableBuilder(
    column: $table.iconColorHex,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$MonthlyBudgetPlansTableAnnotationComposer get monthKey {
    final $$MonthlyBudgetPlansTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.monthKey,
          referencedTable: $db.monthlyBudgetPlans,
          getReferencedColumn: (t) => t.monthKey,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$MonthlyBudgetPlansTableAnnotationComposer(
                $db: $db,
                $table: $db.monthlyBudgetPlans,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$MonthlyFixedBillsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MonthlyFixedBillsTable,
          MonthlyFixedBillEntry,
          $$MonthlyFixedBillsTableFilterComposer,
          $$MonthlyFixedBillsTableOrderingComposer,
          $$MonthlyFixedBillsTableAnnotationComposer,
          $$MonthlyFixedBillsTableCreateCompanionBuilder,
          $$MonthlyFixedBillsTableUpdateCompanionBuilder,
          (MonthlyFixedBillEntry, $$MonthlyFixedBillsTableReferences),
          MonthlyFixedBillEntry,
          PrefetchHooks Function({bool monthKey})
        > {
  $$MonthlyFixedBillsTableTableManager(
    _$AppDatabase db,
    $MonthlyFixedBillsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MonthlyFixedBillsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MonthlyFixedBillsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MonthlyFixedBillsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> monthKey = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> billerName = const Value.absent(),
                Value<int> dueDayOfMonth = const Value.absent(),
                Value<String> categoryLabel = const Value.absent(),
                Value<String> iconName = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<String> badgeBackgroundHex = const Value.absent(),
                Value<String> iconColorHex = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MonthlyFixedBillsCompanion(
                monthKey: monthKey,
                id: id,
                name: name,
                billerName: billerName,
                dueDayOfMonth: dueDayOfMonth,
                categoryLabel: categoryLabel,
                iconName: iconName,
                colorHex: colorHex,
                badgeBackgroundHex: badgeBackgroundHex,
                iconColorHex: iconColorHex,
                amountMinor: amountMinor,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String monthKey,
                required String id,
                required String name,
                Value<String> billerName = const Value.absent(),
                Value<int> dueDayOfMonth = const Value.absent(),
                Value<String> categoryLabel = const Value.absent(),
                required String iconName,
                required String colorHex,
                required String badgeBackgroundHex,
                required String iconColorHex,
                Value<int> amountMinor = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MonthlyFixedBillsCompanion.insert(
                monthKey: monthKey,
                id: id,
                name: name,
                billerName: billerName,
                dueDayOfMonth: dueDayOfMonth,
                categoryLabel: categoryLabel,
                iconName: iconName,
                colorHex: colorHex,
                badgeBackgroundHex: badgeBackgroundHex,
                iconColorHex: iconColorHex,
                amountMinor: amountMinor,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MonthlyFixedBillsTable, MonthlyFixedBillEntry>(
                    table,
                  ),
                  $$MonthlyFixedBillsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({monthKey = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (monthKey) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.monthKey,
                        referencedTable: $$MonthlyFixedBillsTableReferences
                            ._monthKeyTable(db),
                        referencedColumn: $$MonthlyFixedBillsTableReferences
                            ._monthKeyTable(db)
                            .monthKey,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MonthlyFixedBillsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MonthlyFixedBillsTable,
      MonthlyFixedBillEntry,
      $$MonthlyFixedBillsTableFilterComposer,
      $$MonthlyFixedBillsTableOrderingComposer,
      $$MonthlyFixedBillsTableAnnotationComposer,
      $$MonthlyFixedBillsTableCreateCompanionBuilder,
      $$MonthlyFixedBillsTableUpdateCompanionBuilder,
      (MonthlyFixedBillEntry, $$MonthlyFixedBillsTableReferences),
      MonthlyFixedBillEntry,
      PrefetchHooks Function({bool monthKey})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$AccountEntriesTableTableManager get accountEntries =>
      $$AccountEntriesTableTableManager(_db, _db.accountEntries);
  $$SmsSyncSettingEntriesTableTableManager get smsSyncSettingEntries =>
      $$SmsSyncSettingEntriesTableTableManager(_db, _db.smsSyncSettingEntries);
  $$SmsAccountMappingsTableTableManager get smsAccountMappings =>
      $$SmsAccountMappingsTableTableManager(_db, _db.smsAccountMappings);
  $$PendingSmsTransactionsTableTableManager get pendingSmsTransactions =>
      $$PendingSmsTransactionsTableTableManager(
        _db,
        _db.pendingSmsTransactions,
      );
  $$TransactionEntriesTableTableManager get transactionEntries =>
      $$TransactionEntriesTableTableManager(_db, _db.transactionEntries);
  $$CategoryEntriesTableTableManager get categoryEntries =>
      $$CategoryEntriesTableTableManager(_db, _db.categoryEntries);
  $$LearnedSmsTemplatesTableTableManager get learnedSmsTemplates =>
      $$LearnedSmsTemplatesTableTableManager(_db, _db.learnedSmsTemplates);
  $$MonthlyBudgetPlansTableTableManager get monthlyBudgetPlans =>
      $$MonthlyBudgetPlansTableTableManager(_db, _db.monthlyBudgetPlans);
  $$MonthlyCategoryAllocationsTableTableManager
  get monthlyCategoryAllocations =>
      $$MonthlyCategoryAllocationsTableTableManager(
        _db,
        _db.monthlyCategoryAllocations,
      );
  $$MonthlyFixedBillsTableTableManager get monthlyFixedBills =>
      $$MonthlyFixedBillsTableTableManager(_db, _db.monthlyFixedBills);
}
