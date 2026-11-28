import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/events_provider.dart';
import '../providers/theme_provider.dart';
import 'app_theme.dart';

class MainTabScaffold extends StatelessWidget {
  final Widget child;

  const MainTabScaffold({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isDark;
    final currentIndex = _getCurrentIndex(context);

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        height: 80,
        decoration: BoxDecoration(
          color: isDark ? Colors.black : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFE5E7EB),
              width: 1,
            ),
          ),
        ),
        padding: const EdgeInsets.only(top: 8, bottom: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BottomNavItem(
              icon: Icons.explore,
              label: 'DISCOVER',
              isSelected: currentIndex == 0,
              isDark: isDark,
              onTap: () => context.go('/discover'),
            ),
            _BottomNavItem(
              icon: Icons.map,
              label: 'MAP',
              isSelected: currentIndex == 1,
              isDark: isDark,
              onTap: () => context.go('/map'),
            ),
            _BottomNavItem(
              icon: Icons.event,
              label: 'EVENTS',
              isSelected: currentIndex == 2,
              isDark: isDark,
              onTap: () {
                final eventsProvider = Provider.of<EventsProvider>(
                  context,
                  listen: false,
                );
                final selectedDate = eventsProvider.lastSelectedDate;
                if (selectedDate != null) {
                  final selectedDateStr = DateFormat(
                    'yyyy-MM-dd',
                  ).format(selectedDate);
                  context.go('/events?selectedDate=$selectedDateStr');
                } else {
                  context.go('/events');
                }
              },
            ),
            _BottomNavItem(
              icon: Icons.person,
              label: 'PROFILE',
              isSelected: currentIndex == 3,
              isDark: isDark,
              onTap: () => context.go('/profile'),
            ),
          ],
        ),
      ),
    );
  }

  int _getCurrentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location == '/discover') return 0;
    if (location == '/map') return 1;
    if (location == '/events') return 2;
    if (location == '/profile') return 3;
    return 0;
  }
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? (isDark ? AppTheme.accent : Colors.black)
        : const Color(0xFF9CA3AF);

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
