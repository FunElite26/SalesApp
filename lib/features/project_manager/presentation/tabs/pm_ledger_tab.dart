import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/pm_tokens.dart';
import '../../providers/pm_providers.dart';
import '../../providers/pm_company_provider.dart';
import '../../data/models/pm_ledger_entry.dart';
import '../../data/models/pm_payment_term.dart';
import '../../data/models/pm_expense.dart';
import '../../data/models/pm_calling_record.dart';
import '../../data/models/pm_checklist_item.dart';
import '../../data/models/pm_work_remark.dart';
import '../../data/services/pm_pdf_service.dart';
import '../../data/services/pm_excel_service.dart';
import '../../../../core/widgets/pdf_preview_screen.dart';
import '../../../../core/widgets/export_preview_dialog.dart';
import '../widgets/pm_payment_date_filter_bar.dart';

class PmLedgerTab extends ConsumerStatefulWidget {
  final String recordId;
  final dynamic project;
  final bool isPurchase;
  final VoidCallback onRefresh;

  const PmLedgerTab({
    super.key,
    required this.recordId,
    required this.project,
    this.isPurchase = false,
    required this.onRefresh,
  });

  @override
  ConsumerState<PmLedgerTab> createState() => _PmLedgerTabState();
}

class _PmLedgerTabState extends ConsumerState<PmLedgerTab> {
  final _currencyFormat = NumberFormat('#,##,##0', 'en_IN');
  final _dateFormat = DateFormat('dd/MM/yyyy');
  PmPaymentDateFilter _dateFilter = const PmPaymentDateFilter();

  void _showAddEditDialog([PmLedgerEntry? entry, int? nextSr]) {
    showDialog(
      context: context,
      builder: (ctx) => _AddEditLedgerModal(
        recordId: widget.recordId,
        entry: entry,
        nextSrNo: nextSr ?? 1,
        isPurchase: widget.isPurchase,
        onSaved: () async {
          if (widget.isPurchase) {
            await ref
                .read(pmPurchasesRepositoryProvider)
                .syncPurchaseTotals(widget.recordId);
          } else {
            await ref
                .read(pmProjectsRepositoryProvider)
                .syncProjectTotals(widget.recordId);
          }
          ref.invalidate(pmLedgerEntriesProvider(
              (id: widget.recordId, isPurchase: widget.isPurchase)));
          widget.onRefresh();
        },
      ),
    );
  }

  Future<void> _deleteEntry(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Entry?'),
        content:
            const Text('Are you sure you want to delete this ledger entry?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(pmLedgerRepositoryProvider)
          .deleteLedgerEntry(id, isPurchase: widget.isPurchase);
      if (widget.isPurchase) {
        await ref
            .read(pmPurchasesRepositoryProvider)
            .syncPurchaseTotals(widget.recordId);
      } else {
        await ref
            .read(pmProjectsRepositoryProvider)
            .syncProjectTotals(widget.recordId);
      }
      ref.invalidate(pmLedgerEntriesProvider(
          (id: widget.recordId, isPurchase: widget.isPurchase)));
      widget.onRefresh();
    }
  }

  void _openFullScreenLedger() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Ledger Full Screen',
      barrierColor: Colors.black.withValues(alpha: 0.5),
      transitionDuration: const Duration(milliseconds: 280),
      transitionBuilder: (context, anim1, anim2, child) {
        final curved =
            CurvedAnimation(parent: anim1, curve: Curves.easeOutCubic);
        return ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: curved,
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, anim1, anim2) {
        return _FullScreenLedgerDialog(
          recordId: widget.recordId,
          project: widget.project,
          isPurchase: widget.isPurchase,
          onRefresh: widget.onRefresh,
          onAddEdit: (entry, [nextSr]) => _showAddEditDialog(entry, nextSr),
          onDelete: (id) => _deleteEntry(id),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pm = context.pm;
    final entriesAsync = ref.watch(pmLedgerEntriesProvider(
        (id: widget.recordId, isPurchase: widget.isPurchase)));
    final activeCompany = ref.watch(pmActiveCompanyProvider);

    return entriesAsync.when(
      loading: () => const Center(
          child: Padding(
              padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
      error: (err, _) => Center(
          child: Text('Error loading ledger: $err',
              style: TextStyle(color: pm.destructive))),
      data: (allEntries) {
        final entries = allEntries
            .where((e) => _dateFilter.matches(e.date))
            .toList();

        // Calculate totals for footer
        double totalSalesM = 0;
        double totalMOutward = 0;
        double totalOrderVal = 0;
        double totalExtraWork = 0;
        double totalReceived = 0;

        for (final e in entries) {
          totalSalesM += e.salesMValue;
          totalMOutward += e.mOutwardValue;
          totalOrderVal += e.orderValue;
          totalExtraWork += e.extraWorkValue;
          totalReceived += e.paymentReceived;
        }

        return LayoutBuilder(
          builder: (context, cardConstraints) {
            final isNarrow = cardConstraints.maxWidth < 750;

            final titleWidget = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isPurchase ? 'Purchase Ledger Records' : 'Ledger Records',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.isPurchase
                      ? 'Detailed financial history for this vendor'
                      : 'Detailed financial history for this project',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              ],
            );

            final actionsWrap = Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Export PDF
                InkWell(
                  onTap: () async {
                    // Show loading dialog until PDF is ready
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (dialogCtx) => PopScope(
                        canPop: false,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: Color(0xFF005CE6)),
                                SizedBox(height: 16),
                                Text(
                                  'Generating PDF Statement...',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );

                    try {
                      List<PmPaymentTerm> paymentTerms = [];
                      List<PmExpense> expenses = [];
                      List<PmCallingRecord> callingRecords = [];
                      List<PmChecklistItem> checklistItems = [];
                      List<PmWorkRemark> workRemarks = [];

                      try {
                        if (!widget.isPurchase) {
                          final results = await Future.wait([
                            ref.read(pmPaymentTermsProvider(widget.recordId).future).catchError((_) => <PmPaymentTerm>[]),
                            ref.read(pmExpensesProvider(widget.recordId).future).catchError((_) => <PmExpense>[]),
                            ref.read(pmCallingRecordsProvider((id: widget.recordId, isPurchase: widget.isPurchase)).future).catchError((_) => <PmCallingRecord>[]),
                            ref.read(pmChecklistItemsProvider(widget.recordId).future).catchError((_) => <PmChecklistItem>[]),
                            ref.read(pmWorkRemarksProvider(widget.recordId).future).catchError((_) => <PmWorkRemark>[]),
                          ]);
                          paymentTerms = results[0] as List<PmPaymentTerm>;
                          expenses = results[1] as List<PmExpense>;
                          callingRecords = results[2] as List<PmCallingRecord>;
                          checklistItems = results[3] as List<PmChecklistItem>;
                          workRemarks = results[4] as List<PmWorkRemark>;
                        } else {
                          callingRecords = await ref.read(pmCallingRecordsProvider((id: widget.recordId, isPurchase: widget.isPurchase)).future).catchError((_) => <PmCallingRecord>[]);
                        }
                      } catch (_) {}

                      final pdfBytes =
                          await PmPdfService.generateProjectLedgerPdf(
                        project: widget.project,
                        entries: entries,
                        companyName: activeCompany.name,
                        isPurchase: widget.isPurchase,
                        paymentTerms: paymentTerms,
                        expenses: expenses,
                        callingRecords: callingRecords,
                        checklistItems: checklistItems,
                        workRemarks: workRemarks,
                      );

                      if (context.mounted) {
                        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => PdfPreviewScreen(
                              pdfBytes: pdfBytes,
                              fileName: 'Ledger_${widget.project.siteName}.pdf',
                            ),
                          ),
                        );
                      }
                    } catch (err) {
                      if (context.mounted) {
                        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to generate PDF: $err')),
                        );
                      }
                    }
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.download,
                            size: 14, color: Color(0xFF005CE6)),
                        SizedBox(width: 6),
                        Text('Export PDF',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A))),
                      ],
                    ),
                  ),
                ),
                // Export Excel
                InkWell(
                  onTap: () {
                    final excelBytes = PmExcelService.exportLedgerToExcel(
                      entries: entries,
                      isPurchase: widget.isPurchase,
                    );
                    if (excelBytes != null) {
                      final headers = widget.isPurchase
                          ? [
                              'Sr',
                              'Date',
                              'Payment Type',
                              'Particulars',
                              'Bill',
                              'Quotation Val',
                              'Paid',
                            ]
                          : [
                              'Sr',
                              'Date',
                              'Payment Type',
                              'Particulars',
                              'Bill Status',
                              'Sales M',
                              'M Outward',
                              'Order Value',
                              'Extra Work',
                              'Received',
                              'Remarks'
                            ];

                      final rows = entries.asMap().entries.map((mapEntry) {
                        final idx = mapEntry.key + 1;
                        final e = mapEntry.value;
                        if (widget.isPurchase) {
                          return [
                            '$idx',
                            DateFormat('dd-MM-yyyy').format(e.date),
                            e.paymentType ?? '-',
                            e.particulars ?? '-',
                            e.billReceived ? 'BILL RECEIVED' : (e.paymentBill ? 'PAYMENT BILL' : 'PENDING'),
                            e.orderValue > 0 ? e.orderValue.toStringAsFixed(2) : '0.00',
                            e.paymentReceived > 0 ? e.paymentReceived.toStringAsFixed(2) : '0.00',
                          ];
                        }
                        return [
                          '$idx',
                          DateFormat('dd-MM-yyyy').format(e.date),
                          e.paymentType ?? '-',
                          e.particulars ?? '-',
                          (e.billSubmitted ? 'Submitted' : 'Pending'),
                          e.salesMValue > 0
                              ? e.salesMValue.toStringAsFixed(0)
                              : '-',
                          e.mOutwardValue > 0
                              ? e.mOutwardValue.toStringAsFixed(0)
                              : '-',
                          e.orderValue > 0
                              ? e.orderValue.toStringAsFixed(0)
                              : '-',
                          e.extraWorkValue > 0
                              ? e.extraWorkValue.toStringAsFixed(0)
                              : '-',
                          e.paymentReceived > 0
                              ? e.paymentReceived.toStringAsFixed(0)
                              : '-',
                          e.workRemark ?? '-',
                        ];
                      }).toList();

                      ExportPreviewDialog.show(
                        context,
                        title: widget.isPurchase
                            ? 'Purchase Ledger — ${widget.project.siteName}'
                            : 'Project Ledger — ${widget.project.siteName}',
                        fileName: 'Ledger_${widget.project.siteName}.xlsx',
                        headers: headers,
                        rows: rows,
                        fileBytes: excelBytes,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.fileSpreadsheet,
                            size: 14, color: Color(0xFF16A34A)),
                        SizedBox(width: 6),
                        Text('Export Excel',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A))),
                      ],
                    ),
                  ),
                ),
                // Import Excel
                InkWell(
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Import Excel template ready')),
                    );
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.upload,
                            size: 14, color: Color(0xFF005CE6)),
                        SizedBox(width: 6),
                        Text('Import Excel',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF005CE6))),
                      ],
                    ),
                  ),
                ),
                // Full Screen Button (Only for Projects, hidden on Purchase Ledger as per design)
                if (!widget.isPurchase)
                  InkWell(
                    onTap: () => _openFullScreenLedger(),
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.maximize2,
                              size: 14, color: Color(0xFF0F172A)),
                          SizedBox(width: 6),
                          Text('Full Screen',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A))),
                        ],
                      ),
                    ),
                  ),
                // + Add Purchase Entry / + Add New Entry Button
                InkWell(
                  onTap: () => _showAddEditDialog(null, entries.length + 1),
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF005CE6),
                      borderRadius: BorderRadius.circular(9999),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF005CE6).withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.plus, size: 15, color: Colors.white),
                        const SizedBox(width: 6),
                        Text(
                          widget.isPurchase ? 'Add Purchase Entry' : 'Add New Entry',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );

            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isNarrow) ...[
                      titleWidget,
                      const SizedBox(height: 12),
                      actionsWrap,
                    ] else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          titleWidget,
                          actionsWrap,
                        ],
                      ),
                    const SizedBox(height: 16),
                    PmPaymentDateFilterBar(
                      filter: _dateFilter,
                      onChanged: (f) => setState(() => _dateFilter = f),
                      padding: const EdgeInsets.only(bottom: 14),
                    ),
                    if (allEntries.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(LucideIcons.receipt,
                                  size: 40,
                                  color: const Color(0xFF94A3B8)
                                      .withValues(alpha: 0.5)),
                              const SizedBox(height: 10),
                              const Text('No ledger entries yet.',
                                  style: TextStyle(color: Color(0xFF64748B))),
                              const SizedBox(height: 12),
                              InkWell(
                                onTap: () => _showAddEditDialog(null, 1),
                                borderRadius: BorderRadius.circular(9999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF005CE6),
                                    borderRadius: BorderRadius.circular(9999),
                                  ),
                                  child: const Text('+ Add First Ledger Entry',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (entries.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(LucideIcons.calendarX2,
                                  size: 38,
                                  color: const Color(0xFF94A3B8)
                                      .withValues(alpha: 0.6)),
                              const SizedBox(height: 10),
                              Text(
                                'No entries found for ${_dateFilter.rangeSummary}.',
                                style: const TextStyle(color: Color(0xFF64748B)),
                              ),
                              const SizedBox(height: 10),
                              TextButton.icon(
                                onPressed: () => setState(
                                    () => _dateFilter = const PmPaymentDateFilter()),
                                icon: const Icon(LucideIcons.rotateCcw, size: 14),
                                label: const Text('Show All Entries'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, ledgerConstraints) {
                          final double availableWidth =
                              ledgerConstraints.maxWidth;

                          if (widget.isPurchase) {
                            final double dynamicSpacing =
                                ((availableWidth - 750) / 7).clamp(12.0, 36.0);

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: ConstrainedBox(
                                    constraints:
                                        BoxConstraints(minWidth: availableWidth),
                                    child: DataTable(
                                      headingRowColor: WidgetStateProperty.all(
                                          const Color(0xFFF8FAFC)),
                                      headingRowHeight: 44,
                                      dataRowMinHeight: 48,
                                      dataRowMaxHeight: 52,
                                      horizontalMargin: 14,
                                      columnSpacing: dynamicSpacing,
                                      columns: [
                                        const DataColumn(
                                          label: Text('SR',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                        const DataColumn(
                                          label: Text('DATE',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                        const DataColumn(
                                          label: Text('PAYMENT TYPE',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                        const DataColumn(
                                          label: Text('PARTICULARS',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                        const DataColumn(
                                          label: Text('BILL',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                        DataColumn(
                                          numeric: true,
                                          label: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE0F2FE).withValues(alpha: 0.5),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('QUOTATION VAL',
                                                style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF0F172A))),
                                          ),
                                        ),
                                        DataColumn(
                                          numeric: true,
                                          label: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE0F2FE).withValues(alpha: 0.5),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('PAID',
                                                style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF0F172A))),
                                          ),
                                        ),
                                        const DataColumn(
                                          label: Text('ACTION',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF475569))),
                                        ),
                                      ],
                                      rows: [
                                        ...entries.asMap().entries.map((mapEntry) {
                                          final index = mapEntry.key;
                                          final e = mapEntry.value;
                                          final sr = index + 1;
                                          final billReceived = e.billReceived;
                                          final paymentBill = e.paymentBill;

                                          return DataRow(
                                            cells: [
                                              DataCell(Text('$sr',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF64748B)))),
                                              DataCell(Text(
                                                  _dateFormat.format(e.date),
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF0F172A)))),
                                              DataCell(
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 10, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFE0F2FE),
                                                    borderRadius:
                                                        BorderRadius.circular(9999),
                                                  ),
                                                  child: Text(
                                                    (e.paymentType ?? 'ONLINE')
                                                        .toUpperCase(),
                                                    style: const TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w800,
                                                        color: Color(0xFF0284C7)),
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                ConstrainedBox(
                                                  constraints: const BoxConstraints(
                                                      maxWidth: 180),
                                                  child: Text(
                                                    e.particulars ?? 'Bill',
                                                    style: const TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: Color(0xFF0F172A)),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 10, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: billReceived
                                                        ? const Color(0xFF00875A)
                                                        : (paymentBill
                                                            ? const Color(0xFF0284C7)
                                                            : const Color(0xFFF1F5F9)),
                                                    borderRadius:
                                                        BorderRadius.circular(9999),
                                                    border: (billReceived || paymentBill)
                                                        ? null
                                                        : Border.all(
                                                            color: const Color(
                                                                0xFFCBD5E1)),
                                                  ),
                                                  child: Text(
                                                    billReceived
                                                        ? 'BILL RECEIVED'
                                                        : (paymentBill
                                                            ? 'PAYMENT BILL'
                                                            : 'PENDING'),
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: (billReceived || paymentBill)
                                                          ? Colors.white
                                                          : const Color(0xFF64748B),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  e.orderValue > 0
                                                      ? '₹${_currencyFormat.format(e.orderValue)}.00'
                                                      : '',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF0F172A)),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  '₹${_currencyFormat.format(e.paymentReceived)}.00',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF16A34A)),
                                                ),
                                              ),
                                              DataCell(
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Tooltip(
                                                      message: 'Edit Entry',
                                                      child: InkWell(
                                                        onTap: () =>
                                                            _showAddEditDialog(e),
                                                        borderRadius:
                                                            BorderRadius.circular(6),
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets.all(5),
                                                          decoration: BoxDecoration(
                                                            color: const Color(
                                                                0xFFEFF6FF),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                    6),
                                                            border: Border.all(
                                                                color: const Color(
                                                                    0xFFDBEAFE)),
                                                          ),
                                                          child: const Icon(
                                                              LucideIcons.pencil,
                                                              size: 13,
                                                              color:
                                                                  Color(0xFF005CE6)),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Tooltip(
                                                      message: 'Delete Entry',
                                                      child: InkWell(
                                                        onTap: () =>
                                                            _deleteEntry(e.id),
                                                        borderRadius:
                                                            BorderRadius.circular(6),
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets.all(5),
                                                          decoration: BoxDecoration(
                                                            color: const Color(
                                                                0xFFFEF2F2),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                    6),
                                                            border: Border.all(
                                                                color: const Color(
                                                                    0xFFFEE2E2)),
                                                          ),
                                                          child: const Icon(
                                                              LucideIcons.trash2,
                                                              size: 13,
                                                              color:
                                                                  Color(0xFFEF4444)),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          );
                                        }),
                                        // NET TOTALS FOOTER ROW
                                        DataRow(
                                          color: WidgetStateProperty.all(
                                              const Color(0xFFF8FAFC)),
                                          cells: [
                                            const DataCell(Text('')),
                                            const DataCell(Text('')),
                                            const DataCell(Text('')),
                                            const DataCell(Text('')),
                                            const DataCell(
                                              Text(
                                                'NET TOTALS:',
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFF0F172A)),
                                              ),
                                            ),
                                            DataCell(
                                              Text(
                                                '₹${_currencyFormat.format(totalOrderVal)}.00',
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFF0F172A)),
                                              ),
                                            ),
                                            DataCell(
                                              Text(
                                                '₹${_currencyFormat.format(totalReceived)}.00',
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFF16A34A)),
                                              ),
                                            ),
                                            const DataCell(Text('')),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                                Padding(
                                  padding: const EdgeInsets.only(top: 14, bottom: 4, left: 4),
                                  child: Row(
                                    children: [
                                      const Text(
                                        'TOTAL BALANCE: ',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                      Text(
                                        '₹${_currencyFormat.format(totalOrderVal - totalReceived)}.00',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }

                          // 11 columns for Customer Project
                          final double dynamicSpacing =
                              ((availableWidth - 900) / 10).clamp(10.0, 24.0);

                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints:
                                  BoxConstraints(minWidth: availableWidth),
                              child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                    const Color(0xFFF8FAFC)),
                                headingRowHeight: 44,
                                dataRowMinHeight: 48,
                                dataRowMaxHeight: 52,
                                horizontalMargin: 12,
                                columnSpacing: dynamicSpacing,
                                columns: const [
                                  DataColumn(
                                      label: Text('SR',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      label: Text('DATE',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      label: Text('PAYMENT TYPE',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      label: Text('PARTICULARS',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      label: Text('BILL',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      numeric: true,
                                      label: Text('SALES M',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      numeric: true,
                                      label: Text('M OUTWARD',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      numeric: true,
                                      label: Text('ORDER VAL',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      numeric: true,
                                      label: Text('EXTRA WRK',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      numeric: true,
                                      label: Text('RECEIVED',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                  DataColumn(
                                      label: Text('ACTIONS',
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF475569)))),
                                ],
                                rows: [
                                  ...entries.asMap().entries.map((mapEntry) {
                                    final index = mapEntry.key;
                                    final e = mapEntry.value;
                                    final sr = index + 1;
                                    final hasBill = e.billSubmitted;
                                    final hasReceipt = e.paymentReceipt;

                                    return DataRow(
                                      cells: [
                                        DataCell(Text('$sr',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF64748B)))),
                                        DataCell(Text(
                                            _dateFormat.format(e.date),
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF0F172A)))),
                                        // PAYMENT TYPE (Pill badge)
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE0F2FE),
                                              borderRadius:
                                                  BorderRadius.circular(9999),
                                            ),
                                            child: Text(
                                              (e.paymentType ?? 'ONLINE')
                                                  .toUpperCase(),
                                              style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF0284C7)),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                                maxWidth: 180),
                                            child: Text(
                                              e.particulars ?? '-',
                                              style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF0F172A)),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        // BILL Status (Pill badge: PENDING, BILL SUBMITTED, RECEIPT, or BILL & RECEIPT)
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: hasReceipt && hasBill
                                                  ? const Color(0xFF0284C7)
                                                  : (hasBill
                                                      ? const Color(0xFF00875A)
                                                      : (hasReceipt
                                                          ? const Color(0xFF0284C7)
                                                          : const Color(0xFFF1F5F9))),
                                              borderRadius:
                                                  BorderRadius.circular(9999),
                                              border: (hasBill || hasReceipt)
                                                  ? null
                                                  : Border.all(
                                                      color: const Color(
                                                          0xFFCBD5E1)),
                                            ),
                                            child: Text(
                                              hasReceipt && hasBill
                                                  ? 'BILL & RECEIPT'
                                                  : (hasBill
                                                      ? 'BILL SUBMITTED'
                                                      : (hasReceipt
                                                          ? 'RECEIPT'
                                                          : 'PENDING')),
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: (hasBill || hasReceipt)
                                                    ? Colors.white
                                                    : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ),
                                        ),
                                        // SALES M (Pale yellow background)
                                        DataCell(
                                          Container(
                                            alignment: Alignment.centerRight,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEFCE8),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              e.salesMValue > 0
                                                  ? '₹${_currencyFormat.format(e.salesMValue)}'
                                                  : '',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                        ),
                                        // M OUTWARD (Pale yellow background)
                                        DataCell(
                                          Container(
                                            alignment: Alignment.centerRight,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEFCE8),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              e.mOutwardValue > 0
                                                  ? '₹${_currencyFormat.format(e.mOutwardValue)}'
                                                  : '',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF0F172A)),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            e.orderValue > 0
                                                ? '₹${_currencyFormat.format(e.orderValue)}'
                                                : '',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF0F172A)),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            e.extraWorkValue > 0
                                                ? '₹${_currencyFormat.format(e.extraWorkValue)}'
                                                : '',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF0F172A)),
                                          ),
                                        ),
                                        // RECEIVED (Pale green background, bold green text)
                                        DataCell(
                                          Container(
                                            alignment: Alignment.centerRight,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: e.paymentReceived > 0
                                                  ? const Color(0xFFF0FDF4)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              e.paymentReceived > 0
                                                  ? '₹${_currencyFormat.format(e.paymentReceived)}'
                                                  : '',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF16A34A)),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Tooltip(
                                                message: 'Edit Entry',
                                                child: InkWell(
                                                  onTap: () =>
                                                      _showAddEditDialog(e),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(5),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xFFEFF6FF),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                      border: Border.all(
                                                          color: const Color(
                                                              0xFFDBEAFE)),
                                                    ),
                                                    child: const Icon(
                                                        LucideIcons.pencil,
                                                        size: 13,
                                                        color:
                                                            Color(0xFF005CE6)),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Tooltip(
                                                message: 'Delete Entry',
                                                child: InkWell(
                                                  onTap: () =>
                                                      _deleteEntry(e.id),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(5),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xFFFEF2F2),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                      border: Border.all(
                                                          color: const Color(
                                                              0xFFFEE2E2)),
                                                    ),
                                                    child: const Icon(
                                                        LucideIcons.trash2,
                                                        size: 13,
                                                        color:
                                                            Color(0xFFEF4444)),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  }),
                                  // NET TOTALS FOOTER ROW (Screenshot 2)
                                  DataRow(
                                    color: WidgetStateProperty.all(
                                        const Color(0xFFF8FAFC)),
                                    cells: [
                                      const DataCell(Text('')),
                                      const DataCell(Text('')),
                                      const DataCell(Text('')),
                                      const DataCell(Text('')),
                                      const DataCell(
                                        Text(
                                          'NET TOTALS:',
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '₹${_currencyFormat.format(totalSalesM)}.00',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '₹${_currencyFormat.format(totalMOutward)}.00',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '₹${_currencyFormat.format(totalOrderVal)}.00',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '₹${_currencyFormat.format(totalExtraWork)}.00',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A)),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '₹${_currencyFormat.format(totalReceived)}.00',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF16A34A)),
                                        ),
                                      ),
                                      const DataCell(Text('')),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// Add/Edit Modal matching Screenshot 3
class _AddEditLedgerModal extends ConsumerStatefulWidget {
  final String recordId;
  final PmLedgerEntry? entry;
  final int nextSrNo;
  final bool isPurchase;
  final Future<void> Function() onSaved;

  const _AddEditLedgerModal({
    required this.recordId,
    this.entry,
    this.nextSrNo = 1,
    this.isPurchase = false,
    required this.onSaved,
  });

  @override
  ConsumerState<_AddEditLedgerModal> createState() =>
      _AddEditLedgerModalState();
}

class _AddEditLedgerModalState extends ConsumerState<_AddEditLedgerModal> {
  final _formKey = GlobalKey<FormState>();
  DateTime _date = DateTime.now();
  String _paymentType = 'Cash';
  String _particulars = 'Bill';

  final _particularsCustomCtrl = TextEditingController();
  final _refNoCtrl = TextEditingController();
  final _invNoCtrl = TextEditingController();
  final _salesMCtrl = TextEditingController();
  final _mOutwardCtrl = TextEditingController();
  final _orderValueCtrl = TextEditingController();
  final _extraWorkCtrl = TextEditingController();
  final _paymentRecdCtrl = TextEditingController();

  bool _billSubmitted = false;
  bool _paymentReceipt = false;
  bool _isLoading = false;

  static const List<String> _defaultTypes = [
    'Cash',
    'Bank Transfer / NEFT',
    'RTGS',
    'Cheque',
    'Online',
    'Advance',
    'Final Settlement',
  ];

  static const List<String> _defaultParticularsOptions = [
    'Bill',
    'System work',
    'Advance',
    'Material Supply',
    'Installation Charges',
    'Transport / Freight',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.entry != null) {
      _date = widget.entry!.date;
      _paymentType = widget.entry!.paymentType ?? 'Cash';
      _particulars = widget.entry!.particulars ?? 'Bill';
      if (!_defaultParticularsOptions.contains(_particulars)) {
        _particularsCustomCtrl.text = _particulars;
      }
      _refNoCtrl.text = widget.entry!.referenceNumber ?? '';
      _invNoCtrl.text = widget.entry!.invoiceNo ?? '';
      _salesMCtrl.text = widget.entry!.salesMValue > 0
          ? widget.entry!.salesMValue.toStringAsFixed(0)
          : '';
      _mOutwardCtrl.text = widget.entry!.mOutwardValue > 0
          ? widget.entry!.mOutwardValue.toStringAsFixed(0)
          : '';
      _orderValueCtrl.text = widget.entry!.orderValue > 0
          ? widget.entry!.orderValue.toStringAsFixed(0)
          : '';
      _extraWorkCtrl.text = widget.entry!.extraWorkValue > 0
          ? widget.entry!.extraWorkValue.toStringAsFixed(0)
          : '';
      _paymentRecdCtrl.text = widget.entry!.paymentReceived > 0
          ? widget.entry!.paymentReceived.toStringAsFixed(0)
          : '';
      _billSubmitted = widget.isPurchase
          ? (widget.entry!.billReceived || widget.entry!.billSubmitted)
          : widget.entry!.billSubmitted;
      _paymentReceipt = widget.isPurchase
          ? (widget.entry!.paymentBill || widget.entry!.paymentReceipt)
          : widget.entry!.paymentReceipt;
    }
  }

  @override
  void dispose() {
    _particularsCustomCtrl.dispose();
    _refNoCtrl.dispose();
    _invNoCtrl.dispose();
    _salesMCtrl.dispose();
    _mOutwardCtrl.dispose();
    _orderValueCtrl.dispose();
    _extraWorkCtrl.dispose();
    _paymentRecdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final actualParticulars = _particulars == 'Other'
          ? (_particularsCustomCtrl.text.trim().isNotEmpty
              ? _particularsCustomCtrl.text.trim()
              : 'Other')
          : _particulars;

      final data = {
        if (widget.entry == null) ...{
          if (widget.isPurchase)
            'purchase_id': widget.recordId
          else
            'project_id': widget.recordId,
        },
        'sr_no': widget.entry?.srNo ?? widget.nextSrNo,
        'date': _date.toIso8601String().split('T').first,
        'payment_type': _paymentType,
        'particulars':
            actualParticulars.isNotEmpty ? actualParticulars : 'Bill',
        'reference_number': _refNoCtrl.text.trim(),
        'invoice_no': _invNoCtrl.text.trim(),
        if (!widget.isPurchase) ...{
          'sales_m_value': double.tryParse(_salesMCtrl.text) ?? 0.0,
          'm_outward_value': double.tryParse(_mOutwardCtrl.text) ?? 0.0,
          'order_value': double.tryParse(_orderValueCtrl.text) ?? 0.0,
          'extra_work_value': double.tryParse(_extraWorkCtrl.text) ?? 0.0,
          'payment_received': double.tryParse(_paymentRecdCtrl.text) ?? 0.0,
          'bill_submitted': _billSubmitted,
          'payment_receipt': _paymentReceipt,
        } else ...{
          'quotation_value': double.tryParse(_orderValueCtrl.text) ?? 0.0,
          'payment_paid': double.tryParse(_paymentRecdCtrl.text) ?? 0.0,
          'bill_received': _billSubmitted,
          'payment_bill': _paymentReceipt,
          'bill_submitted': _billSubmitted,
          'payment_receipt': _paymentReceipt,
        },
      };

      final repo = ref.read(pmLedgerRepositoryProvider);
      if (widget.entry != null) {
        await repo.updateLedgerEntry(widget.entry!.id, data,
            isPurchase: widget.isPurchase);
      } else {
        await repo.addLedgerEntry(data, isPurchase: widget.isPurchase);
      }

      ref.invalidate(pmLedgerEntriesProvider(
          (id: widget.recordId, isPurchase: widget.isPurchase)));

      try {
        await widget.onSaved();
      } catch (_) {}

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  InputDecoration _fieldDecoration({String? hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF005CE6), width: 1.5),
      ),
    );
  }

  Widget _buildDropdownWrapper({required Widget child}) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      child: child,
    );
  }

  void _openEditDropdown(String category, String title) {
    showDialog(
      context: context,
      builder: (ctx) =>
          _EditDropdownOptionsDialog(category: category, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paymentTypesAsync =
        ref.watch(pmDropdownOptionsProvider('payment_type'));
    final particularsAsync =
        ref.watch(pmDropdownOptionsProvider('particulars'));

    final typesFromDb = paymentTypesAsync.valueOrNull ?? [];
    final currentTypes = {
      ..._defaultTypes,
      ...typesFromDb,
    }.toList();
    if (!currentTypes.contains(_paymentType) && currentTypes.isNotEmpty) {
      _paymentType = currentTypes.first;
    }

    final particularsFromDb = particularsAsync.valueOrNull ?? [];
    final currentParticulars = {
      ..._defaultParticularsOptions,
      ...particularsFromDb,
    }.toList();
    if (!currentParticulars.contains('Other')) {
      currentParticulars.add('Other');
    }
    if (!currentParticulars.contains(_particulars)) {
      if (_particularsCustomCtrl.text.isEmpty && _particulars != 'Other') {
        _particularsCustomCtrl.text = _particulars;
      }
      _particulars = 'Other';
    }

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title + Close Icon
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        widget.isPurchase
                            ? (widget.entry != null
                                ? 'Edit Purchase Entry'
                                : 'Add Purchase Entry')
                            : (widget.entry != null
                                ? 'Edit Ledger Entry'
                                : 'Add Ledger Entry'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x,
                            size: 18, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(context).pop(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Row: Date & Payment Type
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Date
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Date',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A))),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _date,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked != null) {
                                  setState(() => _date = picked);
                                }
                              },
                              child: _buildDropdownWrapper(
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(DateFormat('dd-MM-yyyy').format(_date),
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            color: Color(0xFF0F172A))),
                                    const Icon(LucideIcons.calendar,
                                        size: 16, color: Color(0xFF0F172A)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Payment Type
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Flexible(
                                  child: Text('Payment Type',
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F172A)),
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () => _openEditDropdown(
                                      'payment_type', 'Payment Types'),
                                  child: const Text('Edit List',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF005CE6))),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            _buildDropdownWrapper(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: currentTypes.contains(_paymentType)
                                      ? _paymentType
                                      : currentTypes.first,
                                  isExpanded: true,
                                  icon: const Icon(LucideIcons.chevronDown,
                                      size: 16, color: Color(0xFF64748B)),
                                  items: currentTypes
                                      .map((t) => DropdownMenuItem(
                                          value: t,
                                          child: Text(t,
                                              style: const TextStyle(
                                                  fontSize: 13.5,
                                                  color: Color(0xFF0F172A)))))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _paymentType = val);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Row: Reference Number & Invoice No
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Reference Number',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _refNoCtrl,
                              style: const TextStyle(
                                  fontSize: 13.5, color: Color(0xFF0F172A)),
                              decoration: _fieldDecoration(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Invoice No',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _invNoCtrl,
                              style: const TextStyle(
                                  fontSize: 13.5, color: Color(0xFF0F172A)),
                              decoration: _fieldDecoration(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Particulars
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Flexible(
                            child: Text('Particulars',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A)),
                                overflow: TextOverflow.ellipsis),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () =>
                                _openEditDropdown('particulars', 'Particulars'),
                            child: const Text('Edit List',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF005CE6))),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _buildDropdownWrapper(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: currentParticulars.contains(_particulars)
                                ? _particulars
                                : currentParticulars.first,
                            isExpanded: true,
                            icon: const Icon(LucideIcons.chevronDown,
                                size: 16, color: Color(0xFF64748B)),
                            items: currentParticulars
                                .map((p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(p,
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            color: Color(0xFF0F172A)))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _particulars = val;
                                  if (val != 'Other') {
                                    _particularsCustomCtrl.clear();
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ),
                      if (_particulars == 'Other') ...[
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _particularsCustomCtrl,
                          style: const TextStyle(
                              fontSize: 13.5, color: Color(0xFF0F172A)),
                          decoration: _fieldDecoration(
                              hintText: 'Enter custom particulars...'),
                        ),
                      ],
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Checkboxes: Bill Submitted / Bill Received & Payment Receipt / Payment Bill
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InkWell(
                        onTap: () =>
                            setState(() => _billSubmitted = !_billSubmitted),
                        borderRadius: BorderRadius.circular(6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _billSubmitted,
                              activeColor: const Color(0xFF005CE6),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4)),
                              onChanged: (val) =>
                                  setState(() => _billSubmitted = val ?? false),
                            ),
                            Text(
                                widget.isPurchase
                                    ? 'Bill Received'
                                    : 'Bill Submitted',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F172A))),
                            const SizedBox(width: 4),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () =>
                            setState(() => _paymentReceipt = !_paymentReceipt),
                        borderRadius: BorderRadius.circular(6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _paymentReceipt,
                              activeColor: const Color(0xFF005CE6),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4)),
                              onChanged: (val) =>
                                  setState(() => _paymentReceipt = val ?? false),
                            ),
                            Text(
                                widget.isPurchase
                                    ? 'Payment Bill'
                                    : 'Payment Receipt',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F172A))),
                            const SizedBox(width: 4),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (!widget.isPurchase) ...[
                    const Divider(color: Color(0xFFE2E8F0), height: 28),

                    // Material Section
                    const Text(
                      'Material Section',
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Sales M Value',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _salesMCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('M Outward Value',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _mOutwardCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],

                  const Divider(color: Color(0xFFE2E8F0), height: 28),

                  // Account Section
                  const Text(
                    'Account Section',
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0284C7)),
                  ),
                  const SizedBox(height: 10),
                  if (widget.isPurchase)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Quotation Value',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _orderValueCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Payment Paid',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _paymentRecdCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Order Value',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _orderValueCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Extra Work',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _extraWorkCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Payment Recd',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569))),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _paymentRecdCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                    fontSize: 13.5, color: Color(0xFF0F172A)),
                                decoration: _fieldDecoration(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 24),

                  // Bottom Action Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // Cancel Button
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 22, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A))),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Add Entry Button
                      InkWell(
                        onTap: _isLoading ? null : _submit,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF005CE6),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF005CE6)
                                    .withValues(alpha: 0.3),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : Text(
                                  widget.entry != null
                                      ? 'Update Entry'
                                      : 'Add Entry',
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditDropdownOptionsDialog extends ConsumerStatefulWidget {
  final String category;
  final String title;

  const _EditDropdownOptionsDialog({
    required this.category,
    required this.title,
  });

  @override
  ConsumerState<_EditDropdownOptionsDialog> createState() =>
      _EditDropdownOptionsDialogState();
}

class _EditDropdownOptionsDialogState
    extends ConsumerState<_EditDropdownOptionsDialog> {
  final _textCtrl = TextEditingController();
  bool _isAdding = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _addOption() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _isAdding = true);
    try {
      await ref
          .read(pmDropdownServiceProvider)
          .addOption(widget.category, text);
      _textCtrl.clear();
      ref.invalidate(pmDropdownOptionsProvider(widget.category));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to add: $e')));
      }
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  Future<void> _deleteOption(String label) async {
    try {
      await ref
          .read(pmDropdownServiceProvider)
          .deleteOption(widget.category, label);
      ref.invalidate(pmDropdownOptionsProvider(widget.category));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final optionsAsync = ref.watch(pmDropdownOptionsProvider(widget.category));

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit ${widget.title}',
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A)),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Add option row
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      onSubmitted: (_) => _addOption(),
                      style: const TextStyle(
                          fontSize: 13.5, color: Color(0xFF0F172A)),
                      decoration: InputDecoration(
                        hintText: 'Add new option...',
                        hintStyle: const TextStyle(
                            fontSize: 13, color: Color(0xFF94A3B8)),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0))),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isAdding ? null : _addOption,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF005CE6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 11),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: _isAdding
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Text('+ Add',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 8),
              // Options list
              Expanded(
                child: optionsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                      child: Text('Error: $err',
                          style: const TextStyle(color: Colors.red))),
                  data: (items) {
                    if (items.isEmpty) {
                      return const Center(
                          child: Text('No options added yet.',
                              style: TextStyle(color: Color(0xFF94A3B8))));
                    }
                    return ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      itemBuilder: (ctx, idx) {
                        final item = items[idx];
                        return ListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          title: Text(item,
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F172A))),
                          trailing: IconButton(
                            icon: const Icon(LucideIcons.trash2,
                                size: 16, color: Color(0xFFEF4444)),
                            onPressed: () => _deleteOption(item),
                            tooltip: 'Delete Option',
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF005CE6))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullScreenLedgerDialog extends ConsumerStatefulWidget {
  final String recordId;
  final dynamic project;
  final bool isPurchase;
  final VoidCallback onRefresh;
  final void Function(PmLedgerEntry? entry, [int? nextSr]) onAddEdit;
  final Future<void> Function(String id) onDelete;

  const _FullScreenLedgerDialog({
    required this.recordId,
    required this.project,
    required this.isPurchase,
    required this.onRefresh,
    required this.onAddEdit,
    required this.onDelete,
  });

  @override
  ConsumerState<_FullScreenLedgerDialog> createState() =>
      _FullScreenLedgerDialogState();
}

class _FullScreenLedgerDialogState
    extends ConsumerState<_FullScreenLedgerDialog> {
  PmPaymentDateFilter _dateFilter = const PmPaymentDateFilter();

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(pmLedgerEntriesProvider(
        (id: widget.recordId, isPurchase: widget.isPurchase)));
    final activeCompany = ref.watch(pmActiveCompanyProvider);
    final currencyFormat = NumberFormat('#,##,##0', 'en_IN');
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            // Top Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF005CE6).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(LucideIcons.receipt,
                        size: 20, color: Color(0xFF005CE6)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              widget.project.siteName ?? 'Ledger Records',
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              child: Text(
                                '#${widget.project.idNo}',
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Full Screen Ledger Record View • ${activeCompany.name}',
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      // Add Entry
                      InkWell(
                        onTap: () => widget.onAddEdit(null),
                        borderRadius: BorderRadius.circular(9999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF005CE6),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.plus,
                                  size: 14, color: Colors.white),
                              SizedBox(width: 6),
                              Text('+ Add Entry',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                      // Close / Minimize
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(9999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(9999),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.minimize2,
                                  size: 14, color: Color(0xFF0F172A)),
                              SizedBox(width: 6),
                              Text('Exit Full Screen',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Date Filter Bar in Full Screen Dialog
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: PmPaymentDateFilterBar(
                filter: _dateFilter,
                onChanged: (f) => setState(() => _dateFilter = f),
              ),
            ),
            // Body
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
                data: (allEntries) {
                  if (allEntries.isEmpty) {
                    return const Center(
                        child: Text('No ledger entries recorded yet.'));
                  }

                  final entries = allEntries
                      .where((e) => _dateFilter.matches(e.date))
                      .toList();
                  if (entries.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No entries found for ${_dateFilter.rangeSummary}.',
                            style: const TextStyle(color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => setState(
                                () => _dateFilter = const PmPaymentDateFilter()),
                            child: const Text('Show All Entries'),
                          ),
                        ],
                      ),
                    );
                  }

                  double totalSalesM = 0;
                  double totalMOutward = 0;
                  double totalOrderVal = 0;
                  double totalExtraWork = 0;
                  double totalReceived = 0;

                  for (final e in entries) {
                    totalSalesM += e.salesMValue;
                    totalMOutward += e.mOutwardValue;
                    totalOrderVal += e.orderValue;
                    totalExtraWork += e.extraWorkValue;
                    totalReceived += e.paymentReceived;
                  }

                  return SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor:
                            WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                        headingRowHeight: 46,
                        dataRowMinHeight: 48,
                        dataRowMaxHeight: 52,
                        horizontalMargin: 20,
                        columnSpacing: 28,
                        columns: const [
                          DataColumn(
                              label: Text('SR',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              label: Text('DATE',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              label: Text('PAYMENT TYPE',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              label: Text('PARTICULARS',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              label: Text('BILL',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              numeric: true,
                              label: Text('SALES M',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              numeric: true,
                              label: Text('M OUTWARD',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              numeric: true,
                              label: Text('ORDER VAL',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              numeric: true,
                              label: Text('EXTRA WRK',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              numeric: true,
                              label: Text('RECEIVED',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                          DataColumn(
                              label: Text('ACTION',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF475569)))),
                        ],
                        rows: [
                          ...entries.asMap().entries.map((mapEntry) {
                            final index = mapEntry.key;
                            final e = mapEntry.value;
                            final sr = index + 1;
                            final hasBill = e.billSubmitted;
                            final hasReceipt = e.paymentReceipt;

                            return DataRow(
                              cells: [
                                DataCell(Text('$sr',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF64748B)))),
                                DataCell(Text(dateFormat.format(e.date),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A)))),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE0F2FE),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: Text(
                                      (e.paymentType ?? 'ONLINE').toUpperCase(),
                                      style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0284C7)),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 240),
                                    child: Text(
                                      e.particulars ?? '-',
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF0F172A)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: hasReceipt && hasBill
                                          ? const Color(0xFF0284C7)
                                          : (hasBill
                                              ? const Color(0xFF00875A)
                                              : (hasReceipt
                                                  ? const Color(0xFF0284C7)
                                                  : const Color(0xFFF1F5F9))),
                                      borderRadius: BorderRadius.circular(9999),
                                      border: (hasBill || hasReceipt)
                                          ? null
                                          : Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Text(
                                      hasReceipt && hasBill
                                          ? 'BILL & RECEIPT'
                                          : (hasBill
                                              ? 'BILL SUBMITTED'
                                              : (hasReceipt
                                                  ? 'RECEIPT'
                                                  : 'PENDING')),
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: (hasBill || hasReceipt)
                                            ? Colors.white
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEFCE8),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      e.salesMValue > 0
                                          ? '₹${currencyFormat.format(e.salesMValue)}'
                                          : '',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF0F172A)),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEFCE8),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      e.mOutwardValue > 0
                                          ? '₹${currencyFormat.format(e.mOutwardValue)}'
                                          : '',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF0F172A)),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    e.orderValue > 0
                                        ? '₹${currencyFormat.format(e.orderValue)}'
                                        : '',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A)),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    e.extraWorkValue > 0
                                        ? '₹${currencyFormat.format(e.extraWorkValue)}'
                                        : '',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A)),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: e.paymentReceived > 0
                                          ? const Color(0xFFF0FDF4)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      e.paymentReceived > 0
                                          ? '₹${currencyFormat.format(e.paymentReceived)}'
                                          : '',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF16A34A)),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Tooltip(
                                        message: 'Edit Entry',
                                        child: InkWell(
                                          onTap: () => widget.onAddEdit(e),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Container(
                                            padding: const EdgeInsets.all(5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                  color:
                                                      const Color(0xFFDBEAFE)),
                                            ),
                                            child: const Icon(
                                                LucideIcons.pencil,
                                                size: 13,
                                                color: Color(0xFF005CE6)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Tooltip(
                                        message: 'Delete Entry',
                                        child: InkWell(
                                          onTap: () => widget.onDelete(e.id),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Container(
                                            padding: const EdgeInsets.all(5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEF2F2),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                  color:
                                                      const Color(0xFFFEE2E2)),
                                            ),
                                            child: const Icon(
                                                LucideIcons.trash2,
                                                size: 13,
                                                color: Color(0xFFEF4444)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }),
                          DataRow(
                            color: WidgetStateProperty.all(
                                const Color(0xFFF8FAFC)),
                            cells: [
                              const DataCell(Text('')),
                              const DataCell(Text('')),
                              const DataCell(Text('')),
                              const DataCell(Text('')),
                              const DataCell(
                                Text(
                                  'NET TOTALS:',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0F172A)),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '₹${currencyFormat.format(totalSalesM)}.00',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A)),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '₹${currencyFormat.format(totalMOutward)}.00',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A)),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '₹${currencyFormat.format(totalOrderVal)}.00',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A)),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '₹${currencyFormat.format(totalExtraWork)}.00',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A)),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '₹${currencyFormat.format(totalReceived)}.00',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF16A34A)),
                                ),
                              ),
                              const DataCell(Text('')),
                            ],
                          ),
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
    );
  }
}
