import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/earth_texture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the night-side earth texture is declared and loads', () async {
    final data = await rootBundle.load(kEarthNightTexture);
    expect(data.lengthInBytes, greaterThan(100 * 1024));
  });
}
