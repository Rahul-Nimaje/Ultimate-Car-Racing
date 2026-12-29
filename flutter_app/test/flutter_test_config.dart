import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real lettering for all tests, so that widths are those a player sees.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUpAll(() async {
    for (final (family, files) in [
      ('Barlow', ['Barlow-Regular', 'Barlow-Medium', 'Barlow-SemiBold']),
      (
        'Barlow Condensed',
        ['BarlowCondensed-SemiBold', 'BarlowCondensed-ExtraBoldItalic']
      ),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(File('assets/fonts/$file.ttf')
            .readAsBytes()
            .then(ByteData.sublistView));
      }
      await loader.load();
    }
  });
  await testMain();
}
