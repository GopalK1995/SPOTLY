import 'package:spotly/shared/repositories/photo_store.dart';

class FakePhotoStore implements PhotoStore {
  final saved = <({String tempPath, String id})>[];
  final discarded = <String>[];

  @override
  Future<String> save(String tempPath, String id) async {
    saved.add((tempPath: tempPath, id: id));
    return '/fake/photos/$id.jpg';
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}
