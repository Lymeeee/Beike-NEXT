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

/// 研修间长程预填与并行抢约（最多同时并行 4 个研修室）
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
  static const int _maxRooms = 4;
  static const int _openStartMin = 7 * 60; // 07:00
  static const int _openEndMin = 22 * 60; // 22:00
  static const int _maxDurationMin = 180;
  static const _reminderChannel = MethodChannel('com.lyme.beikenext/reminder');

  final ServiceProvider _serviceProvider = ServiceProvider.instance;

  late DateTime _targetDate;
  int _startMin = 8 * 60;
  int _endMin = 10 * 60;
  final List<int> _selectedDevIds = [];

  bool _autoRetry = true;
  bool _autoStartAt7Am = false;
  bool _isGrabbing = false;
  bool _stopRequested = false;
  bool _hasSucceeded = false;

  List<_RoomGrabTask> _tasks = [];
  Timer? _autoStartTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _targetDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 2));
    _loadSavedPlan();
    _syncNtp();
    _startAutoTimer();
  }

  @override
  void dispose() {
    _stopRequested = true;
    _autoStartTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncNtp() async {
    await NtpTime.sync();
    if (mounted) setState(() {});
  }

  void _startAutoTimer() {
    _autoStartTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_autoStartAt7Am || _isGrabbing || _hasSucceeded) return;
      final now = NtpTime.now();
      final openAt = _grabOpenDateTime;
      if (!now.isBefore(openAt)) {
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
      _endMin = saved.endMin.clamp(_startMin + 30, math.min(_openEndMin, _startMin + _maxDurationMin));
      final validIds = widget.rooms.map((r) => r.devId).toSet();
      _selectedDevIds
        ..clear()
        ..addAll(saved.devIds.where(validIds.contains).take(_maxRooms));
    }
    if (_selectedDevIds.isEmpty && widget.rooms.isNotEmpty) {
      _selectedDevIds.addAll(widget.rooms.take(_maxRooms).map((r) => r.devId));
    }
    _rebuildTasks();
  }

  void _savePlan() {
    _serviceProvider.storeService.putPref<PsgGrabPlan>(
      PsgGrabPlan.storeKey,
      PsgGrabPlan(
        targetDateDash: _targetDateDash,
        startMin: _startMin,
        endMin: _endMin,
        devIds: List<int>.from(_selectedDevIds),
      ),
    );
  }

  void _rebuildTasks() {
    final byId = {for (final r in widget.rooms) r.devId: r};
    _tasks = _selectedDevIds
        .map((id) => byId[id])
        .whereType<LibzwDevice>()
        .map(_RoomGrabTask.new)
        .toList();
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
    final msg = '研修间开抢 (${_targetDateDash} ${_fmtMin(_startMin)}-${_fmtMin(_endMin)})';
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
    final roomsText = _tasks.map((t) => t.room.devName).join('、');
    if (!Platform.isAndroid) {
      _snack('请手动添加日历提醒：${_fmtDateTime(reminder)}');
      return;
    }
    try {
      final ok = await _reminderChannel.invokeMethod<bool>('addCalendarEvent', {
        'beginMillis': reminder.millisecondsSinceEpoch,
        'endMillis': reminder.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
        'title': '研修间开抢前5分钟提醒',
        'description': '目标日期：$_targetDateDash ${_fmtMin(_startMin)}-${_fmtMin(_endMin)}\n目标研修室：$roomsText',
      });
      if (mounted && ok != true) {
        _snack('未能打开系统日历，请手动添加 ${_fmtDateTime(reminder)} 日历提醒');
      }
    } catch (_) {
      if (mounted) _snack('未能打开系统日历，请手动添加 ${_fmtDateTime(reminder)} 日历提醒');
    }
  }

  Future<void> _startGrabbing() async {
    if (_isGrabbing || _tasks.isEmpty) return;
    Haptics.heavy();
    setState(() {
      _isGrabbing = true;
      _stopRequested = false;
      _hasSucceeded = false;
      for (final task in _tasks) {
        task.status = _GrabStatus.idle;
        task.attempts = 0;
        task.message = null;
      }
    });

    final beginTime = '$_targetDateDash ${_fmtMin(_startMin)}:00';
    final endTime = '$_targetDateDash ${_fmtMin(_endMin)}:00';

    // 并行向最多 4 个研修室发起抢约，任一成功即全局停止
    await Future.wait(
      _tasks.map((task) => _runRoomLoop(task, beginTime, endTime)),
    );

    if (!mounted) return;
    setState(() {
      _isGrabbing = false;
    });
  }

  Future<void> _runRoomLoop(
    _RoomGrabTask task,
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
          for (final other in _tasks) {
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
            onResync: _syncNtp,
          ),
          const SizedBox(height: 12),
          Card.filled(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '预约计划',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event),
                    title: const Text('目标日期'),
                    subtitle: Text(
                      '$_targetDateDash（预计开抢：${_fmtDateTime(_grabOpenDateTime)}）',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: _isGrabbing ? null : _pickTargetDate,
                      child: const Text('选择日期'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 20),
                      const SizedBox(width: 12),
                      const Text('目标时段：'),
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
                  const Divider(height: 24),
                  Text(
                    '开抢前 5 分钟提醒（${_fmtDateTime(_reminderDateTime)}）',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _setSystemAlarm,
                        icon: const Icon(Icons.alarm_add, size: 18),
                        label: const Text('设 06:55 闹钟'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _addCalendarReminder,
                        icon: const Icon(Icons.calendar_month, size: 18),
                        label: const Text('加日历提醒'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card.filled(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '并行研修室（${_selectedDevIds.length}/$_maxRooms）',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '任一成功即停止',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (widget.rooms.isEmpty)
                    const Text('暂无可选研修室，请先在上一页刷新房间列表')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.rooms.map((room) {
                        final selected = _selectedDevIds.contains(room.devId);
                        return FilterChip(
                          label: Text(room.devName),
                          selected: selected,
                          onSelected: _isGrabbing
                              ? null
                              : (val) {
                                  Haptics.selection();
                                  setState(() {
                                    if (val) {
                                      if (_selectedDevIds.length >= _maxRooms) {
                                        _snack('最多同时并行选择 $_maxRooms 个研修室');
                                        return;
                                      }
                                      _selectedDevIds.add(room.devId);
                                    } else {
                                      _selectedDevIds.remove(room.devId);
                                    }
                                    _rebuildTasks();
                                    _savePlan();
                                  });
                                },
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card.filled(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('失败后自动连续重试'),
                  subtitle: const Text('7:00 未到或名额释放瞬间自动并发重试'),
                  value: _autoRetry,
                  onChanged: _isGrabbing
                      ? null
                      : (v) => setState(() => _autoRetry = v),
                ),
                SwitchListTile(
                  title: const Text('到 07:00:00 自动开抢'),
                  subtitle: const Text('需保持本页在前台开启'),
                  value: _autoStartAt7Am,
                  onChanged: _isGrabbing
                      ? null
                      : (v) => setState(() => _autoStartAt7Am = v),
                ),
              ],
            ),
          ),
          if (_tasks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card.filled(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '并发状态',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final task in _tasks) _buildTaskRow(theme, task),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _tasks.isEmpty
                ? null
                : (_isGrabbing ? _stopGrabbing : _startGrabbing),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              backgroundColor: _isGrabbing ? theme.colorScheme.error : null,
            ),
            icon: Icon(_isGrabbing ? Icons.stop : Icons.bolt),
            label: Text(
              _isGrabbing ? '停止抢约' : '立即并行开抢 (${_tasks.length} 个研修室)',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskRow(ThemeData theme, _RoomGrabTask task) {
    final (Color color, IconData icon, String label) = switch (task.status) {
      _GrabStatus.idle => (theme.colorScheme.onSurfaceVariant, Icons.timer_outlined, '待命'),
      _GrabStatus.sending => (theme.colorScheme.primary, Icons.sync, '第 ${task.attempts} 次请求中'),
      _GrabStatus.success => (Colors.green, Icons.check_circle, '预约成功'),
      _GrabStatus.failed => (theme.colorScheme.error, Icons.refresh, '第 ${task.attempts} 次失败'),
      _GrabStatus.cancelled => (theme.colorScheme.outline, Icons.cancel_outlined, '已停止'),
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color, size: 20),
      title: Text(task.room.devName),
      subtitle: task.message != null
          ? Text(task.message!, maxLines: 2, overflow: TextOverflow.ellipsis)
          : null,
      trailing: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

class _NtpClockCard extends StatefulWidget {
  const _NtpClockCard({
    required this.grabOpenAt,
    required this.onResync,
  });

  final DateTime grabOpenAt;
  final VoidCallback onResync;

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
    final now = NtpTime.now();
    final diff = widget.grabOpenAt.difference(now);
    final clockStr =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}.'
        '${now.millisecond.toString().padLeft(3, '0')}';

    final countdownText = diff.isNegative
        ? '已过开抢时间，可直接发起抢约'
        : '距开抢还有 ${diff.inHours}小时${(diff.inMinutes % 60).toString().padLeft(2, '0')}分'
            '${(diff.inSeconds % 60).toString().padLeft(2, '0')}秒';

    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    clockStr,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    NtpTime.isSynced
                        ? '已校时 (${NtpTime.sourceHost}) · $countdownText'
                        : '本地时钟 · $countdownText',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '重新 NTP 校时',
              onPressed: widget.onResync,
              icon: const Icon(Icons.sync),
            ),
          ],
        ),
      ),
    );
  }
}
