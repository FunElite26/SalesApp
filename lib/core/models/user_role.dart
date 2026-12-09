// lib/core/models/user_role.dart

import 'package:flutter/material.dart';

enum UserRole {
  superAdmin,
  admin,
  manager,
  sales,
  salesHead,
  factory,
  purchase,
  boq,
  serviceHead,
  complaints,
  installation,
  technician,
  customer,
  crmStaff,
  accounts;

  static UserRole fromString(String value) {
    switch (value) {
      case 'super_admin': return UserRole.superAdmin;
      case 'admin': return UserRole.admin;
      case 'manager': return UserRole.manager;
      case 'sales': return UserRole.sales;
      case 'sales_head': return UserRole.salesHead;
      case 'service_head': return UserRole.serviceHead;
      case 'complaints': return UserRole.complaints;
      case 'installation': return UserRole.installation;
      case 'factory': return UserRole.factory;
      case 'purchase': return UserRole.purchase;
      case 'boq': return UserRole.boq;
      case 'technician': return UserRole.technician;
      case 'customer': return UserRole.customer;
      case 'crm_staff': return UserRole.crmStaff;
      case 'accounts': return UserRole.accounts;
      default: return UserRole.customer;
    }
  }

  String get value {
    switch (this) {
      case UserRole.superAdmin: return 'super_admin';
      case UserRole.admin: return 'admin';
      case UserRole.manager: return 'manager';
      case UserRole.sales: return 'sales';
      case UserRole.salesHead: return 'sales_head';
      case UserRole.serviceHead: return 'service_head';
      case UserRole.complaints: return 'complaints';
      case UserRole.installation: return 'installation';
      case UserRole.factory: return 'factory';
      case UserRole.purchase: return 'purchase';
      case UserRole.boq: return 'boq';
      case UserRole.technician: return 'technician';
      case UserRole.customer: return 'customer';
      case UserRole.crmStaff: return 'crm_staff';
      case UserRole.accounts: return 'accounts';
    }
  }

  String get displayName {
    switch (this) {
      case UserRole.superAdmin:
        return 'Super Admin';
      case UserRole.admin:
        return 'Admin';
      case UserRole.manager:
        return 'Manager';
      case UserRole.sales:
        return 'Sales Executive';
      case UserRole.salesHead:
        return 'Sales Head';
      case UserRole.serviceHead:
        return 'Service Head';
      case UserRole.complaints:
        return 'Complaints Staff';
      case UserRole.installation:
        return 'Installation Staff';
      case UserRole.factory:
        return 'Factory Staff';
      case UserRole.purchase:
        return 'Purchase Staff';
      case UserRole.boq:
        return 'BOQ Staff';
      case UserRole.technician:
        return 'Technician';
      case UserRole.customer:
        return 'Customer';
      case UserRole.crmStaff:
        return 'CRM Staff';
      case UserRole.accounts:
        return 'Accounts';
    }
  }

  bool get isSuperAdmin => this == UserRole.superAdmin;
  bool get isAdminEquivalent =>
      this == UserRole.admin || this == UserRole.superAdmin;

  bool get canViewAllCustomers =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.salesHead ||
      this == UserRole.serviceHead ||
      this == UserRole.accounts;

  bool get canViewAllPipelines =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.salesHead;

  bool get canCreateCustomers => isAdminEquivalent;
  bool get canCreateDeals => this == UserRole.sales || isAdminEquivalent || this == UserRole.salesHead;
  bool get canEditCustomers => this == UserRole.sales || isAdminEquivalent || this == UserRole.salesHead;
  bool get canCreateQuotation =>
      isAdminEquivalent ||
      this == UserRole.sales ||
      this == UserRole.salesHead;
  bool get canConfirmQuotations => this == UserRole.sales || isAdminEquivalent || this == UserRole.salesHead || this == UserRole.serviceHead;
  bool get canApproveQuotations => isAdminEquivalent || this == UserRole.salesHead;
  bool get canManageUsers => isAdminEquivalent;
  bool get canManageCatalog => isAdminEquivalent;
  bool get canViewFactoryQueue => this == UserRole.factory || isAdminEquivalent || this == UserRole.manager;
  bool get canViewPurchaseQueue => this == UserRole.purchase || isAdminEquivalent || this == UserRole.manager;
  bool get canExportAll => isAdminEquivalent || this == UserRole.manager || this == UserRole.serviceHead || this == UserRole.salesHead;
  bool get canViewCustomerPersonalData =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.sales ||
      this == UserRole.salesHead ||
      this == UserRole.serviceHead;
  bool get canActivateWarrantyCard =>
      isAdminEquivalent ||
      this == UserRole.serviceHead;

  bool get canDeleteCustomer => isAdminEquivalent;

  bool get canViewProducts => true;

  bool get canAccessCrm =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.sales ||
      this == UserRole.salesHead ||
      this == UserRole.serviceHead ||
      this == UserRole.crmStaff;

  bool get canAccessInstallation =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.serviceHead ||
      this == UserRole.installation ||
      this == UserRole.salesHead;

  bool get canAccessComplaints =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.serviceHead ||
      this == UserRole.complaints;

  bool get canAccessBoq =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.serviceHead ||
      this == UserRole.boq ||
      this == UserRole.salesHead ||
      this == UserRole.sales ||
      this == UserRole.factory;

  bool get canViewAllReports =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.serviceHead ||
      this == UserRole.salesHead ||
      this == UserRole.accounts;

  bool get isSalesOrAdmin =>
      isAdminEquivalent ||
      this == UserRole.sales ||
      this == UserRole.salesHead;

  Color get roleColor {
    switch (this) {
      case UserRole.superAdmin:
        return const Color(0xFF4338CA); // Deep Indigo
      case UserRole.admin:
        return const Color(0xFF6366F1); // Indigo
      case UserRole.manager:
        return const Color(0xFF8B5CF6); // Purple
      case UserRole.sales:
        return const Color(0xFF06B6D4); // Cyan
      case UserRole.salesHead:
        return const Color(0xFF0EA5E9); // Sky Blue
      case UserRole.serviceHead:
        return const Color(0xFF1D4ED8); // Strong Blue
      case UserRole.complaints:
        return const Color(0xFF3B82F6); // Blue
      case UserRole.installation:
        return const Color(0xFF0284C7); // Sky Blue / Cyan
      case UserRole.factory:
        return const Color(0xFFF59E0B); // Amber/Orange
      case UserRole.purchase:
        return const Color(0xFF10B981); // Emerald
      case UserRole.boq:
        return const Color(0xFFEC4899); // Pink
      case UserRole.technician:
        return const Color(0xFF14B8A6); // Teal
      case UserRole.crmStaff:
        return const Color(0xFF8B5CF6); // Violet
      case UserRole.customer:
        return const Color(0xFF64748B); // Slate
      case UserRole.accounts:
        return const Color(0xFF005CE6); // Primary Blue
    }
  }

  bool get canAccessProjectManager =>
      isAdminEquivalent ||
      this == UserRole.manager ||
      this == UserRole.accounts;

  List<Color> get gradientColors {
    switch (this) {
      case UserRole.superAdmin:
        return const [Color(0xFF312E81), Color(0xFF4F46E5)];
      case UserRole.admin:
        return const [Color(0xFF4F46E5), Color(0xFF7C3AED)];
      case UserRole.manager:
        return const [Color(0xFF7C3AED), Color(0xFFC026D3)];
      case UserRole.sales:
        return const [Color(0xFF0284C7), Color(0xFF06B6D4)];
      case UserRole.salesHead:
        return const [Color(0xFF0369A1), Color(0xFF0EA5E9)];
      case UserRole.serviceHead:
        return const [Color(0xFF1E40AF), Color(0xFF2563EB)];
      case UserRole.complaints:
        return const [Color(0xFF1D4ED8), Color(0xFF3B82F6)];
      case UserRole.installation:
        return const [Color(0xFF0284C7), Color(0xFF38BDF8)];
      case UserRole.factory:
        return const [Color(0xFFD97706), Color(0xFFF59E0B)];
      case UserRole.purchase:
        return const [Color(0xFF059669), Color(0xFF10B981)];
      case UserRole.boq:
        return const [Color(0xFFDB2777), Color(0xFFEC4899)];
      case UserRole.technician:
        return const [Color(0xFF0D9488), Color(0xFF14B8A6)];
      case UserRole.crmStaff:
        return const [Color(0xFF6D28D9), Color(0xFF8B5CF6)];
      case UserRole.customer:
        return const [Color(0xFF475569), Color(0xFF64748B)];
      case UserRole.accounts:
        return const [Color(0xFF005CE6), Color(0xFF0284C7)];
    }
  }
}
