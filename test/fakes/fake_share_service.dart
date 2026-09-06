import 'package:spotly/shared/repositories/share_service.dart';

class FakeShareService implements ShareService {
  final calls = <({String text, String? imagePath})>[];

  @override
  Future<void> share({required String text, String? imagePath}) async =>
      calls.add((text: text, imagePath: imagePath));
}
