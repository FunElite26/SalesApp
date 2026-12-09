import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/models/user_role.dart';
import '../../../core/providers/supabase_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/models/prospect_model.dart';
import '../providers/crm_providers.dart';
import '../../../core/services/record_edit_permissions.dart';
import '../widgets/crm_delete_dialog.dart';
import '../widgets/product_combo_selector.dart';

class ProspectDetailScreen extends ConsumerStatefulWidget {
  final String id;

  const ProspectDetailScreen({super.key, required this.id});

  @override
  ConsumerState<ProspectDetailScreen> createState() => _ProspectDetailScreenState();
}

class _ProspectDetailScreenState extends ConsumerState<ProspectDetailScreen> {
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(prospectsProvider.notifier).load();
    });
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await Future.wait([
        ref.read(prospectsProvider.notifier).load(refresh: false),
        ref.read(leadsProvider.notifier).load(refresh: false),
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Text('✓ Prospect details refreshed'),
              ],
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prospectsAsync = ref.watch(prospectsProvider);
    final prospect = ref.watch(prospectByIdProvider(widget.id));
    final profile = ref.watch(currentProfileProvider);

    if (prospect == null) {
      if (prospectsAsync.isLoading) {
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('Prospect Details')),
          body: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Loading prospect details...', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
              ],
            ),
          ),
        );
      }

      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Prospect Details'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/crm/prospects');
              }
            },
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete_outline_rounded, size: 48, color: Color(0xFFEF4444)),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Prospect Not Found',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                const Text(
                  'This prospect may have been deleted or removed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/crm/prospects');
                    }
                  },
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back to Prospects'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final leads = ref.watch(leadsProvider).value ?? [];
    final matchingLead = leads.where((l) =>
        (prospect.convertedToLeadId != null && l.id == prospect.convertedToLeadId) ||
        (l.prospectId != null && l.prospectId == prospect.id) ||
        (prospect.phone.isNotEmpty && l.contactPhone != null && l.contactPhone!.trim() == prospect.phone.trim())).firstOrNull;
    final isConverted = prospect.convertedToLeadId != null || matchingLead != null;
    final leadIdToView = prospect.convertedToLeadId ?? matchingLead?.id;

    final isSalesOrAdmin = (profile?.primaryRole.isSalesOrAdmin ?? false) ||
        (profile?.roles.any((r) => r.isSalesOrAdmin) ?? false);
    final isAdmin = (profile?.primaryRole.isAdminEquivalent == true) ||
        profile?.primaryRole == UserRole.manager ||
        profile?.primaryRole == UserRole.salesHead ||
        profile?.roles.any((r) => r.isAdminEquivalent) == true ||
        profile?.roles.contains(UserRole.salesHead) == true ||
        profile?.roles.contains(UserRole.manager) == true;
    final isOnlyAdmin = (profile?.primaryRole.isAdminEquivalent == true) ||
        profile?.roles.any((r) => r.isAdminEquivalent) == true;
    final isSalesRole = profile?.primaryRole == UserRole.sales ||
        (profile?.roles.contains(UserRole.sales) ?? false);
    final isAssignedToMe = prospect.assignedTo != null && prospect.assignedTo == profile?.id;
    final isCreatedByMe = prospect.createdBy == profile?.id;
    final isTransferredAway = isCreatedByMe && prospect.assignedTo != null && prospect.assignedTo != profile?.id;

    final isCrmStaff = profile?.primaryRole == UserRole.crmStaff ||
        (profile?.roles.contains(UserRole.crmStaff) ?? false);

    final canEdit = isCrmStaff || RecordEditPermissions.canEditRecord(
      userRole: profile?.primaryRole,
      allRoles: profile?.roles ?? [],
      currentUserId: profile?.id,
      creatorId: prospect.createdBy,
      assigneeId: prospect.assignedTo,
    );

    // Can convert if: CRM Staff OR Admin OR (has sales capability AND (assigned to me OR (created by me and not transferred away) OR unassigned))
    final canConvert = !isConverted && (
      isCrmStaff ||
      isAdmin ||
      (isSalesOrAdmin && (
        isAssignedToMe ||
        (isCreatedByMe && !isTransferredAway) ||
        (isSalesRole && (prospect.assignedTo == null || isAssignedToMe || isCreatedByMe))
      ))
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(prospect.name),
        actions: [
          if (canEdit && !isConverted)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit Prospect',
              onPressed: () => _showEditProspectModal(context, ref, prospect),
            ),
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.person_add_alt_1),
              tooltip: 'Transfer / Assign Salesperson',
              onPressed: () => _showTransferModal(context, ref, prospect),
            ),
          if (isOnlyAdmin)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withOpacity(0.25)),
              ),
              child: IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFF87171), size: 20),
                tooltip: 'Delete Prospect (Admin)',
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                onPressed: () => _confirmDeleteProspect(context, ref, prospect),
              ),
            ),
          IconButton(
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _isRefreshing ? null : _handleRefresh,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isRefreshing) const LinearProgressIndicator(minHeight: 2.5),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 100.0),
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isAdmin && prospect.reassignmentRequested)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.shade400, width: 1.5),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '⚠️ REASSIGNMENT REQUESTED',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.brown,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Reason: "${prospect.reassignmentReason ?? 'Salesperson requested reassignment'}"',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isAdmin) ...[
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => _showTransferModal(context, ref, prospect),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber.shade800,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        child: const Text('Reassign', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ],
                ),
              ),
            if (isAdmin && (prospect.reassignmentReason?.contains('Cancelled') == true || (prospect.notes?.contains('[REASSIGNMENT_CANCELLED]') ?? false)))
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blueGrey.shade300, width: 1.5),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: Colors.blueGrey.shade700, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ℹ️ REASSIGNMENT REQUEST CANCELLED',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.blueGrey.shade900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Salesperson cancelled their reassignment request for this prospect.',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: Colors.blueGrey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Header Profile Card
            Card(
              elevation: 0,
              color: isAssignedToMe ? const Color(0xFFFFFBEB) : AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isAssignedToMe ? const Color(0xFFF59E0B) : AppColors.border,
                  width: isAssignedToMe ? 2 : 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: isConverted
                          ? AppColors.success.withOpacity(0.1)
                          : (isAssignedToMe ? const Color(0xFFFEF3C7) : AppColors.primary.withOpacity(0.1)),
                      child: Icon(
                        isConverted
                            ? Icons.check_circle
                            : (isAssignedToMe ? Icons.assignment_ind : Icons.person),
                        size: 40,
                        color: isConverted
                            ? AppColors.success
                            : (isAssignedToMe ? const Color(0xFFD97706) : AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      prospect.name,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    if (prospect.company != null && prospect.company!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(prospect.company!, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                    ],
                    if (isAssignedToMe) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.stars, size: 14, color: Color(0xFFD97706)),
                            SizedBox(width: 6),
                            Text(
                              '🎯 Transferred / Assigned by Admin to You',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Quick Action Buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _QuickActionButton(
                          icon: Icons.phone,
                          label: 'Call',
                          color: AppColors.primary,
                          onTap: () => _makePhoneCall(prospect.phone),
                        ),
                        const SizedBox(width: 24),
                        _QuickActionButton(
                          icon: Icons.chat,
                          label: 'WhatsApp',
                          color: const Color(0xFF25D366),
                          onTap: () => _openWhatsApp(prospect.phone),
                        ),
                        if (prospect.email != null && prospect.email!.isNotEmpty) ...[
                          const SizedBox(width: 24),
                          _QuickActionButton(
                            icon: Icons.email,
                            label: 'Email',
                            color: Colors.blue,
                            onTap: () => _sendEmail(prospect.email!),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Contact & Info Card
            Card(
              elevation: 0,
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Prospect Information', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    const Divider(height: 24),
                    _buildDetailRow(Icons.phone_outlined, 'Phone', prospect.phone),
                    if (prospect.email != null && prospect.email!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(Icons.email_outlined, 'Email', prospect.email!),
                    ],
                    if (prospect.address != null && prospect.address!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(Icons.location_on_outlined, 'Address', prospect.address!),
                    ],
                    if (prospect.gst != null && prospect.gst!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(Icons.receipt_long_outlined, 'GST Number', prospect.gst!),
                    ],
                    const SizedBox(height: 12),
                    _buildDetailRow(Icons.source_outlined, 'Lead Source', prospect.source),
                    const SizedBox(height: 12),
                    _buildDetailRow(
                      Icons.person_outline,
                      'Added By',
                      '${prospect.createdByName ?? "Staff"} (${(prospect.createdByRole ?? "STAFF").toUpperCase()})',
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.assignment_ind_outlined, size: 20, color: AppColors.textSecondary),
                        const SizedBox(width: 12),
                        const SizedBox(
                          width: 110,
                          child: Text(
                            'Assigned To',
                            style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  prospect.assignedByName ?? (prospect.assignedTo != null ? 'Assigned' : 'Not Assigned'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: (prospect.assignedByName != null || prospect.assignedTo != null)
                                        ? AppColors.textPrimary
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                              if (isAdmin) ...[
                                InkWell(
                                  onTap: () => _showTransferModal(context, ref, prospect),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      prospect.assignedTo != null ? 'Reassign' : 'Assign',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                if (prospect.assignedTo != null) ...[
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () => _confirmRemoveProspectAssignment(context, ref, prospect),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.error.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'Remove',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.error,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.person_outline, size: 20, color: AppColors.textSecondary),
                        const SizedBox(width: 12),
                        const SizedBox(
                          width: 110,
                          child: Text(
                            'Created By',
                            style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              Text(
                                prospect.createdByName ?? 'Staff',
                                style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _getRoleTagColor(prospect.createdByRole).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: _getRoleTagColor(prospect.createdByRole).withOpacity(0.4)),
                                ),
                                child: Text(
                                  _formatRoleDisplayName(prospect.createdByRole),
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: _getRoleTagColor(prospect.createdByRole),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildDetailRow(
                      Icons.calendar_today_outlined,
                      'Created Date',
                      '${prospect.createdAt.day.toString().padLeft(2, '0')}/${prospect.createdAt.month.toString().padLeft(2, '0')}/${prospect.createdAt.year}',
                    ),
                    if (prospect.notes != null && prospect.notes!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(Icons.note_alt_outlined, 'Notes', prospect.notes!),
                    ],
                    if (isConverted) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.verified, color: AppColors.success, size: 20),
                          const SizedBox(width: 12),
                          const Text('Status: ', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.successLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('Converted to Lead', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Actions
            if (isConverted && ((profile?.primaryRole.isSalesOrAdmin ?? false) || (profile?.roles.any((r) => r.isSalesOrAdmin) ?? false) || profile?.primaryRole == UserRole.crmStaff || (profile?.roles.contains(UserRole.crmStaff) ?? false)))
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  if (leadIdToView != null && leadIdToView.isNotEmpty) {
                    context.push('/crm/leads/$leadIdToView');
                  } else {
                    context.push('/crm/leads');
                  }
                },
                icon: const Icon(Icons.arrow_forward),
                label: const Text('View Qualified Lead', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              )
            else if (canConvert) ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _showConvertToLeadSheet(context, ref, prospect),
                icon: const Icon(Icons.trending_up, color: Colors.white),
                label: const Text('Convert to Lead', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              if (isAdmin) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Color(0xFF6366F1)),
                    foregroundColor: const Color(0xFF6366F1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _showTransferModal(context, ref, prospect),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Transfer / Reassign to Sales Rep', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ] else if (isSalesRole) ...[
                const SizedBox(height: 12),
                if (prospect.reassignmentRequested)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Colors.red),
                      foregroundColor: Colors.red.shade700,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _confirmCancelReassign(context, ref, prospect),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancel Reassign Request', style: TextStyle(fontWeight: FontWeight.bold)),
                  )
                else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Colors.orange),
                      foregroundColor: Colors.orange.shade800,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _showRequestReassignDialog(context, ref, prospect),
                    icon: const Icon(Icons.outgoing_mail),
                    label: const Text('Request Admin to Reassign Prospect', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ] else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, color: Colors.grey.shade700, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isTransferredAway
                            ? 'Transferred to ${prospect.assignedByName ?? "another sales rep"}. View only.'
                            : 'Prospect logged by you. Sales team will handle follow-up & conversion.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: Colors.grey.shade800,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ],
          ),
        ),
      ),
    ],
  ),
);
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.textSecondary),
        const SizedBox(width: 12),
        SizedBox(width: 100, child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500))),
        Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
      ],
    );
  }

  void _showEditProspectModal(BuildContext context, WidgetRef ref, Prospect prospect) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        bottom: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: _EditProspectSheet(prospect: prospect),
        ),
      ),
    );
  }

  void _showConvertToLeadSheet(BuildContext context, WidgetRef ref, Prospect prospect) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          bottom: true,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: ConvertToLeadForm(prospect: prospect),
          ),
        );
      },
    );
  }

  void _confirmRemoveProspectAssignment(BuildContext context, WidgetRef ref, Prospect prospect) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Assignment'),
        content: Text('Are you sure you want to remove the salesperson assignment for "${prospect.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(prospectsProvider.notifier).unassignProspect(prospectId: prospect.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Assignment removed successfully.'),
                    backgroundColor: AppColors.success,
                  ),
                );
              }
            },
            child: const Text('Remove', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showTransferModal(BuildContext context, WidgetRef ref, Prospect prospect) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          bottom: true,
          child: _AssignProspectDetailSheet(prospect: prospect),
        );
      },
    );
  }

  void _showRequestReassignDialog(BuildContext context, WidgetRef ref, Prospect prospect) {
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request Reassignment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Request Admin to transfer "${prospect.name}" to another salesperson.'),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason for reassignment (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(prospectsProvider.notifier).requestTransfer(
                    prospectId: prospect.id,
                    prospectName: prospect.name,
                    reason: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
                  );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Reassignment request sent to Admin successfully.'),
                    backgroundColor: AppColors.success,
                  ),
                );
              }
            },
            child: const Text('Send Request', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmCancelReassign(BuildContext context, WidgetRef ref, Prospect prospect) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cancel Reassignment Request'),
        content: const Text('Are you sure you want to cancel your reassignment request for this prospect?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Keep Request'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await ref.read(prospectsProvider.notifier).cancelReassignmentRequest(
                prospectId: prospect.id,
                prospectName: prospect.name,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Reassignment request cancelled successfully.'),
                    backgroundColor: AppColors.success,
                  ),
                );
              }
            },
            child: const Text('Cancel Request'),
          ),
        ],
      ),
    );
  }

  Color _getRoleTagColor(String? role) {
    if (role == null) return Colors.grey;
    final r = role.toLowerCase();
    if (r.contains('admin')) return const Color(0xFF6366F1);
    if (r.contains('manager')) return Colors.purple;
    if (r.contains('sales_head')) return Colors.teal;
    if (r.contains('sales')) return const Color(0xFF0284C7);
    if (r.contains('boq')) return const Color(0xFFEC4899);
    if (r.contains('factory')) return const Color(0xFFF59E0B);
    if (r.contains('purchase')) return const Color(0xFF10B981);
    return Colors.blueGrey;
  }

  String _formatRoleDisplayName(String? role) {
    if (role == null || role.isEmpty) return 'Staff';
    final r = role.toLowerCase();
    if (r == 'boq') return 'BOQ Staff';
    if (r == 'factory') return 'Factory Staff';
    if (r == 'purchase') return 'Purchase Staff';
    if (r == 'sales') return 'Sales Executive';
    if (r == 'sales_head') return 'Sales Head';
    if (r == 'admin') return 'Admin';
    if (r == 'manager') return 'Manager';
    return role.toUpperCase();
  }

  Future<void> _makePhoneCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _sendEmail(String email) async {
    final uri = Uri.parse('mailto:$email');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _confirmDeleteProspect(BuildContext context, WidgetRef ref, Prospect prospect) async {
    final isConverted = prospect.convertedToLeadId != null;
    final supabase = ref.read(supabaseClientProvider);
    String? customerId;

    if (isConverted) {
      try {
        final leadRes = await supabase
            .from('crm_leads')
            .select('converted_to_customer_id')
            .eq('id', prospect.convertedToLeadId!)
            .maybeSingle();
        customerId = leadRes?['converted_to_customer_id'] as String?;
      } catch (_) {}

      if (customerId == null) {
        try {
          final custRes = await supabase
              .from('customers')
              .select('id')
              .eq('phone', prospect.phone)
              .maybeSingle();
          customerId = custRes?['id'] as String?;
        } catch (_) {}
      }
    }

    if (!context.mounted) return;

    if (customerId != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => CrmDeleteConvertedDialog(
          recordName: prospect.name,
          recordType: 'Prospect',
        ),
      );

      if (choice == null || choice == 'cancel') return;
      final isBoth = choice == 'crm_and_customer';

      if (!context.mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => CrmDeleteConfirmDialog(
          title: isBoth ? 'Confirm Permanent Delete' : 'Delete from CRM Only',
          message: isBoth
              ? 'Are you sure you want to permanently delete "${prospect.name}" from CRM AND remove their customer profile? This action cannot be undone.'
              : 'Are you sure you want to remove "${prospect.name}" from CRM? Their customer account and sales history will remain safely preserved.',
          confirmLabel: isBoth ? 'Delete Both' : 'Delete from CRM',
          isDestructive: true,
        ),
      );

      if (confirm == true) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => PopScope(
            canPop: false,
            child: Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        isBoth ? 'Deleting from CRM & Customers...' : 'Deleting prospect...',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        try {
          await ref.read(prospectsProvider.notifier).deleteProspect(
                prospectId: prospect.id,
                deleteCustomer: isBoth,
                customerId: customerId,
              );
          await ref.read(leadsProvider.notifier).load();

          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop(); // dismiss progress dialog
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/crm/prospects');
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isBoth
                            ? '✓ Prospect and customer record deleted successfully'
                            : '✓ Prospect deleted successfully',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                backgroundColor: AppColors.success,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop(); // dismiss progress dialog
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Error deleting prospect: $e'),
                    ),
                  ],
                ),
                backgroundColor: AppColors.error,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
      }
    } else {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => CrmDeleteConfirmDialog(
          title: 'Delete Prospect',
          message: 'Are you sure you want to delete prospect "${prospect.name}"? This action cannot be undone.',
          confirmLabel: 'Delete',
          isDestructive: true,
        ),
      );

      if (confirm == true) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => PopScope(
            canPop: false,
            child: Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 22),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        'Deleting prospect...',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        try {
          await ref.read(prospectsProvider.notifier).deleteProspect(prospectId: prospect.id);
          await ref.read(leadsProvider.notifier).load();

          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop(); // dismiss progress dialog
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/crm/prospects');
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '✓ Prospect deleted successfully',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                backgroundColor: AppColors.success,
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 3),
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pop(); // dismiss progress dialog
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Error deleting prospect: $e'),
                    ),
                  ],
                ),
                backgroundColor: AppColors.error,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
      }
    }
  }
}

class _EditProspectSheet extends ConsumerStatefulWidget {
  final Prospect prospect;
  const _EditProspectSheet({required this.prospect});

  @override
  ConsumerState<_EditProspectSheet> createState() => _EditProspectSheetState();
}

class _EditProspectSheetState extends ConsumerState<_EditProspectSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _gstCtrl;
  late final TextEditingController _companyCtrl;
  late final TextEditingController _notesCtrl;
  late String _source;
  bool _isSaving = false;
  String? _nameError;
  String? _phoneError;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.prospect.name);
    _phoneCtrl = TextEditingController(text: widget.prospect.phone);
    _emailCtrl = TextEditingController(text: widget.prospect.email ?? '');
    _addressCtrl = TextEditingController(text: widget.prospect.address ?? '');
    _gstCtrl = TextEditingController(text: widget.prospect.gst ?? '');
    _companyCtrl = TextEditingController(text: widget.prospect.company ?? '');
    _notesCtrl = TextEditingController(text: widget.prospect.notes ?? '');
    _source = widget.prospect.source;
    _nameCtrl.addListener(_onFieldChanged);
    _phoneCtrl.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      _checkLiveDuplicate();
    });
  }

  Future<void> _checkLiveDuplicate() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (name.isEmpty && phone.isEmpty) {
      if (_nameError != null || _phoneError != null) {
        setState(() {
          _nameError = null;
          _phoneError = null;
        });
      }
      return;
    }

    final res = await ref.read(prospectsProvider.notifier).checkDuplicate(
      name: name,
      phone: phone,
      excludeId: widget.prospect.id,
    );

    if (!mounted) return;

    setState(() {
      if (res['is_duplicate'] == true) {
        final field = res['duplicate_field'] as String?;
        final msg = res['message'] as String? ?? 'Duplicate prospect found';
        if (field == 'mobile') {
          _phoneError = msg;
          _nameError = null;
        } else if (field == 'name') {
          _nameError = msg;
          _phoneError = null;
        } else {
          _phoneError = msg;
          _nameError = msg;
        }
      } else {
        _nameError = null;
        _phoneError = null;
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _gstCtrl.dispose();
    _companyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_nameError != null || _phoneError != null) return;

    setState(() => _isSaving = true);
    try {
      final dup = await ref.read(prospectsProvider.notifier).checkDuplicate(
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        excludeId: widget.prospect.id,
      );
      if (dup['is_duplicate'] == true) {
        final field = dup['duplicate_field'] as String?;
        final msg = dup['message'] as String? ?? 'Duplicate prospect found';
        setState(() {
          if (field == 'mobile') {
            _phoneError = msg;
          } else {
            _nameError = msg;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppColors.error),
        );
        return;
      }

      await ref.read(prospectsProvider.notifier).updateProspect(
            prospectId: widget.prospect.id,
            name: _nameCtrl.text,
            phone: _phoneCtrl.text,
            email: _emailCtrl.text,
            address: _addressCtrl.text,
            gst: _gstCtrl.text,
            company: _companyCtrl.text,
            source: _source,
            notes: _notesCtrl.text,
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Prospect details updated successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final cleanMsg = e.toString().replaceFirst(RegExp(r'^Exception:s*'), '');
        final lower = cleanMsg.toLowerCase();
        if (lower.contains('mobile') || lower.contains('phone')) {
          setState(() => _phoneError = cleanMsg);
        } else if (lower.contains('name')) {
          setState(() => _nameError = cleanMsg);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(cleanMsg),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    final canEditName = RecordEditPermissions.canEditField(
      fieldName: 'name',
      userRole: profile?.primaryRole,
      allRoles: profile?.roles ?? [],
      currentUserId: profile?.id,
      creatorId: widget.prospect.createdBy,
      assigneeId: widget.prospect.assignedTo,
    );
    final canEditPhone = RecordEditPermissions.canEditField(
      fieldName: 'phone',
      userRole: profile?.primaryRole,
      allRoles: profile?.roles ?? [],
      currentUserId: profile?.id,
      creatorId: widget.prospect.createdBy,
      assigneeId: widget.prospect.assignedTo,
    );

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Edit Prospect Details',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                enabled: canEditName,
                decoration: InputDecoration(
                  labelText: 'Customer/Business name *',
                  prefixIcon: const Icon(Icons.person_outline),
                  border: const OutlineInputBorder(),
                  errorText: _nameError,
                  helperText: canEditName ? null : 'Only creator or admin can edit name',
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Full name is required' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneCtrl,
                enabled: canEditPhone,
                decoration: InputDecoration(
                  labelText: 'Phone Number *',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  border: const OutlineInputBorder(),
                  errorText: _phoneError,
                  helperText: canEditPhone ? null : 'Only creator or admin can edit phone number',
                ),
                keyboardType: TextInputType.phone,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Phone number is required';
                  if (val.trim().length < 7) return 'Enter a valid phone number';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _companyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Contact Person Name (Optional)',
                        prefixIcon: Icon(Icons.business_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _gstCtrl,
                      decoration: const InputDecoration(
                        labelText: 'GST Number (Optional)',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  prefixIcon: Icon(Icons.note_alt_outlined),
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isSaving ? null : _handleSave,
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignProspectDetailSheet extends ConsumerStatefulWidget {
  final Prospect prospect;

  const _AssignProspectDetailSheet({required this.prospect});

  @override
  ConsumerState<_AssignProspectDetailSheet> createState() => _AssignProspectDetailSheetState();
}

class _AssignProspectDetailSheetState extends ConsumerState<_AssignProspectDetailSheet> {
  String? _selectedSalesUserId;
  bool _isLoading = false;
  bool _fetchingStaff = true;
  List<Map<String, dynamic>> _salesStaff = [];

  @override
  void initState() {
    super.initState();
    _fetchSalesStaff();
  }

  Future<void> _fetchSalesStaff() async {
    setState(() => _fetchingStaff = true);
    try {
      final db = ref.read(supabaseClientProvider);
      dynamic res;
      try {
        res = await db.from('profiles').select('id, full_name, role, roles, email, is_active, deleted_at').order('full_name');
      } catch (_) {
        res = await db.from('profiles').select().order('created_at', ascending: false);
      }

      final list = <Map<String, dynamic>>[];
      for (final r in (res as List? ?? [])) {
        if (r['is_active'] == false || r['deleted_at'] != null) continue;
        final role = (r['role'] as String? ?? '').toLowerCase();
        final rolesList = (r['roles'] is List)
            ? (r['roles'] as List).map((e) => e.toString().toLowerCase()).toList()
            : [];
        final name = (r['full_name'] as String? ?? '').toLowerCase();
        final email = (r['email'] as String? ?? '').toLowerCase();

        // 1. Exclude Admin and General Managers (supervisors who have company-wide access)
        // Keep Sales Heads and Sales Executives
        final isAdminOrManager = role == 'admin' ||
            role == 'administrator' ||
            role == 'manager' ||
            rolesList.contains('admin') ||
            rolesList.contains('administrator') ||
            rolesList.contains('manager') ||
            name.contains('admin') ||
            email.contains('admin');
        if (isAdminOrManager) continue;

        // 2. MUST be Sales Executive or Sales Head
        final isSalesHead = role == 'sales_head' ||
            role == 'saleshead' ||
            rolesList.contains('sales_head') ||
            rolesList.contains('saleshead');
        final isSalesExecutive = role == 'sales' ||
            role == 'sales_executive' ||
            rolesList.contains('sales') ||
            rolesList.contains('sales_executive');

        if (!isSalesExecutive && !isSalesHead) continue;

        final userCopy = Map<String, dynamic>.from(r as Map<String, dynamic>);
        userCopy['is_sales_head'] = isSalesHead;
        list.add(userCopy);
      }

      final finalList = list;

      if (mounted) {
        setState(() {
          _salesStaff = finalList;
          if (_salesStaff.isNotEmpty && _selectedSalesUserId == null) {
            _selectedSalesUserId = _salesStaff.first['id'] as String?;
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching sales staff: $e');
    } finally {
      if (mounted) setState(() => _fetchingStaff = false);
    }
  }

  Future<void> _assign() async {
    if (_selectedSalesUserId == null) return;
    setState(() => _isLoading = true);
    try {
      await ref.read(prospectsProvider.notifier).assignProspect(
            prospectId: widget.prospect.id,
            salesUserId: _selectedSalesUserId!,
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Prospect transferred to salesperson successfully.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error assigning prospect: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Transfer Prospect to Sales Rep',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Assign "${widget.prospect.name}" to a salesperson for follow-ups.',
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          if (_fetchingStaff)
            const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
          else if (_salesStaff.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: Text('No sales representatives found in system.', style: TextStyle(color: AppColors.textSecondary)),
              ),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _selectedSalesUserId,
              decoration: const InputDecoration(
                labelText: 'Select Sales Representative',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_pin_outlined),
              ),
              items: _salesStaff.map((s) {
                final name = s['full_name'] as String? ?? s['email'] as String? ?? 'Sales Staff';
                final isHead = s['is_sales_head'] == true;
                return DropdownMenuItem<String>(
                  value: s['id'] as String,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isHead ? Colors.teal.withOpacity(0.12) : AppColors.primary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isHead ? 'SALES HEAD' : 'SALES EXECUTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isHead ? Colors.teal.shade800 : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (val) => setState(() => _selectedSalesUserId = val),
            ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _isLoading || _selectedSalesUserId == null ? null : _assign,
            child: _isLoading
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Confirm Transfer', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          if (widget.prospect.assignedTo != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.person_remove_outlined, size: 16, color: AppColors.error),
              label: const Text('Remove Assignment (Unassign)', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.error),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _isLoading
                  ? null
                  : () async {
                      setState(() => _isLoading = true);
                      try {
                        await ref.read(prospectsProvider.notifier).unassignProspect(prospectId: widget.prospect.id);
                        if (mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('✅ Prospect assignment removed.'),
                              backgroundColor: AppColors.success,
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error removing assignment: $e'), backgroundColor: AppColors.error),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _isLoading = false);
                      }
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class ConvertToLeadForm extends ConsumerStatefulWidget {
  final Prospect prospect;

  const ConvertToLeadForm({super.key, required this.prospect});

  @override
  ConsumerState<ConvertToLeadForm> createState() => _ConvertToLeadFormState();
}

class _ConvertToLeadFormState extends ConsumerState<ConvertToLeadForm> {
  final _formKey = GlobalKey<FormState>();
  List<ProductComboItem> _selectedProducts = [];
  List<ProductComboItem> _availableCombos = [];
  String? _productError;
  final _valCtrl = TextEditingController(text: '0.00');
  final _notesCtrl = TextEditingController();
  DateTime? _expectedDate;
  bool _isConverting = false;

  @override
  void initState() {
    super.initState();
    _availableCombos = List<ProductComboItem>.from(ProductComboItem.defaultCombos);
    _loadCombos();
  }

  Future<void> _loadCombos() async {
    try {
      final combos = await ProductComboItem.loadCombos(ref.read(supabaseClientProvider));
      if (mounted && combos.isNotEmpty) {
        setState(() {
          _availableCombos = combos;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _valCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _onProductsChanged(List<ProductComboItem> items) {
    setState(() {
      _selectedProducts = items;
      _productError = items.isEmpty ? 'Please select at least one product' : null;
      final total = items.fold<double>(0.0, (sum, i) => sum + i.price);
      _valCtrl.text = total > 0 ? total.toStringAsFixed(2) : '0.00';
    });
  }

  Future<void> _handleConvert() async {
    if (_selectedProducts.isEmpty) {
      setState(() => _productError = 'Please select at least one product');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isConverting = true);
    try {
      final joinedProductName = _selectedProducts.map((p) => p.displayName).join(', ');
      final joinedCapacity = _selectedProducts
          .map((p) => p.capacity)
          .whereType<String>()
          .where((c) => c.isNotEmpty)
          .join(', ');
      final totalValue = double.tryParse(_valCtrl.text.trim()) ??
          _selectedProducts.fold<double>(0.0, (sum, i) => sum + i.price);

      final leadId = await ref.read(prospectsProvider.notifier).convertToLead(
            prospectId: widget.prospect.id,
            prospectName: widget.prospect.name,
            contactPhone: widget.prospect.phone,
            productName: joinedProductName,
            estimatedValue: totalValue,
            expectedDate: _expectedDate,
            notes: _notesCtrl.text.trim(),
            capacity: joinedCapacity.isNotEmpty ? joinedCapacity : null,
            components: _selectedProducts.map((p) => p.toComponentMap()).toList(),
          );

      if (mounted) {
        context.pop();
        ref.read(leadsProvider.notifier).load(refresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✓ Converted to Lead successfully!'), backgroundColor: AppColors.success),
        );
        if (leadId != null) {
          context.push('/crm/leads/$leadId');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error converting to lead: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isConverting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableHeight = MediaQuery.of(context).size.height - MediaQuery.of(context).viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: (availableHeight * 0.9).clamp(320.0, double.infinity)),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Convert to Qualified Lead',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Converting "${widget.prospect.name}" into an active deal opportunity.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 20),

              MultiProductSelectorField(
                selectedItems: _selectedProducts,
                availableItems: _availableCombos,
                onChanged: _onProductsChanged,
                errorText: _productError,
              ),

              const SizedBox(height: 16),
              TextFormField(
                controller: _valCtrl,
                readOnly: true,
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Estimated Deal Value (₹) *',
                  hintText: '0.00',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.currency_rupee),
                  helperText: 'Auto-calculated from selected items price',
                  filled: true,
                  fillColor: Colors.grey.shade100,
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Deal value is required';
                  final numVal = double.tryParse(val.trim());
                  if (numVal == null || numVal < 0) return 'Enter a valid amount';
                  return null;
                },
              ),

              const SizedBox(height: 16),
              InkWell(
                onTap: () async {
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _expectedDate ?? today.add(const Duration(days: 14)),
                    firstDate: today.add(const Duration(days: 1)),
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setState(() => _expectedDate = picked);
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Expected Closing Date (Optional)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.event_outlined),
                  ),
                  child: Text(
                    _expectedDate != null
                        ? '${_expectedDate!.day}/${_expectedDate!.month}/${_expectedDate!.year}'
                        : 'Select date',
                    style: TextStyle(
                      color: _expectedDate != null ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),
              TextFormField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Requirement Notes (Optional)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
                maxLines: 3,
              ),

              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isConverting ? null : _handleConvert,
                child: _isConverting
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Confirm Conversion', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
