import 'package:flutter_test/flutter_test.dart';
import 'package:sokode_app/make/share_link.dart';

void main() {
  const code = 'U0sBAQEGBBERERAAIRAAAREREQAHAQAIAAJQPH0FDA';

  test('links to the origin with the code as the fragment', () {
    expect(
      shareLinkFor(Uri.parse('https://sokode.example/'), code).toString(),
      'https://sokode.example/#$code',
    );
  });

  test('replaces any fragment and query already on the page', () {
    expect(
      shareLinkFor(
        Uri.parse('https://sokode.example/?utm=x#/some/route'),
        code,
      ).toString(),
      'https://sokode.example/#$code',
    );
  });

  test('keeps an explicit port and a sub-path', () {
    expect(
      shareLinkFor(
        Uri.parse('http://127.0.0.1:8765/preview/'),
        code,
      ).toString(),
      'http://127.0.0.1:8765/preview/#$code',
    );
  });

  test('an empty path becomes the root', () {
    expect(
      shareLinkFor(Uri.parse('https://sokode.example'), code).toString(),
      'https://sokode.example/#$code',
    );
  });
}
