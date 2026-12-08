import 'package:booking_calendar/src/components/common_card.dart';
import 'package:flutter/material.dart';

class BookingDialog extends StatelessWidget {
  const BookingDialog({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // NOTE: intentionally NOT const — with Flutter 3.50 / Dart 3.14 the
    // const Column fails const evaluation (the Column assert compares
    // CrossAxisAlignment values). Behaviour is identical.
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Center(
          child: CommonCard(child: Icon(Icons.book_online, size: 256)),
        ),
        SizedBox(height: 16),
        Text("Here comes your fancy loading"),
      ],
    );
  }
}
