import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class Users extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get profilePhoto => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class SpeciesTable extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text()();
  TextColumn get rarity => text()();
  TextColumn get icon => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  @override
  Set<Column> get primaryKey => {id};
}

// Named explicitly to avoid colliding with the pure-Dart domain model
// `Animal` in lib/shared/models/animal.dart. Drift would otherwise generate
// a row class called `Animal` for this table, which is a distinct type from
// the domain model of the same name. Task 5 (and any file that needs both)
// must import the domain model under a prefix, e.g.:
//   import '../../shared/models/animal.dart' as domain;
// and refer to the Drift row as `AnimalRow`.
@DataClassName('AnimalRow')
class Animals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get speciesId => text()();
  TextColumn get description => text().nullable()();
  TextColumn get primaryPhoto => text()();
  TextColumn get createdBy => text()();
  RealColumn get approxLat => real()();
  RealColumn get approxLng => real()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get sightingCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastSeenAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SightingRow')
class Sightings extends Table {
  TextColumn get id => text()();
  TextColumn get animalId => text()();
  TextColumn get userId => text()();
  TextColumn get photo => text().nullable()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  TextColumn get healthObservation => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get observedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class AnimalCharacteristics extends Table {
  TextColumn get id => text()();
  TextColumn get animalId => text()();
  TextColumn get type => text()();
  TextColumn get value => text()();
  TextColumn get createdBy => text()();
  @override
  Set<Column> get primaryKey => {id};
}

class Badges extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text()();
  TextColumn get icon => text()();
  TextColumn get criteria => text()();
  @override
  Set<Column> get primaryKey => {id};
}

class UserBadges extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get badgeId => text()();
  DateTimeColumn get earnedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class Friends extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get friendUserId => text()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class Reports extends Table {
  TextColumn get id => text()();
  TextColumn get reporterId => text()();
  TextColumn get targetType => text()();
  TextColumn get targetId => text()();
  TextColumn get reason => text()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class PendingUploads extends Table {
  TextColumn get id => text()();
  TextColumn get payloadType => text()();
  TextColumn get payloadJson => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class SyncState extends Table {
  TextColumn get entity => text()();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {entity};
}

@DriftDatabase(
  tables: [
    Users,
    SpeciesTable,
    Animals,
    Sightings,
    AnimalCharacteristics,
    Badges,
    UserBadges,
    Friends,
    Reports,
    PendingUploads,
    SyncState,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'spotly'));
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;
}
