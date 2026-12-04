import 'package:flutter_test/flutter_test.dart';
import 'package:siro_nav/siro_nav.dart';

const _assetFolder = 'packages/siro_nav/assets/audio/ar/';

void main() {
  late LoggingAudioOutput output;
  late NavVoiceEngine engine;

  setUp(() {
    output = LoggingAudioOutput();
    final catalog = NavVoiceCatalog.fromMap({
      'arrived_successfully': const NavVoicePrompt(
        id: 'arrived_successfully',
        file: 'arrived_successfully.mp3',
        text: 'وصلت',
        category: 'arrival',
        priority: 0,
      ),
      'camera_ahead': const NavVoicePrompt(
        id: 'camera_ahead',
        file: 'camera_ahead.mp3',
        text: 'كاميرا',
        category: 'safety',
        priority: 1,
      ),
    });
    engine = NavVoiceEngine(catalog: catalog, audioOutput: output);
  });

  tearDown(() => engine.dispose());

  chainTests();
  envTests();
  kobriTests();

  test('arrival plays the arrival clip', () async {
    await engine.handleNavEvent(ArrivalEvent(
      finalPosition: NavPoint.fromLatLng(31.9, 35.9),
      totalDistanceTraveledMeters: 1000,
      totalDurationSeconds: 60,
    ));
    await Future<void>.delayed(Duration.zero);

    expect(output.lastPlayedAsset, '${_assetFolder}arrived_successfully.mp3');
  });

  test('a camera with an unknown limit plays the camera-ahead clip', () async {
    await engine.handleNavEvent(SpeedCameraEvent(
      camera: const SpeedCamera(
        id: 'cam_1',
        latitude: 31.9,
        longitude: 35.9,
        speedLimitKmh: 0,
        type: 'fixed',
        alertDistanceMeters: 300,
      ),
      distanceMeters: 250,
    ));
    await Future<void>.delayed(Duration.zero);

    expect(output.lastPlayedAsset, '${_assetFolder}camera_ahead.mp3');
  });

  test('female voice catalog resolves to female folder and falls back to male', () {
    const femaleFolder = 'packages/siro_nav/assets/audio/ar_female/';
    final femaleCatalog = NavVoiceCatalog.fromMap(
      {
        'turn_right_now': const NavVoicePrompt(
          id: 'turn_right_now',
          file: 'turn_right_now.mp3',
          text: 'انعطف يمينا',
          category: 'maneuver_immediate',
          priority: 0,
        ),
      },
      gender: NavVoiceGender.female,
      assetDirectory: femaleFolder,
      fallbackPrompts: {
        'camera_speed_70': const NavVoicePrompt(
          id: 'camera_speed_70',
          file: 'camera_speed_70.mp3',
          text: 'كاميرا 70',
          category: 'safety',
          priority: 1,
        ),
      },
      fallbackAssetDirectory: _assetFolder,
    );

    expect(femaleCatalog.gender, NavVoiceGender.female);
    // Resolves from female directory when present
    expect(
      femaleCatalog.getAudioPath('turn_right_now'),
      '${femaleFolder}turn_right_now.mp3',
    );
    // Falls back to male directory when missing in female pack
    expect(
      femaleCatalog.getAudioPath('camera_speed_70'),
      '${_assetFolder}camera_speed_70.mp3',
    );
  });

  test('engine dynamically updates when catalog is switched', () async {
    const femaleFolder = 'packages/siro_nav/assets/audio/ar_female/';
    final femaleCatalog = NavVoiceCatalog.fromMap(
      {
        'arrived_successfully': const NavVoicePrompt(
          id: 'arrived_successfully',
          file: 'arrived_successfully.mp3',
          text: 'وصلت',
          category: 'arrival',
          priority: 0,
        ),
      },
      gender: NavVoiceGender.female,
      assetDirectory: femaleFolder,
    );

    engine.setCatalog(femaleCatalog);
    expect(engine.catalog.gender, NavVoiceGender.female);

    await engine.handleNavEvent(ArrivalEvent(
      finalPosition: NavPoint.fromLatLng(31.9, 35.9),
      totalDistanceTraveledMeters: 1000,
      totalDurationSeconds: 60,
    ));
    await Future<void>.delayed(Duration.zero);

    expect(
      output.lastPlayedAsset,
      '${femaleFolder}arrived_successfully.mp3',
    );
  });
}

class _Rec implements NavAudioOutput {
  final played = <String>[];
  @override
  Future<void> playAsset(String assetPath) async => played.add(assetPath);
  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

NavVoicePrompt _p(String id) => NavVoicePrompt(
    id: id, file: '$id.mp3', text: id, category: 'x', priority: 0);

void chainTests() {
  test('close second maneuver plays as one chained announcement', () async {
    final rec = _Rec();
    final engine = NavVoiceEngine(
      catalog: NavVoiceCatalog.fromMap({
        'after_100m_turn_right': _p('after_100m_turn_right'),
        'then_turn_left': _p('then_turn_left'),
      }),
      audioOutput: rec,
    );
    await engine.handleNavEvent(InstructionEvent(
      stepIndex: 1,
      instruction: '',
      streetName: '',
      maneuverType: 2,
      distanceMeters: 100,
      timeSeconds: 8,
      followUpManeuverType: -2,
      followUpGapMeters: 12,
    ));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rec.played.map((p) => p.split('/').last).toList(),
        ['after_100m_turn_right.mp3', 'then_turn_left.mp3']);
  });

  test('missing then_ clip falls back to the plain clip, never silence',
      () async {
    final rec = _Rec();
    final engine = NavVoiceEngine(
      catalog: NavVoiceCatalog.fromMap({
        'after_100m_turn_right': _p('after_100m_turn_right'),
        'turn_left_now': _p('turn_left_now'),
      }),
      audioOutput: rec,
    );
    await engine.handleNavEvent(InstructionEvent(
      stepIndex: 1,
      instruction: '',
      streetName: '',
      maneuverType: 2,
      distanceMeters: 100,
      timeSeconds: 8,
      followUpManeuverType: -2,
      followUpGapMeters: 12,
    ));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rec.played.length, 2);
  });

  test('scheduler chains close steps and silences the tail', () {
    final sch = InstructionScheduler();
    NavStep step(int i, double lat, int sign) => NavStep(
        index: i, instruction: '', maneuverType: sign,
        distanceMeters: 10, durationSeconds: 1, lat: lat, lng: 35.9);
    final a = step(0, 31.9000, 2);
    final b = step(1, 31.90009, -2); // ~10 m apart
    final c = step(2, 31.9100, -2); // far
    final ev = sch.evaluate(
        currentStep: a, distanceToStepMeters: 20, speedKmh: 30, nextStep: b);
    expect(ev!.followUpManeuverType, -2);
    expect(sch.isChained(1), isTrue);
    expect(
        sch.evaluate(
            currentStep: b, distanceToStepMeters: 20, speedKmh: 30, nextStep: c),
        isNull);
    final sch2 = InstructionScheduler();
    final far = sch2.evaluate(
        currentStep: a, distanceToStepMeters: 20, speedKmh: 30, nextStep: c);
    expect(far!.followUpManeuverType, isNull);
  });
}

void envTests() {
  test('keep-left into a tunnel plays the combined clip', () async {
    final rec = _Rec();
    final engine = NavVoiceEngine(
      catalog: NavVoiceCatalog.fromMap({
        'enter_tunnel_keep_left': _p('enter_tunnel_keep_left'),
        'after_200m_enter_tunnel': _p('after_200m_enter_tunnel'),
        'keep_left': _p('keep_left'),
      }),
      audioOutput: rec,
    );
    InstructionEvent ev(double d, int prio) => InstructionEvent(
        stepIndex: 1,
        instruction: '',
        streetName: '',
        maneuverType: -7,
        distanceMeters: d,
        timeSeconds: 5,
        priority: prio,
        envNext: 'tunnel');
    await engine.handleNavEvent(ev(200, 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rec.played.last.endsWith('after_200m_enter_tunnel.mp3'), isTrue);
    await engine.handleNavEvent(ev(20, 0));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rec.played.last.endsWith('enter_tunnel_keep_left.mp3'), isTrue);
  });

  test('without env clips it falls back to the plain lane clip', () async {
    final rec = _Rec();
    final engine = NavVoiceEngine(
      catalog: NavVoiceCatalog.fromMap({'keep_left': _p('keep_left')}),
      audioOutput: rec,
    );
    await engine.handleNavEvent(InstructionEvent(
        stepIndex: 1,
        instruction: '',
        streetName: '',
        maneuverType: -7,
        distanceMeters: 20,
        timeSeconds: 2,
        priority: 0,
        envNext: 'tunnel'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rec.played.single.endsWith('keep_left.mp3'), isTrue);
  });

  test('NavStep reads env_next from the server', () {
    final s = NavStep.fromJson({'sign': -7, 'env_next': 'bridge'}, 3);
    expect(s.envNext, 'bridge');
  });
}

void kobriTests() {
  test('Egypt/Saudi bridges use the kobri clips, other countries keep jisr',
      () async {
    final cat = NavVoiceCatalog.fromMap({
      'take_kobri_keep_left': _p('take_kobri_keep_left'),
      'take_bridge_keep_left': _p('take_bridge_keep_left'),
      'then_take_kobri': _p('then_take_kobri'),
      'then_take_bridge': _p('then_take_bridge'),
    });
    final engine = NavVoiceEngine(catalog: cat, audioOutput: _Rec());
    expect(
        engine.resolveEnvPromptId(
            envNext: 'bridge',
            envVariant: 'kobri',
            maneuverType: -7,
            distanceMeters: 20,
            priority: 0),
        'take_kobri_keep_left');
    expect(
        engine.resolveEnvPromptId(
            envNext: 'bridge', maneuverType: -7, distanceMeters: 20, priority: 0),
        'take_bridge_keep_left');
    expect(engine.resolveChainPromptId(-2, null, envNext: 'bridge', envVariant: 'kobri'),
        'then_take_kobri');
    expect(NavStep.fromJson({'sign': -7, 'env_next': 'bridge', 'env_variant': 'kobri'}, 0).envVariant,
        'kobri');
  });
}
