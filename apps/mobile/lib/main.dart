import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/card_wiring.dart';
import 'app/locale_provider.dart';
import 'core/live/live_session.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_gateway.dart';
import 'firebase_options.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'platform/notifications/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        cardWiring,
        cropCardWiring,
        authGatewayProvider.overrideWithValue(FirebaseAuthGateway()),
        accountApiProvider.overrideWithValue(HttpAccountApi()),
        // LiveSession authenticates with the signed-in user's Firebase ID token.
        idTokenProvider.overrideWith((ref) => ref.watch(idTokenGetterProvider)),
      ],
      child: const SarathiApp(),
    ),
  );
}
