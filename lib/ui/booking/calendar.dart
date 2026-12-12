import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:salonapp/provider/booking.provider.dart';
import 'package:booking_calendar/booking_calendar.dart';
import 'package:salonapp/constants.dart';
import 'home.dart';
import 'customer.dart';
import 'summary.dart';
import 'schedule.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/api/api_manager.dart';

class BookingCalendarPage extends StatefulWidget {
  const BookingCalendarPage({super.key});

  @override
  _BookingCalendarPageState createState() => _BookingCalendarPageState();
}

class _BookingCalendarPageState extends State<BookingCalendarPage> {
  late BookingService mockBookingService;
  final now = DateTime.now();
  List<DateTimeRange> converted = [];

  @override
  void initState() {
    super.initState();

    mockBookingService = BookingService(
        serviceName: 'Mock Service',
        serviceDuration: 15,
        bookingEnd: DateTime(now.year, now.month, now.day, 18, 0),
        bookingStart: DateTime(now.year, now.month, now.day, 9, 0));
  }

  @override
  void dispose() {
    super.dispose();
  }

  Stream<dynamic>? getBookingStreamMock(
      {required DateTime end, required DateTime start}) {
    return Stream.value([]);
  }

  Future<dynamic> uploadBookingMock(
      {required BookingService newBooking}) async {
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return null;
    converted.add(DateTimeRange(
        start: newBooking.bookingStart, end: newBooking.bookingEnd));
    // print('${newBooking.toJson()} has been uploaded');
    Provider.of<BookingProvider>(context, listen: false)
        .setSchedule(newBooking.toJson());
/*    
      final bookingProvider = Provider.of<BookingProvider>(context, listen: false);
                          // Check if serviceKey is set
                          final serviceKey = bookingProvider.bookingDetails['serviceKey'];
                          if (serviceKey != null && serviceKey.toString().isNotEmpty) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const SummaryPage()),
                            );
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const CustomerPage()),
                            );
                          } */

    final bookingProvider =
        Provider.of<BookingProvider>(context, listen: false);
    final isEditMode = bookingProvider.onbooking.editMode;

    if (!mounted) return null;

    if (isEditMode) {
      safePush(context, const SummaryPage());
    } else {
      safePush(context, const CustomerPage());
    }
  }

/* List<DateTimeRange> convertStreamResultMock({required dynamic streamResult}) {
  return (streamResult as List)
      .map((item) => DateTimeRange(
            start: DateTime.parse(item['bookingstart']),
            end: DateTime.parse(item['bookingend']),
          ))
      .toList();
} */
  List<DateTimeRange> convertStreamResultMock({required dynamic streamResult}) {
    List<DateTimeRange> converted = [];

    if (streamResult is List) {
      for (var item in streamResult) {
        if (item is Map && item['available'] == false) {
          // Parse the busy slot into DateTimeRange
          final now = DateTime.now();
          final timeParts = (item['slot_time'] as String).split(':');
          final start = DateTime(
            now.year,
            now.month,
            now.day,
            int.parse(timeParts[0]),
            int.parse(timeParts[1]),
          );
          // assume each slot is 45 min service
          final end = start.add(const Duration(minutes: 45));
          converted.add(DateTimeRange(start: start, end: end));
        }
      }
    }

    return converted;
  }

  // Returns {'booked': [...], 'warning': [...]}. Warning slots are
  // after-closing slots (reason past_closing, not fully booked): the
  // owner may still tap them and save (with the after-closing warning
  // dialog). Fully-booked slots stay booked/untappable as before.
  Stream<Map<String, List<DateTimeRange>>> getBookingStreamFromServer({
    required DateTime start,
    required DateTime end,
  }) async* {
    final bookingProvider =
        Provider.of<BookingProvider>(context, listen: false);
    final staffKey = bookingProvider.bookingDetails['staffkey'] ?? 'any';
    final serviceKey = int.tryParse(
          bookingProvider.bookingDetails['servicekey']?.toString() ?? '',
        ) ??
        0;

    final dynamic response = await apiManager.fetchAvailability(
      date: start,
      staffKey: staffKey,
      serviceKey: serviceKey,
    );

    // debug: fetchAvailability result omitted

    final List<DateTimeRange> busySlots = [];
    final List<DateTimeRange> warningSlots = [];
    final now = DateTime.now();

    if (response is List) {
      for (final slot in response) {
        if (slot is Map) {
          final timeParts = (slot['slot_time'] as String).split(':');
          final slotStart = DateTime(
            start.year,
            start.month,
            start.day,
            int.parse(timeParts[0]),
            int.parse(timeParts[1]),
          );
          final slotEnd = slotStart.add(const Duration(minutes: 15));

          // Mark as busy (red, untappable) if unavailable from API OR
          // if slot is in the past — EXCEPT after-closing slots that are
          // not fully booked: those go to warningSlots so the owner can
          // still tap them (owner override saves with a warning).
          final busyStaff = (slot['busy_staff'] as num?)?.toInt() ?? 0;
          if (slotStart.isBefore(now)) {
            busySlots.add(DateTimeRange(start: slotStart, end: slotEnd));
          } else if (slot['available'] == false &&
              slot['reason'] == 'past_closing' &&
              busyStaff < 3) {
            warningSlots.add(DateTimeRange(start: slotStart, end: slotEnd));
          } else if (slot['available'] == false) {
            busySlots.add(DateTimeRange(start: slotStart, end: slotEnd));
          }
        }
      }
    }

    if (!mounted) return;
    yield {'booked': busySlots, 'warning': warningSlots};
  }

  List<DateTimeRange> generatePauseSlots() {
    // Mark past time slots (today) as paused/disabled to render in grey
    final List<DateTimeRange> pauses = [];
    final DateTime todayStart = DateTime(now.year, now.month, now.day, 9, 0);
    final DateTime todayEnd = DateTime(now.year, now.month, now.day, 18, 0);
    final DateTime cutoff = DateTime.now();

    if (cutoff.isAfter(todayStart)) {
      DateTime cursor = todayStart;
      while (cursor.isBefore(cutoff) && cursor.isBefore(todayEnd)) {
        final DateTime next = cursor.add(const Duration(minutes: 15));
        pauses.add(DateTimeRange(start: cursor, end: next));
        cursor = next;
      }
    }

    return pauses;
  }

  @override
  Widget build(BuildContext context) {
    const color = Color(COLOR_PRIMARY);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking Calendar',
            style: TextStyle(color: Colors.white)),
        backgroundColor: color, // Set app bar color
        actions: [
          IconButton(
            icon: const Icon(Icons.cancel, color: Colors.white),
            tooltip: 'Back to Home',
            onPressed: () {
              safePushAndRemoveUntil(
                context,
                const BookingHomeScreen(),
                (route) => false,
              );
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.assignment_turned_in, color: Colors.white),
            label: const Text('Check', style: TextStyle(color: Colors.white)),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SchedulePage()),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: BookingCalendar(
          bookingService: mockBookingService,
          convertStreamResultToDateTimeRanges: (
                  {required dynamic streamResult}) =>
              streamResult as List<DateTimeRange>,

          getBookingStream: (
                  {required DateTime start, required DateTime end}) =>
              getBookingStreamFromServer(start: start, end: end),
          // convertStreamResultToDateTimeRanges: convertStreamResultMock,
          // getBookingStream: getBookingStreamMock,
          uploadBooking: uploadBookingMock,
          pauseSlots: generatePauseSlots(),
          pauseSlotText: 'Disabled',
          hideBreakTime: false,
          loadingWidget: const Text('Fetching data...'),
          uploadingWidget: const CircularProgressIndicator(),
          locale: 'en_GB',
          // ✅ Start from the current day

          startingDayOfWeek: StartingDayOfWeek.monday,
          wholeDayIsBookedWidget:
              const Text('Sorry, for this day everything is booked'),
          //disabledDates: [DateTime(2023, 1, 20)],
          //disabledDays: [6, 7],
          bookingButtonColor: color,
          // After-closing slots: dark orange (distinct from red booked
          // and green available) but tappable for the owner.
          warningSlotColor: const Color(0xFFEF6C00),
          warningSlotText: 'After closing',
        ),
      ),
    );
  }
}
