// lib/features/admin/screens/admin_panel_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/models/user_role.dart';
import '../../auth/providers/auth_provider.dart';
import 'user_management_screen.dart';
import '../../complaints/screens/technicians_tab_screen.dart';
import 'product_catalog_screen.dart';
import 'pdf_template_screen.dart';
import 'manage_boq_items_screen.dart';
import 'noc_certificate_settings_screen.dart';
import 'company_helpline_screen.dart';
import 'amc_management_screen.dart';
import 'admin_configuration_screen.dart';
import '../../app_updates/screens/app_release_management_screen.dart';

class AdminPanelScreen extends ConsumerWidget {
  final int initialIndex;
  const AdminPanelScreen({super.key, this.initialIndex = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final isAdmin = profile?.primaryRole == UserRole.admin || (profile?.roles.contains(UserRole.admin) ?? false);
    final isBoq = profile?.primaryRole == UserRole.boq;

    if (!isAdmin && !isBoq) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(AppRoutes.salesDashboard),
          ),
          title: const Text('Access Restricted'),
        ),
        body: const Center(
          child: Text(
            'Only administrators can access the Admin Panel.',
            style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
          ),
        ),
      );
    }

    if (isBoq) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.boqDashboard);
              }
            },
          ),
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: AppColors.textPrimary),
          title: const Text(
            'Manage BOQ Items',
            style: TextStyle(
              fontFamily: 'Inter',
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
        ),
        body: const ManageBoqItemsScreen(isEmbedded: true),
      );
    }

    return DefaultTabController(
      length: 10,
      initialIndex: initialIndex.clamp(0, 9),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(AppRoutes.adminDashboard),
          ),
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: AppColors.textPrimary),
          title: const Text(
            'Admin Panel',
            style: TextStyle(
              fontFamily: 'Inter',
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(72),
            child: Container(
              color: AppColors.surface,
              width: double.infinity,
              child: const TabBar(
                isScrollable: true,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primary,
                indicatorWeight: 3,
                tabs: [
                  Tab(text: 'Staff Users', icon: Icon(Icons.people_outline)),
                  Tab(text: 'Technicians', icon: Icon(Icons.engineering_outlined)),
                  Tab(text: 'Product Catalog', icon: Icon(Icons.inventory_2_outlined)),
                  Tab(text: 'PDF Templates', icon: Icon(Icons.picture_as_pdf_outlined)),
                  Tab(text: 'Manage BOQ Items', icon: Icon(Icons.format_list_bulleted_outlined)),
                  Tab(text: 'NOC Certificates', icon: Icon(Icons.verified_outlined)),
                  Tab(text: 'Company Helpline', icon: Icon(Icons.support_agent_outlined)),
                  Tab(text: 'AMC Management', icon: Icon(Icons.verified_user_outlined)),
                  Tab(text: 'Configuration', icon: Icon(Icons.settings_suggest_outlined)),
                  Tab(text: 'App Releases', icon: Icon(Icons.system_update_outlined)),
                ],
              ),
            ),
          ),
        ),
        body: const TabBarView(
          children: [
            UserManagementScreen(isEmbedded: true),
            TechniciansTabScreen(isEmbedded: true),
            ProductCatalogScreen(isEmbedded: true),
            PdfTemplateScreen(isEmbedded: true),
            ManageBoqItemsScreen(isEmbedded: true),
            NocCertificateSettingsScreen(isEmbedded: true),
            CompanyHelplineScreen(isEmbedded: true),
            AmcManagementScreen(isEmbedded: true),
            AdminConfigurationScreen(isEmbedded: true),
            AppReleaseManagementScreen(isEmbedded: true),
          ],
        ),
      ),
    );
  }
}
