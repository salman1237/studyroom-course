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

class $ExamSessionsTable extends ExamSessions with TableInfo<$ExamSessionsTable, StoredExam> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _attemptIdMeta = const VerificationMeta('attemptId');
  @override
  late final GeneratedColumn<String> attemptId = GeneratedColumn<String>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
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
  static const VerificationMeta _modeMeta = const VerificationMeta('mode');
  @override
  late final GeneratedColumn<String> mode = GeneratedColumn<String>(
    'mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _demoMeta = const VerificationMeta('demo');
  @override
  late final GeneratedColumn<bool> demo = GeneratedColumn<bool>(
    'demo',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("demo" IN (0, 1))'),
  );
  static const VerificationMeta _ownerUidMeta = const VerificationMeta('ownerUid');
  @override
  late final GeneratedColumn<String> ownerUid = GeneratedColumn<String>(
    'owner_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta('startedAt');
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endAtMeta = const VerificationMeta('endAt');
  @override
  late final GeneratedColumn<DateTime> endAt = GeneratedColumn<DateTime>(
    'end_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenMsMeta = const VerificationMeta('seenMs');
  @override
  late final GeneratedColumn<int> seenMs = GeneratedColumn<int>(
    'seen_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bootCountMeta = const VerificationMeta('bootCount');
  @override
  late final GeneratedColumn<int> bootCount = GeneratedColumn<int>(
    'boot_count',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bootMsMeta = const VerificationMeta('bootMs');
  @override
  late final GeneratedColumn<int> bootMs = GeneratedColumn<int>(
    'boot_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _clockOffsetMsMeta = const VerificationMeta('clockOffsetMs');
  @override
  late final GeneratedColumn<int> clockOffsetMs = GeneratedColumn<int>(
    'clock_offset_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _submittedAtMeta = const VerificationMeta('submittedAt');
  @override
  late final GeneratedColumn<DateTime> submittedAt = GeneratedColumn<DateTime>(
    'submitted_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bundleMeta = const VerificationMeta('bundle');
  @override
  late final GeneratedColumn<String> bundle = GeneratedColumn<String>(
    'bundle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    attemptId,
    courseId,
    noteCode,
    release,
    mode,
    demo,
    ownerUid,
    startedAt,
    endAt,
    seenMs,
    bootCount,
    bootMs,
    clockOffsetMs,
    submittedAt,
    status,
    bundle,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exam_sessions';
  @override
  VerificationContext validateIntegrity(Insertable<StoredExam> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('attempt_id')) {
      context.handle(_attemptIdMeta, attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta));
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    } else if (isInserting) {
      context.missing(_courseIdMeta);
    }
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
    if (data.containsKey('mode')) {
      context.handle(_modeMeta, mode.isAcceptableOrUnknown(data['mode']!, _modeMeta));
    } else if (isInserting) {
      context.missing(_modeMeta);
    }
    if (data.containsKey('demo')) {
      context.handle(_demoMeta, demo.isAcceptableOrUnknown(data['demo']!, _demoMeta));
    } else if (isInserting) {
      context.missing(_demoMeta);
    }
    if (data.containsKey('owner_uid')) {
      context.handle(_ownerUidMeta, ownerUid.isAcceptableOrUnknown(data['owner_uid']!, _ownerUidMeta));
    }
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta, startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('end_at')) {
      context.handle(_endAtMeta, endAt.isAcceptableOrUnknown(data['end_at']!, _endAtMeta));
    } else if (isInserting) {
      context.missing(_endAtMeta);
    }
    if (data.containsKey('seen_ms')) {
      context.handle(_seenMsMeta, seenMs.isAcceptableOrUnknown(data['seen_ms']!, _seenMsMeta));
    } else if (isInserting) {
      context.missing(_seenMsMeta);
    }
    if (data.containsKey('boot_count')) {
      context.handle(_bootCountMeta, bootCount.isAcceptableOrUnknown(data['boot_count']!, _bootCountMeta));
    }
    if (data.containsKey('boot_ms')) {
      context.handle(_bootMsMeta, bootMs.isAcceptableOrUnknown(data['boot_ms']!, _bootMsMeta));
    }
    if (data.containsKey('clock_offset_ms')) {
      context.handle(
        _clockOffsetMsMeta,
        clockOffsetMs.isAcceptableOrUnknown(data['clock_offset_ms']!, _clockOffsetMsMeta),
      );
    }
    if (data.containsKey('submitted_at')) {
      context.handle(_submittedAtMeta, submittedAt.isAcceptableOrUnknown(data['submitted_at']!, _submittedAtMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('bundle')) {
      context.handle(_bundleMeta, bundle.isAcceptableOrUnknown(data['bundle']!, _bundleMeta));
    } else if (isInserting) {
      context.missing(_bundleMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {attemptId};
  @override
  StoredExam map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredExam(
      attemptId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}attempt_id'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id'])!,
      noteCode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note_code'])!,
      release: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}release'])!,
      mode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}mode'])!,
      demo: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}demo'])!,
      ownerUid: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}owner_uid']),
      startedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}started_at'])!,
      endAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}end_at'])!,
      seenMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}seen_ms'])!,
      bootCount: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}boot_count']),
      bootMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}boot_ms']),
      clockOffsetMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}clock_offset_ms']),
      submittedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}submitted_at']),
      status: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      bundle: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}bundle'])!,
    );
  }

  @override
  $ExamSessionsTable createAlias(String alias) {
    return $ExamSessionsTable(attachedDatabase, alias);
  }
}

class StoredExam extends DataClass implements Insertable<StoredExam> {
  /// Client-generated UUID v4, the attempt id course-service keys on (idempotency).
  final String attemptId;

  /// The target the exam was started from.
  final String courseId;
  final String noteCode;
  final String release;

  /// `mock`, `ranked` (F050: a ranked mock, started and marked on course-service), or `drill` (F041: one session per
  /// set a subject drill draws from).
  final String mode;

  /// Started in a demo session: never sent to course-service.
  final bool demo;

  /// The Campus365 uid of the student who started it (F039); null in demo, or when the uid wasn't known yet (an
  /// install upgraded while offline: the next launch check claims it). Only the owner's token ever sends it, and a
  /// sign-in by someone else removes it (D-037).
  final String? ownerUid;
  final DateTime startedAt;

  /// Saved before question 1 and never changed.
  final DateTime endAt;

  /// The largest elapsed time read so far, in milliseconds: a clock moved backward never gives it back.
  final int seenMs;

  /// The phone's boot count and boot clock (ms) when [seenMs] was saved (D-035); null without a boot clock.
  final int? bootCount;
  final int? bootMs;

  /// A ranked mock (F050): course-service's clock minus the phone's, in ms, measured at its start. Its start and end
  /// are stored on the phone's clock; the hand-in is sent on the server's (+ this). Null for every other exam.
  final int? clockOffsetMs;
  final DateTime? submittedAt;

  /// `running` (a mock), `drilling` (an open drill session), `submitted` or `synced` ([ExamStatus]).
  final String status;

  /// The paper exactly as started (its own release), whatever later replaces the set in `bundles` (D-030).
  final String bundle;
  const StoredExam({
    required this.attemptId,
    required this.courseId,
    required this.noteCode,
    required this.release,
    required this.mode,
    required this.demo,
    this.ownerUid,
    required this.startedAt,
    required this.endAt,
    required this.seenMs,
    this.bootCount,
    this.bootMs,
    this.clockOffsetMs,
    this.submittedAt,
    required this.status,
    required this.bundle,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['attempt_id'] = Variable<String>(attemptId);
    map['course_id'] = Variable<String>(courseId);
    map['note_code'] = Variable<String>(noteCode);
    map['release'] = Variable<String>(release);
    map['mode'] = Variable<String>(mode);
    map['demo'] = Variable<bool>(demo);
    if (!nullToAbsent || ownerUid != null) {
      map['owner_uid'] = Variable<String>(ownerUid);
    }
    map['started_at'] = Variable<DateTime>(startedAt);
    map['end_at'] = Variable<DateTime>(endAt);
    map['seen_ms'] = Variable<int>(seenMs);
    if (!nullToAbsent || bootCount != null) {
      map['boot_count'] = Variable<int>(bootCount);
    }
    if (!nullToAbsent || bootMs != null) {
      map['boot_ms'] = Variable<int>(bootMs);
    }
    if (!nullToAbsent || clockOffsetMs != null) {
      map['clock_offset_ms'] = Variable<int>(clockOffsetMs);
    }
    if (!nullToAbsent || submittedAt != null) {
      map['submitted_at'] = Variable<DateTime>(submittedAt);
    }
    map['status'] = Variable<String>(status);
    map['bundle'] = Variable<String>(bundle);
    return map;
  }

  ExamSessionsCompanion toCompanion(bool nullToAbsent) {
    return ExamSessionsCompanion(
      attemptId: Value(attemptId),
      courseId: Value(courseId),
      noteCode: Value(noteCode),
      release: Value(release),
      mode: Value(mode),
      demo: Value(demo),
      ownerUid: ownerUid == null && nullToAbsent ? const Value.absent() : Value(ownerUid),
      startedAt: Value(startedAt),
      endAt: Value(endAt),
      seenMs: Value(seenMs),
      bootCount: bootCount == null && nullToAbsent ? const Value.absent() : Value(bootCount),
      bootMs: bootMs == null && nullToAbsent ? const Value.absent() : Value(bootMs),
      clockOffsetMs: clockOffsetMs == null && nullToAbsent ? const Value.absent() : Value(clockOffsetMs),
      submittedAt: submittedAt == null && nullToAbsent ? const Value.absent() : Value(submittedAt),
      status: Value(status),
      bundle: Value(bundle),
    );
  }

  factory StoredExam.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredExam(
      attemptId: serializer.fromJson<String>(json['attemptId']),
      courseId: serializer.fromJson<String>(json['courseId']),
      noteCode: serializer.fromJson<String>(json['noteCode']),
      release: serializer.fromJson<String>(json['release']),
      mode: serializer.fromJson<String>(json['mode']),
      demo: serializer.fromJson<bool>(json['demo']),
      ownerUid: serializer.fromJson<String?>(json['ownerUid']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      endAt: serializer.fromJson<DateTime>(json['endAt']),
      seenMs: serializer.fromJson<int>(json['seenMs']),
      bootCount: serializer.fromJson<int?>(json['bootCount']),
      bootMs: serializer.fromJson<int?>(json['bootMs']),
      clockOffsetMs: serializer.fromJson<int?>(json['clockOffsetMs']),
      submittedAt: serializer.fromJson<DateTime?>(json['submittedAt']),
      status: serializer.fromJson<String>(json['status']),
      bundle: serializer.fromJson<String>(json['bundle']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'attemptId': serializer.toJson<String>(attemptId),
      'courseId': serializer.toJson<String>(courseId),
      'noteCode': serializer.toJson<String>(noteCode),
      'release': serializer.toJson<String>(release),
      'mode': serializer.toJson<String>(mode),
      'demo': serializer.toJson<bool>(demo),
      'ownerUid': serializer.toJson<String?>(ownerUid),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'endAt': serializer.toJson<DateTime>(endAt),
      'seenMs': serializer.toJson<int>(seenMs),
      'bootCount': serializer.toJson<int?>(bootCount),
      'bootMs': serializer.toJson<int?>(bootMs),
      'clockOffsetMs': serializer.toJson<int?>(clockOffsetMs),
      'submittedAt': serializer.toJson<DateTime?>(submittedAt),
      'status': serializer.toJson<String>(status),
      'bundle': serializer.toJson<String>(bundle),
    };
  }

  StoredExam copyWith({
    String? attemptId,
    String? courseId,
    String? noteCode,
    String? release,
    String? mode,
    bool? demo,
    Value<String?> ownerUid = const Value.absent(),
    DateTime? startedAt,
    DateTime? endAt,
    int? seenMs,
    Value<int?> bootCount = const Value.absent(),
    Value<int?> bootMs = const Value.absent(),
    Value<int?> clockOffsetMs = const Value.absent(),
    Value<DateTime?> submittedAt = const Value.absent(),
    String? status,
    String? bundle,
  }) => StoredExam(
    attemptId: attemptId ?? this.attemptId,
    courseId: courseId ?? this.courseId,
    noteCode: noteCode ?? this.noteCode,
    release: release ?? this.release,
    mode: mode ?? this.mode,
    demo: demo ?? this.demo,
    ownerUid: ownerUid.present ? ownerUid.value : this.ownerUid,
    startedAt: startedAt ?? this.startedAt,
    endAt: endAt ?? this.endAt,
    seenMs: seenMs ?? this.seenMs,
    bootCount: bootCount.present ? bootCount.value : this.bootCount,
    bootMs: bootMs.present ? bootMs.value : this.bootMs,
    clockOffsetMs: clockOffsetMs.present ? clockOffsetMs.value : this.clockOffsetMs,
    submittedAt: submittedAt.present ? submittedAt.value : this.submittedAt,
    status: status ?? this.status,
    bundle: bundle ?? this.bundle,
  );
  StoredExam copyWithCompanion(ExamSessionsCompanion data) {
    return StoredExam(
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      noteCode: data.noteCode.present ? data.noteCode.value : this.noteCode,
      release: data.release.present ? data.release.value : this.release,
      mode: data.mode.present ? data.mode.value : this.mode,
      demo: data.demo.present ? data.demo.value : this.demo,
      ownerUid: data.ownerUid.present ? data.ownerUid.value : this.ownerUid,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endAt: data.endAt.present ? data.endAt.value : this.endAt,
      seenMs: data.seenMs.present ? data.seenMs.value : this.seenMs,
      bootCount: data.bootCount.present ? data.bootCount.value : this.bootCount,
      bootMs: data.bootMs.present ? data.bootMs.value : this.bootMs,
      clockOffsetMs: data.clockOffsetMs.present ? data.clockOffsetMs.value : this.clockOffsetMs,
      submittedAt: data.submittedAt.present ? data.submittedAt.value : this.submittedAt,
      status: data.status.present ? data.status.value : this.status,
      bundle: data.bundle.present ? data.bundle.value : this.bundle,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredExam(')
          ..write('attemptId: $attemptId, ')
          ..write('courseId: $courseId, ')
          ..write('noteCode: $noteCode, ')
          ..write('release: $release, ')
          ..write('mode: $mode, ')
          ..write('demo: $demo, ')
          ..write('ownerUid: $ownerUid, ')
          ..write('startedAt: $startedAt, ')
          ..write('endAt: $endAt, ')
          ..write('seenMs: $seenMs, ')
          ..write('bootCount: $bootCount, ')
          ..write('bootMs: $bootMs, ')
          ..write('clockOffsetMs: $clockOffsetMs, ')
          ..write('submittedAt: $submittedAt, ')
          ..write('status: $status, ')
          ..write('bundle: $bundle')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    attemptId,
    courseId,
    noteCode,
    release,
    mode,
    demo,
    ownerUid,
    startedAt,
    endAt,
    seenMs,
    bootCount,
    bootMs,
    clockOffsetMs,
    submittedAt,
    status,
    bundle,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredExam &&
          other.attemptId == this.attemptId &&
          other.courseId == this.courseId &&
          other.noteCode == this.noteCode &&
          other.release == this.release &&
          other.mode == this.mode &&
          other.demo == this.demo &&
          other.ownerUid == this.ownerUid &&
          other.startedAt == this.startedAt &&
          other.endAt == this.endAt &&
          other.seenMs == this.seenMs &&
          other.bootCount == this.bootCount &&
          other.bootMs == this.bootMs &&
          other.clockOffsetMs == this.clockOffsetMs &&
          other.submittedAt == this.submittedAt &&
          other.status == this.status &&
          other.bundle == this.bundle);
}

class ExamSessionsCompanion extends UpdateCompanion<StoredExam> {
  final Value<String> attemptId;
  final Value<String> courseId;
  final Value<String> noteCode;
  final Value<String> release;
  final Value<String> mode;
  final Value<bool> demo;
  final Value<String?> ownerUid;
  final Value<DateTime> startedAt;
  final Value<DateTime> endAt;
  final Value<int> seenMs;
  final Value<int?> bootCount;
  final Value<int?> bootMs;
  final Value<int?> clockOffsetMs;
  final Value<DateTime?> submittedAt;
  final Value<String> status;
  final Value<String> bundle;
  final Value<int> rowid;
  const ExamSessionsCompanion({
    this.attemptId = const Value.absent(),
    this.courseId = const Value.absent(),
    this.noteCode = const Value.absent(),
    this.release = const Value.absent(),
    this.mode = const Value.absent(),
    this.demo = const Value.absent(),
    this.ownerUid = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endAt = const Value.absent(),
    this.seenMs = const Value.absent(),
    this.bootCount = const Value.absent(),
    this.bootMs = const Value.absent(),
    this.clockOffsetMs = const Value.absent(),
    this.submittedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.bundle = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExamSessionsCompanion.insert({
    required String attemptId,
    required String courseId,
    required String noteCode,
    required String release,
    required String mode,
    required bool demo,
    this.ownerUid = const Value.absent(),
    required DateTime startedAt,
    required DateTime endAt,
    required int seenMs,
    this.bootCount = const Value.absent(),
    this.bootMs = const Value.absent(),
    this.clockOffsetMs = const Value.absent(),
    this.submittedAt = const Value.absent(),
    required String status,
    required String bundle,
    this.rowid = const Value.absent(),
  }) : attemptId = Value(attemptId),
       courseId = Value(courseId),
       noteCode = Value(noteCode),
       release = Value(release),
       mode = Value(mode),
       demo = Value(demo),
       startedAt = Value(startedAt),
       endAt = Value(endAt),
       seenMs = Value(seenMs),
       status = Value(status),
       bundle = Value(bundle);
  static Insertable<StoredExam> custom({
    Expression<String>? attemptId,
    Expression<String>? courseId,
    Expression<String>? noteCode,
    Expression<String>? release,
    Expression<String>? mode,
    Expression<bool>? demo,
    Expression<String>? ownerUid,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? endAt,
    Expression<int>? seenMs,
    Expression<int>? bootCount,
    Expression<int>? bootMs,
    Expression<int>? clockOffsetMs,
    Expression<DateTime>? submittedAt,
    Expression<String>? status,
    Expression<String>? bundle,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (attemptId != null) 'attempt_id': attemptId,
      if (courseId != null) 'course_id': courseId,
      if (noteCode != null) 'note_code': noteCode,
      if (release != null) 'release': release,
      if (mode != null) 'mode': mode,
      if (demo != null) 'demo': demo,
      if (ownerUid != null) 'owner_uid': ownerUid,
      if (startedAt != null) 'started_at': startedAt,
      if (endAt != null) 'end_at': endAt,
      if (seenMs != null) 'seen_ms': seenMs,
      if (bootCount != null) 'boot_count': bootCount,
      if (bootMs != null) 'boot_ms': bootMs,
      if (clockOffsetMs != null) 'clock_offset_ms': clockOffsetMs,
      if (submittedAt != null) 'submitted_at': submittedAt,
      if (status != null) 'status': status,
      if (bundle != null) 'bundle': bundle,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExamSessionsCompanion copyWith({
    Value<String>? attemptId,
    Value<String>? courseId,
    Value<String>? noteCode,
    Value<String>? release,
    Value<String>? mode,
    Value<bool>? demo,
    Value<String?>? ownerUid,
    Value<DateTime>? startedAt,
    Value<DateTime>? endAt,
    Value<int>? seenMs,
    Value<int?>? bootCount,
    Value<int?>? bootMs,
    Value<int?>? clockOffsetMs,
    Value<DateTime?>? submittedAt,
    Value<String>? status,
    Value<String>? bundle,
    Value<int>? rowid,
  }) {
    return ExamSessionsCompanion(
      attemptId: attemptId ?? this.attemptId,
      courseId: courseId ?? this.courseId,
      noteCode: noteCode ?? this.noteCode,
      release: release ?? this.release,
      mode: mode ?? this.mode,
      demo: demo ?? this.demo,
      ownerUid: ownerUid ?? this.ownerUid,
      startedAt: startedAt ?? this.startedAt,
      endAt: endAt ?? this.endAt,
      seenMs: seenMs ?? this.seenMs,
      bootCount: bootCount ?? this.bootCount,
      bootMs: bootMs ?? this.bootMs,
      clockOffsetMs: clockOffsetMs ?? this.clockOffsetMs,
      submittedAt: submittedAt ?? this.submittedAt,
      status: status ?? this.status,
      bundle: bundle ?? this.bundle,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (attemptId.present) {
      map['attempt_id'] = Variable<String>(attemptId.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (noteCode.present) {
      map['note_code'] = Variable<String>(noteCode.value);
    }
    if (release.present) {
      map['release'] = Variable<String>(release.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(mode.value);
    }
    if (demo.present) {
      map['demo'] = Variable<bool>(demo.value);
    }
    if (ownerUid.present) {
      map['owner_uid'] = Variable<String>(ownerUid.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (endAt.present) {
      map['end_at'] = Variable<DateTime>(endAt.value);
    }
    if (seenMs.present) {
      map['seen_ms'] = Variable<int>(seenMs.value);
    }
    if (bootCount.present) {
      map['boot_count'] = Variable<int>(bootCount.value);
    }
    if (bootMs.present) {
      map['boot_ms'] = Variable<int>(bootMs.value);
    }
    if (clockOffsetMs.present) {
      map['clock_offset_ms'] = Variable<int>(clockOffsetMs.value);
    }
    if (submittedAt.present) {
      map['submitted_at'] = Variable<DateTime>(submittedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (bundle.present) {
      map['bundle'] = Variable<String>(bundle.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamSessionsCompanion(')
          ..write('attemptId: $attemptId, ')
          ..write('courseId: $courseId, ')
          ..write('noteCode: $noteCode, ')
          ..write('release: $release, ')
          ..write('mode: $mode, ')
          ..write('demo: $demo, ')
          ..write('ownerUid: $ownerUid, ')
          ..write('startedAt: $startedAt, ')
          ..write('endAt: $endAt, ')
          ..write('seenMs: $seenMs, ')
          ..write('bootCount: $bootCount, ')
          ..write('bootMs: $bootMs, ')
          ..write('clockOffsetMs: $clockOffsetMs, ')
          ..write('submittedAt: $submittedAt, ')
          ..write('status: $status, ')
          ..write('bundle: $bundle, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExamAnswersTable extends ExamAnswers with TableInfo<$ExamAnswersTable, StoredAnswer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamAnswersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _attemptIdMeta = const VerificationMeta('attemptId');
  @override
  late final GeneratedColumn<String> attemptId = GeneratedColumn<String>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _questionIdMeta = const VerificationMeta('questionId');
  @override
  late final GeneratedColumn<String> questionId = GeneratedColumn<String>(
    'question_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _choiceMeta = const VerificationMeta('choice');
  @override
  late final GeneratedColumn<String> choice = GeneratedColumn<String>(
    'choice',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _flaggedMeta = const VerificationMeta('flagged');
  @override
  late final GeneratedColumn<bool> flagged = GeneratedColumn<bool>(
    'flagged',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("flagged" IN (0, 1))'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [attemptId, questionId, choice, flagged, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exam_answers';
  @override
  VerificationContext validateIntegrity(Insertable<StoredAnswer> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('attempt_id')) {
      context.handle(_attemptIdMeta, attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta));
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('question_id')) {
      context.handle(_questionIdMeta, questionId.isAcceptableOrUnknown(data['question_id']!, _questionIdMeta));
    } else if (isInserting) {
      context.missing(_questionIdMeta);
    }
    if (data.containsKey('choice')) {
      context.handle(_choiceMeta, choice.isAcceptableOrUnknown(data['choice']!, _choiceMeta));
    }
    if (data.containsKey('flagged')) {
      context.handle(_flaggedMeta, flagged.isAcceptableOrUnknown(data['flagged']!, _flaggedMeta));
    } else if (isInserting) {
      context.missing(_flaggedMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {attemptId, questionId};
  @override
  StoredAnswer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredAnswer(
      attemptId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}attempt_id'])!,
      questionId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}question_id'])!,
      choice: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}choice']),
      flagged: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}flagged'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $ExamAnswersTable createAlias(String alias) {
    return $ExamAnswersTable(attachedDatabase, alias);
  }
}

class StoredAnswer extends DataClass implements Insertable<StoredAnswer> {
  final String attemptId;
  final String questionId;

  /// The option chosen (A-D, or A-E on a five-option question, F105), or null (blank).
  final String? choice;
  final bool flagged;
  final DateTime updatedAt;
  const StoredAnswer({
    required this.attemptId,
    required this.questionId,
    this.choice,
    required this.flagged,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['attempt_id'] = Variable<String>(attemptId);
    map['question_id'] = Variable<String>(questionId);
    if (!nullToAbsent || choice != null) {
      map['choice'] = Variable<String>(choice);
    }
    map['flagged'] = Variable<bool>(flagged);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ExamAnswersCompanion toCompanion(bool nullToAbsent) {
    return ExamAnswersCompanion(
      attemptId: Value(attemptId),
      questionId: Value(questionId),
      choice: choice == null && nullToAbsent ? const Value.absent() : Value(choice),
      flagged: Value(flagged),
      updatedAt: Value(updatedAt),
    );
  }

  factory StoredAnswer.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredAnswer(
      attemptId: serializer.fromJson<String>(json['attemptId']),
      questionId: serializer.fromJson<String>(json['questionId']),
      choice: serializer.fromJson<String?>(json['choice']),
      flagged: serializer.fromJson<bool>(json['flagged']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'attemptId': serializer.toJson<String>(attemptId),
      'questionId': serializer.toJson<String>(questionId),
      'choice': serializer.toJson<String?>(choice),
      'flagged': serializer.toJson<bool>(flagged),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  StoredAnswer copyWith({
    String? attemptId,
    String? questionId,
    Value<String?> choice = const Value.absent(),
    bool? flagged,
    DateTime? updatedAt,
  }) => StoredAnswer(
    attemptId: attemptId ?? this.attemptId,
    questionId: questionId ?? this.questionId,
    choice: choice.present ? choice.value : this.choice,
    flagged: flagged ?? this.flagged,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StoredAnswer copyWithCompanion(ExamAnswersCompanion data) {
    return StoredAnswer(
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      questionId: data.questionId.present ? data.questionId.value : this.questionId,
      choice: data.choice.present ? data.choice.value : this.choice,
      flagged: data.flagged.present ? data.flagged.value : this.flagged,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredAnswer(')
          ..write('attemptId: $attemptId, ')
          ..write('questionId: $questionId, ')
          ..write('choice: $choice, ')
          ..write('flagged: $flagged, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(attemptId, questionId, choice, flagged, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredAnswer &&
          other.attemptId == this.attemptId &&
          other.questionId == this.questionId &&
          other.choice == this.choice &&
          other.flagged == this.flagged &&
          other.updatedAt == this.updatedAt);
}

class ExamAnswersCompanion extends UpdateCompanion<StoredAnswer> {
  final Value<String> attemptId;
  final Value<String> questionId;
  final Value<String?> choice;
  final Value<bool> flagged;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ExamAnswersCompanion({
    this.attemptId = const Value.absent(),
    this.questionId = const Value.absent(),
    this.choice = const Value.absent(),
    this.flagged = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExamAnswersCompanion.insert({
    required String attemptId,
    required String questionId,
    this.choice = const Value.absent(),
    required bool flagged,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : attemptId = Value(attemptId),
       questionId = Value(questionId),
       flagged = Value(flagged),
       updatedAt = Value(updatedAt);
  static Insertable<StoredAnswer> custom({
    Expression<String>? attemptId,
    Expression<String>? questionId,
    Expression<String>? choice,
    Expression<bool>? flagged,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (attemptId != null) 'attempt_id': attemptId,
      if (questionId != null) 'question_id': questionId,
      if (choice != null) 'choice': choice,
      if (flagged != null) 'flagged': flagged,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExamAnswersCompanion copyWith({
    Value<String>? attemptId,
    Value<String>? questionId,
    Value<String?>? choice,
    Value<bool>? flagged,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ExamAnswersCompanion(
      attemptId: attemptId ?? this.attemptId,
      questionId: questionId ?? this.questionId,
      choice: choice ?? this.choice,
      flagged: flagged ?? this.flagged,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (attemptId.present) {
      map['attempt_id'] = Variable<String>(attemptId.value);
    }
    if (questionId.present) {
      map['question_id'] = Variable<String>(questionId.value);
    }
    if (choice.present) {
      map['choice'] = Variable<String>(choice.value);
    }
    if (flagged.present) {
      map['flagged'] = Variable<bool>(flagged.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamAnswersCompanion(')
          ..write('attemptId: $attemptId, ')
          ..write('questionId: $questionId, ')
          ..write('choice: $choice, ')
          ..write('flagged: $flagged, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AttemptResultsTable extends AttemptResults with TableInfo<$AttemptResultsTable, StoredResult> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttemptResultsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _attemptIdMeta = const VerificationMeta('attemptId');
  @override
  late final GeneratedColumn<String> attemptId = GeneratedColumn<String>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _resultJsonMeta = const VerificationMeta('resultJson');
  @override
  late final GeneratedColumn<String> resultJson = GeneratedColumn<String>(
    'result_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
  @override
  List<GeneratedColumn> get $columns => [attemptId, resultJson, source];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attempt_results';
  @override
  VerificationContext validateIntegrity(Insertable<StoredResult> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('attempt_id')) {
      context.handle(_attemptIdMeta, attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta));
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('result_json')) {
      context.handle(_resultJsonMeta, resultJson.isAcceptableOrUnknown(data['result_json']!, _resultJsonMeta));
    } else if (isInserting) {
      context.missing(_resultJsonMeta);
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {attemptId};
  @override
  StoredResult map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredResult(
      attemptId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}attempt_id'])!,
      resultJson: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}result_json'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
    );
  }

  @override
  $AttemptResultsTable createAlias(String alias) {
    return $AttemptResultsTable(attachedDatabase, alias);
  }
}

class StoredResult extends DataClass implements Insertable<StoredResult> {
  final String attemptId;
  final String resultJson;

  /// `local` or `server`.
  final String source;
  const StoredResult({required this.attemptId, required this.resultJson, required this.source});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['attempt_id'] = Variable<String>(attemptId);
    map['result_json'] = Variable<String>(resultJson);
    map['source'] = Variable<String>(source);
    return map;
  }

  AttemptResultsCompanion toCompanion(bool nullToAbsent) {
    return AttemptResultsCompanion(attemptId: Value(attemptId), resultJson: Value(resultJson), source: Value(source));
  }

  factory StoredResult.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredResult(
      attemptId: serializer.fromJson<String>(json['attemptId']),
      resultJson: serializer.fromJson<String>(json['resultJson']),
      source: serializer.fromJson<String>(json['source']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'attemptId': serializer.toJson<String>(attemptId),
      'resultJson': serializer.toJson<String>(resultJson),
      'source': serializer.toJson<String>(source),
    };
  }

  StoredResult copyWith({String? attemptId, String? resultJson, String? source}) => StoredResult(
    attemptId: attemptId ?? this.attemptId,
    resultJson: resultJson ?? this.resultJson,
    source: source ?? this.source,
  );
  StoredResult copyWithCompanion(AttemptResultsCompanion data) {
    return StoredResult(
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      resultJson: data.resultJson.present ? data.resultJson.value : this.resultJson,
      source: data.source.present ? data.source.value : this.source,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredResult(')
          ..write('attemptId: $attemptId, ')
          ..write('resultJson: $resultJson, ')
          ..write('source: $source')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(attemptId, resultJson, source);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredResult &&
          other.attemptId == this.attemptId &&
          other.resultJson == this.resultJson &&
          other.source == this.source);
}

class AttemptResultsCompanion extends UpdateCompanion<StoredResult> {
  final Value<String> attemptId;
  final Value<String> resultJson;
  final Value<String> source;
  final Value<int> rowid;
  const AttemptResultsCompanion({
    this.attemptId = const Value.absent(),
    this.resultJson = const Value.absent(),
    this.source = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttemptResultsCompanion.insert({
    required String attemptId,
    required String resultJson,
    required String source,
    this.rowid = const Value.absent(),
  }) : attemptId = Value(attemptId),
       resultJson = Value(resultJson),
       source = Value(source);
  static Insertable<StoredResult> custom({
    Expression<String>? attemptId,
    Expression<String>? resultJson,
    Expression<String>? source,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (attemptId != null) 'attempt_id': attemptId,
      if (resultJson != null) 'result_json': resultJson,
      if (source != null) 'source': source,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttemptResultsCompanion copyWith({
    Value<String>? attemptId,
    Value<String>? resultJson,
    Value<String>? source,
    Value<int>? rowid,
  }) {
    return AttemptResultsCompanion(
      attemptId: attemptId ?? this.attemptId,
      resultJson: resultJson ?? this.resultJson,
      source: source ?? this.source,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (attemptId.present) {
      map['attempt_id'] = Variable<String>(attemptId.value);
    }
    if (resultJson.present) {
      map['result_json'] = Variable<String>(resultJson.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttemptResultsCompanion(')
          ..write('attemptId: $attemptId, ')
          ..write('resultJson: $resultJson, ')
          ..write('source: $source, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncQueueTable extends SyncQueue with TableInfo<$SyncQueueTable, QueuedAttempt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncQueueTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _attemptIdMeta = const VerificationMeta('attemptId');
  @override
  late final GeneratedColumn<String> attemptId = GeneratedColumn<String>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'UNIQUE REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta('payload');
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _triesMeta = const VerificationMeta('tries');
  @override
  late final GeneratedColumn<int> tries = GeneratedColumn<int>(
    'tries',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nextTryAtMeta = const VerificationMeta('nextTryAt');
  @override
  late final GeneratedColumn<DateTime> nextTryAt = GeneratedColumn<DateTime>(
    'next_try_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta('lastErrorCode');
  @override
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, kind, attemptId, payload, tries, nextTryAt, lastErrorCode];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_queue';
  @override
  VerificationContext validateIntegrity(Insertable<QueuedAttempt> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('attempt_id')) {
      context.handle(_attemptIdMeta, attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta));
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(_payloadMeta, payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta));
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('tries')) {
      context.handle(_triesMeta, tries.isAcceptableOrUnknown(data['tries']!, _triesMeta));
    } else if (isInserting) {
      context.missing(_triesMeta);
    }
    if (data.containsKey('next_try_at')) {
      context.handle(_nextTryAtMeta, nextTryAt.isAcceptableOrUnknown(data['next_try_at']!, _nextTryAtMeta));
    } else if (isInserting) {
      context.missing(_nextTryAtMeta);
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(data['last_error_code']!, _lastErrorCodeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  QueuedAttempt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueuedAttempt(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      attemptId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}attempt_id'])!,
      payload: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}payload'])!,
      tries: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}tries'])!,
      nextTryAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}next_try_at'])!,
      lastErrorCode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}last_error_code']),
    );
  }

  @override
  $SyncQueueTable createAlias(String alias) {
    return $SyncQueueTable(attachedDatabase, alias);
  }
}

class QueuedAttempt extends DataClass implements Insertable<QueuedAttempt> {
  final int id;

  /// `attempt`.
  final String kind;
  final String attemptId;
  final String payload;
  final int tries;
  final DateTime nextTryAt;

  /// The last failure as a code (`unavailable`, `http_422`, …): never a body or a token (Rule B2).
  final String? lastErrorCode;
  const QueuedAttempt({
    required this.id,
    required this.kind,
    required this.attemptId,
    required this.payload,
    required this.tries,
    required this.nextTryAt,
    this.lastErrorCode,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['kind'] = Variable<String>(kind);
    map['attempt_id'] = Variable<String>(attemptId);
    map['payload'] = Variable<String>(payload);
    map['tries'] = Variable<int>(tries);
    map['next_try_at'] = Variable<DateTime>(nextTryAt);
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    return map;
  }

  SyncQueueCompanion toCompanion(bool nullToAbsent) {
    return SyncQueueCompanion(
      id: Value(id),
      kind: Value(kind),
      attemptId: Value(attemptId),
      payload: Value(payload),
      tries: Value(tries),
      nextTryAt: Value(nextTryAt),
      lastErrorCode: lastErrorCode == null && nullToAbsent ? const Value.absent() : Value(lastErrorCode),
    );
  }

  factory QueuedAttempt.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueuedAttempt(
      id: serializer.fromJson<int>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      attemptId: serializer.fromJson<String>(json['attemptId']),
      payload: serializer.fromJson<String>(json['payload']),
      tries: serializer.fromJson<int>(json['tries']),
      nextTryAt: serializer.fromJson<DateTime>(json['nextTryAt']),
      lastErrorCode: serializer.fromJson<String?>(json['lastErrorCode']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'kind': serializer.toJson<String>(kind),
      'attemptId': serializer.toJson<String>(attemptId),
      'payload': serializer.toJson<String>(payload),
      'tries': serializer.toJson<int>(tries),
      'nextTryAt': serializer.toJson<DateTime>(nextTryAt),
      'lastErrorCode': serializer.toJson<String?>(lastErrorCode),
    };
  }

  QueuedAttempt copyWith({
    int? id,
    String? kind,
    String? attemptId,
    String? payload,
    int? tries,
    DateTime? nextTryAt,
    Value<String?> lastErrorCode = const Value.absent(),
  }) => QueuedAttempt(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    attemptId: attemptId ?? this.attemptId,
    payload: payload ?? this.payload,
    tries: tries ?? this.tries,
    nextTryAt: nextTryAt ?? this.nextTryAt,
    lastErrorCode: lastErrorCode.present ? lastErrorCode.value : this.lastErrorCode,
  );
  QueuedAttempt copyWithCompanion(SyncQueueCompanion data) {
    return QueuedAttempt(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      payload: data.payload.present ? data.payload.value : this.payload,
      tries: data.tries.present ? data.tries.value : this.tries,
      nextTryAt: data.nextTryAt.present ? data.nextTryAt.value : this.nextTryAt,
      lastErrorCode: data.lastErrorCode.present ? data.lastErrorCode.value : this.lastErrorCode,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueuedAttempt(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('attemptId: $attemptId, ')
          ..write('payload: $payload, ')
          ..write('tries: $tries, ')
          ..write('nextTryAt: $nextTryAt, ')
          ..write('lastErrorCode: $lastErrorCode')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, kind, attemptId, payload, tries, nextTryAt, lastErrorCode);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueuedAttempt &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.attemptId == this.attemptId &&
          other.payload == this.payload &&
          other.tries == this.tries &&
          other.nextTryAt == this.nextTryAt &&
          other.lastErrorCode == this.lastErrorCode);
}

class SyncQueueCompanion extends UpdateCompanion<QueuedAttempt> {
  final Value<int> id;
  final Value<String> kind;
  final Value<String> attemptId;
  final Value<String> payload;
  final Value<int> tries;
  final Value<DateTime> nextTryAt;
  final Value<String?> lastErrorCode;
  const SyncQueueCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.attemptId = const Value.absent(),
    this.payload = const Value.absent(),
    this.tries = const Value.absent(),
    this.nextTryAt = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
  });
  SyncQueueCompanion.insert({
    this.id = const Value.absent(),
    required String kind,
    required String attemptId,
    required String payload,
    required int tries,
    required DateTime nextTryAt,
    this.lastErrorCode = const Value.absent(),
  }) : kind = Value(kind),
       attemptId = Value(attemptId),
       payload = Value(payload),
       tries = Value(tries),
       nextTryAt = Value(nextTryAt);
  static Insertable<QueuedAttempt> custom({
    Expression<int>? id,
    Expression<String>? kind,
    Expression<String>? attemptId,
    Expression<String>? payload,
    Expression<int>? tries,
    Expression<DateTime>? nextTryAt,
    Expression<String>? lastErrorCode,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (attemptId != null) 'attempt_id': attemptId,
      if (payload != null) 'payload': payload,
      if (tries != null) 'tries': tries,
      if (nextTryAt != null) 'next_try_at': nextTryAt,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
    });
  }

  SyncQueueCompanion copyWith({
    Value<int>? id,
    Value<String>? kind,
    Value<String>? attemptId,
    Value<String>? payload,
    Value<int>? tries,
    Value<DateTime>? nextTryAt,
    Value<String?>? lastErrorCode,
  }) {
    return SyncQueueCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      attemptId: attemptId ?? this.attemptId,
      payload: payload ?? this.payload,
      tries: tries ?? this.tries,
      nextTryAt: nextTryAt ?? this.nextTryAt,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (attemptId.present) {
      map['attempt_id'] = Variable<String>(attemptId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (tries.present) {
      map['tries'] = Variable<int>(tries.value);
    }
    if (nextTryAt.present) {
      map['next_try_at'] = Variable<DateTime>(nextTryAt.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncQueueCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('attemptId: $attemptId, ')
          ..write('payload: $payload, ')
          ..write('tries: $tries, ')
          ..write('nextTryAt: $nextTryAt, ')
          ..write('lastErrorCode: $lastErrorCode')
          ..write(')'))
        .toString();
  }
}

class $CorrectionNoticesTable extends CorrectionNotices
    with TableInfo<$CorrectionNoticesTable, StoredCorrectionNotice> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CorrectionNoticesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _attemptIdMeta = const VerificationMeta('attemptId');
  @override
  late final GeneratedColumn<String> attemptId = GeneratedColumn<String>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE'),
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteCodeMeta = const VerificationMeta('noteCode');
  @override
  late final GeneratedColumn<String> noteCode = GeneratedColumn<String>(
    'note_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _oldMarkMeta = const VerificationMeta('oldMark');
  @override
  late final GeneratedColumn<String> oldMark = GeneratedColumn<String>(
    'old_mark',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _newMarkMeta = const VerificationMeta('newMark');
  @override
  late final GeneratedColumn<String> newMark = GeneratedColumn<String>(
    'new_mark',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [attemptId, courseId, noteCode, oldMark, newMark, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'correction_notices';
  @override
  VerificationContext validateIntegrity(Insertable<StoredCorrectionNotice> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('attempt_id')) {
      context.handle(_attemptIdMeta, attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta));
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    } else if (isInserting) {
      context.missing(_courseIdMeta);
    }
    if (data.containsKey('note_code')) {
      context.handle(_noteCodeMeta, noteCode.isAcceptableOrUnknown(data['note_code']!, _noteCodeMeta));
    } else if (isInserting) {
      context.missing(_noteCodeMeta);
    }
    if (data.containsKey('old_mark')) {
      context.handle(_oldMarkMeta, oldMark.isAcceptableOrUnknown(data['old_mark']!, _oldMarkMeta));
    } else if (isInserting) {
      context.missing(_oldMarkMeta);
    }
    if (data.containsKey('new_mark')) {
      context.handle(_newMarkMeta, newMark.isAcceptableOrUnknown(data['new_mark']!, _newMarkMeta));
    } else if (isInserting) {
      context.missing(_newMarkMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {attemptId};
  @override
  StoredCorrectionNotice map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredCorrectionNotice(
      attemptId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}attempt_id'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id'])!,
      noteCode: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note_code'])!,
      oldMark: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}old_mark'])!,
      newMark: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}new_mark'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $CorrectionNoticesTable createAlias(String alias) {
    return $CorrectionNoticesTable(attachedDatabase, alias);
  }
}

class StoredCorrectionNotice extends DataClass implements Insertable<StoredCorrectionNotice> {
  final String attemptId;
  final String courseId;
  final String noteCode;

  /// Exact decimal text as course-service sent it: the mark the phone showed before, and the corrected one.
  final String oldMark;
  final String newMark;
  final DateTime createdAt;
  const StoredCorrectionNotice({
    required this.attemptId,
    required this.courseId,
    required this.noteCode,
    required this.oldMark,
    required this.newMark,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['attempt_id'] = Variable<String>(attemptId);
    map['course_id'] = Variable<String>(courseId);
    map['note_code'] = Variable<String>(noteCode);
    map['old_mark'] = Variable<String>(oldMark);
    map['new_mark'] = Variable<String>(newMark);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  CorrectionNoticesCompanion toCompanion(bool nullToAbsent) {
    return CorrectionNoticesCompanion(
      attemptId: Value(attemptId),
      courseId: Value(courseId),
      noteCode: Value(noteCode),
      oldMark: Value(oldMark),
      newMark: Value(newMark),
      createdAt: Value(createdAt),
    );
  }

  factory StoredCorrectionNotice.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredCorrectionNotice(
      attemptId: serializer.fromJson<String>(json['attemptId']),
      courseId: serializer.fromJson<String>(json['courseId']),
      noteCode: serializer.fromJson<String>(json['noteCode']),
      oldMark: serializer.fromJson<String>(json['oldMark']),
      newMark: serializer.fromJson<String>(json['newMark']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'attemptId': serializer.toJson<String>(attemptId),
      'courseId': serializer.toJson<String>(courseId),
      'noteCode': serializer.toJson<String>(noteCode),
      'oldMark': serializer.toJson<String>(oldMark),
      'newMark': serializer.toJson<String>(newMark),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  StoredCorrectionNotice copyWith({
    String? attemptId,
    String? courseId,
    String? noteCode,
    String? oldMark,
    String? newMark,
    DateTime? createdAt,
  }) => StoredCorrectionNotice(
    attemptId: attemptId ?? this.attemptId,
    courseId: courseId ?? this.courseId,
    noteCode: noteCode ?? this.noteCode,
    oldMark: oldMark ?? this.oldMark,
    newMark: newMark ?? this.newMark,
    createdAt: createdAt ?? this.createdAt,
  );
  StoredCorrectionNotice copyWithCompanion(CorrectionNoticesCompanion data) {
    return StoredCorrectionNotice(
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      noteCode: data.noteCode.present ? data.noteCode.value : this.noteCode,
      oldMark: data.oldMark.present ? data.oldMark.value : this.oldMark,
      newMark: data.newMark.present ? data.newMark.value : this.newMark,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredCorrectionNotice(')
          ..write('attemptId: $attemptId, ')
          ..write('courseId: $courseId, ')
          ..write('noteCode: $noteCode, ')
          ..write('oldMark: $oldMark, ')
          ..write('newMark: $newMark, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(attemptId, courseId, noteCode, oldMark, newMark, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredCorrectionNotice &&
          other.attemptId == this.attemptId &&
          other.courseId == this.courseId &&
          other.noteCode == this.noteCode &&
          other.oldMark == this.oldMark &&
          other.newMark == this.newMark &&
          other.createdAt == this.createdAt);
}

class CorrectionNoticesCompanion extends UpdateCompanion<StoredCorrectionNotice> {
  final Value<String> attemptId;
  final Value<String> courseId;
  final Value<String> noteCode;
  final Value<String> oldMark;
  final Value<String> newMark;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const CorrectionNoticesCompanion({
    this.attemptId = const Value.absent(),
    this.courseId = const Value.absent(),
    this.noteCode = const Value.absent(),
    this.oldMark = const Value.absent(),
    this.newMark = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CorrectionNoticesCompanion.insert({
    required String attemptId,
    required String courseId,
    required String noteCode,
    required String oldMark,
    required String newMark,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : attemptId = Value(attemptId),
       courseId = Value(courseId),
       noteCode = Value(noteCode),
       oldMark = Value(oldMark),
       newMark = Value(newMark),
       createdAt = Value(createdAt);
  static Insertable<StoredCorrectionNotice> custom({
    Expression<String>? attemptId,
    Expression<String>? courseId,
    Expression<String>? noteCode,
    Expression<String>? oldMark,
    Expression<String>? newMark,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (attemptId != null) 'attempt_id': attemptId,
      if (courseId != null) 'course_id': courseId,
      if (noteCode != null) 'note_code': noteCode,
      if (oldMark != null) 'old_mark': oldMark,
      if (newMark != null) 'new_mark': newMark,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CorrectionNoticesCompanion copyWith({
    Value<String>? attemptId,
    Value<String>? courseId,
    Value<String>? noteCode,
    Value<String>? oldMark,
    Value<String>? newMark,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return CorrectionNoticesCompanion(
      attemptId: attemptId ?? this.attemptId,
      courseId: courseId ?? this.courseId,
      noteCode: noteCode ?? this.noteCode,
      oldMark: oldMark ?? this.oldMark,
      newMark: newMark ?? this.newMark,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (attemptId.present) {
      map['attempt_id'] = Variable<String>(attemptId.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (noteCode.present) {
      map['note_code'] = Variable<String>(noteCode.value);
    }
    if (oldMark.present) {
      map['old_mark'] = Variable<String>(oldMark.value);
    }
    if (newMark.present) {
      map['new_mark'] = Variable<String>(newMark.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CorrectionNoticesCompanion(')
          ..write('attemptId: $attemptId, ')
          ..write('courseId: $courseId, ')
          ..write('noteCode: $noteCode, ')
          ..write('oldMark: $oldMark, ')
          ..write('newMark: $newMark, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PendingPracticesTable extends PendingPractices with TableInfo<$PendingPracticesTable, PendingPractice> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PendingPracticesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _ownerUidMeta = const VerificationMeta('ownerUid');
  @override
  late final GeneratedColumn<String> ownerUid = GeneratedColumn<String>(
    'owner_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta('payload');
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, ownerUid, payload];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pending_practices';
  @override
  VerificationContext validateIntegrity(Insertable<PendingPractice> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('owner_uid')) {
      context.handle(_ownerUidMeta, ownerUid.isAcceptableOrUnknown(data['owner_uid']!, _ownerUidMeta));
    }
    if (data.containsKey('payload')) {
      context.handle(_payloadMeta, payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta));
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PendingPractice map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PendingPractice(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      ownerUid: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}owner_uid']),
      payload: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}payload'])!,
    );
  }

  @override
  $PendingPracticesTable createAlias(String alias) {
    return $PendingPracticesTable(attachedDatabase, alias);
  }
}

class PendingPractice extends DataClass implements Insertable<PendingPractice> {
  final int id;

  /// As an exam's owner: null when the uid wasn't known yet.
  final String? ownerUid;

  /// The `POST /bank/practices` body, built once and resent unchanged (its `practice_id` makes that safe).
  final String payload;
  const PendingPractice({required this.id, this.ownerUid, required this.payload});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || ownerUid != null) {
      map['owner_uid'] = Variable<String>(ownerUid);
    }
    map['payload'] = Variable<String>(payload);
    return map;
  }

  PendingPracticesCompanion toCompanion(bool nullToAbsent) {
    return PendingPracticesCompanion(
      id: Value(id),
      ownerUid: ownerUid == null && nullToAbsent ? const Value.absent() : Value(ownerUid),
      payload: Value(payload),
    );
  }

  factory PendingPractice.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PendingPractice(
      id: serializer.fromJson<int>(json['id']),
      ownerUid: serializer.fromJson<String?>(json['ownerUid']),
      payload: serializer.fromJson<String>(json['payload']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'ownerUid': serializer.toJson<String?>(ownerUid),
      'payload': serializer.toJson<String>(payload),
    };
  }

  PendingPractice copyWith({int? id, Value<String?> ownerUid = const Value.absent(), String? payload}) =>
      PendingPractice(
        id: id ?? this.id,
        ownerUid: ownerUid.present ? ownerUid.value : this.ownerUid,
        payload: payload ?? this.payload,
      );
  PendingPractice copyWithCompanion(PendingPracticesCompanion data) {
    return PendingPractice(
      id: data.id.present ? data.id.value : this.id,
      ownerUid: data.ownerUid.present ? data.ownerUid.value : this.ownerUid,
      payload: data.payload.present ? data.payload.value : this.payload,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PendingPractice(')
          ..write('id: $id, ')
          ..write('ownerUid: $ownerUid, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, ownerUid, payload);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PendingPractice &&
          other.id == this.id &&
          other.ownerUid == this.ownerUid &&
          other.payload == this.payload);
}

class PendingPracticesCompanion extends UpdateCompanion<PendingPractice> {
  final Value<int> id;
  final Value<String?> ownerUid;
  final Value<String> payload;
  const PendingPracticesCompanion({
    this.id = const Value.absent(),
    this.ownerUid = const Value.absent(),
    this.payload = const Value.absent(),
  });
  PendingPracticesCompanion.insert({
    this.id = const Value.absent(),
    this.ownerUid = const Value.absent(),
    required String payload,
  }) : payload = Value(payload);
  static Insertable<PendingPractice> custom({
    Expression<int>? id,
    Expression<String>? ownerUid,
    Expression<String>? payload,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (ownerUid != null) 'owner_uid': ownerUid,
      if (payload != null) 'payload': payload,
    });
  }

  PendingPracticesCompanion copyWith({Value<int>? id, Value<String?>? ownerUid, Value<String>? payload}) {
    return PendingPracticesCompanion(
      id: id ?? this.id,
      ownerUid: ownerUid ?? this.ownerUid,
      payload: payload ?? this.payload,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (ownerUid.present) {
      map['owner_uid'] = Variable<String>(ownerUid.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PendingPracticesCompanion(')
          ..write('id: $id, ')
          ..write('ownerUid: $ownerUid, ')
          ..write('payload: $payload')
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
  late final $ExamSessionsTable examSessions = $ExamSessionsTable(this);
  late final $ExamAnswersTable examAnswers = $ExamAnswersTable(this);
  late final $AttemptResultsTable attemptResults = $AttemptResultsTable(this);
  late final $SyncQueueTable syncQueue = $SyncQueueTable(this);
  late final $CorrectionNoticesTable correctionNotices = $CorrectionNoticesTable(this);
  late final $PendingPracticesTable pendingPractices = $PendingPracticesTable(this);
  late final Index oneRunningExam = Index(
    'one_running_exam',
    'CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = \'running\'',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    bundles,
    catalogCache,
    preferences,
    examSessions,
    examAnswers,
    attemptResults,
    syncQueue,
    correctionNotices,
    pendingPractices,
    oneRunningExam,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName('exam_sessions', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('exam_answers', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('exam_sessions', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('attempt_results', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('exam_sessions', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('sync_queue', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('exam_sessions', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('correction_notices', kind: UpdateKind.delete)],
    ),
  ]);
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
typedef $$ExamSessionsTableCreateCompanionBuilder = ExamSessionsCompanion Function({
  required String attemptId,
  required String courseId,
  required String noteCode,
  required String release,
  required String mode,
  required bool demo,
  Value<String?> ownerUid,
  required DateTime startedAt,
  required DateTime endAt,
  required int seenMs,
  Value<int?> bootCount,
  Value<int?> bootMs,
  Value<int?> clockOffsetMs,
  Value<DateTime?> submittedAt,
  required String status,
  required String bundle,
  Value<int> rowid,
});
typedef $$ExamSessionsTableUpdateCompanionBuilder = ExamSessionsCompanion Function({
  Value<String> attemptId,
  Value<String> courseId,
  Value<String> noteCode,
  Value<String> release,
  Value<String> mode,
  Value<bool> demo,
  Value<String?> ownerUid,
  Value<DateTime> startedAt,
  Value<DateTime> endAt,
  Value<int> seenMs,
  Value<int?> bootCount,
  Value<int?> bootMs,
  Value<int?> clockOffsetMs,
  Value<DateTime?> submittedAt,
  Value<String> status,
  Value<String> bundle,
  Value<int> rowid,
});

final class $$ExamSessionsTableReferences extends BaseReferences<_$AppDatabase, $ExamSessionsTable, StoredExam> {
  $$ExamSessionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ExamAnswersTable, List<StoredAnswer>> _examAnswersRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.examAnswers, aliasName: 'exam_sessions__attempt_id__exam_answers__attempt_id');

  $$ExamAnswersTableProcessedTableManager get examAnswersRefs {
    final manager = $$ExamAnswersTableTableManager(
      $_db,
      $_db.examAnswers,
    ).filter((f) => f.attemptId.attemptId.sqlEquals($_itemColumn<String>('attempt_id')!));

    final cache = $_typedResult.readTableOrNull(_examAnswersRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$AttemptResultsTable, List<StoredResult>> _attemptResultsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.attemptResults,
        aliasName: 'exam_sessions__attempt_id__attempt_results__attempt_id',
      );

  $$AttemptResultsTableProcessedTableManager get attemptResultsRefs {
    final manager = $$AttemptResultsTableTableManager(
      $_db,
      $_db.attemptResults,
    ).filter((f) => f.attemptId.attemptId.sqlEquals($_itemColumn<String>('attempt_id')!));

    final cache = $_typedResult.readTableOrNull(_attemptResultsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$SyncQueueTable, List<QueuedAttempt>> _syncQueueRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.syncQueue, aliasName: 'exam_sessions__attempt_id__sync_queue__attempt_id');

  $$SyncQueueTableProcessedTableManager get syncQueueRefs {
    final manager = $$SyncQueueTableTableManager(
      $_db,
      $_db.syncQueue,
    ).filter((f) => f.attemptId.attemptId.sqlEquals($_itemColumn<String>('attempt_id')!));

    final cache = $_typedResult.readTableOrNull(_syncQueueRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$CorrectionNoticesTable, List<StoredCorrectionNotice>> _correctionNoticesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.correctionNotices,
    aliasName: 'exam_sessions__attempt_id__correction_notices__attempt_id',
  );

  $$CorrectionNoticesTableProcessedTableManager get correctionNoticesRefs {
    final manager = $$CorrectionNoticesTableTableManager(
      $_db,
      $_db.correctionNotices,
    ).filter((f) => f.attemptId.attemptId.sqlEquals($_itemColumn<String>('attempt_id')!));

    final cache = $_typedResult.readTableOrNull(_correctionNoticesRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ExamSessionsTableFilterComposer extends Composer<_$AppDatabase, $ExamSessionsTable> {
  $$ExamSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get attemptId =>
      $composableBuilder(column: $table.attemptId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get release =>
      $composableBuilder(column: $table.release, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get mode => $composableBuilder(column: $table.mode, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get demo => $composableBuilder(column: $table.demo, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ownerUid =>
      $composableBuilder(column: $table.ownerUid, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get endAt =>
      $composableBuilder(column: $table.endAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get seenMs =>
      $composableBuilder(column: $table.seenMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get bootCount =>
      $composableBuilder(column: $table.bootCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get bootMs =>
      $composableBuilder(column: $table.bootMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get clockOffsetMs =>
      $composableBuilder(column: $table.clockOffsetMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get submittedAt =>
      $composableBuilder(column: $table.submittedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get bundle =>
      $composableBuilder(column: $table.bundle, builder: (column) => ColumnFilters(column));

  Expression<bool> examAnswersRefs(Expression<bool> Function($$ExamAnswersTableFilterComposer f) f) {
    final $$ExamAnswersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examAnswers,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamAnswersTableFilterComposer(
            $db: $db,
            $table: $db.examAnswers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> attemptResultsRefs(Expression<bool> Function($$AttemptResultsTableFilterComposer f) f) {
    final $$AttemptResultsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.attemptResults,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$AttemptResultsTableFilterComposer(
            $db: $db,
            $table: $db.attemptResults,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> syncQueueRefs(Expression<bool> Function($$SyncQueueTableFilterComposer f) f) {
    final $$SyncQueueTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.syncQueue,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SyncQueueTableFilterComposer(
            $db: $db,
            $table: $db.syncQueue,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> correctionNoticesRefs(Expression<bool> Function($$CorrectionNoticesTableFilterComposer f) f) {
    final $$CorrectionNoticesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.correctionNotices,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CorrectionNoticesTableFilterComposer(
            $db: $db,
            $table: $db.correctionNotices,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamSessionsTableOrderingComposer extends Composer<_$AppDatabase, $ExamSessionsTable> {
  $$ExamSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get attemptId =>
      $composableBuilder(column: $table.attemptId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get release =>
      $composableBuilder(column: $table.release, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get demo =>
      $composableBuilder(column: $table.demo, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ownerUid =>
      $composableBuilder(column: $table.ownerUid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get endAt =>
      $composableBuilder(column: $table.endAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get seenMs =>
      $composableBuilder(column: $table.seenMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get bootCount =>
      $composableBuilder(column: $table.bootCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get bootMs =>
      $composableBuilder(column: $table.bootMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get clockOffsetMs =>
      $composableBuilder(column: $table.clockOffsetMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get submittedAt =>
      $composableBuilder(column: $table.submittedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get bundle =>
      $composableBuilder(column: $table.bundle, builder: (column) => ColumnOrderings(column));
}

class $$ExamSessionsTableAnnotationComposer extends Composer<_$AppDatabase, $ExamSessionsTable> {
  $$ExamSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get attemptId => $composableBuilder(column: $table.attemptId, builder: (column) => column);

  GeneratedColumn<String> get courseId => $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get noteCode => $composableBuilder(column: $table.noteCode, builder: (column) => column);

  GeneratedColumn<String> get release => $composableBuilder(column: $table.release, builder: (column) => column);

  GeneratedColumn<String> get mode => $composableBuilder(column: $table.mode, builder: (column) => column);

  GeneratedColumn<bool> get demo => $composableBuilder(column: $table.demo, builder: (column) => column);

  GeneratedColumn<String> get ownerUid => $composableBuilder(column: $table.ownerUid, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt => $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get endAt => $composableBuilder(column: $table.endAt, builder: (column) => column);

  GeneratedColumn<int> get seenMs => $composableBuilder(column: $table.seenMs, builder: (column) => column);

  GeneratedColumn<int> get bootCount => $composableBuilder(column: $table.bootCount, builder: (column) => column);

  GeneratedColumn<int> get bootMs => $composableBuilder(column: $table.bootMs, builder: (column) => column);

  GeneratedColumn<int> get clockOffsetMs =>
      $composableBuilder(column: $table.clockOffsetMs, builder: (column) => column);

  GeneratedColumn<DateTime> get submittedAt =>
      $composableBuilder(column: $table.submittedAt, builder: (column) => column);

  GeneratedColumn<String> get status => $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get bundle => $composableBuilder(column: $table.bundle, builder: (column) => column);

  Expression<T> examAnswersRefs<T extends Object>(Expression<T> Function($$ExamAnswersTableAnnotationComposer a) f) {
    final $$ExamAnswersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examAnswers,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamAnswersTableAnnotationComposer(
            $db: $db,
            $table: $db.examAnswers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> attemptResultsRefs<T extends Object>(
    Expression<T> Function($$AttemptResultsTableAnnotationComposer a) f,
  ) {
    final $$AttemptResultsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.attemptResults,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$AttemptResultsTableAnnotationComposer(
            $db: $db,
            $table: $db.attemptResults,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> syncQueueRefs<T extends Object>(Expression<T> Function($$SyncQueueTableAnnotationComposer a) f) {
    final $$SyncQueueTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.syncQueue,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$SyncQueueTableAnnotationComposer(
            $db: $db,
            $table: $db.syncQueue,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> correctionNoticesRefs<T extends Object>(
    Expression<T> Function($$CorrectionNoticesTableAnnotationComposer a) f,
  ) {
    final $$CorrectionNoticesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.correctionNotices,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$CorrectionNoticesTableAnnotationComposer(
            $db: $db,
            $table: $db.correctionNotices,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExamSessionsTable,
          StoredExam,
          $$ExamSessionsTableFilterComposer,
          $$ExamSessionsTableOrderingComposer,
          $$ExamSessionsTableAnnotationComposer,
          $$ExamSessionsTableCreateCompanionBuilder,
          $$ExamSessionsTableUpdateCompanionBuilder,
          (StoredExam, $$ExamSessionsTableReferences),
          StoredExam,
          PrefetchHooks Function({
            bool examAnswersRefs,
            bool attemptResultsRefs,
            bool syncQueueRefs,
            bool correctionNoticesRefs,
          })
        > {
  $$ExamSessionsTableTableManager(_$AppDatabase db, $ExamSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ExamSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ExamSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ExamSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> attemptId = const Value.absent(),
                Value<String> courseId = const Value.absent(),
                Value<String> noteCode = const Value.absent(),
                Value<String> release = const Value.absent(),
                Value<String> mode = const Value.absent(),
                Value<bool> demo = const Value.absent(),
                Value<String?> ownerUid = const Value.absent(),
                Value<DateTime> startedAt = const Value.absent(),
                Value<DateTime> endAt = const Value.absent(),
                Value<int> seenMs = const Value.absent(),
                Value<int?> bootCount = const Value.absent(),
                Value<int?> bootMs = const Value.absent(),
                Value<int?> clockOffsetMs = const Value.absent(),
                Value<DateTime?> submittedAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> bundle = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExamSessionsCompanion(
                attemptId: attemptId,
                courseId: courseId,
                noteCode: noteCode,
                release: release,
                mode: mode,
                demo: demo,
                ownerUid: ownerUid,
                startedAt: startedAt,
                endAt: endAt,
                seenMs: seenMs,
                bootCount: bootCount,
                bootMs: bootMs,
                clockOffsetMs: clockOffsetMs,
                submittedAt: submittedAt,
                status: status,
                bundle: bundle,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String attemptId,
                required String courseId,
                required String noteCode,
                required String release,
                required String mode,
                required bool demo,
                Value<String?> ownerUid = const Value.absent(),
                required DateTime startedAt,
                required DateTime endAt,
                required int seenMs,
                Value<int?> bootCount = const Value.absent(),
                Value<int?> bootMs = const Value.absent(),
                Value<int?> clockOffsetMs = const Value.absent(),
                Value<DateTime?> submittedAt = const Value.absent(),
                required String status,
                required String bundle,
                Value<int> rowid = const Value.absent(),
              }) => ExamSessionsCompanion.insert(
                attemptId: attemptId,
                courseId: courseId,
                noteCode: noteCode,
                release: release,
                mode: mode,
                demo: demo,
                ownerUid: ownerUid,
                startedAt: startedAt,
                endAt: endAt,
                seenMs: seenMs,
                bootCount: bootCount,
                bootMs: bootMs,
                clockOffsetMs: clockOffsetMs,
                submittedAt: submittedAt,
                status: status,
                bundle: bundle,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable<$ExamSessionsTable, StoredExam>(table), $$ExamSessionsTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                examAnswersRefs = false,
                attemptResultsRefs = false,
                syncQueueRefs = false,
                correctionNoticesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (examAnswersRefs) db.examAnswers,
                    if (attemptResultsRefs) db.attemptResults,
                    if (syncQueueRefs) db.syncQueue,
                    if (correctionNoticesRefs) db.correctionNotices,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (examAnswersRefs)
                        await $_getPrefetchedDataByColumns<
                          StoredExam,
                          $ExamSessionsTable,
                          StoredAnswer,
                          $ExamAnswersTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamSessionsTableReferences._examAnswersRefsTable(db),
                          managerFromTypedResult: (p0) => $$ExamSessionsTableReferences(db, table, p0).examAnswersRefs,
                          currentColumn: 'attempt_id',
                          referencedColumn: 'attempt_id',
                          typedResults: items,
                        ),
                      if (attemptResultsRefs)
                        await $_getPrefetchedDataByColumns<
                          StoredExam,
                          $ExamSessionsTable,
                          StoredResult,
                          $AttemptResultsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamSessionsTableReferences._attemptResultsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamSessionsTableReferences(db, table, p0).attemptResultsRefs,
                          currentColumn: 'attempt_id',
                          referencedColumn: 'attempt_id',
                          typedResults: items,
                        ),
                      if (syncQueueRefs)
                        await $_getPrefetchedDataByColumns<
                          StoredExam,
                          $ExamSessionsTable,
                          QueuedAttempt,
                          $SyncQueueTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamSessionsTableReferences._syncQueueRefsTable(db),
                          managerFromTypedResult: (p0) => $$ExamSessionsTableReferences(db, table, p0).syncQueueRefs,
                          currentColumn: 'attempt_id',
                          referencedColumn: 'attempt_id',
                          typedResults: items,
                        ),
                      if (correctionNoticesRefs)
                        await $_getPrefetchedDataByColumns<
                          StoredExam,
                          $ExamSessionsTable,
                          StoredCorrectionNotice,
                          $CorrectionNoticesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamSessionsTableReferences._correctionNoticesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamSessionsTableReferences(db, table, p0).correctionNoticesRefs,
                          currentColumn: 'attempt_id',
                          referencedColumn: 'attempt_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ExamSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExamSessionsTable,
      StoredExam,
      $$ExamSessionsTableFilterComposer,
      $$ExamSessionsTableOrderingComposer,
      $$ExamSessionsTableAnnotationComposer,
      $$ExamSessionsTableCreateCompanionBuilder,
      $$ExamSessionsTableUpdateCompanionBuilder,
      (StoredExam, $$ExamSessionsTableReferences),
      StoredExam,
      PrefetchHooks Function({
        bool examAnswersRefs,
        bool attemptResultsRefs,
        bool syncQueueRefs,
        bool correctionNoticesRefs,
      })
    >;
typedef $$ExamAnswersTableCreateCompanionBuilder = ExamAnswersCompanion Function({
  required String attemptId,
  required String questionId,
  Value<String?> choice,
  required bool flagged,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$ExamAnswersTableUpdateCompanionBuilder = ExamAnswersCompanion Function({
  Value<String> attemptId,
  Value<String> questionId,
  Value<String?> choice,
  Value<bool> flagged,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$ExamAnswersTableReferences extends BaseReferences<_$AppDatabase, $ExamAnswersTable, StoredAnswer> {
  $$ExamAnswersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamSessionsTable _attemptIdTable(_$AppDatabase db) =>
      db.examSessions.createAlias('exam_answers__attempt_id__exam_sessions__attempt_id');

  $$ExamSessionsTableProcessedTableManager get attemptId {
    final $_column = $_itemColumn<String>('attempt_id')!;

    final manager = $$ExamSessionsTableTableManager(
      $_db,
      $_db.examSessions,
    ).filter((f) => f.attemptId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_attemptIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$ExamAnswersTableFilterComposer extends Composer<_$AppDatabase, $ExamAnswersTable> {
  $$ExamAnswersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get questionId =>
      $composableBuilder(column: $table.questionId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get choice =>
      $composableBuilder(column: $table.choice, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get flagged =>
      $composableBuilder(column: $table.flagged, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ExamSessionsTableFilterComposer get attemptId {
    final $$ExamSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableFilterComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamAnswersTableOrderingComposer extends Composer<_$AppDatabase, $ExamAnswersTable> {
  $$ExamAnswersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get questionId =>
      $composableBuilder(column: $table.questionId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get choice =>
      $composableBuilder(column: $table.choice, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get flagged =>
      $composableBuilder(column: $table.flagged, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ExamSessionsTableOrderingComposer get attemptId {
    final $$ExamSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamAnswersTableAnnotationComposer extends Composer<_$AppDatabase, $ExamAnswersTable> {
  $$ExamAnswersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get questionId => $composableBuilder(column: $table.questionId, builder: (column) => column);

  GeneratedColumn<String> get choice => $composableBuilder(column: $table.choice, builder: (column) => column);

  GeneratedColumn<bool> get flagged => $composableBuilder(column: $table.flagged, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ExamSessionsTableAnnotationComposer get attemptId {
    final $$ExamSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamAnswersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExamAnswersTable,
          StoredAnswer,
          $$ExamAnswersTableFilterComposer,
          $$ExamAnswersTableOrderingComposer,
          $$ExamAnswersTableAnnotationComposer,
          $$ExamAnswersTableCreateCompanionBuilder,
          $$ExamAnswersTableUpdateCompanionBuilder,
          (StoredAnswer, $$ExamAnswersTableReferences),
          StoredAnswer,
          PrefetchHooks Function({bool attemptId})
        > {
  $$ExamAnswersTableTableManager(_$AppDatabase db, $ExamAnswersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$ExamAnswersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$ExamAnswersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$ExamAnswersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> attemptId = const Value.absent(),
                Value<String> questionId = const Value.absent(),
                Value<String?> choice = const Value.absent(),
                Value<bool> flagged = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExamAnswersCompanion(
                attemptId: attemptId,
                questionId: questionId,
                choice: choice,
                flagged: flagged,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String attemptId,
                required String questionId,
                Value<String?> choice = const Value.absent(),
                required bool flagged,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ExamAnswersCompanion.insert(
                attemptId: attemptId,
                questionId: questionId,
                choice: choice,
                flagged: flagged,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable<$ExamAnswersTable, StoredAnswer>(table), $$ExamAnswersTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({attemptId = false}) {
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
                    if (attemptId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.attemptId,
                        referencedTable: $$ExamAnswersTableReferences._attemptIdTable(db),
                        referencedColumn: $$ExamAnswersTableReferences._attemptIdTable(db).attemptId,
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

typedef $$ExamAnswersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExamAnswersTable,
      StoredAnswer,
      $$ExamAnswersTableFilterComposer,
      $$ExamAnswersTableOrderingComposer,
      $$ExamAnswersTableAnnotationComposer,
      $$ExamAnswersTableCreateCompanionBuilder,
      $$ExamAnswersTableUpdateCompanionBuilder,
      (StoredAnswer, $$ExamAnswersTableReferences),
      StoredAnswer,
      PrefetchHooks Function({bool attemptId})
    >;
typedef $$AttemptResultsTableCreateCompanionBuilder = AttemptResultsCompanion Function({
  required String attemptId,
  required String resultJson,
  required String source,
  Value<int> rowid,
});
typedef $$AttemptResultsTableUpdateCompanionBuilder = AttemptResultsCompanion Function({
  Value<String> attemptId,
  Value<String> resultJson,
  Value<String> source,
  Value<int> rowid,
});

final class $$AttemptResultsTableReferences extends BaseReferences<_$AppDatabase, $AttemptResultsTable, StoredResult> {
  $$AttemptResultsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamSessionsTable _attemptIdTable(_$AppDatabase db) =>
      db.examSessions.createAlias('attempt_results__attempt_id__exam_sessions__attempt_id');

  $$ExamSessionsTableProcessedTableManager get attemptId {
    final $_column = $_itemColumn<String>('attempt_id')!;

    final manager = $$ExamSessionsTableTableManager(
      $_db,
      $_db.examSessions,
    ).filter((f) => f.attemptId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_attemptIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$AttemptResultsTableFilterComposer extends Composer<_$AppDatabase, $AttemptResultsTable> {
  $$AttemptResultsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get resultJson =>
      $composableBuilder(column: $table.resultJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  $$ExamSessionsTableFilterComposer get attemptId {
    final $$ExamSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableFilterComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptResultsTableOrderingComposer extends Composer<_$AppDatabase, $AttemptResultsTable> {
  $$AttemptResultsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get resultJson =>
      $composableBuilder(column: $table.resultJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  $$ExamSessionsTableOrderingComposer get attemptId {
    final $$ExamSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptResultsTableAnnotationComposer extends Composer<_$AppDatabase, $AttemptResultsTable> {
  $$AttemptResultsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get resultJson => $composableBuilder(column: $table.resultJson, builder: (column) => column);

  GeneratedColumn<String> get source => $composableBuilder(column: $table.source, builder: (column) => column);

  $$ExamSessionsTableAnnotationComposer get attemptId {
    final $$ExamSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptResultsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AttemptResultsTable,
          StoredResult,
          $$AttemptResultsTableFilterComposer,
          $$AttemptResultsTableOrderingComposer,
          $$AttemptResultsTableAnnotationComposer,
          $$AttemptResultsTableCreateCompanionBuilder,
          $$AttemptResultsTableUpdateCompanionBuilder,
          (StoredResult, $$AttemptResultsTableReferences),
          StoredResult,
          PrefetchHooks Function({bool attemptId})
        > {
  $$AttemptResultsTableTableManager(_$AppDatabase db, $AttemptResultsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$AttemptResultsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$AttemptResultsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$AttemptResultsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> attemptId = const Value.absent(),
            Value<String> resultJson = const Value.absent(),
            Value<String> source = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AttemptResultsCompanion(attemptId: attemptId, resultJson: resultJson, source: source, rowid: rowid),
          createCompanionCallback:
              ({
                required String attemptId,
                required String resultJson,
                required String source,
                Value<int> rowid = const Value.absent(),
              }) => AttemptResultsCompanion.insert(
                attemptId: attemptId,
                resultJson: resultJson,
                source: source,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttemptResultsTable, StoredResult>(table),
                  $$AttemptResultsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({attemptId = false}) {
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
                    if (attemptId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.attemptId,
                        referencedTable: $$AttemptResultsTableReferences._attemptIdTable(db),
                        referencedColumn: $$AttemptResultsTableReferences._attemptIdTable(db).attemptId,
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

typedef $$AttemptResultsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AttemptResultsTable,
      StoredResult,
      $$AttemptResultsTableFilterComposer,
      $$AttemptResultsTableOrderingComposer,
      $$AttemptResultsTableAnnotationComposer,
      $$AttemptResultsTableCreateCompanionBuilder,
      $$AttemptResultsTableUpdateCompanionBuilder,
      (StoredResult, $$AttemptResultsTableReferences),
      StoredResult,
      PrefetchHooks Function({bool attemptId})
    >;
typedef $$SyncQueueTableCreateCompanionBuilder = SyncQueueCompanion Function({
  Value<int> id,
  required String kind,
  required String attemptId,
  required String payload,
  required int tries,
  required DateTime nextTryAt,
  Value<String?> lastErrorCode,
});
typedef $$SyncQueueTableUpdateCompanionBuilder = SyncQueueCompanion Function({
  Value<int> id,
  Value<String> kind,
  Value<String> attemptId,
  Value<String> payload,
  Value<int> tries,
  Value<DateTime> nextTryAt,
  Value<String?> lastErrorCode,
});

final class $$SyncQueueTableReferences extends BaseReferences<_$AppDatabase, $SyncQueueTable, QueuedAttempt> {
  $$SyncQueueTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamSessionsTable _attemptIdTable(_$AppDatabase db) =>
      db.examSessions.createAlias('sync_queue__attempt_id__exam_sessions__attempt_id');

  $$ExamSessionsTableProcessedTableManager get attemptId {
    final $_column = $_itemColumn<String>('attempt_id')!;

    final manager = $$ExamSessionsTableTableManager(
      $_db,
      $_db.examSessions,
    ).filter((f) => f.attemptId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_attemptIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$SyncQueueTableFilterComposer extends Composer<_$AppDatabase, $SyncQueueTable> {
  $$SyncQueueTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get tries => $composableBuilder(column: $table.tries, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get nextTryAt =>
      $composableBuilder(column: $table.nextTryAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lastErrorCode =>
      $composableBuilder(column: $table.lastErrorCode, builder: (column) => ColumnFilters(column));

  $$ExamSessionsTableFilterComposer get attemptId {
    final $$ExamSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableFilterComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SyncQueueTableOrderingComposer extends Composer<_$AppDatabase, $SyncQueueTable> {
  $$SyncQueueTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get tries =>
      $composableBuilder(column: $table.tries, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get nextTryAt =>
      $composableBuilder(column: $table.nextTryAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastErrorCode =>
      $composableBuilder(column: $table.lastErrorCode, builder: (column) => ColumnOrderings(column));

  $$ExamSessionsTableOrderingComposer get attemptId {
    final $$ExamSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SyncQueueTableAnnotationComposer extends Composer<_$AppDatabase, $SyncQueueTable> {
  $$SyncQueueTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get payload => $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<int> get tries => $composableBuilder(column: $table.tries, builder: (column) => column);

  GeneratedColumn<DateTime> get nextTryAt => $composableBuilder(column: $table.nextTryAt, builder: (column) => column);

  GeneratedColumn<String> get lastErrorCode =>
      $composableBuilder(column: $table.lastErrorCode, builder: (column) => column);

  $$ExamSessionsTableAnnotationComposer get attemptId {
    final $$ExamSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SyncQueueTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncQueueTable,
          QueuedAttempt,
          $$SyncQueueTableFilterComposer,
          $$SyncQueueTableOrderingComposer,
          $$SyncQueueTableAnnotationComposer,
          $$SyncQueueTableCreateCompanionBuilder,
          $$SyncQueueTableUpdateCompanionBuilder,
          (QueuedAttempt, $$SyncQueueTableReferences),
          QueuedAttempt,
          PrefetchHooks Function({bool attemptId})
        > {
  $$SyncQueueTableTableManager(_$AppDatabase db, $SyncQueueTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SyncQueueTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SyncQueueTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SyncQueueTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> attemptId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> tries = const Value.absent(),
                Value<DateTime> nextTryAt = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
              }) => SyncQueueCompanion(
                id: id,
                kind: kind,
                attemptId: attemptId,
                payload: payload,
                tries: tries,
                nextTryAt: nextTryAt,
                lastErrorCode: lastErrorCode,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String kind,
                required String attemptId,
                required String payload,
                required int tries,
                required DateTime nextTryAt,
                Value<String?> lastErrorCode = const Value.absent(),
              }) => SyncQueueCompanion.insert(
                id: id,
                kind: kind,
                attemptId: attemptId,
                payload: payload,
                tries: tries,
                nextTryAt: nextTryAt,
                lastErrorCode: lastErrorCode,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (e.readTable<$SyncQueueTable, QueuedAttempt>(table), $$SyncQueueTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({attemptId = false}) {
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
                    if (attemptId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.attemptId,
                        referencedTable: $$SyncQueueTableReferences._attemptIdTable(db),
                        referencedColumn: $$SyncQueueTableReferences._attemptIdTable(db).attemptId,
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

typedef $$SyncQueueTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncQueueTable,
      QueuedAttempt,
      $$SyncQueueTableFilterComposer,
      $$SyncQueueTableOrderingComposer,
      $$SyncQueueTableAnnotationComposer,
      $$SyncQueueTableCreateCompanionBuilder,
      $$SyncQueueTableUpdateCompanionBuilder,
      (QueuedAttempt, $$SyncQueueTableReferences),
      QueuedAttempt,
      PrefetchHooks Function({bool attemptId})
    >;
typedef $$CorrectionNoticesTableCreateCompanionBuilder = CorrectionNoticesCompanion Function({
  required String attemptId,
  required String courseId,
  required String noteCode,
  required String oldMark,
  required String newMark,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$CorrectionNoticesTableUpdateCompanionBuilder = CorrectionNoticesCompanion Function({
  Value<String> attemptId,
  Value<String> courseId,
  Value<String> noteCode,
  Value<String> oldMark,
  Value<String> newMark,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

final class $$CorrectionNoticesTableReferences
    extends BaseReferences<_$AppDatabase, $CorrectionNoticesTable, StoredCorrectionNotice> {
  $$CorrectionNoticesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamSessionsTable _attemptIdTable(_$AppDatabase db) =>
      db.examSessions.createAlias('correction_notices__attempt_id__exam_sessions__attempt_id');

  $$ExamSessionsTableProcessedTableManager get attemptId {
    final $_column = $_itemColumn<String>('attempt_id')!;

    final manager = $$ExamSessionsTableTableManager(
      $_db,
      $_db.examSessions,
    ).filter((f) => f.attemptId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_attemptIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$CorrectionNoticesTableFilterComposer extends Composer<_$AppDatabase, $CorrectionNoticesTable> {
  $$CorrectionNoticesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get oldMark =>
      $composableBuilder(column: $table.oldMark, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get newMark =>
      $composableBuilder(column: $table.newMark, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $$ExamSessionsTableFilterComposer get attemptId {
    final $$ExamSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableFilterComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CorrectionNoticesTableOrderingComposer extends Composer<_$AppDatabase, $CorrectionNoticesTable> {
  $$CorrectionNoticesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get noteCode =>
      $composableBuilder(column: $table.noteCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get oldMark =>
      $composableBuilder(column: $table.oldMark, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get newMark =>
      $composableBuilder(column: $table.newMark, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $$ExamSessionsTableOrderingComposer get attemptId {
    final $$ExamSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CorrectionNoticesTableAnnotationComposer extends Composer<_$AppDatabase, $CorrectionNoticesTable> {
  $$CorrectionNoticesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get courseId => $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get noteCode => $composableBuilder(column: $table.noteCode, builder: (column) => column);

  GeneratedColumn<String> get oldMark => $composableBuilder(column: $table.oldMark, builder: (column) => column);

  GeneratedColumn<String> get newMark => $composableBuilder(column: $table.newMark, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$ExamSessionsTableAnnotationComposer get attemptId {
    final $$ExamSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.examSessions,
      getReferencedColumn: (t) => t.attemptId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$ExamSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.examSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CorrectionNoticesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CorrectionNoticesTable,
          StoredCorrectionNotice,
          $$CorrectionNoticesTableFilterComposer,
          $$CorrectionNoticesTableOrderingComposer,
          $$CorrectionNoticesTableAnnotationComposer,
          $$CorrectionNoticesTableCreateCompanionBuilder,
          $$CorrectionNoticesTableUpdateCompanionBuilder,
          (StoredCorrectionNotice, $$CorrectionNoticesTableReferences),
          StoredCorrectionNotice,
          PrefetchHooks Function({bool attemptId})
        > {
  $$CorrectionNoticesTableTableManager(_$AppDatabase db, $CorrectionNoticesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$CorrectionNoticesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$CorrectionNoticesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$CorrectionNoticesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> attemptId = const Value.absent(),
                Value<String> courseId = const Value.absent(),
                Value<String> noteCode = const Value.absent(),
                Value<String> oldMark = const Value.absent(),
                Value<String> newMark = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CorrectionNoticesCompanion(
                attemptId: attemptId,
                courseId: courseId,
                noteCode: noteCode,
                oldMark: oldMark,
                newMark: newMark,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String attemptId,
                required String courseId,
                required String noteCode,
                required String oldMark,
                required String newMark,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => CorrectionNoticesCompanion.insert(
                attemptId: attemptId,
                courseId: courseId,
                noteCode: noteCode,
                oldMark: oldMark,
                newMark: newMark,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CorrectionNoticesTable, StoredCorrectionNotice>(table),
                  $$CorrectionNoticesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({attemptId = false}) {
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
                    if (attemptId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.attemptId,
                        referencedTable: $$CorrectionNoticesTableReferences._attemptIdTable(db),
                        referencedColumn: $$CorrectionNoticesTableReferences._attemptIdTable(db).attemptId,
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

typedef $$CorrectionNoticesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CorrectionNoticesTable,
      StoredCorrectionNotice,
      $$CorrectionNoticesTableFilterComposer,
      $$CorrectionNoticesTableOrderingComposer,
      $$CorrectionNoticesTableAnnotationComposer,
      $$CorrectionNoticesTableCreateCompanionBuilder,
      $$CorrectionNoticesTableUpdateCompanionBuilder,
      (StoredCorrectionNotice, $$CorrectionNoticesTableReferences),
      StoredCorrectionNotice,
      PrefetchHooks Function({bool attemptId})
    >;
typedef $$PendingPracticesTableCreateCompanionBuilder = PendingPracticesCompanion Function({
  Value<int> id,
  Value<String?> ownerUid,
  required String payload,
});
typedef $$PendingPracticesTableUpdateCompanionBuilder = PendingPracticesCompanion Function({
  Value<int> id,
  Value<String?> ownerUid,
  Value<String> payload,
});

class $$PendingPracticesTableFilterComposer extends Composer<_$AppDatabase, $PendingPracticesTable> {
  $$PendingPracticesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ownerUid =>
      $composableBuilder(column: $table.ownerUid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => ColumnFilters(column));
}

class $$PendingPracticesTableOrderingComposer extends Composer<_$AppDatabase, $PendingPracticesTable> {
  $$PendingPracticesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ownerUid =>
      $composableBuilder(column: $table.ownerUid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => ColumnOrderings(column));
}

class $$PendingPracticesTableAnnotationComposer extends Composer<_$AppDatabase, $PendingPracticesTable> {
  $$PendingPracticesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get ownerUid => $composableBuilder(column: $table.ownerUid, builder: (column) => column);

  GeneratedColumn<String> get payload => $composableBuilder(column: $table.payload, builder: (column) => column);
}

class $$PendingPracticesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PendingPracticesTable,
          PendingPractice,
          $$PendingPracticesTableFilterComposer,
          $$PendingPracticesTableOrderingComposer,
          $$PendingPracticesTableAnnotationComposer,
          $$PendingPracticesTableCreateCompanionBuilder,
          $$PendingPracticesTableUpdateCompanionBuilder,
          (PendingPractice, BaseReferences<_$AppDatabase, $PendingPracticesTable, PendingPractice>),
          PendingPractice,
          PrefetchHooks Function()
        > {
  $$PendingPracticesTableTableManager(_$AppDatabase db, $PendingPracticesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$PendingPracticesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$PendingPracticesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$PendingPracticesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String?> ownerUid = const Value.absent(),
            Value<String> payload = const Value.absent(),
          }) => PendingPracticesCompanion(id: id, ownerUid: ownerUid, payload: payload),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String?> ownerUid = const Value.absent(),
            required String payload,
          }) => PendingPracticesCompanion.insert(id: id, ownerUid: ownerUid, payload: payload),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PendingPracticesTable, PendingPractice>(table),
                  BaseReferences<_$AppDatabase, $PendingPracticesTable, PendingPractice>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PendingPracticesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PendingPracticesTable,
      PendingPractice,
      $$PendingPracticesTableFilterComposer,
      $$PendingPracticesTableOrderingComposer,
      $$PendingPracticesTableAnnotationComposer,
      $$PendingPracticesTableCreateCompanionBuilder,
      $$PendingPracticesTableUpdateCompanionBuilder,
      (PendingPractice, BaseReferences<_$AppDatabase, $PendingPracticesTable, PendingPractice>),
      PendingPractice,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$BundlesTableTableManager get bundles => $$BundlesTableTableManager(_db, _db.bundles);
  $$CatalogCacheTableTableManager get catalogCache => $$CatalogCacheTableTableManager(_db, _db.catalogCache);
  $$PreferencesTableTableManager get preferences => $$PreferencesTableTableManager(_db, _db.preferences);
  $$ExamSessionsTableTableManager get examSessions => $$ExamSessionsTableTableManager(_db, _db.examSessions);
  $$ExamAnswersTableTableManager get examAnswers => $$ExamAnswersTableTableManager(_db, _db.examAnswers);
  $$AttemptResultsTableTableManager get attemptResults => $$AttemptResultsTableTableManager(_db, _db.attemptResults);
  $$SyncQueueTableTableManager get syncQueue => $$SyncQueueTableTableManager(_db, _db.syncQueue);
  $$CorrectionNoticesTableTableManager get correctionNotices =>
      $$CorrectionNoticesTableTableManager(_db, _db.correctionNotices);
  $$PendingPracticesTableTableManager get pendingPractices =>
      $$PendingPracticesTableTableManager(_db, _db.pendingPractices);
}
