import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/utils/cover_palette.dart';

Uint8List _rgba(List<List<int>> pixels) {
  final Uint8List data = Uint8List(pixels.length * 4);
  for (int i = 0; i < pixels.length; i += 1) {
    final List<int> c = pixels[i];
    data[i * 4] = c[0];
    data[i * 4 + 1] = c[1];
    data[i * 4 + 2] = c[2];
    data[i * 4 + 3] = 255;
  }
  return data;
}

void main() {
  test('彩色封面：按饱和度投票取色相，S/L 用官方实测固定值', () {
    // 一半高饱和纯黄（hue=60 → 落到 60~70 桶，中心 65），一半低饱和灰（不投票）
    final List<List<int>> pixels = <List<int>>[
      for (int i = 0; i < 64; i += 1)
        i.isEven ? const <int>[255, 255, 0] : const <int>[90, 80, 85],
    ];
    final Color? color = CoverPalette.fromPixels(
      _rgba(pixels),
      pixels.length,
      1,
    );

    expect(color, isNotNull);
    final HSLColor hsl = HSLColor.fromColor(color!);
    // 取色相桶中心 65°，8bit 量化回算会有 1~2° 误差
    expect(hsl.hue, closeTo(65, 2));
    expect(hsl.saturation, closeTo(0.16, 0.005));
    expect(hsl.lightness, closeTo(0.33, 0.005));
  });

  test('几乎没有彩色的封面退化成中性灰（默认黑心封面 → (84,84,84)）', () {
    final List<List<int>> pixels = <List<int>>[
      for (int i = 0; i < 16; i += 1) const <int>[128, 128, 128],
    ];
    final Color color = CoverPalette.fromPixels(
      _rgba(pixels),
      pixels.length,
      1,
    )!;
    final HSLColor hsl = HSLColor.fromColor(color);
    expect(hsl.saturation, 0);
    expect(hsl.lightness, closeTo(0.33, 0.001));
  });

  test('尺寸非法或像素不足返回 null', () {
    expect(CoverPalette.fromPixels(Uint8List(3), 1, 1), isNull);
    expect(CoverPalette.fromPixels(Uint8List(0), 0, 0), isNull);
  });
}
