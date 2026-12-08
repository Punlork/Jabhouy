import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/auth/service/auth_service.dart';

void main() {
  test('an email signs in through the email route', () {
    final request = signInRequest('mom@example.com', 'secret');
    expect(request.path, '/sign-in/email');
    expect(request.body, {'email': 'mom@example.com', 'password': 'secret'});
  });

  test('a username keeps the username route', () {
    final request = signInRequest('momtest', 'secret');
    expect(request.path, '/sign-in/username');
    expect(request.body, {'username': 'momtest', 'password': 'secret'});
  });

  test('spaces around the login are dropped, not around the password', () {
    expect(signInRequest('  mom@example.com ', ' pw ').body, {
      'email': 'mom@example.com',
      'password': ' pw ',
    });
    expect(signInRequest(' momtest  ', 'pw').body['username'], 'momtest');
  });
}
