import 'package:json_annotation/json_annotation.dart';
import 'package:flutter/material.dart';
import 'base.dart';

part 'preferences.g.dart';

enum WeekendDisplayMode {
  always, // 始终显示 (min=7, max=7)
  auto, // 自动显示 (min=5, max=7)
  never, // 从不显示 (min=5, max=5)
}

enum TableSize {
  small, // 中等尺寸 (h=80)
  medium, // 大尺寸 (h=100)
  large, // 超大尺寸 (h=120)
}

enum AnimationMode {
  none, // 无动画
  fade, // 渐变动画
  slide, // 滑动动画
}

extension WeekendDisplayModeExtension on WeekendDisplayMode {
  String get displayName {
    switch (this) {
      case WeekendDisplayMode.always:
        return '始终';
      case WeekendDisplayMode.auto:
        return '自动';
      case WeekendDisplayMode.never:
        return '从不';
    }
  }

  String get description {
    switch (this) {
      case WeekendDisplayMode.always:
        return '始终显示周末';
      case WeekendDisplayMode.auto:
        return '有课时显示周末';
      case WeekendDisplayMode.never:
        return '从不显示周末';
    }
  }
}

extension TableSizeExtension on TableSize {
  String get displayName {
    switch (this) {
      case TableSize.small:
        return '中';
      case TableSize.medium:
        return '大';
      case TableSize.large:
        return '超大';
    }
  }

  double get ratio {
    switch (this) {
      case TableSize.small:
        return 1.0;
      case TableSize.medium:
        return 1.2;
      case TableSize.large:
        return 1.4;
    }
  }
}

extension AnimationModeExtension on AnimationMode {
  String get displayName {
    switch (this) {
      case AnimationMode.none:
        return '无';
      case AnimationMode.fade:
        return '渐变';
      case AnimationMode.slide:
        return '滑动';
    }
  }

  String get description {
    switch (this) {
      case AnimationMode.none:
        return '无动画效果';
      case AnimationMode.fade:
        return '渐变动画效果';
      case AnimationMode.slide:
        return '滑动动画效果';
    }
  }
}

extension ThemeModeExtension on ThemeMode {
  String get displayName {
    switch (this) {
      case ThemeMode.system:
        return '跟随系统';
      case ThemeMode.light:
        return '亮色';
      case ThemeMode.dark:
        return '暗色';
    }
  }
}

@JsonSerializable()
class CurriculumSettings extends BaseDataClass {
  WeekendDisplayMode weekendMode;
  TableSize tableSize;
  AnimationMode animationMode;
  bool activated;

  CurriculumSettings({
    required this.weekendMode,
    required this.tableSize,
    required this.animationMode,
    this.activated = true,
  });

  @override
  Map<String, dynamic> getEssentials() => {
    'weekendMode': weekendMode,
    'tableSize': tableSize,
    'animationMode': animationMode,
    'activated': activated,
  };

  static final CurriculumSettings defaultSettings = CurriculumSettings(
    weekendMode: WeekendDisplayMode.auto,
    tableSize: TableSize.small,
    animationMode: AnimationMode.slide,
    activated: true,
  );

  int get minWeekdays {
    switch (weekendMode) {
      case WeekendDisplayMode.always:
        return 7;
      case WeekendDisplayMode.auto:
        return 5;
      case WeekendDisplayMode.never:
        return 5;
    }
  }

  int get maxWeekdays {
    switch (weekendMode) {
      case WeekendDisplayMode.always:
        return 7;
      case WeekendDisplayMode.auto:
        return 7;
      case WeekendDisplayMode.never:
        return 5;
    }
  }

  int calculateDisplayDays(List<int> courseDays) {
    if (courseDays.isEmpty) {
      return minWeekdays;
    }
    final maxCourseDay = courseDays.reduce((a, b) => a > b ? a : b);
    final requiredDays = maxCourseDay.clamp(minWeekdays, maxWeekdays);
    return requiredDays;
  }

  factory CurriculumSettings.fromJson(Map<String, dynamic> json) =>
      _$CurriculumSettingsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CurriculumSettingsToJson(this);
}

@JsonSerializable()
class AppSettings extends BaseDataClass {
  ThemeMode themeMode;
  @JsonKey(name: 'accentColor')
  int? accentColorValue;
  @JsonKey(name: 'secondaryAccentColor')
  int? secondaryAccentColorValue;
  bool holidayMode;
  bool hapticFeedbackEnabled;
  bool examMode;
  bool cockpitMode;
  List<String> hiddenHomeElements;
  int widgetFontScalePercent;
  bool floatingNavBar;

  static const String homeElementCurriculum = 'curriculum';
  static const String homeElementExam = 'exam';
  static const String homeElementCoursesSelection = 'courses_selection';
  static const String homeElementCoursesGrade = 'courses_grade';
  static const String homeElementLibrary = 'library';
  static const String homeElementEmptyClassroom = 'net_empty_classroom';
  static const String homeElementNetDashboard = 'net_dashboard';
  static const String homeElementPomodoro = 'pomodoro';
  static const String homeElementWebVpn = 'net_webvpn';

  static const List<({String key, String label, bool locked})> homeElements = [
    (key: homeElementCurriculum, label: '课表', locked: true),
    (key: homeElementExam, label: '考试', locked: true),
    (key: homeElementCoursesSelection, label: '选课', locked: false),
    (key: homeElementCoursesGrade, label: '成绩', locked: false),
    (key: homeElementLibrary, label: '座位预约', locked: false),
    (key: homeElementEmptyClassroom, label: '无课教室', locked: false),
    (key: homeElementNetDashboard, label: '网络服务', locked: false),
    (key: homeElementPomodoro, label: '专注时刻', locked: false),
    (key: homeElementWebVpn, label: 'WebVPN', locked: false),
  ];

  AppSettings({
    required this.themeMode,
    this.accentColorValue,
    this.secondaryAccentColorValue,
    this.holidayMode = false,
    this.hapticFeedbackEnabled = true,
    this.examMode = false,
    this.cockpitMode = true,
    this.hiddenHomeElements = const [],
    this.widgetFontScalePercent = 100,
    this.floatingNavBar = false,
  });

  /// 两个颜色字段可为空且需要"显式清空"语义，用哨兵区分"未传"与"传 null"
  static const Object _unset = Object();

  AppSettings copyWith({
    ThemeMode? themeMode,
    Object? accentColorValue = _unset,
    Object? secondaryAccentColorValue = _unset,
    bool? holidayMode,
    bool? hapticFeedbackEnabled,
    bool? examMode,
    bool? cockpitMode,
    List<String>? hiddenHomeElements,
    int? widgetFontScalePercent,
    bool? floatingNavBar,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      accentColorValue: identical(accentColorValue, _unset)
          ? this.accentColorValue
          : accentColorValue as int?,
      secondaryAccentColorValue: identical(secondaryAccentColorValue, _unset)
          ? this.secondaryAccentColorValue
          : secondaryAccentColorValue as int?,
      holidayMode: holidayMode ?? this.holidayMode,
      hapticFeedbackEnabled: hapticFeedbackEnabled ?? this.hapticFeedbackEnabled,
      examMode: examMode ?? this.examMode,
      cockpitMode: cockpitMode ?? this.cockpitMode,
      hiddenHomeElements: hiddenHomeElements ?? this.hiddenHomeElements,
      widgetFontScalePercent:
          widgetFontScalePercent ?? this.widgetFontScalePercent,
      floatingNavBar: floatingNavBar ?? this.floatingNavBar,
    );
  }

  Color? get accentColor =>
      accentColorValue != null ? Color(accentColorValue!) : null;

  Color? get secondaryAccentColor => secondaryAccentColorValue != null
      ? Color(secondaryAccentColorValue!)
      : null;

  @override
  Map<String, dynamic> getEssentials() => {
    'themeMode': themeMode,
    'accentColor': accentColorValue,
    'secondaryAccentColor': secondaryAccentColorValue,
    'holidayMode': holidayMode,
    'hapticFeedbackEnabled': hapticFeedbackEnabled,
    'examMode': examMode,
    'cockpitMode': cockpitMode,
    'hiddenHomeElements': hiddenHomeElements,
    'widgetFontScalePercent': widgetFontScalePercent,
    'floatingNavBar': floatingNavBar,
  };

  static final AppSettings defaultSettings = AppSettings(
    themeMode: ThemeMode.system,
  );

  factory AppSettings.fromJson(Map<String, dynamic> json) =>
      _$AppSettingsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$AppSettingsToJson(this);
}
