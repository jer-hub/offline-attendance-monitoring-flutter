import 'dart:io';

import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/theme.dart';
import 'package:flutter/material.dart';

String statusLabel(AttendanceStatus status) => switch (status) {
      AttendanceStatus.present => 'Present',
      AttendanceStatus.late => 'Late',
      AttendanceStatus.absent => 'Absent',
      AttendanceStatus.halfDay => 'Half day',
      AttendanceStatus.leave => 'Leave',
    };

String studentInitials(String fullName) {
  final parts =
      fullName.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class StudentAvatar extends StatelessWidget {
  final Student student;
  const StudentAvatar({super.key, required this.student});

  @override
  Widget build(BuildContext context) {
    final path = student.photoPath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return CircleAvatar(backgroundImage: FileImage(File(path)));
    }
    return CircleAvatar(child: Text(studentInitials(student.fullName)));
  }
}

/// Small coloured pill for an attendance status (or "Not marked").
class StatusChip extends StatelessWidget {
  final AttendanceStatus? status;
  const StatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    final label =
        status == null ? 'Not marked' : statusLabel(status!);
    return Chip(
      label: Text(label),
      backgroundColor: color.withValues(alpha: 0.18),
      side: BorderSide.none,
      labelStyle: TextStyle(color: color, fontSize: 12),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Centered empty-state block: tonal icon, title, message, optional action.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onAction;
  final String? actionLabel;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.onAction,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: scheme.primaryContainer,
              child: Icon(icon, size: 32, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (onAction != null && actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Titled card section used by Settings and forms.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const SectionCard({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Restyled dropdown select: filled field (inherits the app's
/// InputDecorationTheme), optional leading icon, rounded
/// surfaceContainerLow menu, 48dp rows with a checkmark on the selected
/// menu row (the closed field itself shows plain text).
///
/// Precondition: [value] must match exactly one option's value (all
/// current call sites derive it from the live list).
class AppSelectField<T> extends StatelessWidget {
  final T value;
  final List<({T value, String label})> options;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final IconData? prefixIcon;

  const AppSelectField({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    // NOTE: DropdownButtonFormField's popup does NOT read
    // DropdownMenuTheme (that's for the newer DropdownMenu widget), so
    // the popup styling must be passed explicitly here.
    final scheme = Theme.of(context).colorScheme;
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      icon: const Icon(Icons.expand_more),
      menuMaxHeight: 320,
      itemHeight: 48,
      dropdownColor: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      elevation: 2,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
      ),
      items: [
        for (final option in options)
          DropdownMenuItem<T>(
            value: option.value,
            child: Row(
              children: [
                if (option.value == value)
                  const Icon(Icons.check, size: 20)
                else
                  const SizedBox(width: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    option.label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      // Closed field shows plain ellipsised text (no check icon).
      selectedItemBuilder: (context) => [
        for (final option in options)
          Text(option.label, overflow: TextOverflow.ellipsis),
      ],
      onChanged: onChanged,
    );
  }
}
