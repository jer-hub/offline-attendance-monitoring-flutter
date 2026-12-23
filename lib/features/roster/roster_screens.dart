import 'dart:convert';
import 'dart:io';

import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/core/widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'roster_repository.dart';

// StudentAvatar/studentInitials now live in core/widgets.dart; re-exported
// here so existing imports (scan screen, marking screen) keep working.
export 'package:classmark/core/widgets.dart'
    show StudentAvatar, studentInitials;

class ClassesScreen extends ConsumerStatefulWidget {
  const ClassesScreen({super.key});

  @override
  ConsumerState<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends ConsumerState<ClassesScreen> {
  // Cache the stream: creating a Drift watch stream in build() makes
  // StreamBuilder resubscribe on every emission and rebuild forever.
  late final Stream<List<SchoolClass>> _stream;
  final Map<String, Stream<List<Student>>> _countStreams = {};

  @override
  void initState() {
    super.initState();
    _stream = ref.read(rosterRepositoryProvider).watchClasses();
  }

  Stream<List<Student>> _countStream(String classId) =>
      _countStreams.putIfAbsent(
        classId,
        () => ref.read(rosterRepositoryProvider).watchStudents(classId),
      );

  Future<void> _createClassDialog(
      BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final yearCtrl = TextEditingController();
    final repo = ref.read(rosterRepositoryProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New class'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Class name'),
            ),
            TextField(
              controller: yearCtrl,
              decoration: const InputDecoration(
                  labelText: 'School year (optional)'),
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
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    await repo.createClass(
        name: nameCtrl.text, schoolYear: yearCtrl.text.trim());
  }

  Future<void> _deleteClass(
      BuildContext context, WidgetRef ref, SchoolClass c) async {
    final repo = ref.read(rosterRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.deleteClass(c.id);
    } on StateError {
      messenger.showSnackBar(SnackBar(
        content: Text('Cannot delete ${c.name}: it still has students '
            'or sessions.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Classes')),
      body: StreamBuilder<List<SchoolClass>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final classes = snapshot.data ?? const <SchoolClass>[];
          if (classes.isEmpty) {
            return EmptyState(
              icon: Icons.school_outlined,
              title: 'No classes yet',
              message: 'Create a class, then add its students.',
              actionLabel: 'Create class',
              onAction: () => _createClassDialog(context, ref),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Your classes',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                classes.length == 1
                    ? '1 class'
                    : '${classes.length} classes',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              for (final c in classes)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.primaryContainer,
                      child: Icon(
                        Icons.school_outlined,
                        color:
                            Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(c.name),
                    subtitle: StreamBuilder<List<Student>>(
                      stream: _countStream(c.id),
                      builder: (context, countSnapshot) {
                        final count =
                            (countSnapshot.data ?? const <Student>[]).length;
                        final year = c.schoolYear ?? '';
                        final countLabel =
                            count == 1 ? '1 student' : '$count students';
                        return Text(
                            year.isEmpty ? countLabel : '$year · $countLabel');
                      },
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'delete') {
                          _deleteClass(context, ref, c);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete class'),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/students',
                      arguments: (c.id, c.name),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _createClassDialog(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class StudentsScreen extends ConsumerStatefulWidget {
  final String classId;
  final String? className;

  const StudentsScreen({super.key, required this.classId, this.className});

  @override
  ConsumerState<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends ConsumerState<StudentsScreen> {
  // See _ClassesScreenState: cache the watch stream in initState.
  late Stream<List<Student>> _stream;
  bool _showArchived = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _stream = ref
        .read(rosterRepositoryProvider)
        .watchStudents(widget.classId, includeArchived: _showArchived);
  }

  void _toggleArchived() {
    setState(() {
      _showArchived = !_showArchived;
      _stream = ref
          .read(rosterRepositoryProvider)
          .watchStudents(widget.classId, includeArchived: _showArchived);
    });
  }

  Future<void> _unarchive(Student student) async {
    await ref
        .read(rosterRepositoryProvider)
        .setStudentActive(student.id, true);
  }

  Future<void> _archive(Student student) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Archive ${student.fullName}?'),
        content: const Text(
            'The student will disappear from active lists. Past '
            'attendance records are kept.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Archive')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(rosterRepositoryProvider).archiveStudent(student.id);
  }

  Future<void> _importCsv() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        dialogTitle: 'Choose roster CSV',
      );
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final String text;
      if (file.path != null) {
        text = await File(file.path!).readAsString();
      } else {
        text = utf8.decode(await file.readAsBytes());
      }
      final report = await ref.read(importServiceProvider).importStudentsCsv(
            classId: widget.classId,
            csvText: text,
          );
      if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import complete'),
        content: SingleChildScrollView(
          child: Text(
            'Imported: ${report.imported}\n'
            'Duplicates skipped: ${report.skippedDuplicates}\n'
            '${report.errors.map((e) => 'Row ${e.rowNumber}: ${e.message}').join('\n')}',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK')),
        ],
      ),
    );
    } catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import failed'),
          content: Text('$e'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK')),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.className ?? 'Students'),
        actions: [
          IconButton(
            icon: Icon(_showArchived
                ? Icons.person_outline
                : Icons.person_off_outlined),
            tooltip: _showArchived
                ? 'Show active students only'
                : 'Show archived students',
            onPressed: _toggleArchived,
          ),
          IconButton(
            icon: const Icon(Icons.event_note_outlined),
            tooltip: 'Attendance sessions',
            onPressed: () => Navigator.pushNamed(
              context,
              '/sessions',
              arguments: widget.classId,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file),
            tooltip: 'Import CSV roster',
            onPressed: _importCsv,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Search students',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Student>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = snapshot.data ?? const <Student>[];
                final students = _query.isEmpty
                    ? all
                    : all
                        .where((s) =>
                            s.fullName.toLowerCase().contains(_query) ||
                            s.schoolId.toLowerCase().contains(_query))
                        .toList();
                if (students.isEmpty) {
                  return EmptyState(
                    icon: Icons.person_search_outlined,
                    title: _query.isEmpty
                        ? 'No students yet'
                        : 'No students match',
                    message: _query.isEmpty
                        ? 'Tap + to add the first student.'
                        : 'Try a different name or school ID.',
                  );
                }
                return ListView.builder(
                  itemCount: students.length,
                  itemBuilder: (context, i) {
                    final s = students[i];
                    return ListTile(
                      leading: StudentAvatar(student: s),
                      title: Text(s.fullName),
                      subtitle: Text(s.schoolId),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!s.isActive)
                            const Chip(label: Text('Archived')),
                          s.isActive
                              ? IconButton(
                                  icon:
                                      const Icon(Icons.archive_outlined),
                                  tooltip: 'Archive student',
                                  onPressed: () => _archive(s),
                                )
                              : IconButton(
                                  icon:
                                      const Icon(Icons.unarchive_outlined),
                                  tooltip: 'Unarchive student',
                                  onPressed: () => _unarchive(s),
                                ),
                        ],
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StudentFormScreen(
                            classId: widget.classId,
                            existing: s,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StudentFormScreen(classId: widget.classId),
          ),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class StudentFormScreen extends ConsumerStatefulWidget {
  final String classId;
  final Student? existing;

  const StudentFormScreen({super.key, required this.classId, this.existing});

  @override
  ConsumerState<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends ConsumerState<StudentFormScreen> {
  final _nameCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  String? _photoPath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.existing?.fullName ?? '';
    _idCtrl.text = widget.existing?.schoolId ?? '';
    _photoPath = widget.existing?.photoPath;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'students'));
    await dir.create(recursive: true);
    final path = p.join(
        dir.path, '${const Uuid().v4()}${p.extension(picked.path)}');
    await File(picked.path).copy(path);
    if (!mounted) return;
    setState(() => _photoPath = path);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(rosterRepositoryProvider);
    try {
      final existing = widget.existing;
      if (existing == null) {
        await repo.addStudent(
          classId: widget.classId,
          fullName: _nameCtrl.text,
          schoolId: _idCtrl.text,
          photoPath: _photoPath,
        );
      } else {
        await repo.updateStudent(
          Student(
            id: existing.id,
            classId: existing.classId,
            fullName: _nameCtrl.text,
            schoolId: _idCtrl.text,
            photoPath: _photoPath,
            isActive: existing.isActive,
            createdAt: existing.createdAt,
          ),
        );
      }
      if (mounted) Navigator.pop(context);
    } on DuplicateSchoolIdException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Duplicate school ID'),
          content: Text('School ID ${e.schoolId} is already in use.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK')),
          ],
        ),
      );
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message?.toString() ?? 'Check the fields')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
            widget.existing == null ? 'Add student' : 'Edit student'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 36,
              backgroundImage: (_photoPath != null &&
                      File(_photoPath!).existsSync())
                  ? FileImage(File(_photoPath!))
                  : null,
              child: (_photoPath == null ||
                      !File(_photoPath!).existsSync())
                  ? Text(studentInitials(_nameCtrl.text))
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: FilledButton.tonalIcon(
              onPressed: _pickPhoto,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Choose photo'),
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Details',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _idCtrl,
                  decoration: const InputDecoration(labelText: 'School ID'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
