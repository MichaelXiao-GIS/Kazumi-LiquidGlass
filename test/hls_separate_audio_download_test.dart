import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/modules/download/download_module.dart';
import 'package:kazumi/request/core/dio_factory.dart';
import 'package:kazumi/services/download/download_manager.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:logger/logger.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

const _master = '''#EXTM3U
#EXT-X-VERSION:7
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="alt",DEFAULT=NO,URI="alt.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="main",DEFAULT=YES,AUTOSELECT=YES,URI="main.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=900000,AUDIO="a"
picture.m3u8
''';

// The two tracks share a URL but have different initialization ranges.
String _track(int offset) =>
    '''#EXTM3U
#EXT-X-VERSION:7
#EXT-X-TARGETDURATION:4
#EXT-X-MAP:URI="tracks.mp4",BYTERANGE="4@$offset"
#EXTINF:4,
#EXT-X-BYTERANGE:5@${offset + 4}
tracks.mp4
#EXTINF:4,
#EXT-X-BYTERANGE:3
tracks.mp4
#EXT-X-ENDLIST
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final payload = List.generate(24, (index) => index);
  final ranges = <String?>[];
  late Directory root;
  late Directory directory;
  late HttpServer server;
  late DownloadEpisode episode;
  late DownloadManager manager;
  late String audioPlaylist;

  late Level level;
  late HttpOverrides? overrides;
  late PathProviderPlatform paths;

  setUpAll(() async {
    level = Logger.level;
    overrides = HttpOverrides.current;
    paths = PathProviderPlatform.instance;
    Logger.level = Level.off;
    DioFactory.reset();
    HttpOverrides.global = null;
    root = await Directory.systemTemp.createTemp('kazumi-hls-');
    PathProviderPlatform.instance = _Paths(root.path);
    Hive.init(root.path);
    await GStorage.init();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      final path = request.uri.path;
      final playlist = switch (path) {
        '/master.m3u8' => _master,
        '/picture.m3u8' => _track(0),
        '/main.m3u8' => audioPlaylist,
        _ => null,
      };
      if (playlist != null) {
        response.headers.contentType = ContentType(
          'application',
          'vnd.apple.mpegurl',
        );
        response.write(playlist);
      } else if (path == '/tracks.mp4') {
        final range = request.headers.value(HttpHeaders.rangeHeader);
        ranges.add(range);
        final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range ?? '');
        if (match == null) {
          response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        } else {
          final start = int.parse(match[1]!);
          final end = int.parse(match[2]!);
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/${payload.length}',
          );
          response.add(payload.sublist(start, end + 1));
        }
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    });
  });

  tearDownAll(() async {
    DioFactory.reset();
    await server.close(force: true);
    await Hive.close();
    PathProviderPlatform.instance = paths;
    HttpOverrides.global = overrides;
    Logger.level = level;
    await root.delete(recursive: true);
  });

  setUp(() async {
    ranges.clear();
    audioPlaylist = _track(12);
    directory = await root.createTemp('episode-');
    manager = DownloadManager();
    episode = DownloadEpisode(
      1,
      'episode',
      0,
      DownloadStatus.pending,
      0,
      0,
      0,
      '',
      directory.path,
      '',
      null,
      '',
      0,
      '',
    );
  });

  Future<void> download() async {
    final done = Completer<void>();
    manager.onProgress = (_, _, current, _) {
      if (!done.isCompleted &&
          (current.status == DownloadStatus.completed ||
              current.status == DownloadStatus.failed)) {
        done.complete();
      }
    };
    await manager.enqueue(
      DownloadRequest(
        recordKey: 'record',
        bangumiId: 1,
        pluginName: 'test',
        episodeNumber: 1,
        m3u8Url: 'http://127.0.0.1:${server.port}/master.m3u8',
        httpHeaders: {},
        adBlockerEnabled: false,
        episode: episode,
      ),
    );
    await done.future.timeout(const Duration(seconds: 15));
  }

  test('offline master links both tracks and extracted fMP4 ranges', () async {
    await download();
    expect(
      episode.status,
      DownloadStatus.completed,
      reason: episode.errorMessage,
    );
    expect(episode.downloadedSegments, 6);
    expect(
      ranges,
      unorderedEquals([
        'bytes=0-3',
        'bytes=4-8',
        'bytes=9-11',
        'bytes=12-15',
        'bytes=16-20',
        'bytes=21-23',
      ]),
    );

    final entry = File(manager.getLocalVideoPath(episode)!);
    final master = await entry.readAsString();
    expect(master, contains('TYPE=AUDIO,GROUP-ID="audio"'));
    expect(master, contains('AUDIO="audio"'));
    expect(master, isNot(contains('http:')));
    final audio = RegExp(r'URI="([^"]+)"').firstMatch(master)![1]!;
    final video = master.trim().split('\n').last;

    Future<void> checkTrack(String name, int offset) async {
      final file = File.fromUri(entry.uri.resolve(name));
      final track = await file.readAsString();
      expect(track, contains('#EXT-X-ENDLIST'));
      expect(track, isNot(contains('BYTERANGE')));
      expect(track, isNot(contains('http:')));
      final init = RegExp(r'#EXT-X-MAP:URI="([^"]+)"').firstMatch(track)![1]!;
      final media = track
          .split('\n')
          .where((line) => line.isNotEmpty && !line.startsWith('#'))
          .toList();
      expect(media, hasLength(2));
      expect(media, everyElement(endsWith('.m4s')));
      Future<List<int>> read(String uri) =>
          File.fromUri(file.uri.resolve(uri)).readAsBytes();
      expect(await read(init), payload.sublist(offset, offset + 4));
      expect(await read(media.first), payload.sublist(offset + 4, offset + 9));
      expect(await read(media.last), payload.sublist(offset + 9, offset + 12));
    }

    await checkTrack(video, 0);
    await checkTrack(audio, 12);
  });

  test('unfinalized EVENT audio is rejected before fetching media', () async {
    audioPlaylist = _track(12)
        .replaceFirst('#EXT-X-VERSION:7', '#EXT-X-PLAYLIST-TYPE:EVENT')
        .replaceFirst('#EXT-X-ENDLIST', '');
    await download();
    expect(episode.status, DownloadStatus.failed);
    expect(episode.errorMessage, contains('音频'));
    expect(manager.getLocalVideoPath(episode), isNull);
    expect(ranges, isEmpty);
  });

  test('offline lookup rechecks both renditions after download', () async {
    audioPlaylist = _track(12)
        .replaceFirst('#EXT-X-VERSION:7', '#EXT-X-PLAYLIST-TYPE:EVENT');
    await download();
    expect(
      episode.status,
      DownloadStatus.completed,
      reason: episode.errorMessage,
    );
    final entry = File(episode.localM3u8Path);
    for (final name in ['video.m3u8', 'audio.m3u8']) {
      final track = File.fromUri(entry.uri.resolve(name));
      final bytes = await track.readAsBytes();
      await track.delete();
      expect(manager.getLocalVideoPath(episode), isNull);
      await track.writeAsBytes([]);
      expect(manager.getLocalVideoPath(episode), isNull);
      await track.writeAsBytes(bytes);
      expect(manager.getLocalVideoPath(episode), entry.path);
    }
  });

  test('legacy single playlists and direct files need no sidecars', () async {
    episode.status = DownloadStatus.completed;
    final playlist = File.fromUri(directory.uri.resolve('playlist.m3u8'));
    await playlist.writeAsString(
      '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:0\n#EXTINF:4,\nseg_00000.ts\n#EXT-X-ENDLIST\n',
    );
    await File.fromUri(directory.uri.resolve('seg_00000.ts'))
        .writeAsBytes(payload);
    episode.localM3u8Path = playlist.path;
    expect(manager.getLocalVideoPath(episode), playlist.path);
    final direct = File.fromUri(directory.uri.resolve('video.mp4'));
    await direct.writeAsBytes(payload);
    episode.localM3u8Path = direct.path;
    expect(manager.getLocalVideoPath(episode), direct.path);
  });

  test('empty default audio cannot publish a silent download', () async {
    audioPlaylist = '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXT-X-ENDLIST\n';
    await download();
    expect(episode.status, DownloadStatus.failed);
    expect(episode.errorMessage, contains('音频分片'));
    expect(manager.getLocalVideoPath(episode), isNull);
    expect(ranges, isEmpty);
  });
}
