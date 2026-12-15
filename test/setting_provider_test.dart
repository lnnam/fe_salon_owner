import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:salonapp/provider/setting.provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cached booking settings do not overwrite fresh settings', () async {
    SharedPreferences.setMockInitialValues({
      'bookingSettings': jsonEncode({'booking_infor': 'cached message'}),
    });

    final provider = SettingProvider();
    provider.updateBookingSettings({'booking_infor': 'database message'});

    await Future<void>.delayed(Duration.zero);

    expect(
      provider.bookingSettings?['booking_infor'],
      'database message',
    );
  });
}
