import 'package:flutter/material.dart';
import 'motion.dart';

/// 居中悬浮胶囊样式的底部导航栏（参考 PiliPlus FloatingNavigationBar）。
class FloatingNavigationBar extends StatelessWidget {
  const FloatingNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    this.onDestinationSelected,
    this.animationDuration = AppMotion.fastSpatialDuration,
    this.bottomPadding = 16.0,
  });

  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int>? onDestinationSelected;
  final Duration animationDuration;
  final double bottomPadding;

  static const double _barHeight = 64.0;
  static const double _itemWidth = 86.0;
  static const double _innerPadding = 4.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final navTheme = NavigationBarTheme.of(context);
    final indicatorColor = navTheme.indicatorColor ?? scheme.primaryContainer;
    final bgColor = navTheme.backgroundColor ?? scheme.surfaceContainer;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset + bottomPadding),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: _barHeight,
            width: destinations.length * _itemWidth,
            padding: const EdgeInsets.all(_innerPadding),
            decoration: ShapeDecoration(
              color: bgColor,
              shape: StadiumBorder(
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                  width: 0.8,
                ),
              ),
              shadows: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < destinations.length; i++)
                  Expanded(
                    child: _FloatingDestinationItem(
                      destination: destinations[i],
                      selected: i == selectedIndex,
                      indicatorColor: indicatorColor,
                      selectedColor: scheme.onPrimaryContainer,
                      unselectedColor: scheme.onSurfaceVariant,
                      duration: animationDuration,
                      onTap: onDestinationSelected == null
                          ? null
                          : () => onDestinationSelected!(i),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingDestinationItem extends StatelessWidget {
  const _FloatingDestinationItem({
    required this.destination,
    required this.selected,
    required this.indicatorColor,
    required this.selectedColor,
    required this.unselectedColor,
    required this.duration,
    this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final Color indicatorColor;
  final Color selectedColor;
  final Color unselectedColor;
  final Duration duration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fgColor = selected ? selectedColor : unselectedColor;
    final effectiveDuration = AppMotion.resolveDuration(context, duration);
    final iconWidget = IconTheme(
      data: IconThemeData(color: fgColor, size: 22),
      child: selected
          ? (destination.selectedIcon ?? destination.icon)
          : destination.icon,
    );

    return InkWell(
      onTap: onTap,
      customBorder: const StadiumBorder(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedContainer(
            duration: effectiveDuration,
            curve: AppMotion.fastSpatialCurve,
            decoration: ShapeDecoration(
              color: selected ? indicatorColor : Colors.transparent,
              shape: const StadiumBorder(),
            ),
          ),
          AnimatedScale(
            duration: effectiveDuration,
            curve: AppMotion.fastSpatialCurve,
            scale: selected ? 1.0 : 0.94,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                iconWidget,
                const SizedBox(height: 2),
                Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fgColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
