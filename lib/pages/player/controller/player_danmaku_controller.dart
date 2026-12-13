// ignore_for_file: library_private_types_in_public_api

import 'package:canvas_danmaku/canvas_danmaku.dart' as canvas;
import 'package:kazumi/modules/danmaku/danmaku_module.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/request/apis/danmaku_api.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:mobx/mobx.dart';
import 'package:kazumi/utils/danmaku.dart';

part 'player_danmaku_controller.g.dart';

class PlayerDanmakuController = _PlayerDanmakuController
    with _$PlayerDanmakuController;

enum DanmakuLoadStatus { success, empty, failed }

class DanmakuLoadResult {
  const DanmakuLoadResult({
    required this.danmakus,
    required this.bangumiID,
    required this.status,
  });

  factory DanmakuLoadResult.success({
    required List<DanmakuEntry> danmakus,
    required int bangumiID,
  }) {
    return DanmakuLoadResult(
      danmakus: danmakus,
      bangumiID: bangumiID,
      status: danmakus.isEmpty
          ? DanmakuLoadStatus.empty
          : DanmakuLoadStatus.success,
    );
  }

  factory DanmakuLoadResult.failed({required int bangumiID}) {
    return DanmakuLoadResult(
      danmakus: const [],
      bangumiID: bangumiID,
      status: DanmakuLoadStatus.failed,
    );
  }

  final List<DanmakuEntry> danmakus;
  final int bangumiID;
  final DanmakuLoadStatus status;

  bool get hasDanmakus => status == DanmakuLoadStatus.success;

  bool get isFailed => status == DanmakuLoadStatus.failed;
}

abstract class _PlayerDanmakuController with Store {
  _PlayerDanmakuController({
    required this.isLocalPlayback,
    required this.downloadController,
  });

  final bool Function() isLocalPlayback;
  final DownloadController downloadController;

  late canvas.DanmakuController canvasController;

  final List<DanmakuEntry> danDanmakus = [];
  @observable
  bool danmakuOn = false;
  @observable
  bool danmakuLoading = false;

  int bangumiID = 0;

  double get timelineOffsetSeconds {
    final offset = GStorage.getSetting(SettingsKeys.danmakuTimeOffset);
    return offset;
  }

  // Entries in [from, to); requires from <= to.
  Iterable<DanmakuEntry> danmakusPlayedBetween(Duration from, Duration to) {
    final offset = timelineOffsetSeconds;
    final start = from.inMicroseconds / Duration.microsecondsPerSecond - offset;
    final end = to.inMicroseconds / Duration.microsecondsPerSecond - offset;
    return danDanmakus.getRange(_firstIndexAt(start), _firstIndexAt(end));
  }

  int _firstIndexAt(double seconds) {
    var low = 0;
    var high = danDanmakus.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (danDanmakus[mid].time < seconds) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  @action
  void setDanmakuEnabled(bool value) {
    danmakuOn = value;
  }

  // Apply fetched data only after VideoPageController validates the session.
  Future<DanmakuLoadResult> fetchDanmaku(
    int bangumiId,
    String pluginName,
    int episode, {
    String airDate = '',
  }) async {
    final local = isLocalPlayback();
    if (local) {
      try {
        final cached = await downloadController.getCachedDanmakus(
          bangumiId,
          pluginName,
          episode,
        );
        if (cached != null && cached.isNotEmpty) {
          return DanmakuLoadResult.success(danmakus: cached, bangumiID: 0);
        }
      } catch (e) {
        KazumiLogger().w(
          'PlayerController: failed to read cached danmaku',
          error: e,
        );
      }
    }
    try {
      final result = await DanmakuApi.load(
        bangumiId,
        episode,
        airDate: airDate,
      );
      if (local && result.entries.isNotEmpty) {
        try {
          await downloadController.updateCachedDanmakus(
            bangumiId,
            pluginName,
            episode,
            result.entries,
            result.dandanId,
          );
        } catch (e) {
          KazumiLogger().w(
            'PlayerController: failed to cache danmaku',
            error: e,
          );
        }
      }
      return DanmakuLoadResult.success(
        danmakus: result.entries,
        bangumiID: result.dandanId,
      );
    } catch (e) {
      KazumiLogger().w(
        'PlayerController: failed to load episode danmaku',
        error: e,
      );
      return DanmakuLoadResult.failed(bangumiID: 0);
    }
  }

  @action
  void beginDanmakuLoad() {
    danDanmakus.clear();
    danmakuLoading = true;
  }

  @action
  void applyDanmakuLoad(
    DanmakuLoadResult result, {
    required bool enableDanmaku,
  }) {
    bangumiID = result.bangumiID;
    addDanmakus(result.danmakus);
    danmakuOn = enableDanmaku;
    danmakuLoading = false;
  }

  @action
  void applyUnavailableDanmakuLoad(DanmakuLoadResult result) {
    bangumiID = result.bangumiID;
    danDanmakus.clear();
    danmakuOn = false;
    danmakuLoading = false;
  }

  @action
  void finishDanmakuLoad({bool disableDanmaku = false}) {
    if (disableDanmaku) {
      danDanmakus.clear();
      danmakuOn = false;
    }
    danmakuLoading = false;
  }

  void addDanmakus(List<DanmakuEntry> danmakus) {
    final bool danmakuDeduplicationEnable = GStorage.getSetting(
      SettingsKeys.danmakuDeduplication,
    );

    final List<DanmakuEntry> listToAdd = danmakuDeduplicationEnable
        ? mergeDuplicateDanmakus(danmakus, timeWindowSeconds: 5)
        : danmakus;

    danDanmakus
      ..addAll(listToAdd)
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  void updateDanmakuSpeed(double playerSpeed) {
    final baseDuration = GStorage.getSetting(SettingsKeys.danmakuDuration);
    final followSpeed = GStorage.getSetting(SettingsKeys.danmakuFollowSpeed);

    final duration = followSpeed ? (baseDuration / playerSpeed) : baseDuration;
    canvasController.updateOption(
      canvasController.option.copyWith(duration: duration),
    );
  }
}
