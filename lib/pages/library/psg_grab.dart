import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '/services/library/service.dart';
import '/services/provider.dart';
import '/types/base.dart';
import '/types/library.dart';
import '/utils/app_bar.dart';
import '/utils/haptic.dart';
import '/utils/ntp_time.dart';
import 'widgets.dart';

/// 研修间预填抢约计划（持久化到本地）
class PsgGrabPlan extends BaseDataClass {
  static const String storeKey = 'psg_grab_plan';

  final String targetDateDash;
  final int startMin;
  final int endMin;
  final List<int> devIds;

  PsgGrabPlan({
    required this.targetDateDash,
    required this.startMin,
    required this.endMin,
    required this.devIds,
  });

  @override
  Map<String, dynamic> getEssentials() => {
        'targetDateDash': targetDateDash,
        'startMin': startMin,
        'endMin': endMin,
        'devIds': devIds,
      };

  @override
  Map<String, dynamic> toJson() => {
        r'$lastUpdateTime': $lastUpdateTime?.toUtc().toIso8601String(),
        ...getEssentials(),
      };

  factory PsgGrabPlan.fromJson(Map<String, dynamic> json) {
    return PsgGrabPlan(
      targetDateDash: json['targetDateDash'] as String? ?? '',
      startMin: (json['startMin'] as num?)?.toInt() ?? 480,
      endMin: (json['endMin'] as num?)?.toInt() ?? 600,
      devIds: (json['devIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
    );
  }
}

enum _GrabStatus { idle, sending, success, failed, cancelled }

class _RoomGrabTask {
  final LibzwDevice room;
  _GrabStatus status = _GrabStatus.idle;
  int attempts = 0;
  String? message;

  _RoomGrabTask(this.room);
}

/// 研修间长程预填与并行抢约（固定二楼 3、4、5、6 四间可选）
class PsgGrabPage extends StatefulWidget {
  const PsgGrabPage({
    super.key,
    required this.service,
    required this.rooms,
  });

  final LibraryService service;
  final List<LibzwDevice> rooms;

  @override
  State<PsgGrabPage> createState() => _PsgGrabPageState();
}

class _PsgGrabPageState extends State<PsgGrabPage> {
  static const int _openStartMin = 7 * 60; // 07:00
  static const int _openEndMin = 22 * 60; // 22:00
  static const int _maxDurationMin = 180;
  static const _reminderChannel = MethodChannel('com.lyme.beikenext/reminder');

  final ServiceProvider _serviceProvider = ServiceProvider.instance;

  late DateTime _targetDate;
  int _startMin = 8 * 60;
  int _endMin = 10 * 60;
  List<LibzwDevice> _availableRooms = const [];
  final Set<int> _selectedDevIds = {};

  bool _autoRetry = true;
  bool _autoStartAt7Am = false;
  bool _isGrabbing = false;
  bool _stopRequested = false;
  bool _hasSucceeded = false;

  final Map<int, _RoomGrabTask> _tasksByDevId = {};
  Timer? _autoStartTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _targetDate = _dateOnly(now).add(const Duration(days: 2));
    _availableRooms = _filterFloor2Rooms(widget.rooms);
    _loadSavedPlan();
    if (_availableRooms.isEmpty) {
      _loadFloor2Rooms();
    }
    _syncNtp();
    _startAutoTimer();
  }

  @override
  void dispose() {
    _stopRequested = true;
    _autoStartTimer?.cancel();
    super.dispose();
  }

  /// 仅保留二楼 3、4、5、6 号研修室，排除四楼 1、2 号
  List<LibzwDevice> _filterFloor2Rooms(List<LibzwDevice> source) {
    final filtered = source.where((room) {
      final text = '${room.labName} ${room.kindName} ${room.devName}';
      if (text.contains('四楼') || text.contains('4楼') || text.contains('4F')) {
        return false;
      }
      return RegExp(r'(?<!\d)[3456](?!\d)').hasMatch(room.devName);
    }).toList();
    filtered.sort((a, b) => a.devName.compareTo(b.devName));
    return filtered.take(4).toList();
  }

  Future<void> _loadFloor2Rooms() async {
    try {
      final kinds = await widget.service.getPsgKinds();
      final ymd =
          '${_targetDate.year}${_targetDate.month.toString().padLeft(2, '0')}${_targetDate.day.toString().padLeft(2, '0')}';
      final all = <LibzwDevice>[];
      for (final kind in kinds) {
        final rooms = await widget.service.queryPsgRooms(kind.kindId, ymd);
        all.addAll(rooms);
      }
      if (!mounted) return;
      final floor2 = _filterFloor2Rooms(all);
      if (floor2.isNotEmpty) {
        setState(() {
          _availableRooms = floor2;
        });
        _loadSavedPlan();
      }
    } catch (_) {}
  }

  Future<void> _syncNtp() async {
    await NtpTime.sync();
    if (mounted) setState(() {});
  }

  void _startAutoTimer() {
    _autoStartTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_autoStartAt7Am || _isGrabbing || _hasSucceeded) return;
      final now = NtpTime.now();
      if (!now.isBefore(_grabOpenDateTime)) {
        _autoStartAt7Am = false;
        _startGrabbing();
      }
    });
  }

  void _loadSavedPlan() {
    final saved = _serviceProvider.storeService.getPref<PsgGrabPlan>(
      PsgGrabPlan.storeKey,
      PsgGrabPlan.fromJson,
    );
    if (saved != null) {
      final parsed = DateTime.tryParse(saved.targetDateDash);
      final today = _dateOnly(DateTime.now());
      if (parsed != null && !parsed.isBefore(today)) {
        _targetDate = _dateOnly(parsed);
      }
      _startMin = saved.startMin.clamp(_openStartMin, _openEndMin - 30);
      _endMin = saved.endMin.clamp(
        _startMin + 30,
        math.min(_openEndMin, _startMin + _maxDurationMin),
      );
      final validIds = _availableRooms.map((r) => r.devId).toSet();
      _selectedDevIds
        ..clear()
        ..addAll(saved.devIds.where(validIds.contains));
    }
    if (_selectedDevIds.isEmpty && _availableRooms.isNotEmpty) {
      _selectedDevIds.addAll(_availableRooms.map((r) => r.devId));
    }
    _syncTasks();
  }

  void _savePlan() {
    _serviceProvider.storeService.putPref<PsgGrabPlan>(
      PsgGrabPlan.storeKey,
      PsgGrabPlan(
        targetDateDash: _targetDateDash,
        startMin: _startMin,
        endMin: _endMin,
        devIds: _selectedDevIds.toList(),
      ),
    );
  }

  void _syncTasks() {
    for (final room in _availableRooms) {
      _tasksByDevId.putIfAbsent(room.devId, () => _RoomGrabTask(room));
    }
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String get _targetDateDash =>
      '${_targetDate.year}-${_targetDate.month.toString().padLeft(2, '0')}-${_targetDate.day.toString().padLeft(2, '0')}';

  /// 开抢时间：目标日期提前 2 天的 07:00:00
  DateTime get _grabOpenDateTime {
    final grabDay = _targetDate.subtract(const Duration(days: 2));
    return DateTime(grabDay.year, grabDay.month, grabDay.day, 7, 0, 0);
  }

  /// 提醒时间：开抢前 5 分钟（06:55:00）
  DateTime get _reminderDateTime =>
      _grabOpenDateTime.subtract(const Duration(minutes: 5));

  String _fmtMin(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  String _fmtDateTime(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTargetDate() async {
    if (_isGrabbing) return;
    final today = _dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate.isBefore(today) ? today : _targetDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _targetDate = _dateOnly(picked);
    });
    _savePlan();
  }

  Future<void> _setSystemAlarm() async {
    final reminder = _reminderDateTime;
    final msg =
        '研修间开抢 ($_targetDateDash ${_fmtMin(_startMin)}-${_fmtMin(_endMin)})';
    if (!Platform.isAndroid) {
      _snack('请手动设置 ${_fmtDateTime(reminder)} 闹钟：$msg');
      return;
    }
    try {
      final ok = await _reminderChannel.invokeMethod<bool>('setAlarm', {
        'hour': reminder.hour,
        'minutes': reminder.minute,
        'message': msg,
      });
      if (mounted && ok != true) {
        _snack('未能拉起系统闹钟，请手动设定 06:55 闹钟');
      }
    } catch (_) {
      if (mounted) _snack('未能拉起系统闹钟，请手动设定 06:55 闹钟');
    }
  }

  Future<void> _addCalendarReminder() async {
    final reminder = _reminderDateTime;
    final roomsText = _availableRooms
        .where((r) => _selectedDevIds.contains(r.devId))
        .map((r) => r.devName)
        .join('、');
    if (!Platform.isAndroid) {
      _snack('请手动添加日历提醒：${_fmtDateTime(reminder)}');
      return;
    }
    try {
      final ok = await _reminderChannel.invokeMethod<bool>('addCalendarEvent', {
        'beginMillis': reminder.millisecondsSinceEpoch,
        'endMillis':
            reminder.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
        'title': '研修间开抢前5分钟提醒',
        'description':
            '目标日期：$_targetDateDash ${_fmtMin(_startMin)}-${_fmtMin(_endMin)}\n目标研修室：$roomsText',
      });
      if (mounted && ok != true) {
        _snack('未能打开系统日历，请手动添加 ${_fmtDateTime(reminder)} 日历提醒');
      }
    } catch (_) {
      if (mounted) _snack('未能打开系统日历，请手动添加 ${_fmtDateTime(reminder)} 日历提醒');
    }
  }

  Future<void> _startGrabbing() async {
    final selectedTasks = _availableRooms
        .where((r) => _selectedDevIds.contains(r.devId))
        .map((r) => _tasksByDevId[r.devId]!)
        .toList();
    if (_isGrabbing || selectedTasks.isEmpty) return;

    Haptics.heavy();
    setState(() {
      _isGrabbing = true;
      _stopRequested = false;
      _hasSucceeded = false;
      for (final task in _tasksByDevId.values) {
        task.status = _GrabStatus.idle;
        task.attempts = 0;
        task.message = null;
      }
    });

    final beginTime = '$_targetDateDash ${_fmtMin(_startMin)}:00';
    final endTime = '$_targetDateDash ${_fmtMin(_endMin)}:00';

    await Future.wait(
      selectedTasks.map((task) => _runRoomLoop(task, selectedTasks, beginTime, endTime)),
    );

    if (!mounted) return;
    setState(() {
      _isGrabbing = false;
    });
  }

  Future<void> _runRoomLoop(
    _RoomGrabTask task,
    List<_RoomGrabTask> activeTasks,
    String beginTime,
    String endTime,
  ) async {
    while (mounted && !_stopRequested && !_hasSucceeded) {
      setState(() {
        task.status = _GrabStatus.sending;
        task.attempts += 1;
      });
      try {
        final msg = await widget.service.submitReserve(
          sysKind: 1,
          devId: task.room.devId,
          beginTime: beginTime,
          endTime: endTime,
          resvProperty: 32,
          resvKind: 2,
        );
        if (!mounted) return;
        _hasSucceeded = true;
        setState(() {
          task.status = _GrabStatus.success;
          task.message = msg;
          for (final other in activeTasks) {
            if (other != task && other.status != _GrabStatus.success) {
              other.status = _GrabStatus.cancelled;
              other.message ??= '已有其他研修室抢约成功';
            }
          }
        });
        Haptics.heavy();
        await showReserveSuccessDialog(
          context,
          headline: '研修间抢约成功',
          place: '${task.room.devName}\n${task.room.labName} · ${task.room.kindName}',
          timeText: '$_targetDateDash ${_fmtMin(_startMin)} - ${_fmtMin(_endMin)}',
          serverMessage: msg,
        );
        return;
      } catch (e) {
        if (!mounted) return;
        if (_hasSucceeded || _stopRequested) {
          setState(() {
            task.status = _GrabStatus.cancelled;
            task.message = _hasSucceeded ? '已有其他研修室抢约成功' : '已停止';
          });
          return;
        }
        setState(() {
          task.status = _GrabStatus.failed;
          task.message = '$e';
        });
        if (!_autoRetry) return;
        await Future.delayed(const Duration(milliseconds: 350));
      }
    }
  }

  void _stopGrabbing() {
    Haptics.medium();
    setState(() {
      _stopRequested = true;
      _autoStartAt7Am = false;
    });
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final starts = <int>[];
    for (var t = _openStartMin; t + 30 <= _openEndMin; t += 30) {
      starts.add(t);
    }
    final ends = <int>[];
    for (var t = _startMin + 30;
        t <= math.min(_openEndMin, _startMin + _maxDurationMin);
        t += 30) {
      ends.add(t);
    }
    if (!ends.contains(_endMin) && ends.isNotEmpty) {
      _endMin = ends.first;
    }

    return Scaffold(
      appBar: const PageAppBar(title: '研修间预填抢约'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _NtpClockCard(
            grabOpenAt: _grabOpenDateTime,
            onRetry: _syncNtp,
          ),
          const SizedBox(height: 12),

          // 一、预约日期与时段选择
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '一、预约日期选择',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '预约日期：$_targetDateDash',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '预计开抢：${_fmtDateTime(_grabOpenDateTime)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _isGrabbing ? null : _pickTargetDate,
                      icon: const Icon(Icons.event, size: 18),
                      label: const Text('选择日期'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '预约时段：',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    DropdownButton<int>(
                      value: _startMin,
                      items: starts
                          .map((m) => DropdownMenuItem(value: m, child: Text(_fmtMin(m))))
                          .toList(),
                      onChanged: _isGrabbing
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() => _startMin = v);
                              _savePlan();
                            },
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('至'),
                    ),
                    DropdownButton<int>(
                      value: _endMin,
                      items: ends
                          .map((m) => DropdownMenuItem(value: m, child: Text(_fmtMin(m))))
                          .toList(),
                      onChanged: _isGrabbing
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() => _endMin = v);
                              _savePlan();
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildTimeSlotProgressBar(context),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 二、研修室复选框与并发状态显示（固定二楼 3、4、5、6）
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '二、研修室与并发状态（${_selectedDevIds.length}/4）',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '仅二楼 3/4/5/6',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_availableRooms.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('未找到二楼 3/4/5/6 号研修室'),
                  )
                else
                  for (final room in _availableRooms)
                    _buildRoomCheckboxRow(theme, room),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 三、闹钟/日历提醒（同行）、自动开抢、自动重试
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '三、提醒与抢约选项',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _setSystemAlarm,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.alarm_add, size: 20),
                        label: const Text(
                          '提前五分钟\n闹钟提醒',
                          textAlign: TextAlign.center,
                          style: TextStyle(height: 1.25),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _addCalendarReminder,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.calendar_month, size: 20),
                        label: const Text(
                          '提前五分钟\n日历提醒',
                          textAlign: TextAlign.center,
                          style: TextStyle(height: 1.25),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动开抢'),
                  subtitle: const Text('到 07:00:00 自动发起并行抢约（需保持本页前台）'),
                  value: _autoStartAt7Am,
                  onChanged: _isGrabbing
                      ? null
                      : (v) => setState(() => _autoStartAt7Am = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动重试'),
                  subtitle: const Text('未成功时持续并发重试，任一研修室成功即停止'),
                  value: _autoRetry,
                  onChanged: _isGrabbing
                      ? null
                      : (v) => setState(() => _autoRetry = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: _selectedDevIds.isEmpty
                ? null
                : (_isGrabbing ? _stopGrabbing : _startGrabbing),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              backgroundColor: _isGrabbing ? scheme.error : null,
            ),
            icon: Icon(_isGrabbing ? Icons.stop : Icons.bolt),
            label: Text(
              _isGrabbing
                  ? '停止抢约'
                  : '立即并行开抢 (${_selectedDevIds.length} 个研修室)',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  /// 分段进度条：选中时间段为绿色，未选中为灰色
  Widget _buildTimeSlotProgressBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const totalSlots = (_openEndMin - _openStartMin) ~/ 30;
    final selStart = (_startMin - _openStartMin) ~/ 30;
    final selEnd = (_endMin - _openStartMin) ~/ 30;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Row(
            children: [
              for (var i = 0; i < totalSlots; i++)
                Expanded(
                  child: Container(
                    height: 22,
                    margin: EdgeInsets.only(right: i == totalSlots - 1 ? 0 : 1),
                    color: (i >= selStart && i < selEnd)
                        ? const Color(0xFF66BB6A)
                        : scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              _fmtMin(_openStartMin),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              '已选 ${_fmtMin(_startMin)} - ${_fmtMin(_endMin)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF43A047),
              ),
            ),
            const Spacer(),
            Text(
              _fmtMin(_openEndMin),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRoomCheckboxRow(ThemeData theme, LibzwDevice room) {
    final scheme = theme.colorScheme;
    final selected = _selectedDevIds.contains(room.devId);
    final task = _tasksByDevId[room.devId] ?? _RoomGrabTask(room);

    final (Color color, String label) = switch (task.status) {
      _GrabStatus.idle => (scheme.onSurfaceVariant, selected ? '待命' : '未选'),
      _GrabStatus.sending => (scheme.primary, '第 ${task.attempts} 次请求中'),
      _GrabStatus.success => (const Color(0xFF43A047), '预约成功'),
      _GrabStatus.failed => (scheme.error, '第 ${task.attempts} 次失败'),
      _GrabStatus.cancelled => (scheme.outline, '已停止'),
    };

    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: selected,
      onChanged: _isGrabbing
          ? null
          : (val) {
              Haptics.selection();
              setState(() {
                if (val == true) {
                  _selectedDevIds.add(room.devId);
                } else {
                  _selectedDevIds.remove(room.devId);
                }
                _savePlan();
              });
            },
      title: Text(
        room.devName,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: task.message != null
          ? Text(task.message!, maxLines: 1, overflow: TextOverflow.ellipsis)
          : null,
      secondary: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// 顶部 NTP 巨大毫秒时钟卡片（样式与选课预填单一致）
class _NtpClockCard extends StatefulWidget {
  const _NtpClockCard({
    required this.grabOpenAt,
    required this.onRetry,
  });

  final DateTime grabOpenAt;
  final VoidCallback onRetry;

  @override
  State<_NtpClockCard> createState() => _NtpClockCardState();
}

class _NtpClockCardState extends State<_NtpClockCard>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      if (mounted) setState(() {});
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = NtpTime.now();

    String two(int value) => value.toString().padLeft(2, '0');
    final main = '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
    final millis = now.millisecond.toString().padLeft(3, '0');

    final statusText = NtpTime.isSyncing
        ? '校准中...'
        : NtpTime.isSynced
        ? '${NtpTime.sourceType}时间已校准\n${NtpTime.sourceHost}'
        : '联网校准失败\n您的设备时间或许有偏差\n点击尝试再次刷新';
    final statusColor = NtpTime.isSyncing
        ? scheme.onSurfaceVariant
        : NtpTime.isSynced
        ? scheme.primary
        : scheme.error;

    final diff = widget.grabOpenAt.difference(now);
    final countdownText = diff.isNegative
        ? '已过开抢时间，可直接发起抢约'
        : '距开抢还有 ${diff.inHours}小时${two(diff.inMinutes % 60)}分${two(diff.inSeconds % 60)}秒';

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  'NTP 时间',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: (!NtpTime.isSynced && !NtpTime.isSyncing)
                      ? () {
                          Haptics.light();
                          widget.onRetry();
                        }
                      : null,
                  child: Text(
                    statusText,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: main,
                    style: TextStyle(
                      fontSize: 44,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  TextSpan(
                    text: '.$millis',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: scheme.tertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              countdownText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
