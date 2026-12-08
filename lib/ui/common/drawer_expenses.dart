import 'package:flutter/material.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/ui/dashboard.dart';

// Left menu for the expense module, structured like the appointment
// module's drawer (AppDrawerBooking): a 76px COLOR_PRIMARY "Menu" header,
// then flat ListTiles, no section headers, no logout.
class AppDrawerExpenses extends StatelessWidget {
  const AppDrawerExpenses({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Container(
            height: 76,
            width: double.infinity,
            color: const Color(COLOR_PRIMARY),
            alignment: Alignment.center,
            child: const Text(
              'Menu',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_outlined),
            title: const Text('Dashboard'),
            onTap: () {
              safePush(context, const Dashboard());
            },
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Expense list'),
            onTap: () {
              safePushReplacementNamed(context, '/expenses');
            },
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Categories'),
            onTap: () {
              safePushReplacementNamed(context, '/expenses/categories');
            },
          ),
          ListTile(
            leading: const Icon(Icons.repeat_outlined),
            title: const Text('Recurring expenses'),
            onTap: () {
              safePushReplacementNamed(context, '/expenses/recurring');
            },
          ),
          ListTile(
            leading: const Icon(Icons.bar_chart_outlined),
            title: const Text('Expense report'),
            onTap: () {
              safePushReplacementNamed(context, '/expenses/report');
            },
          ),
        ],
      ),
    );
  }
}
