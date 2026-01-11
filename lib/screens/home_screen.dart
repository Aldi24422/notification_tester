import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/notification_service.dart';
import '../main.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  // Notification log
  List<NotificationLog> _notificationLogs = [];

  // Pending notifications
  List<PendingNotificationRequest> _pendingNotifications = [];

  // SharedPreferences key
  static const String _logsKey = 'notification_logs';

  @override
  void initState() {
    super.initState();
    _loadLogs();
    _loadPendingNotifications();
  }

  // Load logs from SharedPreferences
  Future<void> _loadLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final logsJson = prefs.getStringList(_logsKey) ?? [];
    setState(() {
      _notificationLogs = logsJson.map((json) {
        final map = jsonDecode(json) as Map<String, dynamic>;
        return NotificationLog(
          title: map['title'] as String,
          body: map['body'] as String,
          time: DateTime.parse(map['time'] as String),
          isScheduled: map['isScheduled'] as bool,
          scheduledTime: map['scheduledTime'] != null
              ? DateTime.parse(map['scheduledTime'] as String)
              : null,
        );
      }).toList();
    });
  }

  // Save logs to SharedPreferences
  Future<void> _saveLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final logsJson = _notificationLogs.map((log) {
      return jsonEncode({
        'title': log.title,
        'body': log.body,
        'time': log.time.toIso8601String(),
        'isScheduled': log.isScheduled,
        'scheduledTime': log.scheduledTime?.toIso8601String(),
      });
    }).toList();
    await prefs.setStringList(_logsKey, logsJson);
  }

  // Load pending notifications
  Future<void> _loadPendingNotifications() async {
    final pending = await NotificationService().getPendingNotifications();
    setState(() {
      _pendingNotifications = pending;
    });
  }

  // Cancel all notifications
  Future<void> _cancelAllNotifications() async {
    await NotificationService().cancelAllNotifications();
    setState(() {
      _pendingNotifications = [];
    });
    _showSnackBar('All scheduled notifications cancelled');
  }

  // Cancel single notification
  Future<void> _cancelNotification(int id) async {
    await NotificationService().cancelNotification(id);
    await _loadPendingNotifications();
    _showSnackBar('Notification cancelled');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: MyApp.primary,
              onPrimary: Colors.white,
              surface: MyApp.surface,
              onSurface: MyApp.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: MyApp.primary,
              onPrimary: Colors.white,
              surface: MyApp.surface,
              onSurface: MyApp.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (time == null || !mounted) return;

    setState(() {
      _selectedDate = date;
      _selectedTime = time;
    });
  }

  void _sendInstantNotification() {
    final notifTitle = _titleController.text.isEmpty
        ? 'Test Notification'
        : _titleController.text;
    final notifBody = _bodyController.text.isEmpty
        ? 'This is a test notification'
        : _bodyController.text;

    NotificationService().showNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: notifTitle,
      body: notifBody,
    );

    setState(() {
      _notificationLogs.insert(
        0,
        NotificationLog(
          title: notifTitle,
          body: notifBody,
          time: DateTime.now(),
          isScheduled: false,
        ),
      );
    });

    _saveLogs();
    _showSnackBar('Notification sent');
    _titleController.clear();
    _bodyController.clear();
  }

  void _scheduleNotification() {
    if (_selectedDate == null || _selectedTime == null) {
      _showSnackBar('Please select date & time first', isError: true);
      return;
    }

    final now = DateTime.now();
    final scheduledDateTime = DateTime(
      _selectedDate!.year,
      _selectedDate!.month,
      _selectedDate!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );

    if (scheduledDateTime.isBefore(now)) {
      _showSnackBar('Cannot schedule in the past', isError: true);
      return;
    }

    final notifTitle = _titleController.text.isEmpty
        ? 'Scheduled Notification'
        : _titleController.text;
    final notifBody = _bodyController.text.isEmpty
        ? 'Your scheduled reminder'
        : _bodyController.text;

    // Store scheduled time in payload for display
    final payload = jsonEncode({
      'scheduledTime': scheduledDateTime.toIso8601String(),
    });

    NotificationService().scheduleNotification(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: notifTitle,
      body: notifBody,
      scheduledTime: scheduledDateTime,
      payload: payload,
    );

    setState(() {
      _notificationLogs.insert(
        0,
        NotificationLog(
          title: notifTitle,
          body: notifBody,
          time: DateTime.now(),
          isScheduled: true,
          scheduledTime: scheduledDateTime,
        ),
      );
      _selectedDate = null;
      _selectedTime = null;
    });

    _saveLogs();
    _loadPendingNotifications();

    _showSnackBar(
      'Scheduled for ${DateFormat('MMM d, HH:mm').format(scheduledDateTime)}',
    );
    _titleController.clear();
    _bodyController.clear();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        backgroundColor: isError ? MyApp.accent : MyApp.surfaceLight,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MyApp.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),

              // Header
              const Text(
                'Notification\nTester',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  color: MyApp.textPrimary,
                  height: 1.1,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Test and schedule notifications',
                style: TextStyle(fontSize: 15, color: MyApp.textSecondary),
              ),

              const SizedBox(height: 32),

              // Notification Form Card
              _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Create Notification',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: MyApp.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _titleController,
                      style: const TextStyle(color: MyApp.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'Notification title',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _bodyController,
                      maxLines: 3,
                      style: const TextStyle(color: MyApp.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Message',
                        hintText: 'Notification message',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Send Now Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _sendInstantNotification,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MyApp.primary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.send_rounded, size: 20),
                            SizedBox(width: 10),
                            Text(
                              'Send Now',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Schedule Card
              _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          color: MyApp.secondary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Schedule',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: MyApp.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Date Time Picker
                    InkWell(
                      onTap: _pickDateTime,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: MyApp.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: MyApp.border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              color: MyApp.textSecondary,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _selectedDate == null
                                    ? 'Select date & time'
                                    : DateFormat('EEEE, MMM d • HH:mm').format(
                                        DateTime(
                                          _selectedDate!.year,
                                          _selectedDate!.month,
                                          _selectedDate!.day,
                                          _selectedTime?.hour ?? 0,
                                          _selectedTime?.minute ?? 0,
                                        ),
                                      ),
                                style: TextStyle(
                                  color: _selectedDate == null
                                      ? MyApp.textSecondary
                                      : MyApp.textPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: MyApp.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _scheduleNotification,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MyApp.secondary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.alarm_add_rounded, size: 20),
                            SizedBox(width: 10),
                            Text(
                              'Schedule',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Pending Notifications Section
              if (_pendingNotifications.isNotEmpty) ...[
                _buildSectionHeader(
                  title: 'Pending',
                  count: _pendingNotifications.length,
                  onClearAll: _cancelAllNotifications,
                ),
                const SizedBox(height: 12),
                ..._pendingNotifications.map(
                  (pending) => _buildPendingItem(pending),
                ),
                const SizedBox(height: 24),
              ],

              // Recent Activity Section
              if (_notificationLogs.isNotEmpty) ...[
                _buildSectionHeader(
                  title: 'History',
                  count: _notificationLogs.length,
                  onClearAll: () async {
                    setState(() {
                      _notificationLogs.clear();
                    });
                    _saveLogs();
                    _showSnackBar('History cleared');
                  },
                ),
                const SizedBox(height: 12),
                ..._notificationLogs.take(10).map((log) => _buildLogItem(log)),
              ],

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MyApp.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MyApp.border.withValues(alpha: 0.5)),
      ),
      child: child,
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required int count,
    required VoidCallback onClearAll,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: MyApp.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: MyApp.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: MyApp.textSecondary,
                ),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: onClearAll,
          child: const Text(
            'Clear All',
            style: TextStyle(fontSize: 14, color: MyApp.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _buildLogItem(NotificationLog log) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: MyApp.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MyApp.border.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (log.isScheduled ? MyApp.secondary : MyApp.primary)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                log.isScheduled ? Icons.schedule_rounded : Icons.bolt_rounded,
                color: log.isScheduled ? MyApp.secondary : MyApp.primary,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    log.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: MyApp.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    log.body,
                    style: const TextStyle(
                      fontSize: 13,
                      color: MyApp.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  DateFormat('HH:mm').format(log.time),
                  style: const TextStyle(
                    fontSize: 12,
                    color: MyApp.textSecondary,
                  ),
                ),
                if (log.isScheduled && log.scheduledTime != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'for ${DateFormat('MMM d').format(log.scheduledTime!)}',
                    style: TextStyle(fontSize: 11, color: MyApp.secondary),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingItem(PendingNotificationRequest pending) {
    // Try to parse scheduled time from payload
    DateTime? scheduledTime;
    if (pending.payload != null && pending.payload!.isNotEmpty) {
      try {
        final payloadData =
            jsonDecode(pending.payload!) as Map<String, dynamic>;
        if (payloadData['scheduledTime'] != null) {
          scheduledTime = DateTime.parse(
            payloadData['scheduledTime'] as String,
          );
        }
      } catch (_) {
        // Ignore parsing errors
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: MyApp.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MyApp.accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MyApp.accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.pending_actions_rounded,
                color: MyApp.accent,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pending.title ?? 'Scheduled Notification',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: MyApp.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pending.body ?? '',
                    style: const TextStyle(
                      fontSize: 13,
                      color: MyApp.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (scheduledTime != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 14,
                          color: MyApp.accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          DateFormat(
                            'EEEE, MMM d • HH:mm',
                          ).format(scheduledTime),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: MyApp.accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              onPressed: () => _cancelNotification(pending.id),
              icon: Icon(
                Icons.close_rounded,
                color: MyApp.textSecondary,
                size: 20,
              ),
              tooltip: 'Cancel',
            ),
          ],
        ),
      ),
    );
  }
}

// Data Models
class NotificationLog {
  final String title;
  final String body;
  final DateTime time;
  final bool isScheduled;
  final DateTime? scheduledTime;

  NotificationLog({
    required this.title,
    required this.body,
    required this.time,
    required this.isScheduled,
    this.scheduledTime,
  });
}
