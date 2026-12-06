/// Build-time configuration. Values can be injected by CI with --dart-define.
class AppConfig {
  static const String _envUrl = String.fromEnvironment('SIGNALING_URL');
  static const String _turnUrl = String.fromEnvironment('TURN_URL');
  static const String _turnUser = String.fromEnvironment('TURN_USER');
  static const String _turnPass = String.fromEnvironment('TURN_PASS');

  /// Default signaling server. 10.0.2.2 is the host machine from an Android emulator.
  /// The user can also change it at runtime in the "Server" section of the join screen.
  static String get defaultServerUrl =>
      _envUrl.trim().isNotEmpty ? _envUrl.trim() : 'http://10.0.2.2:3000';

  static List<Map<String, dynamic>> get iceServers {
    final servers = <Map<String, dynamic>>[
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ];
    if (_turnUrl.trim().isNotEmpty) {
      servers.add({
        'urls': _turnUrl.trim(),
        'username': _turnUser,
        'credential': _turnPass,
      });
    }
    return servers;
  }
}
