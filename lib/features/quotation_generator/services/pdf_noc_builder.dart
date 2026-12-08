// lib/features/quotation_generator/services/pdf_noc_builder.dart

import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/qg_noc_builder_state.dart';

class PdfNocBuilder {
  static const PdfColor _navyColor = PdfColor.fromInt(0xFF203764);
  static const PdfColor _blueTitleColor = PdfColor.fromInt(0xFF0070C0);
  static const PdfColor _greenBarColor = PdfColor.fromInt(0xFFB8D786);
  static const PdfColor _linkBlue = PdfColor.fromInt(0xFF0070C0);

  /// Builds the complete NOC PDF certificate matching reference template.
  static Future<Uint8List> buildNocPdf(
    QgNocPayload payload, {
    Uint8List? logoBytes,
    Uint8List? stampBytes,
    bool includeSignatures = true,
  }) async {
    final pdf = pw.Document();

    final isExact = payload.wordingMode == NocWordingMode.templateExact;
    final isHeatPump = payload.productName.toLowerCase().contains('heat pump');
    final isBoomBarrier = payload.productName.toLowerCase().contains('boom') ||
        payload.productName.toLowerCase().contains('barrier');
    final dateStr = DateFormat('dd/MM/yyyy').format(payload.date);

    // 1. Resolve Logo Bytes
    Uint8List? finalLogo = logoBytes;
    if (finalLogo == null && payload.logoUrl != null && payload.logoUrl!.isNotEmpty) {
      if (isBoomBarrier && payload.logoUrl!.endsWith('logo.png')) {
        finalLogo = await _loadImageBytes('assets/images/boom_barrier/sefdor_logo.png');
      } else {
        finalLogo = await _loadImageBytes(payload.logoUrl!);
      }
    }
    if (finalLogo == null) {
      if (isBoomBarrier) {
        finalLogo = await _loadImageBytes('assets/images/boom_barrier/sefdor_logo.png');
      } else {
        finalLogo = await _loadImageBytes('assets/images/izyheat_logo.png');
      }
    }

    // 2. Resolve Stamp Bytes
    Uint8List? finalStamp = stampBytes;
    if (finalStamp == null && payload.stampImagePath != null && payload.stampImagePath!.isNotEmpty) {
      finalStamp = await _loadImageBytes(payload.stampImagePath!);
    }
    finalStamp ??= await _loadImageBytes('assets/images/company_stamp.png');

    // 2b. Resolve Verification Signatures (only when includeSignatures is true)
    Uint8List? customerSignatureBytes;
    if (includeSignatures &&
        payload.customerSignatureUrl != null &&
        payload.customerSignatureUrl!.isNotEmpty) {
      customerSignatureBytes = await _loadImageBytes(payload.customerSignatureUrl!);
    }

    Uint8List? techSignatureBytes;
    if (includeSignatures &&
        payload.technicianSignatureUrl != null &&
        payload.technicianSignatureUrl!.isNotEmpty) {
      techSignatureBytes = await _loadImageBytes(payload.technicianSignatureUrl!);
    }

    // 3. Load Fonts if available, otherwise default Helvetica
    pw.Font? regularFont;
    pw.Font? boldFont;
    try {
      final regData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
      regularFont = pw.Font.ttf(regData);
      boldFont = pw.Font.ttf(boldData);
    } catch (_) {}

    final theme = pw.ThemeData.withFont(
      base: regularFont,
      bold: boldFont,
    );
    
    final effectiveCompanyName = payload.companyName.isNotEmpty
        ? payload.companyName
        : (isBoomBarrier ? 'INSIYA TRADING CORPORATION' : 'INSIYA SOLAR INDUSTRY');
    final effectiveCompanyAddress = payload.companyAddress.isNotEmpty
        ? payload.companyAddress
        : 'Office No 807, 8th Floor, Finswell Building, Behind Hyatt Hotel, Viman Nagar, Pune, Maharashtra - 411014';
    final effectiveCompanyEmail = payload.companyEmail.isNotEmpty
        ? payload.companyEmail
        : (isBoomBarrier ? 'insiyaindia@gmail.com    info@insiyacorp.com' : 'insiyasolarindustry@gmail.com');
    final effectiveCompanyPhone = payload.companyPhone.isNotEmpty
        ? payload.companyPhone
        : (isBoomBarrier ? '+91 7588874019 & +91 9292922992' : '+91 9292922992');
    final effectiveCompanyWebsite = payload.companyWebsite.isNotEmpty
        ? payload.companyWebsite
        : (isBoomBarrier ? 'www.insiyacorp.com' : 'www.izyheat.com');

    final bool hasDigitalSignatures = includeSignatures &&
        (customerSignatureBytes != null ||
            techSignatureBytes != null ||
            (payload.technicianName != null && payload.technicianName!.isNotEmpty) ||
            (payload.customerSignatoryName != null && payload.customerSignatoryName!.isNotEmpty));

    pdf.addPage(
      pw.Page(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 26, 36, 22),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // ─── HEADER ────────────────────────────────────────────────────────
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  // Green Bar + Company Details Block
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Green vertical accent bar
                      pw.Container(
                        width: 14,
                        height: 58,
                        decoration: const pw.BoxDecoration(color: _greenBarColor),
                      ),
                      pw.SizedBox(width: 10),
                      // Company text lines
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            effectiveCompanyName,
                            style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyColor,
                            ),
                          ),
                          pw.SizedBox(height: 1.5),
                          pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'ADDRESS:- ',
                                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                              ),
                              pw.Container(
                                width: 310,
                                child: pw.Text(
                                  effectiveCompanyAddress,
                                  style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                                ),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 1),
                          pw.Row(
                            children: [
                              pw.Text(
                                'EMAIL   :- ',
                                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                              ),
                              pw.Text(
                                effectiveCompanyEmail,
                                style: pw.TextStyle(
                                  fontSize: 7.5,
                                  fontStyle: pw.FontStyle.italic,
                                  color: _linkBlue,
                                  decoration: pw.TextDecoration.underline,
                                ),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 1),
                          pw.Row(
                            children: [
                              pw.Text(
                                'MOBILE : - ',
                                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                              ),
                              pw.Text(
                                effectiveCompanyPhone,
                                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 1),
                          pw.Row(
                            children: [
                              pw.Text(
                                'WEB      :- ',
                                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic),
                              ),
                              pw.Text(
                                effectiveCompanyWebsite,
                                style: pw.TextStyle(
                                  fontSize: 7.5,
                                  fontStyle: pw.FontStyle.italic,
                                  color: _linkBlue,
                                  decoration: pw.TextDecoration.underline,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),

                  // Company Logo (Top-Right)
                  if (finalLogo != null)
                    pw.Container(
                      width: 120,
                      height: 52,
                      alignment: pw.Alignment.topRight,
                      child: pw.Image(pw.MemoryImage(finalLogo), fit: pw.BoxFit.contain),
                    ),
                ],
              ),

              pw.SizedBox(height: 14),

              // ─── CENTRED BLUE TITLE ───────────────────────────────────────────
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text(
                      'NO OBJECTION CERTIFICATE (NOC) FOR ${payload.productName.toUpperCase()}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _blueTitleColor,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      isExact
                          ? 'SATISFACTORY INSTALLATION & COMMISSION'
                          : 'SATISFACTORY INSTALLATION & COMMISSIONING',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _blueTitleColor,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 12),

              // ─── RECIPIENT & DATE ──────────────────────────────────────────────
              if (isExact)
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('To,', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text('    The Chairman / Secretary / Sir / Madam', style: const pw.TextStyle(fontSize: 9)),
                  ],
                )
              else
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('To,', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          payload.recipient.isNotEmpty ? payload.recipient : 'The Project Mannager.',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Row(
                          children: [
                            pw.Text('Date: ', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                            pw.Text(dateStr, style: const pw.TextStyle(fontSize: 9)),
                          ],
                        ),
                        if (payload.quotationNumber != null) ...[
                          pw.SizedBox(height: 1.5),
                          pw.Text(
                            'Ref. Quotation: ${payload.quotationNumber}',
                            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                          ),
                        ],
                        if (payload.installationTicketNo != null) ...[
                          pw.SizedBox(height: 1),
                          pw.Text(
                            'Installation Ref.: ${payload.installationTicketNo}',
                            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),

              pw.SizedBox(height: 9),

              // ─── SITE / CONSUMER NAME, ADDRESS, SUBJECT ──────────────────────
              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Site / Consumer Name:- ', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: '${payload.salutation} ${payload.customerName}', style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Address: ', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.address, style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Subject: ', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.subject, style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
              ),

              pw.SizedBox(height: 8),

              // ─── SYSTEM DETAILS ───────────────────────────────────────────────
              pw.Text('System Details:', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),

              if (!isExact && payload.installationDate != null) ...[
                pw.RichText(
                  text: pw.TextSpan(
                    children: [
                      pw.TextSpan(text: 'Date of Installation & Commissioning: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.TextSpan(text: DateFormat('dd/MM/yyyy').format(payload.installationDate!), style: const pw.TextStyle(fontSize: 8.5)),
                    ],
                  ),
                ),
                pw.SizedBox(height: 3),
              ],

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Equipment: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.equipmentLabel.isNotEmpty ? payload.equipmentLabel : 'HEAT PUMP', style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),
              pw.SizedBox(height: 3.5),

              // Model No & Quantity lines strictly as per reference template
              ...payload.equipmentLines.map((line) {
                final pLower = line.product.toLowerCase();
                final isHpLine = pLower.contains('heat pump') || isHeatPump;
                final isTank = pLower.contains('tank');
                
                if (isHpLine && !isTank && !pLower.contains('barrier')) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(text: 'Heat Pump Capacity: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          pw.TextSpan(text: '${line.model} & Quantity:  ', style: const pw.TextStyle(fontSize: 8.5)),
                          pw.TextSpan(text: '${line.quantity} ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          pw.TextSpan(text: line.uom, style: const pw.TextStyle(fontSize: 8.5)),
                        ],
                      ),
                    ),
                  );
                } else if (isTank) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Text(
                      'Tank ${line.model}, Qty:${line.quantity} , Total Tank Volume: ${line.model}',
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  );
                } else {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(text: 'Boom Barrier Model No:  ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          pw.TextSpan(text: '${line.model}  & Quantity:  ', style: const pw.TextStyle(fontSize: 8.5)),
                          pw.TextSpan(text: '${line.quantity}  ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                          pw.TextSpan(text: line.uom, style: const pw.TextStyle(fontSize: 8.5)),
                        ],
                      ),
                    ),
                  );
                }
              }),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Work type : ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.workType.isNotEmpty ? payload.workType : (isHeatPump ? 'Heat pump Installation work' : 'Boom Barrier Installation work'), style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),
              pw.SizedBox(height: 3),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: isHeatPump ? 'Leakage: ' : 'Wiring: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: isHeatPump ? (payload.leakage.isNotEmpty ? payload.leakage : 'Done') : (payload.wiring.isNotEmpty ? payload.wiring : 'Done'), style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),
              pw.SizedBox(height: 3),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Testing : ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.testing.isNotEmpty ? payload.testing : 'Done', style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),
              pw.SizedBox(height: 3),

              pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: 'Remark: ', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                    pw.TextSpan(text: payload.remark.isNotEmpty ? payload.remark : 'All Installation & Commissioning work Completed as per work order', style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
              ),

              pw.SizedBox(height: 8),

              // ─── WE CONFIRM THAT ─────────────────────────────────────────────
              pw.Text('We confirm that:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 3),

              if (payload.confirmations.isNotEmpty)
                ...payload.confirmations.map((line) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 2),
                    child: pw.Text(
                      line,
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  );
                })
              else if (isHeatPump) ...[
                pw.Text('1. The installation of the heat pump system is permitted at the above location.', style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 2),
                pw.Text('2. The system installed as per standard safety norms and guidelines.', style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 2),
                pw.Text('3. Necessary precautions has been taken to avoid noise, vibration, or water leakage issues.', style: const pw.TextStyle(fontSize: 8.5)),
              ] else ...[
                pw.Text('1. The installation of the ${payload.productName} is permitted at the above location.', style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 2),
                pw.Text('2. The system installed as per standard safety norms and guidelines.', style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 2),
                pw.Text('3. Necessary precautions has been taken to avoid noise, vibration, or water leakage issues.', style: const pw.TextStyle(fontSize: 8.5)),
              ],

              pw.SizedBox(height: 8),

              // ─── CLOSING PARAGRAPH ───────────────────────────────────────────
              pw.Text(
                payload.closingSentence.isNotEmpty
                    ? payload.closingSentence
                    : (isHeatPump
                        ? 'This NOC is issued upon request for installation and operation of the Heat Pump System.'
                        : 'This NOC is issued upon request for installation and operation of the ${payload.productName} System.'),
                style: const pw.TextStyle(fontSize: 8.5),
              ),

              pw.Spacer(),

              // ─── SIGNATURE BLOCK ─────────────────────────────────────────────
              if (!hasDigitalSignatures) ...[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Customer', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.Text(effectiveCompanyName, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.SizedBox(height: 2),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Authorized Signatory', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.Text('Authorised Signatory', style: const pw.TextStyle(fontSize: 8.5)),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(height: 3),
                        pw.Text('Name: ', style: const pw.TextStyle(fontSize: 8.5)),
                        pw.SizedBox(height: 3),
                        pw.Text('Designation: ', style: const pw.TextStyle(fontSize: 8.5)),
                        pw.SizedBox(height: 3),
                        pw.Text('Signature: ', style: const pw.TextStyle(fontSize: 8.5)),
                        pw.SizedBox(height: 3),
                        pw.Text('Seal: ', style: const pw.TextStyle(fontSize: 8.5)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        if (finalStamp != null)
                          pw.Container(
                            width: 80,
                            height: 72,
                            alignment: pw.Alignment.center,
                            child: pw.Image(pw.MemoryImage(finalStamp), fit: pw.BoxFit.contain),
                          )
                        else
                          pw.SizedBox(height: 60),
                        pw.SizedBox(height: 3),
                        pw.Text('Date: $dateStr', style: const pw.TextStyle(fontSize: 8.5)),
                      ],
                    ),
                  ],
                ),
              ] else ...[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    // Left side: Customer
                    pw.Container(
                      width: 210,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Customer Verification',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyColor,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Authorized Customer Signature',
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontStyle: pw.FontStyle.italic,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          if (customerSignatureBytes != null)
                            pw.Container(
                              height: 44,
                              width: 145,
                              alignment: pw.Alignment.centerLeft,
                              child: pw.Image(
                                pw.MemoryImage(customerSignatureBytes),
                                fit: pw.BoxFit.contain,
                              ),
                            )
                          else
                            pw.Container(height: 32),
                          pw.Container(
                            width: 165,
                            decoration: const pw.BoxDecoration(
                              border: pw.Border(
                                top: pw.BorderSide(
                                  color: PdfColors.grey500,
                                  width: 0.5,
                                ),
                              ),
                            ),
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Signatory: ${payload.customerSignatoryName?.isNotEmpty == true ? payload.customerSignatoryName! : payload.customerName}',
                                  style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.Text(
                                  'Date: $dateStr',
                                  style: const pw.TextStyle(
                                    fontSize: 7.5,
                                    color: PdfColors.grey700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Right side: Company Stamp upside (above) 'For Insiya...' text & Technician
                    pw.Container(
                      width: 200,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (finalStamp != null) ...[
                            pw.Container(
                              width: 82,
                              height: 78,
                              alignment: pw.Alignment.centerLeft,
                              child: pw.Image(
                                pw.MemoryImage(finalStamp),
                                fit: pw.BoxFit.contain,
                              ),
                            ),
                            pw.SizedBox(height: 6),
                          ],
                          pw.Text(
                            'For $effectiveCompanyName',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: _navyColor,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Authorized Technician / Engineer',
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontStyle: pw.FontStyle.italic,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          if (techSignatureBytes != null)
                            pw.Container(
                              height: 44,
                              width: 145,
                              alignment: pw.Alignment.centerLeft,
                              child: pw.Image(
                                pw.MemoryImage(techSignatureBytes),
                                fit: pw.BoxFit.contain,
                              ),
                            )
                          else
                            pw.Container(height: 32),
                          pw.Container(
                            width: 165,
                            decoration: const pw.BoxDecoration(
                              border: pw.Border(
                                top: pw.BorderSide(
                                  color: PdfColors.grey500,
                                  width: 0.5,
                                ),
                              ),
                            ),
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Technician: ${payload.technicianName?.isNotEmpty == true ? payload.technicianName! : 'Authorized Technician'}',
                                  style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.Text(
                                  'Date: $dateStr',
                                  style: const pw.TextStyle(
                                    fontSize: 7.5,
                                    color: PdfColors.grey700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              pw.SizedBox(height: 40),

              // ─── FOOTER (ENHANCED MODE) ──────────────────────────────────────
              if (!isExact) ...[
                pw.Container(
                  padding: const pw.EdgeInsets.only(top: 4),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      top: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
                    ),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        '${payload.companyName} | Ph: ${payload.companyPhone} | Web: ${payload.companyWebsite}',
                        style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                      ),
                      pw.Text(
                        'Page 1 of 1',
                        style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List?> _loadImageBytes(String pathOrUrl) async {
    try {
      if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
        final res = await http.get(Uri.parse(pathOrUrl)).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) return res.bodyBytes;
      } else if (pathOrUrl.startsWith('assets/')) {
        final data = await rootBundle.load(pathOrUrl);
        return data.buffer.asUint8List();
      } else if (pathOrUrl.contains('base64,')) {
        final base64Str = pathOrUrl.split('base64,').last;
        return base64Decode(base64Str);
      } else {
        final file = File(pathOrUrl);
        if (await file.exists()) {
          return await file.readAsBytes();
        }
        if (pathOrUrl.length > 50 && !pathOrUrl.contains('/') && !pathOrUrl.contains('\\')) {
          return base64Decode(pathOrUrl);
        }
      }
    } catch (_) {}
    return null;
  }
}
