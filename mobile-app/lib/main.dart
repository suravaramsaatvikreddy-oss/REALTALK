import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'screens/join_screen.dart';
import 'screens/room_screen.dart';
import 'services/sound_service.dart';
import 'services/walkie_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final sound = SoundService();
  await sound.init();
  runApp(WalkieApp(service: WalkieService(sound)));
}

class WalkieApp extends StatelessWidget {
  const WalkieApp({super.key, required this.service});
  final WalkieService service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Walkie Talkie',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFF0B0E17),
      ),
      home: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          return service.link == LinkState.idle
              ? JoinScreen(service: service)
              : RoomScreen(service: service);
        },
      ),
    );
  }
}
