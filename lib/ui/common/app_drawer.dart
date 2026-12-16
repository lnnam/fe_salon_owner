import 'package:flutter/material.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/main.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/ui/booking/setting.dart';
import 'package:salonapp/ui/customer/customer_list.dart';
import 'package:salonapp/ui/dashboard.dart';
import 'package:salonapp/ui/staff/home.dart';

// One shared left menu for the whole owner app, used on every screen.
// Sections, in fixed order:
//   MAIN: Dashboard, Appointment, Sale, Check-in, Check-out
//   <module> (only inside that module): its own pages
//   MANAGE: Customers, Staff
//   SYSTEM: Settings, Logout
//
// `section` says which module the screen belongs to, so the matching
// contextual section is shown:
//   'dashboard' | 'booking' | 'pos' | 'expenses' | 'notes'
// Booking and Dashboard have no contextual section.
//
// The current page's tile is highlighted from the current named route
// (ModalRoute name); when the screen was pushed as a widget with no
// named route, the section's home tile is highlighted instead.
//
// Replaces the five per-module drawers (drawer_booking.dart,
// drawer_dashboard.dart, drawer_expenses.dart, drawer_notes.dart,
// drawer_pos.dart), which are kept for now but no longer used.
//
// Fixed while doing this: the old booking drawer had 'Go Checkout'
// pointing at '/setting', which is not a route, so tapping it went
// nowhere. It is now 'Check-out' -> '/checkout'.
// NOTE: the old dashboard drawer had a 'Profile' item pointing at
// '/profile', which is also not a route and no profile screen exists
// in the app, so Profile is deliberately NOT in this drawer. If a
// profile screen is built later, add it back under SYSTEM.
class AppDrawer extends StatelessWidget {
  final String section;

  const AppDrawer({super.key, required this.section});

  // Tile keys, mapped from named routes for highlighting.
  static const Map<String, String> _routeTiles = {
    '/': 'dashboard',
    '/dashboard': 'dashboard',
    '/booking': 'booking',
    '/pos': 'pos',
    '/checkin': 'checkin',
    '/checkout': 'checkout',
    '/expenses': 'expenses',
    '/expenses/categories': 'expenses-categories',
    '/expenses/recurring': 'expenses-recurring',
    '/expenses/report': 'expenses-report',
    '/notes': 'notes',
    '/notes/categories': 'notes-categories',
    '/receipt': 'receipt',
    '/report': 'report',
    '/report-daily': 'report-daily',
    '/report-sales': 'report-sales',
  };

  // Home tile of each section, used as the highlight fallback when the
  // current screen has no named route.
  static const Map<String, String> _sectionHomeTiles = {
    'dashboard': 'dashboard',
    'booking': 'booking',
    'pos': 'pos',
    'expenses': 'expenses',
    'notes': 'notes',
  };

  String _currentTile(BuildContext context) {
    final routeName = ModalRoute.of(context)?.settings.name;
    if (routeName != null && _routeTiles.containsKey(routeName)) {
      return _routeTiles[routeName]!;
    }
    return _sectionHomeTiles[section] ?? 'dashboard';
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(COLOR_PRIMARY);
    final user = MyAppState.currentUser;
    final salonName = user?.salonname ?? 'Salon';
    final username = user?.username ?? 'Guest';
    final current = _currentTile(context);

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Container(
            height: 76,
            width: double.infinity,
            color: primary,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Menu',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  salonName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  username,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          _sectionLabel('MAIN'),
          _tile(
            context,
            key: 'dashboard',
            current: current,
            icon: Icons.dashboard_outlined,
            title: 'Dashboard',
            onTap: () => safePush(context, const Dashboard()),
          ),
          _tile(
            context,
            key: 'booking',
            current: current,
            icon: Icons.event_outlined,
            title: 'Appointment',
            onTap: () => safePushReplacementNamed(context, '/booking'),
          ),
          _tile(
            context,
            key: 'pos',
            current: current,
            icon: Icons.point_of_sale_outlined,
            title: 'Sale',
            onTap: () => safePushReplacementNamed(context, '/pos'),
          ),
          _tile(
            context,
            key: 'checkin',
            current: current,
            icon: Icons.login_rounded,
            title: 'Check-in',
            onTap: () => safePushReplacementNamed(context, '/checkin'),
          ),
          _tile(
            context,
            key: 'checkout',
            current: current,
            icon: Icons.logout_rounded,
            title: 'Check-out',
            onTap: () => safePushReplacementNamed(context, '/checkout'),
          ),
          if (section == 'expenses') ...[
            _sectionLabel('EXPENSES'),
            _tile(
              context,
              key: 'expenses',
              current: current,
              icon: Icons.receipt_long_outlined,
              title: 'Expense list',
              onTap: () => safePushReplacementNamed(context, '/expenses'),
            ),
            _tile(
              context,
              key: 'expenses-categories',
              current: current,
              icon: Icons.category_outlined,
              title: 'Categories',
              onTap: () =>
                  safePushReplacementNamed(context, '/expenses/categories'),
            ),
            _tile(
              context,
              key: 'expenses-recurring',
              current: current,
              icon: Icons.repeat_outlined,
              title: 'Recurring expenses',
              onTap: () =>
                  safePushReplacementNamed(context, '/expenses/recurring'),
            ),
            _tile(
              context,
              key: 'expenses-report',
              current: current,
              icon: Icons.bar_chart_outlined,
              title: 'Expense report',
              onTap: () =>
                  safePushReplacementNamed(context, '/expenses/report'),
            ),
          ],
          if (section == 'notes') ...[
            _sectionLabel('NOTES'),
            _tile(
              context,
              key: 'notes',
              current: current,
              icon: Icons.note_outlined,
              title: 'Notes',
              onTap: () => safePushReplacementNamed(context, '/notes'),
            ),
            _tile(
              context,
              key: 'notes-categories',
              current: current,
              icon: Icons.category_outlined,
              title: 'Categories',
              onTap: () =>
                  safePushReplacementNamed(context, '/notes/categories'),
            ),
          ],
          if (section == 'pos') ...[
            _sectionLabel('SALE'),
            _tile(
              context,
              key: 'receipt',
              current: current,
              icon: Icons.receipt_long_outlined,
              title: 'Receipt',
              onTap: () => safePushReplacementNamed(context, '/receipt'),
            ),
            _tile(
              context,
              key: 'report',
              current: current,
              icon: Icons.summarize_outlined,
              title: 'Summary Report',
              onTap: () => safePushReplacementNamed(context, '/report'),
            ),
            _tile(
              context,
              key: 'report-daily',
              current: current,
              icon: Icons.calendar_view_week_outlined,
              title: 'Daily Report',
              onTap: () => safePushReplacementNamed(context, '/report-daily'),
            ),
            _tile(
              context,
              key: 'report-sales',
              current: current,
              icon: Icons.summarize_rounded,
              title: 'Sales Report',
              onTap: () => safePushReplacementNamed(context, '/report-sales'),
            ),
          ],
          _sectionLabel('MANAGE'),
          _tile(
            context,
            key: 'customers',
            current: current,
            icon: Icons.people_outline,
            title: 'Customers',
            onTap: () => safePush(context, const CustomerListPage()),
          ),
          _tile(
            context,
            key: 'staff',
            current: current,
            icon: Icons.badge_outlined,
            title: 'Staff',
            onTap: () => safePush(context, const StaffListPage()),
          ),
          _sectionLabel('SYSTEM'),
          _tile(
            context,
            key: 'settings',
            current: current,
            icon: Icons.settings_outlined,
            title: 'Settings',
            onTap: () => safePush(context, const SettingPage()),
          ),
          _tile(
            context,
            key: 'logout',
            current: current,
            icon: Icons.logout_outlined,
            title: 'Logout',
            onTap: () => logout(context),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required String key,
    required String current,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    final selected = key == current;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      selected: selected,
      selectedColor: const Color(COLOR_PRIMARY),
      selectedTileColor: const Color(COLOR_PRIMARY).withOpacity(0.08),
      onTap: onTap,
    );
  }
}
