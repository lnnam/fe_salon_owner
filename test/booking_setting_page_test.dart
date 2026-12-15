import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:salonapp/config/app_config.dart';
import 'package:salonapp/provider/setting.provider.dart';
import 'package:salonapp/ui/booking/setting.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'objuser': jsonEncode({'token': 'test-token'}),
      'bookingSettings': jsonEncode({
        'booking_infor': 'cached message',
        'booking_infor_enabled': 0,
      }),
    });
  });

  Finder messageField() => find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            (widget.decoration?.hintText?.startsWith('e.g.') ?? false),
      );

  Future<void> openSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SettingProvider(),
        child: const MaterialApp(home: SettingPage()),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the booking message returned by the settings API',
      (tester) async {
    final response = Completer<http.Response>();
    await http.runWithClient(() async {
      await openSettings(tester);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      response.complete(http.Response(
        jsonEncode({
          'settings': [
            {
              'pkey': 1,
              'booking_infor': 'Message from database',
              'booking_infor_enabled': 1,
            }
          ]
        }),
        200,
      ));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(messageField()).controller!.text,
          'Message from database');
      final row = find
          .ancestor(
            of: find.text('BOOKING MESSAGE'),
            matching: find.byType(Row),
          )
          .first;
      expect(
        tester
            .widget<Switch>(
                find.descendant(of: row, matching: find.byType(Switch)))
            .value,
        isTrue,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
        () => MockClient((request) {
              expect(request.url.toString(), AppConfig.api_url_booking_setting);
              expect(request.headers['authorization'], 'Bearer test-token');
              return response.future;
            }));
  });

  testWidgets('warns and preserves cached message if API omits it',
      (tester) async {
    await http.runWithClient(() async {
      await openSettings(tester);
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(messageField()).controller!.text,
          'cached message');
      expect(find.textContaining('server did not return the booking message'),
          findsOneWidget);
    },
        () => MockClient((request) async => http.Response(
            jsonEncode({
              'settings': [
                {'pkey': 1}
              ]
            }),
            200)));
  });

  testWidgets('warns and preserves cached message if API request fails',
      (tester) async {
    await http.runWithClient(() async {
      await openSettings(tester);
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(messageField()).controller!.text,
          'cached message');
      expect(find.textContaining('Could not load booking settings'),
          findsOneWidget);
    }, () => MockClient((request) async => http.Response('Error', 500)));
  });
}
