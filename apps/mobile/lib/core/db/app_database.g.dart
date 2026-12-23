// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $BundlesTable extends Bundles with TableInfo<$BundlesTable, StoredBundle> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BundlesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _noteCodeMeta = const VerificationMeta('noteCode');
  @override
  late final GeneratedColumn<String> noteCode = GeneratedColumn<String>(
    'note_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _releaseMeta = const VerificationMeta('release');
  @override
  late final GeneratedColumn<String> release = GeneratedColumn<String>(
    'release',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _etagMeta = const VerificationMeta('etag');
  @override
  late final GeneratedColumn<String> etag = GeneratedColumn<String>(
    'etag',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _downloadedAtMeta = const VerificationMeta('downloadedAt');
  @override
  late final GeneratedColumn<DateTime> downloadedAt = GeneratedColumn<DateTime>(
    'downloaded_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [noteCode, release, etag, json, downloadedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bundles';
  @override
  VerificationContext validateIntegrity(Insertable<StoredBundle> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('note_code')) {
      context.handle(_noteCodeMeta, noteCode.isAcceptableOrUnknown(data['note_code']!, _noteCodeMeta));
    } else if (isInserting) {
      context.missing(_noteCodeMeta);
    }
    if (data.containsKey('release')) {
      context.handle(_releaseMeta, release.isAcceptableOrUnknown(data['release']!, _releaseMeta));
    } else if (isInserting) {
      context.missing(_releaseMeta);
    }
    if (data.containsKey('etag')) {
      context.handle(_etagMeta, etag.isAcceptableOrUnknown(data['etag']!, _etagMeta));
    }
    if (data.containsKey('json')) {
      context.handle(_jsonMeta, json.isAcceptableOrUnknown(data['json']!, _jsonMeta));
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('downloaded_at')) {
      context.handle(_downloadedAtMeta, downloadedAt.isAcceptableOrUnknown(data['downloaded_at']!, _downloadedAtMeta));
    } else if (isInserting) {
      context.missing(_downloadedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {noteCode};
  @override
  StoredBundle map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredBundle(
      noteCode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note_code'])!,
      release: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}release'])!,
      etag: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}etag']),
      json: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}json'])!,
      downloadedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}downloaded_at'])!,
    );
  }

  @override
  $BundlesTable createAlias(String alias) {
    return $BundlesTable(attachedDatabase, alias);
  }
}

class StoredBundle extends DataClass implements Insertable<StoredBundle> {
  final String noteCode;
  final String release;

  /// The `ETag` course-service sent with [json]; null when it sent none (then the next open downloads again).
  final String? etag;

  /// The bundle exactly as served.
  final String json;
  final DateTime downloadedAt;
  const StoredBundle({
    required this.noteCode,
    required this.release,
    this.etag,
    required this.json,
    required this.downloadedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['note_code'] = Variable<String>(noteCode);
    map['release'] = Variable<String>(release);
    if (!nullToAbsent || etag != null) {
      map['etag'] = Variable<String>(etag);
    }
    map['json'] = Variable<String>(json);
    map['downloaded_at'] = Variable<DateTime>(downloadedAt);
    return map;
  }

  BundlesCompanion toCompanion(bool nullToAbsent) {
    return BundlesCompanion(
      noteCode: Value(noteCode),
      release: Value(release),
      etag: etag == null && nullToAbsent ? const Value.absent() : Value(etag),
      json: Value(json),
      downloadedAt: Value(downloadedAt),
    );
  }

  factory StoredBundle.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredBundle(
      noteCode: serializer.fromJson<String>(json['noteCode']),
      release: serializer.fromJson<String>(json['release']),
      etag: serializer.fromJson<String?>(json['etag']),
      json: serializer.fromJson<String>(json['json']),
      downloadedAt: serializer.fromJson<DateTime>(json['downloadedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'noteCode': serializer.toJson<String>(noteCode),
      'release': serializer.toJson<String>(release),
      'etag': serializer.toJson<String?>(etag),
      'json': serializer.toJson<String>(json),
      'downloadedAt': serializer.toJson<DateTime>(downloadedAt),
    };
  }

  StoredBundle copyWith({
    String? noteCode,
    String? release,
    Value<String?> etag = const Value.absent(),
    String? json,
    DateTime? downloadedAt,
  }) => StoredBundle(
    noteCode: noteCode ?? this.noteCode,
    release: release ?? this.release,
    etag: etag.present ? etag.value : this.etag,
    json: json ?? this.json,
    downloadedAt: downloadedAt ?? this.downloadedAt,
  );
  StoredBundle copyWithCompanion(BundlesCompanion data) {
    return StoredBundle(
      noteCode: data.noteCode.present ? data.noteCode.value : this.noteCode,
      release: data.release.present ? data.release.value : this.release,
      etag: data.etag.present ? data.etag.value : this.etag,
      json: data.json.present ? data.json.value : this.json,
      downloadedAt: data.downloadedAt.present ? data.downloadedAt.value : this.downloadedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredBundle(')
          ..write('noteCode: $noteCode, ')
          ..write('release: $release, ')
          ..write('etag: $etag, ')
          ..write('json: $json, ')
          ..write('downloadedAt: $downloadedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(noteCode, release, etag, json, downloadedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredBundle &&
          other.noteCode == this.noteCode &&
          other.release == this.release &&
          other.etag == this.etag &&
          other.json == this.json &&
          other.downloadedAt == this.downloadedAt);
}

class BundlesCompanion extends UpdateCompanion<StoredBundle> {
  final Value<String> noteCode;
  final Value<String> release;
  final Value<String?> etag;
  final Value<String> json;
  final Value<DateTime> downloadedAt;
  final Value<int> rowid;
  const BundlesCompanion({
    this.noteCode = const Value.absent(),
    this.release = const Value.absent(),
    this.etag = const Value.absent(),
    this.json = const Value.absent(),
    this.downloadedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BundlesCompanion.insert({
    required String noteCode,
    required String release,
    this.etag = const Value.absent(),
    required String json,
    required DateTime downloadedAt,
    this.rowid = const Value.absent(),
  }) : noteCode = Value(noteCode),
       release = Value(release),
       json = Value(json),
       downloadedAt = Value(downloadedAt);
  static Insertable<StoredBundle> custom({
    Expression<String>? noteCode,
    Expression<String>? release,
    Expression<String>? etag,
    Expression<String>? json,
    Expression<DateTime>? downloadedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (noteCode != null) 'note_code': noteCode,
      if (release != null) 'release': release,
      if (etag != null) 'etag': etag,
      if (json != null) 'json': json,
      if (downloadedAt != null) 'downloaded_at': downloadedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BundlesCompanion copyWith({
    Value<String>? noteCode,
    Value<String>? release,
    Value<String?>? etag,
    Value<String>? json,
    Value<DateTime>? downloadedAt,
    Value<int>? rowid,
  }) {
    return BundlesCompanion(
      noteCode: noteCode ?? this.noteCode,
      release: release ?? this.release,
      etag: etag ?? this.etag,
      json: json ?? this.json,
      downloadedAt: downloadedAt ?? this.downloadedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (noteCode.present) {
      map['note_code'] = Variable<String>(noteCode.value);
    }
    if (release.present) {
      map['release'] = Variable<String>(release.value);
    }
    if (etag.present) {
      map['etag'] = Variable<String>(etag.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (downloadedAt.present) {
      map['downloaded_at'] = Variable<DateTime>(downloadedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BundlesCompanion(')
          ..write('noteCode: $noteCode, ')
          ..write('release: $release, ')
          ..write('etag: $etag, ')
          ..write('json: $json, ')
          ..write('downloadedAt: $downloadedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CatalogCacheTable extends CatalogCache with TableInfo<$CatalogCacheTable, CachedCatalog> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CatalogCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta('fetchedAt');
  @override
  late final GeneratedColumn<DateTime> fetchedAt = GeneratedColumn<DateTime>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, json, fetchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'catalog_cache';
  @override
  VerificationContext validateIntegrity(Insertable<CachedCatalog> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('json')) {
      context.handle(_jsonMeta, json.isAcceptableOrUnknown(data['json']!, _jsonMeta));
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('fetched_at')) {
      context.handle(_fetchedAtMeta, fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta));
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  CachedCatalog map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CachedCatalog(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      json: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}json'])!,
      fetchedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}fetched_at'])!,
    );
  }

  @override
  $CatalogCacheTable createAlias(String alias) {
    return $CatalogCacheTable(attachedDatabase, alias);
  }
}

class CachedCatalog extends DataClass implements Insertable<CachedCatalog> {
  final String key;
  final String json;
  final DateTime fetchedAt;
  const CachedCatalog({required this.key, required this.json, required this.fetchedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['json'] = Variable<String>(json);
    map['fetched_at'] = Variable<DateTime>(fetchedAt);
    return map;
  }

  CatalogCacheCompanion toCompanion(bool nullToAbsent) {
    return CatalogCacheCompanion(key: Value(key), json: Value(json), fetchedAt: Value(fetchedAt));
  }

  factory CachedCatalog.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CachedCatalog(
      key: serializer.fromJson<String>(json['key']),
      json: serializer.fromJson<String>(json['json']),
      fetchedAt: serializer.fromJson<DateTime>(json['fetchedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'json': serializer.toJson<String>(json),
      'fetchedAt': serializer.toJson<DateTime>(fetchedAt),
    };
  }

  CachedCatalog copyWith({String? key, String? json, DateTime? fetchedAt}) =>
      CachedCatalog(key: key ?? this.key, json: json ?? this.json, fetchedAt: fetchedAt ?? this.fetchedAt);
  CachedCatalog copyWithCompanion(CatalogCacheCompanion data) {
    return CachedCatalog(
      key: data.key.present ? data.key.value : this.key,
      json: data.json.present ? data.json.value : this.json,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CachedCatalog(')
          ..write('key: $key, ')
          ..write('json: $json, ')
          ..write('fetchedAt: $fetchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, json, fetchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CachedCatalog && other.key == this.key && other.json == this.json && other.fetchedAt == this.fetchedAt);
}

class CatalogCacheCompanion extends UpdateCompanion<CachedCatalog> {
  final Value<String> key;
  final Value<String> json;
  final Value<DateTime> fetchedAt;
  final Value<int> rowid;
  const CatalogCacheCompanion({
    this.key = const Value.absent(),
    this.json = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CatalogCacheCompanion.insert({
    required String key,
    required String json,
    required DateTime fetchedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       json = Value(json),
       fetchedAt = Value(fetchedAt);
  static Insertable<CachedCatalog> custom({
    Expression<String>? key,
    Expression<String>? json,
    Expression<DateTime>? fetchedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (json != null) 'json': json,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CatalogCacheCompanion copyWith({
    Value<String>? key,
    Value<String>? json,
    Value<DateTime>? fetchedAt,
    Value<int>? rowid,
  }) {
    return CatalogCacheCompanion(
      key: key ?? this.key,
      json: json ?? this.json,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CatalogCacheCompanion(')
          ..write('key: $key, ')
          ..write('json: $json, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PreferencesTable extends Preferences with TableInfo<$PreferencesTable, StoredPreference> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PreferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'preferences';
  @override
  VerificationContext validateIntegrity(Insertable<StoredPreference> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  StoredPreference map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredPreference(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $PreferencesTable createAlias(String alias) {
    return $PreferencesTable(attachedDatabase, alias);
  }
}

class StoredPreference extends DataClass implements Insertable<StoredPreference> {
  final String key;
  final String value;
  const StoredPreference({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  PreferencesCompanion toCompanion(bool nullToAbsent) {
    return PreferencesCompanion(key: Value(key), value: Value(value));
  }

  factory StoredPreference.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredPreference(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'key': serializer.toJson<String>(key), 'value': serializer.toJson<String>(value)};
  }

  StoredPreference copyWith({String? key, String? value}) =>
      StoredPreference(key: key ?? this.key, value: value ?? this.value);
  StoredPreference copyWithCompanion(PreferencesCompanion data) {
    return StoredPreference(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredPreference(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is StoredPreference && other.key == this.key && other.value == this.value);
}

class PreferencesCompanion extends UpdateCompanion<StoredPreference> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const PreferencesCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PreferencesCompanion.insert({required String key, required String value, this.rowid = const Value.absent()})
    : key = Value(key),
      value = Value(value);
  static Insertable<StoredPreference> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PreferencesCompanion copyWith({Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return PreferencesCompanion(key: key ?? this.key, value: value ?? this.value, rowid: rowid ?? this.rowid);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PreferencesCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $BundlesTable bundles = $BundlesTable(this);
  late final $CatalogCacheTable catalogCache = $CatalogCacheTable(this);
  late final $PreferencesTable preferences = $PreferencesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [bundles, catalogCache, preferences];
}

typedef $$BundlesTableCreateCompanionBuilder = BundlesCompanion Function({
  required String noteCode,
  required String release,
  Value<String?> etag,
  required String json,
  required DateTime downloadedAt,
  Value<int> rowid,
});
typedef $$BundlesTableUpdateCompanionBuilder = BundlesCompanion Function({
  Value<String> noteCode,
  Value<String> release,
  Value<String?> etag,
  Value<String> json,
  Value<DateTime> downloadedAt,
  Value<int> rowid,
});

class $$BundlesTableFilterComposer extends Composer<_$AppDatabase, $BundlesTable> {
  $$BundlesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get release =>
      $composableBuilder(column: $table.release, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get etag => $composableBuilder(column: $table.etag, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get json => $composableBuilder(column: $table.json, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get downloadedAt =>
      $composableBuilder(column: $table.downloadedAt, builder: (column) => ColumnFilters(column));
}

class $$BundlesTableOrderingComposer extends Composer<_$AppDatabase, $BundlesTable> {
  $$BundlesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get release =>
      $composableBuilder(column: $table.release, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get etag =>
      $composableBuilder(column: $table.etag, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get downloadedAt =>
      $composableBuilder(column: $table.downloadedAt, builder: (column) => ColumnOrderings(column));
}

class $$BundlesTableAnnotationComposer extends Composer<_$AppDatabase, $BundlesTable> {
  $$BundlesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get noteCode => $composableBuilder(column: $table.noteCode, builder: (column) => column);

  GeneratedColumn<String> get release => $composableBuilder(column: $table.release, builder: (column) => column);

  GeneratedColumn<String> get etag => $composableBuilder(column: $table.etag, builder: (column) => column);

  GeneratedColumn<String> get json => $composableBuilder(column: $table.json, builder: (column) => column);

  GeneratedColumn<DateTime> get downloadedAt =>
      $composableBuilder(column: $table.downloadedAt, builder: (column) => column);
}

class $$BundlesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BundlesTable,
          StoredBundle,
          $$BundlesTableFilterComposer,
          $$BundlesTableOrderingComposer,
          $$BundlesTableAnnotationComposer,
          $$BundlesTableCreateCompanionBuilder,
          $$BundlesTableUpdateCompanionBuilder,
          (StoredBundle, BaseReferences<_$AppDatabase, $BundlesTable, StoredBundle>),
          StoredBundle,
          PrefetchHooks Function()
        > {
  $$BundlesTableTableManager(_$AppDatabase db, $BundlesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$BundlesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$BundlesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$BundlesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> noteCode = const Value.absent(),
                Value<String> release = const Value.absent(),
                Value<String?> etag = const Value.absent(),
                Value<String> json = const Value.absent(),
                Value<DateTime> downloadedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BundlesCompanion(
                noteCode: noteCode,
                release: release,
                etag: etag,
                json: json,
                downloadedAt: downloadedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String noteCode,
                required String release,
                Value<String?> etag = const Value.absent(),
                required String json,
                required DateTime downloadedAt,
                Value<int> rowid = const Value.absent(),
              }) => BundlesCompanion.insert(
                noteCode: noteCode,
                release: release,
                etag: etag,
                json: json,
                downloadedAt: downloadedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BundlesTable, StoredBundle>(table),
                  BaseReferences<_$AppDatabase, $BundlesTable, StoredBundle>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BundlesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BundlesTable,
      StoredBundle,
      $$BundlesTableFilterComposer,
      $$BundlesTableOrderingComposer,
      $$BundlesTableAnnotationComposer,
      $$BundlesTableCreateCompanionBuilder,
      $$BundlesTableUpdateCompanionBuilder,
      (StoredBundle, BaseReferences<_$AppDatabase, $BundlesTable, StoredBundle>),
      StoredBundle,
      PrefetchHooks Function()
    >;
typedef $$CatalogCacheTableCreateCompanionBuilder = CatalogCacheCompanion Function({
  required String key,
  required String json,
  required DateTime fetchedAt,
  Value<int> rowid,
});
typedef $$CatalogCacheTableUpdateCompanionBuilder = CatalogCacheCompanion Function({
  Value<String> key,
  Value<String> json,
  Value<DateTime> fetchedAt,
  Value<int> rowid,
});

class $$CatalogCacheTableFilterComposer extends Composer<_$AppDatabase, $CatalogCacheTable> {
  $$CatalogCacheTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get json => $composableBuilder(column: $table.json, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnFilters(column));
}

class $$CatalogCacheTableOrderingComposer extends Composer<_$AppDatabase, $CatalogCacheTable> {
  $$CatalogCacheTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnOrderings(column));
}

class $$CatalogCacheTableAnnotationComposer extends Composer<_$AppDatabase, $CatalogCacheTable> {
  $$CatalogCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get json => $composableBuilder(column: $table.json, builder: (column) => column);

  GeneratedColumn<DateTime> get fetchedAt => $composableBuilder(column: $table.fetchedAt, builder: (column) => column);
}

class $$CatalogCacheTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CatalogCacheTable,
          CachedCatalog,
          $$CatalogCacheTableFilterComposer,
          $$CatalogCacheTableOrderingComposer,
          $$CatalogCacheTableAnnotationComposer,
          $$CatalogCacheTableCreateCompanionBuilder,
          $$CatalogCacheTableUpdateCompanionBuilder,
          (CachedCatalog, BaseReferences<_$AppDatabase, $CatalogCacheTable, CachedCatalog>),
          CachedCatalog,
          PrefetchHooks Function()
        > {
  $$CatalogCacheTableTableManager(_$AppDatabase db, $CatalogCacheTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$CatalogCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$CatalogCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$CatalogCacheTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> json = const Value.absent(),
            Value<DateTime> fetchedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => CatalogCacheCompanion(key: key, json: json, fetchedAt: fetchedAt, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String json,
            required DateTime fetchedAt,
            Value<int> rowid = const Value.absent(),
          }) => CatalogCacheCompanion.insert(key: key, json: json, fetchedAt: fetchedAt, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CatalogCacheTable, CachedCatalog>(table),
                  BaseReferences<_$AppDatabase, $CatalogCacheTable, CachedCatalog>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CatalogCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CatalogCacheTable,
      CachedCatalog,
      $$CatalogCacheTableFilterComposer,
      $$CatalogCacheTableOrderingComposer,
      $$CatalogCacheTableAnnotationComposer,
      $$CatalogCacheTableCreateCompanionBuilder,
      $$CatalogCacheTableUpdateCompanionBuilder,
      (CachedCatalog, BaseReferences<_$AppDatabase, $CatalogCacheTable, CachedCatalog>),
      CachedCatalog,
      PrefetchHooks Function()
    >;
typedef $$PreferencesTableCreateCompanionBuilder = PreferencesCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$PreferencesTableUpdateCompanionBuilder = PreferencesCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$PreferencesTableFilterComposer extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$PreferencesTableOrderingComposer extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$PreferencesTableAnnotationComposer extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value => $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$PreferencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PreferencesTable,
          StoredPreference,
          $$PreferencesTableFilterComposer,
          $$PreferencesTableOrderingComposer,
          $$PreferencesTableAnnotationComposer,
          $$PreferencesTableCreateCompanionBuilder,
          $$PreferencesTableUpdateCompanionBuilder,
          (StoredPreference, BaseReferences<_$AppDatabase, $PreferencesTable, StoredPreference>),
          StoredPreference,
          PrefetchHooks Function()
        > {
  $$PreferencesTableTableManager(_$AppDatabase db, $PreferencesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$PreferencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$PreferencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$PreferencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => PreferencesCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => PreferencesCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PreferencesTable, StoredPreference>(table),
                  BaseReferences<_$AppDatabase, $PreferencesTable, StoredPreference>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PreferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PreferencesTable,
      StoredPreference,
      $$PreferencesTableFilterComposer,
      $$PreferencesTableOrderingComposer,
      $$PreferencesTableAnnotationComposer,
      $$PreferencesTableCreateCompanionBuilder,
      $$PreferencesTableUpdateCompanionBuilder,
      (StoredPreference, BaseReferences<_$AppDatabase, $PreferencesTable, StoredPreference>),
      StoredPreference,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$BundlesTableTableManager get bundles => $$BundlesTableTableManager(_db, _db.bundles);
  $$CatalogCacheTableTableManager get catalogCache => $$CatalogCacheTableTableManager(_db, _db.catalogCache);
  $$PreferencesTableTableManager get preferences => $$PreferencesTableTableManager(_db, _db.preferences);
}
