import 'package:flutter/material.dart';
import 'package:salonapp/constants.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/ui/dashboard.dart';

// Left menu for the Note module, structured like the expense module's
// drawer (AppDrawerExpenses): a 76px COLOR_PRIMARY "Menu" header, then
// flat ListTiles, no section headers, no logout.
class AppDrawerNotes extends StatelessWidget {
  const AppDrawerNotes({super.key});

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
            leading: const Icon(Icons.note_outlined),
            title: const Text('Notes'),
            onTap: () {
              safePushReplacementNamed(context, '/notes');
            },
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Categories'),
            onTap: () {
              safePushReplacementNamed(context, '/notes/categories');
            },
          ),
        ],
      ),
    );
  }
}
