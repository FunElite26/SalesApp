import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/providers/supabase_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/models/user_role.dart';
import '../../../core/models/profile.dart';
import '../../../core/services/pdf_service.dart';
import '../../../core/services/excel_service.dart';
import '../../../core/widgets/pdf_preview_screen.dart';
import '../../../core/router/app_router.dart';
import '../models/activity_report_data.dart';

// State classes

class ReportFilter {
  final String dateRangeType; // 'today', 'week', 'month', 'custom'
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final String? selectedUserId; // 'ALL' or user ID

  ReportFilter({
    this.dateRangeType = 'today',
    this.customStartDate,
    this.customEndDate,
    this.selectedUserId,
  });

  ReportFilter copyWith({
    String? dateRangeType,
    DateTime? customStartDate,
    DateTime? customEndDate,
    String? selectedUserId,
  }) {
    return ReportFilter(
      dateRangeType: dateRangeType ?? this.dateRangeType,
      customStartDate: customStartDate ?? this.customStartDate,
      customEndDate: customEndDate ?? this.customEndDate,
      selectedUserId: selectedUserId ?? this.selectedUserId,
    );
  }
}

// Providers
final allUsersProvider = FutureProvider<List<Profile>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  final List<Profile> list = [];
  final Set<String> seenIds = {};
  final Set<String> excludedEmails = {};
  final Set<String> excludedIds = {};

  // First fetch deactivated / deleted profile IDs & emails to ensure they are never included
  try {
    final inactiveRes = await supabase
        .from('profiles')
        .select('id, email')
        .or('is_active.eq.false,deleted_at.not.is.null');
    for (final row in (inactiveRes as List? ?? [])) {
      if (row['id'] != null) excludedIds.add(row['id'].toString());
      if (row['email'] != null) excludedEmails.add(row['email'].toString().trim().toLowerCase());
    }
  } catch (_) {}

  bool isProfileValid(Profile p) {
    if (p.id.isEmpty) return false;
    if (excludedIds.contains(p.id)) return false;
    if (p.email.isNotEmpty && excludedEmails.contains(p.email.trim().toLowerCase())) return false;
    if (p.isActive == false) return false;
    if (p.deletedAt != null) return false;
    if (p.roles.contains(UserRole.customer) && p.roles.length == 1) return false;
    if (p.primaryRole == UserRole.customer) return false;
    if (p.roles.any((r) => r.value == 'deactivated')) return false;
    return true;
  }

  void addProfile(Profile p) {
    if (isProfileValid(p) && !seenIds.contains(p.id)) {
      seenIds.add(p.id);
      list.add(p);
    }
  }

  // 1. Try RPC get_all_staff_profiles (bypasses RLS with SECURITY DEFINER)
  try {
    final rpcRes = await supabase.rpc('get_all_staff_profiles');
    if (rpcRes is List && rpcRes.isNotEmpty) {
      for (final item in rpcRes) {
        try {
          addProfile(Profile.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
    }
  } catch (_) {}

  // 2. Direct select from profiles table
  if (list.isEmpty) {
    try {
      final response = await supabase
          .from('profiles')
          .select()
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .order('full_name');
      final profiles = (response as List).map((json) => Profile.fromJson(json)).toList();
      for (final p in profiles) {
        addProfile(p);
      }
    } catch (_) {}
  }

  // 3. Fallback: Check local cache in SharedPreferences ONLY IF list is still empty (offline mode)
  if (list.isEmpty) {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('cached_staff_profiles_v1');
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached) as List<dynamic>;
        for (final item in decoded) {
          try {
            addProfile(Profile.fromJson(Map<String, dynamic>.from(item)));
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  // 4. Fallback: Query distinct staff users from sales_pipelines & crm_leads ONLY IF list is still empty
  if (list.isEmpty) {
    try {
      final pipes = await supabase
          .from('sales_pipelines')
          .select('assigned_to, profiles!sales_pipelines_assigned_to_fkey(id, full_name, email, phone, role, roles, is_active, deleted_at)')
          .not('assigned_to', 'is', null)
          .limit(100);
      for (final row in (pipes as List)) {
        if (row['profiles'] != null) {
          try {
            addProfile(Profile.fromJson(Map<String, dynamic>.from(row['profiles'])));
          } catch (_) {}
        }
      }
    } catch (_) {}

    try {
      final leads = await supabase
          .from('crm_leads')
          .select('assigned_to, profiles!crm_leads_assigned_to_fkey(id, full_name, email, phone, role, roles, is_active, deleted_at)')
          .not('assigned_to', 'is', null)
          .limit(100);
      for (final row in (leads as List)) {
        if (row['profiles'] != null) {
          try {
            addProfile(Profile.fromJson(Map<String, dynamic>.from(row['profiles'])));
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  // 5. Also include active technicians from technicians table if not already in list
  try {
    final techsRes = await supabase
        .from('technicians')
        .select();
    for (final t in (techsRes as List? ?? [])) {
      final tId = t['id']?.toString() ?? '';
      final tName = t['name']?.toString() ?? t['full_name']?.toString() ?? '';
      final tEmail = t['email']?.toString() ?? '';
      final tPhone = t['phone']?.toString();
      final status = (t['status']?.toString() ?? 'Available').toLowerCase();

      if (status == 'inactive' || status == 'deleted') continue;
      if (excludedIds.contains(tId)) continue;
      if (tEmail.isNotEmpty && excludedEmails.contains(tEmail.trim().toLowerCase())) continue;

      final exists = list.any((p) =>
          (tId.isNotEmpty && p.id == tId) ||
          (tEmail.isNotEmpty && p.email.toLowerCase() == tEmail.toLowerCase()));

      if (!exists && tName.isNotEmpty) {
        list.add(Profile(
          id: tId,
          fullName: tName,
          email: tEmail,
          phone: tPhone,
          roles: const [UserRole.technician],
          isActive: true,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ));
      }
    }
  } catch (_) {}

  // 6. Overwrite cache with clean, active profiles only (clears any stale deleted profiles from disk)
  if (list.isNotEmpty) {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enc = jsonEncode(list.map((p) => p.toJson()).toList());
      await prefs.setString('cached_staff_profiles_v1', enc);
    } catch (_) {}
  }

  list.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
  return list;
});

final reportFilterProvider = StateProvider<ReportFilter>((ref) {
  final profile = ref.watch(currentProfileProvider);
  return ReportFilter(selectedUserId: profile?.id);
});

final activityReportProvider = FutureProvider.autoDispose<ActivityReportData>((ref) async {
  final filter = ref.watch(reportFilterProvider);
  final supabase = ref.watch(supabaseClientProvider);
  final userId = filter.selectedUserId;

  if (userId == null) {
    return ActivityReportData(customers: [], pipelines: [], complaints: []);
  }

  final now = DateTime.now();
  DateTime start;
  DateTime end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

  switch (filter.dateRangeType) {
    case 'today':
      start = DateTime(now.year, now.month, now.day, 0, 0, 0);
      break;
    case 'week':
      final monday = now.subtract(Duration(days: now.weekday - 1));
      start = DateTime(monday.year, monday.month, monday.day, 0, 0, 0);
      break;
    case 'month':
      start = DateTime(now.year, now.month, 1, 0, 0, 0);
      break;
    case 'custom':
      start = filter.customStartDate != null 
          ? DateTime(filter.customStartDate!.year, filter.customStartDate!.month, filter.customStartDate!.day, 0, 0, 0)
          : DateTime(now.year, now.month, now.day, 0, 0, 0);
      end = filter.customEndDate != null 
          ? DateTime(filter.customEndDate!.year, filter.customEndDate!.month, filter.customEndDate!.day, 23, 59, 59, 999)
          : end;
      break;
    default:
      start = DateTime(now.year, now.month, now.day, 0, 0, 0);
  }

  final isAll = userId == 'ALL';

  // Fetch Customers
  var customersQuery = supabase.from('customers').select('id, customer_name, phone, created_at, created_by').gte('created_at', start.toIso8601String()).lte('created_at', end.toIso8601String());
  if (!isAll) {
    customersQuery = customersQuery.eq('created_by', userId);
  }

  // Fetch Pipelines
  var pipelinesQuery = supabase.from('sales_pipelines').select('id, customer_id, product_id, status, created_at, created_by, products(name), customers(customer_name)').gte('created_at', start.toIso8601String()).lte('created_at', end.toIso8601String());
  if (!isAll) {
    pipelinesQuery = pipelinesQuery.eq('created_by', userId);
  }

  // Fetch Complaints
  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> pipelines = [];
  List<Map<String, dynamic>> complaints = [];
  List<Map<String, dynamic>> stepAuditLogs = [];
  List<Map<String, dynamic>> communications = [];
  List<Map<String, dynamic>> leads = [];
  List<Map<String, dynamic>> prospects = [];
  List<Map<String, dynamic>> conversions = [];
  List<Map<String, dynamic>> dailyTasks = [];

  try {
    final cRes = await customersQuery;
    customers = List<Map<String, dynamic>>.from(cRes);
  } catch (e) {
    debugPrint("Error fetching customers for report: $e");
  }

  try {
    final pRes = await pipelinesQuery;
    pipelines = List<Map<String, dynamic>>.from(pRes);
  } catch (e) {
    debugPrint("Error fetching pipelines for report: $e");
  }

  try {
    final cmpRes = await supabase.from('complaints').select('id, ticket_number, title, customer_name, status, created_at, technician_id').gte('created_at', start.toIso8601String()).lte('created_at', end.toIso8601String());
    final allCmp = List<Map<String, dynamic>>.from(cmpRes);
    if (isAll) {
      complaints = allCmp;
    } else {
      complaints = allCmp.where((c) => c['technician_id'] == userId).toList();
    }
  } catch (e) {
    debugPrint("Error fetching complaints for report: $e");
  }

  // Fetch Deal Steps Finished / Updated (step_audit_log)
  try {
    var stepsQuery = supabase
        .from('step_audit_log')
        .select('id, pipeline_id, step_name, action, performed_by, performed_at, notes, sales_pipelines(customers(customer_name), products(name))')
        .gte('performed_at', start.toIso8601String())
        .lte('performed_at', end.toIso8601String());
    if (!isAll) {
      stepsQuery = stepsQuery.eq('performed_by', userId);
    }
    final sRes = await stepsQuery.order('performed_at', ascending: false);
    stepAuditLogs = List<Map<String, dynamic>>.from(sRes);
  } catch (e) {
    debugPrint("Error fetching step_audit_log for report: $e");
    try {
      var stepsFallback = supabase
          .from('step_audit_log')
          .select('id, pipeline_id, step_name, action, performed_by, performed_at, notes')
          .gte('performed_at', start.toIso8601String())
          .lte('performed_at', end.toIso8601String());
      if (!isAll) {
        stepsFallback = stepsFallback.eq('performed_by', userId);
      }
      final sResFallback = await stepsFallback.order('performed_at', ascending: false);
      stepAuditLogs = List<Map<String, dynamic>>.from(sResFallback);
    } catch (_) {}
  }

  // Fetch CRM Communications Logged
  try {
    var commsQuery = supabase
        .from('crm_communications')
        .select('id, lead_id, type, summary, logged_by, created_at, crm_leads(prospect_name, product_name)')
        .gte('created_at', start.toIso8601String())
        .lte('created_at', end.toIso8601String());
    if (!isAll) {
      commsQuery = commsQuery.eq('logged_by', userId);
    }
    final commRes = await commsQuery.order('created_at', ascending: false);
    communications = List<Map<String, dynamic>>.from(commRes);
  } catch (e) {
    debugPrint("Error fetching crm_communications for report: $e");
    try {
      var commsFallback = supabase
          .from('crm_communications')
          .select('id, lead_id, type, summary, logged_by, created_at')
          .gte('created_at', start.toIso8601String())
          .lte('created_at', end.toIso8601String());
      if (!isAll) {
        commsFallback = commsFallback.eq('logged_by', userId);
      }
      final commResFallback = await commsFallback.order('created_at', ascending: false);
      communications = List<Map<String, dynamic>>.from(commResFallback);
    } catch (_) {}
  }

  // Fetch Leads Added
  try {
    var leadsQuery = supabase
        .from('crm_leads')
        .select('id, prospect_id, prospect_name, product_name, estimated_value, status, created_by, created_at, converted_to_customer_id, converted_by, updated_at')
        .gte('created_at', start.toIso8601String())
        .lte('created_at', end.toIso8601String());
    if (!isAll) {
      leadsQuery = leadsQuery.eq('created_by', userId);
    }
    final lRes = await leadsQuery.order('created_at', ascending: false);
    leads = List<Map<String, dynamic>>.from(lRes);
  } catch (e) {
    debugPrint("Error fetching crm_leads for report: $e");
  }

  // Fetch Prospects Added
  try {
    var prQuery = supabase
        .from('crm_prospects')
        .select('id, name, phone, company, source, created_by, assigned_to, created_at, converted_to_lead_id');
    if (!isAll) {
      prQuery = prQuery.or('created_by.eq.$userId,assigned_to.eq.$userId');
    }
    final prRes = await prQuery.order('created_at', ascending: false);
    final allPr = List<Map<String, dynamic>>.from(prRes);
    prospects = allPr.where((pr) {
      final raw = pr['created_at']?.toString();
      if (raw == null) return false;
      final dt = DateTime.tryParse(raw)?.toLocal();
      if (dt == null) return false;
      return dt.isAfter(start.subtract(const Duration(seconds: 1))) &&
          dt.isBefore(end.add(const Duration(seconds: 1)));
    }).toList();
  } catch (e) {
    debugPrint("Error fetching crm_prospects for report: $e");
  }

  // Fetch Conversions (Prospect -> Lead & Lead -> Customer/Deal)
  try {
    for (final l in leads) {
      if (l['prospect_id'] != null) {
        conversions.add({
          'type': 'Prospect -> Lead',
          'name': l['prospect_name'] ?? 'Prospect',
          'details': '${l['product_name'] ?? 'Lead'} (Est. Rs. ${l['estimated_value'] ?? 0})',
          'time': l['created_at'],
          'user_id': l['created_by'],
        });
      }
    }
    var convQuery = supabase
        .from('crm_leads')
        .select('id, prospect_name, product_name, estimated_value, converted_to_customer_id, converted_by, updated_at')
        .not('converted_to_customer_id', 'is', null)
        .gte('updated_at', start.toIso8601String())
        .lte('updated_at', end.toIso8601String());
    if (!isAll) {
      convQuery = convQuery.eq('converted_by', userId);
    }
    final convRes = await convQuery;
    for (final cl in (convRes as List)) {
      conversions.add({
        'type': 'Lead -> Customer/Deal',
        'name': cl['prospect_name'] ?? 'Customer',
        'details': 'Product: ${cl['product_name'] ?? '-'} | Value: Rs. ${cl['estimated_value'] ?? 0}',
        'time': cl['updated_at'],
        'user_id': cl['converted_by'],
      });
    }
  } catch (e) {
    debugPrint("Error fetching conversions for report: $e");
  }

  // Fetch Daily Tasks
  try {
    var dtQuery = supabase
        .from('daily_tasks')
        .select('id, customer_name, task_description, completed_at, user_name, user_role, user_id, is_edited, is_deleted')
        .eq('is_deleted', false)
        .gte('completed_at', start.toIso8601String())
        .lte('completed_at', end.toIso8601String());
    if (!isAll) {
      dtQuery = dtQuery.eq('user_id', userId);
    }
    final dtRes = await dtQuery.order('completed_at', ascending: false);
    dailyTasks = List<Map<String, dynamic>>.from(dtRes);
  } catch (e) {
    debugPrint("Error fetching daily_tasks for report: $e");
  }

  return ActivityReportData(
    customers: customers,
    pipelines: pipelines,
    complaints: complaints,
    stepAuditLogs: stepAuditLogs,
    communications: communications,
    leads: leads,
    prospects: prospects,
    conversions: conversions,
    dailyTasks: dailyTasks,
  );
});

class UserActivityReportScreen extends ConsumerStatefulWidget {
  const UserActivityReportScreen({super.key});

  @override
  ConsumerState<UserActivityReportScreen> createState() => _UserActivityReportScreenState();
}

class _UserActivityReportScreenState extends ConsumerState<UserActivityReportScreen> {

  Future<void> _selectCustomDateRange(BuildContext context) async {
    final filter = ref.read(reportFilterProvider);
    final initialDateRange = DateTimeRange(
      start: filter.customStartDate ?? DateTime.now(),
      end: filter.customEndDate ?? DateTime.now(),
    );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: initialDateRange,
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            primaryColor: AppColors.primary,
            colorScheme: const ColorScheme.light(primary: AppColors.primary),
            buttonTheme: const ButtonThemeData(textTheme: ButtonTextTheme.primary),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      ref.read(reportFilterProvider.notifier).state = filter.copyWith(
        dateRangeType: 'custom',
        customStartDate: picked.start,
        customEndDate: picked.end,
      );
    }
  }

  static const List<Map<String, dynamic>> _reportSections = [
    {'key': 'daily_tasks', 'title': 'Daily Tasks Completed', 'icon': Icons.task_alt_outlined},
    {'key': 'prospects', 'title': 'Prospects', 'icon': Icons.person_search_outlined},
    {'key': 'leads', 'title': 'Leads', 'icon': Icons.insights_outlined},
    {'key': 'customers', 'title': 'Customers', 'icon': Icons.people_outline},
    {'key': 'deals', 'title': 'Deals (Pipelines)', 'icon': Icons.alt_route_outlined},
    {'key': 'steps', 'title': 'Deal Steps Completed', 'icon': Icons.fact_check_outlined},
    {'key': 'comms', 'title': 'Communications', 'icon': Icons.chat_bubble_outline},
    {'key': 'complaints', 'title': 'Complaints', 'icon': Icons.support_agent_outlined},
    {'key': 'conversions', 'title': 'Conversions', 'icon': Icons.check_circle_outline},
  ];

  void _showPdfSectionPicker(BuildContext context, ActivityReportData data) {
    final selectedKeys = _reportSections.map((s) => s['key'] as String).toSet();
    bool isGeneratingPdf = false;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setPickerState) {
            final isAllSelected = selectedKeys.length == _reportSections.length;
            final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Select Sections to Export",
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              "Choose which items to include in the PDF report",
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${selectedKeys.length} of ${_reportSections.length} selected',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selectedKeys.isEmpty ? AppColors.error : AppColors.primary,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setPickerState(() {
                            if (isAllSelected) {
                              selectedKeys.clear();
                            } else {
                              selectedKeys.addAll(_reportSections.map((s) => s['key'] as String));
                            }
                          });
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          isAllSelected ? 'Deselect All' : 'Select All',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _reportSections.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final section = _reportSections[index];
                        final key = section['key'] as String;
                        final isChecked = selectedKeys.contains(key);

                        return InkWell(
                          onTap: () {
                            setPickerState(() {
                              if (isChecked) {
                                selectedKeys.remove(key);
                              } else {
                                selectedKeys.add(key);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isChecked ? AppColors.primary.withValues(alpha: 0.05) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isChecked ? AppColors.primary.withValues(alpha: 0.3) : Colors.grey.shade200,
                              ),
                            ),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: isChecked,
                                  activeColor: AppColors.primary,
                                  onChanged: (val) {
                                    setPickerState(() {
                                      if (val == true) {
                                        selectedKeys.add(key);
                                      } else {
                                        selectedKeys.remove(key);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  section['icon'] as IconData,
                                  size: 20,
                                  color: isChecked ? AppColors.primary : Colors.grey.shade600,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    section['title'] as String,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: isChecked ? FontWeight.bold : FontWeight.w500,
                                      color: isChecked ? AppColors.textPrimary : Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      icon: isGeneratingPdf
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.picture_as_pdf_outlined, size: 20),
                      label: Text(
                        isGeneratingPdf
                            ? 'Generating PDF Report...'
                            : (selectedKeys.isEmpty
                                ? 'Select at least 1 section'
                                : 'Generate PDF (${selectedKeys.length} selected)'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: (selectedKeys.isEmpty || isGeneratingPdf)
                          ? null
                          : () async {
                              final navigator = Navigator.of(context, rootNavigator: true);
                              final messenger = ScaffoldMessenger.of(context);
                              setPickerState(() => isGeneratingPdf = true);
                              try {
                                final result = await _generateReportBytes(data, selectedKeys);
                                if (sheetCtx.mounted) {
                                  Navigator.pop(sheetCtx);
                                }
                                if (mounted && result != null) {
                                  navigator.push(
                                    MaterialPageRoute(
                                      builder: (context) => PdfPreviewScreen(
                                        pdfBytes: result['bytes'] as Uint8List,
                                        fileName: result['fileName'] as String,
                                      ),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (sheetCtx.mounted) {
                                  setPickerState(() => isGeneratingPdf = false);
                                }
                                if (mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text('Error generating report: $e'), backgroundColor: AppColors.error),
                                  );
                                }
                              }
                            },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<Map<String, dynamic>?> _generateReportBytes(ActivityReportData data, [Set<String>? selectedSections]) async {
    final filter = ref.read(reportFilterProvider);
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return null;

    final isAll = filter.selectedUserId == 'ALL';

    Uint8List pdfBytes;
    String fileName;

    final isSalesHead = profile.primaryRole == UserRole.salesHead || profile.roles.contains(UserRole.salesHead);
    final isAdmin = profile.primaryRole.isAdminEquivalent || profile.roles.any((r) => r.isAdminEquivalent);

    if (isAll) {
      final usersAsync = ref.read(allUsersProvider);
      final rawUsers = (usersAsync.valueOrNull ?? [])
          .where((u) =>
              u.isActive != false &&
              u.deletedAt == null &&
              !u.roles.any((r) => r.value == 'deactivated') &&
              u.primaryRole != UserRole.customer &&
              !u.roles.contains(UserRole.customer))
          .toList();

      final users = rawUsers
        ..sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));

      final userEntries = users.map((u) {
        final uCustomers = data.customers.where((c) => c['created_by'] == u.id).toList();
        final uPipelines = data.pipelines.where((p) => p['created_by'] == u.id).toList();
        final uComplaints = data.complaints.where((c) => c['technician_id'] == u.id).toList();
        final uStepLogs = data.stepAuditLogs.where((s) => s['performed_by'] == u.id).toList();
        final uComms = data.communications.where((c) => c['logged_by'] == u.id).toList();
        final uLeads = data.leads.where((l) => l['created_by'] == u.id).toList();
        final uProspects = data.prospects.where((p) => p['created_by'] == u.id || p['assigned_to'] == u.id).toList();
        final uConversions = data.conversions.where((c) => c['user_id'] == u.id).toList();
        final uDailyTasks = data.dailyTasks.where((t) => t['user_id'] == u.id).toList();

        return {
          'userName': u.fullName.isNotEmpty ? u.fullName : 'User (${u.id.substring(0, 6)})',
          'userRole': u.primaryRole.displayName,
          'data': ActivityReportData(
            customers: uCustomers,
            pipelines: uPipelines,
            complaints: uComplaints,
            stepAuditLogs: uStepLogs,
            communications: uComms,
            leads: uLeads,
            prospects: uProspects,
            conversions: uConversions,
            dailyTasks: uDailyTasks,
          ),
        };
      }).toList();

      pdfBytes = await PdfService.generateAllUsersActivityReportPdf(
        context: context,
        userEntries: userEntries,
        dateRangeType: filter.dateRangeType,
        customStartDate: filter.customStartDate,
        customEndDate: filter.customEndDate,
        selectedSections: selectedSections,
      );
      fileName = 'All_Users_Activity_Report_${DateFormat("yyyyMMdd").format(DateTime.now())}.pdf';
    } else {
      String userName = profile.fullName;
      if ((isAdmin || isSalesHead) && filter.selectedUserId != null) {
        final usersAsync = ref.read(allUsersProvider);
        usersAsync.whenData((users) {
          final u = users.firstWhere((element) => element.id == filter.selectedUserId, orElse: () => profile);
          userName = u.fullName;
        });
      }

      pdfBytes = await PdfService.generateActivityReportPdf(
        context: context,
        data: data,
        userName: userName,
        dateRangeType: filter.dateRangeType,
        customStartDate: filter.customStartDate,
        customEndDate: filter.customEndDate,
        selectedSections: selectedSections,
      );
      fileName = 'User_Activity_Report_${userName.replaceAll(" ", "_")}.pdf';
    }

    return {'bytes': pdfBytes, 'fileName': fileName};
  }

  void _exportReportExcel(BuildContext context, ActivityReportData data) {
    final filter = ref.read(reportFilterProvider);
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;

    String userName = profile.fullName;
    if (filter.selectedUserId == 'ALL') {
      userName = 'All Staff';
    } else if (filter.selectedUserId != null) {
      final usersAsync = ref.read(allUsersProvider);
      usersAsync.whenData((users) {
        final u = users.firstWhere((e) => e.id == filter.selectedUserId, orElse: () => profile);
        userName = u.fullName;
      });
    }

    String dateStr = filter.dateRangeType.toUpperCase();
    if (filter.dateRangeType == 'custom' && filter.customStartDate != null && filter.customEndDate != null) {
      dateStr = '${DateFormat('dd MMM yyyy').format(filter.customStartDate!)} to ${DateFormat('dd MMM yyyy').format(filter.customEndDate!)}';
    }

    ExcelService.exportActivityReportExcel(
      context,
      data: data,
      userName: userName,
      dateStr: dateStr,
    );
  }

  void _showUserSearchPicker(
    BuildContext context,
    List<Profile> users,
    String? currentUserId, {
    bool isSalesHead = false,
  }) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (pickerCtx) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setPickerState) {
            // Allow all active non-customer profiles (all roles) for Sales Head and Admin
            final eligibleUsers = users.where((u) {
              return u.isActive != false &&
                  u.deletedAt == null &&
                  !u.roles.any((r) => r.value == 'deactivated') &&
                  u.primaryRole != UserRole.customer &&
                  !u.roles.contains(UserRole.customer);
            }).toList()
              ..sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));

            final filteredUsers = eligibleUsers.where((u) {
              final query = searchQuery.trim().toLowerCase();
              if (query.isEmpty) return true;
              final nameMatch = u.fullName.toLowerCase().contains(query);
              final roleMatch = u.primaryRole.displayName.toLowerCase().contains(query);
              final emailMatch = u.email.toLowerCase().contains(query);
              return nameMatch || roleMatch || emailMatch;
            }).toList();

            final isAllSelected = currentUserId == 'ALL';
            const allOptionTitle = 'All Users (All Staff)';
            const allOptionSubtitle = 'Generate complete report with each user on a new page';
            final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Select User for Report',
                        style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(pickerCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    autofocus: false,
                    decoration: InputDecoration(
                      hintText: isSalesHead ? 'Search sales executive by name...' : 'Search user by name or role...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () => setPickerState(() => searchQuery = ''),
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.background,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) => setPickerState(() => searchQuery = val),
                  ),
                  const SizedBox(height: 12),
                  // "All Users" / "All Sales Executives" Option
                  if (searchQuery.trim().isEmpty ||
                      'all'.contains(searchQuery.trim().toLowerCase()) ||
                      allOptionTitle.toLowerCase().contains(searchQuery.trim().toLowerCase())) ...[
                    Container(
                      decoration: BoxDecoration(
                        color: isAllSelected ? AppColors.primary.withValues(alpha: 0.08) : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isAllSelected ? AppColors.primary : Colors.grey.shade300,
                          width: isAllSelected ? 1.5 : 1,
                        ),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isAllSelected ? AppColors.primary : Colors.grey.shade200,
                          child: Icon(Icons.groups_outlined, color: isAllSelected ? Colors.white : AppColors.primary),
                        ),
                        title: Text(
                          allOptionTitle,
                          style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        subtitle: Text(
                          allOptionSubtitle,
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textSecondary),
                        ),
                        trailing: isAllSelected ? const Icon(Icons.check_circle, color: AppColors.primary) : null,
                        onTap: () {
                          final filter = ref.read(reportFilterProvider);
                          ref.read(reportFilterProvider.notifier).state = filter.copyWith(selectedUserId: 'ALL');
                          Navigator.pop(pickerCtx);
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(),
                  ],
                  const SizedBox(height: 4),
                  Expanded(
                    child: filteredUsers.isEmpty
                        ? Center(
                            child: Text(
                              'No users found matching "$searchQuery"',
                              style: const TextStyle(color: AppColors.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredUsers.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, idx) {
                              final u = filteredUsers[idx];
                              final isSelected = currentUserId == u.id;
                              final initials = u.fullName.isNotEmpty
                                  ? u.fullName.trim().split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase()
                                  : 'U';

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withValues(alpha: 0.1),
                                  child: Text(
                                    initials,
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  u.fullName.isNotEmpty ? u.fullName : 'User (${u.id.substring(0, 6)})',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                    color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  '${u.primaryRole.displayName}${u.email.isNotEmpty ? " • ${u.email}" : ""}',
                                  style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppColors.textSecondary),
                                ),
                                trailing: isSelected ? const Icon(Icons.check_circle, color: AppColors.primary) : null,
                                onTap: () {
                                  final filter = ref.read(reportFilterProvider);
                                  ref.read(reportFilterProvider.notifier).state = filter.copyWith(selectedUserId: u.id);
                                  Navigator.pop(pickerCtx);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    final isAdmin = (profile?.primaryRole.isAdminEquivalent == true) || ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false);
    final isSalesHead = profile?.primaryRole == UserRole.salesHead || (profile?.roles.contains(UserRole.salesHead) ?? false);
    final canSelectUser = isAdmin || isSalesHead;
    final filter = ref.watch(reportFilterProvider);
    final dataAsync = ref.watch(activityReportProvider);
    final isMobile = MediaQuery.of(context).size.width < 800;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else if (isAdmin) {
              context.go(AppRoutes.adminDashboard);
            } else {
              context.go(AppRoutes.salesDashboard);
            }
          },
        ),
        title: const Text("Today's Report"),
        actions: [
          dataAsync.whenOrNull(
            data: (data) => IconButton(
              icon: const Icon(Icons.table_chart_outlined),
              tooltip: 'Export to Excel',
              onPressed: () => _exportReportExcel(context, data),
            ),
          ) ?? const SizedBox.shrink(),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: AppColors.surface,
            child: Column(
              children: [
                if (canSelectUser)
                  Consumer(
                    builder: (context, ref, child) {
                      final usersAsync = ref.watch(allUsersProvider);
                      return usersAsync.when(
                        data: (users) {
                          String selectedUserDisplay = 'Select User';
                          if (filter.selectedUserId == 'ALL') {
                            selectedUserDisplay = 'All Users (All Staff)';
                          } else if (filter.selectedUserId != null) {
                            final found = users.where((u) => u.id == filter.selectedUserId).toList();
                            if (found.isNotEmpty) {
                              selectedUserDisplay = '${found.first.fullName} (${found.first.primaryRole.displayName})';
                            }
                          }

                          return InkWell(
                            onTap: () => _showUserSearchPicker(
                              context,
                              users,
                              filter.selectedUserId,
                              isSalesHead: isSalesHead && !isAdmin,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    filter.selectedUserId == 'ALL' ? Icons.groups_outlined : Icons.person_outline,
                                    color: AppColors.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Staff Member / Report User',
                                          style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textSecondary),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          selectedUserDisplay,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_drop_down, color: AppColors.textSecondary),
                                ],
                              ),
                            ),
                          );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (_, __) => const Text('Error loading users'),
                      );
                    },
                  ),
                if (canSelectUser) const SizedBox(height: 16),
                
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: filter.dateRangeType,
                        decoration: const InputDecoration(
                          labelText: 'Date Range',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'today', child: Text('Today')),
                          DropdownMenuItem(value: 'week', child: Text('This Week')),
                          DropdownMenuItem(value: 'month', child: Text('This Month')),
                          DropdownMenuItem(value: 'custom', child: Text('Custom Range')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            if (val == 'custom') {
                              _selectCustomDateRange(context);
                            } else {
                              ref.read(reportFilterProvider.notifier).state = filter.copyWith(dateRangeType: val);
                            }
                          }
                        },
                      ),
                    ),
                    if (filter.dateRangeType == 'custom') ...[
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.date_range, color: AppColors.primary),
                        onPressed: () => _selectCustomDateRange(context),
                        tooltip: 'Select Custom Dates',
                      ),
                    ]
                  ],
                ),
                if (filter.dateRangeType == 'custom' && filter.customStartDate != null && filter.customEndDate != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      'Selected: ${DateFormat('dd MMM yyyy').format(filter.customStartDate!)} - ${DateFormat('dd MMM yyyy').format(filter.customEndDate!)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
          if (isMobile)
            dataAsync.whenOrNull(
              data: (data) => Container(
                color: AppColors.surface,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal.shade700,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _exportReportExcel(context, data),
                        icon: const Icon(Icons.table_chart_outlined, size: 18, color: Colors.white),
                        label: const Text(
                          'Export Excel',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _showPdfSectionPicker(context, data),
                        icon: const Icon(Icons.picture_as_pdf, size: 18, color: Colors.white),
                        label: const Text(
                          'Download PDF',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ) ?? const SizedBox.shrink(),
          const SizedBox(height: 8),
          
          Expanded(
            child: dataAsync.when(
              data: (data) {
                final isEmpty = data.customers.isEmpty &&
                    data.pipelines.isEmpty &&
                    data.complaints.isEmpty &&
                    data.stepAuditLogs.isEmpty &&
                    data.communications.isEmpty &&
                    data.leads.isEmpty &&
                    data.prospects.isEmpty &&
                    data.conversions.isEmpty &&
                    data.dailyTasks.isEmpty;

                if (isEmpty) {
                  return const Center(child: Text('No activity found for the selected period.', style: TextStyle(color: AppColors.textSecondary)));
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (data.dailyTasks.isNotEmpty) ...[
                      _buildSection(
                        'Daily Tasks Completed (${data.dailyTasks.length})',
                        data.dailyTasks,
                        (t) => t['customer_name'] ?? 'Task',
                        (t) {
                          final desc = t['task_description'] ?? '-';
                          final time = t['completed_at'] != null
                              ? DateFormat('hh:mm a').format(DateTime.tryParse(t['completed_at'])?.toLocal() ?? DateTime.now())
                              : '';
                          return time.isNotEmpty ? '$desc | $time' : desc;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildSection('Customers Added (${data.customers.length})', data.customers, (c) => c['customer_name'] ?? 'Unnamed', (c) => 'Phone: ${c['phone'] ?? '-'} | ID: ${c['id']}'),
                    const SizedBox(height: 16),
                    _buildSection('Deals Created (${data.pipelines.length})', data.pipelines, 
                      (p) {
                         final customerName = p['customers'] != null ? p['customers']['customer_name'] : 'Unknown';
                         final productName = p['products'] != null ? p['products']['name'] : 'Unknown';
                         return '$customerName - $productName';
                      }, 
                      (p) => 'Pipeline ID: ${p['id']} | Status: ${p['status']}'),
                    const SizedBox(height: 16),
                    _buildSection('Deal Steps Finished / Updated (${data.stepAuditLogs.length})', data.stepAuditLogs,
                      (s) {
                        final pipeline = s['sales_pipelines'] as Map<String, dynamic>?;
                        final cust = pipeline?['customers'] as Map<String, dynamic>?;
                        final prod = pipeline?['products'] as Map<String, dynamic>?;
                        final cName = cust?['customer_name'] ?? '';
                        final pName = prod?['name'] ?? '';
                        final dealTitle = [cName, pName].where((e) => e.isNotEmpty).join(' - ');
                        final stepTitle = s['step_name']?.toString().toUpperCase() ?? 'STEP';
                        return dealTitle.isNotEmpty ? '$dealTitle • $stepTitle' : 'Step: $stepTitle';
                      },
                      (s) {
                        final action = s['action'] ?? 'updated';
                        final notes = s['notes'] != null && s['notes'].toString().isNotEmpty ? ' | ${s['notes']}' : '';
                        final time = s['performed_at'] != null ? DateFormat('dd MMM, hh:mm a').format(DateTime.tryParse(s['performed_at']) ?? DateTime.now()) : '';
                        return 'Action: $action$notes | $time';
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildSection('Lead Communication Logs (${data.communications.length})', data.communications,
                      (comm) {
                        final lead = comm['crm_leads'] as Map<String, dynamic>?;
                        final leadName = lead?['prospect_name'] ?? 'Lead';
                        final type = comm['type'] ?? 'Log';
                        return '$leadName • $type';
                      },
                      (comm) {
                        final summary = comm['summary'] ?? '-';
                        final time = comm['created_at'] != null ? DateFormat('dd MMM, hh:mm a').format(DateTime.tryParse(comm['created_at']) ?? DateTime.now()) : '';
                        return '$summary | $time';
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildSection('Leads Added (${data.leads.length})', data.leads,
                      (l) => '${l['prospect_name'] ?? 'Lead'} - ${l['product_name'] ?? ''}',
                      (l) => 'Est. Value: ₹${l['estimated_value'] ?? 0} | Status: ${l['status'] ?? 'New'}',
                    ),
                    const SizedBox(height: 16),
                    _buildSection('Prospects Added (${data.prospects.length})', data.prospects,
                      (pr) => pr['name'] ?? 'Prospect',
                      (pr) => 'Phone: ${pr['phone'] ?? '-'} | Source: ${pr['source'] ?? '-'}',
                    ),
                    const SizedBox(height: 16),
                    _buildSection('Conversions (${data.conversions.length})', data.conversions,
                      (conv) => '${conv['type']}: ${conv['name']}',
                      (conv) {
                        final time = conv['time'] != null ? DateFormat('dd MMM, hh:mm a').format(DateTime.tryParse(conv['time']) ?? DateTime.now()) : '';
                        return '${conv['details']} | $time';
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildSection('Complaints Handled (${data.complaints.length})', data.complaints, (c) => c['title'] ?? 'Complaint', (c) => 'Ticket: ${c['ticket_number'] ?? c['id']}'),
                    SizedBox(height: isMobile ? (80.0 + MediaQuery.of(context).viewPadding.bottom) : 40.0),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
      floatingActionButton: isMobile
          ? null
          : dataAsync.whenOrNull(
              data: (data) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.extended(
                    heroTag: 'export_excel_fab',
                    onPressed: () => _exportReportExcel(context, data),
                    icon: const Icon(Icons.table_chart_outlined, size: 18, color: Colors.white),
                    label: const Text('Export Excel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                  ),
                  const SizedBox(width: 12),
                  FloatingActionButton.extended(
                    heroTag: 'download_pdf_fab',
                    onPressed: () => _showPdfSectionPicker(context, data),
                    icon: const Icon(Icons.picture_as_pdf, size: 18, color: Colors.white),
                    label: const Text('Download PDF', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildSection(String title, List<Map<String, dynamic>> items, String Function(Map<String, dynamic>) getTitle, String Function(Map<String, dynamic>) getSubtitle) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary)),
        const SizedBox(height: 8),
        ...items.map((item) => Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: 1,
          child: ListTile(
            title: Text(getTitle(item), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: Text(getSubtitle(item), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
        )),
      ],
    );
  }
}
