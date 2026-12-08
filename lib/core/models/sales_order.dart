// lib/core/models/sales_order.dart

import 'inventory_item.dart';
import 'supplementary_item.dart';

class SalesOrderLineItem {
  final String description;
  final String? hsnSac;
  final double qty;
  final double freeQty;
  final double gstPercent;
  final String uom;
  final double rate;
  final double discPercent;
  final double amount;
  final String? remark;
  final String? productWarranty;

  const SalesOrderLineItem({
    required this.description,
    this.hsnSac,
    required this.qty,
    this.freeQty = 0,
    this.gstPercent = 18.0,
    required this.uom,
    required this.rate,
    required this.discPercent,
    required this.amount,
    this.remark,
    this.productWarranty,
  });

  /// Formats an inventory `warrantyMonths` integer as a human-readable string.
  static String formatWarrantyFromMonths(int months) {
    if (months <= 0) return 'No Warranty';
    if (months >= 12 && months % 12 == 0) {
      final years = months ~/ 12;
      return '$years Year${years == 1 ? '' : 's'}';
    }
    return '$months Month${months == 1 ? '' : 's'}';
  }

  /// Resolves a line item's warranty from matching inventory metadata, or returns
  /// null if no matching inventory item exists.
  static String? resolveWarrantyFromInventory(
    String description,
    List<InventoryItem> inventoryItems,
  ) {
    final normalized =
        description.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final inv in inventoryItems) {
      final invName =
          inv.itemName.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
      if (invName == normalized) {
        return formatWarrantyFromMonths(inv.warrantyMonths);
      }
    }
    return null;
  }

  factory SalesOrderLineItem.fromJson(Map<String, dynamic> json) {
    final rawWarranty =
        (json['product_warranty'] as String? ?? json['warranty'] as String?)
            ?.trim();
    return SalesOrderLineItem(
      description: json['description'] as String? ?? '',
      hsnSac: json['hsn_sac'] as String?,
      qty: (json['qty'] as num? ?? 0).toDouble(),
      freeQty: (json['free_qty'] as num? ?? 0).toDouble(),
      gstPercent: (json['gst_percent'] as num? ?? json['gst_rate'] as num? ?? 18.0).toDouble(),
      uom: json['uom'] as String? ?? 'nos',
      rate: (json['rate'] as num? ?? 0).toDouble(),
      discPercent: (json['disc_percent'] as num? ?? 0).toDouble(),
      amount: (json['amount'] as num? ?? 0).toDouble(),
      remark: json['remark'] as String? ?? json['remarks'] as String?,
      productWarranty:
          (rawWarranty != null && rawWarranty.isNotEmpty) ? rawWarranty : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'description': description,
    'hsn_sac': hsnSac,
    'qty': qty,
    'free_qty': freeQty,
    'gst_percent': gstPercent,
    'uom': uom,
    'rate': rate,
    'disc_percent': discPercent,
    'amount': amount,
    'remark': remark,
    if (productWarranty != null && productWarranty!.trim().isNotEmpty)
      'product_warranty': productWarranty!.trim(),
  };

  SalesOrderLineItem copyWith({
    String? description,
    String? hsnSac,
    double? qty,
    double? freeQty,
    double? gstPercent,
    String? uom,
    double? rate,
    double? discPercent,
    String? remark,
    String? productWarranty,
  }) {
    final newQty = qty ?? this.qty;
    final newRate = rate ?? this.rate;
    final newDisc = discPercent ?? this.discPercent;
    final totalAmount = (newQty * newRate) * (1 - newDisc / 100);
    return SalesOrderLineItem(
      description: description ?? this.description,
      hsnSac: hsnSac ?? this.hsnSac,
      qty: newQty,
      freeQty: freeQty ?? this.freeQty,
      gstPercent: gstPercent ?? this.gstPercent,
      uom: uom ?? this.uom,
      rate: newRate,
      discPercent: newDisc,
      amount: totalAmount,
      remark: remark ?? this.remark,
      productWarranty: productWarranty ?? this.productWarranty,
    );
  }
}

enum SalesOrderStatus {
  draft,
  confirmed;

  static SalesOrderStatus fromString(String value) {
    return SalesOrderStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => SalesOrderStatus.draft,
    );
  }

  String get displayName {
    switch (this) {
      case SalesOrderStatus.draft:
        return 'Draft';
      case SalesOrderStatus.confirmed:
        return 'Confirmed';
    }
  }
}

class SalesOrder {
  final String id;
  final String pipelineId;
  final String salesOrderNumber;
  final DateTime orderDate;
  final String? shippingCompany;
  final String? vehicleNumber;
  final String? distance;
  final String? grLrNo;
  final String? destination;
  final String? placeOfSupply;
  final String? paymentTerms;
  final String? billingAddress;
  final String? shippingAddress;
  final DateTime? expectedDispatchDate;
  final String? ewayBillNo;
  final String? ewayBillDate;
  final String? billType;
  final String? salesman;
  final String? partyContactPerson;
  final String? productWarranty;
  final List<SalesOrderLineItem> lineItems;
  final List<SupplementaryItem>? supplementaryTerms;
  final double supplementarySubtotal;
  final List<Map<String, dynamic>>? paymentTermsStages;
  final double subtotal;
  final double cgstRate;
  final double sgstRate;
  final double cgstAmount;
  final double sgstAmount;
  final double igstAmount;
  final double grandTotal;
  final String? remarks;
  final String? pdfUrl;
  final String? confirmedBy;
  final DateTime? confirmedAt;
  final SalesOrderStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SalesOrder({
    required this.id,
    required this.pipelineId,
    required this.salesOrderNumber,
    required this.orderDate,
    this.shippingCompany,
    this.vehicleNumber,
    this.distance,
    this.grLrNo,
    this.destination,
    this.placeOfSupply,
    this.paymentTerms,
    this.billingAddress,
    this.shippingAddress,
    this.expectedDispatchDate,
    this.ewayBillNo,
    this.ewayBillDate,
    this.billType,
    this.salesman,
    this.partyContactPerson,
    this.productWarranty,
    required this.lineItems,
    this.supplementaryTerms,
    this.supplementarySubtotal = 0.0,
    this.paymentTermsStages,
    required this.subtotal,
    this.cgstRate = 9.0,
    this.sgstRate = 9.0,
    required this.cgstAmount,
    required this.sgstAmount,
    required this.igstAmount,
    required this.grandTotal,
    this.remarks,
    this.pdfUrl,
    this.confirmedBy,
    this.confirmedAt,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  static final RegExp _warrantyTagRegex =
      RegExp(r'\s*\[Product Warranty:\s*([^\]]+)\]');

  factory SalesOrder.fromJson(Map<String, dynamic> json) {
    final rawRemarks = json['remarks'] as String?;
    String? warranty = (json['product_warranty'] as String?)?.trim();
    String? cleanRemarks = rawRemarks;
    if (rawRemarks != null && rawRemarks.isNotEmpty) {
      final match = _warrantyTagRegex.firstMatch(rawRemarks);
      if (match != null) {
        if (warranty == null || warranty.isEmpty) {
          warranty = match.group(1)?.trim();
        }
        final stripped = rawRemarks.replaceAll(_warrantyTagRegex, '').trim();
        cleanRemarks = stripped.isEmpty ? null : stripped;
      }
    }

    return SalesOrder(
      id: json['id'] as String? ?? '',
      pipelineId: json['pipeline_id'] as String? ?? '',
      salesOrderNumber: json['sales_order_number'] as String? ?? '',
      orderDate: json['order_date'] != null
          ? (DateTime.tryParse(json['order_date'] as String? ?? '') ?? DateTime.now())
          : DateTime.now(),
      shippingCompany: json['shipping_company'] as String?,
      vehicleNumber: json['vehicle_number'] as String?,
      distance: json['distance'] as String?,
      grLrNo: json['gr_lr_no'] as String?,
      destination: json['destination'] as String?,
      placeOfSupply: json['place_of_supply'] as String?,
      paymentTerms: json['payment_terms'] as String?,
      billingAddress: json['billing_address'] as String?,
      shippingAddress: json['shipping_address'] as String?,
      expectedDispatchDate: json['expected_dispatch_date'] != null
          ? DateTime.tryParse(json['expected_dispatch_date'] as String? ?? '')
          : null,
      ewayBillNo: json['eway_bill_no'] as String?,
      ewayBillDate: json['eway_bill_date'] as String?,
      billType: json['bill_type'] as String?,
      salesman: json['salesman'] as String?,
      partyContactPerson: json['party_contact_person'] as String?,
      productWarranty: (warranty != null && warranty.isNotEmpty) ? warranty : null,
      lineItems: (json['line_items'] as List<dynamic>? ?? [])
          .map((item) => SalesOrderLineItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      supplementaryTerms: (json['supplementary_terms'] as List<dynamic>?)
          ?.map((e) => SupplementaryItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      supplementarySubtotal: (json['supplementary_subtotal'] as num? ?? 0.0).toDouble(),
      paymentTermsStages: (json['payment_terms_stages'] as List<dynamic>?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      subtotal: (json['subtotal'] as num? ?? 0).toDouble(),
      cgstRate: (json['cgst_rate'] as num? ?? 9.0).toDouble(),
      sgstRate: (json['sgst_rate'] as num? ?? 9.0).toDouble(),
      cgstAmount: (json['cgst_amount'] as num? ?? 0).toDouble(),
      sgstAmount: (json['sgst_amount'] as num? ?? 0).toDouble(),
      igstAmount: (json['igst_amount'] as num? ?? 0).toDouble(),
      grandTotal: (json['grand_total'] as num? ?? 0).toDouble(),
      remarks: cleanRemarks,
      pdfUrl: json['pdf_url'] as String?,
      confirmedBy: json['confirmed_by'] as String?,
      confirmedAt: json['confirmed_at'] != null
          ? DateTime.tryParse(json['confirmed_at'] as String? ?? '')
          : null,
      status: SalesOrderStatus.fromString(json['status'] as String? ?? 'draft'),
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now())
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? (DateTime.tryParse(json['updated_at'] as String? ?? '') ?? DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'pipeline_id': pipelineId,
    'shipping_company': shippingCompany,
    'vehicle_number': vehicleNumber,
    'distance': distance,
    'gr_lr_no': grLrNo,
    'destination': destination,
    'place_of_supply': placeOfSupply,
    'payment_terms': paymentTerms,
    'billing_address': billingAddress,
    'shipping_address': shippingAddress,
    'expected_dispatch_date': expectedDispatchDate?.toIso8601String(),
    'eway_bill_no': ewayBillNo,
    'eway_bill_date': ewayBillDate,
    'bill_type': billType,
    'salesman': salesman,
    'party_contact_person': partyContactPerson,
    if (productWarranty != null && productWarranty!.trim().isNotEmpty)
      'product_warranty': productWarranty!.trim(),
    'line_items': lineItems.map((item) => item.toJson()).toList(),
    if (supplementaryTerms != null)
      'supplementary_terms': supplementaryTerms!.map((item) => item.toJson()).toList(),
    'supplementary_subtotal': supplementarySubtotal,
    if (paymentTermsStages != null) 'payment_terms_stages': paymentTermsStages,
    'subtotal': subtotal,
    'cgst_rate': cgstRate,
    'sgst_rate': sgstRate,
    'cgst_amount': cgstAmount,
    'sgst_amount': sgstAmount,
    'igst_amount': igstAmount,
    'grand_total': grandTotal,
    'remarks': remarks,
    'status': status.name,
  };

  bool get isConfirmed => status == SalesOrderStatus.confirmed;
  bool get hasPdf => pdfUrl != null && pdfUrl!.isNotEmpty;

  /// Returns an order-level warranty summary derived from line items when present,
  /// falling back to the top-level [productWarranty].
  String? get effectiveWarrantySummary {
    final withWarranty = lineItems
        .where((e) => (e.productWarranty?.trim() ?? '').isNotEmpty)
        .toList();
    if (withWarranty.isEmpty) {
      final top = productWarranty?.trim();
      return (top != null && top.isNotEmpty) ? top : null;
    }
    final unique = withWarranty.map((e) => e.productWarranty!.trim()).toSet();
    if (unique.length == 1) return unique.first;
    return withWarranty
        .map((e) => '${e.description}: ${e.productWarranty!.trim()}')
        .join('; ');
  }

  SalesOrder copyWith({
    String? id,
    String? pipelineId,
    String? salesOrderNumber,
    DateTime? orderDate,
    String? shippingCompany,
    String? vehicleNumber,
    String? distance,
    String? grLrNo,
    String? destination,
    String? placeOfSupply,
    String? paymentTerms,
    String? billingAddress,
    String? shippingAddress,
    DateTime? expectedDispatchDate,
    String? ewayBillNo,
    String? ewayBillDate,
    String? billType,
    String? salesman,
    String? partyContactPerson,
    String? productWarranty,
    List<SalesOrderLineItem>? lineItems,
    List<SupplementaryItem>? supplementaryTerms,
    double? supplementarySubtotal,
    List<Map<String, dynamic>>? paymentTermsStages,
    double? subtotal,
    double? cgstRate,
    double? sgstRate,
    double? cgstAmount,
    double? sgstAmount,
    double? igstAmount,
    double? grandTotal,
    String? remarks,
    String? pdfUrl,
    String? confirmedBy,
    DateTime? confirmedAt,
    SalesOrderStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SalesOrder(
      id: id ?? this.id,
      pipelineId: pipelineId ?? this.pipelineId,
      salesOrderNumber: salesOrderNumber ?? this.salesOrderNumber,
      orderDate: orderDate ?? this.orderDate,
      shippingCompany: shippingCompany ?? this.shippingCompany,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      distance: distance ?? this.distance,
      grLrNo: grLrNo ?? this.grLrNo,
      destination: destination ?? this.destination,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      paymentTerms: paymentTerms ?? this.paymentTerms,
      billingAddress: billingAddress ?? this.billingAddress,
      shippingAddress: shippingAddress ?? this.shippingAddress,
      expectedDispatchDate: expectedDispatchDate ?? this.expectedDispatchDate,
      ewayBillNo: ewayBillNo ?? this.ewayBillNo,
      ewayBillDate: ewayBillDate ?? this.ewayBillDate,
      billType: billType ?? this.billType,
      salesman: salesman ?? this.salesman,
      partyContactPerson: partyContactPerson ?? this.partyContactPerson,
      productWarranty: productWarranty ?? this.productWarranty,
      lineItems: lineItems ?? this.lineItems,
      supplementaryTerms: supplementaryTerms ?? this.supplementaryTerms,
      supplementarySubtotal: supplementarySubtotal ?? this.supplementarySubtotal,
      paymentTermsStages: paymentTermsStages ?? this.paymentTermsStages,
      subtotal: subtotal ?? this.subtotal,
      cgstRate: cgstRate ?? this.cgstRate,
      sgstRate: sgstRate ?? this.sgstRate,
      cgstAmount: cgstAmount ?? this.cgstAmount,
      sgstAmount: sgstAmount ?? this.sgstAmount,
      igstAmount: igstAmount ?? this.igstAmount,
      grandTotal: grandTotal ?? this.grandTotal,
      remarks: remarks ?? this.remarks,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      confirmedBy: confirmedBy ?? this.confirmedBy,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
