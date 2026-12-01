import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/core/config.dart';

void main() {
  test('API_URL explícita tiene prioridad', () {
    expect(
      AppConfig.resolveApiUrl(
        env: 'https://a.com',
        releaseWeb: true,
        origin: 'https://b.com',
      ),
      'https://a.com',
    );
  });
  test('web release sin API_URL usa el origen actual', () {
    expect(
      AppConfig.resolveApiUrl(
        env: '',
        releaseWeb: true,
        origin: 'https://b.com',
      ),
      'https://b.com',
    );
  });
  test('desarrollo/móvil sin API_URL usa localhost', () {
    expect(
      AppConfig.resolveApiUrl(env: '', releaseWeb: false, origin: ''),
      'http://localhost:3001',
    );
  });
}
