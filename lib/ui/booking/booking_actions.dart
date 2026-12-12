import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:salonapp/api/api_manager.dart';
import 'package:salonapp/api/http/http.dart' show ServerException;
import 'package:salonapp/services/helper.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:salonapp/provider/booking.provider.dart';
import 'home.dart';

Future<void> saveBooking(
  BuildContext context,
  int bookingKey,
  void Function(bool) setLoading, // <-- Accepts a bool
  String customerKey,
  String serviceKey,
  String staffKey,
  String bookingDate,
  String bookingTime,
  String note,
  String customerName,
  String customerEmail,
  String customerPhone,
  String staffName,
  String serviceName, {
  int numBooking = 1,
}) async {
  setLoading(true);

  // debug data omitted in production

  // The server refuses a save with 409 + a specific reason (e.g. fully
  // booked). Show that reason instead of a generic "contact support".
  dynamic result;
  try {
    result = await apiManager.SaveBooking(
      bookingKey,
      customerKey,
      serviceKey,
      staffKey,
      bookingDate,
      bookingTime,
      note,
      customerName,
      customerEmail,
      customerPhone,
      staffName,
      serviceName,
      numBooking: numBooking,
    );
  } on ServerException catch (e) {
    setLoading(false);
    if (!context.mounted) return;
    showAlertDialog(
      context,
      'Error : '.tr(),
      e.message,
    );
    return;
  } catch (_) {
    setLoading(false);
    if (!context.mounted) return;
    showAlertDialog(
      context,
      'Error : '.tr(),
      'Booking not saved. Contact support!'.tr(),
    );
    return;
  }

  setLoading(false);

  if (!context.mounted) return;

  if (result != null) {
    // Owner override: the server saves the booking even when the slot
    // is over the cap or past closing, and reports the situation as a
    // warning in the success response. Show that warning (and that the
    // booking WAS saved) instead of the plain Confirmed dialog.
    String? warningText;
    if (result is Map && result['warning'] != null) {
      final serverMessage = result['warning_message']?.toString().trim();
      if (serverMessage != null && serverMessage.isNotEmpty) {
        warningText = serverMessage;
      } else if (result['warning'] == 'fully_booked') {
        warningText =
            'This time is fully booked — all staff are busy at this time';
      } else if (result['warning'] == 'staff_busy') {
        warningText = staffName.isNotEmpty
            ? '$staffName is already booked at this time'
            : 'This staff member is already booked at this time';
      } else if (result['warning'] == 'past_closing') {
        warningText = 'This booking is after closing time';
      } else {
        warningText = 'This booking overlaps other bookings at this time';
      }
      if (!warningText.endsWith('.')) warningText = '$warningText.';
      warningText = '$warningText The booking has been saved.';
    }

    if (warningText != null) {
      safeShowDialog(
        context,
        (context) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: Colors.white,
          title: Container(
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.amber.shade800,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  'Saved with warning',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ],
            ),
          ),
          content: Text(warningText!),
          actions: [
            Center(
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  safePush(context, const BookingHomeScreen());
                },
                icon: const Icon(Icons.check),
                label: const Text('Done'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade800,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
      setLoading(false);
      return;
    }

    safeShowDialog(
      context,
      (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        title: Container(
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(
                Icons.check_circle,
                color: Colors.green.shade600,
                size: 48,
              ),
              const SizedBox(height: 12),
              const Text(
                'Confirmed',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
            ],
          ),
        ),
        actions: [
          Center(
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                safePush(context, const BookingHomeScreen());
              },
              icon: const Icon(Icons.check),
              label: const Text('Done'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade600,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    setLoading(false);
  } else {
    showAlertDialog(
      context,
      'Error : '.tr(),
      'Booking not saved. Contact support!'.tr(),
    );
  }
}

Future<void> deleteBookingAction(
  BuildContext context,
  bool isLoading,
  Function(bool) setLoading,
  dynamic booking, {
  String? currentView,
}) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cancel Booking'),
      content: const Text('Are you sure you want to cancel this booking?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('No'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Yes', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  if (!context.mounted) return;

  if (confirm == true) {
    setLoading(true);

    bool success = true;
    if (booking != null) {
      success = await apiManager.deleteBooking(booking.pkey);
    }

    setLoading(false);
    if (!context.mounted) return;

    if (success) {
      Navigator.of(context).pop();
      // Reload the booking list after successful deletion
      if (!context.mounted) return;
      final bookingProvider =
          Provider.of<BookingProvider>(context, listen: false);
      if (currentView != null) {
        bookingProvider.loadBookingsWithOption(currentView);
      }
    } else {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Error'),
          content: const Text('Failed to cancel booking. Please try again.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }
}
