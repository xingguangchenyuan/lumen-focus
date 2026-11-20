import 'dart:async';

import 'package:audioplayers/audioplayers.dart' as effects;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as loops;

import '../../../app/settings.dart';

@immutable
class Soundscape {
  const Soundscape(
    this.id,
    this.titleZh,
    this.titleEn,
    this.icon,
    this.detailZh,
    this.detailEn,
  );
  final String id, titleZh, titleEn, detailZh, detailEn;
  final IconData icon;
  String get asset => 'assets/audio/$id.wav';
}

const soundscapes = <Soundscape>[
  Soundscape(
    'rain',
    '细雨',
    'Rain',
    Icons.grain_rounded,
    '窗外，轻轻落下',
    'A soft, steady rainfall',
  ),
  Soundscape(
    'ocean',
    '海浪',
    'Ocean',
    Icons.waves_rounded,
    '让潮汐慢下来',
    'An unhurried tide',
  ),
  Soundscape(
    'forest',
    '森林',
    'Forest',
    Icons.park_outlined,
    '风穿过树梢',
    'Air through the treetops',
  ),
  Soundscape(
    'cafe',
    '咖啡馆',
    'Café',
    Icons.local_cafe_outlined,
    '远处的温柔忙碌',
    'A quiet, distant bustle',
  ),
  Soundscape(
    'fire',
    '篝火',
    'Campfire',
    Icons.local_fire_department_outlined,
    '木柴温暖的回响',
    'Warmth and a little crackle',
  ),
  Soundscape(
    'keyboard',
    '键盘',
    'Keyboard',
    Icons.keyboard_outlined,
    '一起进入心流',
    'A companion at work',
  ),
  Soundscape(
    'river',
    '溪流',
    'Stream',
    Icons.water_outlined,
    '沿着水流呼吸',
    'Follow the flowing water',
  ),
  Soundscape(
    'wind',
    '晚风',
    'Wind',
    Icons.air_rounded,
    '留一点空白',
    'A little open space',
  ),
  Soundscape(
    'brown',
    '棕噪音',
    'Brown noise',
    Icons.graphic_eq_rounded,
    '低沉、柔和、稳定',
    'Low, soft and steady',
  ),
  Soundscape(
    'pink',
    '粉红噪音',
    'Pink noise',
    Icons.equalizer_rounded,
    '细腻的声音底色',
    'An even bed of sound',
  ),
];

@immutable
class SoundAlert {
  const SoundAlert(this.id, this.titleZh, this.titleEn);
  final String id, titleZh, titleEn;
}

const soundAlerts = <SoundAlert>[
  SoundAlert('bell', '清铃', 'Bell'),
  SoundAlert('chime', '风铃', 'Chime'),
  SoundAlert('bowl', '颂钵', 'Singing bowl'),
];

@immutable
class SoundState {
  const SoundState({
    this.isPlaying = false,
    this.loading = false,
    this.activeIds = const {},
    this.error,
  });
  final bool isPlaying, loading;
  final Set<String> activeIds;
  final String? error;
}

final soundProvider = NotifierProvider<SoundController, SoundState>(
  SoundController.new,
);

/// Ten independent loop players preserve each stem's level while the global
/// control applies the master level. Timer calls syncPlayback on phase changes.
class SoundController extends Notifier<SoundState> {
  final Map<String, loops.AudioPlayer> _players = {};
  effects.AudioPlayer? _alert;
  effects.AudioPlayer? _tick;
  effects.AudioPlayer get _alertPlayer => _alert ??= effects.AudioPlayer();
  effects.AudioPlayer get _tickPlayer => _tick ??= effects.AudioPlayer();
  Future<void> _pending = Future.value();
  bool _isBreak = false,
      _isRunning = true,
      _disposed = false,
      _tickBusy = false;
  int _alertRevision = 0;
  DateTime? _lastTick;

  @override
  SoundState build() {
    _disposed = false;
    ref.listen<AppSettings>(settingsProvider, (previous, next) {
      if (previous?.whiteNoiseEnabled != next.whiteNoiseEnabled ||
          previous?.noisePauseOnBreak != next.noisePauseOnBreak ||
          previous?.noiseVolume != next.noiseVolume ||
          !mapEquals(previous?.noiseMix, next.noiseMix)) {
        unawaited(_queueSync());
      }
    });
    ref.onDispose(() {
      _disposed = true;
      for (final player in _players.values) {
        unawaited(player.dispose());
      }
      unawaited(_alert?.dispose());
      unawaited(_tick?.dispose());
    });
    // Restore the saved mix after the provider has finished building.
    Future.microtask(() {
      if (!_disposed) unawaited(_queueSync());
    });
    return const SoundState();
  }

  Future<void> syncPlayback(bool isBreak, {bool isRunning = true}) {
    _isBreak = isBreak;
    _isRunning = isRunning;
    return _queueSync();
  }

  Future<void> _queueSync() {
    _pending = _pending.catchError((Object _) {}).then((_) => _apply());
    return _pending;
  }

  Future<void> _apply() async {
    if (_disposed) return;
    final settings = ref.read(settingsProvider);
    final allowed =
        settings.whiteNoiseEnabled &&
        _isRunning &&
        !(_isBreak && settings.noisePauseOnBreak);
    final selected = <String>{
      for (final sound in soundscapes)
        if ((settings.noiseMix[sound.id] ?? 0) > 0) sound.id,
    };
    state = SoundState(
      loading: allowed && selected.isNotEmpty,
      isPlaying: state.isPlaying,
      activeIds: selected,
    );
    try {
      for (final entry in _players.entries) {
        if (!allowed || !selected.contains(entry.key)) {
          await entry.value.pause();
        }
      }
      if (allowed) {
        for (final id in selected) {
          if (_disposed) return;
          var player = _players[id];
          if (player == null) {
            player = loops.AudioPlayer();
            _players[id] = player;
            await player.setAsset('assets/audio/$id.wav');
            await player.setLoopMode(loops.LoopMode.one);
          }
          await player.setVolume(
            ((settings.noiseMix[id] ?? 0) * settings.noiseVolume).clamp(
              0.0,
              1.0,
            ),
          );
          if (!player.playing) {
            unawaited(
              player.play().catchError((Object error) {
                if (!_disposed) {
                  state = SoundState(
                    activeIds: selected,
                    error: error.toString(),
                  );
                }
              }),
            );
          }
        }
      }
      if (!_disposed) {
        state = SoundState(
          isPlaying: allowed && selected.isNotEmpty,
          activeIds: selected,
        );
      }
    } catch (error) {
      if (!_disposed) {
        state = SoundState(activeIds: selected, error: error.toString());
      }
    }
  }

  Future<void> playAlert(String id) async {
    if (_disposed) return;
    final safeId = soundAlerts.any((a) => a.id == id) ? id : 'bell';
    final revision = ++_alertRevision;
    try {
      // Let the end-of-session cue sit clearly over the ambience.
      for (final player in _players.values) {
        await player.setVolume(player.volume * .32);
      }
      await _alertPlayer.stop();
      await _alertPlayer.play(
        effects.AssetSource('audio/$safeId.wav'),
        volume: .85,
      );
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (!_disposed && revision == _alertRevision) unawaited(_queueSync());
      });
    } catch (error) {
      if (!_disposed) {
        state = SoundState(
          isPlaying: state.isPlaying,
          activeIds: state.activeIds,
          error: error.toString(),
        );
      }
      unawaited(_queueSync());
    }
  }

  Future<void> tick() async {
    if (_disposed || _tickBusy || !ref.read(settingsProvider).tickSound) return;
    final now = DateTime.now();
    if (_lastTick != null &&
        now.difference(_lastTick!) < const Duration(milliseconds: 800)) {
      return;
    }
    _lastTick = now;
    _tickBusy = true;
    try {
      await _tickPlayer.play(
        effects.AssetSource('audio/tick.wav'),
        volume: .16,
      );
    } catch (_) {
      /* The visual timer remains authoritative if audio is unavailable. */
    } finally {
      _tickBusy = false;
    }
  }

  Future<void> stop() async {
    await ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(whiteNoiseEnabled: false));
    await _queueSync();
  }
}
