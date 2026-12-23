import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/core/theme.dart';
import 'package:classmark/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'attendance_repository.dart';
import 'scan_screen.dart';

// statusLabel now lives in core/widgets.dart; re-exported so existing
// imports/renders keep working.
export 'package:classmark/core/widgets.dart' show statusLabel;

int? _parseStartMinutes(String text) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
  if (match == null) return null;
  final h = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  if (h > 23 || m > 59) return null;
  return h * 60 + m;
}

class SessionsScreen extends ConsumerStatefulWidget {
  final String? initialClassId;
  const SessionsScreen({super.key, this.initialClassId});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  // Streams are cached in initState (see roster screens for why).
  late final Stream<List<SchoolClass>> _classesStream;
  String? _selectedClassId;
  Stream<List<AttendanceSession>>? _sessionsStream;

  @override
  void initState() {
    super.initState();
    _classesStream = ref.read(rosterRepositoryProvider).watchClasses();
    _selectedClassId = widget.initialClassId;
  }

  AttendanceRepository get _attendance =>
      ref.read(attendanceRepositoryProvider);

  void _openSession(AttendanceSession session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MarkingScreen(sessionId: session.id),
      ),
    );
  }

  Future<void> _openToday() async {
    final classId = _selectedClassId;
    if (classId == null) return;
    final session = await _attendance.getOrCreateClassDay(
      classId: classId,
      date: DateTime.now(),
    );
    if (!mounted) return;
    _openSession(session);
  }

  Future<void> _newActivity() async {
    final classId = _selectedClassId;
    if (classId == null) return;
    final titleCtrl = TextEditingController();
    final startCtrl = TextEditingController();
    final lateCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New activity'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Activity title'),
            ),
            TextField(
              controller: startCtrl,
              decoration: const InputDecoration(
                  labelText: 'Start time (HH:mm, optional)'),
            ),
            TextField(
              controller: lateCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Late after (minutes, optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final title = titleCtrl.text.trim();
    if (title.isEmpty) return;
    final startText = startCtrl.text.trim();
    final startMinutes = startText.isEmpty ? null : _parseStartMinutes(startText);
    if (startText.isNotEmpty && startMinutes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Start time must look like 08:00')),
      );
      return;
    }
    final lateMinutes =
        lateCtrl.text.trim().isEmpty ? null : int.tryParse(lateCtrl.text.trim());
    final session = await _attendance.createSession(
      classId: classId,
      kind: AttendanceKind.activity,
      title: title,
      date: DateTime.now(),
      startTimeMinutes: startMinutes,
      lateAfterMinutes: lateMinutes,
    );
    if (!mounted) return;
    _openSession(session);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: StreamBuilder<List<SchoolClass>>(
              stream: _classesStream,
              builder: (context, snapshot) {
                final classes = snapshot.data ?? const <SchoolClass>[];
                if (classes.isEmpty) {
                  return const Text('Create a class first (Classes tab).');
                }
                final selectedId = (classes.any((c) => c.id == _selectedClassId)
                    ? _selectedClassId
                    : classes.first.id)!;
                _selectedClassId = selectedId;
                _sessionsStream ??=
                    _attendance.watchSessions(selectedId);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedId,
                      decoration: const InputDecoration(labelText: 'Class'),
                      items: [
                        for (final c in classes)
                          DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _selectedClassId = value;
                          _sessionsStream = _attendance.watchSessions(value);
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.today_outlined,
                                  color:
                                      Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  DateFormat('EEEE, d MMMM')
                                      .format(DateTime.now()),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _openToday,
                              icon: const Icon(Icons.today_outlined),
                              label: const Text("Today's class register"),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _newActivity,
                      icon: const Icon(Icons.add),
                      label: const Text('New activity'),
                    ),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<List<AttendanceSession>>(
              stream: _sessionsStream,
              builder: (context, snapshot) {
                final sessions =
                    snapshot.data ?? const <AttendanceSession>[];
                if (sessions.isEmpty) {
                  return const Center(
                      child: Text('No sessions yet for this class.'));
                }
                final scheme = Theme.of(context).colorScheme;
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: sessions.length,
                  itemBuilder: (context, i) {
                    final s = sessions[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: scheme.primaryContainer,
                          child: Icon(
                            s.kind == AttendanceKind.activity
                                ? Icons.event_outlined
                                : Icons.today_outlined,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        title: Text(s.title),
                        subtitle:
                            Text(DateFormat('EEE d MMM yyyy').format(s.date)),
                        trailing: Chip(
                          label: Text(s.isClosed ? 'Closed' : 'Open'),
                          backgroundColor: s.isClosed
                              ? scheme.surfaceContainerHighest
                              : scheme.primaryContainer,
                          side: BorderSide.none,
                        ),
                        onTap: () => _openSession(s),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class MarkingScreen extends ConsumerStatefulWidget {
  final String sessionId;
  final String? initialQuery;
  const MarkingScreen({super.key, required this.sessionId, this.initialQuery});

  @override
  ConsumerState<MarkingScreen> createState() => _MarkingScreenState();
}

class _MarkingScreenState extends ConsumerState<MarkingScreen> {
  late final Future<AttendanceSession?> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture =
        ref.read(attendanceRepositoryProvider).sessionById(widget.sessionId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AttendanceSession?>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final session = snapshot.data;
        if (session == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Attendance')),
            body: const Center(child: Text('Session not found')),
          );
        }
        return _MarkingBody(
          session: session,
          initialQuery: widget.initialQuery,
        );
      },
    );
  }
}

class _MarkingBody extends ConsumerStatefulWidget {
  final AttendanceSession session;
  final String? initialQuery;
  const _MarkingBody({required this.session, this.initialQuery});

  @override
  ConsumerState<_MarkingBody> createState() => _MarkingBodyState();
}

class _MarkingBodyState extends ConsumerState<_MarkingBody> {
  // Cached in initState (see roster screens for why).
  late final Stream<List<Student>> _studentsStream;
  late final Stream<List<AttendanceEntry>> _entriesStream;
  late AttendanceSession _session;
  String _query = '';
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _query = (widget.initialQuery ?? '').trim().toLowerCase();
    _searchCtrl = TextEditingController(text: widget.initialQuery ?? '');
    _studentsStream =
        ref.read(rosterRepositoryProvider).watchStudents(_session.classId);
    _entriesStream =
        ref.read(attendanceRepositoryProvider).watchEntries(_session.id);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  AttendanceRepository get _attendance =>
      ref.read(attendanceRepositoryProvider);

  Future<void> _exportCsv() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final students = await ref
          .read(rosterRepositoryProvider)
          .watchStudents(_session.classId, includeArchived: true)
          .first;
      final entries =
          await _attendance.watchEntries(_session.id).first;
      final export = ref.read(exportServiceProvider);
      final file = await export.exportSessionCsvFile(
        session: _session,
        students: students,
        entries: entries,
      );
      await export.shareFile(file, text: '${_session.title} register');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _refreshSession() async {
    final fresh = await _attendance.sessionById(_session.id);
    if (fresh != null && mounted) setState(() => _session = fresh);
  }

  Future<void> _mark(Student student, AttendanceStatus status) async {
    try {
      await _attendance.mark(
        sessionId: _session.id,
        studentId: student.id,
        status: status,
        method: MarkMethod.manual,
      );
    } on SessionClosedException {
      await _refreshSession();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Session is closed. Reopen it to change marks.')),
      );
    }
  }

  Future<void> _toggleClose() async {
    if (_session.isClosed) {
      await _attendance.reopenSession(_session.id);
      await _refreshSession();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Close session?'),
        content: const Text(
            'Everyone not marked yet will be recorded Absent, and the '
            'session will lock. You can reopen it later.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Close session')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _attendance.closeSession(_session.id);
    await _refreshSession();
  }

  void _openStatusSheet(Student student) {
    if (_session.isClosed) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(student.fullName,
                  style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in AttendanceStatus.values)
                    FilledButton.tonal(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _mark(student, status);
                      },
                      style: FilledButton.styleFrom(
                        foregroundColor: statusColor(ctx, status),
                      ),
                      child: Text(statusLabel(status)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final closed = _session.isClosed;
    return Scaffold(
      appBar: AppBar(
        title: Text(_session.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share_outlined),
            tooltip: 'Export register (CSV)',
            onPressed: _exportCsv,
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan school ID',
            onPressed: closed
                ? null
                : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ScanScreen(sessionId: _session.id),
                      ),
                    ),
          ),
          TextButton(
            onPressed: _toggleClose,
            child: Text(
              closed ? 'Reopen' : 'Close',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (closed)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Card(
                color: Theme.of(context).colorScheme.errorContainer,
                margin: EdgeInsets.zero,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            'Session closed — reopen to change marks.'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                labelText: 'Search name or school ID',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          StreamBuilder<List<AttendanceEntry>>(
            stream: _entriesStream,
            builder: (context, entriesSnapshot) {
              return StreamBuilder<List<Student>>(
                stream: _studentsStream,
                builder: (context, studentsSnapshot) {
                  final entries =
                      entriesSnapshot.data ?? const <AttendanceEntry>[];
                  final students = studentsSnapshot.data ?? const <Student>[];
                  int count(AttendanceStatus s) =>
                      entries.where((e) => e.status == s).length;
                  final total = students.length;
                  final marked = entries.length.clamp(0, total == 0 ? 0 : total);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '$marked of $total marked',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: total == 0 ? 0 : marked / total,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${count(AttendanceStatus.present)} Present · '
                          '${count(AttendanceStatus.late)} Late · '
                          '${count(AttendanceStatus.absent)} Absent',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
          Expanded(
            child: StreamBuilder<List<AttendanceEntry>>(
              stream: _entriesStream,
              builder: (context, entriesSnapshot) {
                final byStudent = <String, AttendanceEntry>{
                  for (final e in entriesSnapshot.data ?? const <AttendanceEntry>[])
                    e.studentId: e,
                };
                return StreamBuilder<List<Student>>(
                  stream: _studentsStream,
                  builder: (context, studentsSnapshot) {
                    final all = studentsSnapshot.data ?? const <Student>[];
                    final filtered = _query.isEmpty
                        ? all
                        : all
                            .where((s) =>
                                s.fullName.toLowerCase().contains(_query) ||
                                s.schoolId.toLowerCase().contains(_query))
                            .toList();
                    if (filtered.isEmpty) {
                      return const Center(child: Text('No students match.'));
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final student = filtered[i];
                        final entry = byStudent[student.id];
                        return ListTile(
                          leading: StudentAvatar(student: student),
                          title: Text(student.fullName),
                          subtitle: Text(student.schoolId),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatusChip(status: entry?.status),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                onPressed: closed
                                    ? null
                                    : () => _mark(
                                          student,
                                          AttendanceStatus.present,
                                        ),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                child: const Text('Present'),
                              ),
                            ],
                          ),
                          onTap: closed
                              ? null
                              : () => _openStatusSheet(student),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
