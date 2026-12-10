import 'dart:async';

import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/features/attendance/marking_screens.dart';
import 'package:classmark/features/roster/roster_screens.dart'
    show StudentAvatar;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'attendance_repository.dart';
import 'scan_matching_service.dart';

class ScanScreen extends ConsumerStatefulWidget {
  final String sessionId;
  const ScanScreen({super.key, required this.sessionId});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  final MobileScannerController _controller = MobileScannerController();
  final TextEditingController _manualCtrl = TextEditingController();

  // Cached in initState (see roster screens for why).
  late final Stream<List<AttendanceEntry>> _entriesStream;
  Stream<List<Student>>? _studentsStreamOverride;

  bool _handling = false;
  bool _paused = false;
  String? _lastRaw;
  DateTime? _lastAt;

  ScanOutcome? _outcome;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final attendance = ref.read(attendanceRepositoryProvider);
    _entriesStream = attendance.watchEntries(widget.sessionId);
    // Students stream needs the session's class; load it now and switch
    // once known. Until then the counter shows entries only.
    _loadStudentsStream();
  }

  Future<void> _loadStudentsStream() async {
    final session =
        await ref.read(attendanceRepositoryProvider).sessionById(widget.sessionId);
    if (session == null || !mounted) return;
    setState(() {
      _studentsStreamOverride =
          ref.read(rosterRepositoryProvider).watchStudents(session.classId);
    });
  }

  @override
  void dispose() {
    _manualCtrl.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleRaw(String raw, {required bool fromCamera}) async {
    if (_handling) return;
    if (fromCamera) {
      if (_paused) return;
      final now = DateTime.now();
      if (raw == _lastRaw &&
          _lastAt != null &&
          now.difference(_lastAt!) < const Duration(seconds: 2)) {
        return;
      }
      _lastRaw = raw;
      _lastAt = now;
    }
    setState(() => _handling = true);
    try {
      final outcome = await ref
          .read(scanMatchingServiceProvider)
          .handleScan(sessionId: widget.sessionId, rawValue: raw);
      if (!mounted) return;
      setState(() {
        _outcome = outcome;
        _errorMessage = null;
      });
    } on SessionClosedException {
      if (!mounted) return;
      setState(() {
        _outcome = null;
        _errorMessage = 'Session closed — reopen it to mark attendance.';
      });
    } on ArgumentError {
      if (!mounted) return;
      setState(() {
        _outcome = null;
        _errorMessage =
            'Could not mark this ID. Try again or find the student manually.';
      });
    } finally {
      if (mounted) setState(() => _handling = false);
    }
  }

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.isNotEmpty) {
        unawaited(_handleRaw(raw, fromCamera: true));
        return;
      }
    }
  }

  Future<void> _togglePause() async {
    final paused = !_paused;
    setState(() => _paused = paused);
    if (paused) {
      await _controller.stop();
    } else {
      await _controller.start();
    }
  }

  Widget _banner() {
    if (_errorMessage != null) {
      return _bannerBox(
        color: Colors.red.shade700,
        child: Text(_errorMessage!,
            style: const TextStyle(color: Colors.white)),
      );
    }
    final outcome = _outcome;
    if (outcome is MarkedOutcome) {
      final e = outcome.entry;
      return _bannerBox(
        color: Colors.green.shade700,
        child: Row(
          children: [
            StudentAvatar(student: outcome.student),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Marked: ${outcome.student.fullName} · '
                '${e.status == AttendanceStatus.late ? 'Late' : 'Present'} '
                '${DateFormat('HH:mm').format(e.markedAt)}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }
    if (outcome is AlreadyMarkedOutcome) {
      final e = outcome.entry;
      return _bannerBox(
        color: Colors.amber.shade800,
        child: Text(
          'Already marked: ${outcome.student.fullName} at '
          '${DateFormat('HH:mm').format(e.markedAt)}',
          style: const TextStyle(color: Colors.white),
        ),
      );
    }
    if (outcome is UnknownOutcome) {
      return _bannerBox(
        color: Colors.red.shade700,
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Unknown ID: ${outcome.rawValue}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MarkingScreen(
                    sessionId: widget.sessionId,
                    initialQuery: outcome.rawValue,
                  ),
                ),
              ),
              child: const Text('Find manually',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }
    return _bannerBox(
      color: Colors.black54,
      child: const Text('Point the camera at a student school ID',
          style: TextStyle(color: Colors.white)),
    );
  }

  Widget _bannerBox({required Color color, required Widget child}) {
    return Container(
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan school ID'),
        actions: [
          IconButton(
            icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
            tooltip: _paused ? 'Resume scanning' : 'Pause scanning',
            onPressed: _togglePause,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Camera unavailable (${error.errorCode.name}). '
                    'You can type the school ID below instead.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          _banner(),
          StreamBuilder<List<AttendanceEntry>>(
            stream: _entriesStream,
            builder: (context, entriesSnapshot) {
              final entries =
                  entriesSnapshot.data ?? const <AttendanceEntry>[];
              final attended = entries
                  .where((e) =>
                      e.status == AttendanceStatus.present ||
                      e.status == AttendanceStatus.late)
                  .length;
              final studentsStream = _studentsStreamOverride;
              if (studentsStream == null) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Present $attended'),
                );
              }
              return StreamBuilder<List<Student>>(
                stream: studentsStream,
                builder: (context, studentsSnapshot) {
                  final total =
                      (studentsSnapshot.data ?? const <Student>[]).length;
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Present $attended/$total',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  );
                },
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Or type school ID',
                      prefixIcon: Icon(Icons.keyboard_outlined),
                    ),
                    onSubmitted: (value) {
                      if (value.trim().isNotEmpty) {
                        unawaited(_handleRaw(value, fromCamera: false));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _handling
                      ? null
                      : () {
                          final value = _manualCtrl.text;
                          if (value.trim().isNotEmpty) {
                            unawaited(
                                _handleRaw(value, fromCamera: false));
                          }
                        },
                  child: const Text('Mark'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
