import 'package:flutter/material.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:salonapp/constants.dart';
import 'package:salonapp/config/app_config.dart';
import 'package:salonapp/api/api_manager.dart';
import 'package:salonapp/model/booking.dart';
import 'package:salonapp/provider/booking.provider.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/ui/common/app_drawer.dart';
import 'package:salonapp/ui/booking/staff.dart';
import 'summary.dart';

class BookingHomeScreen extends StatefulWidget {
  final String? initialView;

  const BookingHomeScreen({super.key, this.initialView});

  @override
  State<BookingHomeScreen> createState() => _BookingHomeScreenState();
}

class _BookingHomeScreenState extends State<BookingHomeScreen> {
  int _selectedNavIndex = 0;
  bool _isLogView = false;

  int _todayCount = 0;
  int _weekCount = 0;
  int _monthCount = 0;
  int _logCount = 0;
  int _pendingCount = 0;
  int _dateCount = 0;
  Map<String, int> _availabilityCounts = {};
  bool _isAvailabilityLoading = false;
  bool _hasAvailabilityLoaded = false;
  bool _hasAvailabilityError = false;
  int _availabilityRequestId = 0;

  StreamSubscription<List<Booking>>? _bookingSub;

  static const _primaryColor = Color(COLOR_PRIMARY);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bookingProvider =
          Provider.of<BookingProvider>(context, listen: false);

      bookingProvider.resetBooking();

      _bookingSub ??= bookingProvider.bookingStream.listen((list) {
        if (!mounted) return;
        final opt = bookingProvider.currentViewOption;
        if (opt == null) return;
        final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

        void maybeUpdateCount(int oldValue, void Function() update) {
          if (oldValue != list.length && mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(update);
            });
          }
        }

        switch (opt) {
          case 'thismonth':
            maybeUpdateCount(_monthCount, () => _monthCount = list.length);
            break;
          case 'datecount':
            maybeUpdateCount(_dateCount, () => _dateCount = list.length);
            break;
          case 'thisweek':
            maybeUpdateCount(_weekCount, () => _weekCount = list.length);
            break;
          case 'new':
            maybeUpdateCount(_logCount, () => _logCount = list.length);
            break;
          case 'pending':
            maybeUpdateCount(_pendingCount, () => _pendingCount = list.length);
            break;
          default:
            if (opt == todayStr) {
              maybeUpdateCount(_todayCount, () => _todayCount = list.length);
            }
        }
      });

      switch (widget.initialView) {
        case 'pending':
          _selectedNavIndex = 4;
          _loadPendingBookings(bookingProvider);
          break;
        case 'today':
          _selectedNavIndex = 1;
          _loadTodayBookings(bookingProvider);
          break;
        case 'log':
          _selectedNavIndex = 3;
          _loadLogBookings(bookingProvider);
          break;
        case 'week':
          _selectedNavIndex = 2;
          _loadWeekBookings(bookingProvider);
          break;
        default:
          _selectedNavIndex = 0;
          _loadTodayBookings(bookingProvider);
      }
    });
  }

  @override
  void dispose() {
    _bookingSub?.cancel();
    super.dispose();
  }

  /// Get background color based on age
  Color _getAgeGroupColor(String birthdayStr) {
    if (birthdayStr.isEmpty) return Colors.white;
    try {
      final parts = birthdayStr.split('-');
      if (parts.length != 3) return Colors.white;

      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final day = int.parse(parts[2]);

      final birthday = DateTime(year, month, day);
      final today = DateTime.now();
      int age = today.year - birthday.year;

      // Adjust if birthday hasn't occurred this year
      if (today.month < month || (today.month == month && today.day < day)) {
        age--;
      }

      // age > 50: dark purple
      if (age > 50) return Colors.deepPurple[200]!;

      // age between 15 and 25: blue
      if (age >= 15 && age <= 25) return Colors.blue[100]!;

      // age < 15: pink
      if (age < 15) return Colors.pink[100]!;

      // else (age 25-50): white
      return Colors.white;
    } catch (e) {
      return Colors.white;
    }
  }

  /// Check if a birthday date is this week
  bool _isBirthdayThisWeek(String birthdayStr) {
    if (birthdayStr.isEmpty) return false;
    try {
      // Parse birthday (assuming format YYYY-MM-DD)
      final parts = birthdayStr.split('-');
      if (parts.length != 3) return false;

      final month = int.parse(parts[1]);
      final day = int.parse(parts[2]);

      // Create a birthday for this year
      final now = DateTime.now();
      final birthdayThisYear = DateTime(now.year, month, day);

      // Get the start of this week (Monday)
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      final weekEnd = weekStart.add(const Duration(days: 6));

      return birthdayThisYear
              .isAfter(weekStart.subtract(const Duration(days: 1))) &&
          birthdayThisYear.isBefore(weekEnd.add(const Duration(days: 1)));
    } catch (e) {
      return false;
    }
  }

  /// Booking card
  Widget _buildBookingCard(Booking booking, Color color) {
    final isPastLocal = isBookingInPast(booking);
    final bookingProvider =
        Provider.of<BookingProvider>(context, listen: false);
    final isLogView = bookingProvider.currentViewOption == 'new';
    final isBirthdayThisWeek = _isBirthdayThisWeek(booking.customerbirthday);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 16.0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: [
          BoxShadow(
            color: isPastLocal
                ? Colors.grey.withOpacity(0.2)
                : color.withOpacity(0.2),
            spreadRadius: 1,
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.0),
          side: BorderSide(
            color: isPastLocal ? Colors.grey[300]! : color.withOpacity(0.3),
            width: 1,
          ),
        ),
        color: isPastLocal ? Colors.grey[100] : Colors.white,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final bookingProvider =
                Provider.of<BookingProvider>(context, listen: false);

            // Check if current view is 'pending'
            if (bookingProvider.currentViewOption == 'pending') {
              // Load bookings with the pending booking's date
              setState(() => _isLogView = false);
              bookingProvider.setCurrentViewOption(booking.bookingdate);
              _loadAvailability(DateTime.parse(booking.bookingdate));
              bookingProvider.loadBookingsWithDate(booking.bookingdate);
              // Listen for the next event and update _dateCount
              bookingProvider.bookingStream.first.then((list) {
                if (mounted) {
                  setState(() {
                    _dateCount = list.length;
                  });
                }
              });
              return;
            }
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (context) => WillPopScope(
                onWillPop: () async => false,
                child: const Dialog(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                    ),
                  ),
                ),
              ),
            );

            // Navigate after showing loading dialog
            Future.delayed(Duration.zero, () {
              Navigator.of(context).pop(); // Close loading dialog
              safePush(context, SummaryPage(booking: booking));
            });
          },
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isPastLocal ? Colors.grey[400] : color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.access_time,
                              color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            isLogView
                                ? _formatSchedule(booking.bookingtime)
                                : formatBookingTime(booking.bookingstart),
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    if (booking.status.isNotEmpty)
                      Text(
                        booking.status,
                        style: TextStyle(
                          color: _statusColor(booking.status, color),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _infoRow(
                    icon: Icons.person,
                    text: booking.customername,
                    color: color,
                    muted: isPastLocal,
                    badgeCount: int.tryParse(booking.numbooked),
                    boxed: true,
                    backgroundColor:
                        _getAgeGroupColor(booking.customerbirthday)),
                const SizedBox(height: 4),
                if (isBirthdayThisWeek)
                  _infoRow(
                      icon: Icons.cake,
                      text: 'Birthday: ${booking.customerbirthday}',
                      color: Colors.pink,
                      muted: isPastLocal,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        color: Colors.pink,
                        fontWeight: FontWeight.bold,
                      )),
                if (isBirthdayThisWeek) const SizedBox(height: 4),
                _infoRow(
                    icon: Icons.spa,
                    text: booking.servicename,
                    color: color,
                    muted: isPastLocal),
                const SizedBox(height: 4),
                _infoRow(
                    icon: Icons.person_outline,
                    text:
                        'Staff: ${booking.staffname}${booking.note.isNotEmpty ? ' | Note: ${booking.note}' : ''}',
                    color: color,
                    muted: isPastLocal),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _infoRow(
                          icon: Icons.schedule,
                          text:
                              'Created on: ${_formatSchedule(booking.created_datetime)}',
                          color: color,
                          muted: isPastLocal,
                          textStyle: const TextStyle(fontSize: 12)),
                    ),
                    if (booking.createdby?.toLowerCase() != 'salon')
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.blue[600],
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.language,
                            color: Colors.white, size: 12),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String text,
    required Color color,
    bool muted = false,
    TextStyle? textStyle,
    int? badgeCount,
    bool boxed = false,
    Color? backgroundColor,
  }) {
    final showBadge =
        (badgeCount != null && badgeCount > 1 && badgeCount < 100);
    final baseTextStyle = textStyle ??
        TextStyle(
            color: muted ? Colors.grey[600] : Colors.black54, fontSize: 14);

    return Row(children: [
      Icon(icon,
          color: muted ? Colors.grey[500] : color.withOpacity(0.7), size: 16),
      const SizedBox(width: 4),
      if (boxed)
        Flexible(
          fit: FlexFit.loose,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: backgroundColor ??
                  (muted ? Colors.grey[200] : Colors.grey[100]),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: muted ? Colors.grey[300]! : color.withOpacity(0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: baseTextStyle,
                ),
                if (showBadge) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 2,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    constraints:
                        const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      badgeCount.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        )
      else
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                fit: FlexFit.tight,
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: baseTextStyle,
                ),
              ),
              if (showBadge) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  constraints:
                      const BoxConstraints(minWidth: 16, minHeight: 16),
                  child: Text(
                    badgeCount.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
    ]);
  }

  String _formatSchedule(DateTime dateTime) =>
      DateFormat('EEEE, dd MMM yyyy HH:mm').format(dateTime);

  Color _statusColor(String status, Color defaultColor) {
    final s = status.toLowerCase();
    if (s.contains('pending') || s.contains('wait')) {
      return Colors.orange.shade700;
    }
    if (s.contains('confirm') ||
        s.contains('booked') ||
        s.contains('confirmed')) {
      return Colors.green.shade600;
    }
    if (s.contains('cancel') || s.contains('void')) return Colors.red.shade600;
    if (s.contains('done') || s.contains('completed')) {
      return Colors.blueGrey.shade600;
    }
    return defaultColor;
  }

  String _formatDate(DateTime dateTime) =>
      DateFormat('EEEE, d MMMM yyyy').format(dateTime);

  List<String> _getAvailabilitySlots() {
    final slots = <String>[];
    var time = DateTime(2020, 1, 1, 9);
    final end = DateTime(2020, 1, 1, 19);
    while (time.isBefore(end)) {
      slots.add(DateFormat('HH:mm').format(time));
      time = time.add(const Duration(minutes: 15));
    }
    return slots;
  }

  Future<void> _loadAvailability(DateTime date) async {
    final requestId = ++_availabilityRequestId;
    final dateString = DateFormat('yyyy-MM-dd').format(date);
    setState(() {
      _availabilityCounts = {};
      _isAvailabilityLoading = true;
      _hasAvailabilityLoaded = false;
      _hasAvailabilityError = false;
    });

    try {
      final url =
          '${AppConfig.api_url}/api/booking/getavailability/owner?date=$dateString';
      final response = await apiManager.fetchFromServer(url);
      if (response is! Map || response['slots'] is! List) {
        throw const FormatException('Invalid availability response');
      }

      final counts = <String, int>{};
      for (final slot in response['slots'] as List) {
        if (slot is! Map ||
            slot['slot_time'] == null ||
            slot['count'] == null) {
          continue;
        }
        final time = slot['slot_time'].toString();
        final count = int.tryParse(slot['count'].toString());
        if (time.length >= 5 && count != null) {
          counts[time.substring(0, 5)] = count;
        }
      }

      if (!mounted || requestId != _availabilityRequestId) return;
      setState(() {
        _availabilityCounts = counts;
        _hasAvailabilityLoaded = true;
      });
    } catch (error) {
      debugPrint('[BookingHomeScreen] Error loading availability: $error');
      if (mounted && requestId == _availabilityRequestId) {
        setState(() {
          _hasAvailabilityError = true;
        });
      }
    } finally {
      if (mounted && requestId == _availabilityRequestId) {
        setState(() {
          _isAvailabilityLoading = false;
        });
      }
    }
  }

  bool _isAvailabilitySlotInPast(String date, String time) {
    final dateParts = date.split('-').map(int.parse).toList();
    final timeParts = time.split(':').map(int.parse).toList();
    final slotDateTime = DateTime(
      dateParts[0],
      dateParts[1],
      dateParts[2],
      timeParts[0],
      timeParts[1],
    );
    return slotDateTime.isBefore(DateTime.now());
  }

  Widget _buildAvailabilityOverview(
      String date, BookingProvider bookingProvider) {
    final slots = _getAvailabilitySlots();
    final availableCount = slots
        .where((slot) =>
            !_isAvailabilitySlotInPast(date, slot) &&
            _availabilityCounts.containsKey(slot) &&
            _availabilityCounts[slot] == 0)
        .length;
    final bookedCount = slots
        .where((slot) =>
            !_isAvailabilitySlotInPast(date, slot) &&
            _availabilityCounts.containsKey(slot) &&
            (_availabilityCounts[slot] ?? 0) > 0)
        .length;
    final columnCount = MediaQuery.sizeOf(context).width < 600 ? 6 : 12;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _showDatePickerForFind(
                    bookingProvider,
                    initialDate: DateTime.parse(date),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Time availability',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                DateFormat('EEEE, d MMM yyyy')
                                    .format(DateTime.parse(date)),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.calendar_month_outlined,
                          color: Colors.teal.shade700,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh availability',
                onPressed: _isAvailabilityLoading
                    ? null
                    : () => _loadAvailability(DateTime.parse(date)),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _availabilityLegend(Colors.teal.shade700, 'Available',
                  _hasAvailabilityLoaded ? availableCount : null),
              _availabilityLegend(Colors.red.shade700, 'Has bookings',
                  _hasAvailabilityLoaded ? bookedCount : null),
              _availabilityLegend(Colors.grey.shade600, 'Past', null),
            ],
          ),
          const SizedBox(height: 12),
          if (_isAvailabilityLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_hasAvailabilityError || !_hasAvailabilityLoaded)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Availability could not be loaded. Tap refresh to try again.',
                  style: TextStyle(color: Colors.grey.shade700),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columnCount,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 3.2,
              ),
              itemCount: slots.length,
              itemBuilder: (context, index) {
                final time = slots[index];
                final count = _availabilityCounts[time];
                final isPast = _isAvailabilitySlotInPast(date, time);
                final canBook = !isPast && count == 0;
                final Color color;
                final Color background;

                if (isPast) {
                  color = Colors.grey.shade600;
                  background = Colors.grey.shade100;
                } else if (count == null) {
                  color = Colors.blueGrey.shade600;
                  background = Colors.blueGrey.shade50;
                } else if (count > 0) {
                  color = Colors.red.shade700;
                  background = Colors.red.shade50;
                } else {
                  color = Colors.teal.shade700;
                  background = Colors.teal.shade50;
                }

                final slotLabel = canBook
                    ? 'Tap to book'
                    : isPast
                        ? 'Past'
                        : count == null
                            ? 'Availability unknown'
                            : 'Has bookings';
                return Tooltip(
                  message: count == null
                      ? '$slotLabel at $time'
                      : '$slotLabel at $time ($count bookings)',
                  child: Material(
                    color: background,
                    borderRadius: BorderRadius.circular(7),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(7),
                      onTap: canBook
                          ? () => _startBookingFromAvailability(date, time)
                          : null,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 2, vertical: 4),
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: color.withValues(alpha: 0.25)),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                time,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isPast ? color : Colors.black87,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (count != null && count > 0)
                            Positioned(
                              top: -4,
                              right: -3,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 18,
                                  minHeight: 18,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade600,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  count > 99 ? '99+' : '$count',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  void _startBookingFromAvailability(String date, String time) {
    final bookingStart = DateTime.parse('${date}T$time:00');
    final bookingEnd = bookingStart.add(const Duration(minutes: 15));
    final bookingProvider =
        Provider.of<BookingProvider>(context, listen: false);

    bookingProvider.resetBooking();
    bookingProvider.setSchedule({
      'bookingStart': bookingStart.toIso8601String(),
      'bookingEnd': bookingEnd.toIso8601String(),
    });
    bookingProvider.setEditMode(false);
    safePush(context, const StaffPage());
  }

  Widget _availabilityLegend(Color color, String label, int? count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          count == null ? label : '$label $count',
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }

  bool isBookingInPast(Booking booking) {
    final date = DateTime.parse(booking.bookingdate);
    final bookingDateTime = DateTime(
      date.year,
      date.month,
      date.day,
      booking.bookingtime.hour,
      booking.bookingtime.minute,
    );
    return bookingDateTime.isBefore(DateTime.now());
  }

  static Map<DateTime, List<Booking>> _groupBookingsByDate(
      List<Booking> bookings) {
    final Map<DateTime, List<Booking>> grouped = {};
    for (final b in bookings) {
      final date = DateTime.parse(b.bookingdate);
      final normalized = DateTime(date.year, date.month, date.day);
      grouped.putIfAbsent(normalized, () => []).add(b);
    }
    return grouped;
  }

  Widget _buildDateHeader(DateTime date, Color color) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16.0, bottom: 8.0),
      padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 20.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.15), color.withOpacity(0.05)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        border: Border(left: BorderSide(color: color, width: 4.0)),
      ),
      child: Row(children: [
        Icon(Icons.calendar_today, color: color, size: 20),
        const SizedBox(width: 8),
        Text(
          _formatDate(date),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
            letterSpacing: 0.5,
          ),
        ),
      ]),
    );
  }

  void _handleBottomNavTap(int index) {
    setState(() => _selectedNavIndex = index);
    final bookingProvider =
        Provider.of<BookingProvider>(context, listen: false);

    switch (index) {
      case 0:
        _showDatePickerForFind(bookingProvider);
        break;
      case 1:
        _loadTodayBookings(bookingProvider);
        break;
      case 2:
        _loadWeekBookings(bookingProvider);
        break;
      case 3:
        _loadLogBookings(bookingProvider);
        break;
      case 4:
        _loadPendingBookings(bookingProvider);
        break;
    }
  }

  Future<void> _showDatePickerForFind(
    BookingProvider bookingProvider, {
    DateTime? initialDate,
  }) async {
    DateTime selectedDate = initialDate ?? DateTime.now();

    await showDialog(
      context: context,
      builder: (context) => Dialog(
        child: StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(
                  height: 300,
                  child: CalendarDatePicker(
                    initialDate: selectedDate,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                    onDateChanged: (date) {
                      selectedDate = date;
                      // Auto-confirm on date selection
                      Navigator.pop(context);
                      _loadSelectedDate(bookingProvider, date);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _loadSelectedDate(BookingProvider bookingProvider, DateTime date) {
    final formattedDate = DateFormat('yyyy-MM-dd').format(date);
    setState(() => _isLogView = false);
    bookingProvider.setCurrentViewOption(formattedDate);
    _loadAvailability(date);

    // Show loading indicator immediately
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                Color(COLOR_PRIMARY),
              ),
            ),
          ),
        ),
      );
    }

    bookingProvider.loadBookingsWithDate(formattedDate);
    bookingProvider.bookingStream.first.then((list) {
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        setState(() {
          _dateCount = list.length;
        });
      }
    });
  }

  void _loadTodayBookings(BookingProvider bookingProvider) {
    final todayDate = DateTime.now();
    final today = DateFormat('yyyy-MM-dd').format(todayDate);
    setState(() => _isLogView = false);
    bookingProvider.setCurrentViewOption(today);
    _loadAvailability(todayDate);
    bookingProvider.loadBookingsWithDate(today);
    // Listen for the next event and update _dateCount
    bookingProvider.bookingStream.first.then((list) {
      if (mounted) {
        setState(() {
          _dateCount = list.length;
        });
      }
    });
  }

  void _loadWeekBookings(BookingProvider bookingProvider) {
    setState(() => _isLogView = false);
    bookingProvider.setCurrentViewOption('thisweek');
    bookingProvider.loadBookingsWithOption('thisweek');
  }

  void _loadLogBookings(BookingProvider bookingProvider) {
    setState(() => _isLogView = true);
    bookingProvider.setCurrentViewOption('new');
    bookingProvider.loadBookingsWithOption('new');
  }

  void _loadPendingBookings(BookingProvider bookingProvider) {
    setState(() => _isLogView = false);
    bookingProvider.setCurrentViewOption('pending');
    bookingProvider.loadBookingsWithOption('pending');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment', style: TextStyle(color: Colors.white)),
        backgroundColor: _primaryColor,
      ),
      drawer: const AppDrawer(section: 'booking'),
      body:
          Consumer<BookingProvider>(builder: (context, bookingProvider, child) {
        return StreamBuilder<List<Booking>>(
          stream: bookingProvider.bookingStream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 64,
                        color: Colors.red.shade300,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Server connection issue',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFC62828),
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: () {
                          final bookingProvider = Provider.of<BookingProvider>(
                              context,
                              listen: false);
                          final currentOption =
                              bookingProvider.currentViewOption;
                          if (currentOption != null) {
                            if (RegExp(r'^\d{4}-\d{2}-\d{2}$')
                                .hasMatch(currentOption)) {
                              bookingProvider
                                  .loadBookingsWithDate(currentOption);
                            } else {
                              bookingProvider
                                  .loadBookingsWithOption(currentOption);
                            }
                          } else {
                            bookingProvider.manualRefresh();
                          }
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final bookings = snapshot.data ?? [];
            final currentOption = bookingProvider.currentViewOption;
            final isDateView = currentOption != null &&
                RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(currentOption);
            if (bookings.isEmpty) {
              final emptyMessage = currentOption == 'pending'
                  ? 'No pending booking'
                  : 'No bookings available.';
              if (isDateView) {
                return Container(
                  color: Colors.grey[50],
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      _buildAvailabilityOverview(
                          currentOption, bookingProvider),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(emptyMessage)),
                      ),
                    ],
                  ),
                );
              }
              return Center(child: Text(emptyMessage));
            }

            if (_isLogView) {
              return Container(
                color: Colors.grey[50],
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  itemCount: bookings.length,
                  itemBuilder: (context, index) =>
                      _buildBookingCard(bookings[index], _primaryColor),
                ),
              );
            }

            final grouped = _groupBookingsByDate(bookings);
            final dates = grouped.keys.toList()..sort((a, b) => a.compareTo(b));

            final List<Widget> items = [];
            if (isDateView) {
              items.add(
                _buildAvailabilityOverview(currentOption, bookingProvider),
              );
            }
            for (final d in dates) {
              items.add(_buildDateHeader(d, _primaryColor));
              for (final b in grouped[d]!) {
                items.add(_buildBookingCard(b, _primaryColor));
              }
            }

            return Container(
              color: Colors.grey[50],
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 16.0),
                itemCount: items.length,
                itemBuilder: (context, index) => items[index],
              ),
            );
          },
        );
      }),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          final bookingProvider =
              Provider.of<BookingProvider>(context, listen: false);
          bookingProvider.setEditMode(false);
          safePush(context, const StaffPage());
        },
        backgroundColor: _primaryColor,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: [
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.search),
                if (_dateCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        _dateCount.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Find',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.calendar_today),
                if (_todayCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        _todayCount.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Today',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.view_week),
                if (_weekCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        _weekCount.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Week',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.assignment),
                if (_logCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        _logCount.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Log',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.hourglass_bottom),
                if (_pendingCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        _pendingCount.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Pending',
          ),
        ],
        currentIndex: _selectedNavIndex,
        onTap: _handleBottomNavTap,
        selectedItemColor: _primaryColor,
        unselectedItemColor: Colors.grey,
        showSelectedLabels: true,
        showUnselectedLabels: true,
      ),
    );
  }
}
