import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lunar/lunar.dart';
import '/utils/page_mixins.dart';
import '/utils/haptic.dart';
import '/utils/navigation.dart';
import '/utils/exam_helper.dart';
import '/utils/reservation_view.dart';
import '/pages/cockpit/gate.dart';
import '/services/electricity/service.dart';
import '/services/library/service.dart';
import '/services/widget_updater.dart';
import '/types/courses.dart';
import '/types/electricity.dart';
import '/types/library.dart';
import '/types/preferences.dart';

class _FeatureCardConfig {
  final String elementKey;
  final String title;
  final String description;
  final IconData icon;
  final Color Function(BuildContext) color;
  final String route;

  _FeatureCardConfig({
    required this.elementKey,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.route,
  });
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with PageStateMixin, LoadingStateMixin, WidgetsBindingObserver {
  static const _noBorderShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );

  UserInfo? _userInfo;

  ClassItem? _ongoingClass;
  ClassItem? _upcomingClass;
  CurriculumIntegratedData? _curriculumData;
  ExamInfo? _ongoingExam;
  ExamInfo? _upcomingExam;
  Timer? _shortRefreshTimer;

  /// 首页卡片展示的图书馆今明预约（只读）
  final LibraryService _libraryService = LibraryService();
  List<LibzwReservation> _libraryReservations = const [];
  bool _libraryFetching = false;
  bool _homeRouteCurrent = true;
  bool _cockpitCheckScheduled = false;

  /// 首页日期下展示的宿舍剩余电量（缓存优先）
  final ElectricityService _electricityService = ElectricityService();
  static const Duration _electricityRefreshInterval = Duration(minutes: 5);
  RemainingElectricity? _electricity;
  bool _electricityFetching = false;
  DateTime? _lastElectricityFetch;
  // Feature card configurations
  late final List<_FeatureCardConfig> _courseFeatureCards = [
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementCoursesSelection,
      title: '选课',
      description: '查看和管理课程',
      icon: Icons.school,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/courses/selection',
    ),
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementExam,
      title: '考试',
      description: '查看考试时间和地点',
      icon: Icons.assignment,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/courses/exam',
    ),
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementCoursesGrade,
      title: '成绩',
      description: '查看考试成绩',
      icon: Icons.assessment,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/courses/grade',
    ),
  ];

  late final List<_FeatureCardConfig> _netFeatureCards = [
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementEmptyClassroom,
      title: '无课教室',
      description: '查询空闲自习教室',
      icon: Icons.meeting_room_outlined,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/net/empty-classroom',
    ),
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementNetDashboard,
      title: '网络服务',
      description: '设备管理与账单查询',
      icon: Icons.wifi,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/net/dashboard',
    ),
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementPomodoro,
      title: '专注时刻',
      description: '番茄钟与白噪音',
      icon: Icons.timer_outlined,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/pomodoro',
    ),
    _FeatureCardConfig(
      elementKey: AppSettings.homeElementWebVpn,
      title: 'WebVPN',
      description: '在校园网之外访问校内资源',
      icon: Icons.public,
      color: (c) => Theme.of(c).colorScheme.primary,
      route: '/net/webvpn',
    ),
  ];

  late final _FeatureCardConfig _libraryCard = _FeatureCardConfig(
    elementKey: AppSettings.homeElementLibrary,
    title: '自习选座',
    description: '图书馆座位与研修室预约',
    icon: Icons.local_library,
    color: (c) => Theme.of(c).colorScheme.primary,
    route: '/library',
  );

  @override
  void onServiceInit() {
    _loadUserInfo();
    _loadCurriculumData();
    _loadExamData();
    _loadLibraryReservations();
    _refreshElectricity();
    _startTimers();
    _scheduleCockpitCheck();
  }

  @override
  void onServiceStatusChanged() {
    // Schedule the state update for the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
        _loadUserInfo();
        _loadCurriculumData();
        _loadExamData();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从后台回到前台时刷新图书馆预约（隔夜后旧数据日期会错位）
    if (state == AppLifecycleState.resumed) {
      _loadLibraryReservations();
      _refreshElectricity();
    }
  }

  @override
  void didChangeMetrics() => _scheduleCockpitCheck();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shortRefreshTimer?.cancel();
    _libraryService.dispose();
    _electricityService.dispose();
    super.dispose();
  }

  void _startTimers() {
    _shortRefreshTimer?.cancel();
    _shortRefreshTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) {
        _loadCurriculumData();
      }
    });

  }

  Future<void> _loadUserInfo() async {
    final service = serviceProvider.coursesService;

    if (!service.isOnline) {
      if (mounted) {
        setState(() {
          _userInfo = null;
        });
      }
      return;
    }

    try {
      final userInfo = await serviceProvider.coursesService.getUserInfo();
      if (mounted) {
        setState(() {
          _userInfo = userInfo;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _userInfo = null;
        });
      }
    }
  }

  bool _getExamModeEnabled() {
    final prefs = serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.examMode ?? false;
  }

  bool _getHolidayModeEnabled() {
    final prefs = serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return prefs?.holidayMode ?? false;
  }

  bool _isHomeElementVisible(String elementKey) {
    if (elementKey == AppSettings.homeElementCurriculum ||
        elementKey == AppSettings.homeElementExam ||
        elementKey == AppSettings.homeElementLibrary) {
      return true;
    }
    final prefs = serviceProvider.storeService
        .getPref<AppSettings>('app_settings', AppSettings.fromJson);
    return !(prefs?.hiddenHomeElements.contains(elementKey) ?? false);
  }

  /// 课表卡片副标题：校历休息日（调休放假）说明当天没有课
  String get _curriculumCardSubtitle =>
      _curriculumData?.isTodayRestDay == true
          ? '啊？今天好像调休放假吧～'
          : '查看每周课程安排';

  void _loadExamData() {
    final cached = serviceProvider.storeService.getPref<CachedExamList>(
      'cached_exams',
      CachedExamList.fromJson,
    );
    if (cached != null && mounted) {
      final exams = cached.exams;
      setState(() {
        _ongoingExam = ExamHelper.getOngoingExam(exams);
        _upcomingExam = ExamHelper.getUpcomingExam(exams);
      });
    }
  }

  Future<void> _loadCurriculumData() async {
    try {
      final curriculumData = await serviceProvider.getCurriculumData();

      if (mounted) {
        final newOngoingClass = curriculumData?.getClassOngoing();
        final newUpcomingClass = curriculumData?.getClassUpcoming();

        if (curriculumData != null) {
          WidgetUpdater().updateFromCurriculum(curriculumData);
        } else if (_getHolidayModeEnabled()) {
          WidgetUpdater().updateHoliday();
        } else if (_getExamModeEnabled()) {
          final cachedExams = serviceProvider.storeService.getPref<CachedExamList>(
            'cached_exams',
            CachedExamList.fromJson,
          );
          if (cachedExams != null) {
            WidgetUpdater().updateExams(cachedExams.exams);
          }
        } else {
          WidgetUpdater().updateFromCurriculum(null);
        }

        if (_ongoingClass != newOngoingClass ||
            _upcomingClass != newUpcomingClass ||
            _curriculumData != curriculumData) {
          setState(() {
            _curriculumData = curriculumData;
            _ongoingClass = newOngoingClass;
            _upcomingClass = newUpcomingClass;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _curriculumData = null;
          _ongoingClass = null;
          _upcomingClass = null;
        });
      }
    }
  }

  static String _dashYmd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static const List<String> _weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

  static String _todayText(DateTime now) {
    final lunar = Lunar.fromDate(now);
    final jieQi = lunar.getJieQi();
    return '${now.month}月${now.day}日 星期${_weekdayNames[now.weekday - 1]}'
        ' ${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}'
        '${jieQi.isEmpty ? '' : ' $jieQi'}';
  }

  /// 拉取今明两天未结束的图书馆预约（座位 + 研修间），用于首页卡片展示。
  /// 先展示本地缓存（登录后/预约变动时更新），再尝试联网刷新；
  /// 登录过期或网络异常时保留缓存展示，不打断使用。
  Future<void> _loadLibraryReservations() async {
    if (_libraryFetching) return;
    final saved = serviceProvider.storeService
        .getConfig<LibzwSession>(LibzwSession.storeKey, LibzwSession.fromJson);
    if (saved == null || !saved.isValid) {
      if (_libraryReservations.isNotEmpty && mounted) {
        setState(() => _libraryReservations = const []);
      }
      return;
    }

    _libraryFetching = true;
    try {
      // 缓存先上屏，联网结果随后覆盖
      final cached =
          filterUpcomingReservations(_libraryService.readCachedReservations());
      if (mounted) setState(() => _libraryReservations = cached);

      _libraryService.applySession(saved);
      final list = await _libraryService.getMyReservations(
        beginDateDash: _dashYmd(DateTime.now()),
        endDateDash: _dashYmd(DateTime.now().add(const Duration(days: 1))),
      );
      if (mounted) {
        setState(() => _libraryReservations = filterUpcomingReservations(list));
      }
    } catch (_) {
      // 登录过期/网络异常：保留缓存展示
    } finally {
      _libraryFetching = false;
    }
  }

  /// 首页日期下展示剩余电量：缓存先上屏，再联网刷新。
  /// 未设置电表号则隐藏；查询失败静默保留缓存展示。
  Future<void> _refreshElectricity() async {
    if (_electricityFetching) return;
    _electricityFetching = true;
    try {
      final number = await _electricityService.getSavedAmmeterNumber();
      final history = number == null
          ? const <RemainingElectricity>[]
          : await _electricityService.getHistory(number);
      if (mounted) {
        setState(() {
          _electricity = history.isNotEmpty ? history.last : null;
        });
      }
      if (number == null) return;

      // 冷启动 init 与首个 resumed 回调、频繁切前后台会连续触发，短期内不重复联网
      final lastFetch = _lastElectricityFetch;
      if (lastFetch != null &&
          DateTime.now().difference(lastFetch) < _electricityRefreshInterval) {
        return;
      }
      final updated = await _electricityService.fetchAndRecord(number);
      _lastElectricityFetch = DateTime.now();
      if (mounted) {
        setState(() {
          _electricity = updated.last;
        });
      }
    } catch (_) {
      // 网络/接口异常：保留缓存展示
    } finally {
      _electricityFetching = false;
    }
  }

  /// 从子页面返回首页（路由重新可见）时刷新图书馆预约
  void _refreshLibraryOnReturn() {
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent && !_homeRouteCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadLibraryReservations();
          _refreshElectricity();
          _scheduleCockpitCheck();
        }
      });
    }
    _homeRouteCurrent = isCurrent;
  }

  /// 中控模式：首页横屏时自动进入全屏看板（详见 pages/cockpit）
  void _scheduleCockpitCheck() {
    if (_cockpitCheckScheduled) return;
    _cockpitCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cockpitCheckScheduled = false;
      if (mounted) _maybeEnterCockpit();
    });
  }

  void _maybeEnterCockpit() {
    if (!CockpitGate.isSupportedPlatform) return;
    if (MediaQuery.orientationOf(context) != Orientation.landscape) {
      // 观察到竖屏即解除"手动退出"抑制，等待下一次横屏
      CockpitGate.instance.clearSuppression();
      return;
    }
    // 分屏/自由窗过矮时不进入
    if (MediaQuery.sizeOf(context).height < 320) return;
    if (!CockpitGate.instance.isEnabledInSettings) return;
    if (CockpitGate.instance.isSuppressed) return;
    // 只有首页是最顶层路由（无子页面/弹窗）时才触发
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    pushPathGuarded(context, CockpitGate.routePath);
  }

  @override
  Widget build(BuildContext context) {
    _refreshLibraryOnReturn();
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 48),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '欢迎来到大贝壳NEXT',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _todayText(DateTime.now()),
                style: TextStyle(
                  fontSize: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildHomeLoginStatus(context),
            ),
            if (_electricity != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '剩余电量 ${_electricity!.remain} kWh',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 48),
            _buildFeatureGrid(),
            const SizedBox(height: 32),
            _buildNetFeatureGrid(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isNarrowScreen = constraints.maxWidth < 600;
        final theme = Theme.of(context);

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.menu_book,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '教务管理',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (isNarrowScreen) ...[
                _buildNarrowLayout(),
              ] else ...[
                _buildWideLayout(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildNarrowLayout() {
    final examMode = _getExamModeEnabled();

    if (examMode) {
      final examCards = <_FeatureCardConfig>[
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCoursesSelection,
          title: '选课',
          description: '查看和管理课程',
          icon: Icons.school,
          color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/selection',
        ),
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCurriculum,
          title: '课表',
          description: '查看每周课程安排',
          icon: Icons.calendar_today,
          color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/curriculum',
        ),
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCoursesGrade,
          title: '成绩',
          description: '查看考试成绩',
          icon: Icons.assessment,
          color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/grade',
        ),
      ].where((c) => _isHomeElementVisible(c.elementKey)).toList();
      return Column(
        children: [
          _buildExamCard(context, isWideScreen: false),
          ...examCards.map((card) {
            return Column(
              children: [
                const SizedBox(height: 8),
                SizedBox(
                  height: 100,
                  child: _buildFeatureCard(
                    context,
                    card.title,
                    card.description,
                    card.icon,
                    card.color,
                    () {
                      Haptics.selection();
                      pushPathGuarded(context, card.route);
                    },
                  ),
                ),
              ],
            );
          }),
        ],
      );
    }

    final visibleCourseCards = _courseFeatureCards
        .where((c) => _isHomeElementVisible(c.elementKey))
        .toList();
    return Column(
      children: [
        _buildCurriculumCard(context, isWideScreen: false),
        ...visibleCourseCards.map((card) {
          return Column(
            children: [
              const SizedBox(height: 8),
              SizedBox(
                height: 100,
                child: _buildFeatureCard(
                  context,
                  card.title,
                  card.description,
                  card.icon,
                  card.color,
                  () {
                    Haptics.selection();
                    pushPathGuarded(context, card.route);
                  },
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildWideLayout() {
    final examMode = _getExamModeEnabled();

    if (examMode) {
      final wideExamCards = [
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCoursesSelection,
          title: '选课', description: '查看和管理课程',
          icon: Icons.school, color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/selection',
        ),
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCurriculum,
          title: '课表', description: '查看每周课程安排',
          icon: Icons.calendar_today, color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/curriculum',
        ),
        _FeatureCardConfig(
          elementKey: AppSettings.homeElementCoursesGrade,
          title: '成绩', description: '查看考试成绩',
          icon: Icons.assessment, color: (c) => Theme.of(c).colorScheme.primary,
          route: '/courses/grade',
        ),
      ].where((c) => _isHomeElementVisible(c.elementKey)).toList();
      return Column(
        children: [
          _buildExamCard(context, isWideScreen: true),
          for (var i = 0; i < wideExamCards.length; i += 2) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              child: _buildCardRow(
                wideExamCards.sublist(
                  i,
                  i + 2 > wideExamCards.length ? wideExamCards.length : i + 2,
                ),
              ),
            ),
          ],
        ],
      );
    }

    final visibleCourseCards = _courseFeatureCards
        .where((c) => _isHomeElementVisible(c.elementKey))
        .toList();
    return Column(
      children: [
        _buildCurriculumCard(context, isWideScreen: true),
        for (var i = 0; i < visibleCourseCards.length; i += 2) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 120,
            child: _buildCardRow(
              visibleCourseCards.sublist(
                i,
                i + 2 > visibleCourseCards.length
                    ? visibleCourseCards.length
                    : i + 2,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCardRow(List<dynamic> items) {
    return Row(
      children: items.asMap().entries.expand((entry) {
        final index = entry.key;
        final item = entry.value;
        return [
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: item is Widget
                ? item
                : _buildFeatureCard(
                    context,
                    item.title,
                    item.description,
                    item.icon,
                    item.color,
                    () {
                      Haptics.selection();
                      pushPathGuarded(context, item.route);
                    },
                  ),
          ),
        ];
      }).toList(),
    );
  }

  Widget _buildCurriculumCard(
    BuildContext context, {
    required bool isWideScreen,
  }) {
    final theme = Theme.of(context);

    return Card.filled(
      shape: _noBorderShape,
      child: InkWell(
        onTap: () {
          Haptics.selection();
          pushPathGuarded(context, '/courses/curriculum');
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: theme.colorScheme.primaryContainer,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: _buildCurriculumContent(isWideScreen: isWideScreen),
          ),
        ),
      ),
    );
  }

  Widget _buildCurriculumContent({required bool isWideScreen}) {
    if (isWideScreen) {
      return Row(
        children: [
          Expanded(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 36, color: Theme.of(context).colorScheme.onPrimaryContainer),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        '课表',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _curriculumCardSubtitle,
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          if (_ongoingClass != null || _upcomingClass != null) ...[
            const SizedBox(width: 16),
            Container(
              constraints: BoxConstraints(maxWidth: 290),
              child: _buildMultipleClassPreviews(),
            ),
          ],
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_today, size: 32, color: Theme.of(context).colorScheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '课表',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          if (_ongoingClass != null || _upcomingClass != null) ...[
            const SizedBox(height: 16),
            _buildMultipleClassPreviews(),
          ] else ...[
            const SizedBox(height: 16),
            Text(
              _curriculumCardSubtitle,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
              ),
            ),
          ],
        ],
      );
    }
  }

  List<ClassItem> _getSlotClasses(ClassItem target) {
    final data = _curriculumData;
    if (data == null) return [target];
    return data
        .getClassesToday()
        .where((classItem) => classItem.period == target.period)
        .toList();
  }

  Widget _buildMultipleClassPreviews() {
    final previews = <({List<ClassItem> classes, bool isOngoing})>[];
    if (_ongoingClass != null) {
      previews.add((classes: _getSlotClasses(_ongoingClass!), isOngoing: true));
    }
    if (_upcomingClass != null) {
      previews.add((classes: _getSlotClasses(_upcomingClass!), isOngoing: false));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < previews.length; i++)
            Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
              child: _buildSingleClassPreview(
                previews[i].classes,
                previews[i].isOngoing,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSingleClassPreview(List<ClassItem> classes, bool isOngoing) {
    final classItem = classes.first;
    final names = classes
        .map((item) => item.className.replaceAll('\n', ' '))
        .toSet()
        .toList();
    final hasConflict = names.length >= 2;
    final startTime = classItem.getMinStartTime(
      _curriculumData?.allPeriods ?? [],
    );
    final endTime = classItem.getMaxEndTime(_curriculumData?.allPeriods ?? []);
    String? periodTimeRange = startTime != null && endTime != null
        ? '${startTime.format(context)} - ${endTime.format(context)}'
        : null;

    final textStyle1 = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
      fontWeight: FontWeight.w500,
    );
    final textStyle2 = TextStyle(
      fontSize: 14,
      color: Theme.of(context).colorScheme.onPrimaryContainer,
      fontWeight: FontWeight.bold,
    );
    final textStyle3 = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isOngoing ? '  进行中' : '  接下来', style: textStyle1),
            const SizedBox(height: 4),
            for (final name in names)
              Text(
                '  $name',
                style: textStyle2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 2),
            if (periodTimeRange != null)
              Text('  $periodTimeRange', style: textStyle3),
            if (!hasConflict && classItem.locationName.isNotEmpty)
              Text(classItem.locationName, style: textStyle3),
          ],
        ),
      ),
    );
  }

  Widget _buildExamCard(
    BuildContext context, {
    required bool isWideScreen,
  }) {
    final theme = Theme.of(context);

    return Card.filled(
      shape: _noBorderShape,
      child: InkWell(
        onTap: () {
          Haptics.selection();
          pushPathGuarded(context, '/courses/exam');
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: theme.colorScheme.primaryContainer,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: _buildExamContent(isWideScreen: isWideScreen),
          ),
        ),
      ),
    );
  }

  Widget _buildExamContent({required bool isWideScreen}) {
    final hasExams = _ongoingExam != null || _upcomingExam != null;

    if (isWideScreen) {
      return Row(
        children: [
          Expanded(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(Icons.assignment, size: 36,
                        color: Theme.of(context).colorScheme.onPrimaryContainer),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        '考试',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  hasExams ? '查看考试安排' : '暂无考试',
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          if (hasExams) ...[
            const SizedBox(width: 16),
            Container(
              constraints: const BoxConstraints(maxWidth: 290),
              child: _buildExamPreviews(),
            ),
          ],
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(Icons.assignment, size: 32,
                  color: Theme.of(context).colorScheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '考试',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          if (hasExams) ...[
            const SizedBox(height: 16),
            _buildExamPreviews(),
          ] else ...[
            const SizedBox(height: 16),
            Text(
              '暂无考试',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
              ),
            ),
          ],
        ],
      );
    }
  }

  Widget _buildExamPreviews() {
    final exams = <({ExamInfo exam, bool isOngoing})>[];
    if (_ongoingExam != null) exams.add((exam: _ongoingExam!, isOngoing: true));
    if (_upcomingExam != null) exams.add((exam: _upcomingExam!, isOngoing: false));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(exams.length, (i) {
          final entry = exams[i];
          return Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
            child: _buildSingleExamPreview(entry.exam, entry.isOngoing),
          );
        }),
      ),
    );
  }

  Widget _buildSingleExamPreview(ExamInfo exam, bool isOngoing) {
    final textStyle1 = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
      fontWeight: FontWeight.w500,
    );
    final textStyle2 = TextStyle(
      fontSize: 14,
      color: Theme.of(context).colorScheme.onPrimaryContainer,
      fontWeight: FontWeight.bold,
    );
    final textStyle3 = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
    );

    final dateStr = '${exam.examDateDisplay} ${exam.examDayName}';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isOngoing ? '  考试进行中' : '  接下来', style: textStyle1),
            const SizedBox(height: 4),
            Text(
              '  ${exam.courseName.replaceAll('\n', ' ')}',
              style: textStyle2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text('  $dateStr  ${exam.examTime}', style: textStyle3),
            if (exam.examRoom.isNotEmpty)
              Text('  ${exam.examRoom}', style: textStyle3),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureCard(
    BuildContext context,
    String title,
    String description,
    IconData icon,
    Color Function(BuildContext) colorFn,
    VoidCallback onTap,
  ) {
    return Card.filled(
      shape: _noBorderShape,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 32, color: colorFn(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNetFeatureGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isNarrowScreen = constraints.maxWidth < 600;
        final theme = Theme.of(context);

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cottage,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '生活服务',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (isNarrowScreen) ...[
                _buildNetNarrowLayout(),
              ] else ...[
                _buildNetWideLayout(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildNetNarrowLayout() {
    final cards = _netFeatureCards
        .where((c) => _isHomeElementVisible(c.elementKey))
        .toList();
    return Column(
      children: [
        _buildLibraryCard(context, isWideScreen: false),
        ...cards.map((card) {
          return Column(
            children: [
              const SizedBox(height: 8),
              SizedBox(
                height: 100,
                child: _buildFeatureCard(
                  context,
                  card.title,
                  card.description,
                  card.icon,
                  card.color,
                  () {
                    Haptics.selection();
                    pushPathGuarded(context, card.route);
                  },
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildNetWideLayout() {
    final cards = _netFeatureCards
        .where((c) => _isHomeElementVisible(c.elementKey))
        .toList();
    return Column(
      children: [
        _buildLibraryCard(context, isWideScreen: true),
        for (var i = 0; i < cards.length; i += 2) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 120,
            child: _buildCardRow(
              cards.sublist(i, i + 2 > cards.length ? cards.length : i + 2),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLibraryCard(BuildContext context, {required bool isWideScreen}) {
    final theme = Theme.of(context);
    final iconSize = isWideScreen ? 36.0 : 32.0;
    final iconGap = isWideScreen ? 16.0 : 12.0;
    final titleFontSize = isWideScreen ? 28.0 : 24.0;
    final titleGap = isWideScreen ? 12.0 : 16.0;
    final descFontSize = isWideScreen ? 16.0 : 14.0;
    final hasReservations = _libraryReservations.isNotEmpty;

    final titleRow = Row(
      children: [
        Icon(_libraryCard.icon,
            size: iconSize, color: theme.colorScheme.onPrimaryContainer),
        SizedBox(width: iconGap),
        Expanded(
          child: Text(
            _libraryCard.title,
            style: TextStyle(
              fontSize: titleFontSize,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
    final description = Text(
      _libraryCard.description,
      style: TextStyle(
        fontSize: descFontSize,
        color: theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
      ),
    );

    final Widget content;
    if (isWideScreen) {
      content = Row(
        children: [
          Expanded(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                titleRow,
                const SizedBox(height: 12),
                description,
              ],
            ),
          ),
          if (hasReservations) ...[
            const SizedBox(width: 16),
            Container(
              constraints: const BoxConstraints(maxWidth: 290),
              child: _buildLibraryPreviews(),
            ),
          ],
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          titleRow,
          if (hasReservations) ...[
            const SizedBox(height: 16),
            _buildLibraryPreviews(),
          ] else ...[
            SizedBox(height: titleGap),
            description,
          ],
        ],
      );
    }

    return Card.filled(
      shape: _noBorderShape,
      child: InkWell(
        onTap: () {
          Haptics.selection();
          pushPathGuarded(context, _libraryCard.route);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: theme.colorScheme.primaryContainer,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryPreviews() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < _libraryReservations.length; i++)
            Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
              child: _buildSingleReservationPreview(_libraryReservations[i]),
            ),
        ],
      ),
    );
  }

  Widget _buildSingleReservationPreview(LibzwReservation r) {
    final theme = Theme.of(context);
    final dev = r.devices.isNotEmpty ? r.devices.first : null;
    // 研修间的 roomName 常与 devName 同名，此时改显示楼栋更易区分
    final roomText = dev == null
        ? ''
        : (dev.roomName.isNotEmpty && dev.roomName != dev.devName)
            ? dev.roomName
            : dev.labName;
    final location = [
      if (r.kindLabel.isNotEmpty) r.kindLabel,
      if (roomText.isNotEmpty) roomText,
    ].join(' · ');
    final timeRange = '${TimeOfDay.fromDateTime(r.begin!).format(context)} - '
        '${TimeOfDay.fromDateTime(r.end!).format(context)}';

    final textStyle1 = TextStyle(
      fontSize: 12,
      color: theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
      fontWeight: FontWeight.w500,
    );
    final textStyle2 = TextStyle(
      fontSize: 14,
      color: theme.colorScheme.onPrimaryContainer,
      fontWeight: FontWeight.bold,
    );
    final textStyle3 = TextStyle(
      fontSize: 12,
      color: theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.9),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('  ${reservationDayLabel(r)}', style: textStyle1),
            const SizedBox(height: 4),
            Text(
              '  ${dev?.devName ?? '预约'}',
              style: textStyle2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text('  $timeRange', style: textStyle3),
            if (location.isNotEmpty)
              Text(
                '  $location',
                style: textStyle3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeLoginStatus(BuildContext context) {
    final service = serviceProvider.coursesService;
    final scheme = Theme.of(context).colorScheme;

    if (service.isOnline && _userInfo != null) {
      return Text(
        '已作为${_userInfo!.userName}登录',
        style: TextStyle(
          fontSize: 14,
          color: scheme.primary,
          fontWeight: FontWeight.w500,
        ),
      );
    } else if (service.isPending) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 8),
          Text('处理中', style: TextStyle(fontSize: 14)),
        ],
      );
    } else if (service.hasError) {
      return Text(
        '登录可能已过期',
        style: TextStyle(fontSize: 14, color: scheme.error),
      );
    } else {
      return Text(
        '尚未登录教务账户',
        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
      );
    }
  }
}

// Custom painter for the upward-pointing arrow

