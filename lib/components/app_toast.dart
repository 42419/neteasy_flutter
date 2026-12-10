import 'package:material_ui/material_ui.dart';

/// 页面级一句话提示：先收起当前那条再弹，1 秒后自动消失。
///
/// 「暂未支持」这类占位统一走这里，不要在页面里各写一份 `_toast`。
/// 播放器的提示不用它：音频事件可能在任何页面到达，那边用的是全局
/// `ScaffoldMessengerKey`（见 `routes/app_router.dart`）。
void showAppToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 1)),
    );
}
