import 'dart:math';
import 'package:json_annotation/json_annotation.dart';
import 'package:flutter/material.dart';
import 'base.dart';

part 'courses.g.dart';

@JsonSerializable()
class UserInfo extends BaseDataClass {
  final String userName;
  final String userNameAlt;
  final String userSchool;
  final String userSchoolAlt;
  final String userId;

  UserInfo({
    required this.userName,
    required this.userNameAlt,
    required this.userSchool,
    required this.userSchoolAlt,
    required this.userId,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'userName': userName,
      'userNameAlt': userNameAlt,
      'userSchool': userSchool,
      'userSchoolAlt': userSchoolAlt,
      'userId': userId,
    };
  }

  factory UserInfo.fromJson(Map<String, dynamic> json) =>
      _$UserInfoFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$UserInfoToJson(this);
}

@JsonSerializable()
class UserLoginIntegratedData extends BaseDataClass {
  final UserInfo? user;
  final String? method;
  final String? cookie;
  final String? lastSmsPhone;

  UserLoginIntegratedData({
    this.user,
    this.method,
    this.cookie,
    this.lastSmsPhone,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'user': user,
      'method': method,
      'cookie': cookie,
      'lastSmsPhone': lastSmsPhone,
    };
  }

  factory UserLoginIntegratedData.fromJson(Map<String, dynamic> json) =>
      _$UserLoginIntegratedDataFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$UserLoginIntegratedDataToJson(this);
}

@JsonSerializable()
class CourseGradeItem extends BaseDataClass {
  final String courseId;
  final String courseName;
  final String? courseNameAlt;
  final String termId;
  final String termName;
  final String termNameAlt;
  final String type;
  final String category;
  final String? schoolName;
  final String? schoolNameAlt;
  final String? makeupStatus;
  final String? makeupStatusAlt;
  final String? examType;
  final double hours;
  final double credit;
  final double score;
  final String rwid;
  final String cjid;
  final int? rank;
  final int? totalStudents;
  final List<ScoreDetail>? scoreDetails;

  CourseGradeItem({
    required this.courseId,
    required this.courseName,
    this.courseNameAlt,
    required this.termId,
    required this.termName,
    required this.termNameAlt,
    required this.type,
    required this.category,
    this.schoolName,
    this.schoolNameAlt,
    this.makeupStatus,
    this.makeupStatusAlt,
    this.examType,
    required this.hours,
    required this.credit,
    required this.score,
    this.rwid = '',
    this.cjid = '',
    this.rank,
    this.totalStudents,
    this.scoreDetails,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {'courseId': courseId, 'termId': termId};
  }

  factory CourseGradeItem.fromJson(Map<String, dynamic> json) =>
      _$CourseGradeItemFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CourseGradeItemToJson(this);
}

@JsonSerializable()
class ClassItem extends BaseDataClass {
  final int day; // 星期几 (1-7)
  final int period; // 大节节次
  final List<int> weeks; // 周次
  final String weeksText; // 周次文本描述
  final String className; // 课程名称
  final String? classNameAlt; // 课程名称（英文）
  final String teacherName; // 教师名称
  final String? teacherNameAlt; // 教师名称（英文）
  final String locationName; // 地点名称
  final String? locationNameAlt; // 地点名称（英文）
  final String periodName; // 课节文字描述
  final String? periodNameAlt; // 课节文字描述（英文）
  final int? colorId; // 背景颜色编号
  final bool isCustom; // 是否为自定义课程

  ClassItem({
    required this.day,
    required this.period,
    required this.weeks,
    required this.weeksText,
    required this.className,
    this.classNameAlt,
    required this.teacherName,
    this.teacherNameAlt,
    required this.locationName,
    this.locationNameAlt,
    required this.periodName,
    this.periodNameAlt,
    this.colorId,
    this.isCustom = false,
  });

  TimeOfDay? getMinStartTime(List<ClassPeriod> referPeriods) {
    final periods = referPeriods
        .where((p) => p.majorId == period)
        .where((p) => p.startTime != null);
    if (periods.length > 1) {
      return periods
          .reduce(
            (a, b) =>
                a.startTime!.hour < b.startTime!.hour ||
                    (a.startTime!.hour == b.startTime!.hour &&
                        a.startTime!.minute < b.startTime!.minute)
                ? a
                : b,
          )
          .startTime;
    } else if (periods.length == 1) {
      return periods.first.startTime;
    }
    return null;
  }

  TimeOfDay? getMaxEndTime(List<ClassPeriod> referPeriods) {
    final periods = referPeriods
        .where((p) => p.majorId == period)
        .where((p) => p.endTime != null);
    if (periods.length > 1) {
      return periods
          .reduce(
            (a, b) =>
                a.endTime!.hour < b.endTime!.hour ||
                    (a.endTime!.hour == b.endTime!.hour &&
                        a.endTime!.minute < b.endTime!.minute)
                ? b
                : a,
          )
          .endTime;
    } else if (periods.length == 1) {
      return periods.first.endTime;
    }
    return null;
  }

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'day': day,
      'period': period,
      'className': className,
      'teacherName': teacherName,
    };
  }

  factory ClassItem.fromJson(Map<String, dynamic> json) =>
      _$ClassItemFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$ClassItemToJson(this);
}

@JsonSerializable()
class ClassPeriod extends BaseDataClass {
  final String termYear; // 学年
  final int termSeason; // 学期
  final int majorId; // 大节编号
  final int minorId; // 小节编号
  final String majorName; // 大节名称
  final String minorName; // 小节名称
  final String? majorStartTime; // 大节开始时间
  final String? majorEndTime; // 大节结束时间
  final String minorStartTime; // 小节开始时间
  final String minorEndTime; // 小节结束时间

  ClassPeriod({
    required this.termYear,
    required this.termSeason,
    required this.majorId,
    required this.minorId,
    required this.majorName,
    required this.minorName,
    this.majorStartTime,
    this.majorEndTime,
    required this.minorStartTime,
    required this.minorEndTime,
  });

  String get timeRange => '$minorStartTime-$minorEndTime';

  TimeOfDay? get startTime => _parseTimeString(minorStartTime);

  TimeOfDay? get endTime => _parseTimeString(minorEndTime);

  TimeOfDay? _parseTimeString(String timeStr) {
    try {
      final parts = timeStr.split(':');
      if (parts.length >= 2) {
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        return TimeOfDay(hour: hour, minute: minute);
      }
    } catch (e) {
      // Parse error, return null
    }
    return null;
  }

  @override
  Map<String, dynamic> getEssentials() {
    return {'termYear': termYear, 'termSeason': termSeason, 'minorId': minorId};
  }

  factory ClassPeriod.fromJson(Map<String, dynamic> json) =>
      _$ClassPeriodFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$ClassPeriodToJson(this);
}

@JsonSerializable()
class CalendarDay extends BaseDataClass {
  final int year;
  final int month;
  final int day;
  final int weekday;
  final int weekIndex;

  /// 校历标记：true=休息日（周末/法定假日），false=上课日，null=未知（旧缓存数据）
  final bool? isRest;

  CalendarDay({
    required this.year,
    required this.month,
    required this.day,
    required this.weekday,
    required this.weekIndex,
    this.isRest,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'year': year,
      'month': month,
      'day': day,
      'weekday': weekday,
      'weekIndex': weekIndex,
      'isRest': isRest,
    };
  }

  factory CalendarDay.fromJson(Map<String, dynamic> json) =>
      _$CalendarDayFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CalendarDayToJson(this);
}

@JsonSerializable()
class TermInfo extends BaseDataClass {
  final String year; // eg. "2024-2025"
  final int season;

  TermInfo({required this.year, required this.season});

  @override
  Map<String, dynamic> getEssentials() {
    return {'year': year, 'season': season};
  }

  factory TermInfo.autoDetect() {
    final now = DateTime.now();
    final month = now.month;
    String year;
    int season;

    if ([1, 8, 9, 10, 11, 12].contains(month)) {
      if (month == 1) {
        year = '${now.year - 1}-${now.year}';
      } else {
        year = '${now.year}-${now.year + 1}';
      }
      season = 1;
    } else {
      year = '${now.year - 1}-${now.year}';
      season = 2;
    }

    return TermInfo(year: year, season: season);
  }

  factory TermInfo.fromJson(Map<String, dynamic> json) =>
      _$TermInfoFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$TermInfoToJson(this);
}

@JsonSerializable()
class CurriculumIntegratedData extends BaseDataClass {
  final TermInfo currentTerm;
  final List<ClassItem> allClasses;
  final List<ClassPeriod> allPeriods;
  final List<CalendarDay>? calendarDays;
  DateTime? summerTermStartDate; // set via settings page, persisted in curriculum_data
  final String? ownerName; // 拉取课表时缓存的姓名，未保存登录态时仍可用于亲情课表导出

  CurriculumIntegratedData({
    required this.currentTerm,
    required this.allClasses,
    required this.allPeriods,
    this.calendarDays,
    this.summerTermStartDate,
    this.ownerName,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'currentTerm': currentTerm.getEssentials(),
      'classCount': allClasses.length,
      'periodCount': allPeriods.length,
    };
  }

  factory CurriculumIntegratedData.fromJson(Map<String, dynamic> json) =>
      _$CurriculumIntegratedDataFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CurriculumIntegratedDataToJson(this);

  int getMaxValidWeekIndex({int maxWeeks = 50}) {
    int maxWeekAmongClasses = 0;
    for (final classItem in allClasses) {
      if (classItem.weeks.isNotEmpty) {
        final maxWeekOfThisClass = classItem.weeks.reduce(
          (a, b) => a > b ? a : b,
        );
        maxWeekAmongClasses = max(maxWeekOfThisClass, maxWeekAmongClasses);
      }
    }

    int maxWeekFromCalendar = 0;
    if (calendarDays != null) {
      for (final calendarDay in calendarDays!) {
        if (calendarDay.weekIndex > 0 && calendarDay.weekIndex < 99) {
          maxWeekFromCalendar = max(calendarDay.weekIndex, maxWeekFromCalendar);
        }
      }
    }

    final combinedMax = max(maxWeekAmongClasses, maxWeekFromCalendar);
    return combinedMax.clamp(1, maxWeeks);
  }

  int? getWeekIndexToday() {
    if (calendarDays == null || calendarDays!.isEmpty) {
      if (currentTerm.season >= 3) {
        return _computeSummerWeekIndex();
      }
      return null;
    }

    final now = DateTime.now();

    for (final calendarDay in calendarDays!) {
      if (calendarDay.year == now.year &&
          calendarDay.month == now.month &&
          calendarDay.day == now.day) {
        return calendarDay.weekIndex;
      }
    }
    return null;
  }

  /// 小学期起始日 = 校历中的最早一天，拉不到校历时小组件回退用
  static DateTime? summerStartFromCalendar(List<CalendarDay> days) {
    DateTime? earliest;
    for (final day in days) {
      final date = DateTime(day.year, day.month, day.day);
      if (earliest == null || date.isBefore(earliest)) {
        earliest = date;
      }
    }
    return earliest;
  }

  int _computeSummerWeekIndex() {
    final start = summerTermStartDate;
    if (start == null) return 1;
    final now = DateTime.now();
    final diffDays = now.difference(start).inDays;
    if (diffDays < 0) return 1;
    return (diffDays ~/ 7) + 1;
  }

  Map<int, int> getWeekdayDaysOf(int week) {
    if (calendarDays != null && calendarDays!.isNotEmpty) {
      final weekday2Day = <int, int>{};
      for (final calendarDay in calendarDays!) {
        if (calendarDay.weekIndex == week) {
          weekday2Day[calendarDay.weekday] = calendarDay.day;
        }
      }
      return weekday2Day;
    }

    final start = summerTermStartDate;
    if (currentTerm.season >= 3 && start != null) {
      final weekStart = start.add(Duration(days: (week - 1) * 7));
      final weekday2Day = <int, int>{};
      for (int i = 0; i < 7; i++) {
        final day = weekStart.add(Duration(days: i));
        weekday2Day[day.weekday] = day.day;
      }
      return weekday2Day;
    }

    return {};
  }

  List<ClassItem> getClassesOfWeek(int week) {
    return allClasses
        .where((classItem) => classItem.weeks.contains(week))
        .toList();
  }

  /// 今天是否为校历休息日（调休放假/法定假日），与课表页灰显同一判断
  bool get isTodayRestDay {
    final now = DateTime.now();
    if (now.weekday > 5) return false;
    return _isCalendarRestDay(now);
  }

  List<ClassItem> getClassesToday() {
    final currentWeek = getWeekIndexToday();
    if (currentWeek == null) return [];

    if (isTodayRestDay) return [];

    final now = DateTime.now();
    final lookupDay = now.weekday;

    return getClassesOfWeek(
      currentWeek,
    ).where((classItem) => classItem.day == lookupDay).toList();
  }

  bool _isCalendarRestDay(DateTime date) {
    if (calendarDays == null) return false;
    for (final calendarDay in calendarDays!) {
      if (calendarDay.year == date.year &&
          calendarDay.month == date.month &&
          calendarDay.day == date.day) {
        return calendarDay.isRest == true;
      }
    }
    return false;
  }

  ClassItem? getClassOngoing() {
    final currentWeek = getWeekIndexToday();
    if (currentWeek == null) return null;

    final nowTime = TimeOfDay.fromDateTime(DateTime.now());

    for (final classItem in getClassesToday()) {
      final startTime = classItem.getMinStartTime(allPeriods);
      final endTime = classItem.getMaxEndTime(allPeriods);
      if (startTime != null && endTime != null) {
        if (_deltaTime(nowTime, startTime) > 0 &&
            _deltaTime(nowTime, endTime) < 0) {
          return classItem;
        }
      }
    }

    return null;
  }

  ClassItem? getClassUpcoming() {
    final currentWeek = getWeekIndexToday();
    if (currentWeek == null) return null;

    final nowTime = TimeOfDay.fromDateTime(DateTime.now());
    int? minDelta;
    ClassItem? result;

    for (final classItem in getClassesToday()) {
      final startTime = classItem.getMinStartTime(allPeriods);
      final endTime = classItem.getMaxEndTime(allPeriods);
      if (startTime != null && endTime != null) {
        final delta = _deltaTime(nowTime, startTime);
        if (delta < 0 && (minDelta == null || delta.abs() < minDelta)) {
          minDelta = delta.abs();
          result = classItem;
        }
      }
    }

    return result;
  }

  int _deltaTime(TimeOfDay a, TimeOfDay b) {
    return a.hour * 60 + a.minute - b.hour * 60 - b.minute;
  }
}

@JsonSerializable()
class CourseDetail extends BaseDataClass {
  final String classId; // 讲台代码
  final String? extraName; // 额外名称
  final String? extraNameAlt; // 额外名称英文
  final String selectionStatus; // 选课状态
  final String selectionStartTime; // 讲台选课开始时间
  final String selectionEndTime; // 讲台选课结束时间
  final int ugTotal; // 本科生容量
  final int ugReserved; // 本科生已选
  final int pgTotal; // 研究生容量
  final int pgReserved; // 研究生已选
  final int? maleTotal; // 男生容量
  final int? maleReserved; // 男生已选
  final int? femaleTotal; // 女生容量
  final int? femaleReserved; // 女生已选

  final String? detailHtml; // 详情描述HTML
  final String? detailHtmlAlt; // 详情描述HTML英文
  final String? detailTeacherId; // 教师内部ID
  final String? detailTeacherName; // 教师名称
  final String? detailTeacherNameAlt; // 教师名称英文
  final List<String>? detailSchedule; // 上课时间列表
  final List<String>? detailScheduleAlt; // 上课时间列表英文
  final String? detailClasses; // 生效班级
  final String? detailClassesAlt; // 生效班级英文
  final List<String>? detailTarget; // 面向对象列表
  final List<String>? detailTargetAlt; // 面向对象列表英文
  final String? detailExtra; // 额外信息
  final String? detailExtraAlt; // 额外信息英文

  CourseDetail({
    required this.classId,
    this.extraName,
    this.extraNameAlt,
    this.detailHtml,
    this.detailHtmlAlt,
    this.detailTeacherId,
    this.detailTeacherName,
    this.detailTeacherNameAlt,
    this.detailSchedule,
    this.detailScheduleAlt,
    this.detailClasses,
    this.detailClassesAlt,
    this.detailTarget,
    this.detailTargetAlt,
    this.detailExtra,
    this.detailExtraAlt,
    required this.selectionStatus,
    required this.selectionStartTime,
    required this.selectionEndTime,
    required this.ugTotal,
    required this.ugReserved,
    required this.pgTotal,
    required this.pgReserved,
    this.maleTotal,
    this.maleReserved,
    this.femaleTotal,
    this.femaleReserved,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {'classId': classId};
  }

  bool get hasUg => ugTotal > 0;

  bool get hasPg => pgTotal > 0;

  bool get hasMale => (maleTotal ?? 0) > 0;

  bool get hasFemale => (femaleTotal ?? 0) > 0;

  bool get isAllFull {
    bool hasSomeCapacity = false;
    bool allCapacitiesFull = true;

    if (hasUg) {
      hasSomeCapacity = true;
      if (ugReserved < ugTotal) {
        allCapacitiesFull = false;
      }
    }

    if (hasPg) {
      hasSomeCapacity = true;
      if (pgReserved < pgTotal) {
        allCapacitiesFull = false;
      }
    }

    if (hasMale) {
      hasSomeCapacity = true;
      if ((maleReserved ?? 0) < (maleTotal ?? 0)) {
        allCapacitiesFull = false;
      }
    }

    if (hasFemale) {
      hasSomeCapacity = true;
      if ((femaleReserved ?? 0) < (femaleTotal ?? 0)) {
        allCapacitiesFull = false;
      }
    }

    return hasSomeCapacity && allCapacitiesFull;
  }

  factory CourseDetail.fromJson(Map<String, dynamic> json) =>
      _$CourseDetailFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CourseDetailToJson(this);
}

@JsonSerializable()
class CourseInfo extends BaseDataClass {
  final String courseId; // 课程代码
  final String courseName; // 课程名称
  final String? courseNameAlt; // 课程名称英文
  final String courseType; // 课程限制类型
  final String? courseTypeAlt; // 课程限制类型英文
  final String courseCategory; // 课程类别
  final String? courseCategoryAlt; // 课程类别英文
  final String districtName; // 校区名称
  final String? districtNameAlt; // 校区名称英文
  final String schoolName; // 开课院系名称
  final String? schoolNameAlt; // 开课院系名称英文
  final String termName; // 学年学期
  final String? termNameAlt; // 学年学期英文
  final String teachingLanguage; // 授课语言
  final String? teachingLanguageAlt; // 授课语言英文
  final double credits; // 学分
  final double hours; // 学时
  final bool isSelected; // 是否已选
  final CourseDetail? classDetail; // 讲台详情
  final String? fromTabId; // 来源标签页ID

  CourseInfo({
    required this.courseId,
    required this.courseName,
    this.courseNameAlt,
    required this.courseType,
    this.courseTypeAlt,
    required this.courseCategory,
    this.courseCategoryAlt,
    required this.districtName,
    this.districtNameAlt,
    required this.schoolName,
    this.schoolNameAlt,
    required this.termName,
    this.termNameAlt,
    required this.teachingLanguage,
    this.teachingLanguageAlt,
    required this.credits,
    required this.hours,
    this.isSelected = false,
    this.classDetail,
    this.fromTabId,
  });

  String get uniqueKey {
    return '$courseId#${classDetail?.classId ?? ''}';
  }

  String get combinedName {
    final extra = classDetail?.extraName;
    if (extra == null || extra.isEmpty) {
      return courseName;
    }
    return '$courseName $extra';
  }

  String get combinedNameAlt {
    final extra = classDetail?.extraNameAlt;
    if (extra == null || extra.isEmpty) {
      return courseNameAlt ?? '';
    }
    if (courseNameAlt == null || courseNameAlt!.isEmpty) {
      return extra;
    }
    return '$courseNameAlt $extra';
  }

  @override
  Map<String, dynamic> getEssentials() {
    return {'courseId': courseId, 'classDetail': classDetail?.classId};
  }

  factory CourseInfo.fromJson(Map<String, dynamic> json) =>
      _$CourseInfoFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CourseInfoToJson(this);
}

@JsonSerializable()
class CourseTab extends BaseDataClass {
  final String tabId; // 选课标签页代码
  final String tabName; // 标签页名称
  final String? tabNameAlt; // 标签页名称英文
  final String? selectionStartTime; // 选课开始时间
  final String? selectionEndTime; // 选课结束时间

  CourseTab({
    required this.tabId,
    required this.tabName,
    this.tabNameAlt,
    this.selectionStartTime,
    this.selectionEndTime,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {'tabId': tabId};
  }

  factory CourseTab.fromJson(Map<String, dynamic> json) =>
      _$CourseTabFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CourseTabToJson(this);
}

@JsonSerializable()
class CourseSelectionState extends BaseDataClass {
  final TermInfo? termInfo;
  final List<CourseInfo> wantedCourses;

  CourseSelectionState({this.termInfo, this.wantedCourses = const []});

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'termInfo': termInfo?.toString(),
      'wantedCoursesCount': wantedCourses.length,
    };
  }

  CourseSelectionState addCourse(CourseInfo course) {
    if (wantedCourses.any(
      (c) =>
          c.courseId == course.courseId &&
          c.classDetail?.classId == course.classDetail?.classId,
    )) {
      // Do nothing
      return this;
    }
    return CourseSelectionState(
      termInfo: termInfo,
      wantedCourses: [...wantedCourses, course],
    );
  }

  CourseSelectionState removeCourse(String courseId, [String? classId]) {
    return CourseSelectionState(
      termInfo: termInfo,
      wantedCourses: wantedCourses
          .where(
            (c) =>
                !(c.courseId == courseId &&
                    (classId == null || c.classDetail?.classId == classId)),
          )
          .toList(),
    );
  }

  CourseSelectionState setTermInfo(TermInfo termInfo) {
    return CourseSelectionState(
      termInfo: termInfo,
      wantedCourses: wantedCourses,
    );
  }

  CourseSelectionState clear() {
    return CourseSelectionState();
  }

  bool containsCourse(String courseId, [String? classId]) {
    return wantedCourses.any(
      (c) =>
          c.courseId == courseId &&
          (classId == null || c.classDetail?.classId == classId),
    );
  }

  factory CourseSelectionState.fromJson(Map<String, dynamic> json) =>
      _$CourseSelectionStateFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$CourseSelectionStateToJson(this);
}

@JsonSerializable()
class ExamInfo extends BaseDataClass {
  final String courseId; // 课程代码
  final String examRange; // 考试范围 如"期末"
  final String? examRangeAlt; // 考试范围英文
  final String courseName; // 课程名称
  final String? courseNameAlt; // 课程名称英文
  final String termYear; // 学年
  final int termSeason; // 学期
  final String examRoom; // 考试地点
  final String? examRoomAlt; // 考试地点英文
  final String? examBuilding; // 教学楼名称
  final String? examBuildingAlt; // 教学楼名称英文
  final int examWeek; // 考试周次
  final DateTime examDate; // 考试日期
  final String examDateDisplay; // 考试日期显示 如"12月29日"
  final String? examDateDisplayAlt; // 考试日期显示英文
  final String examDayName; // 星期名称 如"星期一"
  final String? examDayNameAlt; // 星期名称英文
  final String examTime; // 考试时间 如"13:30-15:30"
  final int minorId; // 考试小节编号

  ExamInfo({
    required this.courseId,
    required this.examRange,
    this.examRangeAlt,
    required this.courseName,
    this.courseNameAlt,
    required this.termYear,
    required this.termSeason,
    required this.examRoom,
    this.examRoomAlt,
    this.examBuilding,
    this.examBuildingAlt,
    required this.examWeek,
    required this.examDate,
    required this.examDateDisplay,
    this.examDateDisplayAlt,
    required this.examDayName,
    this.examDayNameAlt,
    required this.examTime,
    required this.minorId,
  });

  @override
  Map<String, dynamic> getEssentials() {
    return {
      'courseId': courseId,
      'courseName': courseName,
      'examDate': examDate.toString(),
      'examTime': examTime,
    };
  }

  factory ExamInfo.fromJson(Map<String, dynamic> json) =>
      _$ExamInfoFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$ExamInfoToJson(this);

  DateTime? getStartTime() {
    try {
      final utcDate = examDate.toLocal();
      final startTimeStr = examTime.split('-')[0];
      final timeParts = startTimeStr.split(':');
      if (timeParts.length != 2) return null;
      final hour = int.tryParse(timeParts[0]);
      final minute = int.tryParse(timeParts[1]);
      if (hour == null || minute == null) return null;
      return DateTime(utcDate.year, utcDate.month, utcDate.day, hour, minute);
    } catch (e) {
      return null;
    }
  }

  DateTime? getEndTime() {
    try {
      final utcDate = examDate.toLocal();
      final parts = examTime.split('-');
      if (parts.length < 2) return null;
      final endTimeStr = parts[1];
      final timeParts = endTimeStr.split(':');
      if (timeParts.length != 2) return null;
      final hour = int.tryParse(timeParts[0]);
      final minute = int.tryParse(timeParts[1]);
      if (hour == null || minute == null) return null;
      return DateTime(utcDate.year, utcDate.month, utcDate.day, hour, minute);
    } catch (e) {
      return null;
    }
  }
}

class CustomCoursesList extends BaseDataClass {
  final List<ClassItem> courses;

  CustomCoursesList({required this.courses});

  @override
  Map<String, dynamic> getEssentials() => {'count': courses.length};

  factory CustomCoursesList.fromJson(Map<String, dynamic> json) {
    return CustomCoursesList(
      courses: (json['courses'] as List<dynamic>?)
              ?.map((e) => ClassItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'courses': courses.map((e) => e.toJson()).toList(),
      };
}

/// 亲情课表：导入的他人课表（自带课程与节次，可脱离本机课表独立查看）
class FamilyCurriculum extends BaseDataClass {
  /// 导入时的毫秒时间戳字符串，同名课表也能区分
  final String id;

  /// 课表主人姓名（如 "张三"），导出时取自其教务登录信息
  final String name;
  final TermInfo term;
  final List<ClassItem> classes;
  final List<ClassPeriod> periods;
  final bool pinned;

  FamilyCurriculum({
    required this.id,
    required this.name,
    required this.term,
    required this.classes,
    required this.periods,
    this.pinned = false,
  });

  String get displayName => name.isEmpty ? '未署名' : name;

  FamilyCurriculum copyWith({String? name, bool? pinned}) => FamilyCurriculum(
        id: id,
        name: name ?? this.name,
        term: term,
        classes: classes,
        periods: periods,
        pinned: pinned ?? this.pinned,
      );

  @override
  Map<String, dynamic> getEssentials() => {'id': id, 'name': name};

  factory FamilyCurriculum.fromJson(Map<String, dynamic> json) {
    final term = json['term'];
    return FamilyCurriculum(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      term: term is Map
          ? TermInfo.fromJson(term.cast<String, dynamic>())
          : TermInfo.autoDetect(),
      classes: (json['classes'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => ClassItem.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          [],
      periods: (json['periods'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => ClassPeriod.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          [],
      pinned: json['pinned'] == true,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'term': term.toJson(),
        'classes': classes.map((e) => e.toJson()).toList(),
        'periods': periods.map((e) => e.toJson()).toList(),
        'pinned': pinned,
      };
}

/// 亲情课表整体（持久化用）
class FamilyCurriculumList extends BaseDataClass {
  final List<FamilyCurriculum> items;

  FamilyCurriculumList({required this.items});

  @override
  Map<String, dynamic> getEssentials() => {'count': items.length};

  factory FamilyCurriculumList.fromJson(Map<String, dynamic> json) {
    return FamilyCurriculumList(
      items: (json['items'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => FamilyCurriculum.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          [],
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class ScoreDetail {
  final String name;
  final double score;
  final double maxScore;
  final double weight;

  ScoreDetail({
    required this.name,
    required this.score,
    required this.maxScore,
    required this.weight,
  });

  factory ScoreDetail.fromJson(Map<String, dynamic> json) {
    return ScoreDetail(
      name: json['FXMC'] as String? ?? '',
      score: double.tryParse(json['DF']?.toString() ?? '0') ?? 0,
      maxScore: double.tryParse(json['MF']?.toString() ?? '0') ?? 0,
      weight: double.tryParse(json['LJFXBZ']?.toString() ?? '0') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'FXMC': name,
        'DF': score,
        'MF': maxScore,
        'LJFXBZ': weight,
      };
}

class CachedExamList extends BaseDataClass {
  final List<ExamInfo> exams;
  final DateTime fetchTime;

  CachedExamList({required this.exams, required this.fetchTime});

  @override
  Map<String, dynamic> getEssentials() => {
        'count': exams.length,
        'fetchTime': fetchTime.toIso8601String(),
      };

  factory CachedExamList.fromJson(Map<String, dynamic> json) {
    return CachedExamList(
      exams: (json['exams'] as List<dynamic>?)
              ?.map((e) => ExamInfo.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      fetchTime: DateTime.parse(json['fetchTime'] as String),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'exams': exams.map((e) => e.toJson()).toList(),
        'fetchTime': fetchTime.toIso8601String(),
      };
}

class CachedGradeList extends BaseDataClass {
  final List<CourseGradeItem> grades;
  final DateTime fetchTime;

  CachedGradeList({required this.grades, required this.fetchTime});

  @override
  Map<String, dynamic> getEssentials() => {
        'count': grades.length,
        'fetchTime': fetchTime.toIso8601String(),
      };

  factory CachedGradeList.fromJson(Map<String, dynamic> json) {
    return CachedGradeList(
      grades: (json['grades'] as List<dynamic>?)
              ?.map(
                  (e) => CourseGradeItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      fetchTime: DateTime.parse(json['fetchTime'] as String),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'grades': grades.map((e) => e.toJson()).toList(),
        'fetchTime': fetchTime.toIso8601String(),
      };
}

class GpaOverview {
  final String? rank;
  final String? totalStudents;
  final String? ratio;
  final String? avgGpaRank;
  final String? earnedCredits;
  final String? passedCourses;

  GpaOverview({
    this.rank,
    this.totalStudents,
    this.ratio,
    this.avgGpaRank,
    this.earnedCredits,
    this.passedCourses,
  });

  factory GpaOverview.fromJson(Map<String, dynamic> json) {
    return GpaOverview(
      rank: json['PM']?.toString(),
      totalStudents: json['ZRS']?.toString(),
      ratio: json['BL']?.toString(),
      avgGpaRank: json['PJXFJ_PM']?.toString(),
      earnedCredits: json['HDXF']?.toString(),
      passedCourses: json['TGKC']?.toString(),
    );
  }
}
