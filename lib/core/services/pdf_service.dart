// lib/core/services/pdf_service.dart
// Client-side PDF generation using the `pdf` package

import 'dart:typed_data';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import '../models/quotation.dart';
import '../models/supplementary_item.dart';
import '../models/boq.dart';
import '../models/factory_order.dart';
import '../models/purchase_order.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/sales_order.dart';
import '../models/amc_contract.dart';
import '../models/warranty_card.dart';
import '../models/service_visit.dart';
import '../../features/reports/models/activity_report_data.dart';
import 'package:flutter/material.dart' show BuildContext;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/financial_year_helper.dart';

class TaxTierSummary {
  final double rate;
  double taxableValue;
  double cgstAmount;
  double sgstAmount;
  double igstAmount;
  double totalTax;

  TaxTierSummary({
    required this.rate,
    this.taxableValue = 0.0,
    this.cgstAmount = 0.0,
    this.sgstAmount = 0.0,
    this.igstAmount = 0.0,
    this.totalTax = 0.0,
  });

  String get rateStr => rate.truncateToDouble() == rate
      ? rate.toInt().toString()
      : rate.toStringAsFixed(1);
}

class PdfService {
  static Future<Map<String, dynamic>> resolveTemplateConfig(
    Map<String, dynamic>? initialConfig, {
    String? companyId,
    Product? product,
  }) async {
    final Map<String, dynamic> resolved = {
      'company_name': 'INSIYA SOLAR INDUSTRY',
      'company_address':
          'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014',
      'company_phone': '+91 9292922992',
      'company_email': 'insiyasolarindustry@gmail.com',
      'company_gst': '27CFTPS5292A1ZY',
      'footer_text': 'Thank you for your business.',
    };

    final effectiveCompanyId = companyId ??
        product?.companyId ??
        initialConfig?['company_id']?.toString() ??
        (product != null &&
                (product.name.toLowerCase().contains('boom') ||
                    product.name.toLowerCase().contains('barrier'))
            ? 'insiya-trading'
            : null);

    // 1. If a specific company is configured, fetch strictly from app_companies
    bool hasResolvedCompany = false;
    if (effectiveCompanyId != null && effectiveCompanyId.isNotEmpty) {
      try {
        final compRes = await Supabase.instance.client
            .from('app_companies')
            .select()
            .eq('id', effectiveCompanyId)
            .maybeSingle();
        if (compRes != null) {
          hasResolvedCompany = true;
          if (compRes['name']?.toString().trim().isNotEmpty == true)
            resolved['company_name'] = compRes['name'].toString().trim();
          if (compRes['address']?.toString().trim().isNotEmpty == true)
            resolved['company_address'] = compRes['address'].toString().trim();
          if (compRes['phone']?.toString().trim().isNotEmpty == true)
            resolved['company_phone'] = compRes['phone'].toString().trim();
          if (compRes['email']?.toString().trim().isNotEmpty == true)
            resolved['company_email'] = compRes['email'].toString().trim();
          if (compRes['website']?.toString().trim().isNotEmpty == true)
            resolved['company_website'] = compRes['website'].toString().trim();
          if (compRes['gstin']?.toString().trim().isNotEmpty == true)
            resolved['company_gst'] = compRes['gstin'].toString().trim();
          if (compRes['logo_url']?.toString().trim().isNotEmpty == true)
            resolved['logo_url'] = compRes['logo_url'].toString().trim();
          if (compRes['stamp_url']?.toString().trim().isNotEmpty == true)
            resolved['stamp_url'] = compRes['stamp_url'].toString().trim();
          if (compRes['bank_name']?.toString().trim().isNotEmpty == true)
            resolved['bank_name'] = compRes['bank_name'].toString().trim();
          if (compRes['bank_account_name']?.toString().trim().isNotEmpty ==
              true)
            resolved['bank_account_name'] =
                compRes['bank_account_name'].toString().trim();
          if (compRes['bank_account_no']?.toString().trim().isNotEmpty == true)
            resolved['bank_account_no'] =
                compRes['bank_account_no'].toString().trim();
          if (compRes['bank_branch']?.toString().trim().isNotEmpty == true)
            resolved['bank_branch'] = compRes['bank_branch'].toString().trim();
          if (compRes['bank_ifsc']?.toString().trim().isNotEmpty == true)
            resolved['bank_ifsc'] = compRes['bank_ifsc'].toString().trim();
        }
      } catch (_) {}
    } else {
      // Check default company from app_companies
      try {
        final defaultRes = await Supabase.instance.client
            .from('app_companies')
            .select()
            .eq('is_default', true)
            .limit(1)
            .maybeSingle();
        if (defaultRes != null) {
          hasResolvedCompany = true;
          if (defaultRes['name']?.toString().trim().isNotEmpty == true)
            resolved['company_name'] = defaultRes['name'].toString().trim();
          if (defaultRes['address']?.toString().trim().isNotEmpty == true)
            resolved['company_address'] =
                defaultRes['address'].toString().trim();
          if (defaultRes['phone']?.toString().trim().isNotEmpty == true)
            resolved['company_phone'] = defaultRes['phone'].toString().trim();
          if (defaultRes['email']?.toString().trim().isNotEmpty == true)
            resolved['company_email'] = defaultRes['email'].toString().trim();
          if (defaultRes['website']?.toString().trim().isNotEmpty == true)
            resolved['company_website'] =
                defaultRes['website'].toString().trim();
          if (defaultRes['gstin']?.toString().trim().isNotEmpty == true)
            resolved['company_gst'] = defaultRes['gstin'].toString().trim();
          if (defaultRes['logo_url']?.toString().trim().isNotEmpty == true)
            resolved['logo_url'] = defaultRes['logo_url'].toString().trim();
          if (defaultRes['stamp_url']?.toString().trim().isNotEmpty == true)
            resolved['stamp_url'] = defaultRes['stamp_url'].toString().trim();
          if (defaultRes['bank_name']?.toString().trim().isNotEmpty == true)
            resolved['bank_name'] = defaultRes['bank_name'].toString().trim();
          if (defaultRes['bank_account_name']?.toString().trim().isNotEmpty ==
              true)
            resolved['bank_account_name'] =
                defaultRes['bank_account_name'].toString().trim();
          if (defaultRes['bank_account_no']?.toString().trim().isNotEmpty ==
              true)
            resolved['bank_account_no'] =
                defaultRes['bank_account_no'].toString().trim();
          if (defaultRes['bank_branch']?.toString().trim().isNotEmpty == true)
            resolved['bank_branch'] =
                defaultRes['bank_branch'].toString().trim();
          if (defaultRes['bank_ifsc']?.toString().trim().isNotEmpty == true)
            resolved['bank_ifsc'] = defaultRes['bank_ifsc'].toString().trim();
        }
      } catch (_) {}
    }

    const companyBrandKeys = {
      'company_name',
      'company_address',
      'company_phone',
      'company_email',
      'company_website',
      'company_gst',
      'logo_url',
      'stamp_url',
      'bank_name',
      'bank_account_name',
      'bank_account_no',
      'bank_branch',
      'bank_ifsc',
    };

    // 2. Check local SharedPreferences cache (only as fallback if not resolved)
    if (!hasResolvedCompany) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getString('company_name')?.isNotEmpty == true)
          resolved['company_name'] = prefs.getString('company_name')!;
        if (prefs.getString('company_address')?.isNotEmpty == true)
          resolved['company_address'] = prefs.getString('company_address')!;
        if (prefs.getString('company_phone')?.isNotEmpty == true)
          resolved['company_phone'] = prefs.getString('company_phone')!;
        if (prefs.getString('company_email')?.isNotEmpty == true)
          resolved['company_email'] = prefs.getString('company_email')!;
        if (prefs.getString('company_gst')?.isNotEmpty == true)
          resolved['company_gst'] = prefs.getString('company_gst')!;
        if (prefs.getString('company_logo_url')?.isNotEmpty == true)
          resolved['logo_url'] = prefs.getString('company_logo_url')!;
      } catch (_) {}
    }

    // 3. Check company_settings table (legacy fallback)
    try {
      final cRes = await Supabase.instance.client
          .from('company_settings')
          .select()
          .limit(1)
          .maybeSingle();
      if (cRes != null) {
        if (cRes['company_name']?.toString().trim().isNotEmpty == true &&
            resolved['company_name'] == null)
          resolved['company_name'] = cRes['company_name'].toString().trim();
        if (cRes['address']?.toString().trim().isNotEmpty == true &&
            resolved['company_address'] == null)
          resolved['company_address'] = cRes['address'].toString().trim();
        if (cRes['phone']?.toString().trim().isNotEmpty == true &&
            resolved['company_phone'] == null)
          resolved['company_phone'] = cRes['phone'].toString().trim();
        if (cRes['email']?.toString().trim().isNotEmpty == true &&
            resolved['company_email'] == null)
          resolved['company_email'] = cRes['email'].toString().trim();
        if (cRes['gstin']?.toString().trim().isNotEmpty == true &&
            resolved['company_gst'] == null)
          resolved['company_gst'] = cRes['gstin'].toString().trim();
        if (cRes['logo_url']?.toString().trim().isNotEmpty == true &&
            resolved['logo_url'] == null)
          resolved['logo_url'] = cRes['logo_url'].toString().trim();
      }
    } catch (_) {}

    // 4. Check pdf_templates table (template options, terms, formatting)
    try {
      final res = await Supabase.instance.client
          .from('pdf_templates')
          .select('template_config')
          .limit(1)
          .maybeSingle();
      if (res != null && res['template_config'] is Map) {
        final dbCfg = Map<String, dynamic>.from(res['template_config'] as Map);
        dbCfg.forEach((key, value) {
          if (value != null && value.toString().trim().isNotEmpty) {
            // Never let legacy template config overwrite company branding if resolved
            if (!hasResolvedCompany || !companyBrandKeys.contains(key)) {
              resolved[key] = value;
            }
          }
        });
      }
    } catch (_) {}

    if (initialConfig != null) {
      initialConfig.forEach((key, value) {
        if (value != null &&
            value.toString().trim().isNotEmpty &&
            value.toString() != 'IZYHEAT' &&
            value.toString() != 'IZYHEAT Office, India' &&
            value.toString() != 'info@izyheat.com') {
          resolved[key] = value;
        }
      });
    }

    return resolved;
  }

  static Future<pw.ImageProvider?> _fetchLogo(String? url) async {
    if (url == null || url.isEmpty) return null;
    try {
      return await networkImage(url).timeout(const Duration(seconds: 2));
    } catch (_) {}
    return null;
  }

  static final _currencyFormat = NumberFormat('#,##,##0.00', 'en_IN');
  static const _rupee = 'Rs. ';

  static String _cleanText(String? text) {
    if (text == null) return '';
    return text
        .replaceAll('₹', 'Rs. ')
        .replaceAll('•', '|')
        .replaceAll('·', '|');
  }

  static Future<String> resolveCurrentUserName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final staffName = prefs.getString('staff_session_name') ??
          prefs.getString('technician_session_name');
      if (staffName != null && staffName.trim().isNotEmpty) {
        return staffName.trim();
      }

      final supabase = Supabase.instance.client;
      final currentUser = supabase.auth.currentUser;
      if (currentUser != null) {
        final cached = prefs.getString('cached_profile_name_${currentUser.id}');
        if (cached != null && cached.trim().isNotEmpty) return cached.trim();

        final metaName = currentUser.userMetadata?['full_name'] as String? ??
            currentUser.userMetadata?['name'] as String?;
        if (metaName != null && metaName.trim().isNotEmpty)
          return metaName.trim();

        try {
          final res = await supabase
              .from('profiles')
              .select('full_name')
              .eq('id', currentUser.id)
              .maybeSingle();
          if (res != null &&
              res['full_name'] != null &&
              res['full_name'].toString().trim().isNotEmpty) {
            return res['full_name'].toString().trim();
          }
        } catch (_) {}

        if (currentUser.email != null && currentUser.email!.isNotEmpty) {
          return currentUser.email!.split('@').first;
        }
      }

      final custName = prefs.getString('customer_session_name');
      if (custName != null && custName.trim().isNotEmpty)
        return custName.trim();
    } catch (_) {}
    return 'Staff';
  }

  static List<TaxTierSummary> _calculateTaxTiers({
    required List<dynamic> lineItems,
    List<SupplementaryItem>? supplementaryItems,
    required bool isInterstate,
    double defaultRate = 18.0,
  }) {
    final Map<double, TaxTierSummary> tierMap = {};

    for (final item in lineItems) {
      double rate = defaultRate;
      double taxable = 0.0;
      if (item is LineItem) {
        rate = item.gstPercent;
        taxable = (item.qty * item.unitPrice) * (1 - item.discPercent / 100);
      } else if (item is SalesOrderLineItem) {
        rate = item.gstPercent;
        taxable = (item.qty * item.rate) * (1 - item.discPercent / 100);
      }
      final tier = tierMap.putIfAbsent(rate, () => TaxTierSummary(rate: rate));
      tier.taxableValue += taxable;
    }

    if (supplementaryItems != null) {
      for (final item in supplementaryItems) {
        if (item.type.toLowerCase() == 'included') continue;
        final rate = item.gstPercent;
        final suppTaxable = item.qty * item.rate;
        final tier =
            tierMap.putIfAbsent(rate, () => TaxTierSummary(rate: rate));
        tier.taxableValue += suppTaxable;
      }
    }

    if (tierMap.isEmpty) {
      tierMap[defaultRate] = TaxTierSummary(rate: defaultRate);
    }

    final sortedTiers = tierMap.values.toList()
      ..sort((a, b) => a.rate.compareTo(b.rate));
    for (final tier in sortedTiers) {
      if (!isInterstate) {
        tier.cgstAmount = tier.taxableValue * (tier.rate / 2) / 100;
        tier.sgstAmount = tier.taxableValue * (tier.rate / 2) / 100;
        tier.igstAmount = 0.0;
      } else {
        tier.cgstAmount = 0.0;
        tier.sgstAmount = 0.0;
        tier.igstAmount = tier.taxableValue * tier.rate / 100;
      }
      tier.totalTax = tier.cgstAmount + tier.sgstAmount + tier.igstAmount;
    }

    return sortedTiers;
  }

  // ─── QUOTATION PDF ───────────────────────────────────────────────────────────

  static Future<Uint8List> generateQuotationPdf({
    required Quotation quotation,
    required Customer customer,
    required Product product,
    required Map<String, dynamic> templateConfig,
    String copyType = 'Original For Recipient',
    String docTitle = 'QUOTATION',
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();
    final createdByName =
        (quotation.salesman != null && quotation.salesman!.trim().isNotEmpty)
            ? quotation.salesman!.trim()
            : null;

    final pdf = pw.Document();

    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 9292922992';
    final companyEmail = resolvedConfig['company_email'] as String? ??
        'insiyasolarindustry@gmail.com';
    final companyGst =
        resolvedConfig['company_gst'] as String? ?? '27CFTPS5292A1ZY';
    final companyStateCode = 27; // Maharashtra

    final bool isInterstate =
        quotation.stateCode != null && quotation.stateCode != companyStateCode;
    final bool isInvoice = docTitle.toUpperCase().contains('INVOICE');

    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );

    pdf.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => _buildHeader(
          companyName: companyName,
          companyAddress: companyAddress,
          companyPhone: companyPhone,
          companyEmail: companyEmail,
          companyGst: companyGst,
          docTitle: docTitle,
          docNumber: isInvoice
              ? quotation.quotationNumber.replaceAll('QT', 'INV')
              : quotation.quotationNumber,
          docDate: quotation.orderDate ?? quotation.createdAt,
          status: quotation.status.displayName,
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
          resolvedConfig['footer_text'] as String? ??
              'Thank you for your business.',
          context.pageNumber,
          context.pagesCount,
          generatedBy: generatedByName,
          createdBy: createdByName,
        ),
        build: (context) {
          double totalQty = quotation.lineItems
              .fold<double>(0, (sum, item) => sum + item.qty);
          double totalAmount = quotation.lineItems
              .fold<double>(0, (sum, item) => sum + item.total);
          if (quotation.supplementaryTerms != null) {
            for (final supp in quotation.supplementaryTerms!) {
              if (supp.type.toLowerCase() != 'included') {
                totalQty += supp.qty;
                totalAmount += supp.amount;
              }
            }
          }

          final taxTiers = _calculateTaxTiers(
            lineItems: quotation.lineItems,
            supplementaryItems: quotation.supplementaryTerms,
            isInterstate: isInterstate,
            defaultRate: quotation.cgstRate + quotation.sgstRate,
          );

          final taxableValue =
              quotation.subtotal + quotation.supplementarySubtotal;

          final cgstAmt = isInterstate
              ? 0.0
              : taxTiers.fold<double>(0, (s, t) => s + t.cgstAmount);
          final sgstAmt = isInterstate
              ? 0.0
              : taxTiers.fold<double>(0, (s, t) => s + t.sgstAmount);
          final igstAmt = isInterstate
              ? taxTiers.fold<double>(0, (s, t) => s + t.igstAmount)
              : 0.0;
          final totalTax = cgstAmt + sgstAmt + igstAmt;

          final unroundedTotal = taxableValue + totalTax;
          final finalRoundedTotal = unroundedTotal.roundToDouble();
          final roundOff = finalRoundedTotal - unroundedTotal;

          return [
            // Metadata Grid (2 columns)
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _metaItem(
                            isInvoice ? 'Invoice No.' : 'Quotation No.',
                            isInvoice
                                ? quotation.quotationNumber
                                    .replaceAll('QT', 'INV')
                                : quotation.quotationNumber),
                        _metaItem('Eway Bill No & Date', ''),
                        _metaItem('Bill Type', quotation.billType ?? 'Credit'),
                        _metaItem('Place of Supply',
                            quotation.placeOfSupply ?? 'Maharashtra'),
                        _metaItem('Payment Term', 'Credit'),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _metaItem(
                            isInvoice ? 'Invoice Date' : 'Quotation Date',
                            quotation.orderDate != null
                                ? DateFormat('dd/MM/yyyy')
                                    .format(quotation.orderDate!)
                                : DateFormat('dd/MM/yyyy')
                                    .format(quotation.createdAt)),
                        if (!isInvoice) ...[
                          _metaItem(
                              'Approval Date',
                              quotation.isApproved &&
                                      quotation.approvedAt != null
                                  ? DateFormat('dd/MM/yyyy')
                                      .format(quotation.approvedAt!)
                                  : 'Pending'),
                          _metaItem(
                              'Approved By',
                              quotation.isApproved
                                  ? (quotation.approverName ??
                                      'Admin / Sales Head')
                                  : '—'),
                        ],
                        _metaItem('Vehicle No', ''),
                        _metaItem(
                            'Distance',
                            quotation.distance != null
                                ? '${quotation.distance!.toStringAsFixed(0)} KM'
                                : null),
                        _metaItem('GR/LR No.', quotation.grLrNo),
                        _metaItem('Destination', quotation.destination),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),

            // Billing & Shipping Address Section
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text('Customer Name & Billing Address',
                          style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: const PdfColor.fromInt(0xFF1E3A5F))),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text('Shipping Address',
                          style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: const PdfColor.fromInt(0xFF1E3A5F))),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                              quotation.customerName ?? customer.companyName,
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              quotation.billingAddress ??
                                  customer.address ??
                                  '',
                              style: const pw.TextStyle(fontSize: 8)),
                          pw.SizedBox(height: 3),
                          pw.Text(
                              'Phone : ${quotation.customerPhone ?? customer.phone ?? "-"}',
                              style: const pw.TextStyle(fontSize: 8)),
                          if (customer.gstNumber != null &&
                              customer.gstNumber!.isNotEmpty)
                            pw.Text('GSTIN : ${customer.gstNumber}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          if (quotation.partyContactPerson != null &&
                              quotation.partyContactPerson!.isNotEmpty)
                            pw.Text(
                                'Party Contact Person : ${quotation.partyContactPerson}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                              quotation.shippingName ?? customer.companyName,
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              quotation.shippingAddress ??
                                  customer.address ??
                                  '',
                              style: const pw.TextStyle(fontSize: 8)),
                          pw.SizedBox(height: 3),
                          pw.Text('State Code : ${quotation.stateCode ?? 27}',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold)),
                          if (quotation.salesman != null &&
                              quotation.salesman!.isNotEmpty)
                            pw.Text('Salesman : ${quotation.salesman}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 12),

            // Line Items Table
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FixedColumnWidth(25), // S No
                1: const pw.FlexColumnWidth(3), // Description
                2: const pw.FixedColumnWidth(55), // HSN/SAC
                3: const pw.FixedColumnWidth(35), // Qty
                4: const pw.FixedColumnWidth(35), // UOM
                5: const pw.FixedColumnWidth(55), // Item Rate
                6: const pw.FixedColumnWidth(35), // Disc %
                7: const pw.FixedColumnWidth(40), // GST %
                8: const pw.FixedColumnWidth(65), // Amount
              },
              children: [
                // Header Row with dark blue background #1E3A5F and white text
                pw.TableRow(
                  decoration: const pw.BoxDecoration(
                      color: PdfColor.fromInt(0xFF1E3A5F)),
                  children: [
                    'S\nNo',
                    'Description',
                    'HSN / SAC',
                    'Qty',
                    'UOM',
                    'Item Rate',
                    'Disc %',
                    'GST\n%',
                    'Amount\n(INR)'
                  ]
                      .map((h) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 2, vertical: 4),
                            child: pw.Text(h,
                                style: pw.TextStyle(
                                    fontSize: 7.5,
                                    fontWeight: pw.FontWeight.bold,
                                    color: PdfColors.white),
                                textAlign: h == 'Description'
                                    ? pw.TextAlign.left
                                    : pw.TextAlign.center),
                          ))
                      .toList(),
                ),
                // Line Items Rows
                ...quotation.lineItems.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  return pw.TableRow(
                    children: [
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text('${idx + 1}',
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.center)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(item.description,
                                  style: const pw.TextStyle(fontSize: 7.5)),
                              if (item.remark != null &&
                                  item.remark!.trim().isNotEmpty) ...[
                                pw.SizedBox(height: 1),
                                pw.Text(
                                  item.remark!.trim(),
                                  style: pw.TextStyle(
                                    fontSize: 6.5,
                                    fontStyle: pw.FontStyle.italic,
                                    color: PdfColors.grey700,
                                  ),
                                ),
                              ],
                            ],
                          )),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(item.hsnSac ?? '',
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.center)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(item.qty.toInt().toString(),
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(item.uom,
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.center)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(_currencyFormat.format(item.unitPrice),
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                              '${item.discPercent.toStringAsFixed(2)}%',
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                              '${item.gstPercent.toStringAsFixed(0)}%',
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(_currencyFormat.format(item.total),
                              style: const pw.TextStyle(fontSize: 7.5),
                              textAlign: pw.TextAlign.right)),
                    ],
                  );
                }),
                // Appended Supplementary items in Quotation
                if (quotation.supplementaryTerms != null &&
                    quotation.supplementaryTerms!.isNotEmpty)
                  ...quotation.supplementaryTerms!.asMap().entries.map((suppEntry) {
                    final suppIdx = suppEntry.key;
                    final supp = suppEntry.value;
                    final isIncluded = supp.type.toLowerCase() == 'included';
                    final rowNumber = (quotation.lineItems.length + suppIdx + 1).toString();
                    return pw.TableRow(
                      children: [
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(rowNumber,
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.center)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  supp.type.trim().isEmpty || isIncluded
                                      ? supp.name
                                      : '${supp.name} (${supp.type})',
                                  style: const pw.TextStyle(fontSize: 7.5),
                                ),
                              ],
                            )),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text('-',
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.center)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                isIncluded ? '-' : supp.qty.toInt().toString(),
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(isIncluded ? '-' : 'NOS',
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.center)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                isIncluded
                                    ? '-'
                                    : _currencyFormat.format(supp.rate),
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text('-',
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                isIncluded
                                    ? '-'
                                    : '${supp.gstPercent.toStringAsFixed(0)}%',
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                isIncluded
                                    ? 'Included'
                                    : _currencyFormat.format(supp.amount),
                                style: const pw.TextStyle(fontSize: 7.5),
                                textAlign: pw.TextAlign.right)),
                      ],
                    );
                  }),
                // Totals Row
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('',
                            style: pw.TextStyle(
                                fontSize: 8, fontWeight: pw.FontWeight.bold))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('Total',
                            style: pw.TextStyle(
                                fontSize: 8, fontWeight: pw.FontWeight.bold))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('')),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(totalQty.toInt().toString(),
                            style: pw.TextStyle(
                                fontSize: 8, fontWeight: pw.FontWeight.bold),
                            textAlign: pw.TextAlign.right)),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('')),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('')),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('')),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text('')),
                    pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(_currencyFormat.format(totalAmount),
                            style: pw.TextStyle(
                                fontSize: 8, fontWeight: pw.FontWeight.bold),
                            textAlign: pw.TextAlign.right)),
                  ],
                ),
              ],
            ),
            pw.Divider(color: PdfColors.black, height: 1, thickness: 0.8),

            // Bottom Grid: Tax Summary vs Order Summary
            pw.Table(
              border: const pw.TableBorder(
                verticalInside:
                    pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(2),
              },
              children: [
                pw.TableRow(
                  children: [
                    // Left Box: Tax summary table & amount in words
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          // Tax summary table
                          pw.Table(
                            border: pw.TableBorder.all(
                                color: PdfColors.black, width: 0.5),
                            children: [
                              pw.TableRow(
                                decoration: const pw.BoxDecoration(
                                    color: PdfColors.grey200),
                                children: [
                                  'Tax Rate',
                                  'Taxable Value',
                                  'CGST Amount',
                                  'SGST Amount',
                                  'IGST Amount',
                                  'Total Tax'
                                ]
                                    .map((h) => pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(h,
                                              style: pw.TextStyle(
                                                  fontSize: 7,
                                                  fontWeight:
                                                      pw.FontWeight.bold),
                                              textAlign: pw.TextAlign.center),
                                        ))
                                    .toList(),
                              ),
                              ...taxTiers.map((tier) => pw.TableRow(
                                    children: [
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              'TAX @ ${tier.rateStr}%',
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.center)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat
                                                  .format(tier.taxableValue),
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.right)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat
                                                  .format(tier.cgstAmount),
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.right)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat
                                                  .format(tier.sgstAmount),
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.right)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat
                                                  .format(tier.igstAmount),
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.right)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat
                                                  .format(tier.totalTax),
                                              style: const pw.TextStyle(
                                                  fontSize: 7),
                                              textAlign: pw.TextAlign.right)),
                                    ],
                                  )),
                              if (taxTiers.length > 1)
                                pw.TableRow(
                                  decoration: const pw.BoxDecoration(
                                      color: PdfColors.grey100),
                                  children: [
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Total',
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.center)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text(
                                            _currencyFormat.format(
                                                taxTiers.fold<double>(
                                                    0,
                                                    (s, t) =>
                                                        s + t.taxableValue)),
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text(
                                            _currencyFormat.format(
                                                taxTiers.fold<double>(
                                                    0,
                                                    (s, t) =>
                                                        s + t.cgstAmount)),
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text(
                                            _currencyFormat.format(
                                                taxTiers.fold<double>(
                                                    0,
                                                    (s, t) =>
                                                        s + t.sgstAmount)),
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text(
                                            _currencyFormat.format(
                                                taxTiers.fold<double>(
                                                    0,
                                                    (s, t) =>
                                                        s + t.igstAmount)),
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text(
                                            _currencyFormat.format(
                                                taxTiers.fold<double>(0,
                                                    (s, t) => s + t.totalTax)),
                                            style: pw.TextStyle(
                                                fontSize: 7,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                  ],
                                ),
                            ],
                          ),
                          pw.SizedBox(height: 8),
                          // Tax and Bill amount in words
                          pw.Text(
                              'Tax Amount : ${numberToIndianWords(totalTax)}',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              'Bill Amount : ${numberToIndianWords(finalRoundedTotal)}',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold)),
                          pw.SizedBox(height: 6),
                          pw.Text(
                              'Remark : ${quotation.remarks ?? "Being Quotation Generated"}',
                              style: const pw.TextStyle(fontSize: 7.5)),
                        ],
                      ),
                    ),
                    // Right Box: Order Summary Box
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _totalSummaryRow('Sub Total', quotation.subtotal),
                          if (quotation.supplementarySubtotal > 0)
                            _totalSummaryRow('Supplementary Terms',
                                quotation.supplementarySubtotal),
                          _totalSummaryRow(
                              'Taxable Amount',
                              quotation.subtotal +
                                  quotation.supplementarySubtotal),
                          if (!isInterstate) ...[
                            _totalSummaryRow('CGST', cgstAmt),
                            _totalSummaryRow('SGST/UTGST', sgstAmt),
                          ] else ...[
                            _totalSummaryRow('IGST', igstAmt),
                          ],
                          if (roundOff.abs() >= 0.005)
                            _totalSummaryRow(
                              'Round Off',
                              roundOff,
                              customValue:
                                  'Rs. ${roundOff > 0 ? '+' : ''}${roundOff.toStringAsFixed(2)}',
                            ),
                          pw.Divider(color: PdfColors.black, thickness: 0.5),
                          _totalSummaryRow('Quotation Total', finalRoundedTotal,
                              bold: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.Divider(color: PdfColors.black, height: 1, thickness: 0.8),

            // Declaration & terms and conditions
            pw.Table(
              border: const pw.TableBorder(
                verticalInside:
                    pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(2),
              },
              children: [
                pw.TableRow(
                  children: [
                    // Declaration & Terms (Left)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Declaration:',
                              style: pw.TextStyle(
                                  fontSize: 7.5,
                                  fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                            'We declare that this invoice shows the actual price of the goods/services described and that all particulars are true and correct.',
                            style: const pw.TextStyle(fontSize: 7),
                          ),
                          () {
                            final effectivePaymentTerms = (quotation.paymentTerms != null &&
                                    quotation.paymentTerms!.isNotEmpty)
                                ? quotation.paymentTerms!
                                : (quotation.productSpecs?['payment_terms'] is List
                                    ? (quotation.productSpecs!['payment_terms'] as List)
                                        .whereType<Map>()
                                        .map((m) => Map<String, dynamic>.from(m))
                                        .toList()
                                    : <Map<String, dynamic>>[]);
                            if (effectivePaymentTerms.isEmpty) {
                              final pSent = quotation.productSpecs?['payment_sentence']?.toString() ??
                                  quotation.productSpecs?['payment_terms_sentence']?.toString();
                              if (pSent != null && pSent.trim().isNotEmpty) {
                                return pw.Padding(
                                  padding: const pw.EdgeInsets.only(top: 4),
                                  child: pw.Text('Payment Terms: $pSent',
                                      style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                                );
                              }
                              return pw.SizedBox();
                            }
                            return pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.SizedBox(height: 4),
                                pw.Text('Payment Terms:',
                                    style: pw.TextStyle(
                                        fontSize: 7.5,
                                        fontWeight: pw.FontWeight.bold)),
                                pw.SizedBox(height: 2),
                                pw.Table(
                                  border: pw.TableBorder.all(
                                      color: PdfColors.grey400, width: 0.5),
                                  children: [
                                    pw.TableRow(
                                      decoration: const pw.BoxDecoration(
                                          color: PdfColors.grey200),
                                      children: [
                                        pw.Padding(
                                            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                            child: pw.Text('Term / Stage',
                                                style: pw.TextStyle(
                                                    fontSize: 6.5,
                                                    fontWeight:
                                                        pw.FontWeight.bold))),
                                        pw.Padding(
                                            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                            child: pw.Text('Percentage',
                                                style: pw.TextStyle(
                                                    fontSize: 6.5,
                                                    fontWeight: pw.FontWeight.bold),
                                                textAlign: pw.TextAlign.center)),
                                        pw.Padding(
                                            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                            child: pw.Text('Amount (Rs.)',
                                                style: pw.TextStyle(
                                                    fontSize: 6.5,
                                                    fontWeight: pw.FontWeight.bold),
                                                textAlign: pw.TextAlign.right)),
                                      ],
                                    ),
                                    ...effectivePaymentTerms.map((term) {
                                      final name = term['term']?.toString() ??
                                          term['condition']?.toString() ??
                                          term['stage']?.toString() ??
                                          term['name']?.toString() ?? '';
                                      final pct =
                                          term['percent']?.toString() ??
                                          term['percentage']?.toString() ??
                                          '0';
                                      final pctNum = double.tryParse(pct) ??
                                          ((term['percent'] as num?)?.toDouble() ??
                                           (term['percentage'] as num?)?.toDouble() ??
                                              0.0);
                                      final amt =
                                          (finalRoundedTotal * (pctNum / 100.0))
                                              .roundToDouble();
                                      return pw.TableRow(
                                        children: [
                                          pw.Padding(
                                              padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                              child: pw.Text(name,
                                                  style: const pw.TextStyle(
                                                      fontSize: 6.5))),
                                          pw.Padding(
                                              padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                              child: pw.Text('$pct%',
                                                  style: const pw.TextStyle(
                                                      fontSize: 6.5),
                                                  textAlign: pw.TextAlign.center)),
                                          pw.Padding(
                                              padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                                              child: pw.Text(
                                                  _currencyFormat.format(amt),
                                                  style: const pw.TextStyle(
                                                      fontSize: 6.5),
                                                  textAlign: pw.TextAlign.right)),
                                        ],
                                      );
                                    }),
                                  ],
                                ),
                              ],
                            );
                          }(),
                          if (quotation.supplementaryTerms != null &&
                              quotation.supplementaryTerms!.isNotEmpty) ...[
                            pw.SizedBox(height: 6),
                            pw.Text('Supplementary Terms / Additional Scope:',
                                style: pw.TextStyle(
                                    fontSize: 7.5,
                                    fontWeight: pw.FontWeight.bold)),
                            pw.SizedBox(height: 3),
                            pw.Table(
                              border: pw.TableBorder.all(
                                  color: PdfColors.grey400, width: 0.5),
                              columnWidths: {
                                0: const pw.FlexColumnWidth(3), // Item / Term
                                1: const pw.FixedColumnWidth(48), // Type
                                2: const pw.FixedColumnWidth(28), // Qty
                                3: const pw.FixedColumnWidth(45), // Rate
                                4: const pw.FixedColumnWidth(32), // GST %
                                5: const pw.FixedColumnWidth(55), // Total
                              },
                              children: [
                                pw.TableRow(
                                  decoration: const pw.BoxDecoration(
                                      color: PdfColors.grey200),
                                  children: [
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Item / Term',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight:
                                                    pw.FontWeight.bold))),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Type',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.center)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Qty',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.center)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Rate (Rs.)',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('GST %',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.center)),
                                    pw.Padding(
                                        padding: const pw.EdgeInsets.all(3),
                                        child: pw.Text('Total (Rs.)',
                                            style: pw.TextStyle(
                                                fontSize: 6.5,
                                                fontWeight: pw.FontWeight.bold),
                                            textAlign: pw.TextAlign.right)),
                                  ],
                                ),
                                ...quotation.supplementaryTerms!.map((item) {
                                  final isIncluded =
                                      item.type.toLowerCase() == 'included';
                                  return pw.TableRow(
                                    children: [
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(item.name,
                                              style: const pw.TextStyle(
                                                  fontSize: 6.5))),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(item.type,
                                              style: pw.TextStyle(
                                                  fontSize: 6.5,
                                                  fontWeight: isIncluded
                                                      ? pw.FontWeight.bold
                                                      : pw.FontWeight.normal,
                                                  color: isIncluded
                                                      ? const PdfColor.fromInt(
                                                          0xFF047857)
                                                      : PdfColors.black),
                                              textAlign: pw.TextAlign.center)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              isIncluded
                                                  ? '-'
                                                  : '${item.qty.toInt()}',
                                              style: const pw.TextStyle(
                                                  fontSize: 6.5),
                                              textAlign: pw.TextAlign.center)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              isIncluded
                                                  ? '-'
                                                  : _currencyFormat
                                                      .format(item.rate),
                                              style: const pw.TextStyle(
                                                  fontSize: 6.5),
                                              textAlign: pw.TextAlign.right)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              isIncluded
                                                  ? '-'
                                                  : '${item.gstPercent.toStringAsFixed(0)}%',
                                              style: const pw.TextStyle(
                                                  fontSize: 6.5),
                                              textAlign: pw.TextAlign.center)),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              isIncluded
                                                  ? 'Included'
                                                  : _currencyFormat
                                                      .format(item.amount),
                                              style: pw.TextStyle(
                                                  fontSize: 6.5,
                                                  fontWeight: isIncluded
                                                      ? pw.FontWeight.bold
                                                      : pw.FontWeight.normal,
                                                  color: isIncluded
                                                      ? const PdfColor.fromInt(
                                                          0xFF047857)
                                                      : PdfColors.black),
                                              textAlign: pw.TextAlign.right)),
                                    ],
                                  );
                                }),
                                // Total Row for Supplementary Table
                                () {
                                  final totalSupplementaryAmount = quotation
                                      .supplementaryTerms!
                                      .fold<double>(
                                          0,
                                          (sum, it) =>
                                              sum +
                                              (it.type.toLowerCase() ==
                                                      'included'
                                                  ? 0.0
                                                  : it.amount));
                                  return pw.TableRow(
                                    decoration: const pw.BoxDecoration(
                                        color: PdfColors.grey100),
                                    children: [
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text('Total Supplementary',
                                              style: pw.TextStyle(
                                                  fontSize: 6.5,
                                                  fontWeight:
                                                      pw.FontWeight.bold))),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text('')),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text('')),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text('')),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text('')),
                                      pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(
                                              _currencyFormat.format(
                                                  totalSupplementaryAmount),
                                              style: pw.TextStyle(
                                                  fontSize: 6.5,
                                                  fontWeight:
                                                      pw.FontWeight.bold),
                                              textAlign: pw.TextAlign.right)),
                                    ],
                                  );
                                }(),
                              ],
                            ),
                          ],
                          if (quotation.termsText != null &&
                              quotation.termsText!.isNotEmpty) ...[
                            pw.SizedBox(height: 6),
                            pw.Text('Terms and Conditions:',
                                style: pw.TextStyle(
                                    fontSize: 7.5,
                                    fontWeight: pw.FontWeight.bold)),
                            pw.Text(quotation.termsText!,
                                style: const pw.TextStyle(fontSize: 7)),
                          ],
                        ],
                      ),
                    ),
                    // Signatures (Right)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Align(
                            alignment: pw.Alignment.topRight,
                            child: pw.Text('For ${companyName.toUpperCase()}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          ),
                          pw.SizedBox(height: 25),
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Column(
                                children: [
                                  pw.Container(
                                      width: 80,
                                      height: 0.5,
                                      color: PdfColors.black),
                                  pw.SizedBox(height: 2),
                                  pw.Text("Receiver's Signature",
                                      style: const pw.TextStyle(fontSize: 7.5)),
                                ],
                              ),
                              pw.Column(
                                children: [
                                  pw.Container(
                                      width: 80,
                                      height: 0.5,
                                      color: PdfColors.black),
                                  pw.SizedBox(height: 2),
                                  pw.Text('Authorised Signatory',
                                      style: const pw.TextStyle(fontSize: 7.5)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildTankSpecPdfTable(Map<String, dynamic> tankSpec) {
    final mat = tankSpec['material']?.toString().toUpperCase() ?? 'GI';
    final cap = (tankSpec['capacity'] as num?)?.toInt() ?? 500;
    final shell = tankSpec['shell_thickness']?.toString() ?? '3mm';
    final dish = tankSpec['dish_thickness']?.toString() ?? '3mm';
    final ins = (tankSpec['insulation']
                    ?.toString()
                    .toLowerCase()
                    .contains('puff') ==
                true ||
            tankSpec['insulation']?.toString().toLowerCase().contains('puf') ==
                true)
        ? 'PUF'
        : (tankSpec['insulation']?.toString() ?? 'PUF');
    final isPress = tankSpec['is_pressurized'] as bool? ?? true;
    final pressStr = isPress ? 'Pressurized' : 'Non-Pressurized';

    final rows = [
      ('01', 'Capacity and Thickness', '$cap ltr, $shell Shell, $dish Dish.'),
      ('02', 'Operating pressure', isPress ? 'Up to 5 Bar' : 'Atmospheric'),
      ('03', 'Testing Pressure', isPress ? '7 bar pressure' : 'Atmospheric'),
      ('04', 'Hot Water Inlet/ outlet', '2 Inch,'),
      ('05', 'Heat Pump Circulation', '1 Inch,'),
      ('06', 'Outer Tank Insulation', ins),
      ('07', 'Temperature drop', '3° C / 8 hour'),
      ('08', 'Inner and outer Tank', mat),
      ('09', 'Tank direction', 'Horizontal / Vertical'),
      ('10', 'Other', 'Solar Provision Additional Heat Pump Provision'),
    ];

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(height: 14),
        pw.Text(
          'TECHNICAL SPECIFICATION FOR : $mat HOT WATER STORAGE TANK.',
          style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              decoration: pw.TextDecoration.underline),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
          columnWidths: {
            0: const pw.FixedColumnWidth(28),
            1: const pw.FixedColumnWidth(100),
            2: const pw.FixedColumnWidth(140),
            3: const pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3.5),
                  child: pw.Text('SL\nNO',
                      style: pw.TextStyle(
                          fontSize: 7, fontWeight: pw.FontWeight.bold),
                      textAlign: pw.TextAlign.center),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3.5),
                  child: pw.Text('',
                      style: pw.TextStyle(
                          fontSize: 7, fontWeight: pw.FontWeight.bold)),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3.5),
                  child: pw.Text('DESCRIPTION',
                      style: pw.TextStyle(
                          fontSize: 7, fontWeight: pw.FontWeight.bold)),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3.5),
                  child: pw.Text('SPECIFICATION',
                      style: pw.TextStyle(
                          fontSize: 7, fontWeight: pw.FontWeight.bold)),
                ),
              ],
            ),
            ...rows.asMap().entries.map((entry) {
              final idx = entry.key;
              final r = entry.value;
              return pw.TableRow(
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(3.5),
                    child: pw.Text(r.$1,
                        style: const pw.TextStyle(fontSize: 7),
                        textAlign: pw.TextAlign.center),
                  ),
                  if (idx == 0)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(3.5),
                      child: pw.Text(
                        '$cap Ltr\nHOT WATER\nSTORAGE $mat\n$pressStr\nTANK',
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                        textAlign: pw.TextAlign.center,
                      ),
                    )
                  else
                    pw.Container(),
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(3.5),
                    child:
                        pw.Text(r.$2, style: const pw.TextStyle(fontSize: 7)),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(3.5),
                    child:
                        pw.Text(r.$3, style: const pw.TextStyle(fontSize: 7)),
                  ),
                ],
              );
            }),
          ],
        ),
      ],
    );
  }

  static pw.Widget _metaItem(String label, String? value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        children: [
          pw.SizedBox(
              width: 100,
              child: pw.Text(label,
                  style: pw.TextStyle(
                      fontSize: 8, fontWeight: pw.FontWeight.bold))),
          pw.Text(' : ',
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
          pw.Expanded(
              child:
                  pw.Text(value ?? '', style: const pw.TextStyle(fontSize: 8))),
        ],
      ),
    );
  }

  static pw.Widget _totalSummaryRow(String label, double amount,
      {bool bold = false, String? customValue}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                  fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : null)),
          pw.Text(customValue ?? '$_rupee${_currencyFormat.format(amount)}',
              style: pw.TextStyle(
                  fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : null)),
        ],
      ),
    );
  }

  // ─── BOQ PDF ─────────────────────────────────────────────────────────────────

  static Future<Uint8List> generateBoqPdf({
    required Boq boq,
    required Customer customer,
    required Product product,
    required Quotation quotation,
    required Map<String, dynamic> templateConfig,
    String scopeFilter = 'all', // 'all', 'company', 'customer'
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();
    final createdByName =
        (quotation.salesman != null && quotation.salesman!.trim().isNotEmpty)
            ? quotation.salesman!.trim()
            : null;

    final pdf = pw.Document();

    String docTitle = 'BILL OF QUANTITIES';
    if (scopeFilter == 'company') {
      docTitle = 'BILL OF QUANTITIES (COMPANY SCOPE)';
    } else if (scopeFilter == 'customer') {
      docTitle = 'BILL OF QUANTITIES (CUSTOMER SCOPE)';
    }

    final companyItems = boq.items.where((i) => i.scope == 'company').toList();
    final customerItems =
        boq.items.where((i) => i.scope == 'customer').toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => _buildHeader(
          companyName: resolvedConfig['company_name'] as String? ??
              'INSIYA SOLAR INDUSTRY',
          companyAddress: resolvedConfig['company_address'] as String? ?? '',
          companyPhone: resolvedConfig['company_phone'] as String? ?? '',
          companyEmail: resolvedConfig['company_email'] as String? ?? '',
          companyGst: resolvedConfig['company_gst'] as String? ?? '',
          docTitle: docTitle,
          docNumber: boq.boqNumber,
          docDate: boq.createdAt,
          status: boq.status.displayName,
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
          resolvedConfig['footer_text'] as String? ??
              'Thank you for your business.',
          context.pageNumber,
          context.pagesCount,
          generatedBy: generatedByName,
          createdBy: createdByName,
        ),
        build: (context) {
          final quotationItemNames = quotation.lineItems
              .map((li) => li.description)
              .where((d) => d.isNotEmpty)
              .join(', ');
          final displayProductName =
              quotationItemNames.isNotEmpty ? quotationItemNames : product.name;

          return [
            _buildBillTo(customer),
            pw.SizedBox(height: 10),
            // Product Title Banner
            pw.Container(
              width: double.infinity,
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF1E3A5F),
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Text(
                'BOQ for product: ${_cleanText(displayProductName)}',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 8),
            // Reference to quotation
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: const pw.BoxDecoration(
                color: PdfColors.blue50,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Text(
                'Reference Quotation: ${quotation.quotationNumber}',
                style: pw.TextStyle(fontSize: 10, color: PdfColors.blue800),
              ),
            ),
            pw.SizedBox(height: 16),
            // BOQ items table (Filtered by scope)
            if (scopeFilter == 'all' || scopeFilter == 'company') ...[
              _buildSectionTitle('Company Scope'),
              pw.SizedBox(height: 8),
              _buildBoqItemsTable(companyItems),
              pw.SizedBox(height: 16),
            ],
            if (scopeFilter == 'all' || scopeFilter == 'customer') ...[
              _buildSectionTitle('Customer Scope'),
              pw.SizedBox(height: 8),
              _buildBoqItemsTable(customerItems),
              pw.SizedBox(height: 16),
            ],
            if (boq.remarks != null && boq.remarks!.trim().isNotEmpty) ...[
              _buildSectionTitle('Remarks / Notes'),
              pw.SizedBox(height: 6),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(4)),
                  border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                ),
                child: pw.Text(
                  _cleanText(boq.remarks!),
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
            ],
          ];
        },
      ),
    );

    return pdf.save();
  }

  // ─── FACTORY ORDER PDF ───────────────────────────────────────────────────────

  static Future<Uint8List> generateFactoryOrderPdf({
    required FactoryOrder factoryOrder,
    required Customer customer,
    required Product product,
    required Map<String, dynamic> templateConfig,
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _buildHeader(
              companyName: resolvedConfig['company_name'] as String? ??
                  'INSIYA SOLAR INDUSTRY',
              companyAddress:
                  resolvedConfig['company_address'] as String? ?? '',
              companyPhone: resolvedConfig['company_phone'] as String? ?? '',
              companyEmail: resolvedConfig['company_email'] as String? ?? '',
              companyGst: '',
              docTitle: 'FACTORY ORDER',
              docNumber: factoryOrder.orderNumber,
              docDate: factoryOrder.createdAt,
              status: factoryOrder.status.displayName,
              logoImage: logoImage,
            ),
            pw.SizedBox(height: 20),
            // Customer & product info
            pw.Row(
              children: [
                pw.Expanded(
                  child: _infoBlock('Customer', customer.companyName),
                ),
                pw.Expanded(
                  child: _infoBlock('Product', product.name),
                ),
              ],
            ),
            if (factoryOrder.expectedCompletionDate != null) ...[
              pw.SizedBox(height: 8),
              _infoBlock(
                'Expected Completion',
                DateFormat('dd MMM yyyy')
                    .format(factoryOrder.expectedCompletionDate!),
              ),
            ],
            // Custom Fields / Additional Details
            () {
              final customTitle = (factoryOrder
                      .productionSpecs['custom_fields_title'] as String?)
                  ?.trim();
              final sectionTitle =
                  (customTitle != null && customTitle.isNotEmpty)
                      ? customTitle
                      : 'Additional Details';
              Map<String, dynamic> customFields = {};
              if (factoryOrder.productionSpecs['custom_fields'] is Map) {
                customFields = Map<String, dynamic>.from(
                    factoryOrder.productionSpecs['custom_fields'] as Map);
              } else if (factoryOrder.productionSpecs.isNotEmpty) {
                customFields =
                    Map<String, dynamic>.from(factoryOrder.productionSpecs)
                      ..remove('custom_fields_title')
                      ..remove('custom_fields_defs');
              }

              final validCustomFields = customFields.entries
                  .where((e) =>
                      e.value != null && e.value.toString().trim().isNotEmpty)
                  .toList();

              if (validCustomFields.isNotEmpty) {
                return pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(height: 16),
                    _buildSectionTitle(sectionTitle),
                    pw.SizedBox(height: 8),
                    _buildCustomFieldsTable(validCustomFields),
                  ],
                );
              }
              return pw.SizedBox();
            }(),
            if (factoryOrder.factoryNotes != null &&
                factoryOrder.factoryNotes!.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              _buildSectionTitle('Notes'),
              pw.SizedBox(height: 8),
              pw.Text(
                _cleanText(factoryOrder.factoryNotes),
                style: pw.TextStyle(fontSize: 10),
              ),
            ],
            if (factoryOrder.items.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              _buildSectionTitle('Items to Manufacture'),
              pw.SizedBox(height: 8),
              _buildFactoryItemsTable(factoryOrder.items),
            ],
            pw.Spacer(),
            _buildFooter(
              resolvedConfig['footer_text'] as String? ??
                  'Thank you for your business.',
              1,
              1,
              generatedBy: generatedByName,
            ),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateStoreItemsPdf({
    required String orderNumber,
    required List<FactoryStoreItem> storeItems,
    required Customer customer,
    required Product product,
    required Map<String, dynamic> templateConfig,
    String? generatedByName,
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final pdf = pw.Document();
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final resolvedGeneratedBy =
        generatedByName ?? await resolveCurrentUserName();

    String fmtQty(double q) =>
        q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => ctx.pageNumber == 1
            ? _buildHeader(
                companyName: resolvedConfig['company_name'] as String? ??
                    'INSIYA SOLAR INDUSTRY',
                companyAddress:
                    resolvedConfig['company_address'] as String? ?? '',
                companyPhone: resolvedConfig['company_phone'] as String? ?? '',
                companyEmail: resolvedConfig['company_email'] as String? ?? '',
                companyGst: '',
                docTitle: 'STORE ITEMS',
                docNumber: orderNumber,
                docDate: DateTime.now(),
                status: 'Store Verification',
                logoImage: logoImage,
              )
            : pw.SizedBox.shrink(),
        footer: (ctx) => _buildFooter(
          resolvedConfig['footer_text'] as String? ??
              'Thank you for your business.',
          ctx.pageNumber,
          ctx.pagesCount,
          generatedBy: resolvedGeneratedBy,
        ),
        build: (ctx) => [
          pw.SizedBox(height: 16),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _infoBlock('Customer', customer.companyName),
              ),
              pw.SizedBox(width: 24),
              pw.Expanded(
                child: _infoBlock('Product', product.name),
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          _buildSectionTitle('Store Items Breakdown (from Delivery Challans)'),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FixedColumnWidth(26),
              1: const pw.FlexColumnWidth(3),
              2: const pw.FixedColumnWidth(46),
              3: const pw.FixedColumnWidth(60),
              4: const pw.FixedColumnWidth(52),
              5: const pw.FixedColumnWidth(56),
              6: const pw.FixedColumnWidth(60),
            },
            children: [
              pw.TableRow(
                decoration:
                    const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A5F)),
                children: [
                  '#',
                  'Item Name',
                  'Unit',
                  'Req. Qty',
                  'Avail.',
                  'Avail. Qty',
                  'Bal. Qty',
                ]
                    .map((h) => pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            _cleanText(h),
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ))
                    .toList(),
              ),
              ...storeItems.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: idx.isEven ? PdfColors.grey50 : PdfColors.white,
                  ),
                  children: [
                    '${idx + 1}',
                    item.itemName,
                    item.unit,
                    fmtQty(item.requiredQty),
                    item.isAvailable ? 'Yes' : 'No',
                    item.isAvailable ? fmtQty(item.availQty) : '0',
                    fmtQty(item.balanceQty),
                  ]
                      .map((v) => pw.Padding(
                            padding: const pw.EdgeInsets.all(5),
                            child: pw.Text(
                              _cleanText(v),
                              style: const pw.TextStyle(fontSize: 8.5),
                            ),
                          ))
                      .toList(),
                );
              }),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // ─── PURCHASE ORDER PDF ──────────────────────────────────────────────────────

  static Future<Uint8List> generatePurchaseOrderPdf({
    required PurchaseOrder purchaseOrder,
    required Customer customer,
    required Product product,
    required Map<String, dynamic> templateConfig,
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => _buildHeader(
          companyName: resolvedConfig['company_name'] as String? ??
              'INSIYA SOLAR INDUSTRY',
          companyAddress: resolvedConfig['company_address'] as String? ?? '',
          companyPhone: resolvedConfig['company_phone'] as String? ?? '',
          companyEmail: resolvedConfig['company_email'] as String? ?? '',
          companyGst: resolvedConfig['company_gst'] as String? ?? '',
          docTitle: 'MATERIAL REQUISITION',
          docNumber: purchaseOrder.poNumber,
          docDate: purchaseOrder.createdAt,
          status: purchaseOrder.status.displayName,
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
          resolvedConfig['footer_text'] as String? ??
              'Thank you for your business.',
          context.pageNumber,
          context.pagesCount,
          generatedBy: generatedByName,
        ),
        build: (context) => [
          // Vendor details
          _buildSectionTitle('Vendor Details'),
          pw.SizedBox(height: 8),
          _buildVendorBlock(purchaseOrder.vendorDetails),
          pw.SizedBox(height: 16),
          // Items table
          _buildSectionTitle('Items'),
          pw.SizedBox(height: 8),
          _buildPoItemsTable(purchaseOrder.items),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Text(
                  'Total Qty: ${purchaseOrder.items.fold<num>(0, (sum, it) => sum + it.qty).toInt()}',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1E3A5F),
                  ),
                ),
              ),
            ],
          ),
          if (purchaseOrder.purchaseNotes != null) ...[
            pw.SizedBox(height: 16),
            _buildSectionTitle('Notes'),
            pw.SizedBox(height: 8),
            pw.Text(
              _cleanText(purchaseOrder.purchaseNotes),
              style: pw.TextStyle(fontSize: 10),
            ),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  // ─── SHARED HELPERS ──────────────────────────────────────────────────────────

  static pw.Widget _buildHeader({
    required String companyName,
    required String companyAddress,
    required String companyPhone,
    required String companyEmail,
    required String companyGst,
    required String docTitle,
    required String docNumber,
    required DateTime docDate,
    required String status,
    pw.ImageProvider? logoImage,
  }) {
    final cleanCompanyName = _cleanText(companyName);
    final cleanCompanyAddress = _cleanText(companyAddress);
    final cleanCompanyPhone = _cleanText(companyPhone);
    final cleanCompanyEmail = _cleanText(companyEmail);
    final cleanCompanyGst = _cleanText(companyGst);
    final cleanDocTitle = _cleanText(docTitle);
    final cleanDocNumber = _cleanText(docNumber);
    final cleanStatus = _cleanText(status);

    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Company info
            pw.Expanded(
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoImage != null) ...[
                    pw.Image(logoImage,
                        width: 60, height: 60, fit: pw.BoxFit.contain),
                    pw.SizedBox(width: 12),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          cleanCompanyName,
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            color: const PdfColor.fromInt(0xFF1E3A5F),
                          ),
                        ),
                        if (cleanCompanyAddress.isNotEmpty)
                          pw.Text(cleanCompanyAddress,
                              style: const pw.TextStyle(
                                  fontSize: 9, color: PdfColors.grey700)),
                        if (cleanCompanyPhone.isNotEmpty)
                          pw.Text(cleanCompanyPhone,
                              style: const pw.TextStyle(
                                  fontSize: 9, color: PdfColors.grey700)),
                        if (cleanCompanyEmail.isNotEmpty)
                          pw.Text(cleanCompanyEmail,
                              style: const pw.TextStyle(
                                  fontSize: 9, color: PdfColors.grey700)),
                        if (cleanCompanyGst.isNotEmpty)
                          pw.Text(cleanCompanyGst,
                              style: const pw.TextStyle(
                                  fontSize: 9, color: PdfColors.grey700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Document info
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 14, vertical: 6),
                  decoration: const pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFF1E3A5F),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                  ),
                  child: pw.Text(
                    cleanDocTitle,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(cleanDocNumber,
                    style: pw.TextStyle(
                        fontSize: 11, fontWeight: pw.FontWeight.bold)),
                pw.Text(
                  DateFormat('dd MMM yyyy').format(docDate),
                  style:
                      const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
                pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: pw.BoxDecoration(
                    color: cleanStatus.toLowerCase() == 'confirmed' ||
                            cleanStatus.toLowerCase() == 'approved' ||
                            cleanStatus == 'Submitted'
                        ? PdfColors.green100
                        : PdfColors.orange100,
                    borderRadius:
                        const pw.BorderRadius.all(pw.Radius.circular(3)),
                  ),
                  child: pw.Text(
                    cleanStatus.toLowerCase() == 'confirmed'
                        ? 'Approved'
                        : cleanStatus,
                    style: pw.TextStyle(
                      fontSize: 9,
                      color: cleanStatus.toLowerCase() == 'confirmed' ||
                              cleanStatus.toLowerCase() == 'approved' ||
                              cleanStatus == 'Submitted'
                          ? PdfColors.green800
                          : PdfColors.orange800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.Divider(thickness: 1.5, color: const PdfColor.fromInt(0xFF1E3A5F)),
        pw.SizedBox(height: 8),
      ],
    );
  }

  static pw.Widget _buildBillTo(Customer customer) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'BILL TO',
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.grey700,
            letterSpacing: 1,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(_cleanText(customer.companyName),
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        if (customer.contactPerson != null)
          pw.Text(_cleanText(customer.contactPerson!),
              style: const pw.TextStyle(fontSize: 10)),
        if (customer.phone != null)
          pw.Text(_cleanText(customer.phone!),
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        if (customer.email != null)
          pw.Text(_cleanText(customer.email!),
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        if (customer.address != null)
          pw.Text(_cleanText(customer.address!),
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        if (customer.gstNumber != null)
          pw.Text('GSTIN: ${_cleanText(customer.gstNumber)}',
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
      ],
    );
  }

  static pw.Widget _buildSectionTitle(String title) {
    return pw.Text(
      _cleanText(title),
      style: pw.TextStyle(
        fontSize: 11,
        fontWeight: pw.FontWeight.bold,
        color: const PdfColor.fromInt(0xFF1E3A5F),
      ),
    );
  }

  static pw.Widget _buildBoqItemsTable(List<BoqItem> items) {
    if (items.isEmpty) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Text('No items in this scope.',
            style: pw.TextStyle(
                fontStyle: pw.FontStyle.italic,
                fontSize: 9,
                color: PdfColors.grey600)),
      );
    }
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: [
        pw.TableRow(
          decoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A5F)),
          children: ['Component', 'Qty', 'Unit']
              .map((h) => pw.Padding(
                    padding: const pw.EdgeInsets.all(5),
                    child: pw.Text(_cleanText(h),
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                  ))
              .toList(),
        ),
        ...items.asMap().entries.map((entry) {
          final i = entry.key;
          final item = entry.value;
          return pw.TableRow(
            decoration: pw.BoxDecoration(
                color: i.isEven ? PdfColors.grey50 : PdfColors.white),
            children: [
              item.component,
              item.qty.toInt().toString(),
              item.unit,
            ]
                .map((v) => pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text(_cleanText(v),
                          style: const pw.TextStyle(fontSize: 9)),
                    ))
                .toList(),
          );
        }),
      ],
    );
  }

  static pw.Widget _buildFactoryItemsTable(List<FactoryOrderItem> items) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: [
        pw.TableRow(
          decoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A5F)),
          children: ['Item Name', 'Qty']
              .map((h) => pw.Padding(
                    padding: const pw.EdgeInsets.all(5),
                    child: pw.Text(_cleanText(h),
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                  ))
              .toList(),
        ),
        ...items.asMap().entries.map((entry) {
          final i = entry.key;
          final item = entry.value;
          return pw.TableRow(
            decoration: pw.BoxDecoration(
                color: i.isEven ? PdfColors.grey50 : PdfColors.white),
            children: [
              item.itemName,
              item.qty.toInt().toString(),
            ]
                .map((v) => pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text(_cleanText(v),
                          style: const pw.TextStyle(fontSize: 9)),
                    ))
                .toList(),
          );
        }),
      ],
    );
  }

  static pw.Widget _buildPoItemsTable(List<PoItem> items) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: [
        pw.TableRow(
          decoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A5F)),
          children: ['Description', 'Qty', 'Unit']
              .map((h) => pw.Padding(
                    padding: const pw.EdgeInsets.all(5),
                    child: pw.Text(_cleanText(h),
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                  ))
              .toList(),
        ),
        ...items.asMap().entries.map((entry) {
          final i = entry.key;
          final item = entry.value;
          return pw.TableRow(
            decoration: pw.BoxDecoration(
                color: i.isEven ? PdfColors.grey50 : PdfColors.white),
            children: [
              item.description,
              item.qty.toInt().toString(),
              item.unit,
            ]
                .map((v) => pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text(_cleanText(v),
                          style: const pw.TextStyle(fontSize: 9)),
                    ))
                .toList(),
          );
        }),
      ],
    );
  }

  static pw.Widget _buildCustomFieldsTable(
      List<MapEntry<String, dynamic>> entries) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: {
        0: const pw.FlexColumnWidth(2),
        1: const pw.FlexColumnWidth(3),
      },
      children: entries.asMap().entries.map((entry) {
        final i = entry.key;
        final kv = entry.value;
        return pw.TableRow(
          decoration: pw.BoxDecoration(
              color: i.isEven ? PdfColors.grey50 : PdfColors.white),
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(_cleanText(kv.key),
                  style: pw.TextStyle(
                      fontSize: 9, fontWeight: pw.FontWeight.bold)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(_cleanText(kv.value?.toString()),
                  style: const pw.TextStyle(fontSize: 9)),
            ),
          ],
        );
      }).toList(),
    );
  }

  static pw.Widget _buildVendorBlock(VendorDetails vendor) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(_cleanText(vendor.vendorName),
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        if (vendor.contactPerson != null)
          pw.Text(_cleanText(vendor.contactPerson!),
              style: const pw.TextStyle(fontSize: 10)),
        if (vendor.phone != null)
          pw.Text(_cleanText(vendor.phone!),
              style: const pw.TextStyle(fontSize: 10)),
        if (vendor.email != null)
          pw.Text(_cleanText(vendor.email!),
              style: const pw.TextStyle(fontSize: 10)),
        if (vendor.address != null)
          pw.Text(_cleanText(vendor.address!),
              style: const pw.TextStyle(fontSize: 10)),
        if (vendor.gstNumber != null)
          pw.Text('GSTIN: ${_cleanText(vendor.gstNumber)}',
              style: const pw.TextStyle(fontSize: 10)),
      ],
    );
  }

  static Future<String?> resolveUserName(String? userId) async {
    if (userId == null || userId.trim().isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('cached_profile_name_$userId');
      if (cached != null && cached.trim().isNotEmpty) return cached.trim();

      final supabase = Supabase.instance.client;
      final res = await supabase
          .from('profiles')
          .select('full_name, email')
          .eq('id', userId)
          .maybeSingle();
      if (res != null) {
        final name = res['full_name']?.toString().trim();
        if (name != null && name.isNotEmpty) {
          await prefs.setString('cached_profile_name_$userId', name);
          return name;
        }
        final email = res['email']?.toString().trim();
        if (email != null && email.isNotEmpty) {
          return email.split('@').first;
        }
      }
    } catch (_) {}
    return null;
  }

  static pw.Widget _buildFooter(
    String footerText,
    int pageNumber,
    int totalPages, {
    String? generatedBy,
    String? createdBy,
    String? updatedBy,
  }) {
    final List<String> attributions = [];
    if (createdBy != null && createdBy.trim().isNotEmpty) {
      attributions.add('Created by: ${_cleanText(createdBy)}');
    }
    if (updatedBy != null &&
        updatedBy.trim().isNotEmpty &&
        updatedBy.trim().toLowerCase() != createdBy?.trim().toLowerCase()) {
      attributions.add('Updated by: ${_cleanText(updatedBy)}');
    }
    if (generatedBy != null && generatedBy.trim().isNotEmpty) {
      attributions.add('Generated by: ${_cleanText(generatedBy)}');
    }

    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey300),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                _cleanText(footerText),
                style:
                    const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
            ),
            if (attributions.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                child: pw.Text(
                  attributions.join('   |   '),
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            pw.Text(
              'Page $pageNumber of $totalPages',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _infoBlock(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(_cleanText(label),
            style: pw.TextStyle(
                fontSize: 9,
                color: PdfColors.grey700,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.5)),
        pw.Text(_cleanText(value), style: const pw.TextStyle(fontSize: 11)),
      ],
    );
  }

  // ─── SALES ORDER PDF ─────────────────────────────────────────────────────────

  static String formatSalesOrderNumber(String raw, [DateTime? date]) {
    final clean = raw.trim();
    final fy = FinancialYearHelper.getFinancialYearCode(date);
    if (clean.isEmpty) return 'IZY/SO/$fy/00001';

    // If clean starts with IZY/SO/
    if (clean.startsWith('IZY/SO/')) {
      final sub = clean.substring(7); // text after 'IZY/SO/'
      final subParts = sub.split('/');
      if (subParts.length == 2) {
        // Check if inverted: e.g. '00027/26-27'
        if (RegExp(r'^\d+$').hasMatch(subParts[0]) &&
            !RegExp(r'^\d+$').hasMatch(subParts[1])) {
          final seq = subParts[0].padLeft(5, '0');
          final targetFy =
              RegExp(r'^\d{2}-\d{2}$').hasMatch(subParts[1]) ? subParts[1] : fy;
          return 'IZY/SO/$targetFy/$seq';
        } else if (!RegExp(r'^\d+$').hasMatch(subParts[0]) &&
            RegExp(r'^\d+$').hasMatch(subParts[1])) {
          final seq = subParts[1].padLeft(5, '0');
          final targetFy =
              RegExp(r'^\d{2}-\d{2}$').hasMatch(subParts[0]) ? subParts[0] : fy;
          return 'IZY/SO/$targetFy/$seq';
        }
      }
      return FinancialYearHelper.formatDocumentNumber(clean, date);
    }

    // Pattern: "00051/26-27" or "00051/2026" or "51/2026"
    if (clean.contains('/')) {
      final parts = clean.split('/');
      if (RegExp(r'^\d+$').hasMatch(parts[0])) {
        final seq = parts[0].padLeft(5, '0');
        final targetFy =
            parts.length > 1 && RegExp(r'^\d{2}-\d{2}$').hasMatch(parts[1])
                ? parts[1]
                : fy;
        return 'IZY/SO/$targetFy/$seq';
      } else if (parts.length > 1 && RegExp(r'^\d+$').hasMatch(parts[1])) {
        final seq = parts[1].padLeft(5, '0');
        final targetFy =
            RegExp(r'^\d{2}-\d{2}$').hasMatch(parts[0]) ? parts[0] : fy;
        return 'IZY/SO/$targetFy/$seq';
      }
    }

    final digits = RegExp(r'\d+').firstMatch(clean)?.group(0);
    if (digits != null) {
      return 'IZY/SO/$fy/${digits.padLeft(5, '0')}';
    }

    return 'IZY/SO/$fy/$clean';
  }

  static Future<Uint8List> generateSalesOrderPdf({
    required SalesOrder salesOrder,
    required Customer customer,
    required Product product,
    required String variant,
    required Map<String, dynamic> templateConfig,
    Quotation? quotation,
  }) async {
    Quotation? resolvedQuotation = quotation;
    if (resolvedQuotation == null && salesOrder.pipelineId.isNotEmpty) {
      try {
        final supabase = Supabase.instance.client;
        final qRes = await supabase
            .from('quotations')
            .select()
            .eq('pipeline_id', salesOrder.pipelineId)
            .maybeSingle();
        if (qRes != null) {
          resolvedQuotation = Quotation.fromJson(qRes);
        }
      } catch (_) {}
    }

    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();
    final createdByName =
        (salesOrder.salesman != null && salesOrder.salesman!.trim().isNotEmpty)
            ? salesOrder.salesman!.trim()
            : null;

    final pdf = pw.Document();

    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 92929 22992';
    final companyEmail = resolvedConfig['company_email'] as String? ??
        'insiyasolarindustry@gmail.com';
    final companyGst =
        resolvedConfig['company_gst'] as String? ?? '27CFTPS5292A1ZY';

    final cleanCompanyName = _cleanText(companyName);
    final formattedSoNum = formatSalesOrderNumber(
        salesOrder.salesOrderNumber, salesOrder.orderDate);

    final String salesOrderDocTitle;
    if (variant == 'technical') {
      salesOrderDocTitle = 'SALES ORDER (BOQ)';
    } else if (variant == 'production') {
      salesOrderDocTitle = 'SALES ORDER (FACTORY)';
    } else {
      salesOrderDocTitle = 'SALES ORDER';
    }

    final isInterstate =
        !(salesOrder.placeOfSupply?.trim().toLowerCase() == 'maharashtra' ||
            salesOrder.placeOfSupply?.trim().toLowerCase() == '27' ||
            salesOrder.placeOfSupply?.trim().toLowerCase() == 'mh' ||
            salesOrder.cgstAmount > 0);

    final effectiveSupplementary =
        salesOrder.supplementaryTerms ?? resolvedQuotation?.supplementaryTerms;
    final effectivePaymentTermsStages =
        salesOrder.paymentTermsStages ?? resolvedQuotation?.paymentTerms;

    final taxTiers = _calculateTaxTiers(
      lineItems: salesOrder.lineItems,
      supplementaryItems: effectiveSupplementary,
      isInterstate: isInterstate,
      defaultRate: salesOrder.cgstRate + salesOrder.sgstRate,
    );
    final soTaxableValue =
        taxTiers.fold<double>(0, (s, t) => s + t.taxableValue);
    final soCgstAmt = taxTiers.fold<double>(0, (s, t) => s + t.cgstAmount);
    final soSgstAmt = taxTiers.fold<double>(0, (s, t) => s + t.sgstAmount);
    final soIgstAmt = taxTiers.fold<double>(0, (s, t) => s + t.igstAmount);
    final soTotalTax = taxTiers.fold<double>(0, (s, t) => s + t.totalTax);
    final soUnroundedTotal = soTaxableValue + soTotalTax;
    final soFinalTotal = soUnroundedTotal.roundToDouble();
    final soRoundOff = soFinalTotal - soUnroundedTotal;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 26, vertical: 20),
        header: (context) => _buildHeader(
          companyName: companyName,
          companyAddress: companyAddress,
          companyPhone: companyPhone,
          companyEmail: companyEmail,
          companyGst: variant == 'production' ? '' : 'GSTIN : $companyGst',
          docTitle: salesOrderDocTitle,
          docNumber: formattedSoNum,
          docDate: salesOrder.orderDate,
          status: salesOrder.status.displayName,
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
          variant == 'production'
              ? ''
              : (resolvedConfig['footer_text'] as String? ??
                  'Thank you for your business.'),
          context.pageNumber,
          context.pagesCount,
          generatedBy: generatedByName,
          createdBy: createdByName,
        ),
        build: (context) => [
          // Shipping metadata card
          // For Factory (production) and BOQ (technical) variants, Customer Name & Address table
          // is placed first, followed immediately by Destination & Expected Dispatch with no spacing in between.
          if (variant != 'production' && variant != 'technical') ...[
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    _metaCellRow('Sales Order No.', formattedSoNum),
                    _metaCellRow('Order Date',
                        DateFormat('dd/MM/yyyy').format(salesOrder.orderDate)),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _metaCellRow(
                        'Shipping Company', salesOrder.shippingCompany),
                    _metaCellRow('Vehicle No', salesOrder.vehicleNumber),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _metaCellRow('Eway Bill No & Date',
                        '${salesOrder.ewayBillNo ?? ''}${salesOrder.ewayBillDate != null && salesOrder.ewayBillDate!.isNotEmpty ? " | Dated ${salesOrder.ewayBillDate!}" : ""}'),
                    _metaCellRow('Distance', salesOrder.distance),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _metaCellRow('Bill Type', salesOrder.billType ?? 'Credit'),
                    _metaCellRow('GR/LR No.', salesOrder.grLrNo),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _metaCellRow('Place of Supply', salesOrder.placeOfSupply),
                    _metaCellRow('Destination', salesOrder.destination),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _metaCellRow('Payment Term', salesOrder.paymentTerms),
                    _metaCellRow(
                      'Expected Dispatch',
                      salesOrder.expectedDispatchDate != null
                          ? DateFormat('dd/MM/yyyy')
                              .format(salesOrder.expectedDispatchDate!)
                          : '',
                    ),
                  ],
                ),
                if (salesOrder.effectiveWarrantySummary != null &&
                    salesOrder.effectiveWarrantySummary!.trim().isNotEmpty)
                  pw.TableRow(
                    children: [
                      _metaCellRow(
                          'Product Warranty', salesOrder.effectiveWarrantySummary),
                      _metaCellRow('', ''),
                    ],
                  ),
              ],
            ),
            pw.SizedBox(height: 12),

            // Bill To and Shipped To Addresses
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text('Customer Name & Billing Address',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text('Shipping Address',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    // Billing Address Cell
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(_cleanText(customer.companyName),
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              _cleanText(salesOrder.billingAddress ??
                                  customer.address),
                              style: const pw.TextStyle(fontSize: 8)),
                          if (customer.gstNumber != null &&
                              customer.gstNumber!.isNotEmpty)
                            pw.Text(
                                'GSTIN : ${_cleanText(customer.gstNumber)}  State Code : ${customer.gstNumber!.length >= 2 ? customer.gstNumber!.substring(0, 2) : "27"}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          if (customer.phone != null &&
                              customer.phone!.isNotEmpty)
                            pw.Text('Phone : ${_cleanText(customer.phone)}',
                                style: const pw.TextStyle(fontSize: 8)),
                          if (salesOrder.partyContactPerson != null &&
                              salesOrder.partyContactPerson!.isNotEmpty)
                            pw.Text(
                                'Party Contact Person : ${_cleanText(salesOrder.partyContactPerson)}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                    // Shipping Address Cell
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(_cleanText(customer.companyName),
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              _cleanText(salesOrder.shippingAddress ??
                                  customer.address),
                              style: const pw.TextStyle(fontSize: 8)),
                          if (customer.gstNumber != null &&
                              customer.gstNumber!.isNotEmpty)
                            pw.Text(
                                'State Code : ${customer.gstNumber!.length >= 2 ? customer.gstNumber!.substring(0, 2) : "27"}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          pw.SizedBox(height: 10),
                          if (salesOrder.salesman != null &&
                              salesOrder.salesman!.isNotEmpty)
                            pw.Text(
                                'Salesman : ${_cleanText(salesOrder.salesman)}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 12),
          ] else ...[
            // In Factory & BOQ sales order (Production & Site):
            // 1. Customer Name & Billing Address / Shipping Address Table
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text('Customer Name & Billing Address',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text('Shipping Address',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    // Billing Address Cell
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(_cleanText(customer.companyName),
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              _cleanText(salesOrder.billingAddress ??
                                  customer.address),
                              style: const pw.TextStyle(fontSize: 8)),
                          if (customer.gstNumber != null &&
                              customer.gstNumber!.isNotEmpty)
                            pw.Text(
                                'GSTIN : ${_cleanText(customer.gstNumber)}  State Code : ${customer.gstNumber!.length >= 2 ? customer.gstNumber!.substring(0, 2) : "27"}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          if (customer.phone != null &&
                              customer.phone!.isNotEmpty)
                            pw.Text('Phone : ${_cleanText(customer.phone)}',
                                style: const pw.TextStyle(fontSize: 8)),
                          if (salesOrder.partyContactPerson != null &&
                              salesOrder.partyContactPerson!.isNotEmpty)
                            pw.Text(
                                'Party Contact Person : ${_cleanText(salesOrder.partyContactPerson)}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                    // Shipping Address Cell
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(_cleanText(customer.companyName),
                              style: pw.TextStyle(
                                  fontSize: 9, fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                              _cleanText(salesOrder.shippingAddress ??
                                  customer.address),
                              style: const pw.TextStyle(fontSize: 8)),
                          if (customer.gstNumber != null &&
                              customer.gstNumber!.isNotEmpty)
                            pw.Text(
                                'State Code : ${customer.gstNumber!.length >= 2 ? customer.gstNumber!.substring(0, 2) : "27"}',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold)),
                          pw.SizedBox(height: 10),
                          if (salesOrder.salesman != null &&
                              salesOrder.salesman!.isNotEmpty)
                            pw.Text(
                                'Salesman : ${_cleanText(salesOrder.salesman)}',
                                style: const pw.TextStyle(fontSize: 8)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            // 2. Destination & Expected Dispatch Table beneath customer name & billing address table, NO spacing in between!
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    _metaCellRow('Destination', salesOrder.destination),
                    _metaCellRow(
                      'Expected Dispatch',
                      salesOrder.expectedDispatchDate != null
                          ? DateFormat('dd/MM/yyyy')
                              .format(salesOrder.expectedDispatchDate!)
                          : '',
                    ),
                  ],
                ),
                if (salesOrder.effectiveWarrantySummary != null &&
                    salesOrder.effectiveWarrantySummary!.trim().isNotEmpty)
                  pw.TableRow(
                    children: [
                      _metaCellRow(
                          'Product Warranty', salesOrder.effectiveWarrantySummary),
                      _metaCellRow('', ''),
                    ],
                  ),
              ],
            ),
            pw.SizedBox(height: 8),
          ],

          // Line items table with supplementary items appended beneath
          _buildSalesOrderItemsTable(
            salesOrder,
            variant,
            supplementaryItems: effectiveSupplementary,
          ),
          pw.SizedBox(height: 8),

          if (variant == 'commercial') ...[
            // Totals block & Taxes
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Tax Matrix table
                      _buildTaxMatrixTable(
                        salesOrder,
                        quotation: resolvedQuotation,
                        precalculatedTiers: taxTiers,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Tax Amount : ${numberToIndianWords(soTotalTax)}',
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text(
                        'Bill Amount : ${numberToIndianWords(soFinalTotal)}',
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                      ),
                      if (salesOrder.remarks != null &&
                          salesOrder.remarks!.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text('Remark : ',
                            style: pw.TextStyle(
                                fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        pw.Text(_cleanText(salesOrder.remarks),
                            style: const pw.TextStyle(fontSize: 7.5)),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 15),
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _soTotalRow('Sub Total', soTaxableValue),
                      _soTotalRow('Taxable Amount', soTaxableValue),
                      if (soCgstAmt > 0) ...[
                        _soTotalRow('CGST Amount', soCgstAmt),
                        _soTotalRow('SGST Amount', soSgstAmt),
                      ] else ...[
                        _soTotalRow('IGST Amount', soIgstAmt),
                      ],
                      if (soRoundOff.abs() >= 0.005)
                        _soTotalRow(
                          'Round Off',
                          soRoundOff,
                          customValue:
                              'Rs. ${soRoundOff > 0 ? '+' : ''}${soRoundOff.toStringAsFixed(2)}',
                        ),
                      pw.Divider(thickness: 0.5),
                      _soTotalRow('Order Total', soFinalTotal, bold: true),
                    ],
                  ),
                ),
              ],
            ),
          ],

          // Payment Terms: Commercial variant ONLY!
          () {
            final payTerms = effectivePaymentTermsStages;
            if (variant != 'commercial' ||
                payTerms == null ||
                payTerms.isEmpty) {
              return pw.SizedBox();
            }
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(height: 6),
                pw.Text('Payment Terms:',
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.Table(
                  border:
                      pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                  children: [
                    pw.TableRow(
                      decoration:
                          const pw.BoxDecoration(color: PdfColors.grey200),
                      children: [
                        pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 3, vertical: 2),
                            child: pw.Text('Term / Stage',
                                style: pw.TextStyle(
                                    fontSize: 6.5,
                                    fontWeight: pw.FontWeight.bold))),
                        pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 3, vertical: 2),
                            child: pw.Text('Percentage',
                                style: pw.TextStyle(
                                    fontSize: 6.5,
                                    fontWeight: pw.FontWeight.bold),
                                textAlign: pw.TextAlign.center)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 3, vertical: 2),
                            child: pw.Text('Amount (Rs.)',
                                style: pw.TextStyle(
                                    fontSize: 6.5,
                                    fontWeight: pw.FontWeight.bold),
                                textAlign: pw.TextAlign.right)),
                      ],
                    ),
                    ...payTerms.map((term) {
                      final name = term['term']?.toString() ?? '';
                      final pct = term['percent']?.toString() ?? '0';
                      final pctNum = double.tryParse(pct) ??
                          ((term['percent'] as num?)?.toDouble() ?? 0.0);
                      final amt =
                          (soFinalTotal * (pctNum / 100.0)).roundToDouble();
                      return pw.TableRow(
                        children: [
                          pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 3, vertical: 2),
                              child: pw.Text(name,
                                  style: const pw.TextStyle(fontSize: 6.5))),
                          pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 3, vertical: 2),
                              child: pw.Text('$pct%',
                                  style: const pw.TextStyle(fontSize: 6.5),
                                  textAlign: pw.TextAlign.center)),
                          pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 3, vertical: 2),
                              child: pw.Text(_currencyFormat.format(amt),
                                  style: const pw.TextStyle(fontSize: 6.5),
                                  textAlign: pw.TextAlign.right)),
                        ],
                      );
                    }),
                  ],
                ),
              ],
            );
          }(),

          if (variant != 'production') ...[
            pw.SizedBox(height: 8),
            // Declaration
            pw.Text(
              'Declaration:\nWe declare that this invoice shows the actual price of the goods / services described and that all particulars are true and correct.',
              style:
                  const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 10),
            // Sign-off
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                        width: 100, height: 1, color: PdfColors.grey500),
                    pw.SizedBox(height: 3),
                    pw.Text("Receiver's Signature",
                        style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('For ${cleanCompanyName.toUpperCase()}',
                        style: pw.TextStyle(
                            fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 18),
                    pw.Container(
                        width: 120, height: 1, color: PdfColors.grey500),
                    pw.SizedBox(height: 3),
                    pw.Text('Authorised Signatory',
                        style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  // ─── DELIVERY CHALLAN PDF ────────────────────────────────────────────────────

  static String formatDeliveryChallanNumber(String raw, [DateTime? date]) {
    final clean = raw.trim();
    final fy = FinancialYearHelper.getFinancialYearCode(date);
    if (clean.isEmpty) return 'IZY/DC/$fy/00001';

    String base = clean;
    if (base.startsWith('IZY/SO/')) {
      base = base.replaceFirst('IZY/SO/', '');
    } else if (base.startsWith('IZY/DC/')) {
      base = base.replaceFirst('IZY/DC/', '');
    }

    final subParts = base.split('/');
    if (subParts.length == 2) {
      if (RegExp(r'^\d+$').hasMatch(subParts[0]) &&
          !RegExp(r'^\d+$').hasMatch(subParts[1])) {
        // Inverted: "00027/26-27"
        final seq = subParts[0].padLeft(5, '0');
        final targetFy =
            RegExp(r'^\d{2}-\d{2}$').hasMatch(subParts[1]) ? subParts[1] : fy;
        return 'IZY/DC/$targetFy/$seq';
      } else if (!RegExp(r'^\d+$').hasMatch(subParts[0]) &&
          RegExp(r'^\d+$').hasMatch(subParts[1])) {
        // Standard: "26-27/00027"
        final seq = subParts[1].padLeft(5, '0');
        final targetFy =
            RegExp(r'^\d{2}-\d{2}$').hasMatch(subParts[0]) ? subParts[0] : fy;
        return 'IZY/DC/$targetFy/$seq';
      }
    }

    if (clean.contains('/')) {
      final parts = clean.split('/');
      if (RegExp(r'^\d+$').hasMatch(parts[0])) {
        final seq = parts[0].padLeft(5, '0');
        final targetFy =
            parts.length > 1 && RegExp(r'^\d{2}-\d{2}$').hasMatch(parts[1])
                ? parts[1]
                : fy;
        return 'IZY/DC/$targetFy/$seq';
      } else if (parts.length > 1 && RegExp(r'^\d+$').hasMatch(parts[1])) {
        final seq = parts[1].padLeft(5, '0');
        final targetFy =
            RegExp(r'^\d{2}-\d{2}$').hasMatch(parts[0]) ? parts[0] : fy;
        return 'IZY/DC/$targetFy/$seq';
      }
    }

    final digits = RegExp(r'\d+').firstMatch(clean)?.group(0);
    if (digits != null) {
      return 'IZY/DC/$fy/${digits.padLeft(5, '0')}';
    }

    return 'IZY/DC/$fy/$clean';
  }

  static Future<Uint8List> generateDeliveryChallanPdf({
    required SalesOrder salesOrder,
    required Customer customer,
    required Product product,
    required Map<String, dynamic> templateConfig,
    String? quotationNumber,
    DateTime? challanDate,
    List<SalesOrderLineItem>? customLineItems,
    String? customChallanNumber,
    String? deliveryTakenBy,
  }) async {
    final resolvedConfig =
        await resolveTemplateConfig(templateConfig, product: product);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();
    final createdByName =
        (salesOrder.salesman != null && salesOrder.salesman!.trim().isNotEmpty)
            ? salesOrder.salesman!.trim()
            : null;

    final pdf = pw.Document();

    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 92929 22992';
    final companyEmail = resolvedConfig['company_email'] as String? ??
        'insiyasolarindustry@gmail.com';
    final companyGst =
        resolvedConfig['company_gst'] as String? ?? '27CFTPS5292A1ZY';

    final cleanCompanyName = _cleanText(companyName);
    final effectiveChallanDate = challanDate ?? salesOrder.orderDate;
    final formattedDcNum = customChallanNumber ??
        formatDeliveryChallanNumber(
            salesOrder.salesOrderNumber, effectiveChallanDate);

    final effectiveSalesOrder =
        customLineItems != null && customLineItems.isNotEmpty
            ? SalesOrder(
                id: salesOrder.id,
                pipelineId: salesOrder.pipelineId,
                salesOrderNumber: salesOrder.salesOrderNumber,
                orderDate: salesOrder.orderDate,
                shippingCompany: salesOrder.shippingCompany,
                vehicleNumber: salesOrder.vehicleNumber,
                distance: salesOrder.distance,
                grLrNo: salesOrder.grLrNo,
                destination: salesOrder.destination,
                placeOfSupply: salesOrder.placeOfSupply,
                paymentTerms: salesOrder.paymentTerms,
                billingAddress: salesOrder.billingAddress,
                shippingAddress: salesOrder.shippingAddress,
                expectedDispatchDate: salesOrder.expectedDispatchDate,
                ewayBillNo: salesOrder.ewayBillNo,
                ewayBillDate: salesOrder.ewayBillDate,
                billType: salesOrder.billType,
                salesman: salesOrder.salesman,
                partyContactPerson: salesOrder.partyContactPerson,
                productWarranty: salesOrder.productWarranty,
                lineItems: customLineItems,
                subtotal: salesOrder.subtotal,
                cgstRate: salesOrder.cgstRate,
                sgstRate: salesOrder.sgstRate,
                cgstAmount: salesOrder.cgstAmount,
                sgstAmount: salesOrder.sgstAmount,
                igstAmount: salesOrder.igstAmount,
                grandTotal: salesOrder.grandTotal,
                remarks: salesOrder.remarks,
                status: salesOrder.status,
                createdAt: salesOrder.createdAt,
                updatedAt: salesOrder.updatedAt,
              )
            : salesOrder;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 26, vertical: 20),
        header: (context) => _buildHeader(
          companyName: companyName,
          companyAddress: companyAddress,
          companyPhone: companyPhone,
          companyEmail: companyEmail,
          companyGst: 'GSTIN : $companyGst',
          docTitle: 'DELIVERY CHALLAN',
          docNumber: formattedDcNum,
          docDate: effectiveChallanDate,
          status: 'Confirmed',
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
          resolvedConfig['footer_text'] as String? ??
              'Thank you for your business.',
          context.pageNumber,
          context.pagesCount,
          generatedBy: generatedByName,
          createdBy: createdByName,
        ),
        build: (context) => [
          // Shipping metadata card: Delivery Challan No., Challan Date, Ref No. (Quotation), Vehicle No, etc.
          // Removed Expected Dispatch and Payment Terms as requested.
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(1),
            },
            children: [
              pw.TableRow(
                children: [
                  _metaCellRow('Delivery Challan No.', formattedDcNum),
                  _metaCellRow('Challan Date',
                      DateFormat('dd/MM/yyyy').format(effectiveChallanDate)),
                ],
              ),
              pw.TableRow(
                children: [
                  _metaCellRow('Ref No.', quotationNumber ?? '-'),
                  _metaCellRow('Vehicle No', effectiveSalesOrder.vehicleNumber),
                ],
              ),
              pw.TableRow(
                children: [
                  _metaCellRow(
                      'Shipping Company', effectiveSalesOrder.shippingCompany),
                  _metaCellRow('Distance', effectiveSalesOrder.distance),
                ],
              ),
              pw.TableRow(
                children: [
                  _metaCellRow('Eway Bill No & Date',
                      '${effectiveSalesOrder.ewayBillNo ?? ''}${effectiveSalesOrder.ewayBillDate != null && effectiveSalesOrder.ewayBillDate!.isNotEmpty ? " | Dated ${effectiveSalesOrder.ewayBillDate!}" : ""}'),
                  _metaCellRow('GR/LR No.', effectiveSalesOrder.grLrNo),
                ],
              ),
              pw.TableRow(
                children: [
                  _metaCellRow(
                      'Bill Type', effectiveSalesOrder.billType ?? 'Credit'),
                  _metaCellRow('Destination', effectiveSalesOrder.destination),
                ],
              ),
              pw.TableRow(
                children: [
                  _metaCellRow(
                      'Place of Supply', effectiveSalesOrder.placeOfSupply),
                  _metaCellRow(
                      'Delivery Taken By',
                      deliveryTakenBy ??
                          effectiveSalesOrder.partyContactPerson ??
                          '-'),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // Bill To and Shipped To Addresses
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(1),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text('Customer Name & Billing Address',
                        style: pw.TextStyle(
                            fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Text('Shipping Address',
                        style: pw.TextStyle(
                            fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                  ),
                ],
              ),
              pw.TableRow(
                children: [
                  // Billing Address Cell
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(_cleanText(customer.companyName),
                            style: pw.TextStyle(
                                fontSize: 9, fontWeight: pw.FontWeight.bold)),
                        pw.Text(
                            _cleanText(effectiveSalesOrder.billingAddress ??
                                customer.address),
                            style: const pw.TextStyle(fontSize: 8)),
                        if (customer.gstNumber != null &&
                            customer.gstNumber!.isNotEmpty)
                          pw.Text(
                              'GSTIN : ${_cleanText(customer.gstNumber)}  State Code : ${customer.gstNumber!.length >= 2 ? customer.gstNumber!.substring(0, 2) : "27"}',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        if (customer.phone != null &&
                            customer.phone!.isNotEmpty)
                          pw.Text('Phone : ${_cleanText(customer.phone)}',
                              style: const pw.TextStyle(fontSize: 8)),
                        if (effectiveSalesOrder.partyContactPerson != null &&
                            effectiveSalesOrder.partyContactPerson!.isNotEmpty)
                          pw.Text(
                              'Party Contact Person : ${_cleanText(effectiveSalesOrder.partyContactPerson)}',
                              style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                  ),
                  // Shipping Address Cell
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(_cleanText(customer.companyName),
                            style: pw.TextStyle(
                                fontSize: 9, fontWeight: pw.FontWeight.bold)),
                        pw.Text(
                            _cleanText(effectiveSalesOrder.shippingAddress ??
                                effectiveSalesOrder.billingAddress ??
                                customer.address),
                            style: const pw.TextStyle(fontSize: 8)),
                        pw.SizedBox(height: 4),
                        if (effectiveSalesOrder.salesman != null &&
                            effectiveSalesOrder.salesman!.isNotEmpty)
                          pw.Text(
                              'Salesman : ${_cleanText(effectiveSalesOrder.salesman)}',
                              style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // Line items table - exact same as technical (BOQ) with remarks
          _buildSalesOrderItemsTable(effectiveSalesOrder, 'challan'),
          pw.SizedBox(height: 25),

          // Declaration
          pw.Text(
            'Declaration:\nWe declare that this invoice shows the actual price of the goods / services described and that all particulars are true and correct.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 30),

          // Sign-off
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(width: 100, height: 1, color: PdfColors.grey500),
                  pw.SizedBox(height: 4),
                  pw.Text("Receiver's Signature",
                      style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('For ${cleanCompanyName.toUpperCase()}',
                      style: pw.TextStyle(
                          fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 25),
                  pw.Container(width: 120, height: 1, color: PdfColors.grey500),
                  pw.SizedBox(height: 4),
                  pw.Text('Authorised Signatory',
                      style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _metaCellRow(String label, String? value) {
    if (label.isEmpty) return pw.Container();
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 105,
            child: pw.Text(_cleanText(label),
                style:
                    pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Text(' : ',
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
          pw.Expanded(
            child: pw.Text(_cleanText(value ?? ''),
                style: const pw.TextStyle(fontSize: 8)),
          ),
        ],
      ),
    );
  }

  static pw.Widget _soTotalRow(String label, double amount,
      {bool bold = false, String? customValue}) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(_cleanText(label),
            style: pw.TextStyle(
                fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : null)),
        pw.Text(
          customValue ?? '$_rupee${_currencyFormat.format(amount)}',
          style: pw.TextStyle(
              fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : null),
        ),
      ],
    );
  }

  static pw.Widget _buildSalesOrderItemsTable(
      SalesOrder salesOrder, String variant,
      {List<SupplementaryItem>? supplementaryItems}) {
    final items = salesOrder.lineItems;
    final headers = variant == 'commercial'
        ? [
            'S No',
            'Description',
            'HSN / SAC',
            'Qty',
            'UOM',
            'Item Rate',
            'Disc %',
            'GST %',
            'Amount (INR)'
          ]
        : (variant == 'technical' || variant == 'challan')
            ? ['S No', 'Description', 'Qty', 'UOM']
            : ['S No', 'Description', 'Qty', 'UOM'];

    final widths = variant == 'commercial'
        ? {
            0: const pw.FixedColumnWidth(25),
            1: const pw.FlexColumnWidth(3),
            2: const pw.FixedColumnWidth(55),
            3: const pw.FixedColumnWidth(35),
            4: const pw.FixedColumnWidth(35),
            5: const pw.FixedColumnWidth(50),
            6: const pw.FixedColumnWidth(35),
            7: const pw.FixedColumnWidth(40),
            8: const pw.FixedColumnWidth(60),
          }
        : (variant == 'technical' || variant == 'challan')
            ? {
                0: const pw.FixedColumnWidth(30),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FixedColumnWidth(60),
                3: const pw.FixedColumnWidth(60),
              }
            : {
                0: const pw.FixedColumnWidth(30),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FixedColumnWidth(60),
                3: const pw.FixedColumnWidth(60),
              };

    double totalQty = 0;
    double totalAmount = 0;
    for (final item in items) {
      totalQty += item.qty;
      final lineTaxable = (item.qty * item.rate) * (1 - item.discPercent / 100);
      final lineAmountIncludingTax = lineTaxable * (1 + item.gstPercent / 100);
      totalAmount += lineAmountIncludingTax;
    }

    if (supplementaryItems != null) {
      for (final supp in supplementaryItems) {
        final isIncluded = supp.type.toLowerCase() == 'included';
        if (!isIncluded) {
          totalQty += supp.qty;
          final suppTaxable = supp.qty * supp.rate;
          final suppAmountIncludingTax =
              suppTaxable * (1 + supp.gstPercent / 100);
          totalAmount += suppAmountIncludingTax;
        } else {
          if (variant == 'technical' ||
              variant == 'challan' ||
              variant == 'production') {
            totalQty += supp.qty;
          }
        }
      }
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: widths,
      children: [
        // Header
        pw.TableRow(
          decoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A5F)),
          children: headers.map((h) {
            return pw.Padding(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
              child: pw.Text(
                _cleanText(h),
                style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold),
                textAlign: h == 'Description'
                    ? pw.TextAlign.left
                    : pw.TextAlign.center,
              ),
            );
          }).toList(),
        ),
        // Rows
        ...items.asMap().entries.map((entry) {
          final idx = entry.key;
          final item = entry.value;

          final lineTaxable =
              (item.qty * item.rate) * (1 - item.discPercent / 100);
          final lineAmountIncludingTax =
              lineTaxable * (1 + item.gstPercent / 100);

          final cells = variant == 'commercial'
              ? [
                  (idx + 1).toString(),
                  item.description,
                  item.hsnSac ?? '',
                  item.qty.toInt().toString(),
                  item.uom,
                  _currencyFormat.format(item.rate),
                  '${item.discPercent.toStringAsFixed(2)}%',
                  '${item.gstPercent.toStringAsFixed(0)}%',
                  _currencyFormat.format(lineAmountIncludingTax),
                ]
              : (variant == 'technical' || variant == 'challan')
                  ? [
                      (idx + 1).toString(),
                      item.description,
                      item.qty == item.qty.roundToDouble()
                          ? '${item.qty.toInt()}.00'
                          : item.qty.toStringAsFixed(2),
                      item.uom.toUpperCase(),
                    ]
                  : [
                      (idx + 1).toString(),
                      item.description,
                      item.qty.toInt().toString(),
                      item.uom,
                    ];

          return pw.TableRow(
            decoration: pw.BoxDecoration(
                color: idx.isEven ? PdfColors.grey50 : PdfColors.white),
            children: cells.asMap().entries.map((cellEntry) {
              final colIdx = cellEntry.key;
              final val = cellEntry.value;

              final alignRight = variant == 'commercial'
                  ? (colIdx == 3 ||
                      colIdx == 5 ||
                      colIdx == 6 ||
                      colIdx == 7 ||
                      colIdx == 8)
                  : (colIdx == 2);

              if (colIdx == 1) {
                final isBoldTitle = variant == 'technical' || variant == 'challan';
                final isBoq = variant == 'boq';
                return pw.Padding(
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        _cleanText(val),
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: isBoldTitle ? pw.FontWeight.bold : pw.FontWeight.normal,
                        ),
                      ),
                      if (!isBoq &&
                          item.productWarranty != null &&
                          item.productWarranty!.trim().isNotEmpty) ...[
                        pw.SizedBox(height: 1),
                        pw.Text(
                          _cleanText('Warranty: ${item.productWarranty!.trim()}'),
                          style: const pw.TextStyle(
                            fontSize: 7,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ],
                      if (!isBoq &&
                          item.remark != null &&
                          item.remark!.trim().isNotEmpty) ...[
                        pw.SizedBox(height: 1),
                        pw.Text(
                          _cleanText(item.remark!),
                          style: pw.TextStyle(
                            fontSize: 7,
                            fontStyle: pw.FontStyle.italic,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }

              return pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: pw.Text(
                  _cleanText(val),
                  style: const pw.TextStyle(fontSize: 7.5),
                  textAlign: alignRight
                      ? pw.TextAlign.right
                      : ((colIdx == 0 || colIdx == 2 || colIdx == 4)
                          ? pw.TextAlign.center
                          : pw.TextAlign.left),
                ),
              );
            }).toList(),
          );
        }),
        // Appended Supplementary items rows beneath line items
        if (supplementaryItems != null && supplementaryItems.isNotEmpty)
          ...supplementaryItems.asMap().entries.map((suppEntry) {
            final suppIdx = suppEntry.key;
            final supp = suppEntry.value;
            final isIncluded = supp.type.toLowerCase() == 'included';
            final rowNumber = (items.length + suppIdx + 1).toString();
            final suppTaxable = supp.qty * supp.rate;
            final suppAmountIncludingTax =
                suppTaxable * (1 + supp.gstPercent / 100);

            if (variant == 'commercial') {
              return pw.TableRow(
                decoration: pw.BoxDecoration(
                  color: (items.length + suppIdx).isEven
                      ? PdfColors.grey50
                      : PdfColors.white,
                ),
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(rowNumber,
                        style: const pw.TextStyle(fontSize: 7.5),
                        textAlign: pw.TextAlign.center),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      _cleanText(supp.type.trim().isEmpty
                          ? supp.name
                          : '${supp.name} - ${supp.type}'),
                      style: const pw.TextStyle(fontSize: 7.5),
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text('-',
                        style: const pw.TextStyle(fontSize: 7.5),
                        textAlign: pw.TextAlign.center),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      isIncluded ? '-' : '${supp.qty.toInt()}',
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      isIncluded ? '-' : 'NOS',
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      isIncluded ? '-' : _currencyFormat.format(supp.rate),
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text('-',
                        style: const pw.TextStyle(fontSize: 7.5),
                        textAlign: pw.TextAlign.right),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      isIncluded
                          ? '-'
                          : '${supp.gstPercent.toStringAsFixed(0)}%',
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      isIncluded
                          ? 'Included'
                          : _currencyFormat.format(suppAmountIncludingTax),
                      style: pw.TextStyle(
                        fontSize: 7.5,
                        fontWeight: isIncluded
                            ? pw.FontWeight.bold
                            : pw.FontWeight.normal,
                        color: isIncluded
                            ? const PdfColor.fromInt(0xFF047857)
                            : PdfColors.black,
                      ),
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                ],
              );
            } else {
              return pw.TableRow(
                decoration: pw.BoxDecoration(
                  color: (items.length + suppIdx).isEven
                      ? PdfColors.grey50
                      : PdfColors.white,
                ),
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(rowNumber,
                        style: const pw.TextStyle(fontSize: 7.5),
                        textAlign: pw.TextAlign.center),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      _cleanText(supp.type.trim().isEmpty
                          ? supp.name
                          : '${supp.name} - ${supp.type}'),
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text(
                      supp.qty == supp.qty.roundToDouble()
                          ? '${supp.qty.toInt()}.00'
                          : supp.qty.toStringAsFixed(2),
                      style: const pw.TextStyle(fontSize: 7.5),
                      textAlign: pw.TextAlign.right,
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4, vertical: 3),
                    child: pw.Text('NOS',
                        style: const pw.TextStyle(fontSize: 7.5),
                        textAlign: pw.TextAlign.center),
                  ),
                ],
              );
            }
          }),
        // Total row at bottom
        if (variant == 'commercial')
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.white),
            children: [
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text('Total',
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text(_currencyFormat.format(totalQty),
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text(_currencyFormat.format(totalAmount),
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
            ],
          )
        else if (variant == 'technical' || variant == 'challan')
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.white),
            children: [
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text('Total',
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text(
                    totalQty == totalQty.roundToDouble()
                        ? '${totalQty.toInt()}.00'
                        : _currencyFormat.format(totalQty),
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
            ],
          )
        else
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.white),
            children: [
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text('Total',
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
                child: pw.Text(_currencyFormat.format(totalQty),
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4, vertical: 3.5),
                  child: pw.Text('')),
            ],
          )
      ],
    );
  }

  static pw.Widget _buildTaxMatrixTable(
    SalesOrder so, {
    Quotation? quotation,
    List<TaxTierSummary>? precalculatedTiers,
  }) {
    final taxTiers = precalculatedTiers ??
        () {
          final isInterstate =
              !(so.placeOfSupply?.trim().toLowerCase() == 'maharashtra' ||
                  so.placeOfSupply?.trim().toLowerCase() == '27' ||
                  so.placeOfSupply?.trim().toLowerCase() == 'mh' ||
                  so.cgstAmount > 0);
          return _calculateTaxTiers(
            lineItems: so.lineItems,
            supplementaryItems: quotation?.supplementaryTerms,
            isInterstate: isInterstate,
            defaultRate: so.cgstRate + so.sgstRate,
          );
        }();
    final totalTaxable = taxTiers.fold<double>(0, (s, t) => s + t.taxableValue);
    final totalCgst = taxTiers.fold<double>(0, (s, t) => s + t.cgstAmount);
    final totalSgst = taxTiers.fold<double>(0, (s, t) => s + t.sgstAmount);
    final totalIgst = taxTiers.fold<double>(0, (s, t) => s + t.igstAmount);
    final totalTax = taxTiers.fold<double>(0, (s, t) => s + t.totalTax);

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: {
        0: const pw.FixedColumnWidth(40),
        1: const pw.FixedColumnWidth(65),
        2: const pw.FixedColumnWidth(60),
        3: const pw.FixedColumnWidth(60),
        4: const pw.FixedColumnWidth(60),
        5: const pw.FixedColumnWidth(60),
      },
      children: [
        // Header
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            'Tax Rate',
            'Taxable Value',
            'CGST Amount',
            'SGST Amount',
            'IGST Amount',
            'Total Tax'
          ].map((h) {
            return pw.Padding(
              padding: const pw.EdgeInsets.all(4),
              child: pw.Text(h,
                  style: pw.TextStyle(
                      fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                  textAlign: pw.TextAlign.center),
            );
          }).toList(),
        ),
        // Rows
        ...taxTiers.map((tier) {
          return pw.TableRow(
            children: [
              'TAX @ ${tier.rateStr}%',
              _currencyFormat.format(tier.taxableValue),
              _currencyFormat.format(tier.cgstAmount),
              _currencyFormat.format(tier.sgstAmount),
              _currencyFormat.format(tier.igstAmount),
              _currencyFormat.format(tier.totalTax),
            ].asMap().entries.map((e) {
              return pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(e.value,
                    style: const pw.TextStyle(fontSize: 7.5),
                    textAlign:
                        e.key == 0 ? pw.TextAlign.center : pw.TextAlign.right),
              );
            }).toList(),
          );
        }),
        if (taxTiers.length > 1)
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey100),
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text('Total',
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(_currencyFormat.format(totalTaxable),
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(_currencyFormat.format(totalCgst),
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(_currencyFormat.format(totalSgst),
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(_currencyFormat.format(totalIgst),
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text(_currencyFormat.format(totalTax),
                    style: pw.TextStyle(
                        fontSize: 7.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.right),
              ),
            ],
          ),
      ],
    );
  }

  static String numberToIndianWords(double number) {
    if (number == 0) return 'INR Zero Only';
    if (number < 0) return 'Minus ${numberToIndianWords(-number)}';

    int whole = number.floor();
    int paise = ((number - whole) * 100).round();

    String result = _convertWholeNumber(whole);

    if (paise > 0) {
      result += ' and ${_convertWholeNumber(paise)} Paise';
    }

    return 'INR ${result.trim()} Only';
  }

  static String _convertWholeNumber(int number) {
    if (number == 0) return '';

    final units = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen'
    ];

    final tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety'
    ];

    if (number < 20) {
      return units[number];
    }

    if (number < 100) {
      return tens[number ~/ 10] +
          (number % 10 != 0 ? ' ${units[number % 10]}' : '');
    }

    if (number < 1000) {
      return '${units[number ~/ 100]} Hundred${number % 100 != 0 ? ' ${_convertWholeNumber(number % 100)}' : ''}';
    }

    if (number < 100000) {
      return '${_convertWholeNumber(number ~/ 1000)} Thousand${number % 1000 != 0 ? ' ${_convertWholeNumber(number % 1000)}' : ''}';
    }

    if (number < 10000000) {
      return '${_convertWholeNumber(number ~/ 100000)} Lac${number % 100000 != 0 ? ' ${_convertWholeNumber(number % 100000)}' : ''}';
    }

    return '${_convertWholeNumber(number ~/ 10000000)} Crore${number % 10000000 != 0 ? ' ${_convertWholeNumber(number % 10000000)}' : ''}';
  }

  static Future<Uint8List> generateAmcContractPdf({
    required AmcContract contract,
    required Map<String, dynamic> templateConfig,
  }) async {
    final resolvedConfig = await resolveTemplateConfig(templateConfig);
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);
    final generatedByName = await resolveCurrentUserName();

    final pdf = pw.Document();

    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ?? '';
    final companyPhone = resolvedConfig['company_phone'] as String? ?? '';
    final companyEmail = resolvedConfig['company_email'] as String? ?? '';
    final companyGst = resolvedConfig['company_gst'] as String? ?? '';
    final footerText = resolvedConfig['footer_text'] as String? ??
        'Thank you for your business.';
    final termsDefault = resolvedConfig['terms_default'] as String? ?? '';

    final customer = contract.customer;
    final product = contract.product;
    if (customer == null) {
      throw Exception('Customer data is missing in contract');
    }
    if (product == null) {
      throw Exception('Product data is missing in contract');
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => _buildHeader(
          companyName: companyName,
          companyAddress: companyAddress,
          companyPhone: companyPhone,
          companyEmail: companyEmail,
          companyGst: companyGst,
          docTitle: 'ANNUAL MAINTENANCE CONTRACT',
          docNumber: contract.amcNumber,
          docDate: contract.createdAt,
          status: contract.status.displayName,
          logoImage: logoImage,
        ),
        footer: (context) => _buildFooter(
            footerText, context.pageNumber, context.pagesCount,
            generatedBy: generatedByName),
        build: (context) => [
          _buildBillTo(customer),
          pw.SizedBox(height: 20),
          _buildSectionTitle('Contract Specifications'),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            children: [
              _buildTableRow('Product Covered', product.name),
              _buildTableRow('Contract Number', contract.amcNumber),
              _buildTableRow(
                  'Start Date',
                  contract.startDate != null
                      ? DateFormat('dd MMM yyyy').format(contract.startDate!)
                      : '-'),
              _buildTableRow(
                  'End Date',
                  contract.endDate != null
                      ? DateFormat('dd MMM yyyy').format(contract.endDate!)
                      : '-'),
              _buildTableRow('No. of Visits Included',
                  '${contract.numberOfVisitsIncluded ?? 0} Visits'),
              _buildTableRow(
                  'Contract Value',
                  contract.contractAmount != null
                      ? 'Rs. ${_currencyFormat.format(contract.contractAmount)}'
                      : 'Rs. 0.00'),
            ],
          ),
          pw.SizedBox(height: 20),
          if (contract.serviceVisits != null &&
              contract.serviceVisits!.isNotEmpty) ...[
            _buildSectionTitle('Scheduled Maintenance Visits'),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              columnWidths: {
                0: const pw.FixedColumnWidth(80),
                1: const pw.FlexColumnWidth(),
                2: const pw.FixedColumnWidth(100),
              },
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('Visit No.',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 10)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('Scheduled Date',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 10)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('Status',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 10)),
                    ),
                  ],
                ),
                ...contract.serviceVisits!.map((visit) => pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text('#${visit.visitNumber}',
                              style: const pw.TextStyle(fontSize: 10)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(
                              DateFormat('dd MMM yyyy')
                                  .format(visit.scheduledDate),
                              style: const pw.TextStyle(fontSize: 10)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(visit.status.displayName,
                              style: pw.TextStyle(
                                  fontSize: 10,
                                  color: visit.status.name == 'completed'
                                      ? PdfColors.green800
                                      : PdfColors.grey800)),
                        ),
                      ],
                    )),
              ],
            ),
            pw.SizedBox(height: 20),
          ],
          _buildSectionTitle('Terms & Conditions'),
          pw.SizedBox(height: 8),
          pw.Text(
            _cleanText(contract.termsText ?? termsDefault),
            style: pw.TextStyle(
                fontSize: 9, color: PdfColors.grey700, lineSpacing: 4),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.TableRow _buildTableRow(String key, String value) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(key,
              style:
                  pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
        ),
      ],
    );
  }

  // ─── SINGLE-PAGE AMC VISIT RECEIPT PDF ──────────────────────────────────────

  static Future<Uint8List> generateAmcVisitPdf({
    required ServiceVisit visit,
    required Customer customer,
    required Map<String, dynamic> templateConfig,
  }) async {
    final resolvedConfig = await resolveTemplateConfig(templateConfig);
    final generatedByName = await resolveCurrentUserName();
    final pdf = pw.Document();
    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 9292922992';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.black, width: 1),
          ),
          padding: const pw.EdgeInsets.all(16),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(companyName.toUpperCase(),
                          style: pw.TextStyle(
                              fontSize: 14, fontWeight: pw.FontWeight.bold)),
                      pw.Text(companyAddress,
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Phone: $companyPhone',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.black)),
                    child: pw.Text('SERVICE VISIT RECEIPT',
                        style: pw.TextStyle(
                            fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
              pw.Divider(color: PdfColors.black, height: 1),
              pw.SizedBox(height: 12),

              // Details
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Customer: ${customer.companyName}',
                          style: pw.TextStyle(
                              fontSize: 9, fontWeight: pw.FontWeight.bold)),
                      if (customer.contactPerson != null)
                        pw.Text('Contact: ${customer.contactPerson}',
                            style: const pw.TextStyle(fontSize: 8)),
                      if (customer.phone != null)
                        pw.Text('Phone: ${customer.phone}',
                            style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                          'Visit Date: ${DateFormat('dd/MM/yyyy').format(visit.visitDate)}',
                          style: const pw.TextStyle(fontSize: 9)),
                      if (visit.technicianName != null)
                        pw.Text('Technician: ${visit.technicianName}',
                            style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 16),

              // Spare Parts Table
              pw.Text('Spare Parts & Charges',
                  style: pw.TextStyle(
                      fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 6),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                children: [
                  pw.TableRow(
                    decoration:
                        const pw.BoxDecoration(color: PdfColors.grey200),
                    children: [
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text('Part / Service Description',
                              style: pw.TextStyle(
                                  fontSize: 8,
                                  fontWeight: pw.FontWeight.bold))),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text('Qty',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text('Unit Rate (INR)',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold),
                              textAlign: pw.TextAlign.right)),
                      pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text('Total (INR)',
                              style: pw.TextStyle(
                                  fontSize: 8, fontWeight: pw.FontWeight.bold),
                              textAlign: pw.TextAlign.right)),
                    ],
                  ),
                  ...visit.items.map((item) => pw.TableRow(
                        children: [
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Text(item.partName,
                                  style: const pw.TextStyle(fontSize: 8))),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Text(item.qty.toInt().toString(),
                                  style: const pw.TextStyle(fontSize: 8),
                                  textAlign: pw.TextAlign.right)),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Text(
                                  _currencyFormat.format(item.unitPrice),
                                  style: const pw.TextStyle(fontSize: 8),
                                  textAlign: pw.TextAlign.right)),
                          pw.Padding(
                              padding: const pw.EdgeInsets.all(4),
                              child: pw.Text(_currencyFormat.format(item.total),
                                  style: const pw.TextStyle(fontSize: 8),
                                  textAlign: pw.TextAlign.right)),
                        ],
                      )),
                  if (visit.laborCharge > 0)
                    pw.TableRow(
                      children: [
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text('Labor & Service Charges',
                                style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold))),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text('1',
                                style: const pw.TextStyle(fontSize: 8),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                _currencyFormat.format(visit.laborCharge),
                                style: const pw.TextStyle(fontSize: 8),
                                textAlign: pw.TextAlign.right)),
                        pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                                _currencyFormat.format(visit.laborCharge),
                                style: const pw.TextStyle(fontSize: 8),
                                textAlign: pw.TextAlign.right)),
                      ],
                    ),
                ],
              ),
              pw.SizedBox(height: 12),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.Text('Grand Total: ',
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Rs. ${_currencyFormat.format(visit.totalCost)}',
                      style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900)),
                ],
              ),
              pw.SizedBox(height: 16),
              if (visit.serviceNotes != null &&
                  visit.serviceNotes!.isNotEmpty) ...[
                pw.Text('Service Visit Remarks:',
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold)),
                pw.Text(visit.serviceNotes!,
                    style: const pw.TextStyle(fontSize: 8)),
                pw.SizedBox(height: 20),
              ],
              pw.Spacer(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    children: [
                      pw.Container(
                          width: 100, height: 0.5, color: PdfColors.black),
                      pw.SizedBox(height: 2),
                      pw.Text("Customer Signature",
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Container(
                          width: 100, height: 0.5, color: PdfColors.black),
                      pw.SizedBox(height: 2),
                      pw.Text('Technician Signature',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text('Generated by: ${_cleanText(generatedByName)}',
                    style: const pw.TextStyle(
                        fontSize: 7.5, color: PdfColors.grey700)),
              ),
            ],
          ),
        ),
      ),
    );

    return pdf.save();
  }

  // ─── WARRANTY CARD PDF GENERATOR ───────────────────────────────────────────

  static Future<Uint8List> generateWarrantyCardPdf({
    required WarrantyCard card,
    required Map<String, dynamic> templateConfig,
  }) async {
    final resolvedConfig = await resolveTemplateConfig(templateConfig);
    final generatedByName = await resolveCurrentUserName();

    final pdf = pw.Document();
    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';

    final wNum = card.warrantyNumber ?? card.invoiceNumber ?? '#WRN/26-27/0001';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.blue900, width: 2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          padding: const pw.EdgeInsets.all(24),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(companyName.toUpperCase(),
                  style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900)),
              pw.SizedBox(height: 4),
              pw.Text(companyAddress,
                  style: const pw.TextStyle(fontSize: 9),
                  textAlign: pw.TextAlign.center),
              pw.SizedBox(height: 12),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: pw.BoxDecoration(
                    color: PdfColors.amber100,
                    borderRadius:
                        const pw.BorderRadius.all(pw.Radius.circular(4))),
                child: pw.Text('OFFICIAL WARRANTY CERTIFICATE',
                    style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.amber900)),
              ),
              pw.SizedBox(height: 24),

              // Info Table
              pw.Table(
                border:
                    pw.TableBorder.all(color: PdfColors.grey400, width: 0.8),
                children: [
                  _buildTableRow('Warranty Number', wNum),
                  _buildTableRow(
                      'Customer Name', card.customerName ?? 'Valued Customer'),
                  _buildTableRow('Contact Number', card.customerPhone ?? 'N/A'),
                  _buildTableRow('Email Address', card.customerEmail ?? 'N/A'),
                  _buildTableRow(
                      'Activation Status',
                      card.isActivated
                          ? 'ACTIVATED & VERIFIED'
                          : 'PENDING ACTIVATION'),
                ],
              ),
              pw.SizedBox(height: 14),

              // Covered Products & Individual Warranties Table
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                  'COVERED PRODUCTS & EQUIPMENT WARRANTIES',
                  style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Table(
                border:
                    pw.TableBorder.all(color: PdfColors.grey400, width: 0.8),
                children: [
                  pw.TableRow(
                    decoration:
                        const pw.BoxDecoration(color: PdfColors.grey200),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Product / Equipment Name',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Warranty Period',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Start Date',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text('Expiry Date',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
                      ),
                    ],
                  ),
                  ...card.productWarranties.map((p) {
                    final startStr = p.startDate != null
                        ? DateFormat('dd MMM yyyy').format(p.startDate!)
                        : (card.startDate != null
                            ? DateFormat('dd MMM yyyy').format(card.startDate!)
                            : 'N/A');
                    final endStr = p.endDate != null
                        ? DateFormat('dd MMM yyyy').format(p.endDate!)
                        : (card.endDate != null
                            ? DateFormat('dd MMM yyyy').format(card.endDate!)
                            : 'N/A');
                    final periodStr = p.warrantyYears > 0
                        ? '${p.warrantyYears} Year(s) (${p.warrantyMonths} Mos)'
                        : '${p.warrantyMonths} Month(s)';

                    return pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(p.productName,
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold, fontSize: 8)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(periodStr,
                              style: const pw.TextStyle(fontSize: 8)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(startStr,
                              style: const pw.TextStyle(fontSize: 8)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Text(endStr,
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 8,
                                  color: PdfColors.blue800)),
                        ),
                      ],
                    );
                  }).toList(),
                ],
              ),
              pw.SizedBox(height: 16),

              // QR Code and Terms
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: wNum,
                        width: 70,
                        height: 70,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text('Scan to Verify Warranty',
                          style: const pw.TextStyle(
                              fontSize: 8, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Expanded(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 20),
                      child: pw.Text(
                        'Terms: This warranty certificate guarantees product coverage according to standard terms. Please present this certificate with QR code for official service requests.',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700),
                        textAlign: pw.TextAlign.left,
                      ),
                    ),
                  ),
                ],
              ),
              pw.Spacer(),

              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Ref: $wNum',
                          style: pw.TextStyle(
                              fontSize: 9, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 2),
                      pw.Text('Generated by: ${_cleanText(generatedByName)}',
                          style: const pw.TextStyle(
                              fontSize: 7.5, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Container(
                          width: 120, height: 0.5, color: PdfColors.black),
                      pw.SizedBox(height: 2),
                      pw.Text('Authorized Signature',
                          style: pw.TextStyle(
                              fontSize: 8, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateActivityReportPdf({
    required BuildContext context,
    required ActivityReportData data,
    required String userName,
    required String dateRangeType,
    DateTime? customStartDate,
    DateTime? customEndDate,
    Set<String>? selectedSections,
  }) async {
    final pdf = pw.Document();
    final generatedByName = await resolveCurrentUserName();

    final resolvedConfig = await resolveTemplateConfig(null);
    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 9292922992';
    final companyEmail = resolvedConfig['company_email'] as String? ??
        'insiyasolarindustry@gmail.com';
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);

    final incDailyTasks =
        selectedSections == null || selectedSections.contains('daily_tasks');
    final incProspects =
        selectedSections == null || selectedSections.contains('prospects');
    final incLeads =
        selectedSections == null || selectedSections.contains('leads');
    final incComms =
        selectedSections == null || selectedSections.contains('comms');
    final incDeals =
        selectedSections == null || selectedSections.contains('deals');
    final incCustomers =
        selectedSections == null || selectedSections.contains('customers');
    final incComplaints =
        selectedSections == null || selectedSections.contains('complaints');
    final incSteps =
        selectedSections == null || selectedSections.contains('steps');
    final incConversions =
        selectedSections == null || selectedSections.contains('conversions');

    String dateStr = dateRangeType.toUpperCase();
    if (dateRangeType == 'custom' &&
        customStartDate != null &&
        customEndDate != null) {
      dateStr =
          '${DateFormat('dd MMM yyyy').format(customStartDate)} to ${DateFormat('dd MMM yyyy').format(customEndDate)}';
    }

    final pw.ThemeData pdfTheme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );

    pw.Widget buildHeader() {
      return pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(_cleanText(companyName),
                    style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900)),
                pw.SizedBox(height: 3),
                pw.Text(_cleanText(companyAddress),
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
                pw.SizedBox(height: 2),
                pw.Text(
                    'Phone: ${_cleanText(companyPhone)} | Email: ${_cleanText(companyEmail)}',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ),
          if (logoImage != null)
            pw.Container(
              height: 48,
              width: 100,
              alignment: pw.Alignment.topRight,
              child: pw.Image(logoImage, fit: pw.BoxFit.contain),
            ),
        ],
      );
    }

    pw.Widget buildSectionHeader(String title,
        [PdfColor headerColor = PdfColors.blue900]) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: pw.BoxDecoration(
          color: PdfColors.blue50,
          border: pw.Border(left: pw.BorderSide(color: headerColor, width: 4)),
        ),
        child: pw.Text(title,
            style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: headerColor)),
      );
    }

    pw.Widget buildStatBox(String label, String value, PdfColor color) {
      return pw.Column(
        children: [
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 14, fontWeight: pw.FontWeight.bold, color: color)),
          pw.SizedBox(height: 2),
          pw.Text(label,
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        ],
      );
    }

    pdf.addPage(
      pw.MultiPage(
        theme: pdfTheme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) {
          if (context.pageNumber == 1) return pw.SizedBox();
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(_cleanText(companyName),
                    style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900)),
                pw.Text('USER ACTIVITY REPORT | ${_cleanText(userName)}',
                    style: const pw.TextStyle(
                        fontSize: 8, color: PdfColors.grey700)),
              ],
            ),
          );
        },
        footer: (context) => pw.Column(
          children: [
            pw.Divider(color: PdfColors.grey400),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                    'Generated on ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
                    style: const pw.TextStyle(
                        fontSize: 8, color: PdfColors.grey600)),
                pw.Text('Generated by: ${_cleanText(generatedByName)}',
                    style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey700)),
                pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
                    style: const pw.TextStyle(
                        fontSize: 8, color: PdfColors.grey600)),
              ],
            ),
          ],
        ),
        build: (context) {
          final summaryStats = <pw.Widget>[
            if (incDailyTasks)
              buildStatBox('Tasks', data.dailyTasks.length.toString(),
                  PdfColors.indigo900),
            if (incProspects)
              buildStatBox('Prospects', data.prospects.length.toString(),
                  PdfColors.indigo800),
            if (incLeads)
              buildStatBox(
                  'Leads', data.leads.length.toString(), PdfColors.cyan900),
            if (incComms)
              buildStatBox('Comms', data.communications.length.toString(),
                  PdfColors.purple900),
            if (incDeals)
              buildStatBox(
                  'Deals', data.pipelines.length.toString(), PdfColors.teal900),
            if (incCustomers)
              buildStatBox('Customers', data.customers.length.toString(),
                  PdfColors.blue900),
            if (incComplaints)
              buildStatBox('Complaints', data.complaints.length.toString(),
                  PdfColors.orange900),
          ];

          final hasAnyVisibleActivity =
              (incDailyTasks && data.dailyTasks.isNotEmpty) ||
                  (incCustomers && data.customers.isNotEmpty) ||
                  (incDeals && data.pipelines.isNotEmpty) ||
                  (incSteps && data.stepAuditLogs.isNotEmpty) ||
                  (incComms && data.communications.isNotEmpty) ||
                  (incLeads && data.leads.isNotEmpty) ||
                  (incProspects && data.prospects.isNotEmpty) ||
                  (incConversions && data.conversions.isNotEmpty) ||
                  (incComplaints && data.complaints.isNotEmpty);

          return [
            // Company Header & Report Title directly in body flow (not clipped at top margin)
            buildHeader(),
            pw.SizedBox(height: 10),
            pw.Divider(color: PdfColors.grey400, thickness: 0.8),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text('USER ACTIVITY REPORT',
                      style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                          letterSpacing: 1.2)),
                  pw.SizedBox(height: 3),
                  pw.Text('Generated for: ${_cleanText(userName)}',
                      style: pw.TextStyle(
                          fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Period: $dateStr',
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700)),
                ],
              ),
            ),
            pw.SizedBox(height: 14),

            // Activity Overview Summary Box
            if (summaryStats.isNotEmpty)
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey50,
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(6)),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: summaryStats,
                ),
              ),
            pw.SizedBox(height: 6),
            if (incDailyTasks && data.dailyTasks.isNotEmpty) ...[
              buildSectionHeader(
                  'DAILY TASKS COMPLETED (${data.dailyTasks.length})',
                  PdfColors.indigo900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 9.5),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.indigo900),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellPadding: const pw.EdgeInsets.all(5),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                columnWidths: {
                  0: const pw.FixedColumnWidth(26),
                  1: const pw.FlexColumnWidth(2),
                  2: const pw.FlexColumnWidth(3.5),
                  3: const pw.FixedColumnWidth(65),
                },
                headers: [
                  'Sr. No.',
                  'Customer / Prospect',
                  'Task Description',
                  'Time'
                ],
                data: data.dailyTasks.asMap().entries.map((entry) {
                  final t = entry.value;
                  final completedAt = t['completed_at'] != null
                      ? (DateTime.tryParse(t['completed_at'].toString())
                          ?.toLocal())
                      : null;
                  final timeStr = completedAt != null
                      ? DateFormat('hh:mm a').format(completedAt)
                      : '-';
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(t['customer_name']?.toString() ?? '-'),
                    _cleanText(t['task_description']?.toString() ?? '-'),
                    timeStr,
                  ];
                }).toList(),
              ),
              pw.SizedBox(height: 10),
            ],
            if (incCustomers && data.customers.isNotEmpty) ...[
              buildSectionHeader('CUSTOMERS ADDED (${data.customers.length})',
                  PdfColors.blue900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.blue900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: ['Sr. No.', 'ID', 'Name', 'Phone', 'Created At'],
                data: data.customers
                    .asMap()
                    .entries
                    .map((entry) => [
                          (entry.key + 1).toString(),
                          (entry.value['id']?.toString() ?? '').length > 8
                              ? '${(entry.value['id']?.toString() ?? '').substring(0, 8)}...'
                              : (entry.value['id']?.toString() ?? ''),
                          _cleanText(
                              entry.value['customer_name']?.toString() ?? '-'),
                          _cleanText(entry.value['phone']?.toString() ?? '-'),
                          entry.value['created_at'] != null
                              ? DateFormat('dd MMM yyyy, HH:mm').format(
                                  DateTime.tryParse(
                                          entry.value['created_at']) ??
                                      DateTime.now())
                              : '-',
                        ])
                    .toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incDeals && data.pipelines.isNotEmpty) ...[
              buildSectionHeader('DEALS CREATED (${data.pipelines.length})',
                  PdfColors.teal900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.teal900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Deal ID',
                  'Customer',
                  'Product',
                  'Status'
                ],
                data: data.pipelines
                    .asMap()
                    .entries
                    .map((entry) => [
                          (entry.key + 1).toString(),
                          (entry.value['id']?.toString() ?? '').length > 8
                              ? '${(entry.value['id']?.toString() ?? '').substring(0, 8)}...'
                              : (entry.value['id']?.toString() ?? ''),
                          _cleanText(entry.value['customers'] != null
                              ? entry.value['customers']['customer_name']
                              : '-'),
                          _cleanText(entry.value['products'] != null
                              ? entry.value['products']['name']
                              : '-'),
                          entry.value['status']?.toString().toUpperCase() ??
                              '-',
                        ])
                    .toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incSteps && data.stepAuditLogs.isNotEmpty) ...[
              buildSectionHeader(
                  'DEAL STEPS FINISHED (${data.stepAuditLogs.length})',
                  PdfColors.indigo900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.indigo900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Deal / Customer',
                  'Step',
                  'Action',
                  'Time'
                ],
                data: data.stepAuditLogs.asMap().entries.map((entry) {
                  final s = entry.value;
                  final pipeline =
                      s['sales_pipelines'] as Map<String, dynamic>?;
                  final cust = pipeline?['customers'] as Map<String, dynamic>?;
                  final prod = pipeline?['products'] as Map<String, dynamic>?;
                  final cName = cust?['customer_name'] ?? '';
                  final pName = prod?['name'] ?? '';
                  final dealStr =
                      [cName, pName].where((e) => e.isNotEmpty).join(' - ');
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(dealStr.isNotEmpty
                        ? dealStr
                        : (s['pipeline_id']?.toString().substring(0, 8) ??
                            '-')),
                    s['step_name']?.toString().toUpperCase() ?? '-',
                    s['action']?.toString() ?? '-',
                    s['performed_at'] != null
                        ? DateFormat('dd MMM, HH:mm').format(
                            DateTime.tryParse(s['performed_at']) ??
                                DateTime.now())
                        : '-',
                  ];
                }).toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incComms && data.communications.isNotEmpty) ...[
              buildSectionHeader(
                  'LEAD COMMUNICATIONS (${data.communications.length})',
                  PdfColors.purple900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.purple900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Lead / Prospect',
                  'Type',
                  'Summary',
                  'Time'
                ],
                data: data.communications.asMap().entries.map((entry) {
                  final comm = entry.value;
                  final lead = comm['crm_leads'] as Map<String, dynamic>?;
                  final leadName = lead?['prospect_name'] ?? '-';
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(leadName),
                    comm['type']?.toString() ?? '-',
                    _cleanText(comm['summary']?.toString() ?? '-'),
                    comm['created_at'] != null
                        ? DateFormat('dd MMM, HH:mm').format(
                            DateTime.tryParse(comm['created_at']) ??
                                DateTime.now())
                        : '-',
                  ];
                }).toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incLeads && data.leads.isNotEmpty) ...[
              buildSectionHeader(
                  'LEADS ADDED (${data.leads.length})', PdfColors.cyan900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.cyan900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Prospect',
                  'Product',
                  'Est. Value',
                  'Status'
                ],
                data: data.leads.asMap().entries.map((entry) {
                  final l = entry.value;
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(l['prospect_name']?.toString() ?? '-'),
                    _cleanText(l['product_name']?.toString() ?? '-'),
                    'Rs. ${l['estimated_value'] ?? 0}',
                    l['status']?.toString() ?? 'New',
                  ];
                }).toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incProspects && data.prospects.isNotEmpty) ...[
              buildSectionHeader('PROSPECTS ADDED (${data.prospects.length})',
                  PdfColors.indigo800),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.indigo800),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Prospect Name',
                  'Phone',
                  'Company',
                  'Source',
                  'Converted',
                  'Date'
                ],
                data: data.prospects.asMap().entries.map((entry) {
                  final pr = entry.value;
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(pr['name']?.toString() ?? '-'),
                    _cleanText(pr['phone']?.toString() ?? '-'),
                    _cleanText(pr['company']?.toString() ?? '-'),
                    pr['source']?.toString() ?? 'Manual',
                    pr['converted_to_lead_id'] != null ? 'Yes (Lead)' : 'No',
                    pr['created_at'] != null
                        ? DateFormat('dd MMM, HH:mm').format(
                            DateTime.tryParse(pr['created_at']) ??
                                DateTime.now())
                        : '-',
                  ];
                }).toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incConversions && data.conversions.isNotEmpty) ...[
              buildSectionHeader('CONVERSIONS (${data.conversions.length})',
                  PdfColors.green900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.green900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                columnWidths: {
                  0: const pw.FixedColumnWidth(26),
                  1: const pw.FixedColumnWidth(80),
                  2: const pw.FixedColumnWidth(115),
                  3: const pw.FlexColumnWidth(2.5),
                  4: const pw.FixedColumnWidth(65),
                },
                headers: ['Sr. No.', 'Type', 'Name', 'Details', 'Time'],
                data: data.conversions.asMap().entries.map((entry) {
                  final conv = entry.value;
                  return [
                    (entry.key + 1).toString(),
                    _cleanText(conv['type']?.toString() ?? '-'),
                    _cleanText(conv['name']?.toString() ?? '-'),
                    _cleanText(conv['details']?.toString() ?? '-'),
                    conv['time'] != null
                        ? DateFormat('dd MMM, HH:mm').format(
                            DateTime.tryParse(conv['time']) ?? DateTime.now())
                        : '-',
                  ];
                }).toList(),
              ),
            ],

            pw.SizedBox(height: 10),
            if (incComplaints && data.complaints.isNotEmpty) ...[
              buildSectionHeader(
                  'COMPLAINTS LOGGED/HANDLED (${data.complaints.length})',
                  PdfColors.orange900),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                    fontSize: 10),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.orange900),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding: const pw.EdgeInsets.all(6),
                border: pw.TableBorder.all(color: PdfColors.grey300),
                headers: [
                  'Sr. No.',
                  'Ticket ID',
                  'Title',
                  'Customer',
                  'Status'
                ],
                data: data.complaints.asMap().entries.map((entry) {
                  final c = entry.value;
                  return [
                    (entry.key + 1).toString(),
                    c['ticket_number'] ??
                        (c['id'] != null && c['id'].toString().length > 8
                            ? '${c['id'].toString().substring(0, 8)}...'
                            : '-'),
                    c['title']?.toString() ?? '-',
                    c['customer_name']?.toString() ?? '-',
                    c['status']?.toString().toUpperCase() ?? '-',
                  ];
                }).toList(),
              ),
            ],

            if (!hasAnyVisibleActivity)
              pw.Text(
                  'No activities recorded for the selected sections during this period.',
                  style: pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey600,
                      fontStyle: pw.FontStyle.italic)),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateAllUsersActivityReportPdf({
    required BuildContext context,
    required List<Map<String, dynamic>> userEntries,
    required String dateRangeType,
    DateTime? customStartDate,
    DateTime? customEndDate,
    Set<String>? selectedSections,
  }) async {
    final pdf = pw.Document();
    final generatedByName = await resolveCurrentUserName();

    final resolvedConfig = await resolveTemplateConfig(null);
    final companyName =
        resolvedConfig['company_name'] as String? ?? 'INSIYA SOLAR INDUSTRY';
    final companyAddress = resolvedConfig['company_address'] as String? ??
        'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';
    final companyPhone =
        resolvedConfig['company_phone'] as String? ?? '+91 9292922992';
    final companyEmail = resolvedConfig['company_email'] as String? ??
        'insiyasolarindustry@gmail.com';
    final logoUrl = resolvedConfig['logo_url'] as String?;
    final logoImage = await _fetchLogo(logoUrl);

    final incDailyTasks =
        selectedSections == null || selectedSections.contains('daily_tasks');
    final incProspects =
        selectedSections == null || selectedSections.contains('prospects');
    final incLeads =
        selectedSections == null || selectedSections.contains('leads');
    final incComms =
        selectedSections == null || selectedSections.contains('comms');
    final incDeals =
        selectedSections == null || selectedSections.contains('deals');
    final incCustomers =
        selectedSections == null || selectedSections.contains('customers');
    final incComplaints =
        selectedSections == null || selectedSections.contains('complaints');
    final incSteps =
        selectedSections == null || selectedSections.contains('steps');
    final incConversions =
        selectedSections == null || selectedSections.contains('conversions');

    String dateStr = dateRangeType.toUpperCase();
    if (dateRangeType == 'custom' &&
        customStartDate != null &&
        customEndDate != null) {
      dateStr =
          '${DateFormat('dd MMM yyyy').format(customStartDate)} to ${DateFormat('dd MMM yyyy').format(customEndDate)}';
    }

    final pw.ThemeData pdfTheme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );

    pw.Widget buildHeader() {
      return pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(_cleanText(companyName),
                    style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900)),
                pw.SizedBox(height: 3),
                pw.Text(_cleanText(companyAddress),
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
                pw.SizedBox(height: 2),
                pw.Text(
                    'Phone: ${_cleanText(companyPhone)} | Email: ${_cleanText(companyEmail)}',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ),
          if (logoImage != null)
            pw.Container(
              height: 45,
              child: pw.Image(logoImage, fit: pw.BoxFit.contain),
            ),
        ],
      );
    }

    pw.Widget buildSectionHeader(String title, PdfColor headerColor) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: pw.BoxDecoration(
          color: PdfColors.grey100,
          border: pw.Border(left: pw.BorderSide(color: headerColor, width: 4)),
        ),
        child: pw.Text(title,
            style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: headerColor)),
      );
    }

    pw.Widget buildStatBox(String label, String value, PdfColor color) {
      return pw.Column(
        children: [
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 12, fontWeight: pw.FontWeight.bold, color: color)),
          pw.SizedBox(height: 2),
          pw.Text(label,
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
        ],
      );
    }

    for (final entry in userEntries) {
      final String uName = entry['userName'] as String;
      final String uRole = entry['userRole'] as String? ?? '';
      final ActivityReportData uData = entry['data'] as ActivityReportData;

      pdf.addPage(
        pw.MultiPage(
          theme: pdfTheme,
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          header: (pageCtx) {
            if (pageCtx.pageNumber == 1) return pw.SizedBox();
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding: const pw.EdgeInsets.only(bottom: 4),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                    bottom:
                        pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(_cleanText(companyName),
                      style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900)),
                  pw.Text('USER ACTIVITY REPORT | ${_cleanText(uName)}',
                      style: const pw.TextStyle(
                          fontSize: 8, color: PdfColors.grey700)),
                ],
              ),
            );
          },
          footer: (pageCtx) => pw.Column(
            children: [
              pw.Divider(color: PdfColors.grey400),
              pw.SizedBox(height: 6),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                      'Generated on ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
                      style: const pw.TextStyle(
                          fontSize: 8, color: PdfColors.grey600)),
                  pw.Text('Generated by: ${_cleanText(generatedByName)}',
                      style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700)),
                  pw.Text('Page ${pageCtx.pageNumber} of ${pageCtx.pagesCount}',
                      style: const pw.TextStyle(
                          fontSize: 8, color: PdfColors.grey600)),
                ],
              ),
            ],
          ),
          build: (pageCtx) {
            final summaryStats = <pw.Widget>[
              if (incDailyTasks)
                buildStatBox('Tasks', uData.dailyTasks.length.toString(),
                    PdfColors.indigo900),
              if (incProspects)
                buildStatBox('Prospects', uData.prospects.length.toString(),
                    PdfColors.indigo800),
              if (incLeads)
                buildStatBox(
                    'Leads', uData.leads.length.toString(), PdfColors.cyan900),
              if (incComms)
                buildStatBox('Comms', uData.communications.length.toString(),
                    PdfColors.purple900),
              if (incDeals)
                buildStatBox('Deals', uData.pipelines.length.toString(),
                    PdfColors.teal900),
              if (incCustomers)
                buildStatBox('Customers', uData.customers.length.toString(),
                    PdfColors.blue900),
              if (incComplaints)
                buildStatBox('Complaints', uData.complaints.length.toString(),
                    PdfColors.orange900),
            ];

            final hasAnyVisibleActivity =
                (incDailyTasks && uData.dailyTasks.isNotEmpty) ||
                    (incCustomers && uData.customers.isNotEmpty) ||
                    (incDeals && uData.pipelines.isNotEmpty) ||
                    (incSteps && uData.stepAuditLogs.isNotEmpty) ||
                    (incComms && uData.communications.isNotEmpty) ||
                    (incLeads && uData.leads.isNotEmpty) ||
                    (incProspects && uData.prospects.isNotEmpty) ||
                    (incConversions && uData.conversions.isNotEmpty) ||
                    (incComplaints && uData.complaints.isNotEmpty);

            return [
              // Company Header & Title on first page flow
              buildHeader(),
              pw.SizedBox(height: 10),
              pw.Divider(color: PdfColors.grey400, thickness: 0.8),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text('USER ACTIVITY REPORT',
                        style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.black,
                            letterSpacing: 1.2)),
                    pw.SizedBox(height: 3),
                    pw.Text(
                        'Staff Member: ${_cleanText(uName)} ${uRole.isNotEmpty ? "($_cleanText(uRole))" : ""}',
                        style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue900)),
                    pw.Text('Period: $dateStr',
                        style: const pw.TextStyle(
                            fontSize: 9, color: PdfColors.grey700)),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),

              // Activity Overview Summary Box for this user
              if (summaryStats.isNotEmpty)
                pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey50,
                    borderRadius:
                        const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: summaryStats,
                  ),
                ),
              pw.SizedBox(height: 6),
              if (incDailyTasks && uData.dailyTasks.isNotEmpty) ...[
                buildSectionHeader(
                    'DAILY TASKS COMPLETED (${uData.dailyTasks.length})',
                    PdfColors.indigo900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.indigo900),
                  cellStyle: const pw.TextStyle(fontSize: 8.5),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  columnWidths: {
                    0: const pw.FixedColumnWidth(26),
                    1: const pw.FlexColumnWidth(2),
                    2: const pw.FlexColumnWidth(3.5),
                    3: const pw.FixedColumnWidth(65),
                  },
                  headers: [
                    'Sr. No.',
                    'Customer / Prospect',
                    'Task Description',
                    'Time'
                  ],
                  data: uData.dailyTasks.asMap().entries.map((entry) {
                    final t = entry.value;
                    final completedAt = t['completed_at'] != null
                        ? (DateTime.tryParse(t['completed_at'].toString())
                            ?.toLocal())
                        : null;
                    final timeStr = completedAt != null
                        ? DateFormat('hh:mm a').format(completedAt)
                        : '-';
                    return [
                      (entry.key + 1).toString(),
                      _cleanText(t['customer_name']?.toString() ?? '-'),
                      _cleanText(t['task_description']?.toString() ?? '-'),
                      timeStr,
                    ];
                  }).toList(),
                ),
                pw.SizedBox(height: 8),
              ],
              if (incCustomers && uData.customers.isNotEmpty) ...[
                buildSectionHeader(
                    'CUSTOMERS ADDED (${uData.customers.length})',
                    PdfColors.blue900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.blue900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: ['Sr. No.', 'ID', 'Name', 'Phone', 'Created At'],
                  data: uData.customers
                      .asMap()
                      .entries
                      .map((entry) => [
                            (entry.key + 1).toString(),
                            (entry.value['id']?.toString() ?? '').length > 8
                                ? '${(entry.value['id']?.toString() ?? '').substring(0, 8)}...'
                                : (entry.value['id']?.toString() ?? ''),
                            entry.value['customer_name']?.toString() ?? '-',
                            entry.value['phone']?.toString() ?? '-',
                            entry.value['created_at'] != null
                                ? DateFormat('dd MMM yyyy, HH:mm').format(
                                    DateTime.tryParse(
                                            entry.value['created_at']) ??
                                        DateTime.now())
                                : '-',
                          ])
                      .toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incDeals && uData.pipelines.isNotEmpty) ...[
                buildSectionHeader('DEALS CREATED (${uData.pipelines.length})',
                    PdfColors.teal900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.teal900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Deal ID',
                    'Customer',
                    'Product',
                    'Status'
                  ],
                  data: uData.pipelines
                      .asMap()
                      .entries
                      .map((entry) => [
                            (entry.key + 1).toString(),
                            (entry.value['id']?.toString() ?? '').length > 8
                                ? '${(entry.value['id']?.toString() ?? '').substring(0, 8)}...'
                                : (entry.value['id']?.toString() ?? ''),
                            entry.value['customers'] != null
                                ? entry.value['customers']['customer_name']
                                        ?.toString() ??
                                    '-'
                                : '-',
                            entry.value['products'] != null
                                ? entry.value['products']['name']?.toString() ??
                                    '-'
                                : '-',
                            entry.value['status']?.toString().toUpperCase() ??
                                '-',
                          ])
                      .toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incSteps && uData.stepAuditLogs.isNotEmpty) ...[
                buildSectionHeader(
                    'DEAL STEPS FINISHED (${uData.stepAuditLogs.length})',
                    PdfColors.indigo900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.indigo900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Deal / Customer',
                    'Step',
                    'Action',
                    'Time'
                  ],
                  data: uData.stepAuditLogs.asMap().entries.map((entry) {
                    final s = entry.value;
                    final pipeline =
                        s['sales_pipelines'] as Map<String, dynamic>?;
                    final cust =
                        pipeline?['customers'] as Map<String, dynamic>?;
                    final prod = pipeline?['products'] as Map<String, dynamic>?;
                    final cName = cust?['customer_name'] ?? '';
                    final pName = prod?['name'] ?? '';
                    final dealStr =
                        [cName, pName].where((e) => e.isNotEmpty).join(' - ');
                    return [
                      (entry.key + 1).toString(),
                      dealStr.isNotEmpty
                          ? dealStr
                          : (s['pipeline_id']?.toString().substring(0, 8) ??
                              '-'),
                      s['step_name']?.toString().toUpperCase() ?? '-',
                      s['action']?.toString() ?? '-',
                      s['performed_at'] != null
                          ? DateFormat('dd MMM, HH:mm').format(
                              DateTime.tryParse(s['performed_at']) ??
                                  DateTime.now())
                          : '-',
                    ];
                  }).toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incComms && uData.communications.isNotEmpty) ...[
                buildSectionHeader(
                    'LEAD COMMUNICATIONS (${uData.communications.length})',
                    PdfColors.purple900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.purple900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Lead / Prospect',
                    'Type',
                    'Summary',
                    'Time'
                  ],
                  data: uData.communications.asMap().entries.map((entry) {
                    final comm = entry.value;
                    final lead = comm['crm_leads'] as Map<String, dynamic>?;
                    final leadName = lead?['prospect_name'] ?? '-';
                    return [
                      (entry.key + 1).toString(),
                      leadName,
                      comm['type']?.toString() ?? '-',
                      comm['summary']?.toString() ?? '-',
                      comm['created_at'] != null
                          ? DateFormat('dd MMM, HH:mm').format(
                              DateTime.tryParse(comm['created_at']) ??
                                  DateTime.now())
                          : '-',
                    ];
                  }).toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incLeads && uData.leads.isNotEmpty) ...[
                buildSectionHeader(
                    'LEADS ADDED (${uData.leads.length})', PdfColors.cyan900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.cyan900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Prospect',
                    'Product',
                    'Est. Value',
                    'Status'
                  ],
                  data: uData.leads.asMap().entries.map((entry) {
                    final l = entry.value;
                    return [
                      (entry.key + 1).toString(),
                      _cleanText(l['prospect_name']?.toString() ?? '-'),
                      _cleanText(l['product_name']?.toString() ?? '-'),
                      'Rs. ${l['estimated_value'] ?? 0}',
                      l['status']?.toString() ?? 'New',
                    ];
                  }).toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incProspects && uData.prospects.isNotEmpty) ...[
                buildSectionHeader(
                    'PROSPECTS ADDED (${uData.prospects.length})',
                    PdfColors.indigo800),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.indigo800),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Prospect Name',
                    'Phone',
                    'Company',
                    'Source',
                    'Converted',
                    'Date'
                  ],
                  data: uData.prospects.asMap().entries.map((entry) {
                    final pr = entry.value;
                    return [
                      (entry.key + 1).toString(),
                      _cleanText(pr['name']?.toString() ?? '-'),
                      _cleanText(pr['phone']?.toString() ?? '-'),
                      _cleanText(pr['company']?.toString() ?? '-'),
                      pr['source']?.toString() ?? 'Manual',
                      pr['converted_to_lead_id'] != null ? 'Yes (Lead)' : 'No',
                      pr['created_at'] != null
                          ? DateFormat('dd MMM, HH:mm').format(
                              DateTime.tryParse(pr['created_at']) ??
                                  DateTime.now())
                          : '-',
                    ];
                  }).toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incConversions && uData.conversions.isNotEmpty) ...[
                buildSectionHeader('CONVERSIONS (${uData.conversions.length})',
                    PdfColors.green900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.green900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  columnWidths: {
                    0: const pw.FixedColumnWidth(26),
                    1: const pw.FixedColumnWidth(80),
                    2: const pw.FixedColumnWidth(115),
                    3: const pw.FlexColumnWidth(2.5),
                    4: const pw.FixedColumnWidth(65),
                  },
                  headers: ['Sr. No.', 'Type', 'Name', 'Details', 'Time'],
                  data: uData.conversions.asMap().entries.map((entry) {
                    final conv = entry.value;
                    return [
                      (entry.key + 1).toString(),
                      _cleanText(conv['type']?.toString() ?? '-'),
                      _cleanText(conv['name']?.toString() ?? '-'),
                      _cleanText(conv['details']?.toString() ?? '-'),
                      conv['time'] != null
                          ? DateFormat('dd MMM, HH:mm').format(
                              DateTime.tryParse(conv['time']) ?? DateTime.now())
                          : '-',
                    ];
                  }).toList(),
                ),
              ],

              pw.SizedBox(height: 10),
              if (incComplaints && uData.complaints.isNotEmpty) ...[
                buildSectionHeader(
                    'COMPLAINTS LOGGED / HANDLED (${uData.complaints.length})',
                    PdfColors.orange900),
                pw.TableHelper.fromTextArray(
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                      fontSize: 9),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.orange900),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  cellPadding: const pw.EdgeInsets.all(5),
                  border: pw.TableBorder.all(color: PdfColors.grey300),
                  headers: [
                    'Sr. No.',
                    'Ticket ID',
                    'Title',
                    'Customer',
                    'Status'
                  ],
                  data: uData.complaints.asMap().entries.map((entry) {
                    final c = entry.value;
                    return [
                      (entry.key + 1).toString(),
                      c['ticket_number']?.toString() ??
                          (c['id'] != null && c['id'].toString().length > 8
                              ? '${c['id'].toString().substring(0, 8)}...'
                              : '-'),
                      c['title']?.toString() ?? '-',
                      c['customer_name']?.toString() ?? '-',
                      c['status']?.toString().toUpperCase() ?? '-',
                    ];
                  }).toList(),
                ),
              ],

              if (!hasAnyVisibleActivity)
                pw.Text(
                    'No activities recorded for the selected sections during this period.',
                    style: pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey600,
                        fontStyle: pw.FontStyle.italic)),
            ];
          },
        ),
      );
    }

    return pdf.save();
  }
}
