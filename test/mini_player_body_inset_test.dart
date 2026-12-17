import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/components/mini_player/mini_player.dart';
import 'package:neteasy_flutter/player/playback_feed.dart';
import 'package:neteasy_flutter/stores/player_store.dart';
import 'package:provider/provider.dart';

/// 只保留 PlayerStore 需要的流；同步发事件，让当前歌曲的变化在 pump 前就落到 store。
class _FakePlaybackFeed implements PlaybackFeed {
  final StreamController<MediaItem?> _mediaItem =
      StreamController<MediaItem?>.broadcast(sync: true);
  final StreamController<PlaybackState> _playbackState =
      StreamController<PlaybackState>.broadcast(sync: true);

  void emitItem(MediaItem? item) => _mediaItem.add(item);

  @override
  Stream<MediaItem?> get mediaItem => _mediaItem.stream;

  @override
  Stream<PlaybackState> get playbackState => _playbackState.stream;

  @override
  Stream<String> get messages => const Stream<String>.empty();

  @override
  Stream<List<MediaItem>> get queue => const Stream<List<MediaItem>>.empty();

  @override
  Future<void> playQueue(List<MediaItem> items, int index) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> skipToNext() async {}

  @override
  Future<void> skipToPrevious() async {}

  @override
  Future<void> seek(Duration position) async {}

  Future<void> close() async {
    await _mediaItem.close();
    await _playbackState.close();
  }
}

void main() {
  testWidgets('首次出现当前歌曲时只更新底部内边距，不重建滚动子树也不丢位置', (WidgetTester tester) async {
    final _FakePlaybackFeed feed = _FakePlaybackFeed();
    final PlayerStore store = PlayerStore(feed);
    final ScrollController scroll = ScrollController();
    addTearDown(() async {
      scroll.dispose();
      store.dispose();
      await feed.close();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: MiniPlayerBodyInset(
              child: ListView.builder(
                controller: scroll,
                itemCount: 100,
                itemExtent: 60,
                itemBuilder: (BuildContext context, int index) =>
                    Text('第 $index 首'),
              ),
            ),
          ),
        ),
      ),
    );
    scroll.jumpTo(500);
    await tester.pump();
    final ScrollableState before = tester.state(find.byType(Scrollable));
    expect(scroll.offset, 500);

    feed.emitItem(const MediaItem(id: '42', title: '当前歌曲'));
    await tester.pump();

    expect(store.current?.id, '42');
    expect(
      identical(tester.state(find.byType(Scrollable)), before),
      isTrue,
      reason: '首曲出现不能替换 Scrollable State，否则列表会跳回顶部',
    );
    expect(scroll.offset, 500);
  });

  testWidgets('播放器出现前保留原内边距，出现后加渐隐高度，清除当前歌曲后恢复', (WidgetTester tester) async {
    final _FakePlaybackFeed feed = _FakePlaybackFeed();
    final PlayerStore store = PlayerStore(feed);
    addTearDown(() async {
      store.dispose();
      await feed.close();
    });
    const double baseBottom = 7;
    double readBottom() => double.parse(
      tester.widget<Text>(find.byKey(const ValueKey<String>('bottom'))).data!,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerStore>.value(
        value: store,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              padding: EdgeInsets.only(bottom: baseBottom),
            ),
            child: MiniPlayerBodyInset(
              child: Builder(
                builder: (BuildContext context) => Text(
                  '${MediaQuery.paddingOf(context).bottom}',
                  key: const ValueKey<String>('bottom'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(readBottom(), baseBottom);

    feed.emitItem(const MediaItem(id: '42', title: '当前歌曲'));
    await tester.pump();
    expect(readBottom(), baseBottom + MiniPlayerBar.scrimFadeHeight);

    feed.emitItem(null);
    await tester.pump();
    expect(readBottom(), baseBottom);
  });
}
