import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'race_engine.dart';

/// Invitations to races between friends.
abstract final class Invites {
  /// The code of an invitation the player opened, until a screen takes it up.
  static final pending = ValueNotifier<String?>(null);

  /// Room codes have no letters or digits that look alike; see new_lobby_code in the database.
  static final _code = RegExp(r'^[A-HJKMNP-Z2-9]{8}$');
  static final _link = RegExp(
      r'(?:race-invite|ultimateracing://join)/([a-z0-9]{8})(?![a-z0-9])',
      caseSensitive: false);

  /// Finds the code in what someone typed or pasted: the code itself, a link, or a message with a link.
  static String? codeIn(String text) {
    final found = (_link.firstMatch(text)?.group(1) ??
            text.trim().split('/').last.replaceAll(RegExp(r'[\s-]'), ''))
        .toUpperCase();
    return _code.hasMatch(found) ? found : null;
  }

  /// Takes up links that open the app, including the one that started it.
  static void listen() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    AppLinks().uriLinkStream.listen((link) {
      if (link.scheme != 'ultimateracing' || link.host != 'join') return;
      // An unusable code still leads to the room screen, which explains it.
      pending.value = codeIn('$link') ?? link.pathSegments.lastOrNull;
    }, onError: (_) {});
  }

  /// Opens the phone's share sheet. Returns false when the text was copied instead.
  static Future<bool> share(String text) async {
    try {
      await GodotRaceEngine.channel.invokeMethod<void>('share', text);
      return true;
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
      return false;
    }
  }
}
