/// 全局常量：不随运行期变化的值都放这里，页面里不要再写字面量。
class AppConstants {
  AppConstants._();

  /// 桌面调试与单元测试用的默认端口。
  ///
  /// Android 上不再写死端口：后端监听系统分配的空闲端口，实际值由
  /// `api/backend_launcher.dart` 通过 MethodChannel 取回后再拼地址。
  static const int backendFallbackPort = 19800;

  /// 默认后端地址（桌面调试 / 测试）；Android 上以 `api/backend_launcher.dart`
  /// 解析出的实际端口为准，这里只是兜底。
  static String get backendBaseUrl => 'http://127.0.0.1:$backendFallbackPort';

  /// 首页二级 tab
  /// 当前只有「推荐」有内容，其余仅保留选中态。
  static const List<String> homeTabs = <String>[
    '心动',
    '推荐',
    '音乐',
    '播客',
    '听书',
    '福利',
  ];

  /// 首页默认选中的 tab 下标（推荐）。
  static const int homeDefaultTab = 1;

  /// 底部导航：三个图标、没有文字标签，颜色运行时着色（见 `assets/icons/`）。
  static const List<String> bottomTabLabels = <String>['首页', '关注', '我的'];

  static const String tabIconHome = 'assets/icons/tab_home.svg';
  static const String tabIconFollow = 'assets/icons/tab_follow.svg';
  static const String tabIconMine = 'assets/icons/tab_mine.svg';

  /// VIP / SVIP 徽章：横条状，viewBox 36×16 与 40×16，按高度 16 显示
  static const String vipBadge = 'assets/icons/vip/vip.svg';
  static const String svipBadge = 'assets/icons/vip/svip.svg';

  /// 等级徽章按 kind（vip/svip）和等级取图，页面不要自己拼路径。
  static String vipLevelIcon(String kind, int level) =>
      'assets/icons/vip/level/$kind$level.svg';

  /// 带 SMIL 动画的等级徽章（40×16，标签会呼吸式伸缩）。
  ///
  /// 只给「我的」页和个人资料页昵称旁那颗用；关注流、评论这些小尺寸场景仍走
  /// [vipLevelIcon] 的静态版。
  static String vipLevelAnimIcon(String kind, int level) =>
      'assets/icons/vip/anim/$kind$level.svg';

  /// 以下几个是单色 SVG，运行时用 srcIn 染色
  /// 多选：三横 + 勾
  static const String multiselectIcon = 'assets/icons/multiselect.svg';

  /// 行内 MV 徽章：圆角方框 + 播放三角
  static const String mvIcon = 'assets/icons/mv.svg';

  /// 首页卡片的播放量耳机（排行榜卡、歌单卡共用）
  static const String headphonesIcon = 'assets/icons/headphones.svg';

  /// 行尾更多（⋮）
  static const String moreIcon = 'assets/icons/more.svg';

  /// 加号：发布动态、新建歌单、我的页新建等所有入口
  static const String addIcon = 'assets/icons/add.svg';

  // ---------- 搜索页 ----------

  /// 顶栏 / 搜索框的放大镜（首页、关注、我的、搜索页共用）
  static const String searchIcon = 'assets/icons/search.svg';

  /// 搜索首页五个快捷入口
  static const String searchSingerIcon =
      'assets/icons/search/search_singer.svg';
  static const String searchStyleIcon = 'assets/icons/search/search_style.svg';
  static const String searchRankingIcon =
      'assets/icons/search/search_ranking.svg';
  static const String searchIdentifyIcon =
      'assets/icons/search/search_identify.svg';
  static const String searchAudiobookIcon =
      'assets/icons/search/search_audiobook.svg';

  /// 搜索历史右侧的清空
  static const String searchClearIcon = 'assets/icons/search/clear.svg';

  /// 单曲结果的喜欢（空心）/ 已喜欢（实心，右上留缺口给数量）。
  /// 三张是 61、61、52×59 的原始网格，渲染时按设计尺寸给 width/height。
  static const String searchLikeIcon = 'assets/icons/search/heart.svg';
  static const String searchLikedIcon = 'assets/icons/search/heart_fill.svg';
  static const String searchAddToNextIcon =
      'assets/icons/search/add_to_next.svg';

  /// 完整实心红心（63×59，没有缺口）：歌词结果行左侧没有数量要压，
  /// 用 [searchLikedIcon] 会缺一块
  static const String searchHeartFullIcon =
      'assets/icons/search/heart_full.svg';

  // ---------- 我的页 ----------

  /// 身份区：性别、勋章数
  static const String profileGenderFemaleIcon =
      'assets/icons/profile/gender_female.svg';
  static const String profileGenderMaleIcon =
      'assets/icons/profile/gender_male.svg';
  static const String profileBadgeIcon = 'assets/icons/profile/badge.svg';

  /// 最近 / 本地 / 网盘 / 云贝与右侧宫格
  static const String profileRecentIcon = 'assets/icons/profile/recent.svg';
  static const String profileLocalIcon = 'assets/icons/profile/local.svg';
  static const String profileCloudIcon = 'assets/icons/profile/cloud.svg';
  static const String profileYunbeiIcon = 'assets/icons/profile/yunbei.svg';
  static const String profileGridIcon = 'assets/icons/profile/grid.svg';

  /// 歌单 / 听歌排行 / 底部操作
  static const String profileRecentTabIcon =
      'assets/icons/profile/recent_tab.svg';

  /// 心形+星芒：我的页「心动模式」胶囊与歌单页「收藏歌单」共用
  static const String heartModeIcon = 'assets/icons/heart_mode.svg';
  static const String profileImportIcon = 'assets/icons/profile/import.svg';
  static const String profileRankIcon = 'assets/icons/profile/rank.svg';
  static const String profileLockIcon = 'assets/icons/profile/lock.svg';
  static const String profilePinIcon = 'assets/icons/profile/pin.svg';

  // ---------- 关注页 ----------
  // 代码与文件对应关系见图标库的 names.csv，代号即文件名：
  //   awf 分享 / aew 已点赞 / aon 右上角加号

  /// 乐迷团
  static const String musicFansIcon = 'assets/icons/follow/music_fans.svg';

  /// 动态底部的评论、未点赞
  static const String feedCommentIcon = 'assets/icons/comment.svg';
  static const String feedPraiseIcon = 'assets/icons/praise.svg';

  /// 已点赞（自带红色，不要再染色）
  static const String feedPraisedIcon = 'assets/icons/praised.svg';

  /// 转发 / 分享
  static const String feedForwardIcon = 'assets/icons/share.svg';

  /// 大图页左上角的关闭（描边色，靠 srcIn 染白）
  static const String viewerCloseIcon = 'assets/icons/close.svg';

  /// 评论输入框右侧三枚单色图标：表情 / 音乐（带加号）/ 图片
  static const String commentEmojiIcon =
      'assets/icons/follow/comment_emoji.svg';
  static const String commentMusicIcon =
      'assets/icons/follow/comment_music.svg';
  static const String commentImageIcon =
      'assets/icons/follow/comment_image.svg';

  /// 动态详情底栏「收藏」的星星（不是歌单详情页的收藏图标）
  static const String collectStarIcon = 'assets/icons/follow/star.svg';

  // ---------- 歌单详情页 ----------
  // 只在这一个页面用，所以放 assets/icons/playlist/；跨页面共用的图标走上面的目录。

  /// 返回/简介右箭头（同一个图标，右箭头旋转 180°）
  static const String playlistBackIcon = 'assets/icons/playlist/back.svg';
  static const String playlistShareIcon = 'assets/icons/playlist/share.svg';
  static const String playlistCommentIcon = 'assets/icons/playlist/comment.svg';
  static const String playlistCollectIcon = 'assets/icons/playlist/collect.svg';

  /// 已收藏：方框内对勾（用户从官方客户端截图转出的矢量）
  static const String playlistCollectedIcon =
      'assets/icons/playlist/collected.svg';
  static const String playlistDownloadIcon =
      'assets/icons/playlist/download.svg';
  static const String playlistFilterIcon = 'assets/icons/playlist/filter.svg';

  /// 迷你播放器：封面底下的黑胶唱片，以及右侧的播放列表图标
  static const String vinylDisc = 'assets/icons/vinyl.svg';
  static const String queueIcon = 'assets/icons/mini_player/queue.svg';

  /// 下拉刷新的音符描边动画
  static const String loadingAnimation = 'assets/anim/netease_loading.json';

  /// 请求网易云图片 CDN（music.126.net）时必须带的头。
  ///
  /// CDN 对不同图片来源的 UA 策略不一致：官方运营图任何 UA 都放行，
  /// 用户上传的封面会拦 `Dart/3.x (dart:io)` 并回 403（实测同一 URL
  /// 只换 UA 就通）。这里用官方 Android 客户端 UA，与后端
  /// `util/request.rs` 的 `UA_API_ANDROID` 保持一致。
  static const Map<String, String> coverHeaders = <String, String>{
    'User-Agent':
        'NeteaseMusic/9.5.61.260802021928(9005061);'
        'Dalvik/2.1.0 (Linux; U; Android 12; HBN-AL00 Build/cd737a2.0)',
    'Referer': 'https://music.163.com/',
  };
}
