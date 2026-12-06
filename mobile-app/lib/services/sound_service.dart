import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

/// Plays squelch / chirp / ping sounds and drives vibration.
/// Audio focus is set to "none" so short UI sounds never steal focus from the live WebRTC audio.
class SoundService {
  final AudioPlayer _txStart = AudioPlayer();
  final AudioPlayer _txEnd = AudioPlayer();
  final AudioPlayer _rxStart = AudioPlayer();
  final AudioPlayer _rxEnd = AudioPlayer();
  final AudioPlayer _denied = AudioPlayer();
  final AudioPlayer _ping = AudioPlayer();

  Future<void> init() async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
    } catch (_) {}
    for (final p in [_txStart, _txEnd, _rxStart, _rxEnd, _denied, _ping]) {
      try {
        await p.setVolume(1.0);
      } catch (_) {}
    }
  }

  Future<void> _play(AudioPlayer p, String asset) async {
    try {
      await p.stop();
      await p.play(AssetSource('sounds/$asset'));
    } catch (_) {}
  }

  Future<void> txStart() => _play(_txStart, 'tx_start.wav');
  Future<void> txEnd() => _play(_txEnd, 'tx_end.wav');
  Future<void> rxStart() => _play(_rxStart, 'rx_start.wav');
  Future<void> rxEnd() => _play(_rxEnd, 'rx_end.wav');
  Future<void> denied() => _play(_denied, 'denied.wav');
  Future<void> ping() => _play(_ping, 'ping.wav');

  Future<void> vibratePing() async {
    try {
      final has = (await Vibration.hasVibrator()) == true;
      if (has) {
        Vibration.vibrate(pattern: [0, 400, 150, 400, 150, 800]);
      } else {
        await HapticFeedback.vibrate();
      }
    } catch (_) {
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> vibrateShort() async {
    try {
      if ((await Vibration.hasVibrator()) == true) {
        Vibration.vibrate(duration: 60);
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (_) {
      HapticFeedback.mediumImpact();
    }
  }

  Future<void> dispose() async {
    for (final p in [_txStart, _txEnd, _rxStart, _rxEnd, _denied, _ping]) {
      await p.dispose();
    }
  }
}
