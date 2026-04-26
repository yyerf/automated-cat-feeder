import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const feederBaseUrl = String.fromEnvironment(
  'FEEDER_BASE_URL',
  defaultValue: 'http://10.0.2.2:6767',
);

void main() {
  runApp(const FeederApp());
}

class FeederApp extends StatelessWidget {
  const FeederApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Cat Feeder',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily: 'System',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff007aff),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xfff5f5f7),
      ),
      home: const FeederHome(),
    );
  }
}

class FeederHome extends StatefulWidget {
  const FeederHome({super.key});

  @override
  State<FeederHome> createState() => _FeederHomeState();
}

class _FeederHomeState extends State<FeederHome> {
  Map<String, dynamic>? status;
  List<dynamic> schedules = [];
  String? notice;
  bool loading = true;
  bool feeding = false;
  bool calibrationMoving = false;
  bool calibrationSaving = false;
  bool calibrationInitialized = false;
  double calibrationAngle = 180;
  Timer? refreshTimer;
  Timer? noticeTimer;

  @override
  void initState() {
    super.initState();
    refresh(showSuccess: false);
    refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      refresh(showSuccess: false);
    });
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    noticeTimer?.cancel();
    super.dispose();
  }

  void showNotice(String text) {
    noticeTimer?.cancel();
    setState(() => notice = text);
    noticeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => notice = null);
    });
  }

  Future<void> refresh({bool showSuccess = true}) async {
    try {
      final statusResponse = await http
          .get(Uri.parse('$feederBaseUrl/status'))
          .timeout(const Duration(seconds: 3));
      final scheduleResponse = await http
          .get(Uri.parse('$feederBaseUrl/schedules'))
          .timeout(const Duration(seconds: 3));
      if (!mounted) return;
      setState(() {
        status = jsonDecode(statusResponse.body) as Map<String, dynamic>;
        schedules =
            (jsonDecode(scheduleResponse.body)
                    as Map<String, dynamic>)['schedules']
                as List<dynamic>;
        if (!calibrationInitialized) {
          calibrationAngle = servoOpenAngle(status) ?? calibrationAngle;
          calibrationInitialized = true;
        }
        loading = false;
      });
      if (showSuccess) showNotice('Updated.');
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
      showNotice('The feeder is not reachable right now.');
    }
  }

  Future<void> testServoPosition() async {
    setState(() => calibrationMoving = true);
    try {
      final response = await http
          .post(
            Uri.parse('$feederBaseUrl/servo/test-position'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'angle': calibrationAngle.round(),
              'hold_seconds': 1.2,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      if (response.statusCode == 200) {
        showNotice(
          'Moved to ${calibrationAngle.round()} degrees. Tell me this number if it looks right.',
        );
      } else {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        showNotice(body['error'] as String? ?? 'Could not move the servo.');
      }
    } catch (_) {
      if (!mounted) return;
      showNotice('Could not move the servo. Check the feeder connection.');
    } finally {
      if (mounted) setState(() => calibrationMoving = false);
    }
  }

  Future<void> saveServoCalibration(String target) async {
    setState(() => calibrationSaving = true);
    final angle = calibrationAngle.round();
    try {
      final response = await http
          .post(
            Uri.parse('$feederBaseUrl/servo/calibration'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              (target == 'open' ? 'open_angle' : 'closed_angle'): angle,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final updatedConfig = body['servo_config'];
        if (updatedConfig is Map<String, dynamic>) {
          setState(() {
            status = {...?status, 'servo_config': updatedConfig};
          });
        }
        showNotice(
          target == 'open'
              ? '$angle degrees is saved as open.'
              : '$angle degrees is saved as closed.',
        );
      } else {
        showNotice(body['error'] as String? ?? 'Could not save that position.');
      }
    } catch (_) {
      if (!mounted) return;
      showNotice('Could not save that position. Check the feeder connection.');
    } finally {
      if (mounted) setState(() => calibrationSaving = false);
    }
  }

  Future<void> saveServoDirection(bool reverse) async {
    setState(() => calibrationSaving = true);
    try {
      final response = await http
          .post(
            Uri.parse('$feederBaseUrl/servo/calibration'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'reverse': reverse}),
          )
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final updatedConfig = body['servo_config'];
        if (updatedConfig is Map<String, dynamic>) {
          setState(() {
            status = {...?status, 'servo_config': updatedConfig};
          });
        }
        showNotice(
          reverse
              ? 'Direction reversed. Try moving the slider again.'
              : 'Direction set back to normal.',
        );
      } else {
        showNotice(body['error'] as String? ?? 'Could not save direction.');
      }
    } catch (_) {
      if (!mounted) return;
      showNotice('Could not save direction. Check the feeder connection.');
    } finally {
      if (mounted) setState(() => calibrationSaving = false);
    }
  }

  Future<void> runSavedOpenPosition() async {
    final openAngle = servoOpenAngle(status);
    if (openAngle == null) {
      showNotice('Save an open position first.');
      return;
    }
    setState(() => calibrationAngle = openAngle);
    await testServoPosition();
  }

  Future<void> feedNow() async {
    setState(() => feeding = true);
    try {
      final response = await http
          .post(Uri.parse('$feederBaseUrl/feed-now'))
          .timeout(const Duration(seconds: 6));
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      showNotice(_friendlyFeedMessage(response.statusCode, body));
      await refresh(showSuccess: false);
    } catch (_) {
      if (!mounted) return;
      showNotice('Feeding did not start. Check the feeder connection.');
    } finally {
      if (mounted) setState(() => feeding = false);
    }
  }

  Future<void> addSchedule() async {
    final now = DateTime.now();
    DateTime selected = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    final picked = await showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (context) {
        return _TimePickerSheet(
          initialTime: selected,
          onChanged: (value) => selected = value,
        );
      },
    );
    if (picked == null) return;
    final time =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    try {
      final response = await http.post(
        Uri.parse('$feederBaseUrl/schedules'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'time': time}),
      );
      if (!mounted) return;
      if (response.statusCode == 201) {
        showNotice('Feeding time added for ${formatScheduleTime(time)}.');
      } else {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        showNotice(_friendlyScheduleError(body['error'] as String?));
      }
      await refresh(showSuccess: false);
    } catch (_) {
      if (!mounted) return;
      showNotice('Could not add that feeding time.');
    }
  }

  Future<void> deleteSchedule(int id) async {
    try {
      await http.delete(Uri.parse('$feederBaseUrl/schedules/$id'));
      if (!mounted) return;
      showNotice('Feeding time removed.');
      await refresh(showSuccess: false);
    } catch (_) {
      if (!mounted) return;
      showNotice('Could not remove that feeding time.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = status?['ok'] == true;
    return Scaffold(
      body: SafeArea(
        child: loading
            ? const Center(child: CupertinoActivityIndicator(radius: 15))
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                children: [
                  _Header(onRefresh: () => refresh()),
                  const SizedBox(height: 14),
                  _NoticeBanner(text: notice),
                  _ConnectionCard(online: online, status: status),
                  const SizedBox(height: 14),
                  _FeedButton(feeding: feeding, onPressed: feedNow),
                  const SizedBox(height: 18),
                  _MealSummary(status: status),
                  const SizedBox(height: 18),
                  _QuietInfoCard(status: status),
                  const SizedBox(height: 18),
                  _ServoCalibrationCard(
                    angle: calibrationAngle,
                    moving: calibrationMoving,
                    saving: calibrationSaving,
                    closedAngle: servoClosedAngle(status),
                    openAngle: servoOpenAngle(status),
                    reverse: servoReverse(status),
                    onChanged: (value) =>
                        setState(() => calibrationAngle = value),
                    onMove: testServoPosition,
                    onPreset: (value) =>
                        setState(() => calibrationAngle = value),
                    onSaveClosed: () => saveServoCalibration('closed'),
                    onSaveOpen: () => saveServoCalibration('open'),
                    onRunOpen: runSavedOpenPosition,
                    onReverseChanged: saveServoDirection,
                  ),
                  const SizedBox(height: 26),
                  _ScheduleHeader(onAdd: addSchedule),
                  const SizedBox(height: 10),
                  if (schedules.isEmpty)
                    const _EmptyScheduleCard()
                  else
                    for (final schedule in schedules)
                      _ScheduleRow(
                        schedule: schedule as Map<String, dynamic>,
                        onDelete: () => deleteSchedule(schedule['id'] as int),
                      ),
                ],
              ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Cat Feeder',
            style: TextStyle(
              fontSize: 34,
              height: 1.05,
              fontWeight: FontWeight.w700,
              color: Color(0xff1d1d1f),
              letterSpacing: 0,
            ),
          ),
        ),
        _RoundIconButton(
          tooltip: 'Refresh',
          icon: CupertinoIcons.arrow_clockwise,
          onPressed: onRefresh,
        ),
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: text == null
          ? const SizedBox.shrink()
          : Padding(
              key: ValueKey(text),
              padding: const EdgeInsets.only(bottom: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xffe8f2ff),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xffc9e2ff)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.bell_fill,
                      color: Color(0xff007aff),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        text!,
                        style: const TextStyle(
                          color: Color(0xff1d1d1f),
                          fontSize: 15,
                          height: 1.25,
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

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.online, required this.status});

  final bool online;
  final Map<String, dynamic>? status;

  @override
  Widget build(BuildContext context) {
    final isTestMode = status?['servo_mode'] == 'dry_run';
    return _Panel(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: online ? const Color(0xffe7f8ef) : const Color(0xffffebe8),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              online
                  ? CupertinoIcons.check_mark_circled_solid
                  : CupertinoIcons.exclamationmark_circle_fill,
              color: online ? const Color(0xff2da55f) : const Color(0xffff3b30),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  online ? 'Ready' : 'Offline',
                  style: const TextStyle(
                    color: Color(0xff1d1d1f),
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isTestMode
                      ? 'Test mode is on. No motor will move.'
                      : 'Connected to the feeder.',
                  style: const TextStyle(
                    color: Color(0xff6e6e73),
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedButton extends StatelessWidget {
  const _FeedButton({required this.feeding, required this.onPressed});

  final bool feeding;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(18),
        color: const Color(0xff007aff),
        disabledColor: const Color(0xff9cc9ff),
        onPressed: feeding ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (feeding)
              const CupertinoActivityIndicator(color: Colors.white)
            else
              const Icon(
                CupertinoIcons.drop_fill,
                color: Colors.white,
                size: 20,
              ),
            const SizedBox(width: 10),
            Text(
              feeding ? 'Feeding...' : 'Feed now',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MealSummary extends StatelessWidget {
  const _MealSummary({required this.status});

  final Map<String, dynamic>? status;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        children: [
          _SummaryLine(
            icon: CupertinoIcons.checkmark_alt_circle,
            label: 'Last fed',
            value: formatFriendlyDateTime(
              status?['last_feed_time'],
              empty: 'Not fed yet',
            ),
          ),
          const _DividerLine(),
          _SummaryLine(
            icon: CupertinoIcons.clock,
            label: 'Next feeding',
            value: formatFriendlyDateTime(
              status?['next_feed_time'],
              empty: 'No feeding time set',
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xff007aff), size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xff6e6e73),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: Color(0xff1d1d1f),
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuietInfoCard extends StatelessWidget {
  const _QuietInfoCard({required this.status});

  final Map<String, dynamic>? status;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Feeding safety',
            style: TextStyle(
              color: Color(0xff1d1d1f),
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            safetyPauseText(status?['debounce_seconds']),
            style: const TextStyle(
              color: Color(0xff6e6e73),
              fontSize: 15,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServoCalibrationCard extends StatelessWidget {
  const _ServoCalibrationCard({
    required this.angle,
    required this.moving,
    required this.saving,
    required this.closedAngle,
    required this.openAngle,
    required this.reverse,
    required this.onChanged,
    required this.onMove,
    required this.onPreset,
    required this.onSaveClosed,
    required this.onSaveOpen,
    required this.onRunOpen,
    required this.onReverseChanged,
  });

  final double angle;
  final bool moving;
  final bool saving;
  final double? closedAngle;
  final double? openAngle;
  final bool reverse;
  final ValueChanged<double> onChanged;
  final VoidCallback onMove;
  final ValueChanged<double> onPreset;
  final VoidCallback onSaveClosed;
  final VoidCallback onSaveOpen;
  final VoidCallback onRunOpen;
  final ValueChanged<bool> onReverseChanged;

  @override
  Widget build(BuildContext context) {
    final closedLabel = closedAngle == null
        ? 'Closed'
        : 'Closed ${closedAngle!.round()}°';
    final openLabel = openAngle == null
        ? 'Open'
        : 'Open ${openAngle!.round()}°';
    final busy = moving || saving;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Servo position',
                  style: TextStyle(
                    color: Color(0xff1d1d1f),
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${angle.round()}°',
                style: const TextStyle(
                  color: Color(0xff007aff),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Move the slider until the door looks right, then save it as open or closed.',
            style: TextStyle(
              color: Color(0xff6e6e73),
              fontSize: 15,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xfff5f5f7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Reverse direction',
                    style: TextStyle(
                      color: Color(0xff1d1d1f),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                CupertinoSwitch(
                  value: reverse,
                  onChanged: busy ? null : onReverseChanged,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CupertinoSlider(
            min: 0,
            max: 360,
            divisions: 72,
            value: angle.clamp(0, 360).toDouble(),
            onChanged: busy ? null : onChanged,
          ),
          Row(
            children: [
              TextButton(
                onPressed: busy || closedAngle == null
                    ? null
                    : () => onPreset(closedAngle!),
                child: Text(closedLabel),
              ),
              TextButton(
                onPressed: busy || openAngle == null
                    ? null
                    : () => onPreset(openAngle!),
                child: Text(openLabel),
              ),
              const Spacer(),
              CupertinoButton.filled(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                borderRadius: BorderRadius.circular(14),
                onPressed: busy ? null : onMove,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (moving) ...[
                      const CupertinoActivityIndicator(color: Colors.white),
                      const SizedBox(width: 8),
                    ],
                    const Text('Move'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  color: const Color(0xfff5f5f7),
                  disabledColor: const Color(0xfff5f5f7),
                  borderRadius: BorderRadius.circular(14),
                  onPressed: busy ? null : onSaveClosed,
                  child: const Text(
                    'Set closed',
                    style: TextStyle(
                      color: Color(0xff1d1d1f),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  color: const Color(0xfff5f5f7),
                  disabledColor: const Color(0xfff5f5f7),
                  borderRadius: BorderRadius.circular(14),
                  onPressed: busy ? null : onSaveOpen,
                  child: const Text(
                    'Set open',
                    style: TextStyle(
                      color: Color(0xff1d1d1f),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  color: const Color(0xffe8f2ff),
                  disabledColor: const Color(0xfff5f5f7),
                  borderRadius: BorderRadius.circular(14),
                  onPressed: busy || openAngle == null ? null : onRunOpen,
                  child: const Text(
                    'Try open',
                    style: TextStyle(
                      color: Color(0xff007aff),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleHeader extends StatelessWidget {
  const _ScheduleHeader({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Feeding times',
            style: TextStyle(
              color: Color(0xff1d1d1f),
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _RoundIconButton(
          tooltip: 'Add feeding time',
          icon: CupertinoIcons.plus,
          onPressed: onAdd,
        ),
      ],
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.schedule, required this.onDelete});

  final Map<String, dynamic> schedule;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final time = schedule['time'] as String? ?? '--:--';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Panel(
        child: Row(
          children: [
            const Icon(
              CupertinoIcons.clock_fill,
              color: Color(0xff8e8e93),
              size: 24,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatScheduleTime(time),
                    style: const TextStyle(
                      color: Color(0xff1d1d1f),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    scheduleRunText(schedule['last_run_date']),
                    style: const TextStyle(
                      color: Color(0xff6e6e73),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            _RoundIconButton(
              tooltip: 'Remove feeding time',
              icon: CupertinoIcons.trash,
              onPressed: onDelete,
              quiet: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyScheduleCard extends StatelessWidget {
  const _EmptyScheduleCard();

  @override
  Widget build(BuildContext context) {
    return const _Panel(
      child: Text(
        'No feeding times yet.',
        style: TextStyle(color: Color(0xff6e6e73), fontSize: 15),
      ),
    );
  }
}

class _TimePickerSheet extends StatelessWidget {
  const _TimePickerSheet({required this.initialTime, required this.onChanged});

  final DateTime initialTime;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    DateTime selected = initialTime;
    return Container(
      height: 320,
      color: const Color(0xffffffff),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            SizedBox(
              height: 54,
              child: Row(
                children: [
                  CupertinoButton(
                    child: const Text('Cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    child: const Text('Add'),
                    onPressed: () => Navigator.of(context).pop(selected),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                initialDateTime: initialTime,
                use24hFormat: false,
                onDateTimeChanged: (value) {
                  selected = value;
                  onChanged(value);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xffe5e5ea)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0f000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _DividerLine extends StatelessWidget {
  const _DividerLine();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Divider(height: 1, color: Color(0xffe5e5ea)),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.quiet = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(42, 42),
        onPressed: onPressed,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: quiet ? const Color(0xfff5f5f7) : Colors.white,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: const Color(0xffe5e5ea)),
          ),
          child: Icon(
            icon,
            color: quiet ? const Color(0xff6e6e73) : const Color(0xff007aff),
            size: 21,
          ),
        ),
      ),
    );
  }
}

String _friendlyFeedMessage(int statusCode, Map<String, dynamic> body) {
  if (statusCode == 429 || body['debounced'] == true) {
    return 'Please wait a moment before feeding again.';
  }
  if (body['success'] == true) {
    return 'Feeding started.';
  }
  return 'Feeding did not start. Please try again.';
}

String _friendlyScheduleError(String? message) {
  if (message == null) return 'Could not add that feeding time.';
  if (message.toLowerCase().contains('duplicate')) {
    return 'That feeding time is already saved.';
  }
  return 'Could not add that feeding time.';
}

double? servoOpenAngle(Map<String, dynamic>? status) {
  return servoConfigNumber(status, 'open_angle');
}

double? servoClosedAngle(Map<String, dynamic>? status) {
  return servoConfigNumber(status, 'closed_angle');
}

bool servoReverse(Map<String, dynamic>? status) {
  final config = status?['servo_config'];
  if (config is! Map<String, dynamic>) return false;
  final value = config['reverse'];
  if (value is bool) return value;
  return '$value'.toLowerCase() == 'true';
}

double? servoConfigNumber(Map<String, dynamic>? status, String key) {
  final config = status?['servo_config'];
  if (config is! Map<String, dynamic>) return null;
  final value = config[key];
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

String safetyPauseText(dynamic secondsValue) {
  final seconds = secondsValue is int
      ? secondsValue
      : int.tryParse('$secondsValue') ?? 0;
  if (seconds <= 0) return 'The feeder can run again right away.';
  if (seconds < 60) {
    return 'After feeding, the app waits $seconds seconds before another feed can start.';
  }
  final minutes = (seconds / 60).round();
  final unit = minutes == 1 ? 'minute' : 'minutes';
  return 'After feeding, the app waits about $minutes $unit before another feed can start.';
}

String formatFriendlyDateTime(dynamic value, {required String empty}) {
  final date = parseDateTime(value);
  if (date == null) return empty;
  return '${relativeDateLabel(date)} at ${formatClock(date.hour, date.minute)}';
}

DateTime? parseDateTime(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  try {
    return DateTime.parse(value).toLocal();
  } catch (_) {
    return null;
  }
}

String relativeDateLabel(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final days = target.difference(today).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  return '${monthName(date.month)} ${date.day}';
}

String formatScheduleTime(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return value;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return value;
  return formatClock(hour, minute);
}

String formatClock(int hour, int minute) {
  final suffix = hour >= 12 ? 'PM' : 'AM';
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$displayHour:${minute.toString().padLeft(2, '0')} $suffix';
}

String scheduleRunText(dynamic value) {
  if (value is! String || value.isEmpty) return 'Has not run yet';
  try {
    final date = DateTime.parse(value);
    return 'Last ran ${relativeDateLabel(date).toLowerCase()}';
  } catch (_) {
    return 'Last ran $value';
  }
}

String monthName(int month) {
  const names = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return names[month - 1];
}
