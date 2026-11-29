// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => '刻光';

  @override
  String get tabFocus => '专注';

  @override
  String get tabTasks => '任务';

  @override
  String get tabStats => '统计';

  @override
  String get tabSettings => '我的';

  @override
  String get backgroundTimerTitle => '计时仍在后台继续';

  @override
  String get backgroundTimerDescription =>
      '离开应用后，刻光仍会按原定时间计时。开启通知后，计时结束时会收到提醒。';

  @override
  String get stayInApp => '留在这里';

  @override
  String get leaveApp => '退到后台';

  @override
  String get androidTimerDisplayTitle => '后台计时显示';

  @override
  String get androidTimerDisplayOff => '关闭';

  @override
  String get androidTimerDisplayFloating => '悬浮小窗';

  @override
  String get androidTimerDisplayCapsule => '顶部胶囊';

  @override
  String get androidTimerDisplayOffDescription =>
      '默认关闭。选择显示方式后，可在使用其他应用时查看剩余时间。';

  @override
  String get androidTimerDisplayFloatingDescription => '可拖动的小窗，放在顺手的位置查看计时。';

  @override
  String get androidTimerDisplayCapsuleDescription =>
      '倒计时以紧凑胶囊固定在屏幕顶部，位于状态栏下方。';

  @override
  String get androidTimerDisplayOverlayPermission => '显示在其他应用上层';

  @override
  String get androidTimerDisplayChecking => '读取中…';

  @override
  String get androidTimerDisplayAllowed => '已允许';

  @override
  String get androidTimerDisplayPermissionNeeded => '需要授权';

  @override
  String get androidTimerDisplayUnknown => '状态未知';

  @override
  String get androidTimerDisplayGrantPermission => '允许悬浮窗显示';

  @override
  String get androidTimerDisplayOpenSettings => '悬浮窗设置';

  @override
  String get androidTimerDisplayPermissionHint =>
      '请在系统设置中允许刻光显示在其他应用上层。未授权时，计时仍会正常进行。';

  @override
  String get androidTimerDisplayPermissionReadError => '无法读取权限状态，可打开悬浮窗设置查看。';

  @override
  String get androidTimerDisplaySettingsOpenError => '未能打开悬浮窗设置，请在设备设置中找到刻光。';

  @override
  String get startupTitle => '刻光未能启动';

  @override
  String get startupDescription => '请重新打开应用，并检查设备剩余存储空间。';

  @override
  String get copy10dfedbde8 => '文件为空或超过 20 MB，请选择较小的 JSON 备份。';

  @override
  String get copy69cb9227b7 => '备份版本不受支持，请选择受支持的刻光 JSON 备份。';

  @override
  String get copy1f699820cf => '壁纸图片超过 5 MB，请缩小图片后重新导出。';

  @override
  String get copy24fa47cae3 => '备份中的壁纸不完整或不安全，未更改现有数据。';

  @override
  String get copy1aa10a636c => '备份内容无效或数据关联不完整，请选择完整的 Lumen Focus JSON 备份。';

  @override
  String get copye1ed1e9169 => '恢复被中断，部分数据可能已更改。请保留备份文件并重新导入。';

  @override
  String get copybb77bc324b => '操作未能完成，请检查文件权限、可用空间后重试。';

  @override
  String get copy17eebc95e5 => 'Lumen Focus 数据备份';

  @override
  String get copyb2449f7b11 => '已取消分享。';

  @override
  String get copye13237561c => '备份已交给系统分享。';

  @override
  String get copy48f0596c0b => '导出备份';

  @override
  String get copy66ac47bf99 => '已取消导出。';

  @override
  String get copy8cfb66dbea => '备份已导出，含设置与当前壁纸。';

  @override
  String get copyc62824cfe3 => '选择 JSON 备份';

  @override
  String get copya54376ee37 => '备份已导入。当前计时已重置。';

  @override
  String get copy5a40d51e65 => '清空数据';

  @override
  String get copya6ec18e391 => '此设备的数据已清空，设置已恢复默认。';

  @override
  String get copyf8574dcd1a => '数据与备份';

  @override
  String get copy965a990ca4 => '任务、记录与设置由应用保存在设备内。更换设备前请主动导出 JSON 备份。';

  @override
  String get copy756c8536e5 => '备份检查通过';

  @override
  String get copy2afc48fea7 => '这是纯数据备份，你的显示与声音设置将保留。';

  @override
  String get copy059744f988 => '导入将替换此设备的任务、记录、目标与预设，并停止当前计时。建议先导出一份当前备份。';

  @override
  String get copya71d0f39c2 => '替换并导入';

  @override
  String get copyb0f25cbc8d => '取消导入';

  @override
  String get copy40503e1076 => '清空此设备的全部数据';

  @override
  String get copyd0bad83755 => '任务、专注记录、目标、徽章、预设、导入的壁纸及设置都会被移除。此操作无法撤销，请先保存备份。';

  @override
  String get copy1f3c1e04da => '永久清空数据';

  @override
  String get copy8253f925af => '保留数据';

  @override
  String get copy4fd6c9ba24 => '导出 JSON 备份';

  @override
  String get copy81185e4a64 => '保存任务、记录、目标、设置和壁纸';

  @override
  String get copy245fed3ecc => '分享备份';

  @override
  String get copye3140e5153 => '发送一份 JSON 文件到你选择的位置';

  @override
  String get copy2c18f341b4 => '导入 JSON 备份';

  @override
  String get copy7a1eac1369 => '先检查内容，再由你确认替换';

  @override
  String get copy5e03588964 => '清空数据';

  @override
  String get copyfc7ea30a1b => '需要输入确认文字';

  @override
  String get copy9730a72f4d =>
      '备份上限 20 MB；每张壁纸不超过 5 MB。备份文件包含你的任务与备注，请保存在可信的位置。';

  @override
  String get copy3dbf6536af => '正在处理，请稍候…';

  @override
  String get copye51b5449e5 => '设置未能保存，请重试。';

  @override
  String get copy07b7d7a07a => '显示';

  @override
  String get copya5cdd9b1f6 => '让时间以你喜欢的方式呈现。';

  @override
  String get copyb17c71d5e1 => '专注 · 字体预览';

  @override
  String get copy28c51c9844 => '时间字体';

  @override
  String get copy5b103db0e0 => '系统';

  @override
  String get copy713f4d9fa1 => '轻盈';

  @override
  String get copyfdf1e0b02b => '等宽';

  @override
  String get copy0962f24fd7 => '衬线';

  @override
  String get copyc67e561fed => '圆环样式';

  @override
  String get copyc7da8bd1b0 => '细环';

  @override
  String get copy2a00ccc0d6 => '粗环';

  @override
  String get copy93225cb570 => '纯数字';

  @override
  String get copya5efd0d8d0 => '翻页钟';

  @override
  String get copy57cb6d1bf5 => '显示秒';

  @override
  String get copy1e447cde37 => '沉浸模式保持常亮';

  @override
  String get copy2595ead835 => '专注时无需反复唤醒屏幕。';

  @override
  String get copyb8c8075270 => '外观';

  @override
  String get copy1f436457c6 => '跟随系统';

  @override
  String get copyedd20386ac => '浅色';

  @override
  String get copy15d090811c => '深色';

  @override
  String get copy310f459270 => '语言';

  @override
  String get copy9d3b661e75 => '壁纸与主题';

  @override
  String get copya984101ca1 => '为专注和休息各留一片风景';

  @override
  String get copy0ad5b990e9 => '计时设置';

  @override
  String get copyf480cc991d => '声音与通知';

  @override
  String get copye25fe56724 => '提示音、环境音与提醒权限';

  @override
  String get copy4488dd9124 => '时间字体、圆环、常亮与语言';

  @override
  String get copyad11be78e2 => '目标与计划';

  @override
  String get copy19c73da161 => '设定一个可以持续的小目标';

  @override
  String get copy4531d1f158 => '徽章墙';

  @override
  String get copy20d365ea75 => '每一次专注，都有迹可循';

  @override
  String get copya8575a6a6c => '导出、分享、导入与清空';

  @override
  String get copye409350800 => '关于 Lumen Focus';

  @override
  String get copy5f8a5d2235 => '版本 0.1.1 · 设备内存储';

  @override
  String get copy3bdcd439ff => '我的';

  @override
  String get copyf8df4b2c49 => '计时、外观与设备数据';

  @override
  String get copy9037e357c0 => '当前节奏';

  @override
  String get copy6518569046 => '一段专注，一段留白。';

  @override
  String get copyc22e87cd80 => '关于';

  @override
  String get copyeaad381417 => '版本 0.1.1';

  @override
  String get copy00c616ca34 => '专注与休息';

  @override
  String get copy99b5f9c58b =>
      '一次只做一件事。专注 25 分钟，休息 5 分钟；每完成 4 轮，留一段更长的休息。你可以随时在计时设置里调整节奏。';

  @override
  String get copy957f846b49 => '你的数据属于你';

  @override
  String get copy755ca9630a =>
      '无需账号，应用功能使用设备内保存的任务、专注记录与设置。Android 已配置关闭云备份，并排除系统备份与设备迁移的数据提取；具体执行仍受 Android 版本、设备厂商和系统设置影响，需要在目标设备确认。iOS 系统备份由设备与 iCloud 设置管理。你主动导出或分享的 JSON 文件会交给所选目标，请妥善保存。卸载应用或更换设备前，请先保存 JSON 备份。';

  @override
  String get copy62476e0304 => '开源许可';

  @override
  String get copy9f8736ce7b => '许可信息暂时无法读取。';

  @override
  String get copyafb24be9de => '无法读取权限状态，可前往系统设置查看。';

  @override
  String get copy3c62e29800 => '未能打开权限申请，请前往系统设置。';

  @override
  String get copy1b0a96d3d0 => '声音暂时无法播放，请检查设备音量。';

  @override
  String get copy101fad399c => '读取中…';

  @override
  String get copy049b837b6b => '此平台不支持';

  @override
  String get permissionStatusUnknown => '状态未知';

  @override
  String get copydc6b5060e8 => '已允许';

  @override
  String get copyd65f371dd2 => '未允许';

  @override
  String get copy836a2e3008 => '清铃';

  @override
  String get copy7544e05d30 => '风铃';

  @override
  String get copy660b629e13 => '颂钵';

  @override
  String get copy938b32d355 => '用轻轻的一声，提醒自己换个节奏。';

  @override
  String get copy37429cd9f6 => '结束提示音';

  @override
  String get copyd9a31a45e0 => '白噪音默认音量';

  @override
  String get copy99fd45468a => '打开白噪音混音';

  @override
  String get copy43ff3c8c6c => '震动反馈';

  @override
  String get copy6943971c22 => '滴答声';

  @override
  String get copyb4a4fc138e => '仅在专注计时进行时播放。';

  @override
  String get copy91992f037f => '提醒权限';

  @override
  String get copye0d1fbb42c => '通知';

  @override
  String get copyf4d4b5f5a7 => '精确计时提醒';

  @override
  String get copy8d8f4e36ab => '允许通知后，锁屏或离开应用时也能收到计时结束与计划提醒。你可以随时在系统设置中关闭。';

  @override
  String get copy9016edf1e5 => '开启通知';

  @override
  String get copy6a0e19b7e1 => '允许精确提醒';

  @override
  String get copybb29fcf4a1 => '请在设备的系统设置中找到 Lumen Focus。';

  @override
  String get copy2d4e182e29 => '系统设置';

  @override
  String get copy9509694696 => '预设未能保存，请重试。';

  @override
  String get copy414c2063d5 => '撤销';

  @override
  String get copy58315e59ab => '未能恢复预设，请重试。';

  @override
  String get copy2e1cf41c1c => '预设未能删除，请重试。';

  @override
  String get copy9ca27ae3f2 => '找到适合你的节奏，设置会自动保存。';

  @override
  String get copy708c99b3ef => '常用节奏 · 专注 / 休息';

  @override
  String get copy6cadcf1b63 => '专注时长';

  @override
  String get copya2de87bb3b => '短休息';

  @override
  String get copyc8fd541c14 => '长休息';

  @override
  String get copy21c8e9a81c => '长休息间隔';

  @override
  String get copyb27e86fbb8 => '我的预设';

  @override
  String get copy2b6330939f => '删除预设';

  @override
  String get copycf5204e80a => '自定义预设暂时无法读取。';

  @override
  String get copyd220332704 => '预设名称';

  @override
  String get copy6299928dd9 => '例如：阅读一章';

  @override
  String get copyd94a8eaf28 => '取消';

  @override
  String get copy6ca89dcf76 => '保存为自定义预设';

  @override
  String get copy3b97659d6d => '自动衔接';

  @override
  String get copy2ed325863d => '自动开始休息';

  @override
  String get copya94f6630ef => '自动开始下一个番茄';

  @override
  String get copyf622a15fcb => '严格模式';

  @override
  String get copyadbafc5f8c => '专注进行中不能暂停；仍可长按放弃。';

  @override
  String get copy4f210530eb => '分钟 · 专注 / 休息';

  @override
  String get copyfbd8cee012 => '关闭';

  @override
  String get copy0c0fd32789 => '未能保存，请重试或跳过此步骤。';

  @override
  String get copy310f51354e => '在恰好的时刻提醒你';

  @override
  String get copy8096e2c1ae => '先了解提醒的用途，再决定是否允许。';

  @override
  String get copy506149bf84 => '专注结束时，轻轻提醒你休息；计划开始时，提醒你留一段时间给自己。锁屏或离开应用时也能收到。';

  @override
  String get copyb73959e9ea => '通知是可选的。你可以随时在系统设置中更改。';

  @override
  String get copy604a94ba20 => '继续申请通知权限';

  @override
  String get copy6dc2fb6c11 => '以后再说';

  @override
  String get copy25a2fa17c9 => '通知暂时未开启。你仍然可以开始，之后在设置里更改。';

  @override
  String get copyb326e56b27 => '专注 25 分钟，然后休息 5 分钟';

  @override
  String get copy45002b7ca2 => '只做一件事';

  @override
  String get copyd4fb767418 => '给专注一段时间，\n也给自己留白。';

  @override
  String get copy936cbfb8b0 => '专注 25 分钟，休息 5 分钟。\n每完成 4 轮，休息久一点。';

  @override
  String get copy971dbda3af => '选一片专注的风景';

  @override
  String get copy142b53f2d0 => '它会陪伴你的专注与休息。\n之后可以随时换成自己的照片。';

  @override
  String get copy3831feecfe => '从一个小目标开始';

  @override
  String get copydb83291ce8 => '每天积累一点专注，目标可以随时调整。';

  @override
  String get copy737860138c => '每日番茄目标';

  @override
  String get copydc69365215 => '减少目标';

  @override
  String get copy3a6bfe32a7 => '增加目标';

  @override
  String get copy5f5002b668 => '让提醒替你记住时间';

  @override
  String get copyb27471058f => '专注结束或计划开始时收到提醒，锁屏后也不必惦记。通知完全可选。';

  @override
  String get copy88a87b1828 => '通知已开启';

  @override
  String get copy4ca735f883 => '正在申请…';

  @override
  String get copyda2ee26a2f => '了解并开启通知';

  @override
  String get copy114a0e5d88 => '跳过';

  @override
  String get copy4c8592ba9a => '保存中…';

  @override
  String get copy414cb1fe73 => '开始专注';

  @override
  String get copya4bd825580 => '继续';

  @override
  String get copy5bf6faaf7c => '上一步';

  @override
  String get copy2638457f97 => '选择时间';

  @override
  String get copyd258904abf => '确定时间';

  @override
  String get copy9422756344 => '请填写有效的起止时间与专注时长。';

  @override
  String get copyf184dc45da => '实际专注时长不能超过起止时间。';

  @override
  String get copy84df688dbc => '专注记录不能晚于当前时间。';

  @override
  String get copy873de788bb => '记录保存失败，请重试。';

  @override
  String get copy705005f2d5 => '把认真投入的时间留在这里。';

  @override
  String get copy4371da783e => '开始';

  @override
  String get copy6d5eacb5a4 => '结束';

  @override
  String get copy053ac992d8 => '结束时间为次日';

  @override
  String get copyb9e60916cf => '实际专注时长（分钟）';

  @override
  String get copy764bc68491 => '有暂停时可缩短实际时长';

  @override
  String get copyea28351f9d => '关联任务';

  @override
  String get copy7eb94f2df2 => '自由专注';

  @override
  String get copyb1eff7f06e => '备注';

  @override
  String get copy422046635c => '这次专注做了什么？';

  @override
  String get copy9a62c6f9c2 => '专注度';

  @override
  String get copy9e4fa82b3d => '计为一个已完成番茄';

  @override
  String get copy72b4dcfce6 => '保存记录';

  @override
  String get copydc5fe6dde0 => '专 注 轨 迹';

  @override
  String get copy64ef9563ff => '时间看得见';

  @override
  String get copy392837d566 => '目标与计划';

  @override
  String get copy694eea04f8 => '记录读取失败';

  @override
  String get copy2cd6945de5 => '重试';

  @override
  String get copyc4011a836e => '本周';

  @override
  String get copy90075b23b2 => '累计';

  @override
  String get copy9868208e88 => '上一周期';

  @override
  String get copy959d0e0f6d => '下一周期';

  @override
  String get copyb1381ce48f => '专注记录';

  @override
  String get copy723e7e56b1 => '补记';

  @override
  String get copy6277d13dd0 => '留一点时间，给重要的事';

  @override
  String get copy5006b86cfb => '完成一次专注，或补记一段投入的时光。';

  @override
  String get copy8b3d5bc2b6 => '补记一次专注';

  @override
  String get copy84f0e93930 => '查看更多记录';

  @override
  String get copy0dbef4ae65 => '今天的投入';

  @override
  String get copy5062d0dde2 => '分钟';

  @override
  String get copy7b17fd9824 => '已删除专注记录';

  @override
  String get copy0135bb3755 => '删除失败，请重试';

  @override
  String get copycfd01bca13 => '恢复失败，请重试';

  @override
  String get copyed035142dc => '编辑';

  @override
  String get copy6cba6a2c08 => '删除';

  @override
  String get copyeb2f42ff32 => ' 次日';

  @override
  String get copybdc91e75e7 => '部分完成';

  @override
  String get copy76c71c02ea => '今天';

  @override
  String get copyf2a820f96a => '补记专注';

  @override
  String get copy4152ea98f9 => '读取失败，点此重试';

  @override
  String get copy744e9ac782 => '这段时间还没有记录';

  @override
  String get copya9bf15a27b => '专注时长柱状图。点击柱子查看记录。';

  @override
  String get copyb1e6ac2ace => '一天中的专注时刻';

  @override
  String get copy33f1d3b2fe => '完成一次专注，发现自己的节奏';

  @override
  String get copy5acea48977 => '时间花在哪里';

  @override
  String get copy9012e917a7 => '点清单，筛选下方记录';

  @override
  String get copy86bd85a49b => '有了专注记录，这里就会亮起来';

  @override
  String get copyee26243ccb => '小时';

  @override
  String get copy279031b7ed => '每一天，都算数';

  @override
  String get copy635fda84e6 => '上一年';

  @override
  String get copy1211c97259 => '下一年';

  @override
  String get copye397a4bd6b => '一';

  @override
  String get copy85dee2f1a9 => '三';

  @override
  String get copya1e69d74b2 => '五';

  @override
  String get copy99e64e23d8 => '少';

  @override
  String get copy641af594da => '多';

  @override
  String get copyfdd29e41eb => '第一束光';

  @override
  String get copy9a94715afb => '说到做到';

  @override
  String get copyef2e785735 => '沉入一小时';

  @override
  String get copy55089fb534 => '十次认真';

  @override
  String get copy0b5e2c8f28 => '七日节奏';

  @override
  String get copy143271fd8e => '积少成山';

  @override
  String get copy8edca1229c => '晨光先行';

  @override
  String get copy9ddcb5c6d8 => '夜色同行';

  @override
  String get copy69b8e1cbc0 => '留下第一条专注记录';

  @override
  String get copy7f4001d282 => '完成当天所有每日目标';

  @override
  String get copy4b6c3f88e6 => '一天累计专注 60 分钟';

  @override
  String get copyd5a6787da8 => '累计完成 10 个番茄';

  @override
  String get copy245cbd4c08 => '连续 7 天达成每日目标';

  @override
  String get copy3506eae67e => '累计完成 100 个番茄';

  @override
  String get copy8f39972987 => '在 05:00–08:00 开始并完成一次专注';

  @override
  String get copyec74e9dc79 => '在 22:00 后开始并完成一次专注';

  @override
  String get copy886ecc6942 => '认真生活的证据';

  @override
  String get copybea64a3bcb => '已获得';

  @override
  String get copy04dd60ae0a => '继续专注，等它点亮';

  @override
  String get copy008f981397 => '知道了';

  @override
  String get copy612859beb2 => '待点亮';

  @override
  String get copyc5b05d1dda => '已删除目标';

  @override
  String get copy786e9ed1db => '操作失败，请重试';

  @override
  String get copy710ae08c1f => '已删除定时计划';

  @override
  String get copyd40ff650a4 => '给每一天一个方向';

  @override
  String get copy5493876e6b => '徽章墙';

  @override
  String get copye280b3c238 => '专注目标';

  @override
  String get copy3efc8ee7d7 => '定时计划';

  @override
  String get copyaacf717537 => '读取失败，点此重试';

  @override
  String get copycc9a17fbe5 => '先从一个小目标开始';

  @override
  String get copy97bae2d4b9 => '每天几个番茄，或每周几小时，由你决定。';

  @override
  String get copybbd1c686e9 => '把专注放进日程';

  @override
  String get copy5c58a634e8 => '设定一个固定时刻，到点收到温柔提醒。';

  @override
  String get copy30dbdeeb99 => '已暂停';

  @override
  String get copyb21c857558 => '目标达成，做得很好';

  @override
  String get copye28a448e3c => '按自己的节奏来';

  @override
  String get copyc577c39bef => '编辑目标';

  @override
  String get copy0a158b068f => '删除目标';

  @override
  String get copy06ab31f865 => '每天';

  @override
  String get copy93fe6b8483 => '未选择日期';

  @override
  String get copy341d1cab2a => '编辑计划';

  @override
  String get copy46f924e682 => '删除计划';

  @override
  String get copy7bf433ccff => '请输入有效目标，番茄数为 1–100，时长为 1–10080 分钟。';

  @override
  String get copyd82c9400d0 => '请选择一个清单。';

  @override
  String get copyf683661b87 => '保存失败，请重试。';

  @override
  String get copy73d1505ab3 => '留一点余地，也给自己一点期待。';

  @override
  String get copy5620083895 => '目标类型';

  @override
  String get copy983da1874c => '每日番茄数';

  @override
  String get copy3564d3dd46 => '每日专注时长';

  @override
  String get copy87be5e1325 => '每周专注时长';

  @override
  String get copy7a1f325345 => '清单每周目标';

  @override
  String get copyf9a7c7e952 => '清单';

  @override
  String get copy49059a3fa2 => '先在任务页创建一个清单。';

  @override
  String get copy353baceb03 => '目标值';

  @override
  String get copyc71285163b => '个番茄';

  @override
  String get copy7b3b996d11 => '启用目标';

  @override
  String get copy6cdb720e47 => '至少选择一天，或关闭这个计划。';

  @override
  String get copy8e1c2e4dea => '计划保存失败，请重试。';

  @override
  String get copy98946fe29b => '到点轻轻提醒你，点通知即可开始。';

  @override
  String get copy260ab59a90 => '重复日期';

  @override
  String get copyfa76475351 => '工作日';

  @override
  String get copy63c56a21d5 => '周末';

  @override
  String get copy1f179c3655 => '预选任务';

  @override
  String get copy41d48cad57 => '启用提醒';

  @override
  String get copyc3ea0ed2a7 => '提醒遵循当前设备的本地时间。可在「声音与通知」中查看通知权限。';

  @override
  String get copyf37da3b6c3 => 'TODAY, WELL SPENT';

  @override
  String get copyc24523e9cb => '今天的目标\n达成了';

  @override
  String get copy84b2724753 => '收下这份专注';

  @override
  String get copyab3fd12921 => '每日番茄';

  @override
  String get copyf951c3236e => '每日专注';

  @override
  String get copy45decad7c6 => '每周专注';

  @override
  String get copy4250212f74 => '给专注一个小目标';

  @override
  String get copya1c9b1fc44 => '设定目标与固定提醒';

  @override
  String get copy4fbc442cfa => '我的徽章';

  @override
  String get copyc91ab97d98 => '声音留白';

  @override
  String get copye3acd139ca => '选几种声音，调成自己的节奏';

  @override
  String get copy868dab5560 => '正在准备声音';

  @override
  String get copy0d71142956 => '正在播放';

  @override
  String get copyd65d2fcf09 => '安静，也很好';

  @override
  String get copycbd9a0d2be => '白噪音';

  @override
  String get copy6e10536ea2 => '混合播放已选声音';

  @override
  String get copy3d0a4c2039 => '总音量';

  @override
  String get copyad6c984911 => '休息时自动暂停';

  @override
  String get copyaedaa152e2 => '声音暂时无法播放。请检查设备音量后重试。';

  @override
  String get copy0d5cc9f847 => '结束提示音';

  @override
  String get copy5c6ec670d7 => '计时滴答声';

  @override
  String get copy0dce0741be => '给专注留一片风景';

  @override
  String get copyf0dd44a7c6 => '专注壁纸';

  @override
  String get copyb859bed42d => '休息壁纸';

  @override
  String get copy019ec6fffd => '选取照片';

  @override
  String get copy7c31f714be => '自选纯色';

  @override
  String get copye97470cfea => '渐变';

  @override
  String get copya98e24f8ca => '模糊';

  @override
  String get copy901a1e954d => '暗化';

  @override
  String get copy306e173f22 => '文字对比度不足时会自动加强遮罩。';

  @override
  String get glassOpacityTitle => '区块不透明度';

  @override
  String get glassOpacityHint => '数值越低越通透，100% 为纯色区块。预览与实际卡片使用相同效果。';

  @override
  String get updateCheckRow => '检查更新';

  @override
  String get updateCheckRowSubtitle => '查看是否有新版本';

  @override
  String get updateSheetTitle => '检查更新';

  @override
  String get updateSheetSubtitle => '更新会保留你的任务、记录与设置。';

  @override
  String get updateUpToDate => '已是最新版本。';

  @override
  String updateVersionLabel(String version) {
    return '新版本 $version';
  }

  @override
  String get updateDownload => '下载更新';

  @override
  String get updateLater => '稍后';

  @override
  String get updateSkipVersion => '忽略此版本';

  @override
  String get updateRetry => '重试';

  @override
  String get updateMandatoryHint => '此版本包含重要修复，建议尽快更新。';

  @override
  String get updateInstall => '立即安装';

  @override
  String get updateInstallHint => '安装时系统会再次确认，应用数据不会丢失。';

  @override
  String get updateOpenSettings => '去允许安装';

  @override
  String get updateErrorNotConfigured => '此版本未配置更新地址。';

  @override
  String get updateErrorTimeout => '连接超时，请检查网络后重试。';

  @override
  String get updateErrorNetwork => '网络连接失败，请稍后重试。';

  @override
  String get updateErrorChecksum => '安装包校验失败，已删除，请重新下载。';

  @override
  String get updateErrorTooLarge => '安装包大小异常，已中止下载。';

  @override
  String get updateErrorInstallPermission => '需要在系统设置中允许刻光安装应用。';

  @override
  String get updateErrorInstall => '未能打开系统安装器，请重试。';

  @override
  String get updateErrorGeneric => '检查更新失败，请稍后重试。';

  @override
  String get copy70eee7c7cf => '跟随壁纸取色';

  @override
  String get copy7cd824ffc2 => '主题色';

  @override
  String get copy0f2b6402a6 => '自动';

  @override
  String get copy29adadc267 => '应用壁纸';

  @override
  String get copy7279cc13aa => '照片来自 Unsplash · 声景与渐变为原创';

  @override
  String get copy0fc55fd728 => '渐变';

  @override
  String get copy9f351afcfa => '裁剪照片';

  @override
  String get copy6d8e64dfe5 => '无法读取照片，请检查相册权限后重试。';

  @override
  String get copy6e9aaa3219 => '选择颜色';

  @override
  String get copy83899acc46 => '色相';

  @override
  String get copyfc2f52fd8e => '饱和度';

  @override
  String get copy921e925a5d => '明度';

  @override
  String get copy54886888c3 => '使用这个颜色';

  @override
  String get copy1abc21e047 => '壁纸未能保存，请再试一次。';

  @override
  String get copyc79284c31d => '实时预览';

  @override
  String get copybafb97cd53 => '全部';

  @override
  String get copy9ff135c083 => '自然';

  @override
  String get copyeaf0395024 => '城市';

  @override
  String get copyb517f686b1 => '极简';

  @override
  String get copyaa46ff04ec => '已删除任务';

  @override
  String get copy063e8aa922 => '计时器正在运行，先结束当前专注再开始这个任务。';

  @override
  String get copy1466170a64 => '新任务';

  @override
  String get copy22f1f2f5fd => '任务簿';

  @override
  String get copy9cfe556ec0 => '把注意力，放回眼前。';

  @override
  String get copy2add18dfdb => '管理清单';

  @override
  String get copyc2ae26e4bd => '全部清单';

  @override
  String get copy8da6f090ef => '清单';

  @override
  String get copy366fee6657 => '计划中的事';

  @override
  String get copy58782c566c => '已完成';

  @override
  String get copy1670bef3c2 => '侧滑操作 · 长按排序';

  @override
  String get copy9f89b87f97 => '还原';

  @override
  String get copy23c91b78cd => '完成';

  @override
  String get copy7cfc7a384d => '标为未完成';

  @override
  String get copyfd4448459f => '完成任务';

  @override
  String get copy84ac0713a7 => '子任务 ·';

  @override
  String get copy04cbb1900b => '开始此任务的专注';

  @override
  String get copyc9eb16c472 => '添加子任务';

  @override
  String get copy1b86306cd9 => '还没有完成记录';

  @override
  String get copyadaf825721 => '这里很安静。';

  @override
  String get copy5e3acccbd3 => '完成的任务会留在这里。';

  @override
  String get copy8049e57edf => '把下一件要做的事记下来。';

  @override
  String get copy881ffbd73a => '创建第一个任务';

  @override
  String get copy8ba0913b69 => '任务暂时无法读取';

  @override
  String get copy053480f229 => '再试一次';

  @override
  String get copybf1ca1e28a => '新建任务';

  @override
  String get copy5795ac949d => '添加子任务';

  @override
  String get copyac200d12cb => '编辑任务';

  @override
  String get copyfd08df6fc3 => '要完成什么？';

  @override
  String get copye7ded3bb51 => '标题';

  @override
  String get copy2fd72ad93c => '番茄数';

  @override
  String get copy0f04f9395a => '减少';

  @override
  String get copye2580a8b8f => '增加';

  @override
  String get copy307dd9cf0b => '优先级';

  @override
  String get copy7a05b0c011 => '整理';

  @override
  String get copy5e3a0bf829 => '截止日期';

  @override
  String get copy05c588b193 => '提醒';

  @override
  String get copy62c7e53ca7 => '重复';

  @override
  String get copy5b9cf6ea35 => '备注';

  @override
  String get copy7e800b4b31 => '补充一点上下文…';

  @override
  String get copy4d5762632b => '保存任务';

  @override
  String get copy38c60d2ee8 => '选择截止日期';

  @override
  String get copyec9ef27ba8 => '设置提醒';

  @override
  String get copy5f5e151063 => '提醒时间';

  @override
  String get copy28ea0ff0e2 => '小时';

  @override
  String get copy791c815fda => '分钟';

  @override
  String get copyadeaf1752f => '应用日期';

  @override
  String get copye06a979f8e => '选择清单';

  @override
  String get copy94d124dce2 => '未分组';

  @override
  String get copy7164bdadb3 => '清除';

  @override
  String get copy3cbc61cd2f => '选择每周重复日';

  @override
  String get copy9d4c15d038 => '应用';

  @override
  String get copy9b2d8be23b => '每月哪一天重复？';

  @override
  String get copya54f77766f => '日期（1–31）';

  @override
  String get copy891f3045c0 => '新建';

  @override
  String get copyc0ed8d2b6e => '清单可以帮你把任务分组。';

  @override
  String get copya70de34e4d => '删除清单';

  @override
  String get copy2308993571 => '新建清单';

  @override
  String get copy84f28b852b => '名称';

  @override
  String get copy64f9f5f785 => '创建清单';

  @override
  String get copy66bb480038 => '已删除清单';

  @override
  String get copy15ea695c95 => '无优先级';

  @override
  String get copyf91dcfe05a => '低优先级';

  @override
  String get copy6257fd6f0f => '中优先级';

  @override
  String get copyaea08b9581 => '高优先级';

  @override
  String message184db490(String value0, String value1, String value2) {
    return '$value0 个任务 · $value1 条专注记录 · $value2 个目标';
  }

  @override
  String messagecd789900(String value0) {
    return '输入「$value0」确认';
  }

  @override
  String message6dbf3c6e(String value0, String value1) {
    return '$value0 分钟专注 · $value1 分钟短休息';
  }

  @override
  String messagefdf42f3c(String value0) {
    return '试听$value0';
  }

  @override
  String message75e9afaa(String value0) {
    return '已删除预设「$value0」';
  }

  @override
  String messagea2451258(String value0) {
    return '$value0 分钟';
  }

  @override
  String messageb73698fd(String value0) {
    return '$value0 轮';
  }

  @override
  String messageb9bceb5b(String value0, String value1, String value2) {
    return '专注 $value0 分钟，休息 $value1 分钟，$value2 轮后长休息';
  }

  @override
  String message478966a0(String value0) {
    return '$value0 轮后，留一段长休息';
  }

  @override
  String messageabfcd5c9(String value0) {
    return '每天 $value0 个番茄';
  }

  @override
  String messageddcf6470(String value0) {
    return '约 $value0 分钟专注';
  }

  @override
  String message93410f21(String value0) {
    return '引导第 $value0 步，共 3 步';
  }

  @override
  String messagee44fbca4(String value0) {
    return '$value0 小时';
  }

  @override
  String message4bd64055(String value0, String value1) {
    return '$value0 小时 $value1 分';
  }

  @override
  String message73557fc5(String value0) {
    return '$value0 星';
  }

  @override
  String messagea39ec421(String value0, String value1, String value2) {
    return '$value0年$value1月$value2日';
  }

  @override
  String messagee17cf874(String value0, String value1) {
    return '$value0年$value1月';
  }

  @override
  String messagec174239f(String value0) {
    return '$value0年';
  }

  @override
  String message0fc646b1(String value0) {
    return '$value0 个番茄';
  }

  @override
  String message1605cd86(String value0, String value1) {
    return '$value0月$value1日的专注';
  }

  @override
  String messagef62f939d(String value0) {
    return '$value0 个番茄，让一天更有分量';
  }

  @override
  String message68609cc2(String value0, String value1) {
    return '$value0月$value1日';
  }

  @override
  String message34b0f793(String value0) {
    return '$value0月';
  }

  @override
  String message310e6a7d(String value0) {
    return '最专注的时段 · $value0:00';
  }

  @override
  String messagee544c588(String value0) {
    return '$value0 天留下专注足迹';
  }

  @override
  String message1ac09f56(String value0) {
    return '最多 $value0 / 天';
  }

  @override
  String message90d63288(String value0, String value1) {
    return '已点亮 $value0 / $value1 枚徽章';
  }

  @override
  String message4a4809f3(String value0, String value1, String value2) {
    return '$value0年$value1月$value2日获得';
  }

  @override
  String message69947c39(String value0) {
    return '连续达成 $value0 天';
  }

  @override
  String messageaabde282(String value0) {
    return '$value0 分钟认真投入\n也记得给自己一点休息。';
  }

  @override
  String messagec45282fd(String value0) {
    return '徽章已点亮 · $value0';
  }

  @override
  String message728c8d77(String value0, String value1) {
    return '$value0 · 每周';
  }

  @override
  String message0b86177d(String value0, String value1) {
    return '$value0 / $value1 个';
  }

  @override
  String message197d9486(String value0, String value1) {
    return '$value0 / $value1 分钟';
  }

  @override
  String messageae8a057d(String value0) {
    return '目标完成 $value0%';
  }

  @override
  String message1366d13f(String value0) {
    return '连续 $value0 天';
  }

  @override
  String get copyfdb2098a12 => '严格模式下专注不可暂停。';

  @override
  String get copye5f2ae771e => '暂时无法计时，请重试。';

  @override
  String get copy72dc23f319 => '这段时间，留给什么？';

  @override
  String get copy799671ea63 => '本次计时结束后可以更换任务。';

  @override
  String get copy6e509e2eca => '不绑定任务，留一点空间';

  @override
  String get copydf8ae214ff => '任务加载失败，稍后重试。';

  @override
  String get copy37951fea78 => '也可以先去任务页，写下想完成的一件事。';

  @override
  String get copyc5b437fca0 => '沉浸模式。双击空白处退出。';

  @override
  String get copy94f8b248f3 => '今日';

  @override
  String get copyf58ab13f88 => '白噪音';

  @override
  String get copy5d6b3bf559 => '沉浸模式';

  @override
  String get copy71fc12ed9f => '计时仍保存在本机，系统提醒暂未同步。点“重试”再次同步；计时本身仍会继续。';

  @override
  String get copy95d83892f4 => '查看结算';

  @override
  String get copyf55ca3af76 => '暂停';

  @override
  String get copyf176dbf414 => '继续专注';

  @override
  String get copy2a9831884b => '开始专注';

  @override
  String get copy22472c965a => '开始休息';

  @override
  String get copy6273bc500f => '跳过本阶段';

  @override
  String get copy6fb15c0897 => '拖动圆环调节时长 · 双击空白进入沉浸';

  @override
  String get copyfe1b91e1b6 => '长按放弃 · 双击空白进入沉浸';

  @override
  String get copy9b93121dbf => '让时间，慢慢有回声。';

  @override
  String get copy12a0d407a8 => '记录暂未保存，请重试。';

  @override
  String get copy8a77d9bbd1 => '无法开始计时，请重试。';

  @override
  String get copy5cb04c0c98 => '一段专注，已完成';

  @override
  String get copyc4c2960985 => '本次 / 分钟';

  @override
  String get copy341c2f61b8 => '今日 / 分钟';

  @override
  String get copyca31fd77fc => '这次的专注感如何？';

  @override
  String get copy7189957a19 => '留下一句笔记（可选）';

  @override
  String get copyd5cf1a1d21 => '刚刚完成了什么？';

  @override
  String get copy72589def92 => '回到休息';

  @override
  String get copy295eb78e4b => '开始休息';

  @override
  String get copyabdae3c9ee => '再来一个';

  @override
  String get copy988a9a8a8f => '长按一秒放弃本次计时';

  @override
  String get copyc5ac8e7481 => '长按一秒放弃';

  @override
  String get copy99fddc203b => '放弃';

  @override
  String get copy397372f84c => '剩余';

  @override
  String get copyfe050e095d => '已暂停';

  @override
  String get copy673b66adc4 => '此刻，只做一件事';

  @override
  String get copycaf083fe67 => '松手设定时长';

  @override
  String messageac699eb3(String value0, String value1) {
    return '$value0 / $value1 个番茄';
  }

  @override
  String message660c076a(String value0, String value1) {
    return '本轮已完成 $value0 / $value1 个番茄';
  }

  @override
  String message446ea1de(String value0, String value1) {
    return '$value0 件待办 · $value1 件完成';
  }

  @override
  String get recoveryRequiredTitle => '需要先恢复数据';

  @override
  String get recoveryRequiredMessage =>
      '上次数据替换尚未完成。为保护现有记录，计时和编辑已暂时停止。请先重试恢复，再继续使用。';

  @override
  String get recoveryRetry => '重试恢复';

  @override
  String get recoveryRetryFailed => '恢复暂时未完成。请检查设备剩余存储空间后重试，或重新打开应用。';

  @override
  String get taskCompleteConfirmTitle => '完成这项任务？';

  @override
  String taskCompleteConfirmMessage(String title) {
    return '“$title”将移至“已完成”，不会被删除。你可以在“已完成”中恢复，也可以在完成后立即撤销。';
  }

  @override
  String get taskCompleteConfirmAction => '确认完成';

  @override
  String get taskSearchAction => '搜索';

  @override
  String get taskBulkAction => '批量整理';

  @override
  String get taskSelectResults => '全选当前结果';

  @override
  String get taskSearchHint => '搜索任务名称或备注';

  @override
  String get taskClearSearch => '清空搜索';

  @override
  String taskSearchScope(int count) {
    return '跨日期及已完成任务搜索 · $count 项，保留清单筛选';
  }

  @override
  String get taskSearchEmpty => '没有匹配的任务，试试其他关键词或清单。';

  @override
  String get taskHistoryUnknown => '完成日期未记录';

  @override
  String taskLoadHistory(int shown, int total) {
    return '已显示 $shown/$total 项，加载更多';
  }

  @override
  String taskSelectedCount(int count) {
    return '已选择 $count 项';
  }

  @override
  String get taskMoveProject => '移动清单';

  @override
  String get taskChangeDate => '调整日期';

  @override
  String taskMoveProjectHelp(int count) {
    return '将移动 $count 项任务（包含全部子任务）。移至不同于父任务的清单时，可能解除与未选中父任务的关联。';
  }

  @override
  String get taskNoProject => '不属于任何清单';

  @override
  String get taskChangeDateHelp =>
      '只调整选中任务。保留截止时刻；已有提醒随日期一起平移，并保留原时刻及提前天数。不会新建提醒。';

  @override
  String get taskDateToday => '今天';

  @override
  String get taskDateTomorrow => '明天';

  @override
  String get taskDatePick => '选择日期…';

  @override
  String get taskDateClear => '移除日期及提醒';

  @override
  String get taskRecurringKeepDate => '重复任务需要保留发生日期，可进入详情单独调整。';

  @override
  String taskOrganizedCount(int count) {
    return '已整理 $count 项任务';
  }

  @override
  String taskSelectTask(String title) {
    return '选择任务：$title';
  }

  @override
  String taskNextRuleDate(String date) {
    return '下次：$date';
  }

  @override
  String get licenseExplanation =>
      '这些声明来自应用依赖、间接依赖，以及 Flutter 引擎和字体等组件。同一组件可能包含多份不同版权声明；这里按组件归类，完整原文均保留。';

  @override
  String get licenseSearchHint => '搜索组件或许可内容';

  @override
  String licenseSummary(int components, int notices) {
    return '$components 个组件 · $notices 份不同声明';
  }

  @override
  String get licenseSearchEmpty => '没有匹配的许可声明';

  @override
  String licenseNoticeCount(int count) {
    return '$count 份许可声明';
  }

  @override
  String licenseNoticeTitle(int number) {
    return '声明 $number';
  }

  @override
  String get taskSearchResults => '搜索结果';

  @override
  String get taskSelectionHint => '点选任务，可多选';

  @override
  String get taskBrowseHint => '侧滑操作 · 长按多选';

  @override
  String get taskReorderHint => '侧滑操作 · 拖动手柄排序';

  @override
  String get taskDeleteConfirmTitle => '删除任务？';

  @override
  String taskDeleteConfirmMessage(String title) {
    return '“$title”将从任务列表中删除，而不是标记为完成。';
  }

  @override
  String taskDeleteDescendants(int count) {
    return '同时删除全部 $count 个下级任务（包括当前未显示的任务）。';
  }

  @override
  String get taskDeleteRecurringWarning => '涉及的重复任务仅删除本次实例，不会停用重复规则。';

  @override
  String get taskDeleteHistoryAndUndo => '已有专注记录会保留。删除后可通过底部提示撤销。';

  @override
  String get taskDeleteChanged => '任务已发生变化，请检查后重新确认删除。';
}
