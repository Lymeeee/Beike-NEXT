import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Material 3 Expressive (MD3E) 动效参数：
/// - Spatial（位移、尺寸、缩放）使用带轻微过冲回弹的物理弹簧；
/// - Effects（透明度、颜色）使用临界阻尼，避免闪烁。
class AppMotion {
  AppMotion._();

  static const Duration fastSpatialDuration = Duration(milliseconds: 300);
  static const Duration defaultSpatialDuration = Duration(milliseconds: 380);
  static const Duration effectsDuration = Duration(milliseconds: 200);

  /// MD3E Expressive Fast Spatial（底栏胶囊、按钮/图标微交互）
  static const Curve fastSpatialCurve = _NormalizedSpringCurve(
    stiffness: 700,
    dampingRatio: 0.78,
    durationSeconds: 0.30,
  );

  /// MD3E Expressive Default Spatial（页面转场、周次切换等较大位移）
  static const Curve defaultSpatialCurve = _NormalizedSpringCurve(
    stiffness: 520,
    dampingRatio: 0.82,
    durationSeconds: 0.38,
  );

  /// MD3E Effects（透明度/颜色过渡，无过冲）
  static const Curve effectsCurve = Curves.easeOut;

  static Duration resolveDuration(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }
}

class _NormalizedSpringCurve extends Curve {
  const _NormalizedSpringCurve({
    required this.stiffness,
    required this.dampingRatio,
    required this.durationSeconds,
  });

  final double stiffness;
  final double dampingRatio;
  final double durationSeconds;

  @override
  double transformInternal(double t) {
    final simulation = SpringSimulation(
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: stiffness,
        ratio: dampingRatio,
      ),
      0.0,
      1.0,
      0.0,
    );
    return simulation.x(t * durationSeconds);
  }
}
