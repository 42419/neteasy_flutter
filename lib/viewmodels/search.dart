import '../utils/highlight.dart';

import 'song.dart';

/// 搜索框的默认词（`/search/default`）。
class SearchDefault {
  const SearchDefault({required this.hint, required this.keyword});

  /// 搜索框里灰色的提示文案，如「情非得已 庾澄庆」
  final String hint;

  /// 搜索框是空的时点「搜索」，实际去搜的词，如「情非得已」
  final String keyword;
}

/// 搜索联想的一条（`/search/suggest/mobile`）。
class SearchSuggestion {
  const SearchSuggestion({
    required this.keyword,
    required this.spans,
    this.tag = '',
    this.skinType = '',
    this.iconUrl = '',
    this.tagUrl = '',
  });

  /// 点进去要搜的词
  final String keyword;

  /// 联想词按命中情况切好的片段，命中的是高亮
  final List<HighlightSpan> spans;

  /// 文字标签：「听过」「热搜」「词」…；没有为空
  final String tag;

  /// 标签的配色类型，如 `colorPrimary1`（红色描边）；没有为空
  final String skinType;

  /// 行首图标（历史记录是时钟，联想是放大镜），服务端给的图片地址
  final String iconUrl;

  /// 行尾的图片标签（比如红心，表示这是你喜欢的歌）；没有为空
  final String tagUrl;
}

/// 结果行下方的小标签：「万人评论」「最近听过」…
class SearchLabel {
  const SearchLabel({required this.text, this.clickable = false});

  final String text;

  /// 可点（带右箭头）
  final bool clickable;
}

/// 「单曲」结果的一行（`/search/song/list/page`）。
class SearchSongHit {
  const SearchSongHit({
    required this.song,
    required this.title,
    required this.titleSuffix,
    required this.artistLine,
    required this.badges,
    required this.labels,
    required this.starCountDesc,
    required this.stared,
  });

  /// 播放用的歌曲信息
  final Song song;

  /// 歌名主标题（不含括号部分），关键词高亮只标在这一段
  final String title;

  /// 接在标题后面的括号部分，已含括号与前导空格：
  /// `(DJ版)`、`（浴室氛围版）`、` (温柔女声)`。没有为空
  final String titleSuffix;

  /// 「歌手 - 专辑」
  final String artistLine;

  /// 歌名下面的角标：原唱 / VIP / 超清母带 / 沉浸声 / SQ，按这个顺序
  final List<String> badges;

  /// 最底下的小标签行，最多两个
  final List<SearchLabel> labels;

  /// 红心旁的数字，如「100w+」
  final String starCountDesc;

  /// 我是不是已经红心了
  final bool stared;
}

/// 「单曲」结果的一页。
class SearchSongPage {
  const SearchSongPage({
    required this.hits,
    required this.totalCount,
    required this.hasMore,
    required this.highlightWords,
  });

  final List<SearchSongHit> hits;
  final int totalCount;
  final bool hasMore;

  /// 要在歌名、歌手里标红的词（服务端分词后的结果）
  final List<String> highlightWords;
}

/// 「歌词」结果的一行（`/search/lyric`）。
class SearchLyricHit {
  const SearchLyricHit({
    required this.song,
    required this.title,
    required this.titleSuffix,
    required this.artistLine,
    required this.badges,
    required this.lyric,
    required this.matchedLyric,
    required this.highlightText,
  });

  final Song song;

  /// 歌名主标题（不含括号部分）
  final String title;

  /// 接在标题后面的括号部分，已含括号与前导空格；没有为空
  final String titleSuffix;

  final String artistLine;
  final List<String> badges;

  /// 整首歌词（不带时间轴），点「展开歌词」时显示
  final String lyric;

  /// 命中的那几行（通常 3 行），收起时显示
  final String matchedLyric;

  /// 命中的词，在歌词里标红
  final String highlightText;
}

/// 「歌词」结果的一页。
class SearchLyricPage {
  const SearchLyricPage({
    required this.hits,
    required this.totalCount,
    required this.hasMore,
  });

  final List<SearchLyricHit> hits;
  final int totalCount;
  final bool hasMore;
}
