
import 'dart:async';

import 'package:camera/camera.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/storage_local_upload.dart';

class VideoNoteRecordingResult {
  VideoNoteRecordingResult({
    required this.filePath,
    required this.duration,
    this.xfile,
  });

  final String filePath;
  final Duration duration;

  final XFile? xfile;
}

class VideoNoteUploadResult {
  VideoNoteUploadResult({required this.url, required this.duration});
  final String url;
  final Duration duration;
}

const Duration kMaxVideoNoteDuration = Duration(seconds: 60);

const Duration kMinVideoNoteDuration = Duration(milliseconds: 800);

class VideoNoteService {
  VideoNoteService({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  static const _tag = 'VideoNoteService';

  final FirebaseStorage _storage;

  CameraController? _controller;
  List<CameraDescription>? _cameras;
  CameraLensDirection _activeLens = CameraLensDirection.front;

  DateTime? _startedAt;
  String? _activePath;

  CameraController? get controller => _controller;
  bool get isInitialized =>
      _controller != null && _controller!.value.isInitialized;
  bool get isRecording => _startedAt != null;

  Duration get currentDuration {
    final s = _startedAt;
    if (s == null) return Duration.zero;
    return DateTime.now().difference(s);
  }

  CameraLensDirection get activeLens => _activeLens;

  Future<bool> ensurePermissions() async {
    if (kIsWeb) return true;
    try {
      // Check current status before requesting – avoids a no-op request when
      // permission was permanently denied (the dialog won't appear anyway).
      final camStatus = await Permission.camera.status;
      final micStatus = await Permission.microphone.status;

      if (camStatus.isPermanentlyDenied || micStatus.isPermanentlyDenied) {
        AppLogger.w(_tag, 'camera/mic permanently denied – must open settings');
        return false;
      }

      final cam = await Permission.camera.request();
      final mic = await Permission.microphone.request();
      return cam.isGranted && mic.isGranted;
    } catch (e, st) {
      AppLogger.e(_tag, 'permission request failed', error: e, stackTrace: st);
      return false;
    }
  }

  /// Returns true if the user has permanently denied camera or microphone.
  Future<bool> isPermissionPermanentlyDenied() async {
    if (kIsWeb) return false;
    try {
      final cam = await Permission.camera.status;
      final mic = await Permission.microphone.status;
      return cam.isPermanentlyDenied || mic.isPermanentlyDenied;
    } catch (_) {
      return false;
    }
  }

  Future<void> initialize({
    CameraLensDirection lens = CameraLensDirection.front,
  }) async {
    if (!await ensurePermissions()) {
      throw StateError('Нет разрешений на камеру/микрофон');
    }
    _cameras ??= await availableCameras();
    if (_cameras == null || _cameras!.isEmpty) {
      throw StateError('Камеры не найдены');
    }

    final camera = _cameras!.firstWhere(
      (c) => c.lensDirection == lens,
      orElse: () => _cameras!.first,
    );
    _activeLens = camera.lensDirection;

    await _disposeController();

    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: true,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    await controller.initialize();
    _controller = controller;
    AppLogger.i(_tag, 'camera initialized (${camera.lensDirection.name})');
  }

  Future<void> switchCamera() async {
    if (_cameras == null || _cameras!.length < 2) return;
    final next = _activeLens == CameraLensDirection.front
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    await initialize(lens: next);
  }

  Future<String> start() async {
    if (isRecording) throw StateError('Запись уже идёт');
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      throw StateError('Камера не готова');
    }
    if (c.value.isRecordingVideo) {
      throw StateError('Камера уже пишет');
    }

    await c.startVideoRecording();
    _startedAt = DateTime.now();
    _activePath = null;
    AppLogger.i(_tag, 'video recording started');
    return '';
  }

  Future<VideoNoteRecordingResult?> stop() async {
    if (!isRecording) return null;
    final c = _controller;
    if (c == null || !c.value.isRecordingVideo) {
      _startedAt = null;
      return null;
    }
    try {
      final XFile file = await c.stopVideoRecording();
      final started = _startedAt!;
      final duration = DateTime.now().difference(started);
      _startedAt = null;
      _activePath = file.path;

      if (duration < kMinVideoNoteDuration) {
        AppLogger.i(_tag, 'too short ($duration), discarded');
        await _safeDelete(file.path);
        _activePath = null;
        return null;
      }
      AppLogger.i(_tag, 'video recording stopped: ${file.path} ($duration)');
      return VideoNoteRecordingResult(
        filePath: file.path,
        duration: duration,
        xfile: file,
      );
    } catch (e, st) {
      _startedAt = null;
      AppLogger.e(_tag, 'stop failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> cancel() async {
    final c = _controller;
    try {
      if (c != null && c.value.isRecordingVideo) {
        final f = await c.stopVideoRecording();
        await _safeDelete(f.path);
      }
    } catch (_) {}
    _startedAt = null;
    final p = _activePath;
    _activePath = null;
    if (p != null) await _safeDelete(p);
  }

  Future<VideoNoteUploadResult> upload({
    required String localPath,
    required Duration duration,
    String? chatId,
    String? roomId,
    XFile? xfile,
  }) async {
    assert((chatId == null) ^ (roomId == null),
        'Нужен ровно один из chatId/roomId');
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anon';
    final folder = chatId != null ? 'chats/$chatId' : 'rooms/$roomId';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_'
        '${const Uuid().v4()}.mp4';
    final storagePath = 'chat_video_notes/$folder/$fileName';

    try {
      final ref = _storage.ref(storagePath);
      final metadata = SettableMetadata(
        contentType: 'video/mp4',
        customMetadata: {
          'uploader': uid,
          'durationMs': duration.inMilliseconds.toString(),
          'kind': 'video_note',
        },
      );

      late final TaskSnapshot task;
      if (kIsWeb) {
        final source = xfile ?? XFile(localPath);
        final bytes = await source.readAsBytes();
        task = await ref.putData(bytes, metadata);
      } else {
        task = await uploadLocalFile(ref, localPath, metadata);
      }

      final url = await task.ref.getDownloadURL();
      AppLogger.i(_tag, 'upload ok: $storagePath');
      await _safeDelete(localPath);
      return VideoNoteUploadResult(url: url, duration: duration);
    } catch (e, st) {
      AppLogger.e(_tag, 'upload failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> dispose() async {
    await cancel();
    await _disposeController();
  }

  Future<void> _disposeController() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  Future<void> _safeDelete(String path) async {
    if (kIsWeb) return;
    await deleteLocalFile(path);
  }
}
