import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:siro_nav/src/core/siro_nav_core.dart';
import 'nav_voice_catalog.dart';

/// Interface for audio output playback (allows swapping mock, asset-player, or platform audio).
abstract class NavAudioOutput {
  Future<void> playAsset(String assetPath);
  Future<void> stop();
  void dispose();
}

/// Production hardware audio output using audioplayers (handles ducking & native speakers).
///
/// Package clips are copied once to the temp directory and played as device
/// files. Two alternatives fail on iOS in audioplayers 6.x: `AssetSource` does
/// not resolve package assets, and `BytesSource` is not implemented on iOS.
class DeviceAudioOutput implements NavAudioOutput {
  static const Duration _maxClipDuration = Duration(seconds: 8);

  final AudioPlayer _player = AudioPlayer();
  final Map<String, String> _clipFiles = {};

  DeviceAudioOutput() {
    _player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: {
            AVAudioSessionOptions.duckOthers,
            AVAudioSessionOptions.mixWithOthers,
          },
        ),
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: true,
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.assistanceNavigationGuidance,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      ),
    );
  }

  @override
  Future<void> playAsset(String assetPath) async {
    try {
      final filePath = _clipFiles[assetPath] ?? await _writeClip(assetPath);
      await _player.stop();
      // Subscribe before playing so a short clip cannot finish unnoticed.
      final finished = _player.onPlayerComplete.first;
      await _player.play(DeviceFileSource(filePath));
      try {
        await finished.timeout(_maxClipDuration);
      } on TimeoutException {
        await _player.stop();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[DeviceAudioOutput] Playback error for $assetPath: $e');
      }
    }
  }

  Future<String> _writeClip(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final dir = Directory('${Directory.systemTemp.path}/siro_nav_voice');
    await dir.create(recursive: true);
    final file = File('${dir.path}/${assetPath.split('/').last}');
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    _clipFiles[assetPath] = file.path;
    return file.path;
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.dispose();
  }
}

/// Headless in-memory audio output for unit tests.
class LoggingAudioOutput implements NavAudioOutput {
  String? lastPlayedAsset;

  @override
  Future<void> playAsset(String assetPath) async {
    lastPlayedAsset = assetPath;
    if (kDebugMode) {
      debugPrint('[SiroVoiceEngine] Playing: $assetPath');
    }
  }

  @override
  Future<void> stop() async {
    lastPlayedAsset = null;
  }

  @override
  void dispose() {}
}

/// Priority-based voice instruction item.
class VoiceQueueItem {
  final String promptId;
  final String assetPath;
  final int
      priority; // 0: Immediate turn, 1: Camera/Safety, 2: Advance/Prep, 3: Informational
  final DateTime createdAt;
  final int ttlSeconds;

  /// Clips played right after [assetPath] as one uninterrupted announcement.
  final List<String> followUpAssets;

  VoiceQueueItem({
    required this.promptId,
    required this.assetPath,
    required this.priority,
    required this.ttlSeconds,
    this.followUpAssets = const [],
  }) : createdAt = DateTime.now();

  bool get isExpired =>
      DateTime.now().difference(createdAt).inSeconds > ttlSeconds;
}

/// Complete Voice Guidance Engine for Siro Nav.
/// Orchestrates priority queueing, message TTL expiration, instruction quantization,
/// and instant offline asset resolution.
class NavVoiceEngine {
  NavVoiceCatalog _catalog;
  final NavAudioOutput audioOutput;

  NavVoiceCatalog get catalog => _catalog;

  void setCatalog(NavVoiceCatalog newCatalog) {
    _catalog = newCatalog;
  }

  bool _isMuted = false;
  bool _isPlaying = false;
  VoiceQueueItem? _currentItem;
  final List<VoiceQueueItem> _queue = [];

  bool get isMuted => _isMuted;
  bool get isPlaying => _isPlaying;

  NavVoiceEngine({
    required NavVoiceCatalog catalog,
    NavAudioOutput? audioOutput,
  })  : _catalog = catalog,
        audioOutput = audioOutput ?? DeviceAudioOutput();

  void toggleMute() {
    _isMuted = !_isMuted;
    if (_isMuted) {
      stop();
    }
  }

  /// Maps a navigation maneuver and distance to the optimal pre-baked voice prompt.
  String? resolvePromptId({
    required int maneuverType,
    required double distanceMeters,
    required int priority,
    int? exitNumber,
  }) {
    // 1. Immediate maneuvers (<= 35m)
    if (distanceMeters <= 35.0 || priority == 0) {
      return _resolveImmediatePrompt(maneuverType, exitNumber);
    }

    // 2. Quantized distance bins
    if (distanceMeters <= 60.0) {
      if (maneuverType == 2 || maneuverType == 3) return 'after_50m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_50m_turn_left';
      if (maneuverType == 6)
        return 'after_50m_roundabout';
      return null;
    }

    if (distanceMeters <= 125.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_100m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_100m_turn_left';
      if (maneuverType == 8 || maneuverType == -8 || maneuverType == -98)
        return 'after_100m_u_turn';
      return null;
    }

    if (distanceMeters <= 175.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_150m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_150m_turn_left';
      return null;
    }

    if (distanceMeters <= 225.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_200m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_200m_turn_left';
      return null;
    }

    if (distanceMeters <= 275.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_250m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_250m_turn_left';
      return null;
    }

    if (distanceMeters <= 350.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_300m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_300m_turn_left';
      if (maneuverType == 6)
        return 'after_300m_roundabout';
      return null;
    }

    if (distanceMeters <= 450.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_400m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_400m_turn_left';
      if (maneuverType == 6) return 'after_400m_roundabout';
      return null;
    }

    if (distanceMeters <= 600.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_500m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_500m_turn_left';
      if (maneuverType == 6)
        return 'after_500m_roundabout';
            return null;
    }

    if (distanceMeters <= 850.0) {
      if (maneuverType == 2 || maneuverType == 3)
        return 'after_750m_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_750m_turn_left';
      return null;
    }

    if (distanceMeters <= 1200.0) {
      if (maneuverType == 2 || maneuverType == 3) return 'after_1km_turn_right';
      if (maneuverType == -2 || maneuverType == -3)
        return 'after_1km_turn_left';
            return null;
    }

    return null;
  }

  /// إشارات GraphHopper: 4 = الوصول و5 = نقطة وسيطة (ليست مخرجاً)، و0 = استمر.
  /// كانت 4 تُنطق "اسلك المخرج الآن" عند الوجهة، والإشارات غير المعروفة "انعطف يميناً".
  String? _resolveImmediatePrompt(int maneuverType, int? exitNumber) {
    switch (maneuverType) {
      case 2: // Right
        return 'turn_right_now';
      case -2: // Left
        return 'turn_left_now';
      case 1: // Slight right
        return 'slight_right_now';
      case -1: // Slight left
        return 'slight_left_now';
      case 3: // Sharp right
        return 'sharp_right_now';
      case -3: // Sharp left
        return 'sharp_left_now';
      case 7: // Keep right
        return 'keep_right';
      case -7: // Keep left
        return 'keep_left';
      case 8:
      case -8:
      case -98: // U-turn
        return 'u_turn_now';
      case 4: // Finish
        return 'arrived_successfully';
      case 6: // Use roundabout
        if (exitNumber != null && exitNumber >= 1 && exitNumber <= 6) {
          return 'roundabout_exit_$exitNumber';
        }
        return 'enter_roundabout_now';
      case -6: // Leave roundabout
        return 'leave_roundabout';
      default: // 0 continue, 5 via point: لا شيء يُنطق
        return null;
    }
  }

  /// Clip for a maneuver that leads into a tunnel or bridge, or null when the
  /// pack has none (the caller then speaks the plain maneuver instead).
  String? resolveEnvPromptId({
    required String envNext,
    String? envVariant,
    required int maneuverType,
    required double distanceMeters,
    required int priority,
  }) {
    final tunnel = envNext == 'tunnel';
    final kobri = !tunnel && envVariant == 'kobri';
    final noun = tunnel ? 'enter_tunnel' : (kobri ? 'take_kobri' : 'take_bridge');
    String? id;
    if (distanceMeters <= 35.0 || priority == 0) {
      switch (maneuverType) {
        case -7:
          id = '${noun}_keep_left';
          break;
        case 7:
          id = '${noun}_keep_right';
          break;
        case -1:
          id = '${noun}_slight_left';
          break;
        case 1:
          id = '${noun}_slight_right';
          break;
      }
      id ??= tunnel ? 'enter_tunnel_now' : (kobri ? 'take_kobri_now' : 'take_bridge_now');
    } else {
      final bin = distanceMeters <= 125
          ? '100m'
          : distanceMeters <= 250
              ? '200m'
              : distanceMeters <= 400
                  ? '300m'
                  : distanceMeters <= 700
                      ? '500m'
                      : null;
      if (bin != null) id = 'after_${bin}_$noun';
    }
    return id != null && catalog.hasPrompt(id) ? id : null;
  }

  /// "ثم ..." clip for a maneuver that follows right after another one.
  /// Falls back to the plain "now" clip when the pack has no `then_` clip yet.
  String? resolveChainPromptId(int maneuverType, int? exitNumber,
      {String? envNext, String? envVariant}) {
    if (envNext != null) {
      final envThen = envNext == 'tunnel'
          ? 'then_enter_tunnel'
          : (envVariant == 'kobri' ? 'then_take_kobri' : 'then_take_bridge');
      if (catalog.hasPrompt(envThen)) return envThen;
    }
    String? thenId;
    switch (maneuverType) {
      case 2:
        thenId = 'then_turn_right';
        break;
      case -2:
        thenId = 'then_turn_left';
        break;
      case 1:
        thenId = 'then_slight_right';
        break;
      case -1:
        thenId = 'then_slight_left';
        break;
      case 3:
        thenId = 'then_sharp_right';
        break;
      case -3:
        thenId = 'then_sharp_left';
        break;
      case 7:
        thenId = 'then_keep_right';
        break;
      case -7:
        thenId = 'then_keep_left';
        break;
      case 8:
      case -8:
      case -98:
        thenId = 'then_u_turn';
        break;
      case 6:
        // roundabout_exit_N already reads "ثم اسلك المخرج ..."
        if (exitNumber != null && exitNumber >= 1 && exitNumber <= 6) {
          return 'roundabout_exit_$exitNumber';
        }
        thenId = 'then_enter_roundabout';
        break;
    }
    if (thenId != null && catalog.hasPrompt(thenId)) return thenId;
    return _resolveImmediatePrompt(maneuverType, exitNumber);
  }

  /// Dispatches an event directly from navigation engine to voice announcement.
  Future<void> handleNavEvent(NavEvent event) async {
    if (_isMuted) return;

    if (event is InstructionEvent) {
      final envId = event.envNext == null
          ? null
          : resolveEnvPromptId(
              envNext: event.envNext!,
              envVariant: event.envVariant,
              maneuverType: event.maneuverType,
              distanceMeters: event.distanceMeters,
              priority: event.priority,
            );
      final promptId = envId ??
          resolvePromptId(
            maneuverType: event.maneuverType,
            distanceMeters: event.distanceMeters,
            priority: event.priority,
            exitNumber: event.exitNumber,
          );

      if (promptId != null) {
        final followType = event.followUpManeuverType;
        final chainId = followType == null
            ? null
            : resolveChainPromptId(followType, event.followUpExitNumber,
                envNext: event.followUpEnvNext,
                envVariant: event.followUpEnvVariant);
        await queuePrompt(
          promptId,
          priority: event.priority,
          ttlSeconds: event.ttlSeconds,
          followUpPromptIds: chainId == null ? const [] : [chainId],
        );
      }
    } else if (event is SpeedCameraEvent) {
      // A limit of 0 means unknown: announce the camera without a number.
      final limit = event.camera.speedLimitKmh;
      final promptId = limit > 0 ? 'camera_speed_$limit' : 'camera_ahead';
      await queuePrompt(
        catalog.hasPrompt(promptId) ? promptId : 'camera_ahead',
        priority: 1,
        ttlSeconds: 12,
      );
    } else if (event is OverspeedAlertEvent) {
      await queuePrompt('speed_warning', priority: 1, ttlSeconds: 8);
    } else if (event is RerouteTriggeredEvent) {
      await queuePrompt('rerouting', priority: 3, ttlSeconds: 10);
    } else if (event is RerouteSuccessEvent) {
      await queuePrompt('route_updated', priority: 3, ttlSeconds: 10);
    } else if (event is ArrivalEvent) {
      await queuePrompt('arrived_successfully', priority: 0, ttlSeconds: 30);
    }
  }

  /// Queues a prompt with priority preemption.
  Future<void> queuePrompt(
    String promptId, {
    int priority = 2,
    int ttlSeconds = 15,
    List<String> followUpPromptIds = const [],
  }) async {
    final assetPath = catalog.getAudioPath(promptId);
    if (assetPath == null) return;
    final followUps = <String>[
      for (final id in followUpPromptIds)
        if (catalog.getAudioPath(id) != null) catalog.getAudioPath(id)!,
    ];

    final item = VoiceQueueItem(
      promptId: promptId,
      assetPath: assetPath,
      priority: priority,
      ttlSeconds: ttlSeconds,
      followUpAssets: followUps,
    );

    // P0 preempts any lower-priority speaking audio immediately
    if (priority == 0 && _currentItem != null && _currentItem!.priority > 0) {
      await audioOutput.stop();
      _isPlaying = false;
    }

    _queue.add(item);
    _queue.sort((a, b) => a.priority.compareTo(b.priority));
    _processQueue();
  }

  Future<void> _processQueue() async {
    if (_isPlaying || _isMuted || _queue.isEmpty) return;

    // Purge expired items
    _queue.removeWhere((item) => item.isExpired);
    if (_queue.isEmpty) return;

    final nextItem = _queue.removeAt(0);
    _currentItem = nextItem;
    _isPlaying = true;

    try {
      await audioOutput.playAsset(nextItem.assetPath);
      // Chained clips play back to back; stop()/mute ends the sentence early.
      for (final extra in nextItem.followUpAssets) {
        if (_isMuted || _currentItem != nextItem) break;
        await audioOutput.playAsset(extra);
      }
    } finally {
      _isPlaying = false;
      _currentItem = null;
      if (_queue.isNotEmpty) {
        _processQueue();
      }
    }
  }

  Future<void> stop() async {
    _queue.clear();
    _currentItem = null;
    _isPlaying = false;
    await audioOutput.stop();
  }

  void dispose() {
    stop();
    audioOutput.dispose();
  }
}
