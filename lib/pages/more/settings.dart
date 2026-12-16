import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dial.dart';
import '/pages/cockpit/gate.dart';
import '/services/electricity/service.dart';
import '/services/provider.dart';
import '/services/update/service.dart';
import '/services/widget_updater.dart';
import '/main.dart';
import '/types/preferences.dart';
import '/utils/haptic.dart';
import '/utils/meta_info.dart';
import '/utils/navigation.dart';
import '/types/courses.dart';
import '../courses/account/ustb_byyt_sso.dart';
import 'update_dialog.dart';

class _AccentPreset {
  /// [primary] 为空表示跟随系统动态取色，否则是背景底色的种子；
  /// [secondary] 非空表示双拼，作为按钮、开关这类点缀色的种子
  const _AccentPreset(this.primary, [this.secondary]);

  final Color? primary;
  final Color? secondary;
}

// 前两行：动态取色 + 单色（莫兰迪按色相由暖到冷排列）；第三行：主题双拼
const _accentPresets = <_AccentPreset>[
  _AccentPreset(null),
  _AccentPreset(Color(0xFF005B94)), // 北科蓝
  _AccentPreset(Color(0xFFC9A6A1)), // 灰玫瑰
  _AccentPreset(Color(0xFFC5A08E)), // 陶土
  _AccentPreset(Color(0xFFD3C3AC)), // 暖沙
  _AccentPreset(Color(0xFFC4BC96)), // 芥末灰
  _AccentPreset(Color(0xFFAEB38F)), // 橄榄灰
  _AccentPreset(Color(0xFF9DB49E)), // 鼠尾草绿
  _AccentPreset(Color(0xFF93B5AF)), // 雾青
  _AccentPreset(Color(0xFF93A9BE)), // 雾霾蓝
  _AccentPreset(Color(0xFFA5A3C6)), // 灰紫
  _AccentPreset(Color(0xFFBBA1B6)), // 藕荷紫
  _AccentPreset(Color(0xFFA55D4A), Color(0xFFDFD5A4)), // 新年 朱红 + 亮金
  _AccentPreset(Color(0xFF704E7E), Color(0xFFAE7447)), // 万圣节 巫紫 + 南瓜琥珀
  _AccentPreset(Color(0xFF8C3644), Color(0xFF4B6C5B)), // 圣诞节 圣诞红 + 松针绿
  _AccentPreset(Color(0xFFB8C9D5), Color(0xFF4A6B8A)), // 冬至 冰川蓝 + 靛蓝
  _AccentPreset(Color(0xFF404B68), Color(0xFFBFA269)), // 中秋 夜空蓝 + 桂月黄
  _AccentPreset(Color(0xFFDEBAC5), Color(0xFFB1CB9F)), // 樱花季 樱粉 + 嫩柳
];

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  static const _noBorderShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );

  final ServiceProvider _serviceProvider = ServiceProvider.instance;
  final UpdateService _updateService = UpdateService();
  final ElectricityService _electricityService = ElectricityService();
  final TextEditingController _ammeterController = TextEditingController();
  bool _isClearingData = false;
  bool _isCheckingUpdate = false;
  bool _isSavingAmmeter = false;
  bool? _isIgnoringBatteryOptimization;

  @override
  void initState() {
    super.initState();
    _loadSavedAmmeter();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addObserver(this);
      _refreshBatteryOptimizationState();
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _ammeterController.dispose();
    _electricityService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统授权弹窗回到应用时重新查询，已关闭优化就隐藏整项
    if (state == AppLifecycleState.resumed) {
      _refreshBatteryOptimizationState();
    }
  }

  Future<void> _refreshBatteryOptimizationState() async {
    try {
      final ignoring =
          await _batteryChannel.invokeMethod<bool>('isIgnoringBatteryOptimizations');
      if (mounted) {
        setState(() => _isIgnoringBatteryOptimization = ignoring ?? false);
      }
    } catch (_) {
      // 查询失败时保留入口，不因为异常把设置项藏掉
      if (mounted) {
        setState(() => _isIgnoringBatteryOptimization = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SizedBox(height: MediaQuery.of(context).padding.top + 48),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildThemeModeRow(),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildAccentColorPicker(),
          ),
          const SizedBox(height: 24),
          _buildElectricityCard(),
          const SizedBox(height: 16),
          _buildExamModeToggle(),
          const SizedBox(height: 16),
          _buildHolidayToggle(),
          const SizedBox(height: 16),
          if (Platform.isAndroid) ...[
            _buildWidgetFontScaleSlider(),
            const SizedBox(height: 16),
          ],
          if (CockpitGate.isSupportedPlatform) ...[
            _buildCockpitToggle(),
            const SizedBox(height: 16),
          ],
          _buildHapticToggle(),
          const SizedBox(height: 16),
          _buildHomeElementsTile(),
          const SizedBox(height: 16),
          _buildFloatingNavBarToggle(),
          const SizedBox(height: 16),
          _buildCoursesLogoutTile(),
          const SizedBox(height: 24),
          if (Platform.isAndroid && _isIgnoringBatteryOptimization != true) ...[
            _buildBatteryOptimizationTile(),
            const SizedBox(height: 16),
          ],
          _buildNetworkTestTile(),
          const SizedBox(height: 16),
          _buildUpdateTile(),
          const SizedBox(height: 16),
          _buildDataSection(),
          const SizedBox(height: 16),
          _buildAboutTile(),
        ],
      ),
    );
  }

  Widget _buildThemeModeRow() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('配色方案', style: Theme.of(context).textTheme.bodyLarge),
              Text(
                ThemeManager.currentThemeMode.displayName,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: Icon(_getThemeIcon(ThemeManager.currentThemeMode)),
          onPressed: () {
            Haptics.selection();
            ThemeManager.updateThemeMode(
              _getNextThemeMode(ThemeManager.currentThemeMode),
            );
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget _buildAccentColorPicker() {
    const spacing = 10.0;
    const perRow = 6;
    const maxDiameter = 40.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        // 每行固定 6 个：超宽屏保持原尺寸，窄屏按可用宽度等比缩小
        final width = math.min(
          constraints.maxWidth,
          maxDiameter * perRow + spacing * (perRow - 1),
        );
        final diameter = math.min(
          (width - spacing * (perRow - 1)) / perRow,
          maxDiameter,
        );

        final rows = <Widget>[];
        for (var start = 0; start < _accentPresets.length; start += perRow) {
          final end = math.min(start + perRow, _accentPresets.length);
          rows.add(
            Padding(
              padding: EdgeInsets.only(top: start == 0 ? 0 : spacing),
              child: Row(
                children: [
                  for (var i = start; i < end; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        right: i == end - 1 ? 0 : spacing,
                      ),
                      child: _buildAccentDot(_accentPresets[i], diameter),
                    ),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows,
        );
      },
    );
  }

  Widget _buildAccentDot(_AccentPreset preset, double diameter) {
    final theme = Theme.of(context);
    final primary = preset.primary;
    final secondary = preset.secondary;
    final isSelected =
        primary?.toARGB32() == ThemeManager.currentAccentColor?.toARGB32() &&
        secondary?.toARGB32() ==
            ThemeManager.currentSecondaryAccentColor?.toARGB32();

    return GestureDetector(
      onTap: () {
        Haptics.selection();
        ThemeManager.updateAccentColor(primary, secondary);
        setState(() {});
      },
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: isSelected
              ? Border.all(color: theme.colorScheme.primary, width: 3)
              : Border.all(
                  color: theme.colorScheme.outlineVariant,
                  width: 1.5,
                ),
        ),
        child: primary == null
            ? Icon(
                Icons.auto_awesome,
                size: diameter / 2,
                color: theme.colorScheme.primary,
              )
            : ClipOval(
                child: secondary == null
                    ? ColoredBox(color: primary)
                    : Row(
                        // 不拉伸的话 ColoredBox 没有子节点，高度会塌成 0
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: ColoredBox(color: primary)),
                          Expanded(child: ColoredBox(color: secondary)),
                        ],
                      ),
              ),
      ),
    );
  }

  Future<void> _loadSavedAmmeter() async {
    final saved = await _electricityService.getSavedAmmeterNumber();
    if (saved != null && mounted) {
      _ammeterController.text = saved.toString();
    }
  }

  Future<void> _saveAmmeter() async {
    final number = int.tryParse(_ammeterController.text.trim());
    if (number == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入正确的电表号')),
      );
      return;
    }

    setState(() => _isSavingAmmeter = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _electricityService.saveAmmeterNumber(number);
      var message = '电表号已保存';
      try {
        // 保存后立即查询一次，切回首页马上能看到数据；查询失败静默，首页下次打开会自动重试
        final history = await _electricityService.fetchAndRecord(number);
        message = '电表号已保存，剩余电量 ${history.last.remain} kWh';
      } catch (_) {}
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
    } finally {
      if (mounted) setState(() => _isSavingAmmeter = false);
    }
  }

  Widget _buildElectricityCard() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '电费显示',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '输入宿舍电表号后在主页可看到剩余电量',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ammeterController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      hintText: '输入电表号',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _saveAmmeter(),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  onPressed: _isSavingAmmeter
                      ? null
                      : () {
                          Haptics.light();
                          _saveAmmeter();
                        },
                  icon: _isSavingAmmeter
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: const Text('保存'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _getExamModeEnabled() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.examMode ?? false;
  }

  void _setExamModeEnabled(bool value) {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated =
        (existing ?? AppSettings.defaultSettings).copyWith(examMode: value);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );

    if (value) {
      _serviceProvider.storeService.delConfig('curriculum_data');
      _updateWidgetForExamMode();
    } else {
      WidgetUpdater().updateFromCurriculum(null);
    }
    _serviceProvider.notifySettingsChanged();
    setState(() {});
  }

  void _updateWidgetForExamMode() {
    final cached = _serviceProvider.storeService.getPref<CachedExamList>(
      'cached_exams',
      CachedExamList.fromJson,
    );
    if (cached != null && cached.exams.isNotEmpty) {
      WidgetUpdater().updateExams(cached.exams);
    }
  }

  Widget _buildExamModeToggle() {
    final enabled = _getExamModeEnabled();

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '考试模式',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '清除课表，首页与小组件显示考试信息',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(
              value: enabled,
              onChanged: (value) {
                Haptics.selection();
                _setExamModeEnabled(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _getHolidayMode() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.holidayMode ?? false;
  }

  void _setHolidayMode(bool value) {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated =
        (existing ?? AppSettings.defaultSettings).copyWith(holidayMode: value);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );

    if (value) {
      _serviceProvider.storeService.delConfig('curriculum_data');
      WidgetUpdater().updateHoliday();
    } else {
      WidgetUpdater().updateFromCurriculum(null);
    }
    _serviceProvider.notifySettingsChanged();
    setState(() {});
  }

  Widget _buildHolidayToggle() {
    final enabled = _getHolidayMode();

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '假期模式',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '清除课表，小组件显示假期祝福',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(
              value: enabled,
              onChanged: (value) {
                Haptics.selection();
                _setHolidayMode(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  int _getWidgetFontScalePercent() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return (prefs?.widgetFontScalePercent ?? 100).clamp(60, 160);
  }

  void _setWidgetFontScalePercent(int percent) {
    final clamped = percent.clamp(60, 160);
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated = (existing ?? AppSettings.defaultSettings)
        .copyWith(widgetFontScalePercent: clamped);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );
    WidgetUpdater().updateFontScale(clamped);
    setState(() {});
  }

  Widget _buildWidgetFontScaleSlider() {
    final percent = _getWidgetFontScalePercent();
    final theme = Theme.of(context);

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '小组件字体大小',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '$percent%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '按百分比缩放桌面小组件文字（默认 100%）',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Slider(
              value: percent.toDouble(),
              min: 60,
              max: 160,
              divisions: 20,
              label: '$percent%',
              onChanged: (v) {
                final next = v.round();
                if (next != percent) {
                  Haptics.selection();
                  _setWidgetFontScalePercent(next);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _getFloatingNavBarEnabled() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.floatingNavBar ?? false;
  }

  void _setFloatingNavBarEnabled(bool value) {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated =
        (existing ?? AppSettings.defaultSettings).copyWith(floatingNavBar: value);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );
    _serviceProvider.notifySettingsChanged();
    setState(() {});
  }

  Widget _buildFloatingNavBarToggle() {
    final enabled = _getFloatingNavBarEnabled();

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '悬浮底栏',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '将底部导航栏改为居中悬浮胶囊样式',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(
              value: enabled,
              onChanged: (value) {
                Haptics.selection();
                _setFloatingNavBarEnabled(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _getHapticEnabled() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.hapticFeedbackEnabled ?? true;
  }

  void _setHapticEnabled(bool value) {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated = (existing ?? AppSettings.defaultSettings)
        .copyWith(hapticFeedbackEnabled: value);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );
    Haptics.refresh();
    setState(() {});
  }

  Widget _buildHapticToggle() {
    final enabled = _getHapticEnabled();

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '触感反馈',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '按钮点击和手势操作时提供触感反馈',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(
              value: enabled,
              onChanged: (value) {
                Haptics.selection();
                _setHapticEnabled(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _getCockpitMode() {
    final prefs = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.cockpitMode ?? true;
  }

  void _setCockpitMode(bool value) {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated =
        (existing ?? AppSettings.defaultSettings).copyWith(cockpitMode: value);
    _serviceProvider.storeService.putPref<AppSettings>(
      'app_settings',
      updated,
    );
    setState(() {});
  }

  Widget _buildCockpitToggle() {
    final enabled = _getCockpitMode();

    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '看板模式',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '在首页横屏将进入此模式，展示时间与日程信息',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(
              value: enabled,
              onChanged: (value) {
                Haptics.selection();
                _setCockpitMode(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  static const _batteryChannel = MethodChannel('com.lyme.beikenext/battery');

  Future<void> _requestBatteryOptimization() async {
    try {
      await _batteryChannel.invokeMethod('openBatteryOptimizationSettings');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法打开设置: $e')),
        );
      }
    }
  }

  Widget _buildBatteryOptimizationTile() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '电池优化',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '关闭电池优化以确保桌面小组件正常刷新',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.tonalIcon(
              onPressed: () {
                Haptics.light();
                _requestBatteryOptimization();
              },
              icon: const Icon(Icons.battery_saver, size: 18),
              label: const Text('设置'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpdateTile() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '更新',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '当前构建 v${MetaInfo.instance.appVersion}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.tonalIcon(
              onPressed: _isCheckingUpdate
                  ? null
                  : () {
                      Haptics.light();
                      _checkUpdate();
                    },
              icon: _isCheckingUpdate
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.system_update_alt, size: 18),
              label: const Text('检查'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkUpdate() async {
    setState(() => _isCheckingUpdate = true);
    final messenger = ScaffoldMessenger.of(context);
    final current = normalizeVersion(MetaInfo.instance.appVersion);

    try {
      final release = await _updateService.fetchLatestRelease();
      if (!mounted) return;
      if (current.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('无法读取当前版本号')));
        return;
      }
      if (release == null || !isNewerVersion(release.version, current)) {
        messenger.showSnackBar(
          const SnackBar(content: Text('已是最新版本')),
        );
        return;
      }
      await showUpdateAvailableDialog(
        context,
        release: release,
        currentVersion: current,
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('检查更新失败，请确认网络后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Widget _buildAboutTile() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () {
          Haptics.selection();
          pushPathGuarded(context, '/more/about');
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '关于',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '用爱制作 By Lymeeee',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeElementsTile() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '自定义首页元素',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '选择在首页显示的功能入口卡片',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.tonalIcon(
              onPressed: () {
                Haptics.light();
                _showHomeElementsDialog();
              },
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('设置'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showHomeElementsDialog() async {
    final existing = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final hidden = Set<String>.from(existing?.hiddenHomeElements ?? const []);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('自定义首页元素'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: AppSettings.homeElements.map((item) {
                      final isChecked =
                          item.locked || !hidden.contains(item.key);
                      return CheckboxListTile(
                        value: isChecked,
                        title: Text(item.label),
                        subtitle: item.locked
                            ? const Text('必选，不可取消')
                            : null,
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        onChanged: item.locked
                            ? null
                            : (checked) {
                                Haptics.selection();
                                setDialogState(() {
                                  if (checked == true) {
                                    hidden.remove(item.key);
                                  } else {
                                    hidden.add(item.key);
                                  }
                                });
                              },
                      );
                    }).toList(),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('确定'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final current = _serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    final updated = (current ?? AppSettings.defaultSettings).copyWith(
      hiddenHomeElements: hidden.toList(),
    );
    _serviceProvider.storeService.putPref<AppSettings>('app_settings', updated);
    _serviceProvider.notifySettingsChanged();
    setState(() {});
  }

  Widget _buildCoursesLogoutTile() {
    final isOnline = _serviceProvider.coursesService.isOnline;
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '退出本研一体登录',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isOnline ? '当前已登录本研一体教务系统' : '当前未登录教务系统',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.tonalIcon(
              onPressed: isOnline
                  ? () {
                      Haptics.light();
                      _confirmLogoutCourses();
                    }
                  : null,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('退出'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogoutCourses() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认退出登录'),
        content: const Text('是否确认退出当前本研一体教务账户？'),
        actions: [
          TextButton(
            onPressed: () {
              Haptics.light();
              Navigator.of(dialogContext).pop(false);
            },
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Haptics.medium();
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('确认'),
          ),
        ],
      ),
    );

    if (shouldLogout != true || !mounted) return;
    await logoutCoursesAccount();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已退出本研一体登录')),
    );
  }

  Widget _buildNetworkTestTile() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '网络测试',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '测试网络连通性与出口延迟',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.tonalIcon(
              onPressed: () {
                Haptics.light();
                showNetDialDialog(context);
              },
              icon: const Icon(Icons.speed, size: 18),
              label: const Text('启动'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataSection() {
    return Card.filled(
      shape: _noBorderShape,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '清除所有数据',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'APP出现故障时可尝试',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.icon(
              onPressed: _isClearingData
                  ? null
                  : () {
                      Haptics.heavy();
                      _clearAllData();
                    },
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              icon: _isClearingData
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete, size: 18),
              label: const Text('清除'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearAllData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认清除'),
        content: const Text('确定要清除应用全部数据吗？包括登录会话、课表数据、缓存和本地设置。此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () {
              Haptics.light();
              Navigator.of(context).pop(false);
            },
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Haptics.medium();
              Navigator.of(context).pop(true);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('确认'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isClearingData = true);
    try {
      _serviceProvider.storeService.delAllConfig();
      _serviceProvider.storeService.delAllPref();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('应用数据已清除')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('清除数据失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isClearingData = false);
    }
  }

  IconData _getThemeIcon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system: return Icons.brightness_auto;
      case ThemeMode.light: return Icons.light_mode;
      case ThemeMode.dark: return Icons.dark_mode;
    }
  }

  ThemeMode _getNextThemeMode(ThemeMode current) {
    switch (current) {
      case ThemeMode.system: return ThemeMode.light;
      case ThemeMode.light: return ThemeMode.dark;
      case ThemeMode.dark: return ThemeMode.system;
    }
  }

}

