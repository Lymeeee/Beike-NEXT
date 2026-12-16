import 'dart:convert';
import 'dart:io' show Directory, File, Platform;
import 'package:flutter/services.dart';
import '/types/courses.dart';

class WidgetUpdater {
  static const _channel = MethodChannel('com.lyme.beikenext/widget');

  static final WidgetUpdater _instance = WidgetUpdater._internal();
  factory WidgetUpdater() => _instance;
  WidgetUpdater._internal();

  static final _campusPattern = RegExp(r'【[^】]*】');

  // 校区名以中文中括号包裹，小组件中不展示
  static String _stripCampus(String location) =>
      location.replaceAll(_campusPattern, '').trim();

  void updateFromCurriculum(CurriculumIntegratedData? data,
      {List<ClassItem>? customCourses}) {
    final payload = <String, dynamic>{
      'hasData': data != null,
    };
    if (data != null) {
      payload.addAll(data.toJson());
      payload['termSeason'] = data.currentTerm.season;

      // Pass summer term start date from settings
      if (data.currentTerm.season >= 3 && data.summerTermStartDate != null) {
        final start = data.summerTermStartDate!;
        payload['summerTermStartYear'] = start.year;
        payload['summerTermStartMonth'] = start.month;
        payload['summerTermStartDay'] = start.day;
      }

      final allClasses = <Map<String, dynamic>>[
        ...data.allClasses.map((c) => c.toJson()),
        ...?customCourses?.map((c) => c.toJson()),
      ];
      for (final course in allClasses) {
        final location = course['locationName'];
        if (location is String && location.isNotEmpty) {
          course['locationName'] = _stripCampus(location);
        }
      }
      payload['allClasses'] = allClasses;
    }

    _pushPayload(payload);
  }

  Future<void> _pushPayload(Map<String, dynamic> payload) async {
    final encoded = json.encode(payload);
    if (Platform.isLinux) {
      try {
        final dataHome = Platform.environment['XDG_DATA_HOME'];
        final home = Platform.environment['HOME'];
        final baseDir = (dataHome != null && dataHome.isNotEmpty)
            ? dataHome
            : (home != null && home.isNotEmpty ? '$home/.local/share' : null);
        if (baseDir == null) return;
        final dir = Directory('$baseDir/beike_next');
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        final tmp = File('${dir.path}/widget.json.tmp');
        tmp.writeAsStringSync(encoded);
        tmp.renameSync('${dir.path}/widget.json');
      } catch (_) {}
      return;
    }

    try {
      await _channel.invokeMethod('updateCurriculumData', encoded);
    } on MissingPluginException {
      // Desktop/unsupported platforms without native widget channel.
    }
  }

  /// 把当前配色推给桌面小组件，每个角色给 [浅色, 深色] 两个值，
  /// 由小组件按系统的日夜模式挑用
  void updateThemeColors(Map<String, List<int>> colors) {
    _channel.invokeMethod('updateThemeColors', colors);
  }

  Future<void> updateFontScale(int percent) async {
    try {
      await _channel.invokeMethod('updateFontScale', {'percent': percent});
    } on MissingPluginException {
      // Non-Android platforms do not implement this channel method.
    }
  }

  void updateHoliday() {
    final payload = <String, dynamic>{
      'hasData': true,
      'holidayMode': true,
    };
    _pushPayload(payload);
  }

  void updateExams(List<ExamInfo> exams) {
    final now = DateTime.now();
    ExamInfo? ongoing;
    ExamInfo? upcoming;
    DateTime? upcomingStart;

    for (final exam in exams) {
      final start = exam.getStartTime();
      final end = exam.getEndTime();
      if (start == null || end == null) continue;
      if (now.isAfter(start) && now.isBefore(end)) {
        ongoing = exam;
      } else if (start.isAfter(now) &&
          (upcomingStart == null || start.isBefore(upcomingStart))) {
        upcoming = exam;
        upcomingStart = start;
      }
    }

    final displayExam = ongoing ?? upcoming;
    final payload = <String, dynamic>{
      'hasData': true,
      'examMode': true,
    };

    if (displayExam != null) {
      final label = ongoing != null ? '考试进行中' : '即将考试';
      payload['examLabel'] = label;
      payload['examName'] = displayExam.courseName;
      payload['examTime'] = displayExam.examTime;
      payload['examDate'] = displayExam.examDateDisplay;
      payload['examDay'] = displayExam.examDayName;
      payload['examRoom'] = _stripCampus(displayExam.examRoom);
    }

    _pushPayload(payload);
  }
}
