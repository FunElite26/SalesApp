// lib/core/router/app_router.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/profile.dart';
import '../theme/app_theme.dart';
import 'navigation_memory.dart';

import '../../features/auth/screens/splash_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/customers/screens/customer_list_screen.dart';
import '../../features/customers/screens/customer_detail_screen.dart';
import '../../features/customers/screens/create_customer_screen.dart';
import '../../features/pipelines/screens/pipeline_list_screen.dart';
import '../../features/pipelines/screens/pipeline_detail_screen.dart';
import '../../features/quotation/screens/quotation_form_screen.dart';
import '../../features/quotation_generator/config/quotation_generator_flags.dart';
import '../../features/quotation_generator/ui/screens/quotation_history_screen.dart';
import '../../features/quotation_generator/ui/screens/quotation_form_screen.dart'
    show QuotationGeneratorFormScreen;
import '../../features/quotation_generator/ui/screens/noc_hub_screen.dart';
import '../../features/quotation_generator/ui/screens/noc_builder_screen.dart';
import '../../features/sales_order/screens/sales_order_form_screen.dart';
import '../../features/boq/screens/boq_form_screen.dart';
import '../../features/boq/screens/boq_list_screen.dart';
import '../../features/admin/screens/manage_boq_items_screen.dart';
import '../../features/factory_order/screens/factory_order_screen.dart';
import '../../features/factory_order/screens/factory_queue_screen.dart';
import '../../features/purchase_order/screens/purchase_order_screen.dart';
import '../../features/purchase_order/screens/purchase_queue_screen.dart';
import '../../features/notifications/screens/notification_center_screen.dart';
import '../../features/dashboard/screens/admin_dashboard_screen.dart';
import '../../features/reports/screens/user_activity_report_screen.dart';
import '../../features/reports/screens/customer_report_screen.dart';
import '../../features/pdf_search/screens/search_pdf_screen.dart';
import '../../features/dashboard/screens/sales_dashboard_screen.dart';
import '../../features/dashboard/screens/unified_dashboard_screen.dart';
import '../../features/admin/screens/admin_panel_screen.dart';
import '../../features/admin/screens/product_catalog_screen.dart';
import '../../features/admin/screens/inventory_screen.dart';
import '../../features/admin/screens/pdf_template_screen.dart';
import '../../features/admin/screens/add_old_customer_screen.dart';
import '../../features/admin/screens/pdf_list_hub_screen.dart';
import '../../features/amc/screens/amc_list_screen.dart';
import '../../features/amc/screens/amc_detail_screen.dart';
import '../../features/amc/screens/amc_setup_form_screen.dart';
import '../../features/daily_tasks/screens/daily_tasks_screen.dart';
import '../../features/amc/screens/service_visit_form_screen.dart';
import '../../features/amc/screens/warranty_card_screen.dart';
import '../../features/customer_app/screens/customer_dashboard_screen.dart';
import '../../features/complaints/screens/coordinator_dashboard_screen.dart';
import '../../features/complaints/screens/book_complaint_screen.dart';
import '../../features/complaints/screens/technician_dashboard_screen.dart';
import '../../features/complaints/screens/technician_tasks_screen.dart';
import '../../features/complaints/screens/assign_technician_screen.dart';
import '../../features/complaints/screens/service_history_screen.dart';
import '../../features/complaints/screens/complaint_details_screen.dart';
import '../../features/complaints/screens/complaints_list_screen.dart';
import '../../features/complaints/screens/technicians_tab_screen.dart';
import '../../features/complaints/screens/error_codes_configuration_screen.dart';
import '../../features/complaints/screens/edit_complaint_screen.dart';
import '../../features/installations/screens/installation_dashboard_screen.dart';
import '../../features/installations/screens/installations_list_screen.dart';
import '../../features/installations/screens/installation_history_screen.dart';
import '../../features/installations/screens/assign_technician_screen.dart';
import '../../features/installations/screens/book_installation_screen.dart';
import '../../features/installations/screens/installation_details_screen.dart';
import '../../features/crm/widgets/crm_shell.dart';
import '../../features/crm/screens/crm_dashboard_screen.dart';
import '../../features/crm/screens/prospects_list_screen.dart';
import '../../features/crm/screens/leads_list_screen.dart';
import '../../features/crm/screens/lead_detail_screen.dart';
import '../../features/crm/screens/crm_customers_list_screen.dart';
import '../../features/crm/screens/crm_customer_detail_screen.dart';
import '../../features/crm/screens/prospect_detail_screen.dart';
import '../models/user_role.dart';
import '../widgets/app_shell.dart';
import '../../features/project_manager/presentation/screens/pm_dashboard_screen.dart';
import '../../features/project_manager/presentation/screens/pm_project_detail_screen.dart';
import '../../features/project_manager/presentation/screens/pm_project_form_screen.dart';
import '../../features/project_manager/presentation/screens/pm_filter_screen.dart';
import '../../features/dashboard/screens/product_interests_screen.dart';
import '../../features/project_manager/presentation/screens/pm_quick_call_remark_screen.dart';
import '../../features/project_manager/presentation/screens/pm_daily_transactions_screen.dart';
import '../../features/assigned_work/presentation/screens/assigned_work_screen.dart';
import '../widgets/app_not_found_screen.dart';
import '../../features/sales_order/screens/sales_order_resolver_screen.dart';

// Customer app imports
import '../../features/customer_app/features/auth/screens/otp_screen.dart';
import '../../features/customer_app/features/dashboard/screens/main_dashboard.dart';
import '../../features/customer_app/features/bookings/screens/bookings_list_screen.dart';
import '../../features/customer_app/features/tracking/screens/live_tracking_screen.dart';
import '../../features/customer_app/features/invoices/screens/invoice_list_screen.dart';
import '../../features/customer_app/features/support/screens/support_screen.dart';
import '../../features/customer_app/features/profile/screens/profile_screen.dart';
import '../../features/customer_app/features/services/screens/amc_avail_screen.dart';
import '../../features/customer_app/features/store/screens/request_product_screen.dart';
import '../../features/customer_app/features/product/screens/product_detail_screen.dart';
import '../../features/customer_app/features/service_request/screens/service_booking_flow.dart';
import '../widgets/customer_app_shell.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

// Route names
class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String adminDashboard = '/admin/dashboard';
  static const String dashboard = adminDashboard;
  static const String salesDashboard = '/sales/dashboard';
  static const String accountsDashboard = '/accounts/dashboard';
  static const String unifiedDashboard = '/unified/dashboard';
  static const String inventory = '/inventory';
  static const String customers = '/customers';
  static const String customerDetail = '/customers/:id';
  static const String createCustomer = '/customers/new';
  static const String pipelines = '/pipelines';
  static const String pipelineDetail = '/pipelines/:id';
  static const String quotationForm = '/pipelines/:id/quotation';
  static const String salesOrderForm = '/pipelines/:id/sales-order';
  static const String boqList = '/pipelines/:id/boqs';
  static const String boqForm = '/pipelines/:id/boq';
  static const String factoryOrderForm = '/pipelines/:id/factory-order';
  static const String factoryQueue = '/factory/queue';
  static const String purchaseOrderForm = '/pipelines/:id/purchase-order';
  static const String purchaseQueue = '/purchase/queue';
  static const String notifications = '/notifications';
  static const String userManagement = '/admin/users';
  static const String productCatalog = '/admin/products';
  static const String pdfTemplates = '/admin/pdf-templates';
  static const String addOldCustomer = '/admin/add-old-customer';
  static const String amcList = '/amc';
  static const String amcDetail = '/amc/details/:id';
  static const String amcSetup = '/amc/setup';
  static const String complaintsDashboard = '/complaints/dashboard';
  static const String coordinatorDashboard = complaintsDashboard;
  static const String technicianDashboard = '/technician/dashboard';
  static const String technicianTasks = '/technician/tasks';
  static const String technicianHistory = '/technician/history';
  static const String bookComplaint = '/complaints/book';
  static const String assignTechnician = '/complaints/assign';
  static const String serviceHistory = '/complaints/history';
  static const String complaintsList = '/complaints';
  static const String installationsDashboard = '/installations/dashboard';
  static const String installationsList = '/installations';
  static const String bookInstallation = '/installations/book';
  static const String assignInstallation = '/installations/assign';
  static const String installationHistory = '/installations/history';
  static const String searchPdf = '/search-pdf';
  static const String pdfList = '/admin/pdf-list';
  static const String boqDashboard = '/boq/dashboard';
  static const String manageBoqItems = '/boq/manage-items';
  static const String dailyTasks = '/daily-tasks';
  static const String adminConfiguration = '/admin/configuration';
  static const String appReleases = '/admin/app-releases';
  static const String heatPumpQuotationHub = '/heat-pump-quotations';
  static const String heatPumpQuotationCreate = '/heat-pump-quotations/new';
  static const String nocHub = '/qg/noc';
  static const String nocBuilder = '/qg/noc/builder';
  static const String projectManager = '/pm';
  static const String pmProjectNew = '/pm/projects/new';
  static const String pmProjectDetail = '/pm/projects/:id';
  static const String pmProjectEdit = '/pm/projects/:id/edit';
  static const String pmCallRemark = '/pm/projects/:id/call-remark';
  static const String pmQuickCallRemark = '/pm/quick-call-remark';
  static const String pmFilter = '/pm/filter';
  static const String pmDailyTransactions = '/pm/daily-transactions';
  static const String productInterests = '/product-interests';
  static const String userActivityReport = '/reports/activity';
  static const String customerReport = '/reports/customer';
  static const String products = '/products';
  static const String assignedWork = '/assigned-work';

  // Helper path generators to eliminate hardcoded string concatenation bugs
  static String quotationFormPath(String pipelineId) =>
      '/pipelines/$pipelineId/quotation';
  static String salesOrderFormPath(String pipelineId) =>
      '/pipelines/$pipelineId/sales-order';
  static String boqFormPath(String pipelineId) => '/pipelines/$pipelineId/boq';
  static String factoryOrderFormPath(String pipelineId) =>
      '/pipelines/$pipelineId/factory-order';
  static String purchaseOrderFormPath(String pipelineId) =>
      '/pipelines/$pipelineId/purchase-order';
  static String pipelineDetailPath(String pipelineId) =>
      '/pipelines/$pipelineId';
  static String customerDetailPath(String customerId) =>
      '/customers/$customerId';
  static String crmLeadDetailPath(String leadId) => '/crm/leads/$leadId';
  static String crmProspectDetailPath(String prospectId) =>
      '/crm/prospects/$prospectId';
  static String crmCustomerDetailPath(String leadId) =>
      '/crm/customers/$leadId';

  /// Checks whether a given route path is any primary home/dashboard
  static bool isDashboard(String path) {
    return path == adminDashboard ||
        path == unifiedDashboard ||
        path == salesDashboard ||
        path == accountsDashboard ||
        path == complaintsDashboard ||
        path == coordinatorDashboard ||
        path == installationsDashboard ||
        path == boqDashboard ||
        path == technicianDashboard ||
        path == '/crm/dashboard';
  }
}

class _AuthChangeNotifier extends ChangeNotifier {
  _AuthChangeNotifier(Ref ref) {
    ref.listen<AsyncValue<Profile?>>(authStateProvider, (prev, next) {
      if (prev?.value != next.value) {
        notifyListeners();
      }
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = _AuthChangeNotifier(ref);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final authState = ref.read(authStateProvider);

      // Customer app routes — guarded only by the customer auth (phone OTP).
      // Do NOT apply office-login redirect here.
      final isCustomerRoute = location.startsWith('/customer') ||
          location == '/bookings' ||
          location == '/track' ||
          location == '/invoices' ||
          location == '/support' ||
          location == '/profile' ||
          location.startsWith('/product') ||
          location == '/amc_avail' ||
          location == '/request_product' ||
          location.startsWith('/service-booking');

      if (isCustomerRoute) return null;

      if (authState.isLoading && authState.value == null) return null;

      final isLoggedIn = authState.value != null;
      final isOnAuth = location == AppRoutes.login ||
          location == AppRoutes.splash ||
          location == '/otp';

      if (!isLoggedIn && !isOnAuth) {
        return AppRoutes.login;
      }

      if (isLoggedIn) {
        final profile = authState.value;
        if (profile != null) {
          if (isOnAuth) {
            return _getRoleHome(profile.primaryRole);
          }
          final bool isSuperAdmin = profile.roles.contains(UserRole.superAdmin);
          final bool isAdmin = isSuperAdmin || profile.roles.any((r) => r.isAdminEquivalent);
          final bool isManager = profile.roles.contains(UserRole.manager);
          final bool isSalesHead = profile.roles.contains(UserRole.salesHead);
          final bool isServiceHead =
              profile.roles.contains(UserRole.serviceHead);
          final bool isAdminOrManager = isAdmin || isManager;

          // Guard Direct Customer Creation: strictly Admin only (others add via CRM)
          if (location == AppRoutes.createCustomer && !isAdmin) {
            return AppRoutes.customers;
          }

          // Guard Admin screens: strictly admin (or superAdmin for /admin/app-releases)
          if (location.startsWith('/admin')) {
            if (location == AppRoutes.appReleases) {
              if (!isSuperAdmin) {
                return _getRoleHome(profile.primaryRole);
              }
            } else if (location == AppRoutes.pdfList &&
                (isAdminOrManager || isServiceHead)) {
              // Allowed for viewing pdf list
            } else if (!isAdmin) {
              return _getRoleHome(profile.primaryRole);
            }
          }

          // Guard Product Interests: strictly Admin & Sales Head (Item 4)
          if ((location == AppRoutes.productInterests ||
                  location.startsWith('/product-interests')) &&
              !isAdminOrManager &&
              !isSalesHead) {
            return _getRoleHome(profile.primaryRole);
          }

          // Guard PDF Library:
          // List PDFs: strictly admin, manager, or serviceHead
          if (location == AppRoutes.pdfList &&
              !isAdminOrManager &&
              !isServiceHead) {
            return _getRoleHome(profile.primaryRole);
          }
          // Search PDF: strictly admin, manager, salesHead, or serviceHead
          if ((location == AppRoutes.searchPdf ||
                  location.startsWith('/search-pdf')) &&
              !isAdminOrManager &&
              !isSalesHead &&
              !isServiceHead) {
            return _getRoleHome(profile.primaryRole);
          }

          // Guard pure CRM Staff (without sales or admin roles) from accessing customer screens
          if (profile.roles.contains(UserRole.crmStaff) &&
              !profile.roles.any((r) => r.isSalesOrAdmin)) {
            if (location == AppRoutes.customers ||
                location.startsWith('/customers') ||
                location.startsWith('/crm/customers')) {
              return '/crm/dashboard';
            }
          }

          // Guard Quotation Generator routes
          if (location == AppRoutes.heatPumpQuotationHub ||
              location == AppRoutes.heatPumpQuotationCreate ||
              location.startsWith('/heat-pump-quotations') ||
              location.startsWith('/quotation-generator')) {
            if (!profile.roles.any((r) => r.canCreateQuotation)) {
              return _getRoleHome(profile.primaryRole);
            }
          }

          // Guard Accounts role: access to Unified Dashboard, Project Manager, and standard operational screens
          if (profile.roles.contains(UserRole.accounts) &&
              !isAdmin &&
              !profile.roles.contains(UserRole.manager)) {
            final isAllowedAccountsRoute = location.startsWith('/accounts') ||
                location == AppRoutes.unifiedDashboard ||
                location.startsWith('/unified') ||
                location.startsWith('/pm') ||
                location.startsWith('/assigned-work') ||
                location.startsWith('/daily-tasks') ||
                location.startsWith('/notifications') ||
                location.startsWith('/reports') ||
                location.startsWith('/products') ||
                location.startsWith('/crm/prospects') ||
                location.startsWith('/customers');
            if (!isAllowedAccountsRoute) {
              return AppRoutes.unifiedDashboard;
            }
          }

          // Guard Project Manager module: strictly admin, manager, or accounts
          if (location.startsWith('/pm')) {
            final canAccess =
                profile.roles.any((r) => r.canAccessProjectManager);
            if (!canAccess) {
              return _getRoleHome(profile.primaryRole);
            }
          }

          // Guard Technician: cannot access Field Operations / Coordinator / Management screens
          final isTechUser = profile.roles.contains(UserRole.technician) &&
              !isAdminOrManager &&
              !isServiceHead &&
              !profile.roles.contains(UserRole.complaints) &&
              !profile.roles.contains(UserRole.installation);
          if (isTechUser &&
              (location == AppRoutes.complaintsDashboard ||
                  location == AppRoutes.assignTechnician ||
                  location == '/complaints/technicians' ||
                  location.startsWith('/installations') ||
                  location.startsWith('/amc') ||
                  location == AppRoutes.serviceHistory)) {
            return AppRoutes.technicianDashboard;
          }

          // Guard pure Operations (BOQ, Factory, Purchase): cannot access other CRM screens or customers, but can access prospects
          final isPureOperations = (profile.roles.contains(UserRole.boq) ||
                  profile.roles.contains(UserRole.factory) ||
                  profile.roles.contains(UserRole.purchase)) &&
              !isAdminOrManager &&
              !profile.roles.contains(UserRole.sales) &&
              !profile.roles.contains(UserRole.salesHead) &&
              !profile.roles.contains(UserRole.crmStaff) &&
              !profile.roles.contains(UserRole.serviceHead);
          if (isPureOperations &&
              location != '/crm/prospects' &&
              !location.startsWith('/crm/prospects') &&
              (location.startsWith('/crm') ||
                  location == AppRoutes.customers ||
                  location.startsWith('/customers'))) {
            return AppRoutes.unifiedDashboard;
          }
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/otp',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final phone = extra?['phone'] ?? '';
          return OTPScreen(phoneNumber: phone);
        },
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (context, state) {
          final productId = state.pathParameters['id'] ?? '';
          return ProductDetailScreen(productId: productId);
        },
      ),
      GoRoute(
        path: '/amc_avail',
        builder: (context, state) => AmcAvailScreen(
          initialProductId: state.uri.queryParameters['productId'],
          mode: state.uri.queryParameters['mode'],
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          return CustomerAppShell(child: child);
        },
        routes: [
          GoRoute(
            path: '/customer/dashboard',
            builder: (context, state) => const MainDashboard(),
          ),
          GoRoute(
            path: '/bookings',
            builder: (context, state) => const BookingsListScreen(),
          ),
          GoRoute(
            path: '/track',
            builder: (context, state) => const LiveTrackingScreen(),
          ),
          GoRoute(
            path: '/invoices',
            builder: (context, state) => const InvoiceListScreen(),
          ),
          GoRoute(
            path: '/support',
            builder: (context, state) => const SupportScreen(),
          ),
          GoRoute(
            path: '/request_product',
            builder: (context, state) => const RequestProductScreen(),
          ),
          GoRoute(
            path: '/service-booking',
            builder: (context, state) {
              final prodId = state.uri.queryParameters['productId'];
              return Scaffold(
                backgroundColor: Colors.transparent,
                body: ServiceBookingFlow(preselectedProductId: prodId),
              );
            },
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) {
          final path = state.uri.path;
          if (AppRoutes.isDashboard(path)) {
            NavigationMemory.onDashboardEntered(path);
          } else {
            NavigationMemory.onNavigateAwayFromDashboard();
          }
          return AppShell(
            currentRoute: path,
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: AppRoutes.salesDashboard,
            builder: (context, state) => const SalesDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.accountsDashboard,
            redirect: (context, state) => AppRoutes.unifiedDashboard,
          ),
          GoRoute(
            path: AppRoutes.adminDashboard,
            builder: (context, state) => const AdminDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.unifiedDashboard,
            builder: (context, state) => const UnifiedDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.customers,
            builder: (context, state) => const CustomerListScreen(),
          ),
          GoRoute(
            path: AppRoutes.pipelines,
            builder: (context, state) => const PipelineListScreen(),
          ),
          GoRoute(
            path: AppRoutes.factoryQueue,
            builder: (context, state) => FactoryQueueScreen(),
          ),
          GoRoute(
            path: AppRoutes.purchaseQueue,
            builder: (context, state) => const PurchaseQueueScreen(),
          ),
          GoRoute(
            path: AppRoutes.notifications,
            builder: (context, state) => const NotificationCenterScreen(),
          ),
          GoRoute(
            path: AppRoutes.boqDashboard,
            redirect: (context, state) => AppRoutes.unifiedDashboard,
          ),
          GoRoute(
            path: AppRoutes.manageBoqItems,
            builder: (context, state) => Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(
                title: const Text(
                  'Manage BOQ Items',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                backgroundColor: const Color(0xFF1E1B4B),
                foregroundColor: Colors.white,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.unifiedDashboard);
                    }
                  },
                ),
              ),
              body: const ManageBoqItemsScreen(isEmbedded: true),
            ),
          ),
          GoRoute(
            path: AppRoutes.userManagement,
            builder: (context, state) => const AdminPanelScreen(),
          ),
          GoRoute(
            path: AppRoutes.addOldCustomer,
            builder: (context, state) => const AddOldCustomerScreen(),
          ),
          GoRoute(
            path: AppRoutes.inventory,
            builder: (context, state) => const InventoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.searchPdf,
            builder: (context, state) => const SearchPdfScreen(),
          ),
          GoRoute(
            path: AppRoutes.pdfList,
            builder: (context, state) => const PdfListHubScreen(),
          ),
          GoRoute(
            path: AppRoutes.amcList,
            builder: (context, state) => const AmcListScreen(),
          ),
          GoRoute(
            path: AppRoutes.dailyTasks,
            builder: (context, state) => const DailyTasksScreen(),
          ),
          GoRoute(
            path: AppRoutes.heatPumpQuotationHub,
            builder: (context, state) => const QuotationHistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminConfiguration,
            builder: (context, state) =>
                const AdminPanelScreen(initialIndex: 8),
          ),
          GoRoute(
            path: AppRoutes.appReleases,
            builder: (context, state) =>
                const AdminPanelScreen(initialIndex: 9),
          ),
          GoRoute(
            path: AppRoutes.projectManager,
            builder: (context, state) => const PmDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.pmDailyTransactions,
            builder: (context, state) => const PmDailyTransactionsScreen(),
          ),
          GoRoute(
            path: AppRoutes.assignedWork,
            builder: (context, state) => const AssignedWorkScreen(),
          ),
          ShellRoute(
            builder: (context, state, child) {
              return CrmShell(
                currentRoute: state.uri.path,
                child: child,
              );
            },
            routes: [
              GoRoute(
                path: '/crm/dashboard',
                builder: (context, state) => const CrmDashboardScreen(),
              ),
              GoRoute(
                path: '/crm/prospects',
                builder: (context, state) => const ProspectsListScreen(),
              ),
              GoRoute(
                path: '/crm/prospects/:id',
                builder: (context, state) {
                  final id = state.pathParameters['id'] ?? '';
                  return ProspectDetailScreen(id: id);
                },
              ),
              GoRoute(
                path: '/crm/leads',
                builder: (context, state) => const LeadsListScreen(),
              ),
              GoRoute(
                path: '/crm/leads/:id',
                builder: (context, state) {
                  final id = state.pathParameters['id'] ?? '';
                  return LeadDetailScreen(id: id);
                },
              ),
              GoRoute(
                path: '/crm/customers',
                builder: (context, state) => const CrmCustomersListScreen(),
              ),
              GoRoute(
                path: '/crm/customers/:id',
                builder: (context, state) {
                  final id = state.pathParameters['id'] ?? '';
                  return CrmCustomerDetailScreen(leadId: id);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.complaintsDashboard,
            builder: (context, state) => const CoordinatorDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.technicianDashboard,
            builder: (context, state) => const TechnicianDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.technicianTasks,
            builder: (context, state) {
              final tabParam = state.uri.queryParameters['tab'];
              final initialTab =
                  (tabParam == 'installations' || tabParam == '1') ? 1 : 0;
              return TechnicianTasksScreen(initialTab: initialTab);
            },
          ),
          GoRoute(
            path: AppRoutes.technicianHistory,
            builder: (context, state) => const ServiceHistoryScreen(isTechnicianView: true),
          ),
          GoRoute(
            path: AppRoutes.bookComplaint,
            builder: (context, state) => const BookComplaintScreen(),
          ),
          GoRoute(
            path: AppRoutes.assignTechnician,
            builder: (context, state) => const AssignTechnicianScreen(),
          ),
          GoRoute(
            path: AppRoutes.serviceHistory,
            builder: (context, state) => const ServiceHistoryScreen(),
          ),
          GoRoute(
            path: '/complaints/technicians',
            builder: (context, state) => const TechniciansTabScreen(),
          ),
          GoRoute(
            path: AppRoutes.complaintsList,
            builder: (context, state) => const ComplaintsListScreen(),
          ),
          GoRoute(
            path: AppRoutes.installationsDashboard,
            builder: (context, state) => const InstallationDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.installationsList,
            builder: (context, state) => const InstallationsListScreen(),
          ),
          GoRoute(
            path: AppRoutes.assignInstallation,
            builder: (context, state) =>
                const AssignInstallationTechnicianScreen(),
          ),
          GoRoute(
            path: AppRoutes.installationHistory,
            builder: (context, state) => const InstallationHistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.productInterests,
            builder: (context, state) => const ProductInterestsScreen(),
          ),
          GoRoute(
            path: '/reports/activity',
            builder: (context, state) => const UserActivityReportScreen(),
          ),
          GoRoute(
            path: '/reports/customer',
            builder: (context, state) => const CustomerReportScreen(),
          ),
          GoRoute(
            path: '/products',
            builder: (context, state) =>
                const ProductCatalogScreen(isEmbedded: false),
          ),
        ],
      ),
      // Detail/Form views (Full screen)
      GoRoute(
        path: AppRoutes.pmProjectNew,
        builder: (context, state) {
          final isPurchase = state.uri.queryParameters['mode'] == 'purchase';
          return PmProjectFormScreen(isPurchase: isPurchase);
        },
      ),
      GoRoute(
        path: AppRoutes.pmProjectDetail,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final isPurchase = state.uri.queryParameters['mode'] == 'purchase';
          return PmProjectDetailScreen(id: id, isPurchase: isPurchase);
        },
      ),
      GoRoute(
        path: AppRoutes.pmProjectEdit,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final isPurchase = state.uri.queryParameters['mode'] == 'purchase';
          return PmProjectFormScreen(editId: id, isPurchase: isPurchase);
        },
      ),
      GoRoute(
        path: AppRoutes.pmCallRemark,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final isPurchase = state.uri.queryParameters['mode'] == 'purchase';
          return PmQuickCallRemarkScreen(id: id, isPurchase: isPurchase);
        },
      ),
      GoRoute(
        path: AppRoutes.pmQuickCallRemark,
        builder: (context, state) {
          final id = state.uri.queryParameters['id'] ?? '';
          final type = state.uri.queryParameters['type'];
          final isPurchase = type == 'purchase' ||
              state.uri.queryParameters['mode'] == 'purchase';
          return PmQuickCallRemarkScreen(id: id, isPurchase: isPurchase);
        },
      ),
      GoRoute(
        path: AppRoutes.pmFilter,
        builder: (context, state) => const PmFilterScreen(),
      ),
      GoRoute(
        path: AppRoutes.bookInstallation,
        builder: (context, state) => BookInstallationScreen(
          initialCustomerId: state.uri.queryParameters['customerId'],
          initialDealId: state.uri.queryParameters['dealId'],
        ),
      ),
      GoRoute(
        path: '/installations/details/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return InstallationDetailsScreen(installationId: id);
        },
      ),
      GoRoute(
        path: '/complaints/details/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ComplaintDetailsScreen(complaintId: id);
        },
      ),
      GoRoute(
        path: '/complaints/error-codes',
        builder: (context, state) => const ErrorCodesConfigurationScreen(),
      ),
      GoRoute(
        path: '/complaints/edit/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return EditComplaintScreen(complaintId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.createCustomer,
        builder: (context, state) => const CreateCustomerScreen(),
      ),
      GoRoute(
        path: AppRoutes.customerDetail,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return CustomerDetailScreen(customerId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.amcDetail,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return AmcDetailScreen(amcId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.pipelineDetail,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PipelineDetailScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.quotationForm,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return QuotationFormScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.heatPumpQuotationCreate,
        builder: (context, state) => kQgStandaloneCreateEnabled
            ? const QuotationGeneratorFormScreen()
            : const QuotationHistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.nocHub,
        builder: (context, state) => const NocHubScreen(),
      ),
      GoRoute(
        path: AppRoutes.nocBuilder,
        builder: (context, state) {
          final dealId = state.uri.queryParameters['dealId'];
          final quotationId = state.uri.queryParameters['quotationId'];
          final documentId = state.uri.queryParameters['documentId'];
          final newVersion = state.uri.queryParameters['newVersion'] == 'true';
          return NocBuilderScreen(
            dealId: dealId,
            quotationId: quotationId,
            documentId: documentId,
            newVersion: newVersion,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.salesOrderForm,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return SalesOrderFormScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.boqList,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return BoqListScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.boqForm,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final isNew = state.uri.queryParameters['isNew'] == 'true';
          final boqId = state.uri.queryParameters['boqId'];
          return BoqFormScreen(pipelineId: id, isNew: isNew, boqId: boqId);
        },
      ),
      GoRoute(
        path: AppRoutes.factoryOrderForm,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return FactoryOrderScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.purchaseOrderForm,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PurchaseOrderScreen(pipelineId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.productCatalog,
        builder: (context, state) => const ProductCatalogScreen(),
      ),
      GoRoute(
        path: AppRoutes.pdfTemplates,
        builder: (context, state) => const PdfTemplateScreen(),
      ),
      GoRoute(
        path: AppRoutes.amcSetup,
        builder: (context, state) {
          final amcId = state.uri.queryParameters['amcId'];
          final customerId = state.uri.queryParameters['customerId'];
          final productId = state.uri.queryParameters['productId'];
          final pipelineId = state.uri.queryParameters['pipelineId'];
          return AmcSetupFormScreen(
            amcId: amcId,
            customerId: customerId,
            productId: productId,
            pipelineId: pipelineId,
          );
        },
      ),
      GoRoute(
        path: '/service-visit/:customerId',
        builder: (context, state) {
          final customerId = state.pathParameters['customerId']!;
          final pipelineId = state.uri.queryParameters['pipelineId'];
          final contractId = state.uri.queryParameters['contractId'];
          return ServiceVisitFormScreen(
              customerId: customerId,
              pipelineId: pipelineId,
              contractId: contractId);
        },
      ),
      GoRoute(
        path: '/warranty/:id',
        builder: (context, state) {
          final pipelineId = state.pathParameters['id']!;
          final customerId = state.uri.queryParameters['customerId'] ?? '';
          return WarrantyCardScreen(
              pipelineId: pipelineId, customerId: customerId);
        },
      ),
      GoRoute(
        path: '/customer/dashboard',
        builder: (context, state) => const CustomerDashboardScreen(),
      ),
      // --- Aliases and Deep-link Resolvers to prevent 404s ---
      GoRoute(
        path: '/sales-orders/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return SalesOrderResolverScreen(orderOrPipelineId: id);
        },
      ),
      GoRoute(
        path: '/boq/:id',
        redirect: (context, state) {
          final id = state.pathParameters['id']!;
          return '/pipelines/$id/boq';
        },
      ),
      GoRoute(
        path: '/factory-orders/:id',
        redirect: (context, state) {
          final id = state.pathParameters['id']!;
          return '/pipelines/$id/factory-order';
        },
      ),
      GoRoute(
        path: '/purchase-orders/:id',
        redirect: (context, state) {
          final id = state.pathParameters['id']!;
          return '/pipelines/$id/purchase-order';
        },
      ),
      GoRoute(
        path: '/quotations/:id',
        redirect: (context, state) {
          final id = state.pathParameters['id']!;
          return '/pipelines/$id/quotation';
        },
      ),
      GoRoute(
        path: '/deals',
        redirect: (context, state) => AppRoutes.pipelines,
      ),
    ],
    errorBuilder: (context, state) => AppNotFoundScreen(state: state),
  );
});

String getRoleHome(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
    case UserRole.admin:
      return AppRoutes.adminDashboard;
    case UserRole.manager:
    case UserRole.salesHead:
      return AppRoutes.salesDashboard;
    case UserRole.technician:
      return AppRoutes.technicianDashboard;
    case UserRole.customer:
      return '/customer/dashboard';
    case UserRole.sales:
    case UserRole.factory:
    case UserRole.purchase:
    case UserRole.boq:
    case UserRole.serviceHead:
    case UserRole.complaints:
    case UserRole.installation:
    case UserRole.crmStaff:
    case UserRole.accounts:
      return AppRoutes.unifiedDashboard;
  }
}

String _getRoleHome(UserRole role) => getRoleHome(role);
