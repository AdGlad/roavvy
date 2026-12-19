// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'roavvy_database.dart';

// ignore_for_file: type=lint
class $ScanMetadataTable extends ScanMetadata
    with TableInfo<$ScanMetadataTable, ScanMetadataRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScanMetadataTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScanAtMeta = const VerificationMeta(
    'lastScanAt',
  );
  @override
  late final GeneratedColumn<String> lastScanAt = GeneratedColumn<String>(
    'last_scan_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bootstrapCompletedAtMeta =
      const VerificationMeta('bootstrapCompletedAt');
  @override
  late final GeneratedColumn<String> bootstrapCompletedAt =
      GeneratedColumn<String>(
        'bootstrap_completed_at',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _hasSeenOnboardingAtMeta =
      const VerificationMeta('hasSeenOnboardingAt');
  @override
  late final GeneratedColumn<String> hasSeenOnboardingAt =
      GeneratedColumn<String>(
        'has_seen_onboarding_at',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    lastScanAt,
    bootstrapCompletedAt,
    hasSeenOnboardingAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scan_metadata';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScanMetadataRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_scan_at')) {
      context.handle(
        _lastScanAtMeta,
        lastScanAt.isAcceptableOrUnknown(
          data['last_scan_at']!,
          _lastScanAtMeta,
        ),
      );
    }
    if (data.containsKey('bootstrap_completed_at')) {
      context.handle(
        _bootstrapCompletedAtMeta,
        bootstrapCompletedAt.isAcceptableOrUnknown(
          data['bootstrap_completed_at']!,
          _bootstrapCompletedAtMeta,
        ),
      );
    }
    if (data.containsKey('has_seen_onboarding_at')) {
      context.handle(
        _hasSeenOnboardingAtMeta,
        hasSeenOnboardingAt.isAcceptableOrUnknown(
          data['has_seen_onboarding_at']!,
          _hasSeenOnboardingAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ScanMetadataRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScanMetadataRow(
      id:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}id'],
          )!,
      lastScanAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_scan_at'],
      ),
      bootstrapCompletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bootstrap_completed_at'],
      ),
      hasSeenOnboardingAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}has_seen_onboarding_at'],
      ),
    );
  }

  @override
  $ScanMetadataTable createAlias(String alias) {
    return $ScanMetadataTable(attachedDatabase, alias);
  }
}

class ScanMetadataRow extends DataClass implements Insertable<ScanMetadataRow> {
  final int id;
  final String? lastScanAt;
  final String? bootstrapCompletedAt;
  final String? hasSeenOnboardingAt;
  const ScanMetadataRow({
    required this.id,
    this.lastScanAt,
    this.bootstrapCompletedAt,
    this.hasSeenOnboardingAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || lastScanAt != null) {
      map['last_scan_at'] = Variable<String>(lastScanAt);
    }
    if (!nullToAbsent || bootstrapCompletedAt != null) {
      map['bootstrap_completed_at'] = Variable<String>(bootstrapCompletedAt);
    }
    if (!nullToAbsent || hasSeenOnboardingAt != null) {
      map['has_seen_onboarding_at'] = Variable<String>(hasSeenOnboardingAt);
    }
    return map;
  }

  ScanMetadataCompanion toCompanion(bool nullToAbsent) {
    return ScanMetadataCompanion(
      id: Value(id),
      lastScanAt:
          lastScanAt == null && nullToAbsent
              ? const Value.absent()
              : Value(lastScanAt),
      bootstrapCompletedAt:
          bootstrapCompletedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(bootstrapCompletedAt),
      hasSeenOnboardingAt:
          hasSeenOnboardingAt == null && nullToAbsent
              ? const Value.absent()
              : Value(hasSeenOnboardingAt),
    );
  }

  factory ScanMetadataRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScanMetadataRow(
      id: serializer.fromJson<int>(json['id']),
      lastScanAt: serializer.fromJson<String?>(json['lastScanAt']),
      bootstrapCompletedAt: serializer.fromJson<String?>(
        json['bootstrapCompletedAt'],
      ),
      hasSeenOnboardingAt: serializer.fromJson<String?>(
        json['hasSeenOnboardingAt'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastScanAt': serializer.toJson<String?>(lastScanAt),
      'bootstrapCompletedAt': serializer.toJson<String?>(bootstrapCompletedAt),
      'hasSeenOnboardingAt': serializer.toJson<String?>(hasSeenOnboardingAt),
    };
  }

  ScanMetadataRow copyWith({
    int? id,
    Value<String?> lastScanAt = const Value.absent(),
    Value<String?> bootstrapCompletedAt = const Value.absent(),
    Value<String?> hasSeenOnboardingAt = const Value.absent(),
  }) => ScanMetadataRow(
    id: id ?? this.id,
    lastScanAt: lastScanAt.present ? lastScanAt.value : this.lastScanAt,
    bootstrapCompletedAt:
        bootstrapCompletedAt.present
            ? bootstrapCompletedAt.value
            : this.bootstrapCompletedAt,
    hasSeenOnboardingAt:
        hasSeenOnboardingAt.present
            ? hasSeenOnboardingAt.value
            : this.hasSeenOnboardingAt,
  );
  ScanMetadataRow copyWithCompanion(ScanMetadataCompanion data) {
    return ScanMetadataRow(
      id: data.id.present ? data.id.value : this.id,
      lastScanAt:
          data.lastScanAt.present ? data.lastScanAt.value : this.lastScanAt,
      bootstrapCompletedAt:
          data.bootstrapCompletedAt.present
              ? data.bootstrapCompletedAt.value
              : this.bootstrapCompletedAt,
      hasSeenOnboardingAt:
          data.hasSeenOnboardingAt.present
              ? data.hasSeenOnboardingAt.value
              : this.hasSeenOnboardingAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScanMetadataRow(')
          ..write('id: $id, ')
          ..write('lastScanAt: $lastScanAt, ')
          ..write('bootstrapCompletedAt: $bootstrapCompletedAt, ')
          ..write('hasSeenOnboardingAt: $hasSeenOnboardingAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, lastScanAt, bootstrapCompletedAt, hasSeenOnboardingAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScanMetadataRow &&
          other.id == this.id &&
          other.lastScanAt == this.lastScanAt &&
          other.bootstrapCompletedAt == this.bootstrapCompletedAt &&
          other.hasSeenOnboardingAt == this.hasSeenOnboardingAt);
}

class ScanMetadataCompanion extends UpdateCompanion<ScanMetadataRow> {
  final Value<int> id;
  final Value<String?> lastScanAt;
  final Value<String?> bootstrapCompletedAt;
  final Value<String?> hasSeenOnboardingAt;
  const ScanMetadataCompanion({
    this.id = const Value.absent(),
    this.lastScanAt = const Value.absent(),
    this.bootstrapCompletedAt = const Value.absent(),
    this.hasSeenOnboardingAt = const Value.absent(),
  });
  ScanMetadataCompanion.insert({
    this.id = const Value.absent(),
    this.lastScanAt = const Value.absent(),
    this.bootstrapCompletedAt = const Value.absent(),
    this.hasSeenOnboardingAt = const Value.absent(),
  });
  static Insertable<ScanMetadataRow> custom({
    Expression<int>? id,
    Expression<String>? lastScanAt,
    Expression<String>? bootstrapCompletedAt,
    Expression<String>? hasSeenOnboardingAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastScanAt != null) 'last_scan_at': lastScanAt,
      if (bootstrapCompletedAt != null)
        'bootstrap_completed_at': bootstrapCompletedAt,
      if (hasSeenOnboardingAt != null)
        'has_seen_onboarding_at': hasSeenOnboardingAt,
    });
  }

  ScanMetadataCompanion copyWith({
    Value<int>? id,
    Value<String?>? lastScanAt,
    Value<String?>? bootstrapCompletedAt,
    Value<String?>? hasSeenOnboardingAt,
  }) {
    return ScanMetadataCompanion(
      id: id ?? this.id,
      lastScanAt: lastScanAt ?? this.lastScanAt,
      bootstrapCompletedAt: bootstrapCompletedAt ?? this.bootstrapCompletedAt,
      hasSeenOnboardingAt: hasSeenOnboardingAt ?? this.hasSeenOnboardingAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastScanAt.present) {
      map['last_scan_at'] = Variable<String>(lastScanAt.value);
    }
    if (bootstrapCompletedAt.present) {
      map['bootstrap_completed_at'] = Variable<String>(
        bootstrapCompletedAt.value,
      );
    }
    if (hasSeenOnboardingAt.present) {
      map['has_seen_onboarding_at'] = Variable<String>(
        hasSeenOnboardingAt.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScanMetadataCompanion(')
          ..write('id: $id, ')
          ..write('lastScanAt: $lastScanAt, ')
          ..write('bootstrapCompletedAt: $bootstrapCompletedAt, ')
          ..write('hasSeenOnboardingAt: $hasSeenOnboardingAt')
          ..write(')'))
        .toString();
  }
}

class $InferredCountryVisitsTable extends InferredCountryVisits
    with TableInfo<$InferredCountryVisitsTable, InferredVisitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $InferredCountryVisitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _inferredAtMeta = const VerificationMeta(
    'inferredAt',
  );
  @override
  late final GeneratedColumn<DateTime> inferredAt = GeneratedColumn<DateTime>(
    'inferred_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoCountMeta = const VerificationMeta(
    'photoCount',
  );
  @override
  late final GeneratedColumn<int> photoCount = GeneratedColumn<int>(
    'photo_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstSeenMeta = const VerificationMeta(
    'firstSeen',
  );
  @override
  late final GeneratedColumn<DateTime> firstSeen = GeneratedColumn<DateTime>(
    'first_seen',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeenMeta = const VerificationMeta(
    'lastSeen',
  );
  @override
  late final GeneratedColumn<DateTime> lastSeen = GeneratedColumn<DateTime>(
    'last_seen',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    countryCode,
    inferredAt,
    photoCount,
    firstSeen,
    lastSeen,
    isDirty,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'inferred_country_visits';
  @override
  VerificationContext validateIntegrity(
    Insertable<InferredVisitRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('inferred_at')) {
      context.handle(
        _inferredAtMeta,
        inferredAt.isAcceptableOrUnknown(data['inferred_at']!, _inferredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_inferredAtMeta);
    }
    if (data.containsKey('photo_count')) {
      context.handle(
        _photoCountMeta,
        photoCount.isAcceptableOrUnknown(data['photo_count']!, _photoCountMeta),
      );
    } else if (isInserting) {
      context.missing(_photoCountMeta);
    }
    if (data.containsKey('first_seen')) {
      context.handle(
        _firstSeenMeta,
        firstSeen.isAcceptableOrUnknown(data['first_seen']!, _firstSeenMeta),
      );
    }
    if (data.containsKey('last_seen')) {
      context.handle(
        _lastSeenMeta,
        lastSeen.isAcceptableOrUnknown(data['last_seen']!, _lastSeenMeta),
      );
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {countryCode};
  @override
  InferredVisitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return InferredVisitRow(
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      inferredAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}inferred_at'],
          )!,
      photoCount:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}photo_count'],
          )!,
      firstSeen: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}first_seen'],
      ),
      lastSeen: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_seen'],
      ),
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $InferredCountryVisitsTable createAlias(String alias) {
    return $InferredCountryVisitsTable(attachedDatabase, alias);
  }
}

class InferredVisitRow extends DataClass
    implements Insertable<InferredVisitRow> {
  final String countryCode;
  final DateTime inferredAt;
  final int photoCount;
  final DateTime? firstSeen;
  final DateTime? lastSeen;
  final int isDirty;
  final String? syncedAt;
  const InferredVisitRow({
    required this.countryCode,
    required this.inferredAt,
    required this.photoCount,
    this.firstSeen,
    this.lastSeen,
    required this.isDirty,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['country_code'] = Variable<String>(countryCode);
    map['inferred_at'] = Variable<DateTime>(inferredAt);
    map['photo_count'] = Variable<int>(photoCount);
    if (!nullToAbsent || firstSeen != null) {
      map['first_seen'] = Variable<DateTime>(firstSeen);
    }
    if (!nullToAbsent || lastSeen != null) {
      map['last_seen'] = Variable<DateTime>(lastSeen);
    }
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  InferredCountryVisitsCompanion toCompanion(bool nullToAbsent) {
    return InferredCountryVisitsCompanion(
      countryCode: Value(countryCode),
      inferredAt: Value(inferredAt),
      photoCount: Value(photoCount),
      firstSeen:
          firstSeen == null && nullToAbsent
              ? const Value.absent()
              : Value(firstSeen),
      lastSeen:
          lastSeen == null && nullToAbsent
              ? const Value.absent()
              : Value(lastSeen),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
    );
  }

  factory InferredVisitRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return InferredVisitRow(
      countryCode: serializer.fromJson<String>(json['countryCode']),
      inferredAt: serializer.fromJson<DateTime>(json['inferredAt']),
      photoCount: serializer.fromJson<int>(json['photoCount']),
      firstSeen: serializer.fromJson<DateTime?>(json['firstSeen']),
      lastSeen: serializer.fromJson<DateTime?>(json['lastSeen']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'countryCode': serializer.toJson<String>(countryCode),
      'inferredAt': serializer.toJson<DateTime>(inferredAt),
      'photoCount': serializer.toJson<int>(photoCount),
      'firstSeen': serializer.toJson<DateTime?>(firstSeen),
      'lastSeen': serializer.toJson<DateTime?>(lastSeen),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  InferredVisitRow copyWith({
    String? countryCode,
    DateTime? inferredAt,
    int? photoCount,
    Value<DateTime?> firstSeen = const Value.absent(),
    Value<DateTime?> lastSeen = const Value.absent(),
    int? isDirty,
    Value<String?> syncedAt = const Value.absent(),
  }) => InferredVisitRow(
    countryCode: countryCode ?? this.countryCode,
    inferredAt: inferredAt ?? this.inferredAt,
    photoCount: photoCount ?? this.photoCount,
    firstSeen: firstSeen.present ? firstSeen.value : this.firstSeen,
    lastSeen: lastSeen.present ? lastSeen.value : this.lastSeen,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  InferredVisitRow copyWithCompanion(InferredCountryVisitsCompanion data) {
    return InferredVisitRow(
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      inferredAt:
          data.inferredAt.present ? data.inferredAt.value : this.inferredAt,
      photoCount:
          data.photoCount.present ? data.photoCount.value : this.photoCount,
      firstSeen: data.firstSeen.present ? data.firstSeen.value : this.firstSeen,
      lastSeen: data.lastSeen.present ? data.lastSeen.value : this.lastSeen,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('InferredVisitRow(')
          ..write('countryCode: $countryCode, ')
          ..write('inferredAt: $inferredAt, ')
          ..write('photoCount: $photoCount, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    countryCode,
    inferredAt,
    photoCount,
    firstSeen,
    lastSeen,
    isDirty,
    syncedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InferredVisitRow &&
          other.countryCode == this.countryCode &&
          other.inferredAt == this.inferredAt &&
          other.photoCount == this.photoCount &&
          other.firstSeen == this.firstSeen &&
          other.lastSeen == this.lastSeen &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt);
}

class InferredCountryVisitsCompanion extends UpdateCompanion<InferredVisitRow> {
  final Value<String> countryCode;
  final Value<DateTime> inferredAt;
  final Value<int> photoCount;
  final Value<DateTime?> firstSeen;
  final Value<DateTime?> lastSeen;
  final Value<int> isDirty;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const InferredCountryVisitsCompanion({
    this.countryCode = const Value.absent(),
    this.inferredAt = const Value.absent(),
    this.photoCount = const Value.absent(),
    this.firstSeen = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  InferredCountryVisitsCompanion.insert({
    required String countryCode,
    required DateTime inferredAt,
    required int photoCount,
    this.firstSeen = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : countryCode = Value(countryCode),
       inferredAt = Value(inferredAt),
       photoCount = Value(photoCount);
  static Insertable<InferredVisitRow> custom({
    Expression<String>? countryCode,
    Expression<DateTime>? inferredAt,
    Expression<int>? photoCount,
    Expression<DateTime>? firstSeen,
    Expression<DateTime>? lastSeen,
    Expression<int>? isDirty,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (countryCode != null) 'country_code': countryCode,
      if (inferredAt != null) 'inferred_at': inferredAt,
      if (photoCount != null) 'photo_count': photoCount,
      if (firstSeen != null) 'first_seen': firstSeen,
      if (lastSeen != null) 'last_seen': lastSeen,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  InferredCountryVisitsCompanion copyWith({
    Value<String>? countryCode,
    Value<DateTime>? inferredAt,
    Value<int>? photoCount,
    Value<DateTime?>? firstSeen,
    Value<DateTime?>? lastSeen,
    Value<int>? isDirty,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return InferredCountryVisitsCompanion(
      countryCode: countryCode ?? this.countryCode,
      inferredAt: inferredAt ?? this.inferredAt,
      photoCount: photoCount ?? this.photoCount,
      firstSeen: firstSeen ?? this.firstSeen,
      lastSeen: lastSeen ?? this.lastSeen,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (inferredAt.present) {
      map['inferred_at'] = Variable<DateTime>(inferredAt.value);
    }
    if (photoCount.present) {
      map['photo_count'] = Variable<int>(photoCount.value);
    }
    if (firstSeen.present) {
      map['first_seen'] = Variable<DateTime>(firstSeen.value);
    }
    if (lastSeen.present) {
      map['last_seen'] = Variable<DateTime>(lastSeen.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('InferredCountryVisitsCompanion(')
          ..write('countryCode: $countryCode, ')
          ..write('inferredAt: $inferredAt, ')
          ..write('photoCount: $photoCount, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UserAddedCountriesTable extends UserAddedCountries
    with TableInfo<$UserAddedCountriesTable, AddedCountryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UserAddedCountriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    countryCode,
    addedAt,
    isDirty,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'user_added_countries';
  @override
  VerificationContext validateIntegrity(
    Insertable<AddedCountryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {countryCode};
  @override
  AddedCountryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AddedCountryRow(
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      addedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}added_at'],
          )!,
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $UserAddedCountriesTable createAlias(String alias) {
    return $UserAddedCountriesTable(attachedDatabase, alias);
  }
}

class AddedCountryRow extends DataClass implements Insertable<AddedCountryRow> {
  final String countryCode;
  final DateTime addedAt;
  final int isDirty;
  final String? syncedAt;
  const AddedCountryRow({
    required this.countryCode,
    required this.addedAt,
    required this.isDirty,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['country_code'] = Variable<String>(countryCode);
    map['added_at'] = Variable<DateTime>(addedAt);
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  UserAddedCountriesCompanion toCompanion(bool nullToAbsent) {
    return UserAddedCountriesCompanion(
      countryCode: Value(countryCode),
      addedAt: Value(addedAt),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
    );
  }

  factory AddedCountryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AddedCountryRow(
      countryCode: serializer.fromJson<String>(json['countryCode']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'countryCode': serializer.toJson<String>(countryCode),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  AddedCountryRow copyWith({
    String? countryCode,
    DateTime? addedAt,
    int? isDirty,
    Value<String?> syncedAt = const Value.absent(),
  }) => AddedCountryRow(
    countryCode: countryCode ?? this.countryCode,
    addedAt: addedAt ?? this.addedAt,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  AddedCountryRow copyWithCompanion(UserAddedCountriesCompanion data) {
    return AddedCountryRow(
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AddedCountryRow(')
          ..write('countryCode: $countryCode, ')
          ..write('addedAt: $addedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(countryCode, addedAt, isDirty, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AddedCountryRow &&
          other.countryCode == this.countryCode &&
          other.addedAt == this.addedAt &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt);
}

class UserAddedCountriesCompanion extends UpdateCompanion<AddedCountryRow> {
  final Value<String> countryCode;
  final Value<DateTime> addedAt;
  final Value<int> isDirty;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const UserAddedCountriesCompanion({
    this.countryCode = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UserAddedCountriesCompanion.insert({
    required String countryCode,
    required DateTime addedAt,
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : countryCode = Value(countryCode),
       addedAt = Value(addedAt);
  static Insertable<AddedCountryRow> custom({
    Expression<String>? countryCode,
    Expression<DateTime>? addedAt,
    Expression<int>? isDirty,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (countryCode != null) 'country_code': countryCode,
      if (addedAt != null) 'added_at': addedAt,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UserAddedCountriesCompanion copyWith({
    Value<String>? countryCode,
    Value<DateTime>? addedAt,
    Value<int>? isDirty,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return UserAddedCountriesCompanion(
      countryCode: countryCode ?? this.countryCode,
      addedAt: addedAt ?? this.addedAt,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UserAddedCountriesCompanion(')
          ..write('countryCode: $countryCode, ')
          ..write('addedAt: $addedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UserRemovedCountriesTable extends UserRemovedCountries
    with TableInfo<$UserRemovedCountriesTable, RemovedCountryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UserRemovedCountriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _removedAtMeta = const VerificationMeta(
    'removedAt',
  );
  @override
  late final GeneratedColumn<DateTime> removedAt = GeneratedColumn<DateTime>(
    'removed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    countryCode,
    removedAt,
    isDirty,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'user_removed_countries';
  @override
  VerificationContext validateIntegrity(
    Insertable<RemovedCountryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('removed_at')) {
      context.handle(
        _removedAtMeta,
        removedAt.isAcceptableOrUnknown(data['removed_at']!, _removedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_removedAtMeta);
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {countryCode};
  @override
  RemovedCountryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RemovedCountryRow(
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      removedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}removed_at'],
          )!,
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $UserRemovedCountriesTable createAlias(String alias) {
    return $UserRemovedCountriesTable(attachedDatabase, alias);
  }
}

class RemovedCountryRow extends DataClass
    implements Insertable<RemovedCountryRow> {
  final String countryCode;
  final DateTime removedAt;
  final int isDirty;
  final String? syncedAt;
  const RemovedCountryRow({
    required this.countryCode,
    required this.removedAt,
    required this.isDirty,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['country_code'] = Variable<String>(countryCode);
    map['removed_at'] = Variable<DateTime>(removedAt);
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  UserRemovedCountriesCompanion toCompanion(bool nullToAbsent) {
    return UserRemovedCountriesCompanion(
      countryCode: Value(countryCode),
      removedAt: Value(removedAt),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
    );
  }

  factory RemovedCountryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RemovedCountryRow(
      countryCode: serializer.fromJson<String>(json['countryCode']),
      removedAt: serializer.fromJson<DateTime>(json['removedAt']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'countryCode': serializer.toJson<String>(countryCode),
      'removedAt': serializer.toJson<DateTime>(removedAt),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  RemovedCountryRow copyWith({
    String? countryCode,
    DateTime? removedAt,
    int? isDirty,
    Value<String?> syncedAt = const Value.absent(),
  }) => RemovedCountryRow(
    countryCode: countryCode ?? this.countryCode,
    removedAt: removedAt ?? this.removedAt,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  RemovedCountryRow copyWithCompanion(UserRemovedCountriesCompanion data) {
    return RemovedCountryRow(
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      removedAt: data.removedAt.present ? data.removedAt.value : this.removedAt,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RemovedCountryRow(')
          ..write('countryCode: $countryCode, ')
          ..write('removedAt: $removedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(countryCode, removedAt, isDirty, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RemovedCountryRow &&
          other.countryCode == this.countryCode &&
          other.removedAt == this.removedAt &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt);
}

class UserRemovedCountriesCompanion extends UpdateCompanion<RemovedCountryRow> {
  final Value<String> countryCode;
  final Value<DateTime> removedAt;
  final Value<int> isDirty;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const UserRemovedCountriesCompanion({
    this.countryCode = const Value.absent(),
    this.removedAt = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UserRemovedCountriesCompanion.insert({
    required String countryCode,
    required DateTime removedAt,
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : countryCode = Value(countryCode),
       removedAt = Value(removedAt);
  static Insertable<RemovedCountryRow> custom({
    Expression<String>? countryCode,
    Expression<DateTime>? removedAt,
    Expression<int>? isDirty,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (countryCode != null) 'country_code': countryCode,
      if (removedAt != null) 'removed_at': removedAt,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UserRemovedCountriesCompanion copyWith({
    Value<String>? countryCode,
    Value<DateTime>? removedAt,
    Value<int>? isDirty,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return UserRemovedCountriesCompanion(
      countryCode: countryCode ?? this.countryCode,
      removedAt: removedAt ?? this.removedAt,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (removedAt.present) {
      map['removed_at'] = Variable<DateTime>(removedAt.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UserRemovedCountriesCompanion(')
          ..write('countryCode: $countryCode, ')
          ..write('removedAt: $removedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UnlockedAchievementsTable extends UnlockedAchievements
    with TableInfo<$UnlockedAchievementsTable, UnlockedAchievementRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UnlockedAchievementsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _achievementIdMeta = const VerificationMeta(
    'achievementId',
  );
  @override
  late final GeneratedColumn<String> achievementId = GeneratedColumn<String>(
    'achievement_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unlockedAtMeta = const VerificationMeta(
    'unlockedAt',
  );
  @override
  late final GeneratedColumn<DateTime> unlockedAt = GeneratedColumn<DateTime>(
    'unlocked_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<DateTime> syncedAt = GeneratedColumn<DateTime>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    achievementId,
    unlockedAt,
    isDirty,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'unlocked_achievements';
  @override
  VerificationContext validateIntegrity(
    Insertable<UnlockedAchievementRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('achievement_id')) {
      context.handle(
        _achievementIdMeta,
        achievementId.isAcceptableOrUnknown(
          data['achievement_id']!,
          _achievementIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_achievementIdMeta);
    }
    if (data.containsKey('unlocked_at')) {
      context.handle(
        _unlockedAtMeta,
        unlockedAt.isAcceptableOrUnknown(data['unlocked_at']!, _unlockedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_unlockedAtMeta);
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {achievementId};
  @override
  UnlockedAchievementRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UnlockedAchievementRow(
      achievementId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}achievement_id'],
          )!,
      unlockedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}unlocked_at'],
          )!,
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $UnlockedAchievementsTable createAlias(String alias) {
    return $UnlockedAchievementsTable(attachedDatabase, alias);
  }
}

class UnlockedAchievementRow extends DataClass
    implements Insertable<UnlockedAchievementRow> {
  final String achievementId;
  final DateTime unlockedAt;
  final int isDirty;
  final DateTime? syncedAt;
  const UnlockedAchievementRow({
    required this.achievementId,
    required this.unlockedAt,
    required this.isDirty,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['achievement_id'] = Variable<String>(achievementId);
    map['unlocked_at'] = Variable<DateTime>(unlockedAt);
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<DateTime>(syncedAt);
    }
    return map;
  }

  UnlockedAchievementsCompanion toCompanion(bool nullToAbsent) {
    return UnlockedAchievementsCompanion(
      achievementId: Value(achievementId),
      unlockedAt: Value(unlockedAt),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
    );
  }

  factory UnlockedAchievementRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UnlockedAchievementRow(
      achievementId: serializer.fromJson<String>(json['achievementId']),
      unlockedAt: serializer.fromJson<DateTime>(json['unlockedAt']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<DateTime?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'achievementId': serializer.toJson<String>(achievementId),
      'unlockedAt': serializer.toJson<DateTime>(unlockedAt),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<DateTime?>(syncedAt),
    };
  }

  UnlockedAchievementRow copyWith({
    String? achievementId,
    DateTime? unlockedAt,
    int? isDirty,
    Value<DateTime?> syncedAt = const Value.absent(),
  }) => UnlockedAchievementRow(
    achievementId: achievementId ?? this.achievementId,
    unlockedAt: unlockedAt ?? this.unlockedAt,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  UnlockedAchievementRow copyWithCompanion(UnlockedAchievementsCompanion data) {
    return UnlockedAchievementRow(
      achievementId:
          data.achievementId.present
              ? data.achievementId.value
              : this.achievementId,
      unlockedAt:
          data.unlockedAt.present ? data.unlockedAt.value : this.unlockedAt,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UnlockedAchievementRow(')
          ..write('achievementId: $achievementId, ')
          ..write('unlockedAt: $unlockedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(achievementId, unlockedAt, isDirty, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UnlockedAchievementRow &&
          other.achievementId == this.achievementId &&
          other.unlockedAt == this.unlockedAt &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt);
}

class UnlockedAchievementsCompanion
    extends UpdateCompanion<UnlockedAchievementRow> {
  final Value<String> achievementId;
  final Value<DateTime> unlockedAt;
  final Value<int> isDirty;
  final Value<DateTime?> syncedAt;
  final Value<int> rowid;
  const UnlockedAchievementsCompanion({
    this.achievementId = const Value.absent(),
    this.unlockedAt = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UnlockedAchievementsCompanion.insert({
    required String achievementId,
    required DateTime unlockedAt,
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : achievementId = Value(achievementId),
       unlockedAt = Value(unlockedAt);
  static Insertable<UnlockedAchievementRow> custom({
    Expression<String>? achievementId,
    Expression<DateTime>? unlockedAt,
    Expression<int>? isDirty,
    Expression<DateTime>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (achievementId != null) 'achievement_id': achievementId,
      if (unlockedAt != null) 'unlocked_at': unlockedAt,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UnlockedAchievementsCompanion copyWith({
    Value<String>? achievementId,
    Value<DateTime>? unlockedAt,
    Value<int>? isDirty,
    Value<DateTime?>? syncedAt,
    Value<int>? rowid,
  }) {
    return UnlockedAchievementsCompanion(
      achievementId: achievementId ?? this.achievementId,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (achievementId.present) {
      map['achievement_id'] = Variable<String>(achievementId.value);
    }
    if (unlockedAt.present) {
      map['unlocked_at'] = Variable<DateTime>(unlockedAt.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<DateTime>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UnlockedAchievementsCompanion(')
          ..write('achievementId: $achievementId, ')
          ..write('unlockedAt: $unlockedAt, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ShareTokensTable extends ShareTokens
    with TableInfo<$ShareTokensTable, ShareTokenRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShareTokensTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tokenMeta = const VerificationMeta('token');
  @override
  late final GeneratedColumn<String> token = GeneratedColumn<String>(
    'token',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, token];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'share_tokens';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShareTokenRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('token')) {
      context.handle(
        _tokenMeta,
        token.isAcceptableOrUnknown(data['token']!, _tokenMeta),
      );
    } else if (isInserting) {
      context.missing(_tokenMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShareTokenRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShareTokenRow(
      id:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}id'],
          )!,
      token:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}token'],
          )!,
    );
  }

  @override
  $ShareTokensTable createAlias(String alias) {
    return $ShareTokensTable(attachedDatabase, alias);
  }
}

class ShareTokenRow extends DataClass implements Insertable<ShareTokenRow> {
  final int id;
  final String token;
  const ShareTokenRow({required this.id, required this.token});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['token'] = Variable<String>(token);
    return map;
  }

  ShareTokensCompanion toCompanion(bool nullToAbsent) {
    return ShareTokensCompanion(id: Value(id), token: Value(token));
  }

  factory ShareTokenRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShareTokenRow(
      id: serializer.fromJson<int>(json['id']),
      token: serializer.fromJson<String>(json['token']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'token': serializer.toJson<String>(token),
    };
  }

  ShareTokenRow copyWith({int? id, String? token}) =>
      ShareTokenRow(id: id ?? this.id, token: token ?? this.token);
  ShareTokenRow copyWithCompanion(ShareTokensCompanion data) {
    return ShareTokenRow(
      id: data.id.present ? data.id.value : this.id,
      token: data.token.present ? data.token.value : this.token,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShareTokenRow(')
          ..write('id: $id, ')
          ..write('token: $token')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, token);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShareTokenRow &&
          other.id == this.id &&
          other.token == this.token);
}

class ShareTokensCompanion extends UpdateCompanion<ShareTokenRow> {
  final Value<int> id;
  final Value<String> token;
  const ShareTokensCompanion({
    this.id = const Value.absent(),
    this.token = const Value.absent(),
  });
  ShareTokensCompanion.insert({
    this.id = const Value.absent(),
    required String token,
  }) : token = Value(token);
  static Insertable<ShareTokenRow> custom({
    Expression<int>? id,
    Expression<String>? token,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (token != null) 'token': token,
    });
  }

  ShareTokensCompanion copyWith({Value<int>? id, Value<String>? token}) {
    return ShareTokensCompanion(id: id ?? this.id, token: token ?? this.token);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (token.present) {
      map['token'] = Variable<String>(token.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShareTokensCompanion(')
          ..write('id: $id, ')
          ..write('token: $token')
          ..write(')'))
        .toString();
  }
}

class $RegionVisitsTable extends RegionVisits
    with TableInfo<$RegionVisitsTable, RegionVisitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RegionVisitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _tripIdMeta = const VerificationMeta('tripId');
  @override
  late final GeneratedColumn<String> tripId = GeneratedColumn<String>(
    'trip_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _regionCodeMeta = const VerificationMeta(
    'regionCode',
  );
  @override
  late final GeneratedColumn<String> regionCode = GeneratedColumn<String>(
    'region_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstSeenMeta = const VerificationMeta(
    'firstSeen',
  );
  @override
  late final GeneratedColumn<DateTime> firstSeen = GeneratedColumn<DateTime>(
    'first_seen',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastSeenMeta = const VerificationMeta(
    'lastSeen',
  );
  @override
  late final GeneratedColumn<DateTime> lastSeen = GeneratedColumn<DateTime>(
    'last_seen',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoCountMeta = const VerificationMeta(
    'photoCount',
  );
  @override
  late final GeneratedColumn<int> photoCount = GeneratedColumn<int>(
    'photo_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    tripId,
    regionCode,
    countryCode,
    firstSeen,
    lastSeen,
    photoCount,
    isDirty,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'region_visits';
  @override
  VerificationContext validateIntegrity(
    Insertable<RegionVisitRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('trip_id')) {
      context.handle(
        _tripIdMeta,
        tripId.isAcceptableOrUnknown(data['trip_id']!, _tripIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tripIdMeta);
    }
    if (data.containsKey('region_code')) {
      context.handle(
        _regionCodeMeta,
        regionCode.isAcceptableOrUnknown(data['region_code']!, _regionCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_regionCodeMeta);
    }
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('first_seen')) {
      context.handle(
        _firstSeenMeta,
        firstSeen.isAcceptableOrUnknown(data['first_seen']!, _firstSeenMeta),
      );
    } else if (isInserting) {
      context.missing(_firstSeenMeta);
    }
    if (data.containsKey('last_seen')) {
      context.handle(
        _lastSeenMeta,
        lastSeen.isAcceptableOrUnknown(data['last_seen']!, _lastSeenMeta),
      );
    } else if (isInserting) {
      context.missing(_lastSeenMeta);
    }
    if (data.containsKey('photo_count')) {
      context.handle(
        _photoCountMeta,
        photoCount.isAcceptableOrUnknown(data['photo_count']!, _photoCountMeta),
      );
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {tripId, regionCode};
  @override
  RegionVisitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RegionVisitRow(
      tripId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}trip_id'],
          )!,
      regionCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}region_code'],
          )!,
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      firstSeen:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}first_seen'],
          )!,
      lastSeen:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}last_seen'],
          )!,
      photoCount:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}photo_count'],
          )!,
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $RegionVisitsTable createAlias(String alias) {
    return $RegionVisitsTable(attachedDatabase, alias);
  }
}

class RegionVisitRow extends DataClass implements Insertable<RegionVisitRow> {
  final String tripId;
  final String regionCode;
  final String countryCode;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final int photoCount;
  final int isDirty;
  final String? syncedAt;
  const RegionVisitRow({
    required this.tripId,
    required this.regionCode,
    required this.countryCode,
    required this.firstSeen,
    required this.lastSeen,
    required this.photoCount,
    required this.isDirty,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['trip_id'] = Variable<String>(tripId);
    map['region_code'] = Variable<String>(regionCode);
    map['country_code'] = Variable<String>(countryCode);
    map['first_seen'] = Variable<DateTime>(firstSeen);
    map['last_seen'] = Variable<DateTime>(lastSeen);
    map['photo_count'] = Variable<int>(photoCount);
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  RegionVisitsCompanion toCompanion(bool nullToAbsent) {
    return RegionVisitsCompanion(
      tripId: Value(tripId),
      regionCode: Value(regionCode),
      countryCode: Value(countryCode),
      firstSeen: Value(firstSeen),
      lastSeen: Value(lastSeen),
      photoCount: Value(photoCount),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
    );
  }

  factory RegionVisitRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RegionVisitRow(
      tripId: serializer.fromJson<String>(json['tripId']),
      regionCode: serializer.fromJson<String>(json['regionCode']),
      countryCode: serializer.fromJson<String>(json['countryCode']),
      firstSeen: serializer.fromJson<DateTime>(json['firstSeen']),
      lastSeen: serializer.fromJson<DateTime>(json['lastSeen']),
      photoCount: serializer.fromJson<int>(json['photoCount']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'tripId': serializer.toJson<String>(tripId),
      'regionCode': serializer.toJson<String>(regionCode),
      'countryCode': serializer.toJson<String>(countryCode),
      'firstSeen': serializer.toJson<DateTime>(firstSeen),
      'lastSeen': serializer.toJson<DateTime>(lastSeen),
      'photoCount': serializer.toJson<int>(photoCount),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  RegionVisitRow copyWith({
    String? tripId,
    String? regionCode,
    String? countryCode,
    DateTime? firstSeen,
    DateTime? lastSeen,
    int? photoCount,
    int? isDirty,
    Value<String?> syncedAt = const Value.absent(),
  }) => RegionVisitRow(
    tripId: tripId ?? this.tripId,
    regionCode: regionCode ?? this.regionCode,
    countryCode: countryCode ?? this.countryCode,
    firstSeen: firstSeen ?? this.firstSeen,
    lastSeen: lastSeen ?? this.lastSeen,
    photoCount: photoCount ?? this.photoCount,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  RegionVisitRow copyWithCompanion(RegionVisitsCompanion data) {
    return RegionVisitRow(
      tripId: data.tripId.present ? data.tripId.value : this.tripId,
      regionCode:
          data.regionCode.present ? data.regionCode.value : this.regionCode,
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      firstSeen: data.firstSeen.present ? data.firstSeen.value : this.firstSeen,
      lastSeen: data.lastSeen.present ? data.lastSeen.value : this.lastSeen,
      photoCount:
          data.photoCount.present ? data.photoCount.value : this.photoCount,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RegionVisitRow(')
          ..write('tripId: $tripId, ')
          ..write('regionCode: $regionCode, ')
          ..write('countryCode: $countryCode, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('photoCount: $photoCount, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    tripId,
    regionCode,
    countryCode,
    firstSeen,
    lastSeen,
    photoCount,
    isDirty,
    syncedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RegionVisitRow &&
          other.tripId == this.tripId &&
          other.regionCode == this.regionCode &&
          other.countryCode == this.countryCode &&
          other.firstSeen == this.firstSeen &&
          other.lastSeen == this.lastSeen &&
          other.photoCount == this.photoCount &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt);
}

class RegionVisitsCompanion extends UpdateCompanion<RegionVisitRow> {
  final Value<String> tripId;
  final Value<String> regionCode;
  final Value<String> countryCode;
  final Value<DateTime> firstSeen;
  final Value<DateTime> lastSeen;
  final Value<int> photoCount;
  final Value<int> isDirty;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const RegionVisitsCompanion({
    this.tripId = const Value.absent(),
    this.regionCode = const Value.absent(),
    this.countryCode = const Value.absent(),
    this.firstSeen = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.photoCount = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RegionVisitsCompanion.insert({
    required String tripId,
    required String regionCode,
    required String countryCode,
    required DateTime firstSeen,
    required DateTime lastSeen,
    this.photoCount = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : tripId = Value(tripId),
       regionCode = Value(regionCode),
       countryCode = Value(countryCode),
       firstSeen = Value(firstSeen),
       lastSeen = Value(lastSeen);
  static Insertable<RegionVisitRow> custom({
    Expression<String>? tripId,
    Expression<String>? regionCode,
    Expression<String>? countryCode,
    Expression<DateTime>? firstSeen,
    Expression<DateTime>? lastSeen,
    Expression<int>? photoCount,
    Expression<int>? isDirty,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (tripId != null) 'trip_id': tripId,
      if (regionCode != null) 'region_code': regionCode,
      if (countryCode != null) 'country_code': countryCode,
      if (firstSeen != null) 'first_seen': firstSeen,
      if (lastSeen != null) 'last_seen': lastSeen,
      if (photoCount != null) 'photo_count': photoCount,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RegionVisitsCompanion copyWith({
    Value<String>? tripId,
    Value<String>? regionCode,
    Value<String>? countryCode,
    Value<DateTime>? firstSeen,
    Value<DateTime>? lastSeen,
    Value<int>? photoCount,
    Value<int>? isDirty,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return RegionVisitsCompanion(
      tripId: tripId ?? this.tripId,
      regionCode: regionCode ?? this.regionCode,
      countryCode: countryCode ?? this.countryCode,
      firstSeen: firstSeen ?? this.firstSeen,
      lastSeen: lastSeen ?? this.lastSeen,
      photoCount: photoCount ?? this.photoCount,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (tripId.present) {
      map['trip_id'] = Variable<String>(tripId.value);
    }
    if (regionCode.present) {
      map['region_code'] = Variable<String>(regionCode.value);
    }
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (firstSeen.present) {
      map['first_seen'] = Variable<DateTime>(firstSeen.value);
    }
    if (lastSeen.present) {
      map['last_seen'] = Variable<DateTime>(lastSeen.value);
    }
    if (photoCount.present) {
      map['photo_count'] = Variable<int>(photoCount.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RegionVisitsCompanion(')
          ..write('tripId: $tripId, ')
          ..write('regionCode: $regionCode, ')
          ..write('countryCode: $countryCode, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('photoCount: $photoCount, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotoDateRecordsTable extends PhotoDateRecords
    with TableInfo<$PhotoDateRecordsTable, PhotoDateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotoDateRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _capturedAtMeta = const VerificationMeta(
    'capturedAt',
  );
  @override
  late final GeneratedColumn<DateTime> capturedAt = GeneratedColumn<DateTime>(
    'captured_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _regionCodeMeta = const VerificationMeta(
    'regionCode',
  );
  @override
  late final GeneratedColumn<String> regionCode = GeneratedColumn<String>(
    'region_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _assetIdMeta = const VerificationMeta(
    'assetId',
  );
  @override
  late final GeneratedColumn<String> assetId = GeneratedColumn<String>(
    'asset_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    countryCode,
    capturedAt,
    regionCode,
    assetId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photo_date_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<PhotoDateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('captured_at')) {
      context.handle(
        _capturedAtMeta,
        capturedAt.isAcceptableOrUnknown(data['captured_at']!, _capturedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('region_code')) {
      context.handle(
        _regionCodeMeta,
        regionCode.isAcceptableOrUnknown(data['region_code']!, _regionCodeMeta),
      );
    }
    if (data.containsKey('asset_id')) {
      context.handle(
        _assetIdMeta,
        assetId.isAcceptableOrUnknown(data['asset_id']!, _assetIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {countryCode, capturedAt};
  @override
  PhotoDateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoDateRow(
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      capturedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}captured_at'],
          )!,
      regionCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}region_code'],
      ),
      assetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}asset_id'],
      ),
    );
  }

  @override
  $PhotoDateRecordsTable createAlias(String alias) {
    return $PhotoDateRecordsTable(attachedDatabase, alias);
  }
}

class PhotoDateRow extends DataClass implements Insertable<PhotoDateRow> {
  final String countryCode;
  final DateTime capturedAt;

  /// ISO 3166-2 region code resolved during scanning. Null when the coordinate
  /// falls in open water, a micro-state with no admin1 divisions, or for rows
  /// created before schema v7.
  final String? regionCode;

  /// PHAsset.localIdentifier — opaque on-device UUID (ADR-060).
  /// Stored locally for photo gallery access; never written to Firestore.
  /// Null for rows created before schema v9.
  final String? assetId;
  const PhotoDateRow({
    required this.countryCode,
    required this.capturedAt,
    this.regionCode,
    this.assetId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['country_code'] = Variable<String>(countryCode);
    map['captured_at'] = Variable<DateTime>(capturedAt);
    if (!nullToAbsent || regionCode != null) {
      map['region_code'] = Variable<String>(regionCode);
    }
    if (!nullToAbsent || assetId != null) {
      map['asset_id'] = Variable<String>(assetId);
    }
    return map;
  }

  PhotoDateRecordsCompanion toCompanion(bool nullToAbsent) {
    return PhotoDateRecordsCompanion(
      countryCode: Value(countryCode),
      capturedAt: Value(capturedAt),
      regionCode:
          regionCode == null && nullToAbsent
              ? const Value.absent()
              : Value(regionCode),
      assetId:
          assetId == null && nullToAbsent
              ? const Value.absent()
              : Value(assetId),
    );
  }

  factory PhotoDateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoDateRow(
      countryCode: serializer.fromJson<String>(json['countryCode']),
      capturedAt: serializer.fromJson<DateTime>(json['capturedAt']),
      regionCode: serializer.fromJson<String?>(json['regionCode']),
      assetId: serializer.fromJson<String?>(json['assetId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'countryCode': serializer.toJson<String>(countryCode),
      'capturedAt': serializer.toJson<DateTime>(capturedAt),
      'regionCode': serializer.toJson<String?>(regionCode),
      'assetId': serializer.toJson<String?>(assetId),
    };
  }

  PhotoDateRow copyWith({
    String? countryCode,
    DateTime? capturedAt,
    Value<String?> regionCode = const Value.absent(),
    Value<String?> assetId = const Value.absent(),
  }) => PhotoDateRow(
    countryCode: countryCode ?? this.countryCode,
    capturedAt: capturedAt ?? this.capturedAt,
    regionCode: regionCode.present ? regionCode.value : this.regionCode,
    assetId: assetId.present ? assetId.value : this.assetId,
  );
  PhotoDateRow copyWithCompanion(PhotoDateRecordsCompanion data) {
    return PhotoDateRow(
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      capturedAt:
          data.capturedAt.present ? data.capturedAt.value : this.capturedAt,
      regionCode:
          data.regionCode.present ? data.regionCode.value : this.regionCode,
      assetId: data.assetId.present ? data.assetId.value : this.assetId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoDateRow(')
          ..write('countryCode: $countryCode, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('regionCode: $regionCode, ')
          ..write('assetId: $assetId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(countryCode, capturedAt, regionCode, assetId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoDateRow &&
          other.countryCode == this.countryCode &&
          other.capturedAt == this.capturedAt &&
          other.regionCode == this.regionCode &&
          other.assetId == this.assetId);
}

class PhotoDateRecordsCompanion extends UpdateCompanion<PhotoDateRow> {
  final Value<String> countryCode;
  final Value<DateTime> capturedAt;
  final Value<String?> regionCode;
  final Value<String?> assetId;
  final Value<int> rowid;
  const PhotoDateRecordsCompanion({
    this.countryCode = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.regionCode = const Value.absent(),
    this.assetId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotoDateRecordsCompanion.insert({
    required String countryCode,
    required DateTime capturedAt,
    this.regionCode = const Value.absent(),
    this.assetId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : countryCode = Value(countryCode),
       capturedAt = Value(capturedAt);
  static Insertable<PhotoDateRow> custom({
    Expression<String>? countryCode,
    Expression<DateTime>? capturedAt,
    Expression<String>? regionCode,
    Expression<String>? assetId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (countryCode != null) 'country_code': countryCode,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (regionCode != null) 'region_code': regionCode,
      if (assetId != null) 'asset_id': assetId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotoDateRecordsCompanion copyWith({
    Value<String>? countryCode,
    Value<DateTime>? capturedAt,
    Value<String?>? regionCode,
    Value<String?>? assetId,
    Value<int>? rowid,
  }) {
    return PhotoDateRecordsCompanion(
      countryCode: countryCode ?? this.countryCode,
      capturedAt: capturedAt ?? this.capturedAt,
      regionCode: regionCode ?? this.regionCode,
      assetId: assetId ?? this.assetId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<DateTime>(capturedAt.value);
    }
    if (regionCode.present) {
      map['region_code'] = Variable<String>(regionCode.value);
    }
    if (assetId.present) {
      map['asset_id'] = Variable<String>(assetId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotoDateRecordsCompanion(')
          ..write('countryCode: $countryCode, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('regionCode: $regionCode, ')
          ..write('assetId: $assetId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TripsTable extends Trips with TableInfo<$TripsTable, TripRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TripsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedOnMeta = const VerificationMeta(
    'startedOn',
  );
  @override
  late final GeneratedColumn<DateTime> startedOn = GeneratedColumn<DateTime>(
    'started_on',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endedOnMeta = const VerificationMeta(
    'endedOn',
  );
  @override
  late final GeneratedColumn<DateTime> endedOn = GeneratedColumn<DateTime>(
    'ended_on',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoCountMeta = const VerificationMeta(
    'photoCount',
  );
  @override
  late final GeneratedColumn<int> photoCount = GeneratedColumn<int>(
    'photo_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isManualMeta = const VerificationMeta(
    'isManual',
  );
  @override
  late final GeneratedColumn<int> isManual = GeneratedColumn<int>(
    'is_manual',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isDirtyMeta = const VerificationMeta(
    'isDirty',
  );
  @override
  late final GeneratedColumn<int> isDirty = GeneratedColumn<int>(
    'is_dirty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _firstLatMeta = const VerificationMeta(
    'firstLat',
  );
  @override
  late final GeneratedColumn<double> firstLat = GeneratedColumn<double>(
    'first_lat',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _firstLngMeta = const VerificationMeta(
    'firstLng',
  );
  @override
  late final GeneratedColumn<double> firstLng = GeneratedColumn<double>(
    'first_lng',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastLatMeta = const VerificationMeta(
    'lastLat',
  );
  @override
  late final GeneratedColumn<double> lastLat = GeneratedColumn<double>(
    'last_lat',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastLngMeta = const VerificationMeta(
    'lastLng',
  );
  @override
  late final GeneratedColumn<double> lastLng = GeneratedColumn<double>(
    'last_lng',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    countryCode,
    startedOn,
    endedOn,
    photoCount,
    isManual,
    isDirty,
    syncedAt,
    firstLat,
    firstLng,
    lastLat,
    lastLng,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'trips';
  @override
  VerificationContext validateIntegrity(
    Insertable<TripRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('started_on')) {
      context.handle(
        _startedOnMeta,
        startedOn.isAcceptableOrUnknown(data['started_on']!, _startedOnMeta),
      );
    } else if (isInserting) {
      context.missing(_startedOnMeta);
    }
    if (data.containsKey('ended_on')) {
      context.handle(
        _endedOnMeta,
        endedOn.isAcceptableOrUnknown(data['ended_on']!, _endedOnMeta),
      );
    } else if (isInserting) {
      context.missing(_endedOnMeta);
    }
    if (data.containsKey('photo_count')) {
      context.handle(
        _photoCountMeta,
        photoCount.isAcceptableOrUnknown(data['photo_count']!, _photoCountMeta),
      );
    } else if (isInserting) {
      context.missing(_photoCountMeta);
    }
    if (data.containsKey('is_manual')) {
      context.handle(
        _isManualMeta,
        isManual.isAcceptableOrUnknown(data['is_manual']!, _isManualMeta),
      );
    }
    if (data.containsKey('is_dirty')) {
      context.handle(
        _isDirtyMeta,
        isDirty.isAcceptableOrUnknown(data['is_dirty']!, _isDirtyMeta),
      );
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    if (data.containsKey('first_lat')) {
      context.handle(
        _firstLatMeta,
        firstLat.isAcceptableOrUnknown(data['first_lat']!, _firstLatMeta),
      );
    }
    if (data.containsKey('first_lng')) {
      context.handle(
        _firstLngMeta,
        firstLng.isAcceptableOrUnknown(data['first_lng']!, _firstLngMeta),
      );
    }
    if (data.containsKey('last_lat')) {
      context.handle(
        _lastLatMeta,
        lastLat.isAcceptableOrUnknown(data['last_lat']!, _lastLatMeta),
      );
    }
    if (data.containsKey('last_lng')) {
      context.handle(
        _lastLngMeta,
        lastLng.isAcceptableOrUnknown(data['last_lng']!, _lastLngMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TripRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TripRow(
      id:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}id'],
          )!,
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      startedOn:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}started_on'],
          )!,
      endedOn:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}ended_on'],
          )!,
      photoCount:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}photo_count'],
          )!,
      isManual:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_manual'],
          )!,
      isDirty:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_dirty'],
          )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
      firstLat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}first_lat'],
      ),
      firstLng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}first_lng'],
      ),
      lastLat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_lat'],
      ),
      lastLng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}last_lng'],
      ),
    );
  }

  @override
  $TripsTable createAlias(String alias) {
    return $TripsTable(attachedDatabase, alias);
  }
}

class TripRow extends DataClass implements Insertable<TripRow> {
  final String id;
  final String countryCode;
  final DateTime startedOn;
  final DateTime endedOn;
  final int photoCount;

  /// 1 = manually created/edited; 0 = inferred from photos.
  final int isManual;
  final int isDirty;
  final String? syncedAt;

  /// GPS of the first geotagged photo in this trip (ADR-157). Null when
  /// unavailable (manual trips, pre-v12 data, or photos without GPS).
  /// Never synced to Firestore — on-device only.
  final double? firstLat;
  final double? firstLng;

  /// GPS of the last geotagged photo in this trip (ADR-157).
  final double? lastLat;
  final double? lastLng;
  const TripRow({
    required this.id,
    required this.countryCode,
    required this.startedOn,
    required this.endedOn,
    required this.photoCount,
    required this.isManual,
    required this.isDirty,
    this.syncedAt,
    this.firstLat,
    this.firstLng,
    this.lastLat,
    this.lastLng,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['country_code'] = Variable<String>(countryCode);
    map['started_on'] = Variable<DateTime>(startedOn);
    map['ended_on'] = Variable<DateTime>(endedOn);
    map['photo_count'] = Variable<int>(photoCount);
    map['is_manual'] = Variable<int>(isManual);
    map['is_dirty'] = Variable<int>(isDirty);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    if (!nullToAbsent || firstLat != null) {
      map['first_lat'] = Variable<double>(firstLat);
    }
    if (!nullToAbsent || firstLng != null) {
      map['first_lng'] = Variable<double>(firstLng);
    }
    if (!nullToAbsent || lastLat != null) {
      map['last_lat'] = Variable<double>(lastLat);
    }
    if (!nullToAbsent || lastLng != null) {
      map['last_lng'] = Variable<double>(lastLng);
    }
    return map;
  }

  TripsCompanion toCompanion(bool nullToAbsent) {
    return TripsCompanion(
      id: Value(id),
      countryCode: Value(countryCode),
      startedOn: Value(startedOn),
      endedOn: Value(endedOn),
      photoCount: Value(photoCount),
      isManual: Value(isManual),
      isDirty: Value(isDirty),
      syncedAt:
          syncedAt == null && nullToAbsent
              ? const Value.absent()
              : Value(syncedAt),
      firstLat:
          firstLat == null && nullToAbsent
              ? const Value.absent()
              : Value(firstLat),
      firstLng:
          firstLng == null && nullToAbsent
              ? const Value.absent()
              : Value(firstLng),
      lastLat:
          lastLat == null && nullToAbsent
              ? const Value.absent()
              : Value(lastLat),
      lastLng:
          lastLng == null && nullToAbsent
              ? const Value.absent()
              : Value(lastLng),
    );
  }

  factory TripRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TripRow(
      id: serializer.fromJson<String>(json['id']),
      countryCode: serializer.fromJson<String>(json['countryCode']),
      startedOn: serializer.fromJson<DateTime>(json['startedOn']),
      endedOn: serializer.fromJson<DateTime>(json['endedOn']),
      photoCount: serializer.fromJson<int>(json['photoCount']),
      isManual: serializer.fromJson<int>(json['isManual']),
      isDirty: serializer.fromJson<int>(json['isDirty']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
      firstLat: serializer.fromJson<double?>(json['firstLat']),
      firstLng: serializer.fromJson<double?>(json['firstLng']),
      lastLat: serializer.fromJson<double?>(json['lastLat']),
      lastLng: serializer.fromJson<double?>(json['lastLng']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'countryCode': serializer.toJson<String>(countryCode),
      'startedOn': serializer.toJson<DateTime>(startedOn),
      'endedOn': serializer.toJson<DateTime>(endedOn),
      'photoCount': serializer.toJson<int>(photoCount),
      'isManual': serializer.toJson<int>(isManual),
      'isDirty': serializer.toJson<int>(isDirty),
      'syncedAt': serializer.toJson<String?>(syncedAt),
      'firstLat': serializer.toJson<double?>(firstLat),
      'firstLng': serializer.toJson<double?>(firstLng),
      'lastLat': serializer.toJson<double?>(lastLat),
      'lastLng': serializer.toJson<double?>(lastLng),
    };
  }

  TripRow copyWith({
    String? id,
    String? countryCode,
    DateTime? startedOn,
    DateTime? endedOn,
    int? photoCount,
    int? isManual,
    int? isDirty,
    Value<String?> syncedAt = const Value.absent(),
    Value<double?> firstLat = const Value.absent(),
    Value<double?> firstLng = const Value.absent(),
    Value<double?> lastLat = const Value.absent(),
    Value<double?> lastLng = const Value.absent(),
  }) => TripRow(
    id: id ?? this.id,
    countryCode: countryCode ?? this.countryCode,
    startedOn: startedOn ?? this.startedOn,
    endedOn: endedOn ?? this.endedOn,
    photoCount: photoCount ?? this.photoCount,
    isManual: isManual ?? this.isManual,
    isDirty: isDirty ?? this.isDirty,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
    firstLat: firstLat.present ? firstLat.value : this.firstLat,
    firstLng: firstLng.present ? firstLng.value : this.firstLng,
    lastLat: lastLat.present ? lastLat.value : this.lastLat,
    lastLng: lastLng.present ? lastLng.value : this.lastLng,
  );
  TripRow copyWithCompanion(TripsCompanion data) {
    return TripRow(
      id: data.id.present ? data.id.value : this.id,
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      startedOn: data.startedOn.present ? data.startedOn.value : this.startedOn,
      endedOn: data.endedOn.present ? data.endedOn.value : this.endedOn,
      photoCount:
          data.photoCount.present ? data.photoCount.value : this.photoCount,
      isManual: data.isManual.present ? data.isManual.value : this.isManual,
      isDirty: data.isDirty.present ? data.isDirty.value : this.isDirty,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
      firstLat: data.firstLat.present ? data.firstLat.value : this.firstLat,
      firstLng: data.firstLng.present ? data.firstLng.value : this.firstLng,
      lastLat: data.lastLat.present ? data.lastLat.value : this.lastLat,
      lastLng: data.lastLng.present ? data.lastLng.value : this.lastLng,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TripRow(')
          ..write('id: $id, ')
          ..write('countryCode: $countryCode, ')
          ..write('startedOn: $startedOn, ')
          ..write('endedOn: $endedOn, ')
          ..write('photoCount: $photoCount, ')
          ..write('isManual: $isManual, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('firstLat: $firstLat, ')
          ..write('firstLng: $firstLng, ')
          ..write('lastLat: $lastLat, ')
          ..write('lastLng: $lastLng')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    countryCode,
    startedOn,
    endedOn,
    photoCount,
    isManual,
    isDirty,
    syncedAt,
    firstLat,
    firstLng,
    lastLat,
    lastLng,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TripRow &&
          other.id == this.id &&
          other.countryCode == this.countryCode &&
          other.startedOn == this.startedOn &&
          other.endedOn == this.endedOn &&
          other.photoCount == this.photoCount &&
          other.isManual == this.isManual &&
          other.isDirty == this.isDirty &&
          other.syncedAt == this.syncedAt &&
          other.firstLat == this.firstLat &&
          other.firstLng == this.firstLng &&
          other.lastLat == this.lastLat &&
          other.lastLng == this.lastLng);
}

class TripsCompanion extends UpdateCompanion<TripRow> {
  final Value<String> id;
  final Value<String> countryCode;
  final Value<DateTime> startedOn;
  final Value<DateTime> endedOn;
  final Value<int> photoCount;
  final Value<int> isManual;
  final Value<int> isDirty;
  final Value<String?> syncedAt;
  final Value<double?> firstLat;
  final Value<double?> firstLng;
  final Value<double?> lastLat;
  final Value<double?> lastLng;
  final Value<int> rowid;
  const TripsCompanion({
    this.id = const Value.absent(),
    this.countryCode = const Value.absent(),
    this.startedOn = const Value.absent(),
    this.endedOn = const Value.absent(),
    this.photoCount = const Value.absent(),
    this.isManual = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.firstLat = const Value.absent(),
    this.firstLng = const Value.absent(),
    this.lastLat = const Value.absent(),
    this.lastLng = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TripsCompanion.insert({
    required String id,
    required String countryCode,
    required DateTime startedOn,
    required DateTime endedOn,
    required int photoCount,
    this.isManual = const Value.absent(),
    this.isDirty = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.firstLat = const Value.absent(),
    this.firstLng = const Value.absent(),
    this.lastLat = const Value.absent(),
    this.lastLng = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       countryCode = Value(countryCode),
       startedOn = Value(startedOn),
       endedOn = Value(endedOn),
       photoCount = Value(photoCount);
  static Insertable<TripRow> custom({
    Expression<String>? id,
    Expression<String>? countryCode,
    Expression<DateTime>? startedOn,
    Expression<DateTime>? endedOn,
    Expression<int>? photoCount,
    Expression<int>? isManual,
    Expression<int>? isDirty,
    Expression<String>? syncedAt,
    Expression<double>? firstLat,
    Expression<double>? firstLng,
    Expression<double>? lastLat,
    Expression<double>? lastLng,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (countryCode != null) 'country_code': countryCode,
      if (startedOn != null) 'started_on': startedOn,
      if (endedOn != null) 'ended_on': endedOn,
      if (photoCount != null) 'photo_count': photoCount,
      if (isManual != null) 'is_manual': isManual,
      if (isDirty != null) 'is_dirty': isDirty,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (firstLat != null) 'first_lat': firstLat,
      if (firstLng != null) 'first_lng': firstLng,
      if (lastLat != null) 'last_lat': lastLat,
      if (lastLng != null) 'last_lng': lastLng,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TripsCompanion copyWith({
    Value<String>? id,
    Value<String>? countryCode,
    Value<DateTime>? startedOn,
    Value<DateTime>? endedOn,
    Value<int>? photoCount,
    Value<int>? isManual,
    Value<int>? isDirty,
    Value<String?>? syncedAt,
    Value<double?>? firstLat,
    Value<double?>? firstLng,
    Value<double?>? lastLat,
    Value<double?>? lastLng,
    Value<int>? rowid,
  }) {
    return TripsCompanion(
      id: id ?? this.id,
      countryCode: countryCode ?? this.countryCode,
      startedOn: startedOn ?? this.startedOn,
      endedOn: endedOn ?? this.endedOn,
      photoCount: photoCount ?? this.photoCount,
      isManual: isManual ?? this.isManual,
      isDirty: isDirty ?? this.isDirty,
      syncedAt: syncedAt ?? this.syncedAt,
      firstLat: firstLat ?? this.firstLat,
      firstLng: firstLng ?? this.firstLng,
      lastLat: lastLat ?? this.lastLat,
      lastLng: lastLng ?? this.lastLng,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (startedOn.present) {
      map['started_on'] = Variable<DateTime>(startedOn.value);
    }
    if (endedOn.present) {
      map['ended_on'] = Variable<DateTime>(endedOn.value);
    }
    if (photoCount.present) {
      map['photo_count'] = Variable<int>(photoCount.value);
    }
    if (isManual.present) {
      map['is_manual'] = Variable<int>(isManual.value);
    }
    if (isDirty.present) {
      map['is_dirty'] = Variable<int>(isDirty.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (firstLat.present) {
      map['first_lat'] = Variable<double>(firstLat.value);
    }
    if (firstLng.present) {
      map['first_lng'] = Variable<double>(firstLng.value);
    }
    if (lastLat.present) {
      map['last_lat'] = Variable<double>(lastLat.value);
    }
    if (lastLng.present) {
      map['last_lng'] = Variable<double>(lastLng.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TripsCompanion(')
          ..write('id: $id, ')
          ..write('countryCode: $countryCode, ')
          ..write('startedOn: $startedOn, ')
          ..write('endedOn: $endedOn, ')
          ..write('photoCount: $photoCount, ')
          ..write('isManual: $isManual, ')
          ..write('isDirty: $isDirty, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('firstLat: $firstLat, ')
          ..write('firstLng: $firstLng, ')
          ..write('lastLat: $lastLat, ')
          ..write('lastLng: $lastLng, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $XpEventsTable extends XpEvents
    with TableInfo<$XpEventsTable, XpEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $XpEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<int> amount = GeneratedColumn<int>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _awardedAtMeta = const VerificationMeta(
    'awardedAt',
  );
  @override
  late final GeneratedColumn<DateTime> awardedAt = GeneratedColumn<DateTime>(
    'awarded_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, reason, amount, awardedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'xp_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<XpEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    } else if (isInserting) {
      context.missing(_reasonMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('awarded_at')) {
      context.handle(
        _awardedAtMeta,
        awardedAt.isAcceptableOrUnknown(data['awarded_at']!, _awardedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_awardedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  XpEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return XpEventRow(
      id:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}id'],
          )!,
      reason:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}reason'],
          )!,
      amount:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}amount'],
          )!,
      awardedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}awarded_at'],
          )!,
    );
  }

  @override
  $XpEventsTable createAlias(String alias) {
    return $XpEventsTable(attachedDatabase, alias);
  }
}

class XpEventRow extends DataClass implements Insertable<XpEventRow> {
  /// UUID v4 identifier.
  final String id;

  /// XpReason enum value stored as its name string.
  final String reason;
  final int amount;
  final DateTime awardedAt;
  const XpEventRow({
    required this.id,
    required this.reason,
    required this.amount,
    required this.awardedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reason'] = Variable<String>(reason);
    map['amount'] = Variable<int>(amount);
    map['awarded_at'] = Variable<DateTime>(awardedAt);
    return map;
  }

  XpEventsCompanion toCompanion(bool nullToAbsent) {
    return XpEventsCompanion(
      id: Value(id),
      reason: Value(reason),
      amount: Value(amount),
      awardedAt: Value(awardedAt),
    );
  }

  factory XpEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return XpEventRow(
      id: serializer.fromJson<String>(json['id']),
      reason: serializer.fromJson<String>(json['reason']),
      amount: serializer.fromJson<int>(json['amount']),
      awardedAt: serializer.fromJson<DateTime>(json['awardedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'reason': serializer.toJson<String>(reason),
      'amount': serializer.toJson<int>(amount),
      'awardedAt': serializer.toJson<DateTime>(awardedAt),
    };
  }

  XpEventRow copyWith({
    String? id,
    String? reason,
    int? amount,
    DateTime? awardedAt,
  }) => XpEventRow(
    id: id ?? this.id,
    reason: reason ?? this.reason,
    amount: amount ?? this.amount,
    awardedAt: awardedAt ?? this.awardedAt,
  );
  XpEventRow copyWithCompanion(XpEventsCompanion data) {
    return XpEventRow(
      id: data.id.present ? data.id.value : this.id,
      reason: data.reason.present ? data.reason.value : this.reason,
      amount: data.amount.present ? data.amount.value : this.amount,
      awardedAt: data.awardedAt.present ? data.awardedAt.value : this.awardedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('XpEventRow(')
          ..write('id: $id, ')
          ..write('reason: $reason, ')
          ..write('amount: $amount, ')
          ..write('awardedAt: $awardedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, reason, amount, awardedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is XpEventRow &&
          other.id == this.id &&
          other.reason == this.reason &&
          other.amount == this.amount &&
          other.awardedAt == this.awardedAt);
}

class XpEventsCompanion extends UpdateCompanion<XpEventRow> {
  final Value<String> id;
  final Value<String> reason;
  final Value<int> amount;
  final Value<DateTime> awardedAt;
  final Value<int> rowid;
  const XpEventsCompanion({
    this.id = const Value.absent(),
    this.reason = const Value.absent(),
    this.amount = const Value.absent(),
    this.awardedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  XpEventsCompanion.insert({
    required String id,
    required String reason,
    required int amount,
    required DateTime awardedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       reason = Value(reason),
       amount = Value(amount),
       awardedAt = Value(awardedAt);
  static Insertable<XpEventRow> custom({
    Expression<String>? id,
    Expression<String>? reason,
    Expression<int>? amount,
    Expression<DateTime>? awardedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (reason != null) 'reason': reason,
      if (amount != null) 'amount': amount,
      if (awardedAt != null) 'awarded_at': awardedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  XpEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? reason,
    Value<int>? amount,
    Value<DateTime>? awardedAt,
    Value<int>? rowid,
  }) {
    return XpEventsCompanion(
      id: id ?? this.id,
      reason: reason ?? this.reason,
      amount: amount ?? this.amount,
      awardedAt: awardedAt ?? this.awardedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (amount.present) {
      map['amount'] = Variable<int>(amount.value);
    }
    if (awardedAt.present) {
      map['awarded_at'] = Variable<DateTime>(awardedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('XpEventsCompanion(')
          ..write('id: $id, ')
          ..write('reason: $reason, ')
          ..write('amount: $amount, ')
          ..write('awardedAt: $awardedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HeroImagesTable extends HeroImages
    with TableInfo<$HeroImagesTable, HeroImageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HeroImagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _assetIdMeta = const VerificationMeta(
    'assetId',
  );
  @override
  late final GeneratedColumn<String> assetId = GeneratedColumn<String>(
    'asset_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tripIdMeta = const VerificationMeta('tripId');
  @override
  late final GeneratedColumn<String> tripId = GeneratedColumn<String>(
    'trip_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _capturedAtMeta = const VerificationMeta(
    'capturedAt',
  );
  @override
  late final GeneratedColumn<int> capturedAt = GeneratedColumn<int>(
    'captured_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _primarySceneMeta = const VerificationMeta(
    'primaryScene',
  );
  @override
  late final GeneratedColumn<String> primaryScene = GeneratedColumn<String>(
    'primary_scene',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _secondarySceneMeta = const VerificationMeta(
    'secondaryScene',
  );
  @override
  late final GeneratedColumn<String> secondaryScene = GeneratedColumn<String>(
    'secondary_scene',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _activityMeta = const VerificationMeta(
    'activity',
  );
  @override
  late final GeneratedColumn<String> activity = GeneratedColumn<String>(
    'activity',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _moodMeta = const VerificationMeta('mood');
  @override
  late final GeneratedColumn<String> mood = GeneratedColumn<String>(
    'mood',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _subjectsMeta = const VerificationMeta(
    'subjects',
  );
  @override
  late final GeneratedColumn<String> subjects = GeneratedColumn<String>(
    'subjects',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _landmarkMeta = const VerificationMeta(
    'landmark',
  );
  @override
  late final GeneratedColumn<String> landmark = GeneratedColumn<String>(
    'landmark',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _labelConfidenceMeta = const VerificationMeta(
    'labelConfidence',
  );
  @override
  late final GeneratedColumn<double> labelConfidence = GeneratedColumn<double>(
    'label_confidence',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _qualityScoreMeta = const VerificationMeta(
    'qualityScore',
  );
  @override
  late final GeneratedColumn<double> qualityScore = GeneratedColumn<double>(
    'quality_score',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _heroScoreMeta = const VerificationMeta(
    'heroScore',
  );
  @override
  late final GeneratedColumn<double> heroScore = GeneratedColumn<double>(
    'hero_score',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _rankMeta = const VerificationMeta('rank');
  @override
  late final GeneratedColumn<int> rank = GeneratedColumn<int>(
    'rank',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _isUserSelectedMeta = const VerificationMeta(
    'isUserSelected',
  );
  @override
  late final GeneratedColumn<int> isUserSelected = GeneratedColumn<int>(
    'is_user_selected',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _thumbnailLocalPathMeta =
      const VerificationMeta('thumbnailLocalPath');
  @override
  late final GeneratedColumn<String> thumbnailLocalPath =
      GeneratedColumn<String>(
        'thumbnail_local_path',
        aliasedName,
        true,
        type: DriftSqlType.string,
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
    assetId,
    tripId,
    countryCode,
    capturedAt,
    primaryScene,
    secondaryScene,
    activity,
    mood,
    subjects,
    landmark,
    labelConfidence,
    qualityScore,
    heroScore,
    rank,
    isUserSelected,
    thumbnailLocalPath,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'hero_images';
  @override
  VerificationContext validateIntegrity(
    Insertable<HeroImageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('asset_id')) {
      context.handle(
        _assetIdMeta,
        assetId.isAcceptableOrUnknown(data['asset_id']!, _assetIdMeta),
      );
    } else if (isInserting) {
      context.missing(_assetIdMeta);
    }
    if (data.containsKey('trip_id')) {
      context.handle(
        _tripIdMeta,
        tripId.isAcceptableOrUnknown(data['trip_id']!, _tripIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tripIdMeta);
    }
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('captured_at')) {
      context.handle(
        _capturedAtMeta,
        capturedAt.isAcceptableOrUnknown(data['captured_at']!, _capturedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('primary_scene')) {
      context.handle(
        _primarySceneMeta,
        primaryScene.isAcceptableOrUnknown(
          data['primary_scene']!,
          _primarySceneMeta,
        ),
      );
    }
    if (data.containsKey('secondary_scene')) {
      context.handle(
        _secondarySceneMeta,
        secondaryScene.isAcceptableOrUnknown(
          data['secondary_scene']!,
          _secondarySceneMeta,
        ),
      );
    }
    if (data.containsKey('activity')) {
      context.handle(
        _activityMeta,
        activity.isAcceptableOrUnknown(data['activity']!, _activityMeta),
      );
    }
    if (data.containsKey('mood')) {
      context.handle(
        _moodMeta,
        mood.isAcceptableOrUnknown(data['mood']!, _moodMeta),
      );
    }
    if (data.containsKey('subjects')) {
      context.handle(
        _subjectsMeta,
        subjects.isAcceptableOrUnknown(data['subjects']!, _subjectsMeta),
      );
    }
    if (data.containsKey('landmark')) {
      context.handle(
        _landmarkMeta,
        landmark.isAcceptableOrUnknown(data['landmark']!, _landmarkMeta),
      );
    }
    if (data.containsKey('label_confidence')) {
      context.handle(
        _labelConfidenceMeta,
        labelConfidence.isAcceptableOrUnknown(
          data['label_confidence']!,
          _labelConfidenceMeta,
        ),
      );
    }
    if (data.containsKey('quality_score')) {
      context.handle(
        _qualityScoreMeta,
        qualityScore.isAcceptableOrUnknown(
          data['quality_score']!,
          _qualityScoreMeta,
        ),
      );
    }
    if (data.containsKey('hero_score')) {
      context.handle(
        _heroScoreMeta,
        heroScore.isAcceptableOrUnknown(data['hero_score']!, _heroScoreMeta),
      );
    }
    if (data.containsKey('rank')) {
      context.handle(
        _rankMeta,
        rank.isAcceptableOrUnknown(data['rank']!, _rankMeta),
      );
    }
    if (data.containsKey('is_user_selected')) {
      context.handle(
        _isUserSelectedMeta,
        isUserSelected.isAcceptableOrUnknown(
          data['is_user_selected']!,
          _isUserSelectedMeta,
        ),
      );
    }
    if (data.containsKey('thumbnail_local_path')) {
      context.handle(
        _thumbnailLocalPathMeta,
        thumbnailLocalPath.isAcceptableOrUnknown(
          data['thumbnail_local_path']!,
          _thumbnailLocalPathMeta,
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
  HeroImageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HeroImageRow(
      id:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}id'],
          )!,
      assetId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}asset_id'],
          )!,
      tripId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}trip_id'],
          )!,
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      capturedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}captured_at'],
          )!,
      primaryScene: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}primary_scene'],
      ),
      secondaryScene: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}secondary_scene'],
      ),
      activity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}activity'],
      ),
      mood: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mood'],
      ),
      subjects: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subjects'],
      ),
      landmark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}landmark'],
      ),
      labelConfidence:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}label_confidence'],
          )!,
      qualityScore:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}quality_score'],
          )!,
      heroScore:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}hero_score'],
          )!,
      rank:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}rank'],
          )!,
      isUserSelected:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}is_user_selected'],
          )!,
      thumbnailLocalPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_local_path'],
      ),
      createdAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}created_at'],
          )!,
      updatedAt:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}updated_at'],
          )!,
    );
  }

  @override
  $HeroImagesTable createAlias(String alias) {
    return $HeroImagesTable(attachedDatabase, alias);
  }
}

class HeroImageRow extends DataClass implements Insertable<HeroImageRow> {
  /// `"hero_{tripId}"` for rank-1; `"hero_{tripId}_2"` / `"_3"` for candidates.
  final String id;
  final String assetId;
  final String tripId;
  final String countryCode;

  /// UTC milliseconds since epoch.
  final int capturedAt;

  /// Roavvy vocabulary labels (nullable — labelling may not have run yet).
  final String? primaryScene;
  final String? secondaryScene;

  /// JSON arrays, e.g. '["boat"]'. Null when empty.
  final String? activity;
  final String? mood;
  final String? subjects;
  final String? landmark;
  final double labelConfidence;
  final double qualityScore;
  final double heroScore;

  /// 1 = selected hero, 2-3 = candidates, -1 = tombstone.
  final int rank;

  /// 1 = user explicitly chose this image; never overwritten by auto-analysis.
  final int isUserSelected;

  /// Device-local cache path for a persisted thumbnail; never synced.
  final String? thumbnailLocalPath;
  final int createdAt;
  final int updatedAt;
  const HeroImageRow({
    required this.id,
    required this.assetId,
    required this.tripId,
    required this.countryCode,
    required this.capturedAt,
    this.primaryScene,
    this.secondaryScene,
    this.activity,
    this.mood,
    this.subjects,
    this.landmark,
    required this.labelConfidence,
    required this.qualityScore,
    required this.heroScore,
    required this.rank,
    required this.isUserSelected,
    this.thumbnailLocalPath,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['asset_id'] = Variable<String>(assetId);
    map['trip_id'] = Variable<String>(tripId);
    map['country_code'] = Variable<String>(countryCode);
    map['captured_at'] = Variable<int>(capturedAt);
    if (!nullToAbsent || primaryScene != null) {
      map['primary_scene'] = Variable<String>(primaryScene);
    }
    if (!nullToAbsent || secondaryScene != null) {
      map['secondary_scene'] = Variable<String>(secondaryScene);
    }
    if (!nullToAbsent || activity != null) {
      map['activity'] = Variable<String>(activity);
    }
    if (!nullToAbsent || mood != null) {
      map['mood'] = Variable<String>(mood);
    }
    if (!nullToAbsent || subjects != null) {
      map['subjects'] = Variable<String>(subjects);
    }
    if (!nullToAbsent || landmark != null) {
      map['landmark'] = Variable<String>(landmark);
    }
    map['label_confidence'] = Variable<double>(labelConfidence);
    map['quality_score'] = Variable<double>(qualityScore);
    map['hero_score'] = Variable<double>(heroScore);
    map['rank'] = Variable<int>(rank);
    map['is_user_selected'] = Variable<int>(isUserSelected);
    if (!nullToAbsent || thumbnailLocalPath != null) {
      map['thumbnail_local_path'] = Variable<String>(thumbnailLocalPath);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  HeroImagesCompanion toCompanion(bool nullToAbsent) {
    return HeroImagesCompanion(
      id: Value(id),
      assetId: Value(assetId),
      tripId: Value(tripId),
      countryCode: Value(countryCode),
      capturedAt: Value(capturedAt),
      primaryScene:
          primaryScene == null && nullToAbsent
              ? const Value.absent()
              : Value(primaryScene),
      secondaryScene:
          secondaryScene == null && nullToAbsent
              ? const Value.absent()
              : Value(secondaryScene),
      activity:
          activity == null && nullToAbsent
              ? const Value.absent()
              : Value(activity),
      mood: mood == null && nullToAbsent ? const Value.absent() : Value(mood),
      subjects:
          subjects == null && nullToAbsent
              ? const Value.absent()
              : Value(subjects),
      landmark:
          landmark == null && nullToAbsent
              ? const Value.absent()
              : Value(landmark),
      labelConfidence: Value(labelConfidence),
      qualityScore: Value(qualityScore),
      heroScore: Value(heroScore),
      rank: Value(rank),
      isUserSelected: Value(isUserSelected),
      thumbnailLocalPath:
          thumbnailLocalPath == null && nullToAbsent
              ? const Value.absent()
              : Value(thumbnailLocalPath),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory HeroImageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HeroImageRow(
      id: serializer.fromJson<String>(json['id']),
      assetId: serializer.fromJson<String>(json['assetId']),
      tripId: serializer.fromJson<String>(json['tripId']),
      countryCode: serializer.fromJson<String>(json['countryCode']),
      capturedAt: serializer.fromJson<int>(json['capturedAt']),
      primaryScene: serializer.fromJson<String?>(json['primaryScene']),
      secondaryScene: serializer.fromJson<String?>(json['secondaryScene']),
      activity: serializer.fromJson<String?>(json['activity']),
      mood: serializer.fromJson<String?>(json['mood']),
      subjects: serializer.fromJson<String?>(json['subjects']),
      landmark: serializer.fromJson<String?>(json['landmark']),
      labelConfidence: serializer.fromJson<double>(json['labelConfidence']),
      qualityScore: serializer.fromJson<double>(json['qualityScore']),
      heroScore: serializer.fromJson<double>(json['heroScore']),
      rank: serializer.fromJson<int>(json['rank']),
      isUserSelected: serializer.fromJson<int>(json['isUserSelected']),
      thumbnailLocalPath: serializer.fromJson<String?>(
        json['thumbnailLocalPath'],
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
      'assetId': serializer.toJson<String>(assetId),
      'tripId': serializer.toJson<String>(tripId),
      'countryCode': serializer.toJson<String>(countryCode),
      'capturedAt': serializer.toJson<int>(capturedAt),
      'primaryScene': serializer.toJson<String?>(primaryScene),
      'secondaryScene': serializer.toJson<String?>(secondaryScene),
      'activity': serializer.toJson<String?>(activity),
      'mood': serializer.toJson<String?>(mood),
      'subjects': serializer.toJson<String?>(subjects),
      'landmark': serializer.toJson<String?>(landmark),
      'labelConfidence': serializer.toJson<double>(labelConfidence),
      'qualityScore': serializer.toJson<double>(qualityScore),
      'heroScore': serializer.toJson<double>(heroScore),
      'rank': serializer.toJson<int>(rank),
      'isUserSelected': serializer.toJson<int>(isUserSelected),
      'thumbnailLocalPath': serializer.toJson<String?>(thumbnailLocalPath),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  HeroImageRow copyWith({
    String? id,
    String? assetId,
    String? tripId,
    String? countryCode,
    int? capturedAt,
    Value<String?> primaryScene = const Value.absent(),
    Value<String?> secondaryScene = const Value.absent(),
    Value<String?> activity = const Value.absent(),
    Value<String?> mood = const Value.absent(),
    Value<String?> subjects = const Value.absent(),
    Value<String?> landmark = const Value.absent(),
    double? labelConfidence,
    double? qualityScore,
    double? heroScore,
    int? rank,
    int? isUserSelected,
    Value<String?> thumbnailLocalPath = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => HeroImageRow(
    id: id ?? this.id,
    assetId: assetId ?? this.assetId,
    tripId: tripId ?? this.tripId,
    countryCode: countryCode ?? this.countryCode,
    capturedAt: capturedAt ?? this.capturedAt,
    primaryScene: primaryScene.present ? primaryScene.value : this.primaryScene,
    secondaryScene:
        secondaryScene.present ? secondaryScene.value : this.secondaryScene,
    activity: activity.present ? activity.value : this.activity,
    mood: mood.present ? mood.value : this.mood,
    subjects: subjects.present ? subjects.value : this.subjects,
    landmark: landmark.present ? landmark.value : this.landmark,
    labelConfidence: labelConfidence ?? this.labelConfidence,
    qualityScore: qualityScore ?? this.qualityScore,
    heroScore: heroScore ?? this.heroScore,
    rank: rank ?? this.rank,
    isUserSelected: isUserSelected ?? this.isUserSelected,
    thumbnailLocalPath:
        thumbnailLocalPath.present
            ? thumbnailLocalPath.value
            : this.thumbnailLocalPath,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  HeroImageRow copyWithCompanion(HeroImagesCompanion data) {
    return HeroImageRow(
      id: data.id.present ? data.id.value : this.id,
      assetId: data.assetId.present ? data.assetId.value : this.assetId,
      tripId: data.tripId.present ? data.tripId.value : this.tripId,
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      capturedAt:
          data.capturedAt.present ? data.capturedAt.value : this.capturedAt,
      primaryScene:
          data.primaryScene.present
              ? data.primaryScene.value
              : this.primaryScene,
      secondaryScene:
          data.secondaryScene.present
              ? data.secondaryScene.value
              : this.secondaryScene,
      activity: data.activity.present ? data.activity.value : this.activity,
      mood: data.mood.present ? data.mood.value : this.mood,
      subjects: data.subjects.present ? data.subjects.value : this.subjects,
      landmark: data.landmark.present ? data.landmark.value : this.landmark,
      labelConfidence:
          data.labelConfidence.present
              ? data.labelConfidence.value
              : this.labelConfidence,
      qualityScore:
          data.qualityScore.present
              ? data.qualityScore.value
              : this.qualityScore,
      heroScore: data.heroScore.present ? data.heroScore.value : this.heroScore,
      rank: data.rank.present ? data.rank.value : this.rank,
      isUserSelected:
          data.isUserSelected.present
              ? data.isUserSelected.value
              : this.isUserSelected,
      thumbnailLocalPath:
          data.thumbnailLocalPath.present
              ? data.thumbnailLocalPath.value
              : this.thumbnailLocalPath,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HeroImageRow(')
          ..write('id: $id, ')
          ..write('assetId: $assetId, ')
          ..write('tripId: $tripId, ')
          ..write('countryCode: $countryCode, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('primaryScene: $primaryScene, ')
          ..write('secondaryScene: $secondaryScene, ')
          ..write('activity: $activity, ')
          ..write('mood: $mood, ')
          ..write('subjects: $subjects, ')
          ..write('landmark: $landmark, ')
          ..write('labelConfidence: $labelConfidence, ')
          ..write('qualityScore: $qualityScore, ')
          ..write('heroScore: $heroScore, ')
          ..write('rank: $rank, ')
          ..write('isUserSelected: $isUserSelected, ')
          ..write('thumbnailLocalPath: $thumbnailLocalPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    assetId,
    tripId,
    countryCode,
    capturedAt,
    primaryScene,
    secondaryScene,
    activity,
    mood,
    subjects,
    landmark,
    labelConfidence,
    qualityScore,
    heroScore,
    rank,
    isUserSelected,
    thumbnailLocalPath,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HeroImageRow &&
          other.id == this.id &&
          other.assetId == this.assetId &&
          other.tripId == this.tripId &&
          other.countryCode == this.countryCode &&
          other.capturedAt == this.capturedAt &&
          other.primaryScene == this.primaryScene &&
          other.secondaryScene == this.secondaryScene &&
          other.activity == this.activity &&
          other.mood == this.mood &&
          other.subjects == this.subjects &&
          other.landmark == this.landmark &&
          other.labelConfidence == this.labelConfidence &&
          other.qualityScore == this.qualityScore &&
          other.heroScore == this.heroScore &&
          other.rank == this.rank &&
          other.isUserSelected == this.isUserSelected &&
          other.thumbnailLocalPath == this.thumbnailLocalPath &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class HeroImagesCompanion extends UpdateCompanion<HeroImageRow> {
  final Value<String> id;
  final Value<String> assetId;
  final Value<String> tripId;
  final Value<String> countryCode;
  final Value<int> capturedAt;
  final Value<String?> primaryScene;
  final Value<String?> secondaryScene;
  final Value<String?> activity;
  final Value<String?> mood;
  final Value<String?> subjects;
  final Value<String?> landmark;
  final Value<double> labelConfidence;
  final Value<double> qualityScore;
  final Value<double> heroScore;
  final Value<int> rank;
  final Value<int> isUserSelected;
  final Value<String?> thumbnailLocalPath;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const HeroImagesCompanion({
    this.id = const Value.absent(),
    this.assetId = const Value.absent(),
    this.tripId = const Value.absent(),
    this.countryCode = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.primaryScene = const Value.absent(),
    this.secondaryScene = const Value.absent(),
    this.activity = const Value.absent(),
    this.mood = const Value.absent(),
    this.subjects = const Value.absent(),
    this.landmark = const Value.absent(),
    this.labelConfidence = const Value.absent(),
    this.qualityScore = const Value.absent(),
    this.heroScore = const Value.absent(),
    this.rank = const Value.absent(),
    this.isUserSelected = const Value.absent(),
    this.thumbnailLocalPath = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HeroImagesCompanion.insert({
    required String id,
    required String assetId,
    required String tripId,
    required String countryCode,
    required int capturedAt,
    this.primaryScene = const Value.absent(),
    this.secondaryScene = const Value.absent(),
    this.activity = const Value.absent(),
    this.mood = const Value.absent(),
    this.subjects = const Value.absent(),
    this.landmark = const Value.absent(),
    this.labelConfidence = const Value.absent(),
    this.qualityScore = const Value.absent(),
    this.heroScore = const Value.absent(),
    this.rank = const Value.absent(),
    this.isUserSelected = const Value.absent(),
    this.thumbnailLocalPath = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       assetId = Value(assetId),
       tripId = Value(tripId),
       countryCode = Value(countryCode),
       capturedAt = Value(capturedAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<HeroImageRow> custom({
    Expression<String>? id,
    Expression<String>? assetId,
    Expression<String>? tripId,
    Expression<String>? countryCode,
    Expression<int>? capturedAt,
    Expression<String>? primaryScene,
    Expression<String>? secondaryScene,
    Expression<String>? activity,
    Expression<String>? mood,
    Expression<String>? subjects,
    Expression<String>? landmark,
    Expression<double>? labelConfidence,
    Expression<double>? qualityScore,
    Expression<double>? heroScore,
    Expression<int>? rank,
    Expression<int>? isUserSelected,
    Expression<String>? thumbnailLocalPath,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (assetId != null) 'asset_id': assetId,
      if (tripId != null) 'trip_id': tripId,
      if (countryCode != null) 'country_code': countryCode,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (primaryScene != null) 'primary_scene': primaryScene,
      if (secondaryScene != null) 'secondary_scene': secondaryScene,
      if (activity != null) 'activity': activity,
      if (mood != null) 'mood': mood,
      if (subjects != null) 'subjects': subjects,
      if (landmark != null) 'landmark': landmark,
      if (labelConfidence != null) 'label_confidence': labelConfidence,
      if (qualityScore != null) 'quality_score': qualityScore,
      if (heroScore != null) 'hero_score': heroScore,
      if (rank != null) 'rank': rank,
      if (isUserSelected != null) 'is_user_selected': isUserSelected,
      if (thumbnailLocalPath != null)
        'thumbnail_local_path': thumbnailLocalPath,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HeroImagesCompanion copyWith({
    Value<String>? id,
    Value<String>? assetId,
    Value<String>? tripId,
    Value<String>? countryCode,
    Value<int>? capturedAt,
    Value<String?>? primaryScene,
    Value<String?>? secondaryScene,
    Value<String?>? activity,
    Value<String?>? mood,
    Value<String?>? subjects,
    Value<String?>? landmark,
    Value<double>? labelConfidence,
    Value<double>? qualityScore,
    Value<double>? heroScore,
    Value<int>? rank,
    Value<int>? isUserSelected,
    Value<String?>? thumbnailLocalPath,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return HeroImagesCompanion(
      id: id ?? this.id,
      assetId: assetId ?? this.assetId,
      tripId: tripId ?? this.tripId,
      countryCode: countryCode ?? this.countryCode,
      capturedAt: capturedAt ?? this.capturedAt,
      primaryScene: primaryScene ?? this.primaryScene,
      secondaryScene: secondaryScene ?? this.secondaryScene,
      activity: activity ?? this.activity,
      mood: mood ?? this.mood,
      subjects: subjects ?? this.subjects,
      landmark: landmark ?? this.landmark,
      labelConfidence: labelConfidence ?? this.labelConfidence,
      qualityScore: qualityScore ?? this.qualityScore,
      heroScore: heroScore ?? this.heroScore,
      rank: rank ?? this.rank,
      isUserSelected: isUserSelected ?? this.isUserSelected,
      thumbnailLocalPath: thumbnailLocalPath ?? this.thumbnailLocalPath,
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
    if (assetId.present) {
      map['asset_id'] = Variable<String>(assetId.value);
    }
    if (tripId.present) {
      map['trip_id'] = Variable<String>(tripId.value);
    }
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<int>(capturedAt.value);
    }
    if (primaryScene.present) {
      map['primary_scene'] = Variable<String>(primaryScene.value);
    }
    if (secondaryScene.present) {
      map['secondary_scene'] = Variable<String>(secondaryScene.value);
    }
    if (activity.present) {
      map['activity'] = Variable<String>(activity.value);
    }
    if (mood.present) {
      map['mood'] = Variable<String>(mood.value);
    }
    if (subjects.present) {
      map['subjects'] = Variable<String>(subjects.value);
    }
    if (landmark.present) {
      map['landmark'] = Variable<String>(landmark.value);
    }
    if (labelConfidence.present) {
      map['label_confidence'] = Variable<double>(labelConfidence.value);
    }
    if (qualityScore.present) {
      map['quality_score'] = Variable<double>(qualityScore.value);
    }
    if (heroScore.present) {
      map['hero_score'] = Variable<double>(heroScore.value);
    }
    if (rank.present) {
      map['rank'] = Variable<int>(rank.value);
    }
    if (isUserSelected.present) {
      map['is_user_selected'] = Variable<int>(isUserSelected.value);
    }
    if (thumbnailLocalPath.present) {
      map['thumbnail_local_path'] = Variable<String>(thumbnailLocalPath.value);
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
    return (StringBuffer('HeroImagesCompanion(')
          ..write('id: $id, ')
          ..write('assetId: $assetId, ')
          ..write('tripId: $tripId, ')
          ..write('countryCode: $countryCode, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('primaryScene: $primaryScene, ')
          ..write('secondaryScene: $secondaryScene, ')
          ..write('activity: $activity, ')
          ..write('mood: $mood, ')
          ..write('subjects: $subjects, ')
          ..write('landmark: $landmark, ')
          ..write('labelConfidence: $labelConfidence, ')
          ..write('qualityScore: $qualityScore, ')
          ..write('heroScore: $heroScore, ')
          ..write('rank: $rank, ')
          ..write('isUserSelected: $isUserSelected, ')
          ..write('thumbnailLocalPath: $thumbnailLocalPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VisitedHeritageSitesTable extends VisitedHeritageSites
    with TableInfo<$VisitedHeritageSitesTable, VisitedHeritageSiteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VisitedHeritageSitesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _siteIdMeta = const VerificationMeta('siteId');
  @override
  late final GeneratedColumn<String> siteId = GeneratedColumn<String>(
    'site_id',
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
  static const VerificationMeta _countryCodeMeta = const VerificationMeta(
    'countryCode',
  );
  @override
  late final GeneratedColumn<String> countryCode = GeneratedColumn<String>(
    'country_code',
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
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latitudeMeta = const VerificationMeta(
    'latitude',
  );
  @override
  late final GeneratedColumn<double> latitude = GeneratedColumn<double>(
    'latitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _longitudeMeta = const VerificationMeta(
    'longitude',
  );
  @override
  late final GeneratedColumn<double> longitude = GeneratedColumn<double>(
    'longitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _inscriptionYearMeta = const VerificationMeta(
    'inscriptionYear',
  );
  @override
  late final GeneratedColumn<int> inscriptionYear = GeneratedColumn<int>(
    'inscription_year',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _firstSeenMeta = const VerificationMeta(
    'firstSeen',
  );
  @override
  late final GeneratedColumn<DateTime> firstSeen = GeneratedColumn<DateTime>(
    'first_seen',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastSeenMeta = const VerificationMeta(
    'lastSeen',
  );
  @override
  late final GeneratedColumn<DateTime> lastSeen = GeneratedColumn<DateTime>(
    'last_seen',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoCountMeta = const VerificationMeta(
    'photoCount',
  );
  @override
  late final GeneratedColumn<int> photoCount = GeneratedColumn<int>(
    'photo_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _confidenceMeta = const VerificationMeta(
    'confidence',
  );
  @override
  late final GeneratedColumn<String> confidence = GeneratedColumn<String>(
    'confidence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nearestDistanceKmMeta = const VerificationMeta(
    'nearestDistanceKm',
  );
  @override
  late final GeneratedColumn<double> nearestDistanceKm =
      GeneratedColumn<double>(
        'nearest_distance_km',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [
    siteId,
    name,
    countryCode,
    category,
    latitude,
    longitude,
    inscriptionYear,
    firstSeen,
    lastSeen,
    photoCount,
    confidence,
    nearestDistanceKm,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'visited_heritage_sites';
  @override
  VerificationContext validateIntegrity(
    Insertable<VisitedHeritageSiteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('site_id')) {
      context.handle(
        _siteIdMeta,
        siteId.isAcceptableOrUnknown(data['site_id']!, _siteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_siteIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('country_code')) {
      context.handle(
        _countryCodeMeta,
        countryCode.isAcceptableOrUnknown(
          data['country_code']!,
          _countryCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_countryCodeMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('latitude')) {
      context.handle(
        _latitudeMeta,
        latitude.isAcceptableOrUnknown(data['latitude']!, _latitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_latitudeMeta);
    }
    if (data.containsKey('longitude')) {
      context.handle(
        _longitudeMeta,
        longitude.isAcceptableOrUnknown(data['longitude']!, _longitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_longitudeMeta);
    }
    if (data.containsKey('inscription_year')) {
      context.handle(
        _inscriptionYearMeta,
        inscriptionYear.isAcceptableOrUnknown(
          data['inscription_year']!,
          _inscriptionYearMeta,
        ),
      );
    }
    if (data.containsKey('first_seen')) {
      context.handle(
        _firstSeenMeta,
        firstSeen.isAcceptableOrUnknown(data['first_seen']!, _firstSeenMeta),
      );
    } else if (isInserting) {
      context.missing(_firstSeenMeta);
    }
    if (data.containsKey('last_seen')) {
      context.handle(
        _lastSeenMeta,
        lastSeen.isAcceptableOrUnknown(data['last_seen']!, _lastSeenMeta),
      );
    } else if (isInserting) {
      context.missing(_lastSeenMeta);
    }
    if (data.containsKey('photo_count')) {
      context.handle(
        _photoCountMeta,
        photoCount.isAcceptableOrUnknown(data['photo_count']!, _photoCountMeta),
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
    if (data.containsKey('nearest_distance_km')) {
      context.handle(
        _nearestDistanceKmMeta,
        nearestDistanceKm.isAcceptableOrUnknown(
          data['nearest_distance_km']!,
          _nearestDistanceKmMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nearestDistanceKmMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {siteId};
  @override
  VisitedHeritageSiteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VisitedHeritageSiteRow(
      siteId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}site_id'],
          )!,
      name:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}name'],
          )!,
      countryCode:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}country_code'],
          )!,
      category:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}category'],
          )!,
      latitude:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}latitude'],
          )!,
      longitude:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}longitude'],
          )!,
      inscriptionYear:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}inscription_year'],
          )!,
      firstSeen:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}first_seen'],
          )!,
      lastSeen:
          attachedDatabase.typeMapping.read(
            DriftSqlType.dateTime,
            data['${effectivePrefix}last_seen'],
          )!,
      photoCount:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}photo_count'],
          )!,
      confidence:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}confidence'],
          )!,
      nearestDistanceKm:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}nearest_distance_km'],
          )!,
    );
  }

  @override
  $VisitedHeritageSitesTable createAlias(String alias) {
    return $VisitedHeritageSitesTable(attachedDatabase, alias);
  }
}

class VisitedHeritageSiteRow extends DataClass
    implements Insertable<VisitedHeritageSiteRow> {
  final String siteId;
  final String name;
  final String countryCode;
  final String category;
  final double latitude;
  final double longitude;
  final int inscriptionYear;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final int photoCount;
  final String confidence;
  final double nearestDistanceKm;
  const VisitedHeritageSiteRow({
    required this.siteId,
    required this.name,
    required this.countryCode,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.inscriptionYear,
    required this.firstSeen,
    required this.lastSeen,
    required this.photoCount,
    required this.confidence,
    required this.nearestDistanceKm,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['site_id'] = Variable<String>(siteId);
    map['name'] = Variable<String>(name);
    map['country_code'] = Variable<String>(countryCode);
    map['category'] = Variable<String>(category);
    map['latitude'] = Variable<double>(latitude);
    map['longitude'] = Variable<double>(longitude);
    map['inscription_year'] = Variable<int>(inscriptionYear);
    map['first_seen'] = Variable<DateTime>(firstSeen);
    map['last_seen'] = Variable<DateTime>(lastSeen);
    map['photo_count'] = Variable<int>(photoCount);
    map['confidence'] = Variable<String>(confidence);
    map['nearest_distance_km'] = Variable<double>(nearestDistanceKm);
    return map;
  }

  VisitedHeritageSitesCompanion toCompanion(bool nullToAbsent) {
    return VisitedHeritageSitesCompanion(
      siteId: Value(siteId),
      name: Value(name),
      countryCode: Value(countryCode),
      category: Value(category),
      latitude: Value(latitude),
      longitude: Value(longitude),
      inscriptionYear: Value(inscriptionYear),
      firstSeen: Value(firstSeen),
      lastSeen: Value(lastSeen),
      photoCount: Value(photoCount),
      confidence: Value(confidence),
      nearestDistanceKm: Value(nearestDistanceKm),
    );
  }

  factory VisitedHeritageSiteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VisitedHeritageSiteRow(
      siteId: serializer.fromJson<String>(json['siteId']),
      name: serializer.fromJson<String>(json['name']),
      countryCode: serializer.fromJson<String>(json['countryCode']),
      category: serializer.fromJson<String>(json['category']),
      latitude: serializer.fromJson<double>(json['latitude']),
      longitude: serializer.fromJson<double>(json['longitude']),
      inscriptionYear: serializer.fromJson<int>(json['inscriptionYear']),
      firstSeen: serializer.fromJson<DateTime>(json['firstSeen']),
      lastSeen: serializer.fromJson<DateTime>(json['lastSeen']),
      photoCount: serializer.fromJson<int>(json['photoCount']),
      confidence: serializer.fromJson<String>(json['confidence']),
      nearestDistanceKm: serializer.fromJson<double>(json['nearestDistanceKm']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'siteId': serializer.toJson<String>(siteId),
      'name': serializer.toJson<String>(name),
      'countryCode': serializer.toJson<String>(countryCode),
      'category': serializer.toJson<String>(category),
      'latitude': serializer.toJson<double>(latitude),
      'longitude': serializer.toJson<double>(longitude),
      'inscriptionYear': serializer.toJson<int>(inscriptionYear),
      'firstSeen': serializer.toJson<DateTime>(firstSeen),
      'lastSeen': serializer.toJson<DateTime>(lastSeen),
      'photoCount': serializer.toJson<int>(photoCount),
      'confidence': serializer.toJson<String>(confidence),
      'nearestDistanceKm': serializer.toJson<double>(nearestDistanceKm),
    };
  }

  VisitedHeritageSiteRow copyWith({
    String? siteId,
    String? name,
    String? countryCode,
    String? category,
    double? latitude,
    double? longitude,
    int? inscriptionYear,
    DateTime? firstSeen,
    DateTime? lastSeen,
    int? photoCount,
    String? confidence,
    double? nearestDistanceKm,
  }) => VisitedHeritageSiteRow(
    siteId: siteId ?? this.siteId,
    name: name ?? this.name,
    countryCode: countryCode ?? this.countryCode,
    category: category ?? this.category,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    inscriptionYear: inscriptionYear ?? this.inscriptionYear,
    firstSeen: firstSeen ?? this.firstSeen,
    lastSeen: lastSeen ?? this.lastSeen,
    photoCount: photoCount ?? this.photoCount,
    confidence: confidence ?? this.confidence,
    nearestDistanceKm: nearestDistanceKm ?? this.nearestDistanceKm,
  );
  VisitedHeritageSiteRow copyWithCompanion(VisitedHeritageSitesCompanion data) {
    return VisitedHeritageSiteRow(
      siteId: data.siteId.present ? data.siteId.value : this.siteId,
      name: data.name.present ? data.name.value : this.name,
      countryCode:
          data.countryCode.present ? data.countryCode.value : this.countryCode,
      category: data.category.present ? data.category.value : this.category,
      latitude: data.latitude.present ? data.latitude.value : this.latitude,
      longitude: data.longitude.present ? data.longitude.value : this.longitude,
      inscriptionYear:
          data.inscriptionYear.present
              ? data.inscriptionYear.value
              : this.inscriptionYear,
      firstSeen: data.firstSeen.present ? data.firstSeen.value : this.firstSeen,
      lastSeen: data.lastSeen.present ? data.lastSeen.value : this.lastSeen,
      photoCount:
          data.photoCount.present ? data.photoCount.value : this.photoCount,
      confidence:
          data.confidence.present ? data.confidence.value : this.confidence,
      nearestDistanceKm:
          data.nearestDistanceKm.present
              ? data.nearestDistanceKm.value
              : this.nearestDistanceKm,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VisitedHeritageSiteRow(')
          ..write('siteId: $siteId, ')
          ..write('name: $name, ')
          ..write('countryCode: $countryCode, ')
          ..write('category: $category, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('inscriptionYear: $inscriptionYear, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('photoCount: $photoCount, ')
          ..write('confidence: $confidence, ')
          ..write('nearestDistanceKm: $nearestDistanceKm')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    siteId,
    name,
    countryCode,
    category,
    latitude,
    longitude,
    inscriptionYear,
    firstSeen,
    lastSeen,
    photoCount,
    confidence,
    nearestDistanceKm,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VisitedHeritageSiteRow &&
          other.siteId == this.siteId &&
          other.name == this.name &&
          other.countryCode == this.countryCode &&
          other.category == this.category &&
          other.latitude == this.latitude &&
          other.longitude == this.longitude &&
          other.inscriptionYear == this.inscriptionYear &&
          other.firstSeen == this.firstSeen &&
          other.lastSeen == this.lastSeen &&
          other.photoCount == this.photoCount &&
          other.confidence == this.confidence &&
          other.nearestDistanceKm == this.nearestDistanceKm);
}

class VisitedHeritageSitesCompanion
    extends UpdateCompanion<VisitedHeritageSiteRow> {
  final Value<String> siteId;
  final Value<String> name;
  final Value<String> countryCode;
  final Value<String> category;
  final Value<double> latitude;
  final Value<double> longitude;
  final Value<int> inscriptionYear;
  final Value<DateTime> firstSeen;
  final Value<DateTime> lastSeen;
  final Value<int> photoCount;
  final Value<String> confidence;
  final Value<double> nearestDistanceKm;
  final Value<int> rowid;
  const VisitedHeritageSitesCompanion({
    this.siteId = const Value.absent(),
    this.name = const Value.absent(),
    this.countryCode = const Value.absent(),
    this.category = const Value.absent(),
    this.latitude = const Value.absent(),
    this.longitude = const Value.absent(),
    this.inscriptionYear = const Value.absent(),
    this.firstSeen = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.photoCount = const Value.absent(),
    this.confidence = const Value.absent(),
    this.nearestDistanceKm = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VisitedHeritageSitesCompanion.insert({
    required String siteId,
    required String name,
    required String countryCode,
    required String category,
    required double latitude,
    required double longitude,
    this.inscriptionYear = const Value.absent(),
    required DateTime firstSeen,
    required DateTime lastSeen,
    this.photoCount = const Value.absent(),
    required String confidence,
    required double nearestDistanceKm,
    this.rowid = const Value.absent(),
  }) : siteId = Value(siteId),
       name = Value(name),
       countryCode = Value(countryCode),
       category = Value(category),
       latitude = Value(latitude),
       longitude = Value(longitude),
       firstSeen = Value(firstSeen),
       lastSeen = Value(lastSeen),
       confidence = Value(confidence),
       nearestDistanceKm = Value(nearestDistanceKm);
  static Insertable<VisitedHeritageSiteRow> custom({
    Expression<String>? siteId,
    Expression<String>? name,
    Expression<String>? countryCode,
    Expression<String>? category,
    Expression<double>? latitude,
    Expression<double>? longitude,
    Expression<int>? inscriptionYear,
    Expression<DateTime>? firstSeen,
    Expression<DateTime>? lastSeen,
    Expression<int>? photoCount,
    Expression<String>? confidence,
    Expression<double>? nearestDistanceKm,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (siteId != null) 'site_id': siteId,
      if (name != null) 'name': name,
      if (countryCode != null) 'country_code': countryCode,
      if (category != null) 'category': category,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (inscriptionYear != null) 'inscription_year': inscriptionYear,
      if (firstSeen != null) 'first_seen': firstSeen,
      if (lastSeen != null) 'last_seen': lastSeen,
      if (photoCount != null) 'photo_count': photoCount,
      if (confidence != null) 'confidence': confidence,
      if (nearestDistanceKm != null) 'nearest_distance_km': nearestDistanceKm,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VisitedHeritageSitesCompanion copyWith({
    Value<String>? siteId,
    Value<String>? name,
    Value<String>? countryCode,
    Value<String>? category,
    Value<double>? latitude,
    Value<double>? longitude,
    Value<int>? inscriptionYear,
    Value<DateTime>? firstSeen,
    Value<DateTime>? lastSeen,
    Value<int>? photoCount,
    Value<String>? confidence,
    Value<double>? nearestDistanceKm,
    Value<int>? rowid,
  }) {
    return VisitedHeritageSitesCompanion(
      siteId: siteId ?? this.siteId,
      name: name ?? this.name,
      countryCode: countryCode ?? this.countryCode,
      category: category ?? this.category,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      inscriptionYear: inscriptionYear ?? this.inscriptionYear,
      firstSeen: firstSeen ?? this.firstSeen,
      lastSeen: lastSeen ?? this.lastSeen,
      photoCount: photoCount ?? this.photoCount,
      confidence: confidence ?? this.confidence,
      nearestDistanceKm: nearestDistanceKm ?? this.nearestDistanceKm,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (siteId.present) {
      map['site_id'] = Variable<String>(siteId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (countryCode.present) {
      map['country_code'] = Variable<String>(countryCode.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (latitude.present) {
      map['latitude'] = Variable<double>(latitude.value);
    }
    if (longitude.present) {
      map['longitude'] = Variable<double>(longitude.value);
    }
    if (inscriptionYear.present) {
      map['inscription_year'] = Variable<int>(inscriptionYear.value);
    }
    if (firstSeen.present) {
      map['first_seen'] = Variable<DateTime>(firstSeen.value);
    }
    if (lastSeen.present) {
      map['last_seen'] = Variable<DateTime>(lastSeen.value);
    }
    if (photoCount.present) {
      map['photo_count'] = Variable<int>(photoCount.value);
    }
    if (confidence.present) {
      map['confidence'] = Variable<String>(confidence.value);
    }
    if (nearestDistanceKm.present) {
      map['nearest_distance_km'] = Variable<double>(nearestDistanceKm.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VisitedHeritageSitesCompanion(')
          ..write('siteId: $siteId, ')
          ..write('name: $name, ')
          ..write('countryCode: $countryCode, ')
          ..write('category: $category, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('inscriptionYear: $inscriptionYear, ')
          ..write('firstSeen: $firstSeen, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('photoCount: $photoCount, ')
          ..write('confidence: $confidence, ')
          ..write('nearestDistanceKm: $nearestDistanceKm, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DailyChallengeProgressTableTable extends DailyChallengeProgressTable
    with
        TableInfo<
          $DailyChallengeProgressTableTable,
          DailyChallengeProgressRow
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DailyChallengeProgressTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _siteIdMeta = const VerificationMeta('siteId');
  @override
  late final GeneratedColumn<String> siteId = GeneratedColumn<String>(
    'site_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cluesRevealedMeta = const VerificationMeta(
    'cluesRevealed',
  );
  @override
  late final GeneratedColumn<int> cluesRevealed = GeneratedColumn<int>(
    'clues_revealed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _guessesMeta = const VerificationMeta(
    'guesses',
  );
  @override
  late final GeneratedColumn<String> guesses = GeneratedColumn<String>(
    'guesses',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _solvedMeta = const VerificationMeta('solved');
  @override
  late final GeneratedColumn<int> solved = GeneratedColumn<int>(
    'solved',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _solvedAtClueMeta = const VerificationMeta(
    'solvedAtClue',
  );
  @override
  late final GeneratedColumn<int> solvedAtClue = GeneratedColumn<int>(
    'solved_at_clue',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failedMeta = const VerificationMeta('failed');
  @override
  late final GeneratedColumn<int> failed = GeneratedColumn<int>(
    'failed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _revealsMeta = const VerificationMeta(
    'reveals',
  );
  @override
  late final GeneratedColumn<int> reveals = GeneratedColumn<int>(
    'reveals',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _practiceMeta = const VerificationMeta(
    'practice',
  );
  @override
  late final GeneratedColumn<int> practice = GeneratedColumn<int>(
    'practice',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    date,
    siteId,
    cluesRevealed,
    guesses,
    solved,
    solvedAtClue,
    failed,
    reveals,
    practice,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'daily_challenge_progress_table';
  @override
  VerificationContext validateIntegrity(
    Insertable<DailyChallengeProgressRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('site_id')) {
      context.handle(
        _siteIdMeta,
        siteId.isAcceptableOrUnknown(data['site_id']!, _siteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_siteIdMeta);
    }
    if (data.containsKey('clues_revealed')) {
      context.handle(
        _cluesRevealedMeta,
        cluesRevealed.isAcceptableOrUnknown(
          data['clues_revealed']!,
          _cluesRevealedMeta,
        ),
      );
    }
    if (data.containsKey('guesses')) {
      context.handle(
        _guessesMeta,
        guesses.isAcceptableOrUnknown(data['guesses']!, _guessesMeta),
      );
    }
    if (data.containsKey('solved')) {
      context.handle(
        _solvedMeta,
        solved.isAcceptableOrUnknown(data['solved']!, _solvedMeta),
      );
    }
    if (data.containsKey('solved_at_clue')) {
      context.handle(
        _solvedAtClueMeta,
        solvedAtClue.isAcceptableOrUnknown(
          data['solved_at_clue']!,
          _solvedAtClueMeta,
        ),
      );
    }
    if (data.containsKey('failed')) {
      context.handle(
        _failedMeta,
        failed.isAcceptableOrUnknown(data['failed']!, _failedMeta),
      );
    }
    if (data.containsKey('reveals')) {
      context.handle(
        _revealsMeta,
        reveals.isAcceptableOrUnknown(data['reveals']!, _revealsMeta),
      );
    }
    if (data.containsKey('practice')) {
      context.handle(
        _practiceMeta,
        practice.isAcceptableOrUnknown(data['practice']!, _practiceMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {date};
  @override
  DailyChallengeProgressRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DailyChallengeProgressRow(
      date:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}date'],
          )!,
      siteId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}site_id'],
          )!,
      cluesRevealed:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}clues_revealed'],
          )!,
      guesses:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}guesses'],
          )!,
      solved:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}solved'],
          )!,
      solvedAtClue: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}solved_at_clue'],
      ),
      failed:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}failed'],
          )!,
      reveals:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}reveals'],
          )!,
      practice:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}practice'],
          )!,
    );
  }

  @override
  $DailyChallengeProgressTableTable createAlias(String alias) {
    return $DailyChallengeProgressTableTable(attachedDatabase, alias);
  }
}

class DailyChallengeProgressRow extends DataClass
    implements Insertable<DailyChallengeProgressRow> {
  /// UTC date string `YYYY-MM-DD`. Primary key.
  final String date;

  /// Matches [WorldHeritageSite.siteId] in the bundled whs_sites.json.
  final String siteId;

  /// Number of clues revealed so far (1–5). Starts at 1.
  final int cluesRevealed;

  /// JSON-encoded list of wrong guess strings. e.g. `'["Taj Mahal","Agra"]'`.
  final String guesses;

  /// 1 if the user has correctly identified the site, 0 otherwise.
  final int solved;

  /// Which clue index (1–5) was showing when the user solved. Null until solved.
  final int? solvedAtClue;

  /// 1 if the user exhausted all 5 guesses without solving, 0 otherwise.
  final int failed;

  /// Clues revealed by hand (M371 H3). Before v17 these were empty `''`
  /// entries in [guesses]; the v17 migration moves them here.
  final int reveals;

  /// 1 when this past day is played from the practice archive (M377), 0 for
  /// the day's own daily game. Practice never counts for the streak.
  final int practice;
  const DailyChallengeProgressRow({
    required this.date,
    required this.siteId,
    required this.cluesRevealed,
    required this.guesses,
    required this.solved,
    this.solvedAtClue,
    required this.failed,
    required this.reveals,
    required this.practice,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['date'] = Variable<String>(date);
    map['site_id'] = Variable<String>(siteId);
    map['clues_revealed'] = Variable<int>(cluesRevealed);
    map['guesses'] = Variable<String>(guesses);
    map['solved'] = Variable<int>(solved);
    if (!nullToAbsent || solvedAtClue != null) {
      map['solved_at_clue'] = Variable<int>(solvedAtClue);
    }
    map['failed'] = Variable<int>(failed);
    map['reveals'] = Variable<int>(reveals);
    map['practice'] = Variable<int>(practice);
    return map;
  }

  DailyChallengeProgressTableCompanion toCompanion(bool nullToAbsent) {
    return DailyChallengeProgressTableCompanion(
      date: Value(date),
      siteId: Value(siteId),
      cluesRevealed: Value(cluesRevealed),
      guesses: Value(guesses),
      solved: Value(solved),
      solvedAtClue:
          solvedAtClue == null && nullToAbsent
              ? const Value.absent()
              : Value(solvedAtClue),
      failed: Value(failed),
      reveals: Value(reveals),
      practice: Value(practice),
    );
  }

  factory DailyChallengeProgressRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DailyChallengeProgressRow(
      date: serializer.fromJson<String>(json['date']),
      siteId: serializer.fromJson<String>(json['siteId']),
      cluesRevealed: serializer.fromJson<int>(json['cluesRevealed']),
      guesses: serializer.fromJson<String>(json['guesses']),
      solved: serializer.fromJson<int>(json['solved']),
      solvedAtClue: serializer.fromJson<int?>(json['solvedAtClue']),
      failed: serializer.fromJson<int>(json['failed']),
      reveals: serializer.fromJson<int>(json['reveals']),
      practice: serializer.fromJson<int>(json['practice']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'date': serializer.toJson<String>(date),
      'siteId': serializer.toJson<String>(siteId),
      'cluesRevealed': serializer.toJson<int>(cluesRevealed),
      'guesses': serializer.toJson<String>(guesses),
      'solved': serializer.toJson<int>(solved),
      'solvedAtClue': serializer.toJson<int?>(solvedAtClue),
      'failed': serializer.toJson<int>(failed),
      'reveals': serializer.toJson<int>(reveals),
      'practice': serializer.toJson<int>(practice),
    };
  }

  DailyChallengeProgressRow copyWith({
    String? date,
    String? siteId,
    int? cluesRevealed,
    String? guesses,
    int? solved,
    Value<int?> solvedAtClue = const Value.absent(),
    int? failed,
    int? reveals,
    int? practice,
  }) => DailyChallengeProgressRow(
    date: date ?? this.date,
    siteId: siteId ?? this.siteId,
    cluesRevealed: cluesRevealed ?? this.cluesRevealed,
    guesses: guesses ?? this.guesses,
    solved: solved ?? this.solved,
    solvedAtClue: solvedAtClue.present ? solvedAtClue.value : this.solvedAtClue,
    failed: failed ?? this.failed,
    reveals: reveals ?? this.reveals,
    practice: practice ?? this.practice,
  );
  DailyChallengeProgressRow copyWithCompanion(
    DailyChallengeProgressTableCompanion data,
  ) {
    return DailyChallengeProgressRow(
      date: data.date.present ? data.date.value : this.date,
      siteId: data.siteId.present ? data.siteId.value : this.siteId,
      cluesRevealed:
          data.cluesRevealed.present
              ? data.cluesRevealed.value
              : this.cluesRevealed,
      guesses: data.guesses.present ? data.guesses.value : this.guesses,
      solved: data.solved.present ? data.solved.value : this.solved,
      solvedAtClue:
          data.solvedAtClue.present
              ? data.solvedAtClue.value
              : this.solvedAtClue,
      failed: data.failed.present ? data.failed.value : this.failed,
      reveals: data.reveals.present ? data.reveals.value : this.reveals,
      practice: data.practice.present ? data.practice.value : this.practice,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DailyChallengeProgressRow(')
          ..write('date: $date, ')
          ..write('siteId: $siteId, ')
          ..write('cluesRevealed: $cluesRevealed, ')
          ..write('guesses: $guesses, ')
          ..write('solved: $solved, ')
          ..write('solvedAtClue: $solvedAtClue, ')
          ..write('failed: $failed, ')
          ..write('reveals: $reveals, ')
          ..write('practice: $practice')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    date,
    siteId,
    cluesRevealed,
    guesses,
    solved,
    solvedAtClue,
    failed,
    reveals,
    practice,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DailyChallengeProgressRow &&
          other.date == this.date &&
          other.siteId == this.siteId &&
          other.cluesRevealed == this.cluesRevealed &&
          other.guesses == this.guesses &&
          other.solved == this.solved &&
          other.solvedAtClue == this.solvedAtClue &&
          other.failed == this.failed &&
          other.reveals == this.reveals &&
          other.practice == this.practice);
}

class DailyChallengeProgressTableCompanion
    extends UpdateCompanion<DailyChallengeProgressRow> {
  final Value<String> date;
  final Value<String> siteId;
  final Value<int> cluesRevealed;
  final Value<String> guesses;
  final Value<int> solved;
  final Value<int?> solvedAtClue;
  final Value<int> failed;
  final Value<int> reveals;
  final Value<int> practice;
  final Value<int> rowid;
  const DailyChallengeProgressTableCompanion({
    this.date = const Value.absent(),
    this.siteId = const Value.absent(),
    this.cluesRevealed = const Value.absent(),
    this.guesses = const Value.absent(),
    this.solved = const Value.absent(),
    this.solvedAtClue = const Value.absent(),
    this.failed = const Value.absent(),
    this.reveals = const Value.absent(),
    this.practice = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DailyChallengeProgressTableCompanion.insert({
    required String date,
    required String siteId,
    this.cluesRevealed = const Value.absent(),
    this.guesses = const Value.absent(),
    this.solved = const Value.absent(),
    this.solvedAtClue = const Value.absent(),
    this.failed = const Value.absent(),
    this.reveals = const Value.absent(),
    this.practice = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : date = Value(date),
       siteId = Value(siteId);
  static Insertable<DailyChallengeProgressRow> custom({
    Expression<String>? date,
    Expression<String>? siteId,
    Expression<int>? cluesRevealed,
    Expression<String>? guesses,
    Expression<int>? solved,
    Expression<int>? solvedAtClue,
    Expression<int>? failed,
    Expression<int>? reveals,
    Expression<int>? practice,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (date != null) 'date': date,
      if (siteId != null) 'site_id': siteId,
      if (cluesRevealed != null) 'clues_revealed': cluesRevealed,
      if (guesses != null) 'guesses': guesses,
      if (solved != null) 'solved': solved,
      if (solvedAtClue != null) 'solved_at_clue': solvedAtClue,
      if (failed != null) 'failed': failed,
      if (reveals != null) 'reveals': reveals,
      if (practice != null) 'practice': practice,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DailyChallengeProgressTableCompanion copyWith({
    Value<String>? date,
    Value<String>? siteId,
    Value<int>? cluesRevealed,
    Value<String>? guesses,
    Value<int>? solved,
    Value<int?>? solvedAtClue,
    Value<int>? failed,
    Value<int>? reveals,
    Value<int>? practice,
    Value<int>? rowid,
  }) {
    return DailyChallengeProgressTableCompanion(
      date: date ?? this.date,
      siteId: siteId ?? this.siteId,
      cluesRevealed: cluesRevealed ?? this.cluesRevealed,
      guesses: guesses ?? this.guesses,
      solved: solved ?? this.solved,
      solvedAtClue: solvedAtClue ?? this.solvedAtClue,
      failed: failed ?? this.failed,
      reveals: reveals ?? this.reveals,
      practice: practice ?? this.practice,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (siteId.present) {
      map['site_id'] = Variable<String>(siteId.value);
    }
    if (cluesRevealed.present) {
      map['clues_revealed'] = Variable<int>(cluesRevealed.value);
    }
    if (guesses.present) {
      map['guesses'] = Variable<String>(guesses.value);
    }
    if (solved.present) {
      map['solved'] = Variable<int>(solved.value);
    }
    if (solvedAtClue.present) {
      map['solved_at_clue'] = Variable<int>(solvedAtClue.value);
    }
    if (failed.present) {
      map['failed'] = Variable<int>(failed.value);
    }
    if (reveals.present) {
      map['reveals'] = Variable<int>(reveals.value);
    }
    if (practice.present) {
      map['practice'] = Variable<int>(practice.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DailyChallengeProgressTableCompanion(')
          ..write('date: $date, ')
          ..write('siteId: $siteId, ')
          ..write('cluesRevealed: $cluesRevealed, ')
          ..write('guesses: $guesses, ')
          ..write('solved: $solved, ')
          ..write('solvedAtClue: $solvedAtClue, ')
          ..write('failed: $failed, ')
          ..write('reveals: $reveals, ')
          ..write('practice: $practice, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChallengeStatsTableTable extends ChallengeStatsTable
    with TableInfo<$ChallengeStatsTableTable, ChallengeStatsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChallengeStatsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _siteIdMeta = const VerificationMeta('siteId');
  @override
  late final GeneratedColumn<String> siteId = GeneratedColumn<String>(
    'site_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _solvedMeta = const VerificationMeta('solved');
  @override
  late final GeneratedColumn<int> solved = GeneratedColumn<int>(
    'solved',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _guessesUsedMeta = const VerificationMeta(
    'guessesUsed',
  );
  @override
  late final GeneratedColumn<int> guessesUsed = GeneratedColumn<int>(
    'guesses_used',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cluesUsedMeta = const VerificationMeta(
    'cluesUsed',
  );
  @override
  late final GeneratedColumn<int> cluesUsed = GeneratedColumn<int>(
    'clues_used',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _durationSecsMeta = const VerificationMeta(
    'durationSecs',
  );
  @override
  late final GeneratedColumn<int> durationSecs = GeneratedColumn<int>(
    'duration_secs',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _practiceMeta = const VerificationMeta(
    'practice',
  );
  @override
  late final GeneratedColumn<int> practice = GeneratedColumn<int>(
    'practice',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    date,
    siteId,
    solved,
    guessesUsed,
    cluesUsed,
    durationSecs,
    practice,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'challenge_stats_table';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChallengeStatsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('site_id')) {
      context.handle(
        _siteIdMeta,
        siteId.isAcceptableOrUnknown(data['site_id']!, _siteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_siteIdMeta);
    }
    if (data.containsKey('solved')) {
      context.handle(
        _solvedMeta,
        solved.isAcceptableOrUnknown(data['solved']!, _solvedMeta),
      );
    }
    if (data.containsKey('guesses_used')) {
      context.handle(
        _guessesUsedMeta,
        guessesUsed.isAcceptableOrUnknown(
          data['guesses_used']!,
          _guessesUsedMeta,
        ),
      );
    }
    if (data.containsKey('clues_used')) {
      context.handle(
        _cluesUsedMeta,
        cluesUsed.isAcceptableOrUnknown(data['clues_used']!, _cluesUsedMeta),
      );
    }
    if (data.containsKey('duration_secs')) {
      context.handle(
        _durationSecsMeta,
        durationSecs.isAcceptableOrUnknown(
          data['duration_secs']!,
          _durationSecsMeta,
        ),
      );
    }
    if (data.containsKey('practice')) {
      context.handle(
        _practiceMeta,
        practice.isAcceptableOrUnknown(data['practice']!, _practiceMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {date};
  @override
  ChallengeStatsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChallengeStatsRow(
      date:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}date'],
          )!,
      siteId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}site_id'],
          )!,
      solved:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}solved'],
          )!,
      guessesUsed:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}guesses_used'],
          )!,
      cluesUsed:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}clues_used'],
          )!,
      durationSecs:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}duration_secs'],
          )!,
      practice:
          attachedDatabase.typeMapping.read(
            DriftSqlType.int,
            data['${effectivePrefix}practice'],
          )!,
    );
  }

  @override
  $ChallengeStatsTableTable createAlias(String alias) {
    return $ChallengeStatsTableTable(attachedDatabase, alias);
  }
}

class ChallengeStatsRow extends DataClass
    implements Insertable<ChallengeStatsRow> {
  /// UTC date `YYYY-MM-DD`. Primary key.
  final String date;

  /// Matches [WorldHeritageSite.siteId].
  final String siteId;

  /// 1 if the user solved the challenge, 0 otherwise.
  final int solved;

  /// Number of wrong guesses used (0–5).
  final int guessesUsed;

  /// Number of clues revealed (1–5).
  final int cluesUsed;

  /// Seconds elapsed from game open to solve/fail. 0 if not tracked.
  final int durationSecs;

  /// 1 when the day was finished in the practice archive (M377). Practice
  /// rows are stamps and practice stats, never streak or win-rate rows.
  final int practice;
  const ChallengeStatsRow({
    required this.date,
    required this.siteId,
    required this.solved,
    required this.guessesUsed,
    required this.cluesUsed,
    required this.durationSecs,
    required this.practice,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['date'] = Variable<String>(date);
    map['site_id'] = Variable<String>(siteId);
    map['solved'] = Variable<int>(solved);
    map['guesses_used'] = Variable<int>(guessesUsed);
    map['clues_used'] = Variable<int>(cluesUsed);
    map['duration_secs'] = Variable<int>(durationSecs);
    map['practice'] = Variable<int>(practice);
    return map;
  }

  ChallengeStatsTableCompanion toCompanion(bool nullToAbsent) {
    return ChallengeStatsTableCompanion(
      date: Value(date),
      siteId: Value(siteId),
      solved: Value(solved),
      guessesUsed: Value(guessesUsed),
      cluesUsed: Value(cluesUsed),
      durationSecs: Value(durationSecs),
      practice: Value(practice),
    );
  }

  factory ChallengeStatsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChallengeStatsRow(
      date: serializer.fromJson<String>(json['date']),
      siteId: serializer.fromJson<String>(json['siteId']),
      solved: serializer.fromJson<int>(json['solved']),
      guessesUsed: serializer.fromJson<int>(json['guessesUsed']),
      cluesUsed: serializer.fromJson<int>(json['cluesUsed']),
      durationSecs: serializer.fromJson<int>(json['durationSecs']),
      practice: serializer.fromJson<int>(json['practice']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'date': serializer.toJson<String>(date),
      'siteId': serializer.toJson<String>(siteId),
      'solved': serializer.toJson<int>(solved),
      'guessesUsed': serializer.toJson<int>(guessesUsed),
      'cluesUsed': serializer.toJson<int>(cluesUsed),
      'durationSecs': serializer.toJson<int>(durationSecs),
      'practice': serializer.toJson<int>(practice),
    };
  }

  ChallengeStatsRow copyWith({
    String? date,
    String? siteId,
    int? solved,
    int? guessesUsed,
    int? cluesUsed,
    int? durationSecs,
    int? practice,
  }) => ChallengeStatsRow(
    date: date ?? this.date,
    siteId: siteId ?? this.siteId,
    solved: solved ?? this.solved,
    guessesUsed: guessesUsed ?? this.guessesUsed,
    cluesUsed: cluesUsed ?? this.cluesUsed,
    durationSecs: durationSecs ?? this.durationSecs,
    practice: practice ?? this.practice,
  );
  ChallengeStatsRow copyWithCompanion(ChallengeStatsTableCompanion data) {
    return ChallengeStatsRow(
      date: data.date.present ? data.date.value : this.date,
      siteId: data.siteId.present ? data.siteId.value : this.siteId,
      solved: data.solved.present ? data.solved.value : this.solved,
      guessesUsed:
          data.guessesUsed.present ? data.guessesUsed.value : this.guessesUsed,
      cluesUsed: data.cluesUsed.present ? data.cluesUsed.value : this.cluesUsed,
      durationSecs:
          data.durationSecs.present
              ? data.durationSecs.value
              : this.durationSecs,
      practice: data.practice.present ? data.practice.value : this.practice,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChallengeStatsRow(')
          ..write('date: $date, ')
          ..write('siteId: $siteId, ')
          ..write('solved: $solved, ')
          ..write('guessesUsed: $guessesUsed, ')
          ..write('cluesUsed: $cluesUsed, ')
          ..write('durationSecs: $durationSecs, ')
          ..write('practice: $practice')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    date,
    siteId,
    solved,
    guessesUsed,
    cluesUsed,
    durationSecs,
    practice,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChallengeStatsRow &&
          other.date == this.date &&
          other.siteId == this.siteId &&
          other.solved == this.solved &&
          other.guessesUsed == this.guessesUsed &&
          other.cluesUsed == this.cluesUsed &&
          other.durationSecs == this.durationSecs &&
          other.practice == this.practice);
}

class ChallengeStatsTableCompanion extends UpdateCompanion<ChallengeStatsRow> {
  final Value<String> date;
  final Value<String> siteId;
  final Value<int> solved;
  final Value<int> guessesUsed;
  final Value<int> cluesUsed;
  final Value<int> durationSecs;
  final Value<int> practice;
  final Value<int> rowid;
  const ChallengeStatsTableCompanion({
    this.date = const Value.absent(),
    this.siteId = const Value.absent(),
    this.solved = const Value.absent(),
    this.guessesUsed = const Value.absent(),
    this.cluesUsed = const Value.absent(),
    this.durationSecs = const Value.absent(),
    this.practice = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChallengeStatsTableCompanion.insert({
    required String date,
    required String siteId,
    this.solved = const Value.absent(),
    this.guessesUsed = const Value.absent(),
    this.cluesUsed = const Value.absent(),
    this.durationSecs = const Value.absent(),
    this.practice = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : date = Value(date),
       siteId = Value(siteId);
  static Insertable<ChallengeStatsRow> custom({
    Expression<String>? date,
    Expression<String>? siteId,
    Expression<int>? solved,
    Expression<int>? guessesUsed,
    Expression<int>? cluesUsed,
    Expression<int>? durationSecs,
    Expression<int>? practice,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (date != null) 'date': date,
      if (siteId != null) 'site_id': siteId,
      if (solved != null) 'solved': solved,
      if (guessesUsed != null) 'guesses_used': guessesUsed,
      if (cluesUsed != null) 'clues_used': cluesUsed,
      if (durationSecs != null) 'duration_secs': durationSecs,
      if (practice != null) 'practice': practice,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChallengeStatsTableCompanion copyWith({
    Value<String>? date,
    Value<String>? siteId,
    Value<int>? solved,
    Value<int>? guessesUsed,
    Value<int>? cluesUsed,
    Value<int>? durationSecs,
    Value<int>? practice,
    Value<int>? rowid,
  }) {
    return ChallengeStatsTableCompanion(
      date: date ?? this.date,
      siteId: siteId ?? this.siteId,
      solved: solved ?? this.solved,
      guessesUsed: guessesUsed ?? this.guessesUsed,
      cluesUsed: cluesUsed ?? this.cluesUsed,
      durationSecs: durationSecs ?? this.durationSecs,
      practice: practice ?? this.practice,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (siteId.present) {
      map['site_id'] = Variable<String>(siteId.value);
    }
    if (solved.present) {
      map['solved'] = Variable<int>(solved.value);
    }
    if (guessesUsed.present) {
      map['guesses_used'] = Variable<int>(guessesUsed.value);
    }
    if (cluesUsed.present) {
      map['clues_used'] = Variable<int>(cluesUsed.value);
    }
    if (durationSecs.present) {
      map['duration_secs'] = Variable<int>(durationSecs.value);
    }
    if (practice.present) {
      map['practice'] = Variable<int>(practice.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChallengeStatsTableCompanion(')
          ..write('date: $date, ')
          ..write('siteId: $siteId, ')
          ..write('solved: $solved, ')
          ..write('guessesUsed: $guessesUsed, ')
          ..write('cluesUsed: $cluesUsed, ')
          ..write('durationSecs: $durationSecs, ')
          ..write('practice: $practice, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotoGpsCacheTable extends PhotoGpsCache
    with TableInfo<$PhotoGpsCacheTable, PhotoGpsCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotoGpsCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _assetIdMeta = const VerificationMeta(
    'assetId',
  );
  @override
  late final GeneratedColumn<String> assetId = GeneratedColumn<String>(
    'asset_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lngMeta = const VerificationMeta('lng');
  @override
  late final GeneratedColumn<double> lng = GeneratedColumn<double>(
    'lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [assetId, lat, lng];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photo_gps_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<PhotoGpsCacheRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('asset_id')) {
      context.handle(
        _assetIdMeta,
        assetId.isAcceptableOrUnknown(data['asset_id']!, _assetIdMeta),
      );
    } else if (isInserting) {
      context.missing(_assetIdMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(
        _latMeta,
        lat.isAcceptableOrUnknown(data['lat']!, _latMeta),
      );
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lng')) {
      context.handle(
        _lngMeta,
        lng.isAcceptableOrUnknown(data['lng']!, _lngMeta),
      );
    } else if (isInserting) {
      context.missing(_lngMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {assetId};
  @override
  PhotoGpsCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoGpsCacheRow(
      assetId:
          attachedDatabase.typeMapping.read(
            DriftSqlType.string,
            data['${effectivePrefix}asset_id'],
          )!,
      lat:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}lat'],
          )!,
      lng:
          attachedDatabase.typeMapping.read(
            DriftSqlType.double,
            data['${effectivePrefix}lng'],
          )!,
    );
  }

  @override
  $PhotoGpsCacheTable createAlias(String alias) {
    return $PhotoGpsCacheTable(attachedDatabase, alias);
  }
}

class PhotoGpsCacheRow extends DataClass
    implements Insertable<PhotoGpsCacheRow> {
  final String assetId;
  final double lat;
  final double lng;
  const PhotoGpsCacheRow({
    required this.assetId,
    required this.lat,
    required this.lng,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['asset_id'] = Variable<String>(assetId);
    map['lat'] = Variable<double>(lat);
    map['lng'] = Variable<double>(lng);
    return map;
  }

  PhotoGpsCacheCompanion toCompanion(bool nullToAbsent) {
    return PhotoGpsCacheCompanion(
      assetId: Value(assetId),
      lat: Value(lat),
      lng: Value(lng),
    );
  }

  factory PhotoGpsCacheRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoGpsCacheRow(
      assetId: serializer.fromJson<String>(json['assetId']),
      lat: serializer.fromJson<double>(json['lat']),
      lng: serializer.fromJson<double>(json['lng']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'assetId': serializer.toJson<String>(assetId),
      'lat': serializer.toJson<double>(lat),
      'lng': serializer.toJson<double>(lng),
    };
  }

  PhotoGpsCacheRow copyWith({String? assetId, double? lat, double? lng}) =>
      PhotoGpsCacheRow(
        assetId: assetId ?? this.assetId,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
      );
  PhotoGpsCacheRow copyWithCompanion(PhotoGpsCacheCompanion data) {
    return PhotoGpsCacheRow(
      assetId: data.assetId.present ? data.assetId.value : this.assetId,
      lat: data.lat.present ? data.lat.value : this.lat,
      lng: data.lng.present ? data.lng.value : this.lng,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoGpsCacheRow(')
          ..write('assetId: $assetId, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(assetId, lat, lng);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoGpsCacheRow &&
          other.assetId == this.assetId &&
          other.lat == this.lat &&
          other.lng == this.lng);
}

class PhotoGpsCacheCompanion extends UpdateCompanion<PhotoGpsCacheRow> {
  final Value<String> assetId;
  final Value<double> lat;
  final Value<double> lng;
  final Value<int> rowid;
  const PhotoGpsCacheCompanion({
    this.assetId = const Value.absent(),
    this.lat = const Value.absent(),
    this.lng = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotoGpsCacheCompanion.insert({
    required String assetId,
    required double lat,
    required double lng,
    this.rowid = const Value.absent(),
  }) : assetId = Value(assetId),
       lat = Value(lat),
       lng = Value(lng);
  static Insertable<PhotoGpsCacheRow> custom({
    Expression<String>? assetId,
    Expression<double>? lat,
    Expression<double>? lng,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (assetId != null) 'asset_id': assetId,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotoGpsCacheCompanion copyWith({
    Value<String>? assetId,
    Value<double>? lat,
    Value<double>? lng,
    Value<int>? rowid,
  }) {
    return PhotoGpsCacheCompanion(
      assetId: assetId ?? this.assetId,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (assetId.present) {
      map['asset_id'] = Variable<String>(assetId.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lng.present) {
      map['lng'] = Variable<double>(lng.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotoGpsCacheCompanion(')
          ..write('assetId: $assetId, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$RoavvyDatabase extends GeneratedDatabase {
  _$RoavvyDatabase(QueryExecutor e) : super(e);
  $RoavvyDatabaseManager get managers => $RoavvyDatabaseManager(this);
  late final $ScanMetadataTable scanMetadata = $ScanMetadataTable(this);
  late final $InferredCountryVisitsTable inferredCountryVisits =
      $InferredCountryVisitsTable(this);
  late final $UserAddedCountriesTable userAddedCountries =
      $UserAddedCountriesTable(this);
  late final $UserRemovedCountriesTable userRemovedCountries =
      $UserRemovedCountriesTable(this);
  late final $UnlockedAchievementsTable unlockedAchievements =
      $UnlockedAchievementsTable(this);
  late final $ShareTokensTable shareTokens = $ShareTokensTable(this);
  late final $RegionVisitsTable regionVisits = $RegionVisitsTable(this);
  late final $PhotoDateRecordsTable photoDateRecords = $PhotoDateRecordsTable(
    this,
  );
  late final $TripsTable trips = $TripsTable(this);
  late final $XpEventsTable xpEvents = $XpEventsTable(this);
  late final $HeroImagesTable heroImages = $HeroImagesTable(this);
  late final $VisitedHeritageSitesTable visitedHeritageSites =
      $VisitedHeritageSitesTable(this);
  late final $DailyChallengeProgressTableTable dailyChallengeProgressTable =
      $DailyChallengeProgressTableTable(this);
  late final $ChallengeStatsTableTable challengeStatsTable =
      $ChallengeStatsTableTable(this);
  late final $PhotoGpsCacheTable photoGpsCache = $PhotoGpsCacheTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    scanMetadata,
    inferredCountryVisits,
    userAddedCountries,
    userRemovedCountries,
    unlockedAchievements,
    shareTokens,
    regionVisits,
    photoDateRecords,
    trips,
    xpEvents,
    heroImages,
    visitedHeritageSites,
    dailyChallengeProgressTable,
    challengeStatsTable,
    photoGpsCache,
  ];
}

typedef $$ScanMetadataTableCreateCompanionBuilder =
    ScanMetadataCompanion Function({
      Value<int> id,
      Value<String?> lastScanAt,
      Value<String?> bootstrapCompletedAt,
      Value<String?> hasSeenOnboardingAt,
    });
typedef $$ScanMetadataTableUpdateCompanionBuilder =
    ScanMetadataCompanion Function({
      Value<int> id,
      Value<String?> lastScanAt,
      Value<String?> bootstrapCompletedAt,
      Value<String?> hasSeenOnboardingAt,
    });

class $$ScanMetadataTableFilterComposer
    extends Composer<_$RoavvyDatabase, $ScanMetadataTable> {
  $$ScanMetadataTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastScanAt => $composableBuilder(
    column: $table.lastScanAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bootstrapCompletedAt => $composableBuilder(
    column: $table.bootstrapCompletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hasSeenOnboardingAt => $composableBuilder(
    column: $table.hasSeenOnboardingAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ScanMetadataTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $ScanMetadataTable> {
  $$ScanMetadataTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastScanAt => $composableBuilder(
    column: $table.lastScanAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bootstrapCompletedAt => $composableBuilder(
    column: $table.bootstrapCompletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hasSeenOnboardingAt => $composableBuilder(
    column: $table.hasSeenOnboardingAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ScanMetadataTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $ScanMetadataTable> {
  $$ScanMetadataTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lastScanAt => $composableBuilder(
    column: $table.lastScanAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bootstrapCompletedAt => $composableBuilder(
    column: $table.bootstrapCompletedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hasSeenOnboardingAt => $composableBuilder(
    column: $table.hasSeenOnboardingAt,
    builder: (column) => column,
  );
}

class $$ScanMetadataTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $ScanMetadataTable,
          ScanMetadataRow,
          $$ScanMetadataTableFilterComposer,
          $$ScanMetadataTableOrderingComposer,
          $$ScanMetadataTableAnnotationComposer,
          $$ScanMetadataTableCreateCompanionBuilder,
          $$ScanMetadataTableUpdateCompanionBuilder,
          (
            ScanMetadataRow,
            BaseReferences<
              _$RoavvyDatabase,
              $ScanMetadataTable,
              ScanMetadataRow
            >,
          ),
          ScanMetadataRow,
          PrefetchHooks Function()
        > {
  $$ScanMetadataTableTableManager(_$RoavvyDatabase db, $ScanMetadataTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$ScanMetadataTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$ScanMetadataTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () =>
                  $$ScanMetadataTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastScanAt = const Value.absent(),
                Value<String?> bootstrapCompletedAt = const Value.absent(),
                Value<String?> hasSeenOnboardingAt = const Value.absent(),
              }) => ScanMetadataCompanion(
                id: id,
                lastScanAt: lastScanAt,
                bootstrapCompletedAt: bootstrapCompletedAt,
                hasSeenOnboardingAt: hasSeenOnboardingAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastScanAt = const Value.absent(),
                Value<String?> bootstrapCompletedAt = const Value.absent(),
                Value<String?> hasSeenOnboardingAt = const Value.absent(),
              }) => ScanMetadataCompanion.insert(
                id: id,
                lastScanAt: lastScanAt,
                bootstrapCompletedAt: bootstrapCompletedAt,
                hasSeenOnboardingAt: hasSeenOnboardingAt,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ScanMetadataTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $ScanMetadataTable,
      ScanMetadataRow,
      $$ScanMetadataTableFilterComposer,
      $$ScanMetadataTableOrderingComposer,
      $$ScanMetadataTableAnnotationComposer,
      $$ScanMetadataTableCreateCompanionBuilder,
      $$ScanMetadataTableUpdateCompanionBuilder,
      (
        ScanMetadataRow,
        BaseReferences<_$RoavvyDatabase, $ScanMetadataTable, ScanMetadataRow>,
      ),
      ScanMetadataRow,
      PrefetchHooks Function()
    >;
typedef $$InferredCountryVisitsTableCreateCompanionBuilder =
    InferredCountryVisitsCompanion Function({
      required String countryCode,
      required DateTime inferredAt,
      required int photoCount,
      Value<DateTime?> firstSeen,
      Value<DateTime?> lastSeen,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$InferredCountryVisitsTableUpdateCompanionBuilder =
    InferredCountryVisitsCompanion Function({
      Value<String> countryCode,
      Value<DateTime> inferredAt,
      Value<int> photoCount,
      Value<DateTime?> firstSeen,
      Value<DateTime?> lastSeen,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$InferredCountryVisitsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $InferredCountryVisitsTable> {
  $$InferredCountryVisitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get inferredAt => $composableBuilder(
    column: $table.inferredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$InferredCountryVisitsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $InferredCountryVisitsTable> {
  $$InferredCountryVisitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get inferredAt => $composableBuilder(
    column: $table.inferredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$InferredCountryVisitsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $InferredCountryVisitsTable> {
  $$InferredCountryVisitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get inferredAt => $composableBuilder(
    column: $table.inferredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get firstSeen =>
      $composableBuilder(column: $table.firstSeen, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSeen =>
      $composableBuilder(column: $table.lastSeen, builder: (column) => column);

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$InferredCountryVisitsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $InferredCountryVisitsTable,
          InferredVisitRow,
          $$InferredCountryVisitsTableFilterComposer,
          $$InferredCountryVisitsTableOrderingComposer,
          $$InferredCountryVisitsTableAnnotationComposer,
          $$InferredCountryVisitsTableCreateCompanionBuilder,
          $$InferredCountryVisitsTableUpdateCompanionBuilder,
          (
            InferredVisitRow,
            BaseReferences<
              _$RoavvyDatabase,
              $InferredCountryVisitsTable,
              InferredVisitRow
            >,
          ),
          InferredVisitRow,
          PrefetchHooks Function()
        > {
  $$InferredCountryVisitsTableTableManager(
    _$RoavvyDatabase db,
    $InferredCountryVisitsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$InferredCountryVisitsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$InferredCountryVisitsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$InferredCountryVisitsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> inferredAt = const Value.absent(),
                Value<int> photoCount = const Value.absent(),
                Value<DateTime?> firstSeen = const Value.absent(),
                Value<DateTime?> lastSeen = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => InferredCountryVisitsCompanion(
                countryCode: countryCode,
                inferredAt: inferredAt,
                photoCount: photoCount,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String countryCode,
                required DateTime inferredAt,
                required int photoCount,
                Value<DateTime?> firstSeen = const Value.absent(),
                Value<DateTime?> lastSeen = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => InferredCountryVisitsCompanion.insert(
                countryCode: countryCode,
                inferredAt: inferredAt,
                photoCount: photoCount,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$InferredCountryVisitsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $InferredCountryVisitsTable,
      InferredVisitRow,
      $$InferredCountryVisitsTableFilterComposer,
      $$InferredCountryVisitsTableOrderingComposer,
      $$InferredCountryVisitsTableAnnotationComposer,
      $$InferredCountryVisitsTableCreateCompanionBuilder,
      $$InferredCountryVisitsTableUpdateCompanionBuilder,
      (
        InferredVisitRow,
        BaseReferences<
          _$RoavvyDatabase,
          $InferredCountryVisitsTable,
          InferredVisitRow
        >,
      ),
      InferredVisitRow,
      PrefetchHooks Function()
    >;
typedef $$UserAddedCountriesTableCreateCompanionBuilder =
    UserAddedCountriesCompanion Function({
      required String countryCode,
      required DateTime addedAt,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$UserAddedCountriesTableUpdateCompanionBuilder =
    UserAddedCountriesCompanion Function({
      Value<String> countryCode,
      Value<DateTime> addedAt,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$UserAddedCountriesTableFilterComposer
    extends Composer<_$RoavvyDatabase, $UserAddedCountriesTable> {
  $$UserAddedCountriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UserAddedCountriesTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $UserAddedCountriesTable> {
  $$UserAddedCountriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UserAddedCountriesTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $UserAddedCountriesTable> {
  $$UserAddedCountriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$UserAddedCountriesTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $UserAddedCountriesTable,
          AddedCountryRow,
          $$UserAddedCountriesTableFilterComposer,
          $$UserAddedCountriesTableOrderingComposer,
          $$UserAddedCountriesTableAnnotationComposer,
          $$UserAddedCountriesTableCreateCompanionBuilder,
          $$UserAddedCountriesTableUpdateCompanionBuilder,
          (
            AddedCountryRow,
            BaseReferences<
              _$RoavvyDatabase,
              $UserAddedCountriesTable,
              AddedCountryRow
            >,
          ),
          AddedCountryRow,
          PrefetchHooks Function()
        > {
  $$UserAddedCountriesTableTableManager(
    _$RoavvyDatabase db,
    $UserAddedCountriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$UserAddedCountriesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$UserAddedCountriesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$UserAddedCountriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UserAddedCountriesCompanion(
                countryCode: countryCode,
                addedAt: addedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String countryCode,
                required DateTime addedAt,
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UserAddedCountriesCompanion.insert(
                countryCode: countryCode,
                addedAt: addedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UserAddedCountriesTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $UserAddedCountriesTable,
      AddedCountryRow,
      $$UserAddedCountriesTableFilterComposer,
      $$UserAddedCountriesTableOrderingComposer,
      $$UserAddedCountriesTableAnnotationComposer,
      $$UserAddedCountriesTableCreateCompanionBuilder,
      $$UserAddedCountriesTableUpdateCompanionBuilder,
      (
        AddedCountryRow,
        BaseReferences<
          _$RoavvyDatabase,
          $UserAddedCountriesTable,
          AddedCountryRow
        >,
      ),
      AddedCountryRow,
      PrefetchHooks Function()
    >;
typedef $$UserRemovedCountriesTableCreateCompanionBuilder =
    UserRemovedCountriesCompanion Function({
      required String countryCode,
      required DateTime removedAt,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$UserRemovedCountriesTableUpdateCompanionBuilder =
    UserRemovedCountriesCompanion Function({
      Value<String> countryCode,
      Value<DateTime> removedAt,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$UserRemovedCountriesTableFilterComposer
    extends Composer<_$RoavvyDatabase, $UserRemovedCountriesTable> {
  $$UserRemovedCountriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get removedAt => $composableBuilder(
    column: $table.removedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UserRemovedCountriesTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $UserRemovedCountriesTable> {
  $$UserRemovedCountriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get removedAt => $composableBuilder(
    column: $table.removedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UserRemovedCountriesTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $UserRemovedCountriesTable> {
  $$UserRemovedCountriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get removedAt =>
      $composableBuilder(column: $table.removedAt, builder: (column) => column);

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$UserRemovedCountriesTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $UserRemovedCountriesTable,
          RemovedCountryRow,
          $$UserRemovedCountriesTableFilterComposer,
          $$UserRemovedCountriesTableOrderingComposer,
          $$UserRemovedCountriesTableAnnotationComposer,
          $$UserRemovedCountriesTableCreateCompanionBuilder,
          $$UserRemovedCountriesTableUpdateCompanionBuilder,
          (
            RemovedCountryRow,
            BaseReferences<
              _$RoavvyDatabase,
              $UserRemovedCountriesTable,
              RemovedCountryRow
            >,
          ),
          RemovedCountryRow,
          PrefetchHooks Function()
        > {
  $$UserRemovedCountriesTableTableManager(
    _$RoavvyDatabase db,
    $UserRemovedCountriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$UserRemovedCountriesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$UserRemovedCountriesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$UserRemovedCountriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> removedAt = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UserRemovedCountriesCompanion(
                countryCode: countryCode,
                removedAt: removedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String countryCode,
                required DateTime removedAt,
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UserRemovedCountriesCompanion.insert(
                countryCode: countryCode,
                removedAt: removedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UserRemovedCountriesTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $UserRemovedCountriesTable,
      RemovedCountryRow,
      $$UserRemovedCountriesTableFilterComposer,
      $$UserRemovedCountriesTableOrderingComposer,
      $$UserRemovedCountriesTableAnnotationComposer,
      $$UserRemovedCountriesTableCreateCompanionBuilder,
      $$UserRemovedCountriesTableUpdateCompanionBuilder,
      (
        RemovedCountryRow,
        BaseReferences<
          _$RoavvyDatabase,
          $UserRemovedCountriesTable,
          RemovedCountryRow
        >,
      ),
      RemovedCountryRow,
      PrefetchHooks Function()
    >;
typedef $$UnlockedAchievementsTableCreateCompanionBuilder =
    UnlockedAchievementsCompanion Function({
      required String achievementId,
      required DateTime unlockedAt,
      Value<int> isDirty,
      Value<DateTime?> syncedAt,
      Value<int> rowid,
    });
typedef $$UnlockedAchievementsTableUpdateCompanionBuilder =
    UnlockedAchievementsCompanion Function({
      Value<String> achievementId,
      Value<DateTime> unlockedAt,
      Value<int> isDirty,
      Value<DateTime?> syncedAt,
      Value<int> rowid,
    });

class $$UnlockedAchievementsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $UnlockedAchievementsTable> {
  $$UnlockedAchievementsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get achievementId => $composableBuilder(
    column: $table.achievementId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UnlockedAchievementsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $UnlockedAchievementsTable> {
  $$UnlockedAchievementsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get achievementId => $composableBuilder(
    column: $table.achievementId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UnlockedAchievementsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $UnlockedAchievementsTable> {
  $$UnlockedAchievementsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get achievementId => $composableBuilder(
    column: $table.achievementId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<DateTime> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$UnlockedAchievementsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $UnlockedAchievementsTable,
          UnlockedAchievementRow,
          $$UnlockedAchievementsTableFilterComposer,
          $$UnlockedAchievementsTableOrderingComposer,
          $$UnlockedAchievementsTableAnnotationComposer,
          $$UnlockedAchievementsTableCreateCompanionBuilder,
          $$UnlockedAchievementsTableUpdateCompanionBuilder,
          (
            UnlockedAchievementRow,
            BaseReferences<
              _$RoavvyDatabase,
              $UnlockedAchievementsTable,
              UnlockedAchievementRow
            >,
          ),
          UnlockedAchievementRow,
          PrefetchHooks Function()
        > {
  $$UnlockedAchievementsTableTableManager(
    _$RoavvyDatabase db,
    $UnlockedAchievementsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$UnlockedAchievementsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$UnlockedAchievementsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$UnlockedAchievementsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> achievementId = const Value.absent(),
                Value<DateTime> unlockedAt = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<DateTime?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UnlockedAchievementsCompanion(
                achievementId: achievementId,
                unlockedAt: unlockedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String achievementId,
                required DateTime unlockedAt,
                Value<int> isDirty = const Value.absent(),
                Value<DateTime?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UnlockedAchievementsCompanion.insert(
                achievementId: achievementId,
                unlockedAt: unlockedAt,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UnlockedAchievementsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $UnlockedAchievementsTable,
      UnlockedAchievementRow,
      $$UnlockedAchievementsTableFilterComposer,
      $$UnlockedAchievementsTableOrderingComposer,
      $$UnlockedAchievementsTableAnnotationComposer,
      $$UnlockedAchievementsTableCreateCompanionBuilder,
      $$UnlockedAchievementsTableUpdateCompanionBuilder,
      (
        UnlockedAchievementRow,
        BaseReferences<
          _$RoavvyDatabase,
          $UnlockedAchievementsTable,
          UnlockedAchievementRow
        >,
      ),
      UnlockedAchievementRow,
      PrefetchHooks Function()
    >;
typedef $$ShareTokensTableCreateCompanionBuilder =
    ShareTokensCompanion Function({Value<int> id, required String token});
typedef $$ShareTokensTableUpdateCompanionBuilder =
    ShareTokensCompanion Function({Value<int> id, Value<String> token});

class $$ShareTokensTableFilterComposer
    extends Composer<_$RoavvyDatabase, $ShareTokensTable> {
  $$ShareTokensTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get token => $composableBuilder(
    column: $table.token,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShareTokensTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $ShareTokensTable> {
  $$ShareTokensTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get token => $composableBuilder(
    column: $table.token,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShareTokensTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $ShareTokensTable> {
  $$ShareTokensTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get token =>
      $composableBuilder(column: $table.token, builder: (column) => column);
}

class $$ShareTokensTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $ShareTokensTable,
          ShareTokenRow,
          $$ShareTokensTableFilterComposer,
          $$ShareTokensTableOrderingComposer,
          $$ShareTokensTableAnnotationComposer,
          $$ShareTokensTableCreateCompanionBuilder,
          $$ShareTokensTableUpdateCompanionBuilder,
          (
            ShareTokenRow,
            BaseReferences<_$RoavvyDatabase, $ShareTokensTable, ShareTokenRow>,
          ),
          ShareTokenRow,
          PrefetchHooks Function()
        > {
  $$ShareTokensTableTableManager(_$RoavvyDatabase db, $ShareTokensTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$ShareTokensTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$ShareTokensTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () =>
                  $$ShareTokensTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> token = const Value.absent(),
              }) => ShareTokensCompanion(id: id, token: token),
          createCompanionCallback:
              ({Value<int> id = const Value.absent(), required String token}) =>
                  ShareTokensCompanion.insert(id: id, token: token),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShareTokensTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $ShareTokensTable,
      ShareTokenRow,
      $$ShareTokensTableFilterComposer,
      $$ShareTokensTableOrderingComposer,
      $$ShareTokensTableAnnotationComposer,
      $$ShareTokensTableCreateCompanionBuilder,
      $$ShareTokensTableUpdateCompanionBuilder,
      (
        ShareTokenRow,
        BaseReferences<_$RoavvyDatabase, $ShareTokensTable, ShareTokenRow>,
      ),
      ShareTokenRow,
      PrefetchHooks Function()
    >;
typedef $$RegionVisitsTableCreateCompanionBuilder =
    RegionVisitsCompanion Function({
      required String tripId,
      required String regionCode,
      required String countryCode,
      required DateTime firstSeen,
      required DateTime lastSeen,
      Value<int> photoCount,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$RegionVisitsTableUpdateCompanionBuilder =
    RegionVisitsCompanion Function({
      Value<String> tripId,
      Value<String> regionCode,
      Value<String> countryCode,
      Value<DateTime> firstSeen,
      Value<DateTime> lastSeen,
      Value<int> photoCount,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$RegionVisitsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $RegionVisitsTable> {
  $$RegionVisitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RegionVisitsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $RegionVisitsTable> {
  $$RegionVisitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RegionVisitsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $RegionVisitsTable> {
  $$RegionVisitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get tripId =>
      $composableBuilder(column: $table.tripId, builder: (column) => column);

  GeneratedColumn<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get firstSeen =>
      $composableBuilder(column: $table.firstSeen, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSeen =>
      $composableBuilder(column: $table.lastSeen, builder: (column) => column);

  GeneratedColumn<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$RegionVisitsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $RegionVisitsTable,
          RegionVisitRow,
          $$RegionVisitsTableFilterComposer,
          $$RegionVisitsTableOrderingComposer,
          $$RegionVisitsTableAnnotationComposer,
          $$RegionVisitsTableCreateCompanionBuilder,
          $$RegionVisitsTableUpdateCompanionBuilder,
          (
            RegionVisitRow,
            BaseReferences<
              _$RoavvyDatabase,
              $RegionVisitsTable,
              RegionVisitRow
            >,
          ),
          RegionVisitRow,
          PrefetchHooks Function()
        > {
  $$RegionVisitsTableTableManager(_$RoavvyDatabase db, $RegionVisitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$RegionVisitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$RegionVisitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () =>
                  $$RegionVisitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> tripId = const Value.absent(),
                Value<String> regionCode = const Value.absent(),
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> firstSeen = const Value.absent(),
                Value<DateTime> lastSeen = const Value.absent(),
                Value<int> photoCount = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RegionVisitsCompanion(
                tripId: tripId,
                regionCode: regionCode,
                countryCode: countryCode,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                photoCount: photoCount,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String tripId,
                required String regionCode,
                required String countryCode,
                required DateTime firstSeen,
                required DateTime lastSeen,
                Value<int> photoCount = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RegionVisitsCompanion.insert(
                tripId: tripId,
                regionCode: regionCode,
                countryCode: countryCode,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                photoCount: photoCount,
                isDirty: isDirty,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RegionVisitsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $RegionVisitsTable,
      RegionVisitRow,
      $$RegionVisitsTableFilterComposer,
      $$RegionVisitsTableOrderingComposer,
      $$RegionVisitsTableAnnotationComposer,
      $$RegionVisitsTableCreateCompanionBuilder,
      $$RegionVisitsTableUpdateCompanionBuilder,
      (
        RegionVisitRow,
        BaseReferences<_$RoavvyDatabase, $RegionVisitsTable, RegionVisitRow>,
      ),
      RegionVisitRow,
      PrefetchHooks Function()
    >;
typedef $$PhotoDateRecordsTableCreateCompanionBuilder =
    PhotoDateRecordsCompanion Function({
      required String countryCode,
      required DateTime capturedAt,
      Value<String?> regionCode,
      Value<String?> assetId,
      Value<int> rowid,
    });
typedef $$PhotoDateRecordsTableUpdateCompanionBuilder =
    PhotoDateRecordsCompanion Function({
      Value<String> countryCode,
      Value<DateTime> capturedAt,
      Value<String?> regionCode,
      Value<String?> assetId,
      Value<int> rowid,
    });

class $$PhotoDateRecordsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $PhotoDateRecordsTable> {
  $$PhotoDateRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PhotoDateRecordsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $PhotoDateRecordsTable> {
  $$PhotoDateRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PhotoDateRecordsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $PhotoDateRecordsTable> {
  $$PhotoDateRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get regionCode => $composableBuilder(
    column: $table.regionCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get assetId =>
      $composableBuilder(column: $table.assetId, builder: (column) => column);
}

class $$PhotoDateRecordsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $PhotoDateRecordsTable,
          PhotoDateRow,
          $$PhotoDateRecordsTableFilterComposer,
          $$PhotoDateRecordsTableOrderingComposer,
          $$PhotoDateRecordsTableAnnotationComposer,
          $$PhotoDateRecordsTableCreateCompanionBuilder,
          $$PhotoDateRecordsTableUpdateCompanionBuilder,
          (
            PhotoDateRow,
            BaseReferences<
              _$RoavvyDatabase,
              $PhotoDateRecordsTable,
              PhotoDateRow
            >,
          ),
          PhotoDateRow,
          PrefetchHooks Function()
        > {
  $$PhotoDateRecordsTableTableManager(
    _$RoavvyDatabase db,
    $PhotoDateRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () =>
                  $$PhotoDateRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$PhotoDateRecordsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$PhotoDateRecordsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> capturedAt = const Value.absent(),
                Value<String?> regionCode = const Value.absent(),
                Value<String?> assetId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoDateRecordsCompanion(
                countryCode: countryCode,
                capturedAt: capturedAt,
                regionCode: regionCode,
                assetId: assetId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String countryCode,
                required DateTime capturedAt,
                Value<String?> regionCode = const Value.absent(),
                Value<String?> assetId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoDateRecordsCompanion.insert(
                countryCode: countryCode,
                capturedAt: capturedAt,
                regionCode: regionCode,
                assetId: assetId,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PhotoDateRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $PhotoDateRecordsTable,
      PhotoDateRow,
      $$PhotoDateRecordsTableFilterComposer,
      $$PhotoDateRecordsTableOrderingComposer,
      $$PhotoDateRecordsTableAnnotationComposer,
      $$PhotoDateRecordsTableCreateCompanionBuilder,
      $$PhotoDateRecordsTableUpdateCompanionBuilder,
      (
        PhotoDateRow,
        BaseReferences<_$RoavvyDatabase, $PhotoDateRecordsTable, PhotoDateRow>,
      ),
      PhotoDateRow,
      PrefetchHooks Function()
    >;
typedef $$TripsTableCreateCompanionBuilder =
    TripsCompanion Function({
      required String id,
      required String countryCode,
      required DateTime startedOn,
      required DateTime endedOn,
      required int photoCount,
      Value<int> isManual,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<double?> firstLat,
      Value<double?> firstLng,
      Value<double?> lastLat,
      Value<double?> lastLng,
      Value<int> rowid,
    });
typedef $$TripsTableUpdateCompanionBuilder =
    TripsCompanion Function({
      Value<String> id,
      Value<String> countryCode,
      Value<DateTime> startedOn,
      Value<DateTime> endedOn,
      Value<int> photoCount,
      Value<int> isManual,
      Value<int> isDirty,
      Value<String?> syncedAt,
      Value<double?> firstLat,
      Value<double?> firstLng,
      Value<double?> lastLat,
      Value<double?> lastLng,
      Value<int> rowid,
    });

class $$TripsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $TripsTable> {
  $$TripsTableFilterComposer({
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

  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startedOn => $composableBuilder(
    column: $table.startedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get endedOn => $composableBuilder(
    column: $table.endedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isManual => $composableBuilder(
    column: $table.isManual,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get firstLat => $composableBuilder(
    column: $table.firstLat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get firstLng => $composableBuilder(
    column: $table.firstLng,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastLat => $composableBuilder(
    column: $table.lastLat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lastLng => $composableBuilder(
    column: $table.lastLng,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TripsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $TripsTable> {
  $$TripsTableOrderingComposer({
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

  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startedOn => $composableBuilder(
    column: $table.startedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get endedOn => $composableBuilder(
    column: $table.endedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isManual => $composableBuilder(
    column: $table.isManual,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isDirty => $composableBuilder(
    column: $table.isDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get firstLat => $composableBuilder(
    column: $table.firstLat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get firstLng => $composableBuilder(
    column: $table.firstLng,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastLat => $composableBuilder(
    column: $table.lastLat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lastLng => $composableBuilder(
    column: $table.lastLng,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TripsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $TripsTable> {
  $$TripsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get startedOn =>
      $composableBuilder(column: $table.startedOn, builder: (column) => column);

  GeneratedColumn<DateTime> get endedOn =>
      $composableBuilder(column: $table.endedOn, builder: (column) => column);

  GeneratedColumn<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isManual =>
      $composableBuilder(column: $table.isManual, builder: (column) => column);

  GeneratedColumn<int> get isDirty =>
      $composableBuilder(column: $table.isDirty, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);

  GeneratedColumn<double> get firstLat =>
      $composableBuilder(column: $table.firstLat, builder: (column) => column);

  GeneratedColumn<double> get firstLng =>
      $composableBuilder(column: $table.firstLng, builder: (column) => column);

  GeneratedColumn<double> get lastLat =>
      $composableBuilder(column: $table.lastLat, builder: (column) => column);

  GeneratedColumn<double> get lastLng =>
      $composableBuilder(column: $table.lastLng, builder: (column) => column);
}

class $$TripsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $TripsTable,
          TripRow,
          $$TripsTableFilterComposer,
          $$TripsTableOrderingComposer,
          $$TripsTableAnnotationComposer,
          $$TripsTableCreateCompanionBuilder,
          $$TripsTableUpdateCompanionBuilder,
          (TripRow, BaseReferences<_$RoavvyDatabase, $TripsTable, TripRow>),
          TripRow,
          PrefetchHooks Function()
        > {
  $$TripsTableTableManager(_$RoavvyDatabase db, $TripsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$TripsTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$TripsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () => $$TripsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> countryCode = const Value.absent(),
                Value<DateTime> startedOn = const Value.absent(),
                Value<DateTime> endedOn = const Value.absent(),
                Value<int> photoCount = const Value.absent(),
                Value<int> isManual = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<double?> firstLat = const Value.absent(),
                Value<double?> firstLng = const Value.absent(),
                Value<double?> lastLat = const Value.absent(),
                Value<double?> lastLng = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TripsCompanion(
                id: id,
                countryCode: countryCode,
                startedOn: startedOn,
                endedOn: endedOn,
                photoCount: photoCount,
                isManual: isManual,
                isDirty: isDirty,
                syncedAt: syncedAt,
                firstLat: firstLat,
                firstLng: firstLng,
                lastLat: lastLat,
                lastLng: lastLng,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String countryCode,
                required DateTime startedOn,
                required DateTime endedOn,
                required int photoCount,
                Value<int> isManual = const Value.absent(),
                Value<int> isDirty = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<double?> firstLat = const Value.absent(),
                Value<double?> firstLng = const Value.absent(),
                Value<double?> lastLat = const Value.absent(),
                Value<double?> lastLng = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TripsCompanion.insert(
                id: id,
                countryCode: countryCode,
                startedOn: startedOn,
                endedOn: endedOn,
                photoCount: photoCount,
                isManual: isManual,
                isDirty: isDirty,
                syncedAt: syncedAt,
                firstLat: firstLat,
                firstLng: firstLng,
                lastLat: lastLat,
                lastLng: lastLng,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TripsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $TripsTable,
      TripRow,
      $$TripsTableFilterComposer,
      $$TripsTableOrderingComposer,
      $$TripsTableAnnotationComposer,
      $$TripsTableCreateCompanionBuilder,
      $$TripsTableUpdateCompanionBuilder,
      (TripRow, BaseReferences<_$RoavvyDatabase, $TripsTable, TripRow>),
      TripRow,
      PrefetchHooks Function()
    >;
typedef $$XpEventsTableCreateCompanionBuilder =
    XpEventsCompanion Function({
      required String id,
      required String reason,
      required int amount,
      required DateTime awardedAt,
      Value<int> rowid,
    });
typedef $$XpEventsTableUpdateCompanionBuilder =
    XpEventsCompanion Function({
      Value<String> id,
      Value<String> reason,
      Value<int> amount,
      Value<DateTime> awardedAt,
      Value<int> rowid,
    });

class $$XpEventsTableFilterComposer
    extends Composer<_$RoavvyDatabase, $XpEventsTable> {
  $$XpEventsTableFilterComposer({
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

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get awardedAt => $composableBuilder(
    column: $table.awardedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$XpEventsTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $XpEventsTable> {
  $$XpEventsTableOrderingComposer({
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

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get awardedAt => $composableBuilder(
    column: $table.awardedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$XpEventsTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $XpEventsTable> {
  $$XpEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<int> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<DateTime> get awardedAt =>
      $composableBuilder(column: $table.awardedAt, builder: (column) => column);
}

class $$XpEventsTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $XpEventsTable,
          XpEventRow,
          $$XpEventsTableFilterComposer,
          $$XpEventsTableOrderingComposer,
          $$XpEventsTableAnnotationComposer,
          $$XpEventsTableCreateCompanionBuilder,
          $$XpEventsTableUpdateCompanionBuilder,
          (
            XpEventRow,
            BaseReferences<_$RoavvyDatabase, $XpEventsTable, XpEventRow>,
          ),
          XpEventRow,
          PrefetchHooks Function()
        > {
  $$XpEventsTableTableManager(_$RoavvyDatabase db, $XpEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$XpEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$XpEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () => $$XpEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> reason = const Value.absent(),
                Value<int> amount = const Value.absent(),
                Value<DateTime> awardedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => XpEventsCompanion(
                id: id,
                reason: reason,
                amount: amount,
                awardedAt: awardedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String reason,
                required int amount,
                required DateTime awardedAt,
                Value<int> rowid = const Value.absent(),
              }) => XpEventsCompanion.insert(
                id: id,
                reason: reason,
                amount: amount,
                awardedAt: awardedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$XpEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $XpEventsTable,
      XpEventRow,
      $$XpEventsTableFilterComposer,
      $$XpEventsTableOrderingComposer,
      $$XpEventsTableAnnotationComposer,
      $$XpEventsTableCreateCompanionBuilder,
      $$XpEventsTableUpdateCompanionBuilder,
      (
        XpEventRow,
        BaseReferences<_$RoavvyDatabase, $XpEventsTable, XpEventRow>,
      ),
      XpEventRow,
      PrefetchHooks Function()
    >;
typedef $$HeroImagesTableCreateCompanionBuilder =
    HeroImagesCompanion Function({
      required String id,
      required String assetId,
      required String tripId,
      required String countryCode,
      required int capturedAt,
      Value<String?> primaryScene,
      Value<String?> secondaryScene,
      Value<String?> activity,
      Value<String?> mood,
      Value<String?> subjects,
      Value<String?> landmark,
      Value<double> labelConfidence,
      Value<double> qualityScore,
      Value<double> heroScore,
      Value<int> rank,
      Value<int> isUserSelected,
      Value<String?> thumbnailLocalPath,
      required int createdAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$HeroImagesTableUpdateCompanionBuilder =
    HeroImagesCompanion Function({
      Value<String> id,
      Value<String> assetId,
      Value<String> tripId,
      Value<String> countryCode,
      Value<int> capturedAt,
      Value<String?> primaryScene,
      Value<String?> secondaryScene,
      Value<String?> activity,
      Value<String?> mood,
      Value<String?> subjects,
      Value<String?> landmark,
      Value<double> labelConfidence,
      Value<double> qualityScore,
      Value<double> heroScore,
      Value<int> rank,
      Value<int> isUserSelected,
      Value<String?> thumbnailLocalPath,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$HeroImagesTableFilterComposer
    extends Composer<_$RoavvyDatabase, $HeroImagesTable> {
  $$HeroImagesTableFilterComposer({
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

  ColumnFilters<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get primaryScene => $composableBuilder(
    column: $table.primaryScene,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get secondaryScene => $composableBuilder(
    column: $table.secondaryScene,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get activity => $composableBuilder(
    column: $table.activity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mood => $composableBuilder(
    column: $table.mood,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subjects => $composableBuilder(
    column: $table.subjects,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get landmark => $composableBuilder(
    column: $table.landmark,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get labelConfidence => $composableBuilder(
    column: $table.labelConfidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get qualityScore => $composableBuilder(
    column: $table.qualityScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get heroScore => $composableBuilder(
    column: $table.heroScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rank => $composableBuilder(
    column: $table.rank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isUserSelected => $composableBuilder(
    column: $table.isUserSelected,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailLocalPath => $composableBuilder(
    column: $table.thumbnailLocalPath,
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
}

class $$HeroImagesTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $HeroImagesTable> {
  $$HeroImagesTableOrderingComposer({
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

  ColumnOrderings<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get primaryScene => $composableBuilder(
    column: $table.primaryScene,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get secondaryScene => $composableBuilder(
    column: $table.secondaryScene,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get activity => $composableBuilder(
    column: $table.activity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mood => $composableBuilder(
    column: $table.mood,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subjects => $composableBuilder(
    column: $table.subjects,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get landmark => $composableBuilder(
    column: $table.landmark,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get labelConfidence => $composableBuilder(
    column: $table.labelConfidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get qualityScore => $composableBuilder(
    column: $table.qualityScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get heroScore => $composableBuilder(
    column: $table.heroScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rank => $composableBuilder(
    column: $table.rank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isUserSelected => $composableBuilder(
    column: $table.isUserSelected,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailLocalPath => $composableBuilder(
    column: $table.thumbnailLocalPath,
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

class $$HeroImagesTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $HeroImagesTable> {
  $$HeroImagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get assetId =>
      $composableBuilder(column: $table.assetId, builder: (column) => column);

  GeneratedColumn<String> get tripId =>
      $composableBuilder(column: $table.tripId, builder: (column) => column);

  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get primaryScene => $composableBuilder(
    column: $table.primaryScene,
    builder: (column) => column,
  );

  GeneratedColumn<String> get secondaryScene => $composableBuilder(
    column: $table.secondaryScene,
    builder: (column) => column,
  );

  GeneratedColumn<String> get activity =>
      $composableBuilder(column: $table.activity, builder: (column) => column);

  GeneratedColumn<String> get mood =>
      $composableBuilder(column: $table.mood, builder: (column) => column);

  GeneratedColumn<String> get subjects =>
      $composableBuilder(column: $table.subjects, builder: (column) => column);

  GeneratedColumn<String> get landmark =>
      $composableBuilder(column: $table.landmark, builder: (column) => column);

  GeneratedColumn<double> get labelConfidence => $composableBuilder(
    column: $table.labelConfidence,
    builder: (column) => column,
  );

  GeneratedColumn<double> get qualityScore => $composableBuilder(
    column: $table.qualityScore,
    builder: (column) => column,
  );

  GeneratedColumn<double> get heroScore =>
      $composableBuilder(column: $table.heroScore, builder: (column) => column);

  GeneratedColumn<int> get rank =>
      $composableBuilder(column: $table.rank, builder: (column) => column);

  GeneratedColumn<int> get isUserSelected => $composableBuilder(
    column: $table.isUserSelected,
    builder: (column) => column,
  );

  GeneratedColumn<String> get thumbnailLocalPath => $composableBuilder(
    column: $table.thumbnailLocalPath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$HeroImagesTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $HeroImagesTable,
          HeroImageRow,
          $$HeroImagesTableFilterComposer,
          $$HeroImagesTableOrderingComposer,
          $$HeroImagesTableAnnotationComposer,
          $$HeroImagesTableCreateCompanionBuilder,
          $$HeroImagesTableUpdateCompanionBuilder,
          (
            HeroImageRow,
            BaseReferences<_$RoavvyDatabase, $HeroImagesTable, HeroImageRow>,
          ),
          HeroImageRow,
          PrefetchHooks Function()
        > {
  $$HeroImagesTableTableManager(_$RoavvyDatabase db, $HeroImagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$HeroImagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () => $$HeroImagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () => $$HeroImagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> assetId = const Value.absent(),
                Value<String> tripId = const Value.absent(),
                Value<String> countryCode = const Value.absent(),
                Value<int> capturedAt = const Value.absent(),
                Value<String?> primaryScene = const Value.absent(),
                Value<String?> secondaryScene = const Value.absent(),
                Value<String?> activity = const Value.absent(),
                Value<String?> mood = const Value.absent(),
                Value<String?> subjects = const Value.absent(),
                Value<String?> landmark = const Value.absent(),
                Value<double> labelConfidence = const Value.absent(),
                Value<double> qualityScore = const Value.absent(),
                Value<double> heroScore = const Value.absent(),
                Value<int> rank = const Value.absent(),
                Value<int> isUserSelected = const Value.absent(),
                Value<String?> thumbnailLocalPath = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HeroImagesCompanion(
                id: id,
                assetId: assetId,
                tripId: tripId,
                countryCode: countryCode,
                capturedAt: capturedAt,
                primaryScene: primaryScene,
                secondaryScene: secondaryScene,
                activity: activity,
                mood: mood,
                subjects: subjects,
                landmark: landmark,
                labelConfidence: labelConfidence,
                qualityScore: qualityScore,
                heroScore: heroScore,
                rank: rank,
                isUserSelected: isUserSelected,
                thumbnailLocalPath: thumbnailLocalPath,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String assetId,
                required String tripId,
                required String countryCode,
                required int capturedAt,
                Value<String?> primaryScene = const Value.absent(),
                Value<String?> secondaryScene = const Value.absent(),
                Value<String?> activity = const Value.absent(),
                Value<String?> mood = const Value.absent(),
                Value<String?> subjects = const Value.absent(),
                Value<String?> landmark = const Value.absent(),
                Value<double> labelConfidence = const Value.absent(),
                Value<double> qualityScore = const Value.absent(),
                Value<double> heroScore = const Value.absent(),
                Value<int> rank = const Value.absent(),
                Value<int> isUserSelected = const Value.absent(),
                Value<String?> thumbnailLocalPath = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => HeroImagesCompanion.insert(
                id: id,
                assetId: assetId,
                tripId: tripId,
                countryCode: countryCode,
                capturedAt: capturedAt,
                primaryScene: primaryScene,
                secondaryScene: secondaryScene,
                activity: activity,
                mood: mood,
                subjects: subjects,
                landmark: landmark,
                labelConfidence: labelConfidence,
                qualityScore: qualityScore,
                heroScore: heroScore,
                rank: rank,
                isUserSelected: isUserSelected,
                thumbnailLocalPath: thumbnailLocalPath,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HeroImagesTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $HeroImagesTable,
      HeroImageRow,
      $$HeroImagesTableFilterComposer,
      $$HeroImagesTableOrderingComposer,
      $$HeroImagesTableAnnotationComposer,
      $$HeroImagesTableCreateCompanionBuilder,
      $$HeroImagesTableUpdateCompanionBuilder,
      (
        HeroImageRow,
        BaseReferences<_$RoavvyDatabase, $HeroImagesTable, HeroImageRow>,
      ),
      HeroImageRow,
      PrefetchHooks Function()
    >;
typedef $$VisitedHeritageSitesTableCreateCompanionBuilder =
    VisitedHeritageSitesCompanion Function({
      required String siteId,
      required String name,
      required String countryCode,
      required String category,
      required double latitude,
      required double longitude,
      Value<int> inscriptionYear,
      required DateTime firstSeen,
      required DateTime lastSeen,
      Value<int> photoCount,
      required String confidence,
      required double nearestDistanceKm,
      Value<int> rowid,
    });
typedef $$VisitedHeritageSitesTableUpdateCompanionBuilder =
    VisitedHeritageSitesCompanion Function({
      Value<String> siteId,
      Value<String> name,
      Value<String> countryCode,
      Value<String> category,
      Value<double> latitude,
      Value<double> longitude,
      Value<int> inscriptionYear,
      Value<DateTime> firstSeen,
      Value<DateTime> lastSeen,
      Value<int> photoCount,
      Value<String> confidence,
      Value<double> nearestDistanceKm,
      Value<int> rowid,
    });

class $$VisitedHeritageSitesTableFilterComposer
    extends Composer<_$RoavvyDatabase, $VisitedHeritageSitesTable> {
  $$VisitedHeritageSitesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get inscriptionYear => $composableBuilder(
    column: $table.inscriptionYear,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get nearestDistanceKm => $composableBuilder(
    column: $table.nearestDistanceKm,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VisitedHeritageSitesTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $VisitedHeritageSitesTable> {
  $$VisitedHeritageSitesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get inscriptionYear => $composableBuilder(
    column: $table.inscriptionYear,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firstSeen => $composableBuilder(
    column: $table.firstSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get nearestDistanceKm => $composableBuilder(
    column: $table.nearestDistanceKm,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VisitedHeritageSitesTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $VisitedHeritageSitesTable> {
  $$VisitedHeritageSitesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get siteId =>
      $composableBuilder(column: $table.siteId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get countryCode => $composableBuilder(
    column: $table.countryCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<double> get latitude =>
      $composableBuilder(column: $table.latitude, builder: (column) => column);

  GeneratedColumn<double> get longitude =>
      $composableBuilder(column: $table.longitude, builder: (column) => column);

  GeneratedColumn<int> get inscriptionYear => $composableBuilder(
    column: $table.inscriptionYear,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get firstSeen =>
      $composableBuilder(column: $table.firstSeen, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSeen =>
      $composableBuilder(column: $table.lastSeen, builder: (column) => column);

  GeneratedColumn<int> get photoCount => $composableBuilder(
    column: $table.photoCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => column,
  );

  GeneratedColumn<double> get nearestDistanceKm => $composableBuilder(
    column: $table.nearestDistanceKm,
    builder: (column) => column,
  );
}

class $$VisitedHeritageSitesTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $VisitedHeritageSitesTable,
          VisitedHeritageSiteRow,
          $$VisitedHeritageSitesTableFilterComposer,
          $$VisitedHeritageSitesTableOrderingComposer,
          $$VisitedHeritageSitesTableAnnotationComposer,
          $$VisitedHeritageSitesTableCreateCompanionBuilder,
          $$VisitedHeritageSitesTableUpdateCompanionBuilder,
          (
            VisitedHeritageSiteRow,
            BaseReferences<
              _$RoavvyDatabase,
              $VisitedHeritageSitesTable,
              VisitedHeritageSiteRow
            >,
          ),
          VisitedHeritageSiteRow,
          PrefetchHooks Function()
        > {
  $$VisitedHeritageSitesTableTableManager(
    _$RoavvyDatabase db,
    $VisitedHeritageSitesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$VisitedHeritageSitesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$VisitedHeritageSitesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$VisitedHeritageSitesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> siteId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> countryCode = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<double> latitude = const Value.absent(),
                Value<double> longitude = const Value.absent(),
                Value<int> inscriptionYear = const Value.absent(),
                Value<DateTime> firstSeen = const Value.absent(),
                Value<DateTime> lastSeen = const Value.absent(),
                Value<int> photoCount = const Value.absent(),
                Value<String> confidence = const Value.absent(),
                Value<double> nearestDistanceKm = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VisitedHeritageSitesCompanion(
                siteId: siteId,
                name: name,
                countryCode: countryCode,
                category: category,
                latitude: latitude,
                longitude: longitude,
                inscriptionYear: inscriptionYear,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                photoCount: photoCount,
                confidence: confidence,
                nearestDistanceKm: nearestDistanceKm,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String siteId,
                required String name,
                required String countryCode,
                required String category,
                required double latitude,
                required double longitude,
                Value<int> inscriptionYear = const Value.absent(),
                required DateTime firstSeen,
                required DateTime lastSeen,
                Value<int> photoCount = const Value.absent(),
                required String confidence,
                required double nearestDistanceKm,
                Value<int> rowid = const Value.absent(),
              }) => VisitedHeritageSitesCompanion.insert(
                siteId: siteId,
                name: name,
                countryCode: countryCode,
                category: category,
                latitude: latitude,
                longitude: longitude,
                inscriptionYear: inscriptionYear,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                photoCount: photoCount,
                confidence: confidence,
                nearestDistanceKm: nearestDistanceKm,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VisitedHeritageSitesTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $VisitedHeritageSitesTable,
      VisitedHeritageSiteRow,
      $$VisitedHeritageSitesTableFilterComposer,
      $$VisitedHeritageSitesTableOrderingComposer,
      $$VisitedHeritageSitesTableAnnotationComposer,
      $$VisitedHeritageSitesTableCreateCompanionBuilder,
      $$VisitedHeritageSitesTableUpdateCompanionBuilder,
      (
        VisitedHeritageSiteRow,
        BaseReferences<
          _$RoavvyDatabase,
          $VisitedHeritageSitesTable,
          VisitedHeritageSiteRow
        >,
      ),
      VisitedHeritageSiteRow,
      PrefetchHooks Function()
    >;
typedef $$DailyChallengeProgressTableTableCreateCompanionBuilder =
    DailyChallengeProgressTableCompanion Function({
      required String date,
      required String siteId,
      Value<int> cluesRevealed,
      Value<String> guesses,
      Value<int> solved,
      Value<int?> solvedAtClue,
      Value<int> failed,
      Value<int> reveals,
      Value<int> practice,
      Value<int> rowid,
    });
typedef $$DailyChallengeProgressTableTableUpdateCompanionBuilder =
    DailyChallengeProgressTableCompanion Function({
      Value<String> date,
      Value<String> siteId,
      Value<int> cluesRevealed,
      Value<String> guesses,
      Value<int> solved,
      Value<int?> solvedAtClue,
      Value<int> failed,
      Value<int> reveals,
      Value<int> practice,
      Value<int> rowid,
    });

class $$DailyChallengeProgressTableTableFilterComposer
    extends Composer<_$RoavvyDatabase, $DailyChallengeProgressTableTable> {
  $$DailyChallengeProgressTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cluesRevealed => $composableBuilder(
    column: $table.cluesRevealed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get guesses => $composableBuilder(
    column: $table.guesses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get solved => $composableBuilder(
    column: $table.solved,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get solvedAtClue => $composableBuilder(
    column: $table.solvedAtClue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reveals => $composableBuilder(
    column: $table.reveals,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get practice => $composableBuilder(
    column: $table.practice,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DailyChallengeProgressTableTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $DailyChallengeProgressTableTable> {
  $$DailyChallengeProgressTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cluesRevealed => $composableBuilder(
    column: $table.cluesRevealed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get guesses => $composableBuilder(
    column: $table.guesses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get solved => $composableBuilder(
    column: $table.solved,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get solvedAtClue => $composableBuilder(
    column: $table.solvedAtClue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reveals => $composableBuilder(
    column: $table.reveals,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get practice => $composableBuilder(
    column: $table.practice,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DailyChallengeProgressTableTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $DailyChallengeProgressTableTable> {
  $$DailyChallengeProgressTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get siteId =>
      $composableBuilder(column: $table.siteId, builder: (column) => column);

  GeneratedColumn<int> get cluesRevealed => $composableBuilder(
    column: $table.cluesRevealed,
    builder: (column) => column,
  );

  GeneratedColumn<String> get guesses =>
      $composableBuilder(column: $table.guesses, builder: (column) => column);

  GeneratedColumn<int> get solved =>
      $composableBuilder(column: $table.solved, builder: (column) => column);

  GeneratedColumn<int> get solvedAtClue => $composableBuilder(
    column: $table.solvedAtClue,
    builder: (column) => column,
  );

  GeneratedColumn<int> get failed =>
      $composableBuilder(column: $table.failed, builder: (column) => column);

  GeneratedColumn<int> get reveals =>
      $composableBuilder(column: $table.reveals, builder: (column) => column);

  GeneratedColumn<int> get practice =>
      $composableBuilder(column: $table.practice, builder: (column) => column);
}

class $$DailyChallengeProgressTableTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $DailyChallengeProgressTableTable,
          DailyChallengeProgressRow,
          $$DailyChallengeProgressTableTableFilterComposer,
          $$DailyChallengeProgressTableTableOrderingComposer,
          $$DailyChallengeProgressTableTableAnnotationComposer,
          $$DailyChallengeProgressTableTableCreateCompanionBuilder,
          $$DailyChallengeProgressTableTableUpdateCompanionBuilder,
          (
            DailyChallengeProgressRow,
            BaseReferences<
              _$RoavvyDatabase,
              $DailyChallengeProgressTableTable,
              DailyChallengeProgressRow
            >,
          ),
          DailyChallengeProgressRow,
          PrefetchHooks Function()
        > {
  $$DailyChallengeProgressTableTableTableManager(
    _$RoavvyDatabase db,
    $DailyChallengeProgressTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$DailyChallengeProgressTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$DailyChallengeProgressTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$DailyChallengeProgressTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> date = const Value.absent(),
                Value<String> siteId = const Value.absent(),
                Value<int> cluesRevealed = const Value.absent(),
                Value<String> guesses = const Value.absent(),
                Value<int> solved = const Value.absent(),
                Value<int?> solvedAtClue = const Value.absent(),
                Value<int> failed = const Value.absent(),
                Value<int> reveals = const Value.absent(),
                Value<int> practice = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DailyChallengeProgressTableCompanion(
                date: date,
                siteId: siteId,
                cluesRevealed: cluesRevealed,
                guesses: guesses,
                solved: solved,
                solvedAtClue: solvedAtClue,
                failed: failed,
                reveals: reveals,
                practice: practice,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String date,
                required String siteId,
                Value<int> cluesRevealed = const Value.absent(),
                Value<String> guesses = const Value.absent(),
                Value<int> solved = const Value.absent(),
                Value<int?> solvedAtClue = const Value.absent(),
                Value<int> failed = const Value.absent(),
                Value<int> reveals = const Value.absent(),
                Value<int> practice = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DailyChallengeProgressTableCompanion.insert(
                date: date,
                siteId: siteId,
                cluesRevealed: cluesRevealed,
                guesses: guesses,
                solved: solved,
                solvedAtClue: solvedAtClue,
                failed: failed,
                reveals: reveals,
                practice: practice,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DailyChallengeProgressTableTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $DailyChallengeProgressTableTable,
      DailyChallengeProgressRow,
      $$DailyChallengeProgressTableTableFilterComposer,
      $$DailyChallengeProgressTableTableOrderingComposer,
      $$DailyChallengeProgressTableTableAnnotationComposer,
      $$DailyChallengeProgressTableTableCreateCompanionBuilder,
      $$DailyChallengeProgressTableTableUpdateCompanionBuilder,
      (
        DailyChallengeProgressRow,
        BaseReferences<
          _$RoavvyDatabase,
          $DailyChallengeProgressTableTable,
          DailyChallengeProgressRow
        >,
      ),
      DailyChallengeProgressRow,
      PrefetchHooks Function()
    >;
typedef $$ChallengeStatsTableTableCreateCompanionBuilder =
    ChallengeStatsTableCompanion Function({
      required String date,
      required String siteId,
      Value<int> solved,
      Value<int> guessesUsed,
      Value<int> cluesUsed,
      Value<int> durationSecs,
      Value<int> practice,
      Value<int> rowid,
    });
typedef $$ChallengeStatsTableTableUpdateCompanionBuilder =
    ChallengeStatsTableCompanion Function({
      Value<String> date,
      Value<String> siteId,
      Value<int> solved,
      Value<int> guessesUsed,
      Value<int> cluesUsed,
      Value<int> durationSecs,
      Value<int> practice,
      Value<int> rowid,
    });

class $$ChallengeStatsTableTableFilterComposer
    extends Composer<_$RoavvyDatabase, $ChallengeStatsTableTable> {
  $$ChallengeStatsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get solved => $composableBuilder(
    column: $table.solved,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get guessesUsed => $composableBuilder(
    column: $table.guessesUsed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cluesUsed => $composableBuilder(
    column: $table.cluesUsed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSecs => $composableBuilder(
    column: $table.durationSecs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get practice => $composableBuilder(
    column: $table.practice,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChallengeStatsTableTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $ChallengeStatsTableTable> {
  $$ChallengeStatsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get siteId => $composableBuilder(
    column: $table.siteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get solved => $composableBuilder(
    column: $table.solved,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get guessesUsed => $composableBuilder(
    column: $table.guessesUsed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cluesUsed => $composableBuilder(
    column: $table.cluesUsed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSecs => $composableBuilder(
    column: $table.durationSecs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get practice => $composableBuilder(
    column: $table.practice,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChallengeStatsTableTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $ChallengeStatsTableTable> {
  $$ChallengeStatsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get siteId =>
      $composableBuilder(column: $table.siteId, builder: (column) => column);

  GeneratedColumn<int> get solved =>
      $composableBuilder(column: $table.solved, builder: (column) => column);

  GeneratedColumn<int> get guessesUsed => $composableBuilder(
    column: $table.guessesUsed,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cluesUsed =>
      $composableBuilder(column: $table.cluesUsed, builder: (column) => column);

  GeneratedColumn<int> get durationSecs => $composableBuilder(
    column: $table.durationSecs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get practice =>
      $composableBuilder(column: $table.practice, builder: (column) => column);
}

class $$ChallengeStatsTableTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $ChallengeStatsTableTable,
          ChallengeStatsRow,
          $$ChallengeStatsTableTableFilterComposer,
          $$ChallengeStatsTableTableOrderingComposer,
          $$ChallengeStatsTableTableAnnotationComposer,
          $$ChallengeStatsTableTableCreateCompanionBuilder,
          $$ChallengeStatsTableTableUpdateCompanionBuilder,
          (
            ChallengeStatsRow,
            BaseReferences<
              _$RoavvyDatabase,
              $ChallengeStatsTableTable,
              ChallengeStatsRow
            >,
          ),
          ChallengeStatsRow,
          PrefetchHooks Function()
        > {
  $$ChallengeStatsTableTableTableManager(
    _$RoavvyDatabase db,
    $ChallengeStatsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$ChallengeStatsTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer:
              () => $$ChallengeStatsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer:
              () => $$ChallengeStatsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> date = const Value.absent(),
                Value<String> siteId = const Value.absent(),
                Value<int> solved = const Value.absent(),
                Value<int> guessesUsed = const Value.absent(),
                Value<int> cluesUsed = const Value.absent(),
                Value<int> durationSecs = const Value.absent(),
                Value<int> practice = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChallengeStatsTableCompanion(
                date: date,
                siteId: siteId,
                solved: solved,
                guessesUsed: guessesUsed,
                cluesUsed: cluesUsed,
                durationSecs: durationSecs,
                practice: practice,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String date,
                required String siteId,
                Value<int> solved = const Value.absent(),
                Value<int> guessesUsed = const Value.absent(),
                Value<int> cluesUsed = const Value.absent(),
                Value<int> durationSecs = const Value.absent(),
                Value<int> practice = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChallengeStatsTableCompanion.insert(
                date: date,
                siteId: siteId,
                solved: solved,
                guessesUsed: guessesUsed,
                cluesUsed: cluesUsed,
                durationSecs: durationSecs,
                practice: practice,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChallengeStatsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $ChallengeStatsTableTable,
      ChallengeStatsRow,
      $$ChallengeStatsTableTableFilterComposer,
      $$ChallengeStatsTableTableOrderingComposer,
      $$ChallengeStatsTableTableAnnotationComposer,
      $$ChallengeStatsTableTableCreateCompanionBuilder,
      $$ChallengeStatsTableTableUpdateCompanionBuilder,
      (
        ChallengeStatsRow,
        BaseReferences<
          _$RoavvyDatabase,
          $ChallengeStatsTableTable,
          ChallengeStatsRow
        >,
      ),
      ChallengeStatsRow,
      PrefetchHooks Function()
    >;
typedef $$PhotoGpsCacheTableCreateCompanionBuilder =
    PhotoGpsCacheCompanion Function({
      required String assetId,
      required double lat,
      required double lng,
      Value<int> rowid,
    });
typedef $$PhotoGpsCacheTableUpdateCompanionBuilder =
    PhotoGpsCacheCompanion Function({
      Value<String> assetId,
      Value<double> lat,
      Value<double> lng,
      Value<int> rowid,
    });

class $$PhotoGpsCacheTableFilterComposer
    extends Composer<_$RoavvyDatabase, $PhotoGpsCacheTable> {
  $$PhotoGpsCacheTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PhotoGpsCacheTableOrderingComposer
    extends Composer<_$RoavvyDatabase, $PhotoGpsCacheTable> {
  $$PhotoGpsCacheTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get assetId => $composableBuilder(
    column: $table.assetId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PhotoGpsCacheTableAnnotationComposer
    extends Composer<_$RoavvyDatabase, $PhotoGpsCacheTable> {
  $$PhotoGpsCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get assetId =>
      $composableBuilder(column: $table.assetId, builder: (column) => column);

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => column);
}

class $$PhotoGpsCacheTableTableManager
    extends
        RootTableManager<
          _$RoavvyDatabase,
          $PhotoGpsCacheTable,
          PhotoGpsCacheRow,
          $$PhotoGpsCacheTableFilterComposer,
          $$PhotoGpsCacheTableOrderingComposer,
          $$PhotoGpsCacheTableAnnotationComposer,
          $$PhotoGpsCacheTableCreateCompanionBuilder,
          $$PhotoGpsCacheTableUpdateCompanionBuilder,
          (
            PhotoGpsCacheRow,
            BaseReferences<
              _$RoavvyDatabase,
              $PhotoGpsCacheTable,
              PhotoGpsCacheRow
            >,
          ),
          PhotoGpsCacheRow,
          PrefetchHooks Function()
        > {
  $$PhotoGpsCacheTableTableManager(
    _$RoavvyDatabase db,
    $PhotoGpsCacheTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer:
              () => $$PhotoGpsCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer:
              () =>
                  $$PhotoGpsCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer:
              () => $$PhotoGpsCacheTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> assetId = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lng = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoGpsCacheCompanion(
                assetId: assetId,
                lat: lat,
                lng: lng,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String assetId,
                required double lat,
                required double lng,
                Value<int> rowid = const Value.absent(),
              }) => PhotoGpsCacheCompanion.insert(
                assetId: assetId,
                lat: lat,
                lng: lng,
                rowid: rowid,
              ),
          withReferenceMapper:
              (p0) =>
                  p0
                      .map(
                        (e) => (
                          e.readTable(table),
                          BaseReferences(db, table, e),
                        ),
                      )
                      .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PhotoGpsCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$RoavvyDatabase,
      $PhotoGpsCacheTable,
      PhotoGpsCacheRow,
      $$PhotoGpsCacheTableFilterComposer,
      $$PhotoGpsCacheTableOrderingComposer,
      $$PhotoGpsCacheTableAnnotationComposer,
      $$PhotoGpsCacheTableCreateCompanionBuilder,
      $$PhotoGpsCacheTableUpdateCompanionBuilder,
      (
        PhotoGpsCacheRow,
        BaseReferences<_$RoavvyDatabase, $PhotoGpsCacheTable, PhotoGpsCacheRow>,
      ),
      PhotoGpsCacheRow,
      PrefetchHooks Function()
    >;

class $RoavvyDatabaseManager {
  final _$RoavvyDatabase _db;
  $RoavvyDatabaseManager(this._db);
  $$ScanMetadataTableTableManager get scanMetadata =>
      $$ScanMetadataTableTableManager(_db, _db.scanMetadata);
  $$InferredCountryVisitsTableTableManager get inferredCountryVisits =>
      $$InferredCountryVisitsTableTableManager(_db, _db.inferredCountryVisits);
  $$UserAddedCountriesTableTableManager get userAddedCountries =>
      $$UserAddedCountriesTableTableManager(_db, _db.userAddedCountries);
  $$UserRemovedCountriesTableTableManager get userRemovedCountries =>
      $$UserRemovedCountriesTableTableManager(_db, _db.userRemovedCountries);
  $$UnlockedAchievementsTableTableManager get unlockedAchievements =>
      $$UnlockedAchievementsTableTableManager(_db, _db.unlockedAchievements);
  $$ShareTokensTableTableManager get shareTokens =>
      $$ShareTokensTableTableManager(_db, _db.shareTokens);
  $$RegionVisitsTableTableManager get regionVisits =>
      $$RegionVisitsTableTableManager(_db, _db.regionVisits);
  $$PhotoDateRecordsTableTableManager get photoDateRecords =>
      $$PhotoDateRecordsTableTableManager(_db, _db.photoDateRecords);
  $$TripsTableTableManager get trips =>
      $$TripsTableTableManager(_db, _db.trips);
  $$XpEventsTableTableManager get xpEvents =>
      $$XpEventsTableTableManager(_db, _db.xpEvents);
  $$HeroImagesTableTableManager get heroImages =>
      $$HeroImagesTableTableManager(_db, _db.heroImages);
  $$VisitedHeritageSitesTableTableManager get visitedHeritageSites =>
      $$VisitedHeritageSitesTableTableManager(_db, _db.visitedHeritageSites);
  $$DailyChallengeProgressTableTableTableManager
  get dailyChallengeProgressTable =>
      $$DailyChallengeProgressTableTableTableManager(
        _db,
        _db.dailyChallengeProgressTable,
      );
  $$ChallengeStatsTableTableTableManager get challengeStatsTable =>
      $$ChallengeStatsTableTableTableManager(_db, _db.challengeStatsTable);
  $$PhotoGpsCacheTableTableManager get photoGpsCache =>
      $$PhotoGpsCacheTableTableManager(_db, _db.photoGpsCache);
}
