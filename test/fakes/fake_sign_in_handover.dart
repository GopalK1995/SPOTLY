import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/sign_in_handover.dart';

/// Records who it was called with, so a test can assert the handover ran
/// exactly once — or, just as importantly, that it did not run at all.
class FakeSignInHandover implements SignInHandover {
  final calls = <SpotlyUser>[];

  @override
  Future<void> run(SpotlyUser user) async => calls.add(user);
}
