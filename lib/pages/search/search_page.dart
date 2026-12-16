import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/ncm_repository.dart';
import '../../components/mini_player/mini_player.dart';
import '../../stores/player_store.dart';
import '../../stores/search_history_store.dart';
import '../../stores/session_store.dart';
import '../../stores/search_home_cache.dart';
import '../../stores/search_store.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/search.dart';
import '../../viewmodels/song.dart';
import 'widgets/clear_history_dialog.dart';
import 'widgets/search_home.dart';
import 'widgets/search_input_bar.dart';
import 'widgets/search_result_view.dart';
import 'widgets/search_suggest_list.dart';

/// 搜索页。三种内容在同一个页面里切换：
///
/// - 首页：输入框是空的 —— 快捷入口、搜索历史、榜单卡
/// - 联想：在输入 —— 联想词列表
/// - 结果：点了搜索 / 联想词 / 历史词 —— 单曲、歌词两个标签
///
/// 状态（联想、结果）在页面自己的 [SearchStore] 里，退出页面就丢；
/// 搜索首页的默认词、榜单由根 Provider 的 [SearchHomeCache] 跨页面复用，
/// 冷启动后第一次进入才请求；搜索历史单独存本地，下次进来还在。
class SearchPage extends StatelessWidget {
  const SearchPage({super.key});

  /// 从任意页面进入搜索。
  static Future<void> open(BuildContext context) {
    return Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SearchPage()));
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchStore>(
          create: (BuildContext context) => SearchStore(
            context.read<NcmRepository>(),
            homeCache: context.read<SearchHomeCache>(),
          ),
        ),
        ChangeNotifierProvider<SearchHistoryStore>(
          create: (BuildContext context) =>
              SearchHistoryStore(uid: context.read<SessionStore>().uid),
        ),
      ],
      child: const _SearchView(),
    );
  }
}

/// 当前显示哪块内容
enum _Mode { home, suggest, result }

class _SearchView extends StatefulWidget {
  const _SearchView();

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  _Mode _mode = _Mode.home;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    // Provider 的 create 在第一次 build 时才执行，所以放到第一帧之后再读
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(context.read<SearchStore>().loadHome());
      unawaited(context.read<SearchHistoryStore>().load());
    });
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  /// 在结果页点输入框：回到联想（用当前的文字取联想词），和其它页一致
  void _onFocusChanged() {
    if (_focus.hasFocus &&
        _mode == _Mode.result &&
        _input.text.trim().isNotEmpty) {
      setState(() => _mode = _Mode.suggest);
      context.read<SearchStore>().onInput(_input.text);
    }
  }

  /// 用户敲字：取联想；删光了就回到首页并丢掉结果。
  void _onChanged(String text) {
    final SearchStore store = context.read<SearchStore>();
    store.onInput(text);
    final bool empty = text.trim().isEmpty;
    if (empty) {
      store.clearResults();
    }
    setState(() => _mode = empty ? _Mode.home : _Mode.suggest);
  }

  /// 提交一次搜索：词填进输入框、收键盘、记进历史、去取结果。
  void _submit(String keyword) {
    final String word = keyword.trim();
    if (word.isEmpty) {
      return;
    }
    _input.value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
    );
    _focus.unfocus();
    unawaited(context.read<SearchHistoryStore>().add(word));
    context.read<SearchStore>().submit(word);
    setState(() => _mode = _Mode.result);
  }

  /// 点「搜索」或键盘搜索键：输入框空着就搜默认词。
  void _onSearchPressed() {
    final String text = _input.text.trim();
    if (text.isNotEmpty) {
      _submit(text);
      return;
    }
    final SearchDefault? fallback = context.read<SearchStore>().defaultWord;
    if (fallback != null) {
      _submit(fallback.keyword);
    }
  }

  /// 点输入框里的 ×：清空并回到首页，光标留在输入框里。
  void _onClearInput() {
    _input.clear();
    _onChanged('');
    _focus.requestFocus();
  }

  /// 联想 / 结果页按返回：先回首页（清空输入），首页再按才退出搜索。
  void _backToHome() {
    _input.clear();
    _focus.unfocus();
    final SearchStore store = context.read<SearchStore>();
    store.onInput('');
    store.clearResults();
    setState(() => _mode = _Mode.home);
  }

  Future<void> _confirmClearHistory() async {
    final SearchHistoryStore history = context.read<SearchHistoryStore>();
    if (await confirmClearHistory(context)) {
      unawaited(history.clear());
    }
  }

  /// 点搜索结果里的一首。
  ///
  /// 目前只播这一首（队列里就它一个）。以后要加「播放整个搜索结果」的开关时，
  /// 在这里按开关决定传一首还是传整个结果列表即可。
  void _playSong(Song song) {
    unawaited(context.read<PlayerStore>().playQueue(<Song>[song]));
  }

  void _playAll(List<Song> songs) {
    unawaited(context.read<PlayerStore>().playQueue(songs));
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String hint = context.select<SearchStore, String>(
      (SearchStore store) => store.defaultWord?.hint ?? '搜索歌曲、歌手、歌词',
    );
    return PopScope(
      // 首页可以直接退出；联想、结果页先回首页
      canPop: _mode == _Mode.home,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          _backToHome();
        }
      },
      child: Scaffold(
        backgroundColor: colors.background,
        extendBody: true,
        bottomNavigationBar: MiniPlayerBar(
          safeBottom: true,
          scrimColor: colors.background,
        ),
        body: MiniPlayerBodyInset(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                SearchInputBar(
                  controller: _input,
                  focusNode: _focus,
                  hint: hint,
                  onBack: () => Navigator.of(context).maybePop(),
                  onChanged: _onChanged,
                  onSubmit: _onSearchPressed,
                  onClear: _onClearInput,
                ),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_mode) {
      case _Mode.home:
        return SearchHome(
          onTapHistory: _submit,
          onClearHistory: _confirmClearHistory,
        );
      case _Mode.suggest:
        final List<SearchSuggestion> suggestions = context
            .select<SearchStore, List<SearchSuggestion>>(
              (SearchStore store) => store.suggestions,
            );
        return SearchSuggestList(
          suggestions: suggestions,
          onTap: (SearchSuggestion item) => _submit(item.keyword),
        );
      case _Mode.result:
        return SearchResultView(onPlaySong: _playSong, onPlayAll: _playAll);
    }
  }
}
