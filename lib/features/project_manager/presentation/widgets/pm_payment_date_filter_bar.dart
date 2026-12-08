import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum PmPaymentDatePreset {
  all,
  weekly,
  monthly,
  custom;

  String get label {
    switch (this) {
      case PmPaymentDatePreset.all:
        return 'All Time';
      case PmPaymentDatePreset.weekly:
        return 'Weekly';
      case PmPaymentDatePreset.monthly:
        return 'Monthly';
      case PmPaymentDatePreset.custom:
        return 'Custom Range';
    }
  }
}

class PmPaymentDateFilter {
  final PmPaymentDatePreset preset;
  final DateTime? customStart;
  final DateTime? customEnd;

  const PmPaymentDateFilter({
    this.preset = PmPaymentDatePreset.all,
    this.customStart,
    this.customEnd,
  });

  bool get isActive => preset != PmPaymentDatePreset.all;

  DateTime? get startDate {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case PmPaymentDatePreset.all:
        return null;
      case PmPaymentDatePreset.weekly:
        // Current calendar week starting Monday 00:00:00
        return todayStart.subtract(Duration(days: now.weekday - 1));
      case PmPaymentDatePreset.monthly:
        // 1st of current month 00:00:00
        return DateTime(now.year, now.month, 1);
      case PmPaymentDatePreset.custom:
        return customStart != null
            ? DateTime(customStart!.year, customStart!.month, customStart!.day)
            : null;
    }
  }

  DateTime? get endDate {
    final now = DateTime.now();
    switch (preset) {
      case PmPaymentDatePreset.all:
        return null;
      case PmPaymentDatePreset.weekly:
        final weekStart = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday - 1));
        final weekEnd = weekStart.add(const Duration(days: 6));
        return DateTime(
            weekEnd.year, weekEnd.month, weekEnd.day, 23, 59, 59, 999);
      case PmPaymentDatePreset.monthly:
        final monthEnd = DateTime(now.year, now.month + 1, 0);
        return DateTime(
            monthEnd.year, monthEnd.month, monthEnd.day, 23, 59, 59, 999);
      case PmPaymentDatePreset.custom:
        return customEnd != null
            ? DateTime(customEnd!.year, customEnd!.month, customEnd!.day, 23,
                59, 59, 999)
            : null;
    }
  }

  bool matches(DateTime date) {
    if (preset == PmPaymentDatePreset.all) return true;
    final d = DateTime(date.year, date.month, date.day);
    final s = startDate;
    final e = endDate;
    if (s != null && d.isBefore(DateTime(s.year, s.month, s.day))) {
      return false;
    }
    if (e != null && d.isAfter(DateTime(e.year, e.month, e.day))) {
      return false;
    }
    return true;
  }

  String get rangeSummary {
    final fmt = DateFormat('dd MMM yyyy');
    final s = startDate;
    final e = endDate;
    if (s == null || e == null) return 'All Dates';
    if (preset == PmPaymentDatePreset.monthly) {
      return DateFormat('MMMM yyyy').format(s);
    }
    final shortFmt = DateFormat('dd MMM');
    if (s.year == e.year) {
      return '${shortFmt.format(s)} - ${fmt.format(e)}';
    }
    return '${fmt.format(s)} - ${fmt.format(e)}';
  }
}

class PmPaymentDateFilterBar extends StatelessWidget {
  final PmPaymentDateFilter filter;
  final ValueChanged<PmPaymentDateFilter> onChanged;
  final EdgeInsetsGeometry padding;

  const PmPaymentDateFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initialStart = filter.customStart ??
        DateTime(now.year, now.month, 1);
    final initialEnd = filter.customEnd ?? now;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2018),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(
        start: initialStart,
        end: initialEnd.isBefore(initialStart) ? initialStart : initialEnd,
      ),
      helpText: 'Select Payment Date Range',
    );
    if (picked != null) {
      onChanged(
        PmPaymentDateFilter(
          preset: PmPaymentDatePreset.custom,
          customStart: picked.start,
          customEnd: picked.end,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(LucideIcons.calendarDays, size: 14, color: Color(0xFF64748B)),
              SizedBox(width: 5),
              Text(
                'Period:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                ),
              ),
            ],
          ),
          ...PmPaymentDatePreset.values.map((preset) {
            final isSelected = filter.preset == preset;
            final label = preset == PmPaymentDatePreset.custom &&
                    isSelected &&
                    filter.customStart != null &&
                    filter.customEnd != null
                ? filter.rangeSummary
                : preset.label;

            return ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (preset == PmPaymentDatePreset.custom) ...[
                    Icon(
                      LucideIcons.calendarRange,
                      size: 13,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF475569),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(label),
                ],
              ),
              selected: isSelected,
              showCheckmark: false,
              selectedColor: const Color(0xFF005CE6),
              backgroundColor: const Color(0xFFF8FAFC),
              side: BorderSide(
                color: isSelected
                    ? const Color(0xFF005CE6)
                    : const Color(0xFFCBD5E1),
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF334155),
              ),
              onSelected: (_) {
                if (preset == PmPaymentDatePreset.custom) {
                  _pickCustomRange(context);
                } else {
                  onChanged(PmPaymentDateFilter(preset: preset));
                }
              },
            );
          }),
          if (filter.isActive && filter.preset != PmPaymentDatePreset.custom)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Text(
                filter.rangeSummary,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF005CE6),
                ),
              ),
            ),
          if (filter.isActive)
            InkWell(
              onTap: () => onChanged(const PmPaymentDateFilter()),
              borderRadius: BorderRadius.circular(9999),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  'Clear',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

