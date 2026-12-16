// Copyright (c) 2025, Harry Huang

import 'dart:io' show Platform;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'services/provider.dart';
import 'types/preferences.dart';
import 'utils/floating_navigation_bar.dart';
import 'utils/haptic.dart';
import 'utils/motion.dart';
import 'pages/index.dart';
import 'pages/courses/selection/index.dart';
import 'pages/courses/curriculum/index.dart';
import 'pages/courses/exam/index.dart';
import 'pages/courses/grade/index.dart';
import 'pages/courses/account/index.dart';
import 'pages/net/dashboard/index.dart';
import 'pages/net/webvpn/index.dart';
import 'pages/more/settings.dart';
import 'pages/more/about.dart';
import 'pages/empty_classroom/index.dart';
import 'pages/library/index.dart';
import 'pages/cockpit/index.dart';
import 'pages/pomodoro/index.dart';

class _BottomTab {
  final IconData icon;
  final String label;
  final String rootPath;

  const _BottomTab({
    required this.icon,
    required this.label,
    required this.rootPath,
  });
}

const _bottomTabs = [
  _BottomTab(icon: Icons.home, label: '首页', rootPath: '/'),
  _BottomTab(icon: Icons.more_horiz, label: '更多', rootPath: '/more/settings'),
];

// Tab the user last selected, or the tab of the tab root last shown.
// Sub-pages highlight this tab instead of the one their path belongs to.
int _originTabIndex = 0;

// MD3E Shared X-Axis style transition: spatial spring slide + non-overshooting fade.
Widget _slideTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return child;
  }
  final slide = Tween<Offset>(
    begin: const Offset(0.18, 0.0),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(parent: animation, curve: AppMotion.defaultSpatialCurve),
  );
  final fade = CurvedAnimation(
    parent: animation,
    curve: AppMotion.effectsCurve,
  );
  return FadeTransition(
    opacity: fade,
    child: SlideTransition(position: slide, child: child),
  );
}

// 中控模式：全屏、无 MainLayout；淡入淡出更接近"模式切换"而非页面跳转
RouteType get _cockpitRouteType => RouteType.custom(
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      FadeTransition(opacity: animation, child: child),
  duration: const Duration(milliseconds: 180),
  reverseDuration: const Duration(milliseconds: 140),
  enablePredictiveBackGesture: false,
);

// 250ms sits in M3's medium motion band (250-400ms); easeOutCubic matches
// the app's existing curve. On Android the slide drives the predictive
// back gesture. Other platforms keep their native transitions (e.g.
// Cupertino slide with edge-swipe back on iOS).
RouteType get _slideRouteType {
  if (Platform.isAndroid) {
    return RouteType.custom(
      transitionsBuilder: _slideTransitionsBuilder,
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 250),
      enablePredictiveBackGesture: true,
    );
  }
  return RouteType.adaptive();
}

class AppRouter {
  static final router = RootStackRouter.build(
    routes: [
      NamedRouteDef(
        name: 'HomeRoute',
        path: '/',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const HomePage()),
      ),
      NamedRouteDef(
        name: 'CourseAccountRoute',
        path: '/courses/account',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const AccountPage()),
      ),
      NamedRouteDef(
        name: 'CurriculumRoute',
        path: '/courses/curriculum',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const CurriculumPage()),
      ),
      NamedRouteDef(
        name: 'CourseSelectionRoute',
        path: '/courses/selection',
        type: _slideRouteType,
        builder: (context, data) =>
            MainLayout(child: const CourseSelectionPage()),
      ),
      NamedRouteDef(
        name: 'ExamRoute',
        path: '/courses/exam',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const ExamPage()),
      ),
      NamedRouteDef(
        name: 'GradeRoute',
        path: '/courses/grade',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const GradePage()),
      ),
      NamedRouteDef(
        name: 'NetDashboardRoute',
        path: '/net/dashboard',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const NetDashboardPage()),
      ),
      NamedRouteDef(
        name: 'WebVpnRoute',
        path: '/net/webvpn',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const WebVpnPage()),
      ),
      NamedRouteDef(
        name: 'SettingsRoute',
        path: '/more/settings',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const SettingsPage()),
      ),
      NamedRouteDef(
        name: 'AboutRoute',
        path: '/more/about',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const AboutPage()),
      ),
      NamedRouteDef(
        name: 'EmptyClassroomRoute',
        path: '/net/empty-classroom',
        type: _slideRouteType,
        builder: (context, data) =>
            MainLayout(child: const EmptyClassroomPage()),
      ),
      NamedRouteDef(
        name: 'LibraryRoute',
        path: '/library',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const LibraryPage()),
      ),
      NamedRouteDef(
        name: 'CockpitRoute',
        path: '/cockpit',
        type: _cockpitRouteType,
        builder: (context, data) => const CockpitPage(),
      ),
      NamedRouteDef(
        name: 'PomodoroRoute',
        path: '/pomodoro',
        type: _slideRouteType,
        builder: (context, data) => MainLayout(child: const PomodoroPage()),
      ),
    ],
  );
}

class MainLayout extends StatefulWidget {
  final Widget child;

  const MainLayout({super.key, required this.child});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  bool _wasCurrentRoute = false;

  String get _path => context.routeData.path;

  bool get _isTabRoot => _bottomTabs.any((t) => t.rootPath == _path);

  int get _pathTabIndex {
    final path = _path;
    final index = _bottomTabs.indexWhere((t) => t.rootPath == path);
    return index == -1 ? 0 : index;
  }

  bool get _isCurrentRoute {
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  void _onTabSelected(int index) {
    Haptics.selection();
    _originTabIndex = index;

    final router = context.router;
    final targetPath = _bottomTabs[index].rootPath;
    if (router.stack.any((page) => page.routeData.path == targetPath)) {
      router.popUntilRouteWithPath(targetPath);
    } else {
      router.pushPath(targetPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isTabRoot) {
      // When a tab root becomes visible again, sub-pages entered from it
      // should highlight this tab.
      final isCurrent = _isCurrentRoute;
      if (isCurrent && !_wasCurrentRoute) {
        _originTabIndex = _pathTabIndex;
      }
      _wasCurrentRoute = isCurrent;
    }

    final destinations = _bottomTabs
        .map(
          (tab) => NavigationDestination(
            icon: Icon(tab.icon),
            label: tab.label,
          ),
        )
        .toList();

    return ListenableBuilder(
      listenable: ServiceProvider.instance,
      builder: (context, _) {
        final prefs = ServiceProvider.instance.storeService
            .getPref<AppSettings>('app_settings', AppSettings.fromJson);
        final useFloating = prefs?.floatingNavBar ?? false;
        final selectedIndex = _isTabRoot ? _pathTabIndex : _originTabIndex;

        return Scaffold(
          extendBody: useFloating && _isTabRoot,
          body: widget.child,
          bottomNavigationBar: useFloating
              ? FloatingNavigationBar(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: _onTabSelected,
                  destinations: destinations,
                )
              : NavigationBar(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: _onTabSelected,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: destinations,
                ),
        );
      },
    );
  }
}
