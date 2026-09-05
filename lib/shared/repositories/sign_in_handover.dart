import '../models/spotly_user.dart';

/// The one-time work that happens the first time a user signs in on a
/// device. Pure Dart so feature code can depend on it; implemented by
/// `FirstSignInHandover` in `lib/core/auth/`, which owns the database.
///
/// This interface exists for a specific reason: the sign-in screen has to
/// trigger the handover, but the implementation imports Drift. A feature
/// file importing it directly would breach the layering rule *and* slip
/// past `test/architecture_test.dart`, because the offending import string
/// would read `package:spotly/core/...` rather than `package:drift`.
abstract interface class SignInHandover {
  Future<void> run(SpotlyUser user);
}
