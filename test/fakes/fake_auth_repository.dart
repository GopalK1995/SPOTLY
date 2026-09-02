import 'dart:async';

import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  final SpotlyUser? signInResult;
  final _controller = StreamController<SpotlyUser?>.broadcast();

  SpotlyUser? _current;
  bool signOutCalled = false;

  FakeAuthRepository({SpotlyUser? initialUser, this.signInResult})
      : _current = initialUser;

  @override
  SpotlyUser? get currentUser => _current;

  @override
  Stream<SpotlyUser?> authStateChanges() => _controller.stream;

  @override
  Future<SpotlyUser> signInWithGoogle() async {
    final user = signInResult;
    if (user == null) {
      throw StateError('FakeAuthRepository needs a signInResult to sign in');
    }
    _current = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    _current = null;
    _controller.add(null);
  }

  void dispose() => _controller.close();
}
