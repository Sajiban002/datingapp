
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/storage_local_upload.dart';

class VoiceRecordingResult {
  VoiceRecordingResult({required this.filePath, required this.duration});

  final String filePath;
  final Duration duration;
}

class VoiceUploadResult {
  VoiceUploadResult({required this.url, required this.duration});

  final String url;
  final Duration duration;
}

class VoiceMessageService {
  VoiceMessageService({AudioRecorder? recorder, FirebaseStorage? storage})
      : _recorder = recorder ?? AudioRecorder(),
        _storage = storage ?? FirebaseStorage.instance;

  static const _tag = 'VoiceMessageService';

  final AudioRecorder _recorder;
  final FirebaseStorage _storage;

  DateTime? _startedAt;
  String? _activePath;

  bool get isRecording => _startedAt != null;

  Duration get currentDuration {
    final s = _startedAt;
    if (s == null) return Duration.zero;
    return DateTime.now().difference(s);
  }

  Future<bool> ensureMicPermission() async {
    try {
      final status = await Permission.microphone.request();
      return status.isGranted;
    } catch (e, st) {
      AppLogger.e(_tag, 'mic permission failed', error: e, stackTrace: st);
      return false;
    }
  }

  Future<String> start() async {
    if (isRecording) {
      throw StateError('Запись уже идёт');
    }
    final ok = await ensureMicPermission();
    if (!ok) {
      throw StateError('Нет доступа к микрофону');
    }
    if (!await _recorder.hasPermission()) {
      throw StateError('Нет доступа к микрофону');
    }

    const config = RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 48000,
      sampleRate: 32000,
      numChannels: 1,
    );

    String path;
    if (kIsWeb) {
      path = 'voice_${const Uuid().v4()}.m4a';
      await _recorder.start(config, path: path);
    } else {
      final dir = await getTemporaryDirectory();
      path = p.join(dir.path, 'voice_${const Uuid().v4()}.m4a');
      await _recorder.start(config, path: path);
    }

    _startedAt = DateTime.now();
    _activePath = path;
    AppLogger.i(_tag, 'recording started: $path');
    return path;
  }

  Future<VoiceRecordingResult?> stop() async {
    if (!isRecording) return null;
    try {
      final path = await _recorder.stop();
      final started = _startedAt!;
      final duration = DateTime.now().difference(started);
      _startedAt = null;
      final active = _activePath;
      _activePath = null;

      final resolved = path ?? active;
      if (resolved == null) {
        AppLogger.w(_tag, 'stop: path is null');
        return null;
      }
      if (duration.inMilliseconds < 500) {
        AppLogger.i(_tag, 'stop: too short ($duration), discarded');
        await _safeDelete(resolved);
        return null;
      }
      AppLogger.i(_tag, 'recording stopped: $resolved ($duration)');
      return VoiceRecordingResult(filePath: resolved, duration: duration);
    } catch (e, st) {
      _startedAt = null;
      _activePath = null;
      AppLogger.e(_tag, 'stop failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> cancel() async {
    try {
      if (isRecording) {
        await _recorder.stop();
      }
    } catch (_) {}
    final path = _activePath;
    _startedAt = null;
    _activePath = null;
    if (path != null) {
      await _safeDelete(path);
    }
  }

  Future<VoiceUploadResult> upload({
    required String localPath,
    required Duration duration,
    String? chatId,
    String? roomId,
  }) async {
    assert((chatId == null) ^ (roomId == null),
        'Нужен ровно один из chatId/roomId');
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anon';
    final folder = chatId != null ? 'chats/$chatId' : 'rooms/$roomId';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_'
        '${const Uuid().v4()}.m4a';
    final storagePath = 'voice_messages/$folder/$fileName';

    try {
      final ref = _storage.ref(storagePath);
      final metadata = SettableMetadata(
        contentType: 'audio/mp4',
        customMetadata: {
          'uploader': uid,
          'durationMs': duration.inMilliseconds.toString(),
        },
      );

      late final TaskSnapshot task;
      if (kIsWeb) {
        final bytes = await http.readBytes(Uri.parse(localPath));
        task = await ref.putData(bytes, metadata);
      } else {
        task = await uploadLocalFile(ref, localPath, metadata);
      }

      final url = await task.ref.getDownloadURL();
      AppLogger.i(_tag, 'upload ok: $storagePath');
      await _safeDelete(localPath);
      return VoiceUploadResult(url: url, duration: duration);
    } catch (e, st) {
      AppLogger.e(_tag, 'upload failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> dispose() async {
    await cancel();
    await _recorder.dispose();
  }

  Future<void> _safeDelete(String path) async {
    if (kIsWeb) return;
    await deleteLocalFile(path);
  }
}
