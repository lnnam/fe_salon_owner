import 'package:flutter/material.dart';
import 'package:salonapp/services/helper.dart';
import 'package:salonapp/constants.dart';
import 'package:provider/provider.dart';
import 'package:salonapp/provider/setting.provider.dart';
import 'package:salonapp/api/api_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  _SettingPageState createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  late TextEditingController _numStaffController;
  late TextEditingController _bookingLeadTimeController;
  late TextEditingController _hoursOffController;
  late TextEditingController _bookingInforController;
  bool _bookingInforEnabled = false;
  bool _autoBooking = true;
  bool _openSunday = false;
  bool _autoconfirm = false;
  bool _aicheck = false;
  bool _isLoading = true;
  final List<DateTime> _selectedDaysOff = [];

  @override
  void initState() {
    super.initState();
    _numStaffController = TextEditingController(text: '4');
    _bookingLeadTimeController = TextEditingController(text: '0');
    _hoursOffController = TextEditingController(text: '18,19,20,');
    _bookingInforController = TextEditingController(text: '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Load booking settings from provider
      _loadSettingsFromProvider();
    });
  }

  Future<void> _loadSettingsFromProvider() async {
    final settingProvider =
        Provider.of<SettingProvider>(context, listen: false);

    if (settingProvider.bookingSettings != null) {
      final settings = settingProvider.bookingSettings!;
      print('[SettingPage] Loading settings from provider: $settings');
      _applySettings(settings);
    } else {
      // Provider is empty after page reload, load from SharedPreferences
      print('[SettingPage] Provider is empty, loading from SharedPreferences');
      await _loadSettingsFromStorage();
    }

    await _loadSettingsFromServer(settingProvider);
  }

  Future<void> _loadSettingsFromServer(SettingProvider settingProvider) async {
    try {
      final currentUser = await getCurrentUser();
      final settings = await apiManager.fetchAppSettings(currentUser.token);
      if (!mounted) return;
      if (settings == null) {
        _showLoadError(
            'Could not load booking settings. Showing cached values.');
        return;
      }
      if (!settings.containsKey('booking_infor')) {
        _showLoadError(
            'The server did not return the booking message. Showing cached values.');
        return;
      }

      final bookingSettings = {
        'pkey': settings['pkey'] ?? '',
        'num_staff_for_autobooking': settings['num_staff_for_autobooking'] ?? 4,
        'onoff': settings['onoff'] ?? 'true',
        'sundayoff': settings['sundayoff'] ?? 'false',
        'autoconfirm': settings['autoconfirm'] ?? 'false',
        'aicheck': settings['ai_check'] ?? settings['aicheck'] ?? 'no',
        'listoffday': settings['listoffday'] ?? '',
        'listhouroff': settings['listhouroff'] ?? '',
        'booking_lead_time': settings['booking_lead_time'] ?? 0,
        'booking_infor': settings['booking_infor'] ?? '',
        'booking_infor_enabled': settings['booking_infor_enabled'] ?? 0,
      };

      settingProvider.updateBookingSettings(bookingSettings);
      _applySettings(bookingSettings);
      print('[SettingPage] Refreshed booking settings from server');
    } catch (e) {
      print('[SettingPage] Error refreshing booking settings from server: $e');
      if (mounted) {
        _showLoadError(
            'Could not load booking settings. Showing cached values.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showLoadError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _applySettings(Map<String, dynamic> settings) {
    if (!mounted) return;

    setState(() {
      // Load numeric value - ensure it's converted to string for TextField
      if (settings['num_staff_for_autobooking'] != null) {
        final value = settings['num_staff_for_autobooking'];
        _numStaffController.text = value.toString();
      }

      if (settings['booking_lead_time'] != null) {
        _bookingLeadTimeController.text =
            settings['booking_lead_time'].toString();
      }

      // Load boolean values - database stores as strings 'true'/'false'
      _autoBooking = _parseBooleanString(settings['onoff']);
      _openSunday = _parseBooleanString(settings['sundayoff']);
      _autoconfirm = _parseBooleanString(settings['autoconfirm']);
      _aicheck = _parseBooleanString(settings['aicheck']);
      print(
          '[SettingPage] Parsed booleans - onoff: ${settings['onoff']} -> $_autoBooking, sundayoff: ${settings['sundayoff']} -> $_openSunday, autoconfirm: ${settings['autoconfirm']} -> $_autoconfirm');

      // Load hours off - ensure it's a string
      if (settings['listhouroff'] != null) {
        final hoursValue = settings['listhouroff'];
        _hoursOffController.text = hoursValue.toString();
      }

      // Load booking message + on/off toggle (banner on the customer
      // booking page). Toggle defaults to OFF when the setting is absent.
      _bookingInforController.text =
          settings['booking_infor']?.toString() ?? '';
      _bookingInforEnabled = _parseEnabled(settings['booking_infor_enabled']);

      // Load days off
      _selectedDaysOff.clear();
      final dateFormat = RegExp(r'(\d{4})-(\d{2})-(\d{2})');
      final matches =
          dateFormat.allMatches(settings['listoffday']?.toString() ?? '');
      for (var match in matches) {
        final year = int.parse(match.group(1)!);
        final month = int.parse(match.group(2)!);
        final day = int.parse(match.group(3)!);
        _selectedDaysOff.add(DateTime(year, month, day));
      }
      _selectedDaysOff.sort();
    });
  }

  Future<void> _loadSettingsFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bookingSettingsJson = prefs.getString('bookingSettings');

      if (bookingSettingsJson != null) {
        if (!mounted) return;
        final bookingSettings =
            jsonDecode(bookingSettingsJson) as Map<String, dynamic>;
        print(
            '[SettingPage] Loaded booking settings from SharedPreferences: $bookingSettings');

        // Also update the provider so it has the data
        final settingProvider =
            Provider.of<SettingProvider>(context, listen: false);
        settingProvider.updateBookingSettings(bookingSettings);

        _applySettings(bookingSettings);
      } else {
        if (!mounted) return;
        print('[SettingPage] No settings in SharedPreferences, using defaults');
        _setDefaultValues();
      }
    } catch (e) {
      print('[SettingPage] Error loading from storage: $e');
      if (mounted) _setDefaultValues();
    }
  }

  /// Parse boolean string values from database
  /// Database stores: 'true' or 'false' (lowercase strings)
  bool _parseBooleanString(dynamic value) {
    if (value == null) return false;

    if (value is bool) return value;
    if (value is int) return value == 1;

    if (value is String) {
      final lowerValue = value.toLowerCase().trim();
      // Handle database string values
      return lowerValue == 'true' ||
          lowerValue == '1' ||
          lowerValue == 'on' ||
          lowerValue == 'yes';
    }

    return false;
  }

  /// Parse on/off values from the database: 1/0, '1'/'0', true/false,
  /// 'true'/'false', 'yes'/'no'. Absent or anything else means OFF.
  bool _parseEnabled(dynamic value) {
    if (value == null) return false;

    if (value is bool) return value;
    if (value is num) return value != 0;

    if (value is String) {
      final lowerValue = value.toLowerCase().trim();
      return lowerValue == '1' ||
          lowerValue == 'true' ||
          lowerValue == 'yes' ||
          lowerValue == 'on';
    }

    return false;
  }

  void _setDefaultValues() {
    setState(() {
      _numStaffController.text = '1';
      _bookingLeadTimeController.text = '0';
      _hoursOffController.text = '';
      _bookingInforController.text = '';
      _bookingInforEnabled = false;
      _autoBooking = true;
      _openSunday = false;
      _autoconfirm = false;

      _selectedDaysOff.clear();
      const defaultDaysStr = '';
      final dateFormat = RegExp(r'(\d{4})-(\d{2})-(\d{2})');
      final matches = dateFormat.allMatches(defaultDaysStr);
      for (var match in matches) {
        final year = int.parse(match.group(1)!);
        final month = int.parse(match.group(2)!);
        final day = int.parse(match.group(3)!);
        _selectedDaysOff.add(DateTime(year, month, day));
      }
    });
  }

  @override
  void dispose() {
    _numStaffController.dispose();
    _bookingLeadTimeController.dispose();
    _hoursOffController.dispose();
    _bookingInforController.dispose();
    super.dispose();
  }

  void _saveSettings() async {
    try {
      // Get setting provider first
      final settingProvider =
          Provider.of<SettingProvider>(context, listen: false);

      // Get the pkey value - it should be preserved from the initial load
      String pkeyValue = '';
      if (settingProvider.bookingSettings != null) {
        // pkey is stored with key 'pkey'
        pkeyValue = settingProvider.bookingSettings!['pkey']?.toString() ?? '';
      }

      // Validate num staff input
      final staffText = _numStaffController.text.trim();
      if (staffText.isEmpty) {
        showAlertDialog(
            context, 'Error', 'NUM STAFF FOR AUTO BOOKING cannot be empty');
        return;
      }

      // Collect all settings data
      final numStaff = int.parse(staffText);

      // Convert selected days to string format (YYYY-MM-DD,YYYY-MM-DD,...)
      final daysOffString = _selectedDaysOff
          .map((date) =>
              '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}')
          .join(',');

      // Get hours off string
      final hoursOff = _hoursOffController.text;

      // Build settings object for API - ALL fields as strings to match backend format
      final settingsData = {
        'pkey': pkeyValue,
        'num_staff_for_autobooking':
            numStaff.toString(), // Convert to string for API
        'onoff': _autoBooking ? 'true' : 'false',
        'sundayoff': _openSunday ? 'true' : 'false',
        'autoconfirm': _autoconfirm ? 'true' : 'false',
        'aicheck': _aicheck ? 'yes' : 'no',
        'booking_lead_time': _bookingLeadTimeController.text.trim(),
        'listoffday': daysOffString,
        'listhouroff': hoursOff,
        'booking_infor': _bookingInforController.text.trim(),
        'booking_infor_enabled': _bookingInforEnabled ? '1' : '0',
      };

      print('[SettingPage] Settings Data to save: $settingsData');

      // Update provider (local storage) - use database field names for consistency
      final bookingSettingsToStore = {
        'pkey': pkeyValue,
        'num_staff_for_autobooking':
            numStaff, // Keep as int - provider will convert to string when saving
        'onoff': _autoBooking ? 'true' : 'false',
        'sundayoff': _openSunday ? 'true' : 'false',
        'autoconfirm': _autoconfirm ? 'true' : 'false',
        'aicheck': _aicheck ? 'yes' : 'no',
        'booking_lead_time': _bookingLeadTimeController.text.trim(),
        'listoffday': daysOffString,
        'listhouroff': hoursOff,
        'booking_infor': _bookingInforController.text.trim(),
        'booking_infor_enabled': _bookingInforEnabled ? 1 : 0,
      };
      settingProvider.updateBookingSettings(bookingSettingsToStore);

      // Call API to save settings to backend
      print('[SettingPage] Calling API to save settings...');
      final result = await apiManager.saveBookingSetting(settingsData);
      if (result) {
        showAlertDialog(
          context,
          'Success',
          'Settings saved successfully',
        );
      } else {
        showAlertDialog(
          context,
          'Error',
          'Failed to save settings to backend',
        );
      }
    } catch (e, stackTrace) {
      print('[SettingPage] Error saving settings: $e');
      print('[SettingPage] Stack trace: $stackTrace');
      showAlertDialog(
        context,
        'Error',
        'Failed to save settings: $e',
      );
    }
  }

  void _showDaysOffPicker() async {
    final now = DateTime.now();
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 1),
    );

    if (pickedDate != null) {
      setState(() {
        // Check if date is already selected
        final isExists = _selectedDaysOff.any(
          (date) =>
              date.year == pickedDate.year &&
              date.month == pickedDate.month &&
              date.day == pickedDate.day,
        );

        if (!isExists) {
          _selectedDaysOff.add(pickedDate);
          // Sort the list
          _selectedDaysOff.sort();
        } else {
          // Show a message that this date is already selected
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This date is already selected'),
              duration: Duration(seconds: 1),
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      title: const Text('System'),
      elevation: 0,
      backgroundColor: const Color(COLOR_PRIMARY),
    );
    if (_isLoading) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // NUM STAFF FOR AUTO BOOKING
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'NUM STAFF FOR AUTO BOOKING',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _numStaffController,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.grey[300],
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // BOOKING LEAD TIME
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'BOOKING LEAD TIME (MIN)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _bookingLeadTimeController,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.grey[300],
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ON / OFF TOGGLE
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'ON / OFF',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Switch(
                      value: _autoBooking,
                      onChanged: (value) {
                        setState(() {
                          _autoBooking = value;
                        });
                      },
                      thumbColor:
                          MaterialStateProperty.all(const Color(COLOR_PRIMARY)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // SUNDAY OFF
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'SUNDAY OFF',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Switch(
                      value: _openSunday,
                      onChanged: (value) {
                        setState(() {
                          _openSunday = value;
                        });
                      },
                      thumbColor:
                          MaterialStateProperty.all(const Color(COLOR_PRIMARY)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'AI Check',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Switch(
                      value: _aicheck,
                      onChanged: (value) {
                        setState(() {
                          _aicheck = value;
                        });
                      },
                      thumbColor:
                          MaterialStateProperty.all(const Color(COLOR_PRIMARY)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // AI CONFIRM
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Auto Confirm',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Switch(
                      value: _autoconfirm,
                      onChanged: (value) {
                        setState(() {
                          _autoconfirm = value;
                        });
                      },
                      thumbColor:
                          MaterialStateProperty.all(const Color(COLOR_PRIMARY)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // DAYS OFF
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DAYS off',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _showDaysOffPicker,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(COLOR_PRIMARY),
                      ),
                      child: const Text(
                        'Select Days Off',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_selectedDaysOff.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _selectedDaysOff
                            .map((date) => Chip(
                                  label: Text(
                                    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                                  ),
                                  onDeleted: () {
                                    setState(() {
                                      _selectedDaysOff.remove(date);
                                    });
                                  },
                                  deleteIcon: const Icon(Icons.close, size: 18),
                                ))
                            .toList(),
                      )
                    else
                      Text(
                        'No days selected',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // HOURS OFF
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hours off',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _hoursOffController,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText:
                            'Hour numbers separated by comma (e.g., 18,19,20,)',
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // BOOKING MESSAGE (banner on the customer booking page)
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'BOOKING MESSAGE',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Switch(
                          value: _bookingInforEnabled,
                          onChanged: (value) {
                            setState(() {
                              _bookingInforEnabled = value;
                            });
                          },
                          thumbColor: MaterialStateProperty.all(
                              const Color(COLOR_PRIMARY)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Shown at the top of the customer booking page when switched on. Leave empty for no message.',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bookingInforController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText:
                            'e.g. We only take bookings by phone today, please call 07712 088607',
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // SAVE BUTTON
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saveSettings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(COLOR_PRIMARY),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'Save Settings',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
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
  }
}
