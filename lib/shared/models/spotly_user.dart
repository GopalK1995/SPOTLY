/// A signed-in Spotly user.
///
/// Named [SpotlyUser] rather than `User` because `supabase_flutter` exports
/// its own `User`; keeping the names distinct avoids an import alias at
/// every call site. Pure Dart — no package imports — so feature code and
/// tests can use it freely.
class SpotlyUser {
  final String id;
  final String displayName;
  final String? photoUrl;
  final DateTime createdAt;

  const SpotlyUser({
    required this.id,
    required this.displayName,
    this.photoUrl,
    required this.createdAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpotlyUser &&
          other.id == id &&
          other.displayName == displayName &&
          other.photoUrl == photoUrl &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, displayName, photoUrl, createdAt);

  @override
  String toString() => 'SpotlyUser($id, $displayName)';
}
