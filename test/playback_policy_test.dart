import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/player/playback_policy.dart';

void main() {
  test('第一次失败就跳下一首', () {
    expect(
      shouldSkipAfterFailure(failures: 1, queueLength: 5, nextIndex: 2),
      isTrue,
    );
  });

  test('连败到上限就停，不再往后翻', () {
    // failures 在调用前已经 +1，所以第 3 次失败时是 3
    expect(
      shouldSkipAfterFailure(
        failures: maxConsecutiveFailures,
        queueLength: 5,
        nextIndex: 2,
      ),
      isFalse,
    );
    expect(
      shouldSkipAfterFailure(
        failures: maxConsecutiveFailures - 1,
        queueLength: 5,
        nextIndex: 2,
      ),
      isTrue,
    );
  });

  test('只有一首时不跳（跳也没得跳）', () {
    expect(
      shouldSkipAfterFailure(failures: 1, queueLength: 1, nextIndex: 0),
      isFalse,
    );
  });

  test('没有下一首时不跳', () {
    expect(
      shouldSkipAfterFailure(failures: 1, queueLength: 5, nextIndex: null),
      isFalse,
    );
  });
}
