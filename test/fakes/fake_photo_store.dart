import 'package:spotly/shared/repositories/photo_store.dart';

class FakePhotoStore implements PhotoStore {
  /// Real storage and compression take time. With an instant fake the whole
  /// publish completes inside a single `pump()`, so a test can never observe
  /// the in-flight state — which is exactly the state worth asserting.
  final Duration delay;

  FakePhotoStore({this.delay = Duration.zero});

  final saved = <({String tempPath, String id})>[];
  final discarded = <String>[];

  @override
  Future<String> save(String tempPath, String id) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    saved.add((tempPath: tempPath, id: id));
    return '/fake/photos/$id.jpg';
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}
