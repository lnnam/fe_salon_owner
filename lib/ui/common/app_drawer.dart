import 'package:flutter/material.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/main.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/ui/booking/setting.dart';
import 'package:salonapp/ui/customer/customer_list.dart';
import 'package:salonapp/ui/dashboard.dart';
import 'package:salonapp/ui/staff/home.dart';

// Shared navigation drawer for all owner app modules.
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
    '/expenses': 'expenses-list',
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

  static const Map<String, String> _sectionHomeTiles = {
    'dashboard': 'dashboard',
    'booking': 'booking',
    'pos': 'pos',
    'expenses': 'expenses-list',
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
            title: 'Point of Sale',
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
          _sectionLabel('FINANCE & REPORTS'),
          _group(
            key: 'drawer-expenses',
            title: 'Expenses',
            icon: Icons.receipt_long_outlined,
            expanded: current.startsWith('expenses-'),
            children: [
              _nestedTile(
                context,
                key: 'expenses-list',
                current: current,
                title: 'Expense list',
                onTap: () => safePushReplacementNamed(context, '/expenses'),
              ),
              _nestedTile(
                context,
                key: 'expenses-categories',
                current: current,
                title: 'Categories',
                onTap: () =>
                    safePushReplacementNamed(context, '/expenses/categories'),
              ),
              _nestedTile(
                context,
                key: 'expenses-recurring',
                current: current,
                title: 'Recurring expenses',
                onTap: () =>
                    safePushReplacementNamed(context, '/expenses/recurring'),
              ),
              _nestedTile(
                context,
                key: 'expenses-report',
                current: current,
                title: 'Expense report',
                onTap: () =>
                    safePushReplacementNamed(context, '/expenses/report'),
              ),
            ],
          ),
          _group(
            key: 'drawer-sales-reports',
            title: 'Sales & reports',
            icon: Icons.bar_chart_outlined,
            expanded: current == 'receipt' || current.startsWith('report'),
            children: [
              _nestedTile(
                context,
                key: 'receipt',
                current: current,
                title: 'Receipts',
                onTap: () => safePushReplacementNamed(context, '/receipt'),
              ),
              _nestedTile(
                context,
                key: 'report',
                current: current,
                title: 'Summary report',
                onTap: () => safePushReplacementNamed(context, '/report'),
              ),
              _nestedTile(
                context,
                key: 'report-daily',
                current: current,
                title: 'Daily report',
                onTap: () => safePushReplacementNamed(context, '/report-daily'),
              ),
              _nestedTile(
                context,
                key: 'report-sales',
                current: current,
                title: 'Sales report',
                onTap: () => safePushReplacementNamed(context, '/report-sales'),
              ),
            ],
          ),
          _sectionLabel('WORKSPACE'),
          _group(
            key: 'drawer-notes',
            title: 'Notes',
            icon: Icons.note_outlined,
            expanded: current.startsWith('notes'),
            children: [
              _nestedTile(
                context,
                key: 'notes',
                current: current,
                title: 'Notes list',
                onTap: () => safePushReplacementNamed(context, '/notes'),
              ),
              _nestedTile(
                context,
                key: 'notes-categories',
                current: current,
                title: 'Categories',
                onTap: () =>
                    safePushReplacementNamed(context, '/notes/categories'),
              ),
            ],
          ),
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

  Widget _group({
    required String key,
    required String title,
    required IconData icon,
    required bool expanded,
    required List<Widget> children,
  }) {
    return ExpansionTile(
      key: PageStorageKey<String>(key),
      leading: Icon(icon),
      title: Text(title),
      initiallyExpanded: expanded,
      childrenPadding: EdgeInsets.zero,
      children: children,
    );
  }

  Widget _nestedTile(
    BuildContext context, {
    required String key,
    required String current,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 56, right: 16),
      dense: true,
      title: Text(title),
      selected: key == current,
      selectedColor: const Color(COLOR_PRIMARY),
      selectedTileColor: const Color(COLOR_PRIMARY).withOpacity(0.08),
      onTap: onTap,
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
