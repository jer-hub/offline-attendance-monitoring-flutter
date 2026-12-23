import 'dart:convert';
import 'dart:io';

import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/core/widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'backup_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  final String? initialClassId;
  const ReportsScreen({super.key, this.initialClassId});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  // Cached in initState (see roster screens for why).
  late final Stream<List<SchoolClass>> _classesStream;
  String? _selectedClassId;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _monthlyKey;
  Future<List<StudentMonthlySummary>>? _monthlyFuture;
  String? _registerKey;
  Stream<List<Student>>? _registerStudentsStream;
  Stream<List<AttendanceEntry>>? _registerEntriesStream;
  String? _selectedSessionId;
  String? _sessionsKey;
  Stream<List<AttendanceSession>>? _sessionsStream;

  @override
  void initState() {
    super.initState();
    _classesStream = ref.read(rosterRepositoryProvider).watchClasses();
    _selectedClassId = widget.initialClassId;
  }

  Future<List<StudentMonthlySummary>> _ensureMonthly(String classId) {
    final key = '$classId-${_month.year}-${_month.month}';
    if (_monthlyKey != key) {
      _monthlyKey = key;
      _monthlyFuture = ref
          .read(attendanceRepositoryProvider)
          .monthlySummary(
            classId: classId,
            year: _month.year,
            month: _month.month,
          );
    }
    return _monthlyFuture!;
  }

  Stream<List<AttendanceSession>> _ensureSessions(String classId) {
    if (_sessionsKey != classId) {
      _sessionsKey = classId;
      _sessionsStream = ref
          .read(attendanceRepositoryProvider)
          .watchSessions(classId);
    }
    return _sessionsStream!;
  }

  (Stream<List<Student>>, Stream<List<AttendanceEntry>>) _ensureRegisterStreams(
    AttendanceSession session,
  ) {
    if (_registerKey != session.id) {
      _registerKey = session.id;
      // Include archived students: past registers must keep showing
      // students who were archived after the session was taken.
      _registerStudentsStream = ref
          .read(rosterRepositoryProvider)
          .watchStudents(session.classId, includeArchived: true);
      _registerEntriesStream = ref
          .read(attendanceRepositoryProvider)
          .watchEntries(session.id);
    }
    return (_registerStudentsStream!, _registerEntriesStream!);
  }

  Future<(List<Student>, List<AttendanceEntry>)> _loadRegister(
    AttendanceSession session,
  ) async {
    final students = await ref
        .read(rosterRepositoryProvider)
        .watchStudents(session.classId, includeArchived: true)
        .first;
    final entries = await ref
        .read(attendanceRepositoryProvider)
        .watchEntries(session.id)
        .first;
    return (students, entries);
  }

  Future<void> _exportMonthlyCsv(
    Future<List<StudentMonthlySummary>> future,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final rows = await future;
      final export = ref.read(exportServiceProvider);
      final stamp = DateFormat('yyyyMM').format(_month);
      final file = await export.writeTextFile(
        'monthly-$stamp.csv',
        export.buildMonthlyCsv(rows),
      );
      await export.shareFile(file, text: 'Monthly attendance $stamp');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _exportRegister(
    AttendanceSession session, {
    required bool pdf,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final (students, entries) = await _loadRegister(session);
      final export = ref.read(exportServiceProvider);
      final file = pdf
          ? await export.exportSessionPdf(
              session: session,
              students: students,
              entries: entries,
            )
          : await export.exportSessionCsvFile(
              session: session,
              students: students,
              entries: entries,
            );
      await export.shareFile(file, text: '${session.title} register');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _pickMonth(String classId) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _month = DateTime(picked.year, picked.month, 1);
      _monthlyKey = null;
    });
    _ensureMonthly(classId);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reports'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Monthly'),
              Tab(text: 'Register'),
            ],
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: StreamBuilder<List<SchoolClass>>(
            stream: _classesStream,
            builder: (context, snapshot) {
              final classes = snapshot.data ?? const <SchoolClass>[];
              if (classes.isEmpty) {
                return const EmptyState(
                  icon: Icons.school_outlined,
                  title: 'No classes yet',
                  message: 'Create a class first.',
                );
              }
              final selectedId = classes.any((c) => c.id == _selectedClassId)
                  ? _selectedClassId!
                  : classes.first.id;
              _selectedClassId = selectedId;
              final monthlyFuture = _ensureMonthly(selectedId);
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
                        _monthlyKey = null;
                        _registerKey = null;
                        _selectedSessionId = null;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TabBarView(
                      children: [
                        ListView(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        DateFormat('MMMM yyyy').format(_month),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.calendar_month_outlined,
                                      ),
                                      tooltip: 'Choose month',
                                      onPressed: () => _pickMonth(selectedId),
                                    ),
                                  ],
                                ),
                                FutureBuilder<List<StudentMonthlySummary>>(
                                  future: monthlyFuture,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState ==
                                        ConnectionState.waiting) {
                                      return const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(
                                          child: CircularProgressIndicator(),
                                        ),
                                      );
                                    }
                                    final rows =
                                        snapshot.data ??
                                        const <StudentMonthlySummary>[];
                                    if (rows.isEmpty) {
                                      return const Text(
                                        'No students in this class yet.',
                                      );
                                    }
                                    final scheme = Theme.of(context)
                                        .colorScheme;
                                    return Column(
                                      children: [
                                        for (final r in rows)
                                          ListTile(
                                            title: Text(r.student.fullName),
                                            subtitle: Text(
                                              '${r.present}P · ${r.late}L · '
                                              '${r.absent}A · ${r.halfDay}H · ${r.leave}Lv '
                                              '(${r.sessionsHeld} sessions)',
                                            ),
                                            trailing: Chip(
                                              label: Text(
                                                '${r.attendancePercent.toStringAsFixed(1)}%',
                                              ),
                                              backgroundColor:
                                                  scheme.primaryContainer,
                                              side: BorderSide.none,
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.tonalIcon(
                                    onPressed: () =>
                                        _exportMonthlyCsv(monthlyFuture),
                                    icon: const Icon(Icons.ios_share_outlined),
                                    label: const Text('Share monthly CSV'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        ListView(
                          children: [
                            StreamBuilder<List<AttendanceSession>>(
                              stream: _ensureSessions(selectedId),
                              builder: (context, sessionsSnapshot) {
                                final sessions =
                                    sessionsSnapshot.data ??
                                    const <AttendanceSession>[];
                                if (sessions.isEmpty) {
                                  return const Padding(
                                    padding: EdgeInsets.only(top: 8),
                                    child: Text(
                                      'No sessions yet for this class.',
                                    ),
                                  );
                                }
                                final selected = sessions.firstWhere(
                                  (s) => s.id == _selectedSessionId,
                                  orElse: () => sessions.first,
                                );
                                _selectedSessionId = selected.id;
                                final (studentsStream, entriesStream) =
                                    _ensureRegisterStreams(selected);
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    DropdownButtonFormField<String>(
                                      initialValue: selected.id,
                                      decoration: const InputDecoration(
                                        labelText: 'Session',
                                      ),
                                      items: [
                                        for (final s in sessions)
                                          DropdownMenuItem(
                                            value: s.id,
                                            child: Text(
                                              '${s.title} — ${DateFormat('d MMM yyyy').format(s.date)}',
                                            ),
                                          ),
                                      ],
                                      onChanged: (value) {
                                        if (value == null) return;
                                        setState(() {
                                          _selectedSessionId = value;
                                          _registerKey = null;
                                        });
                                      },
                                    ),
                                    StreamBuilder<List<Student>>(
                                      stream: studentsStream,
                                      builder: (context, studentsSnapshot) {
                                        if (studentsSnapshot.connectionState ==
                                            ConnectionState.waiting) {
                                          return const Padding(
                                            padding: EdgeInsets.all(16),
                                            child: Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            ),
                                          );
                                        }
                                        final students =
                                            studentsSnapshot.data ??
                                            const <Student>[];
                                        return StreamBuilder<
                                          List<AttendanceEntry>
                                        >(
                                          stream: entriesStream,
                                          builder: (context, entriesSnapshot) {
                                            final entries =
                                                entriesSnapshot.data ??
                                                const <AttendanceEntry>[];
                                            final byStudent = {
                                              for (final e in entries)
                                                e.studentId: e,
                                            };
                                            return Column(
                                              children: [
                                                for (final s in students)
                                                  ListTile(
                                                    title: Text(s.fullName),
                                                    subtitle: Text(s.schoolId),
                                                    trailing: StatusChip(
                                                      status: byStudent[s.id]
                                                          ?.status,
                                                    ),
                                                  ),
                                              ],
                                            );
                                          },
                                        );
                                      },
                                    ),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        FilledButton.tonalIcon(
                                          onPressed: () => _exportRegister(
                                            selected,
                                            pdf: false,
                                          ),
                                          icon: const Icon(
                                            Icons.ios_share_outlined,
                                          ),
                                          label: const Text(
                                            'Share register CSV',
                                          ),
                                        ),
                                        FilledButton.tonalIcon(
                                          onPressed: () => _exportRegister(
                                            selected,
                                            pdf: true,
                                          ),
                                          icon: const Icon(
                                            Icons.ios_share_outlined,
                                          ),
                                          label: const Text(
                                            'Share register PDF',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _schoolCtrl = TextEditingController();
  final _prefixCtrl = TextEditingController();
  late final Future<(String, String)> _settingsFuture;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsRepositoryProvider);
    _settingsFuture = () async {
      final name = await settings.schoolName();
      final prefix = await settings.idPrefixToStrip();
      return (name, prefix);
    }();
  }

  @override
  void dispose() {
    _schoolCtrl.dispose();
    _prefixCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = ref.read(settingsRepositoryProvider);
    await settings.setSchoolName(_schoolCtrl.text);
    await settings.setIdPrefixToStrip(_prefixCtrl.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Settings saved')));
  }

  Future<void> _exportBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final backup = ref.read(backupServiceProvider);
      final export = ref.read(exportServiceProvider);
      final json = await backup.exportBackupJson();
      final file = await export.writeTextFile('classmark-backup.json', json);
      await export.shareFile(file, text: 'ClassMark backup');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _restoreBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        dialogTitle: 'Choose ClassMark backup JSON',
      );
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final String text;
      if (file.path != null) {
        text = await File(file.path!).readAsString();
      } else {
        text = utf8.decode(await file.readAsBytes());
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore backup?'),
          content: const Text(
            'This replaces ALL current classes, students and attendance '
            'with the backup file. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await ref
            .read(backupServiceProvider)
            .restoreBackupJson(text, confirmedOverwrite: true);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Backup restored'),
            content: const Text('All data was replaced with the backup.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } on BackupFormatException catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text('Restore failed: ${e.message}')),
        );
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: FutureBuilder<(String, String)>(
        future: _settingsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!_loaded && snapshot.data != null) {
            _loaded = true;
            _schoolCtrl.text = snapshot.data!.$1;
            _prefixCtrl.text = snapshot.data!.$2;
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                title: 'School',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _schoolCtrl,
                      decoration: const InputDecoration(
                        labelText: 'School name',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _prefixCtrl,
                      decoration: const InputDecoration(
                        labelText: 'School ID prefix to strip (optional)',
                        hintText: 'e.g. ID-',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _save,
                      child: const Text('Save settings'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Backup & restore',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Export one JSON file with all classes, students and '
                      'attendance. Restore replaces everything on this device. '
                      'Student photo paths point at files on this device and '
                      'may not exist after moving to another device (initials '
                      'are shown instead).',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _exportBackup,
                      icon: const Icon(Icons.ios_share_outlined),
                      label: const Text('Export backup'),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: _restoreBackup,
                      icon: const Icon(Icons.restore_outlined),
                      label: const Text('Restore backup'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
