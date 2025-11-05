import 'package:record/record.dart';

class MicService {
  static final _recorder = AudioRecorder();
  static String? _audioPath;

  static Future<void> startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (hasPermission) {
      final filePath = 'audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: filePath,
      );
      _audioPath = filePath;
    } else {
      throw Exception('Permiso de micrófono denegado');
    }
  }

  static Future<String?> stopRecording() async {
    final path = await _recorder.stop();
    _audioPath = path;
    return _audioPath;
  }
}
