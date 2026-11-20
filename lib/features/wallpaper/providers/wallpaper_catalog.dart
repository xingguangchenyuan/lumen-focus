import 'package:material_ui/material_ui.dart';

import '../../../app/settings.dart';

enum WallpaperCategory { nature, city, minimal, gradient }

@immutable
class BuiltinWallpaper {
  const BuiltinWallpaper(
    this.id,
    this.titleZh,
    this.titleEn,
    this.category,
    this.seed,
  );
  final String id, titleZh, titleEn;
  final WallpaperCategory category;
  final Color seed;
  String get asset => 'assets/wallpapers/$id.jpg';
  String get thumbnail => 'assets/wallpapers/thumbs/$id.jpg';
  WallpaperChoice get choice =>
      WallpaperChoice(kind: WallpaperKind.builtin, value: id);
}

const builtinWallpapers = <BuiltinWallpaper>[
  BuiltinWallpaper(
    'blue_hour',
    '蓝调时分',
    'Blue hour',
    WallpaperCategory.nature,
    Color(0xffb7bafa),
  ),
  BuiltinWallpaper(
    'alpine_lake',
    '山湖余晖',
    'Alpine lake',
    WallpaperCategory.nature,
    Color(0xffb2c8c5),
  ),
  BuiltinWallpaper(
    'misty_ridge',
    '雾中山脊',
    'Misty ridge',
    WallpaperCategory.nature,
    Color(0xffbecbb4),
  ),
  BuiltinWallpaper(
    'starlit_peak',
    '星下群山',
    'Starlit peak',
    WallpaperCategory.nature,
    Color(0xffa5b9ed),
  ),
  BuiltinWallpaper(
    'quiet_coast',
    '静海',
    'Quiet coast',
    WallpaperCategory.nature,
    Color(0xffb1dad8),
  ),
  BuiltinWallpaper(
    'forest_light',
    '林间光',
    'Forest light',
    WallpaperCategory.nature,
    Color(0xffafc5a3),
  ),
  BuiltinWallpaper(
    'mountain_air',
    '山间呼吸',
    'Mountain air',
    WallpaperCategory.nature,
    Color(0xffacbdd2),
  ),
  BuiltinWallpaper(
    'rainy_street',
    '城市暮色',
    'City dusk',
    WallpaperCategory.city,
    Color(0xffb0bddb),
  ),
  BuiltinWallpaper(
    'city_lights',
    '万家灯火',
    'City lights',
    WallpaperCategory.city,
    Color(0xffe7c5a4),
  ),
  BuiltinWallpaper(
    'tokyo_evening',
    '城市天际线',
    'City skyline',
    WallpaperCategory.city,
    Color(0xffd7a9bc),
  ),
  BuiltinWallpaper(
    'desert_lines',
    '沙丘线条',
    'Desert lines',
    WallpaperCategory.minimal,
    Color(0xffe3c4ac),
  ),
  BuiltinWallpaper(
    'cloud_study',
    '林的纹理',
    'Forest texture',
    WallpaperCategory.minimal,
    Color(0xffbdc7d1),
  ),
  BuiltinWallpaper(
    'peach_haze',
    '桃色薄雾',
    'Peach haze',
    WallpaperCategory.gradient,
    Color(0xffe7b3a2),
  ),
  BuiltinWallpaper(
    'violet_tide',
    '紫色潮汐',
    'Violet tide',
    WallpaperCategory.gradient,
    Color(0xffbcb1e6),
  ),
];

BuiltinWallpaper builtinWallpaper(String id) => builtinWallpapers.firstWhere(
  (wallpaper) => wallpaper.id == id,
  orElse: () => builtinWallpapers.first,
);

const gradientPresets = <List<int>>[
  [0xff202746, 0xffb08a97, 0xfff5bfa2],
  [0xff191c41, 0xff625383, 0xffb798a8],
  [0xff153d4f, 0xff75a3a4, 0xffd4d9c5],
  [0xff213829, 0xff69896a, 0xffced3ad],
  [0xff503d5a, 0xffbb8794, 0xffefc5bc],
  [0xff2c364c, 0xff6f8caa, 0xffcbd8e1],
  [0xff584439, 0xffb18b67, 0xffe3c9a5],
  [0xff151b30, 0xff273d61, 0xff678ca4],
];
