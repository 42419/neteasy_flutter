import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/stores/search_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<SearchHistoryStore> loadedStore() async {
    final SearchHistoryStore store = SearchHistoryStore();
    await store.load();
    return store;
  }

  test('读之前 loaded 为 false，读完为 true', () async {
    final SearchHistoryStore store = SearchHistoryStore();
    expect(store.loaded, isFalse);
    await store.load();
    expect(store.loaded, isTrue);
    expect(store.items, isEmpty);
  });

  test('最新的在最前面', () async {
    final SearchHistoryStore store = await loadedStore();
    await store.add('海海海');
    await store.add('逆光');
    expect(store.items, <String>['逆光', '海海海']);
  });

  test('重复的词挪到最前面，不会出现两条', () async {
    final SearchHistoryStore store = await loadedStore();
    await store.add('a');
    await store.add('b');
    await store.add('a');
    expect(store.items, <String>['a', 'b']);
  });

  test('首尾空白会被去掉，空词被忽略', () async {
    final SearchHistoryStore store = await loadedStore();
    await store.add('  海海海  ');
    await store.add('   ');
    await store.add('');
    expect(store.items, <String>['海海海']);
  });

  test('超过上限时挤掉最旧的', () async {
    final SearchHistoryStore store = await loadedStore();
    for (int i = 0; i < SearchHistoryStore.maxItems + 5; i++) {
      await store.add('词$i');
    }
    expect(store.items.length, SearchHistoryStore.maxItems);
    expect(store.items.first, '词${SearchHistoryStore.maxItems + 4}');
    expect(store.items.contains('词0'), isFalse);
  });

  test('删除单条与清空', () async {
    final SearchHistoryStore store = await loadedStore();
    await store.add('a');
    await store.add('b');
    await store.remove('a');
    expect(store.items, <String>['b']);
    await store.clear();
    expect(store.items, isEmpty);
  });

  test('写进本地后，新建一个 store 再读能读回来', () async {
    final SearchHistoryStore first = await loadedStore();
    await first.add('海海海');
    await first.add('逆光');

    final SearchHistoryStore second = await loadedStore();
    expect(second.items, <String>['逆光', '海海海']);
  });

  test('登录账号各存一份，换号看不到上一位的历史，游客旧记录也隔离', () async {
    final SearchHistoryStore guest = await loadedStore();
    await guest.add('游客词');

    final SearchHistoryStore first = SearchHistoryStore(uid: 1);
    await first.load();
    expect(first.items, isEmpty, reason: '不能把旧游客键里可能混杂的词带给账号');
    await first.add('甲');

    final SearchHistoryStore second = SearchHistoryStore(uid: 2);
    await second.load();
    expect(second.items, isEmpty);
    await second.add('乙');

    final SearchHistoryStore firstReloaded = SearchHistoryStore(uid: 1);
    await firstReloaded.load();
    expect(firstReloaded.items, <String>['甲']);
    final SearchHistoryStore guestReloaded = await loadedStore();
    expect(guestReloaded.items, <String>['游客词']);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys(),
      containsAll(<String>[
        'search_history',
        'search_history_1',
        'search_history_2',
      ]),
    );
  });

  test('内存里的列表不能被外面改', () async {
    final SearchHistoryStore store = await loadedStore();
    await store.add('a');
    expect(() => store.items.add('x'), throwsUnsupportedError);
  });
}
