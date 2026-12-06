import 'package:shared_preferences/shared_preferences.dart';

class SavedSession {
  SavedSession({required this.room, required this.name, required this.server, required this.autoJoin});
  final String room;
  final String name;
  final String server;
  final bool autoJoin;
}

class Prefs {
  static const _kRoom = 'room';
  static const _kName = 'name';
  static const _kServer = 'server';
  static const _kAuto = 'autojoin';

  static Future<SavedSession> load() async {
    final p = await SharedPreferences.getInstance();
    return SavedSession(
      room: p.getString(_kRoom) ?? '',
      name: p.getString(_kName) ?? '',
      server: p.getString(_kServer) ?? '',
      autoJoin: p.getBool(_kAuto) ?? false,
    );
  }

  static Future<void> saveSession(String room, String name, String server) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kRoom, room);
    await p.setString(_kName, name);
    await p.setString(_kServer, server);
    await p.setBool(_kAuto, true);
  }

  static Future<void> setAutoJoin(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAuto, v);
  }
}
