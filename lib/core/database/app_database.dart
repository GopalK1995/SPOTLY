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

  /// The collection shelf this species sits on: Dog, Cat, Bird, Insect,
  /// Other. Distinct from [category], which is the taxonomic class — a cow and
  /// a street dog are both Mammals and belong on different shelves.
  ///
  /// Named `groupName` because GROUP is an SQL keyword, and a column literally
  /// called `group` depends on every generated statement quoting it.
  ///
  /// Nullable: a migration cannot add a NOT NULL column to a table that
  /// already has rows without a default, and the seed fills it on the next
  /// launch anyway.
  TextColumn get groupName => text().nullable()();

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

  /// Where this animal was discovered, as a locality — "Basavanagudi".
  ///
  /// Resolved once at capture and never again; the collection reads this
  /// string rather than geocoding, so it works offline. Null when the device
  /// had no connectivity at capture, which is a normal case and not an error.
  ///
  /// Derived from the *approximate* position, never the exact one (§22).
  TextColumn get discoveryPlace => text().nullable()();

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

// Named explicitly for the same reason as AnimalRow and SightingRow: Drift
// would otherwise generate a row class called `Friend`, colliding with the
// pure-Dart domain model in lib/shared/models/friend.dart.
@DataClassName('FriendRow')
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

/// Local writes that have not reached the server yet.
///
/// Appended to in the SAME transaction as the write it describes. That
/// boundary is the whole point: a capture that succeeds locally and then loses
/// signal must still be queued, and a capture that fails locally must not be.
/// Enqueuing afterwards, outside the transaction, is how those two facts come
/// apart.
///
/// A failed row stays put with [attempts] incremented, so the table is a
/// record of what has not happened yet rather than a log of what was tried.
class SyncOutbox extends Table {
  TextColumn get id => text()();

  /// 'animal', 'sighting', 'user', 'friendship', 'user_badge'.
  TextColumn get entity => text()();

  /// The row's own id, which is what makes a retry an upsert rather than a
  /// duplicate.
  TextColumn get entityId => text()();

  /// 'upsert' or 'delete'.
  TextColumn get op => text()();

  /// The row as JSON, captured at enqueue time.
  ///
  /// A snapshot rather than a pointer to the live row: the queue describes
  /// what happened, and re-reading the row at drain time would silently
  /// rewrite history if it changed in between.
  TextColumn get payload => text()();

  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Every XP and seed a user has ever earned, one row per event.
///
/// A ledger rather than two running totals on the user row, for three
/// reasons that each cost something to learn elsewhere:
///
/// 1. **A total is unrepairable.** If a bug awards XP twice, a counter has no
///    way back; a ledger has a duplicate row you can see and delete.
/// 2. **[id] is derived from what caused it**, so awarding the same thing
///    twice writes the same primary key and the second write is a no-op. That
///    is what makes "+20 XP for confirming this sighting" safe to call from a
///    retry, a resync, or a double tap.
/// 3. The profile screen wants a history ("where did this week's XP come
///    from"), and a counter cannot answer it.
///
/// Append-only. Nothing in the app updates or deletes a row here.
class RewardLedger extends Table {
  /// Deterministic: `'<currency>:<reason>:<refId>'`. See [SpotlyRewards].
  TextColumn get id => text()();
  TextColumn get userId => text()();

  /// 'xp' or 'seed'. One table rather than two: the shape is identical and
  /// the sum is the same query with a different WHERE.
  TextColumn get currency => text()();

  IntColumn get amount => integer()();

  /// Why it was earned: 'discovery', 'confirmation', 'quest', 'badge',
  /// 'streak'. Shown to the user, so it is a closed set, not free text.
  TextColumn get reason => text()();

  /// What earned it -- an animal id, sighting id, quest id, badge id. Part of
  /// the primary key through [id], which is what makes awards idempotent.
  TextColumn get refId => text().nullable()();

  DateTimeColumn get earnedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One row per local calendar day the user did something.
///
/// The streak reads this, and nothing else. Deriving it from sighting
/// timestamps instead would mean recomputing local calendar days from UTC
/// instants on every profile build, across a timezone the user may have
/// travelled through -- see [CalendarDay] for why that arithmetic is a trap.
/// Writing the day down once, at the moment it happens, in the zone the phone
/// was actually in, is both cheaper and correct.
class DailyActivity extends Table {
  TextColumn get userId => text()();

  /// `YYYY-MM-DD`, local. Text so it sorts as a date and reads as one.
  TextColumn get day => text()();

  IntColumn get finds => integer().withDefault(const Constant(0))();
  IntColumn get confirms => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {userId, day};
}

/// The three quests offered on a given day, and their progress.
///
/// Rows, not computed on the fly, because a quest the user has half finished
/// has to survive a restart, and because "they expire quietly" means an old
/// day's unfinished quests stay in the table as history rather than being
/// deleted at midnight.
@DataClassName('QuestRow')
class Quests extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();

  /// The day it belongs to, `YYYY-MM-DD`. A quest from an earlier day is
  /// over, whatever its progress.
  TextColumn get day => text()();

  /// 'find', 'confirm', 'new_area', 'category'.
  TextColumn get kind => text()();

  /// The category or area this quest is about, when its [kind] needs one.
  TextColumn get subject => text().nullable()();

  IntColumn get target => integer()();
  IntColumn get progress => integer().withDefault(const Constant(0))();
  IntColumn get xpReward => integer()();
  IntColumn get seedReward => integer()();

  /// When the reward was taken. Null means earned-but-unclaimed, which is a
  /// different screen state from unfinished.
  DateTimeColumn get claimedAt => dateTime().nullable()();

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
    SyncOutbox,
    Animals,
    Sightings,
    AnimalCharacteristics,
    Badges,
    UserBadges,
    Friends,
    Reports,
    PendingUploads,
    SyncState,
    RewardLedger,
    DailyActivity,
    Quests,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'spotly'));
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 4;

  /// Spotly's first migration.
  ///
  /// There was no strategy at all before Phase 5 — `onCreate` was implicit and
  /// nothing had ever upgraded. Phase 4 deliberately avoided forcing one,
  /// leaving a dead column in place instead; Phase 5's collection needs two
  /// new columns and cannot.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // `from < 2` rather than `from == 1`: a database that skipped a release
      // still needs these columns. Guarding on equality is how a migration
      // silently does nothing.
      if (from < 2) {
        await m.addColumn(speciesTable, speciesTable.groupName);
        await m.addColumn(animals, animals.discoveryPlace);
      }
      // Phase 8. Created rather than altered: the outbox is a new table, and
      // an install upgrading from 1 gets it here having never seen it.
      if (from < 3) {
        await m.createTable(syncOutbox);
      }
      // The gamification ledger. Three new tables, so created rather than
      // altered; an install upgrading from any earlier version lands here
      // having never seen them.
      if (from < 4) {
        await m.createTable(rewardLedger);
        await m.createTable(dailyActivity);
        await m.createTable(quests);
      }
    },
    // SQLite does not enforce foreign keys unless asked, per connection, and
    // the default is OFF.
    //
    // This schema declares none today -- `animalId` is a plain text column --
    // so right now the pragma changes nothing. It is set anyway so that the
    // first `references()` anyone adds is actually enforced rather than
    // decorative, which is the trap the default-off behaviour sets.
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
