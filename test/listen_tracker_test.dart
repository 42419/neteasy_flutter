import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/player/listen_tracker.dart';

void main() {
  late DateTime now;
  late ListenTracker tracker;

  void tick(int seconds) => now = now.add(Duration(seconds: seconds));

  setUp(() {
    now = DateTime(2026, 11, 28, 10);
    tracker = ListenTracker(clock: () => now);
  });

  test('出声满 30 秒：finish 返回记录，带上歌曲、来源和秒数', () {
    tracker.begin(123, sourceId: 456, duration: const Duration(minutes: 4));
    tracker.setPlaying(true);
    tick(45);
    final ListenRecord? record = tracker.finish();
    expect(record, isNotNull);
    expect(record!.songId, 123);
    expect(record.sourceId, 456);
    expect(record.seconds, 45);
    expect(tracker.active, isFalse);
  });

  test('不满 30 秒：不上报（被很快切走）', () {
    tracker.begin(1, duration: const Duration(minutes: 4));
    tracker.setPlaying(true);
    tick(12);
    expect(tracker.finish(), isNull);
  });

  test('暂停、缓冲的时间不算：只数真正出声的', () {
    tracker.begin(1, duration: const Duration(minutes: 4));
    tracker.setPlaying(true);
    tick(20);
    tracker.setPlaying(false); // 暂停 100 秒
    tick(100);
    tracker.setPlaying(true);
    tick(20);
    final ListenRecord? record = tracker.finish();
    expect(record!.seconds, 40);
  });

  test('重复通知同一状态不会重置起点或多算', () {
    tracker.begin(1, duration: const Duration(minutes: 4));
    tracker.setPlaying(true);
    tick(10);
    tracker.setPlaying(true); // 又来一次「在出声」
    tick(25);
    expect(tracker.finish()!.seconds, 35);
  });

  test('finish 时还在出声：把最后一段也算进去', () {
    tracker.begin(1, duration: const Duration(minutes: 4));
    tracker.setPlaying(true);
    tick(31);
    expect(tracker.finish()!.seconds, 31);
  });

  test('比 30 秒还短的短曲：听到 80% 就算', () {
    tracker.begin(1, duration: const Duration(seconds: 20));
    tracker.setPlaying(true);
    tick(15); // 门槛 = 20 × 0.8 = 16 秒，15 秒不够
    expect(tracker.finish(), isNull);

    tracker.begin(1, duration: const Duration(seconds: 20));
    tracker.setPlaying(true);
    tick(16);
    expect(tracker.finish(), isNotNull);
  });

  test('没有来源时 sourceId 为 null', () {
    tracker.begin(7, duration: const Duration(minutes: 3));
    tracker.setPlaying(true);
    tick(60);
    expect(tracker.finish()!.sourceId, isNull);
  });

  test('cancel 丢掉计时：之后 finish 什么也没有', () {
    tracker.begin(1, duration: const Duration(minutes: 3));
    tracker.setPlaying(true);
    tick(60);
    tracker.cancel();
    expect(tracker.finish(), isNull);
    expect(tracker.active, isFalse);
  });

  test('没 begin 就 finish / setPlaying：不报错也不产生记录', () {
    tracker.setPlaying(true);
    tick(60);
    expect(tracker.finish(), isNull);
  });

  test('begin 新歌会丢掉上一首没结算的计时', () {
    tracker.begin(1, duration: const Duration(minutes: 3));
    tracker.setPlaying(true);
    tick(60);
    tracker.begin(2, duration: const Duration(minutes: 3));
    tick(10);
    tracker.setPlaying(true);
    tick(5);
    expect(tracker.finish(), isNull); // 第二首只出声 5 秒
  });
}
