import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/core/app_info.dart';

void main() {
  test('the version shown matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([^\s+]+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match?[1], appVersion);
  });
}
