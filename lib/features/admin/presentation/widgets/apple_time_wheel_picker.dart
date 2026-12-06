import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Ultra-premium Apple Alarm-style dual drum wheel time & duration picker.
/// Supports instant lesson duration presets (30 / 45 / 60 / 90 min) as well as
/// direct minute-accurate Start Time and End Time drum wheel selection.
class AppleTimeWheelPicker extends StatefulWidget {
  final TimeOfDay initialTime;
  final ValueChanged<TimeOfDay> onTimeChanged;
  final int durationMinutes;
  final ValueChanged<int>? onDurationChanged;
  final bool? isDark;

  const AppleTimeWheelPicker({
    super.key,
    required this.initialTime,
    required this.onTimeChanged,
    this.durationMinutes = 60,
    this.onDurationChanged,
    this.isDark,
  });

  @override
  State<AppleTimeWheelPicker> createState() => _AppleTimeWheelPickerState();
}

class _AppleTimeWheelPickerState extends State<AppleTimeWheelPicker> {
  static const List<int> _durationPresets = [30, 45, 60, 90];

  late int _selectedHour;
  late int _selectedMinute;
  late int _durationMinutes;
  bool _isEditingEndTime = false;
  bool _isProgrammaticJump = false;

  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;

  final List<String> _quickStartPresets = const [
    '07:00',
    '08:00',
    '09:00',
    '10:00',
    '11:00',
    '12:00',
    '14:00',
    '15:00',
    '15:30',
    '16:00',
    '16:30',
    '17:00',
    '17:30',
    '18:00',
    '18:30',
    '19:00',
    '20:00',
  ];

  @override
  void initState() {
    super.initState();
    _selectedHour = widget.initialTime.hour;
    _selectedMinute = widget.initialTime.minute;
    _durationMinutes = widget.durationMinutes.clamp(15, 240);

    _hourController = FixedExtentScrollController(initialItem: _selectedHour);
    _minuteController = FixedExtentScrollController(
      initialItem: _selectedMinute,
    );
  }

  TimeOfDay get _computedEndTime {
    final totalMinutes =
        (_selectedHour * 60 + _selectedMinute + _durationMinutes) % 1440;
    return TimeOfDay(hour: totalMinutes ~/ 60, minute: totalMinutes % 60);
  }

  String _formatTime(int hour, int minute) {
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  void _syncWheelsTo(int hour, int minute, {bool animate = true}) {
    _isProgrammaticJump = true;
    if (_hourController.hasClients) {
      if (animate) {
        _hourController.animateToItem(
          hour,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _hourController.jumpToItem(hour);
      }
    }
    if (_minuteController.hasClients) {
      if (animate) {
        _minuteController.animateToItem(
          minute,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _minuteController.jumpToItem(minute);
      }
    }
    Future.microtask(() {
      _isProgrammaticJump = false;
    });
  }

  @override
  void didUpdateWidget(covariant AppleTimeWheelPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    bool needsSync = false;
    if (oldWidget.initialTime != widget.initialTime) {
      _selectedHour = widget.initialTime.hour;
      _selectedMinute = widget.initialTime.minute;
      needsSync = true;
    }
    if (oldWidget.durationMinutes != widget.durationMinutes) {
      _durationMinutes = widget.durationMinutes.clamp(15, 240);
      if (_isEditingEndTime) needsSync = true;
    }
    if (needsSync) {
      final target = _isEditingEndTime
          ? _computedEndTime
          : TimeOfDay(hour: _selectedHour, minute: _selectedMinute);
      _syncWheelsTo(target.hour, target.minute, animate: false);
    }
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  void _switchWheelMode(bool editEnd) {
    if (_isEditingEndTime == editEnd) return;
    HapticFeedback.selectionClick();
    setState(() => _isEditingEndTime = editEnd);
    final target = editEnd
        ? _computedEndTime
        : TimeOfDay(hour: _selectedHour, minute: _selectedMinute);
    _syncWheelsTo(target.hour, target.minute, animate: true);
  }

  void _selectDurationPreset(int minutes) {
    HapticFeedback.selectionClick();
    setState(() => _durationMinutes = minutes);
    widget.onDurationChanged?.call(minutes);
    if (_isEditingEndTime) {
      final end = _computedEndTime;
      _syncWheelsTo(end.hour, end.minute, animate: true);
    }
  }

  void _applyEndWheelChange(int newEndHour, int newEndMinute) {
    final startTotal = _selectedHour * 60 + _selectedMinute;
    int endTotal = newEndHour * 60 + newEndMinute;
    if (endTotal <= startTotal && startTotal >= 20 * 60 && newEndHour <= 3) {
      // Allow late-evening wrap past midnight if needed
      endTotal += 1440;
    }
    final diff = endTotal - startTotal;
    final clampedDuration = diff.clamp(15, 240);
    setState(() => _durationMinutes = clampedDuration);
    widget.onDurationChanged?.call(clampedDuration);
    if (diff < 15 || diff > 240) {
      final corrected = _computedEndTime;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isEditingEndTime) {
          _syncWheelsTo(corrected.hour, corrected.minute, animate: true);
        }
      });
    }
  }

  void _onHourChanged(int hour) {
    if (_isProgrammaticJump) return;
    if (_isEditingEndTime) {
      final currentEnd = _computedEndTime;
      _applyEndWheelChange(hour, currentEnd.minute);
    } else {
      setState(() => _selectedHour = hour);
      widget.onTimeChanged(
        TimeOfDay(hour: _selectedHour, minute: _selectedMinute),
      );
    }
  }

  void _onMinuteChanged(int minute) {
    if (_isProgrammaticJump) return;
    if (_isEditingEndTime) {
      final currentEnd = _computedEndTime;
      _applyEndWheelChange(currentEnd.hour, minute);
    } else {
      setState(() => _selectedMinute = minute);
      widget.onTimeChanged(
        TimeOfDay(hour: _selectedHour, minute: _selectedMinute),
      );
    }
  }

  void _jumpToStartPreset(String timeStr) {
    final parts = timeStr.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);

    HapticFeedback.selectionClick();
    setState(() {
      _isEditingEndTime = false;
      _selectedHour = hour;
      _selectedMinute = minute;
    });

    _syncWheelsTo(hour, minute, animate: true);
    widget.onTimeChanged(TimeOfDay(hour: hour, minute: minute));
  }

  @override
  Widget build(BuildContext context) {
    final effectiveIsDark =
        widget.isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final formattedStart = _formatTime(_selectedHour, _selectedMinute);
    final endTime = _computedEndTime;
    final formattedEnd = _formatTime(endTime.hour, endTime.minute);
    final activeWheelHour = _isEditingEndTime ? endTime.hour : _selectedHour;
    final activeWheelMinute = _isEditingEndTime
        ? endTime.minute
        : _selectedMinute;
    final durationLabel = 'admin.duration_min_fmt'.tr(
      namedArgs: {'min': '$_durationMinutes'},
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: effectiveIsDark
            ? const Color(0xFF0F1E32).withValues(alpha: 0.85)
            : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: effectiveIsDark
              ? Colors.white.withValues(alpha: 0.16)
              : const Color(0xFFBAE6FD),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: effectiveIsDark
                ? Colors.black.withValues(alpha: 0.25)
                : const Color(0xFF0284C7).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header: Title + Full Range & Duration Badge
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(
                          0xFF0EA5E9,
                        ).withValues(alpha: effectiveIsDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        LucideIcons.clock,
                        color: effectiveIsDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'admin.class_time_and_duration'.tr(),
                        style: TextStyle(
                          color: effectiveIsDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    gradient: effectiveIsDark
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF0E3D64), Color(0xFF082038)],
                          )
                        : const LinearGradient(
                            colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                          ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: effectiveIsDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF38BDF8),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF38BDF8,
                        ).withValues(alpha: effectiveIsDark ? 0.28 : 0.15),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$formattedStart – $formattedEnd · $durationLabel',
                      style: TextStyle(
                        color: effectiveIsDark
                            ? const Color(0xFF38BDF8)
                            : Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Lesson Duration 1-Tap Chips (30 / 45 / 60 / 90 min)
          Text(
            'admin.class_duration_label'.tr(),
            style: TextStyle(
              color: effectiveIsDark
                  ? const Color(0xFFB0D4EC)
                  : const Color(0xFF475569),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: _durationPresets.map((presetMin) {
              final isSelected = _durationMinutes == presetMin;
              final chipText = 'admin.duration_min_fmt'.tr(
                namedArgs: {'min': '$presetMin'},
              );
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: presetMin == _durationPresets.last ? 0 : 6,
                  ),
                  child: GestureDetector(
                    onTap: () => _selectDurationPreset(presetMin),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: effectiveIsDark
                                    ? const [
                                        Color(0xFF0E3D64),
                                        Color(0xFF082038),
                                      ]
                                    : const [
                                        Color(0xFF0284C7),
                                        Color(0xFF0369A1),
                                      ],
                              )
                            : null,
                        color: isSelected
                            ? null
                            : (effectiveIsDark
                                  ? const Color(0xFF0A1625)
                                  : const Color(0xFFF0F9FF)),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: isSelected
                              ? (effectiveIsDark
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF38BDF8))
                              : (effectiveIsDark
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : const Color(0xFFBAE6FD)),
                          width: isSelected ? 1.3 : 1.0,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color:
                                      (effectiveIsDark
                                              ? const Color(0xFF38BDF8)
                                              : const Color(0xFF0284C7))
                                          .withValues(
                                            alpha: effectiveIsDark
                                                ? 0.25
                                                : 0.18,
                                          ),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            chipText,
                            style: TextStyle(
                              color: isSelected
                                  ? (effectiveIsDark
                                        ? const Color(0xFF38BDF8)
                                        : Colors.white)
                                  : (effectiveIsDark
                                        ? Colors.white.withValues(alpha: 0.88)
                                        : const Color(0xFF334155)),
                              fontSize: 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 12),

          // 3. Interactive Start Time & End Time Capsules (switches active drum wheel)
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _switchWheelMode(false),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: !_isEditingEndTime
                          ? (effectiveIsDark
                                ? const Color(
                                    0xFF38BDF8,
                                  ).withValues(alpha: 0.14)
                                : const Color(0xFFE0F2FE))
                          : (effectiveIsDark
                                ? const Color(0xFF0A1625)
                                : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: !_isEditingEndTime
                            ? (effectiveIsDark
                                  ? const Color(0xFF38BDF8)
                                  : const Color(0xFF0284C7))
                            : (effectiveIsDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : const Color(0xFFCBD5E1)),
                        width: !_isEditingEndTime ? 1.3 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'admin.start_short'.tr(),
                              style: TextStyle(
                                color: !_isEditingEndTime
                                    ? (effectiveIsDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7))
                                    : (effectiveIsDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF64748B)),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formattedStart,
                          style: TextStyle(
                            color: effectiveIsDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: effectiveIsDark
                      ? Colors.white54
                      : const Color(0xFF64748B),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => _switchWheelMode(true),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _isEditingEndTime
                          ? (effectiveIsDark
                                ? const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: 0.16)
                                : const Color(0xFFD1FAE5))
                          : (effectiveIsDark
                                ? const Color(0xFF0A1625)
                                : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isEditingEndTime
                            ? const Color(0xFF10B981)
                            : (effectiveIsDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : const Color(0xFFCBD5E1)),
                        width: _isEditingEndTime ? 1.3 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'admin.end_short'.tr(),
                              style: TextStyle(
                                color: _isEditingEndTime
                                    ? (effectiveIsDark
                                          ? const Color(0xFF34D399)
                                          : const Color(0xFF047857))
                                    : (effectiveIsDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF64748B)),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formattedEnd,
                          style: TextStyle(
                            color: effectiveIsDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // 4. Horizontal Quick Start Presets Carousel
          if (!_isEditingEndTime) ...[
            SizedBox(
              height: 32,
              child: ShaderMask(
                shaderCallback: (Rect bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0.0, 0.90, 1.0],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(right: 16),
                  itemCount: _quickStartPresets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final preset = _quickStartPresets[index];
                  final isSelected = preset == formattedStart;

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _jumpToStartPreset(preset),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                              : (effectiveIsDark
                                    ? const Color(0xFF0A1625)
                                    : const Color(0xFFF0F9FF)),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF38BDF8)
                                : (effectiveIsDark
                                      ? Colors.white.withValues(alpha: 0.16)
                                      : const Color(0xFFBAE6FD)),
                            width: isSelected ? 1.2 : 1.0,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            preset,
                            style: TextStyle(
                              color: isSelected
                                  ? (effectiveIsDark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF0284C7))
                                  : (effectiveIsDark
                                        ? Colors.white.withValues(alpha: 0.88)
                                        : const Color(0xFF334155)),
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // 5. Column Labels (ГОДИНИ | ХВИЛИНИ)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Center(
                    child: Text(
                      'admin.hours_caps'.tr(),
                      style: TextStyle(
                        color: effectiveIsDark
                            ? const Color(0xFFB0D4EC)
                            : const Color(0xFF475569),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Center(
                    child: Text(
                      'admin.minutes_caps'.tr(),
                      style: TextStyle(
                        color: effectiveIsDark
                            ? const Color(0xFFB0D4EC)
                            : const Color(0xFF475569),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),

          // 6. Dual Apple Drum Wheels
          SizedBox(
            height: 136,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Selection Lens (Cyan for Start, Emerald for End)
                Positioned(
                  left: 8,
                  right: 8,
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color:
                          (_isEditingEndTime
                                  ? const Color(0xFF10B981)
                                  : (effectiveIsDark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF0EA5E9)))
                              .withValues(alpha: effectiveIsDark ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color:
                            (_isEditingEndTime
                                    ? const Color(0xFF10B981)
                                    : (effectiveIsDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7)))
                                .withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              (_isEditingEndTime
                                      ? const Color(0xFF10B981)
                                      : (effectiveIsDark
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF0EA5E9)))
                                  .withValues(alpha: 0.18),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                ),

                // Wheels Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Hours Wheel
                    Expanded(
                      child: CupertinoTheme(
                        data: CupertinoThemeData(
                          brightness: effectiveIsDark
                              ? Brightness.dark
                              : Brightness.light,
                        ),
                        child: CupertinoPicker(
                          scrollController: _hourController,
                          itemExtent: 40,
                          diameterRatio: 1.15,
                          useMagnifier: true,
                          magnification: 1.2,
                          squeeze: 1.1,
                          selectionOverlay: const SizedBox.shrink(),
                          onSelectedItemChanged: _onHourChanged,
                          children: List.generate(24, (hour) {
                            final isSelected = hour == activeWheelHour;
                            return Center(
                              child: Text(
                                hour.toString().padLeft(2, '0'),
                                style: TextStyle(
                                  color: isSelected
                                      ? (effectiveIsDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A))
                                      : (effectiveIsDark
                                            ? Colors.white.withValues(
                                                alpha: 0.48,
                                              )
                                            : const Color(0xFF64748B)),
                                  fontSize: isSelected ? 22 : 17,
                                  fontWeight: isSelected
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),

                    // Colon separator
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        ':',
                        style: TextStyle(
                          color: effectiveIsDark
                              ? Colors.white.withValues(alpha: 0.90)
                              : const Color(0xFF0F172A),
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),

                    // Minutes Wheel
                    Expanded(
                      child: CupertinoTheme(
                        data: CupertinoThemeData(
                          brightness: effectiveIsDark
                              ? Brightness.dark
                              : Brightness.light,
                        ),
                        child: CupertinoPicker(
                          scrollController: _minuteController,
                          itemExtent: 40,
                          diameterRatio: 1.15,
                          useMagnifier: true,
                          magnification: 1.2,
                          squeeze: 1.1,
                          selectionOverlay: const SizedBox.shrink(),
                          onSelectedItemChanged: _onMinuteChanged,
                          children: List.generate(60, (minute) {
                            final isSelected = minute == activeWheelMinute;
                            return Center(
                              child: Text(
                                minute.toString().padLeft(2, '0'),
                                style: TextStyle(
                                  color: isSelected
                                      ? (effectiveIsDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A))
                                      : (effectiveIsDark
                                            ? Colors.white.withValues(
                                                alpha: 0.48,
                                              )
                                            : const Color(0xFF64748B)),
                                  fontSize: isSelected ? 22 : 17,
                                  fontWeight: isSelected
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
