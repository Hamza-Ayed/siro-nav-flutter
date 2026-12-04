import 'dart:convert';
import 'package:flutter/services.dart';

/// Navigation voice gender options.
enum NavVoiceGender {
  male,
  female,
}

/// Navigation prompt descriptor from manifest.
class NavVoicePrompt {
  final String id;
  final String file;
  final String text;
  final String category;
  final int priority;

  const NavVoicePrompt({
    required this.id,
    required this.file,
    required this.text,
    required this.category,
    required this.priority,
  });

  factory NavVoicePrompt.fromJson(String id, Map<String, dynamic> json) {
    return NavVoicePrompt(
      id: id,
      file: json['file'] as String,
      text: json['text'] as String,
      category: json['category'] as String,
      priority: json['priority'] as int? ?? 2,
    );
  }
}

/// Sovereign offline voice guidance manager for Siro Nav.
/// Resolves maneuvers, speed limits, cameras, and distances to pre-baked audio files.
class NavVoiceCatalog {
  final Map<String, NavVoicePrompt> _prompts;
  final Map<String, NavVoicePrompt>? _fallbackPrompts;
  final NavVoiceGender gender;
  final String assetDirectory;
  final String? fallbackAssetDirectory;

  NavVoiceCatalog._(
    this._prompts, {
    this.gender = NavVoiceGender.male,
    this.assetDirectory = 'packages/siro_nav/assets/audio/ar/',
    Map<String, NavVoicePrompt>? fallbackPrompts,
    this.fallbackAssetDirectory,
  }) : _fallbackPrompts = fallbackPrompts;

  /// Direct constructor with explicit prompts map (for testing and runtime config).
  factory NavVoiceCatalog.fromMap(
    Map<String, NavVoicePrompt> prompts, {
    NavVoiceGender gender = NavVoiceGender.male,
    String assetDirectory = 'packages/siro_nav/assets/audio/ar/',
    Map<String, NavVoicePrompt>? fallbackPrompts,
    String? fallbackAssetDirectory,
  }) {
    _instance = NavVoiceCatalog._(
      prompts,
      gender: gender,
      assetDirectory: assetDirectory,
      fallbackPrompts: fallbackPrompts,
      fallbackAssetDirectory: fallbackAssetDirectory,
    );
    return _instance!;
  }

  static NavVoiceCatalog? _instance;
  static NavVoiceCatalog get instance {
    if (_instance == null) {
      throw StateError(
          'NavVoiceCatalog must be initialized with loadFromManifest() first.');
    }
    return _instance!;
  }

  /// Initializes the catalog from the embedded manifest asset.
  /// Supports [gender] selection (female or male), with automatic fallback
  /// to the male master pack if a specific clip is not in the secondary pack.
  static Future<NavVoiceCatalog> loadFromAsset({
    NavVoiceGender gender = NavVoiceGender.female,
    String? manifestPath,
  }) async {
    const maleDir = 'packages/siro_nav/assets/audio/ar/';
    const femaleDir = 'packages/siro_nav/assets/audio/ar_female/';

    final targetDir = gender == NavVoiceGender.female ? femaleDir : maleDir;
    final targetManifest = manifestPath ?? '${targetDir}manifest.json';

    Map<String, NavVoicePrompt> parsePrompts(String jsonStr) {
      final Map<String, dynamic> data =
          jsonDecode(jsonStr) as Map<String, dynamic>;
      final rawPrompts = data['prompts'] as Map<String, dynamic>? ?? {};
      final map = <String, NavVoicePrompt>{};
      rawPrompts.forEach((key, val) {
        if (val is Map<String, dynamic>) {
          map[key] = NavVoicePrompt.fromJson(key, val);
        }
      });
      return map;
    }

    try {
      final String jsonString = await rootBundle.loadString(targetManifest);
      final map = parsePrompts(jsonString);

      Map<String, NavVoicePrompt>? fallbackMap;
      if (gender == NavVoiceGender.female) {
        try {
          final String maleJson =
              await rootBundle.loadString('${maleDir}manifest.json');
          fallbackMap = parsePrompts(maleJson);
        } catch (_) {}
      }

      _instance = NavVoiceCatalog._(
        map,
        gender: gender,
        assetDirectory: targetDir,
        fallbackPrompts: fallbackMap,
        fallbackAssetDirectory: maleDir,
      );
      return _instance!;
    } catch (_) {
      // Fallback empty catalog if assets not bound yet
      _instance = NavVoiceCatalog._(
        {},
        gender: gender,
        assetDirectory: targetDir,
      );
      return _instance!;
    }
  }

  /// Resolves an asset path for a specific prompt ID.
  /// If the prompt is missing in the chosen voice pack, falls back to the master pack.
  String? getAudioPath(String promptId) {
    final prompt = _prompts[promptId];
    if (prompt != null) {
      return '$assetDirectory${prompt.file}';
    }
    if (_fallbackPrompts != null && _fallbackPrompts!.containsKey(promptId)) {
      final fallbackPrompt = _fallbackPrompts![promptId]!;
      return '${fallbackAssetDirectory ?? "packages/siro_nav/assets/audio/ar/"}${fallbackPrompt.file}';
    }
    return null;
  }

  /// Checks if a prompt ID is supported offline.
  bool hasPrompt(String promptId) =>
      _prompts.containsKey(promptId) ||
      (_fallbackPrompts?.containsKey(promptId) ?? false);

  /// All registered prompt keys in primary pack.
  int get totalPrompts => _prompts.length;
}
