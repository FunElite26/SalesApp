import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/pm_tokens.dart';
import '../../providers/pm_mode_provider.dart';
import '../../providers/pm_company_provider.dart';
import '../../providers/pm_providers.dart';
import '../widgets/pm_header_bar.dart';
import '../widgets/pm_stat_card.dart';
import '../widgets/pm_directory_table.dart';
import '../widgets/pm_button.dart';
import '../widgets/pm_pdf_preview_modal.dart';
import '../widgets/pm_excel_preview_modal.dart';
import '../widgets/pm_excel_import_modal.dart';
import '../widgets/pm_excel_bulk_update_modal.dart';
import '../widgets/pm_payment_date_filter_bar.dart';
import '../widgets/pm_card.dart';
import '../widgets/pm_badge.dart';
import '../../data/repositories/pm_ledger_repository.dart';

class PmDashboardScreen extends ConsumerStatefulWidget {
  const PmDashboardScreen({super.key});

  @override
  ConsumerState<PmDashboardScreen> createState() => _PmDashboardScreenState();
}

class _PmDashboardScreenState extends ConsumerState<PmDashboardScreen> {
  String _searchQuery = '';
  bool _showCustomerPayments = false;
  final _currencyFormat = NumberFormat('#,##,##0', 'en_IN');
  final _dateFormat = DateFormat('dd MMM yyyy');

  @override
  Widget build(BuildContext context) {
    final pm = context.pm;
    final mode = ref.watch(pmRecordModeProvider);
    final isPurchase = mode.isPurchase;
    final activeCompany = ref.watch(pmActiveCompanyProvider);

    final AsyncValue<List<dynamic>> recordsAsync = isPurchase
        ? ref.watch(pmPurchasesListProvider)
        : ref.watch(pmProjectsListProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: pm.background,
        body: SafeArea(
          child: Column(
            children: [
              // Header Bar
              PmHeaderBar(
                searchQuery: _searchQuery,
                onSearchChanged: (val) =>
                    setState(() => _searchQuery = val.trim()),
                onRefresh: () {
                  if (isPurchase) {
                    ref.invalidate(pmPurchasesListProvider);
                  } else {
                    ref.invalidate(pmProjectsListProvider);
                  }
                },
              ),

              // Content Body
              Expanded(
                child: recordsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.triangleAlert,
                            size: 40, color: pm.destructive),
                        const SizedBox(height: 12),
                        Text('Error loading records: $err',
                            style: TextStyle(color: pm.destructive)),
                        const SizedBox(height: 12),
                        PmButton(
                          size: PmButtonSize.sm,
                          onPressed: () {
                            if (isPurchase) {
                              ref.invalidate(pmPurchasesListProvider);
                            } else {
                              ref.invalidate(pmProjectsListProvider);
                            }
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  data: (records) {
                    final filtered = _searchQuery.isEmpty
                        ? records
                        : records.where((dynamic r) {
                            final q = _searchQuery.toLowerCase();
                            final siteName =
                                (r.siteName ?? '').toString().toLowerCase();
                            final party = (r.partyPrintName ?? '')
                                .toString()
                                .toLowerCase();
                            final mob =
                                (r.mobileNumber ?? '').toString().toLowerCase();
                            final addr =
                                (r.address ?? '').toString().toLowerCase();
                            final idNo = r.idNo.toString();
                            return siteName.contains(q) ||
                                party.contains(q) ||
                                mob.contains(q) ||
                                addr.contains(q) ||
                                idNo.contains(q);
                          }).toList();

                    // Compute summary totals
                    double totalOrder = 0;
                    double totalPaid = 0;
                    double totalBalance = 0;

                    for (final dynamic r in records) {
                      totalOrder += (r.orderValue as num).toDouble();
                      totalPaid += (r.paymentReceived as num).toDouble();
                      totalBalance += (r.balance as num).toDouble();
                    }

                    return RefreshIndicator(
                      onRefresh: () async {
                        if (isPurchase) {
                          ref.invalidate(pmPurchasesListProvider);
                        } else {
                          ref.invalidate(pmProjectsListProvider);
                        }
                      },
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // KPI Summary Cards
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isWide = constraints.maxWidth > 900;
                                final cards = [
                                  PmStatCard(
                                    title: isPurchase
                                        ? 'Active Vendors'
                                        : 'Active Projects',
                                    value: records.length.toString(),
                                    description: isPurchase
                                        ? 'Total vendors managed'
                                        : 'Total projects managed',
                                    icon: const Icon(LucideIcons.briefcase),
                                    iconBgColor: const Color(0xFFEFF6FF),
                                    iconColor: const Color(0xFF2563EB),
                                  ),
                                  PmStatCard(
                                    title: isPurchase
                                        ? 'Quotation Value'
                                        : 'Total Order Value',
                                    value:
                                        '₹${_currencyFormat.format(totalOrder)}',
                                    description: 'Combined contract values',
                                    icon: const Icon(LucideIcons.indianRupee),
                                    iconBgColor: const Color(0xFFECFDF5),
                                    iconColor: const Color(0xFF059669),
                                  ),
                                  PmStatCard(
                                    title: isPurchase
                                        ? 'Payment Paid'
                                        : 'Payment Received',
                                    value:
                                        '₹${_currencyFormat.format(totalPaid)}',
                                    description: isPurchase
                                        ? 'Total payments made'
                                        : 'Total funds collected',
                                    icon: const Icon(LucideIcons.wallet),
                                    iconBgColor: const Color(0xFFF5F3FF),
                                    iconColor: const Color(0xFF7C3AED),
                                  ),
                                  PmStatCard(
                                    title: 'Outstanding Balance',
                                    value:
                                        '₹${_currencyFormat.format(totalBalance)}',
                                    description: isPurchase
                                        ? 'Pending payment balance'
                                        : 'Remaining to be collected',
                                    icon: const Icon(LucideIcons.trendingDown),
                                    iconBgColor: const Color(0xFFFFF1F2),
                                    iconColor: const Color(0xFFE11D48),
                                  ),
                                ];

                                if (isWide) {
                                  return Row(
                                    children: cards
                                        .map((c) => Expanded(
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6),
                                                child: c,
                                              ),
                                            ))
                                        .toList(),
                                  );
                                }

                                // 2x2 Grid on phone or small devices (Request 4)
                                final halfWidth =
                                    (constraints.maxWidth - 10) / 2;
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: cards
                                      .map((c) => SizedBox(
                                            width: halfWidth,
                                            child: c,
                                          ))
                                      .toList(),
                                );
                              },
                            ),

                            const SizedBox(height: 20),

                            _buildViewModeToggle(isPurchase: isPurchase),
                            const SizedBox(height: 16),

                            if (_showCustomerPayments)
                              _buildPaymentsSection(context, isPurchase: isPurchase)
                            else ...[
                            // Table Title & Action Bar (Matching Screenshot 1)
                            LayoutBuilder(
                              builder: (context, actionConstraints) {
                                final isMobile =
                                    actionConstraints.maxWidth < 700;
                                final titleColumn = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isPurchase
                                          ? 'Vendor Directory'
                                          : 'Project Directory',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F172A),
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isPurchase
                                          ? 'Manage and track all vendor purchase accounts'
                                          : 'Manage and track all installation sites',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFF64748B)),
                                    ),
                                  ],
                                );

                                final actionPills = Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    // Total count pill
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius:
                                            BorderRadius.circular(9999),
                                        border: Border.all(
                                            color: const Color(0xFFBFDBFE)),
                                      ),
                                      child: Text(
                                        '${filtered.length} Total',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF005CE6),
                                        ),
                                      ),
                                    ),
                                    // Filter pill
                                    InkWell(
                                      onTap: () => context.push('/pm/filter'),
                                      borderRadius: BorderRadius.circular(9999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          border: Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.slidersHorizontal,
                                                size: 13,
                                                color: Color(0xFF005CE6)),
                                            SizedBox(width: 6),
                                            Text('Filter',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Generate PDF pill
                                    InkWell(
                                      onTap: () {
                                        showDialog(
                                          context: context,
                                          builder: (ctx) => PmPdfPreviewModal(
                                            records: filtered,
                                            companyName: activeCompany.name,
                                            isPurchase: isPurchase,
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(9999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          border: Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.fileText,
                                                size: 13,
                                                color: Color(0xFFEF4444)),
                                            SizedBox(width: 6),
                                            Text('Generate PDF',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Export to Excel pill
                                    InkWell(
                                      onTap: () {
                                        showDialog(
                                          context: context,
                                          builder: (ctx) => PmExcelPreviewModal(
                                            records: filtered,
                                            companyName: activeCompany.name,
                                            isPurchase: isPurchase,
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(9999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          border: Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.fileSpreadsheet,
                                                size: 13,
                                                color: Color(0xFF16A34A)),
                                            SizedBox(width: 6),
                                            Text('Export to Excel',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Update via Excel pill
                                    InkWell(
                                      onTap: () {
                                        showDialog(
                                          context: context,
                                          builder: (ctx) =>
                                              PmExcelBulkUpdateModal(
                                            isPurchase: isPurchase,
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(9999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          border: Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.refreshCw,
                                                size: 13,
                                                color: Color(0xFF8B5CF6)),
                                            SizedBox(width: 6),
                                            Text('Update via Excel',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Import Excel pill
                                    InkWell(
                                      onTap: () {
                                        showDialog(
                                          context: context,
                                          builder: (ctx) => PmExcelImportModal(
                                            isPurchase: isPurchase,
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(9999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          border: Border.all(
                                              color: const Color(0xFFBFDBFE)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.upload,
                                                size: 13,
                                                color: Color(0xFF005CE6)),
                                            SizedBox(width: 6),
                                            Text('Import Excel',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF005CE6))),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );

                                if (isMobile) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      titleColumn,
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          // Total count pill
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius:
                                                  BorderRadius.circular(9999),
                                              border: Border.all(
                                                  color:
                                                      const Color(0xFFBFDBFE)),
                                            ),
                                            child: Text(
                                              '${filtered.length} Total',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF005CE6),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // Tools dropdown menu (Request 5)
                                          PopupMenuButton<String>(
                                            tooltip: 'Tools & Actions',
                                            offset: const Offset(0, 36),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12)),
                                            onSelected: (val) {
                                              if (val == 'filter') {
                                                context.push('/pm/filter');
                                              } else if (val == 'pdf') {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) =>
                                                      PmPdfPreviewModal(
                                                    records: filtered,
                                                    companyName:
                                                        activeCompany.name,
                                                    isPurchase: isPurchase,
                                                  ),
                                                );
                                              } else if (val ==
                                                  'export_excel') {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) =>
                                                      PmExcelPreviewModal(
                                                    records: filtered,
                                                    companyName:
                                                        activeCompany.name,
                                                    isPurchase: isPurchase,
                                                  ),
                                                );
                                              } else if (val ==
                                                  'update_excel') {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) =>
                                                      PmExcelBulkUpdateModal(
                                                    isPurchase: isPurchase,
                                                  ),
                                                );
                                              } else if (val ==
                                                  'import_excel') {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) =>
                                                      PmExcelImportModal(
                                                    isPurchase: isPurchase,
                                                  ),
                                                );
                                              }
                                            },
                                            itemBuilder: (ctx) => [
                                              const PopupMenuItem(
                                                value: 'filter',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                        LucideIcons
                                                            .slidersHorizontal,
                                                        size: 15,
                                                        color:
                                                            Color(0xFF005CE6)),
                                                    SizedBox(width: 10),
                                                    Text('Filter Records',
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'pdf',
                                                child: Row(
                                                  children: [
                                                    Icon(LucideIcons.fileText,
                                                        size: 15,
                                                        color:
                                                            Color(0xFFEF4444)),
                                                    SizedBox(width: 10),
                                                    Text('Generate PDF',
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'export_excel',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                        LucideIcons
                                                            .fileSpreadsheet,
                                                        size: 15,
                                                        color:
                                                            Color(0xFF16A34A)),
                                                    SizedBox(width: 10),
                                                    Text('Export to Excel',
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'update_excel',
                                                child: Row(
                                                  children: [
                                                    Icon(LucideIcons.refreshCw,
                                                        size: 15,
                                                        color:
                                                            Color(0xFF8B5CF6)),
                                                    SizedBox(width: 10),
                                                    Text('Update via Excel',
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'import_excel',
                                                child: Row(
                                                  children: [
                                                    Icon(LucideIcons.upload,
                                                        size: 15,
                                                        color:
                                                            Color(0xFF005CE6)),
                                                    SizedBox(width: 10),
                                                    Text('Import Excel',
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 6),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(9999),
                                                border: Border.all(
                                                    color: const Color(
                                                        0xFFCBD5E1)),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(LucideIcons.wrench,
                                                      size: 13,
                                                      color: Color(0xFF005CE6)),
                                                  SizedBox(width: 6),
                                                  Text(
                                                    'Tools',
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            Color(0xFF0F172A)),
                                                  ),
                                                  SizedBox(width: 4),
                                                  Icon(LucideIcons.chevronDown,
                                                      size: 13,
                                                      color: Color(0xFF64748B)),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                }

                                return Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    titleColumn,
                                    actionPills,
                                  ],
                                );
                              },
                            ),

                            const SizedBox(height: 12),

                            // Directory Table Widget
                            PmDirectoryTable(
                              records: filtered,
                              isPurchase: isPurchase,
                              onBulkDelete: (ids) async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title:
                                        const Text('Delete Selected Records?'),
                                    content: Text(
                                        'Are you sure you want to permanently delete ${ids.length} records? This cannot be undone.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        style: ElevatedButton.styleFrom(
                                            backgroundColor: pm.destructive),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirmed == true) {
                                  if (isPurchase) {
                                    await ref
                                        .read(pmPurchasesRepositoryProvider)
                                        .bulkDeletePurchases(ids);
                                    ref.invalidate(pmPurchasesListProvider);
                                  } else {
                                    await ref
                                        .read(pmProjectsRepositoryProvider)
                                        .bulkDeleteProjects(ids);
                                    ref.invalidate(pmProjectsListProvider);
                                  }
                                }
                              },
                            ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewModeToggle({required bool isPurchase}) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeChip(
            label: isPurchase ? 'Vendor Directory' : 'Project Directory',
            icon: LucideIcons.folderKanban,
            selected: !_showCustomerPayments,
            onTap: () => setState(() => _showCustomerPayments = false),
          ),
          const SizedBox(width: 4),
          _buildModeChip(
            label: isPurchase ? 'Vendor Payment' : 'Customer Payments',
            icon: LucideIcons.indianRupee,
            selected: _showCustomerPayments,
            onTap: () => setState(() => _showCustomerPayments = true),
          ),
        ],
      ),
    );
  }

  Widget _buildModeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF005CE6) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentsSection(BuildContext context, {required bool isPurchase}) {
    final pm = context.pm;
    final filterProvider = isPurchase
        ? vendorPaymentsDateFilterProvider
        : customerPaymentsDateFilterProvider;
    final listProvider = isPurchase
        ? pmVendorPaymentsListProvider
        : pmCustomerPaymentsListProvider;
    final dateFilter = ref.watch(filterProvider);
    final paymentsAsync = ref.watch(listProvider);

    final title = isPurchase ? 'Vendor Payment' : 'Customer Payments';
    final subtitle = isPurchase
        ? 'Filter vendor payments by week, month, or custom date range'
        : 'Filter customer payments by week, month, or custom date range';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PmCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Refresh Payments',
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    onPressed: () => ref.invalidate(listProvider),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              PmPaymentDateFilterBar(
                filter: dateFilter,
                onChanged: (next) {
                  ref.read(filterProvider.notifier).state = next;
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        paymentsAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (err, _) => PmCard(
            padding: const EdgeInsets.all(20),
            child: Text(
              'Error loading ${isPurchase ? 'vendor' : 'customer'} payments: $err',
              style: TextStyle(color: pm.destructive),
            ),
          ),
          data: (allPayments) {
            final q = _searchQuery.toLowerCase();
            final payments = q.isEmpty
                ? allPayments
                : allPayments.where((p) {
                    return p.siteName.toLowerCase().contains(q) ||
                        (p.partyName?.toLowerCase().contains(q) ?? false) ||
                        (p.entry.particulars?.toLowerCase().contains(q) ??
                            false) ||
                        (p.entry.paymentType?.toLowerCase().contains(q) ??
                            false) ||
                        p.idNo.toString().contains(q);
                  }).toList();

            final totalCollected = payments.fold<double>(
              0.0,
              (sum, p) => sum + p.entry.paymentReceived,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${payments.length} Payment${payments.length == 1 ? '' : 's'} (${dateFilter.rangeSummary})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF166534),
                        ),
                      ),
                      Text(
                        'Total: ₹${_currencyFormat.format(totalCollected)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (payments.isEmpty)
                  PmCard(
                    padding: const EdgeInsets.symmetric(
                        vertical: 40, horizontal: 16),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            LucideIcons.wallet,
                            size: 38,
                            color: pm.mutedForeground.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No ${isPurchase ? 'vendor' : 'customer'} payments found for ${dateFilter.rangeSummary}.',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: pm.foreground,
                            ),
                          ),
                          if (dateFilter.isActive) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () {
                                ref.read(filterProvider.notifier).state =
                                    const PmPaymentDateFilter();
                              },
                              child: const Text('Show All Payments'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  ...payments.map((PmCustomerPaymentItem item) {
                    final e = item.entry;
                    final displayParty =
                        (item.partyName != null && item.partyName!.isNotEmpty)
                            ? item.partyName!
                            : item.siteName;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: PmCard(
                        padding: const EdgeInsets.all(12),
                        onTap: () => context.push(
                          isPurchase
                              ? '/pm/projects/${item.projectId}?mode=purchase'
                              : '/pm/projects/${item.projectId}',
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Center(
                                child: Icon(
                                  LucideIcons.arrowDownLeft,
                                  size: 18,
                                  color: Color(0xFF16A34A),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          displayParty,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      PmBadge(
                                        label: '#${item.idNo}',
                                        variant: PmBadgeVariant.secondary,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        _dateFormat.format(e.date),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                      Text(
                                        '• ${(e.paymentType ?? "ONLINE").toUpperCase()}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ),
                                      if (e.particulars != null &&
                                          e.particulars!.trim().isNotEmpty)
                                        Text(
                                          '• ${e.particulars!}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${isPurchase ? '-' : '+'} ₹${_currencyFormat.format(e.paymentReceived)}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: isPurchase
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF16A34A),
                                  ),
                                ),
                                const Icon(
                                  LucideIcons.chevronRight,
                                  size: 14,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ],
    );
  }
}
