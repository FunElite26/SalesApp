import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/models/user_role.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/customer_app/core/theme/app_theme.dart' as cust_theme;

import 'core/providers/theme_provider.dart';
import 'core/providers/connectivity_provider.dart';
import 'core/providers/realtime_provider.dart';
import 'core/services/offline_queue_service.dart';
import 'core/services/adaptive_notification_manager.dart';
import 'core/services/notification_service.dart';
import 'core/utils/global_click_guard.dart';
import 'core/models/profile.dart';
import 'features/quotation_generator/data/catalog_repository.dart';
import 'features/quotation_generator/providers/quotation_generator_providers.dart';
import 'features/crm/providers/crm_providers.dart';
import 'features/app_updates/screens/mandatory_update_screen.dart';
import 'features/app_updates/services/app_update_service.dart';

class IzyheatApp extends ConsumerStatefulWidget {
  const IzyheatApp({super.key});

  @override
  ConsumerState<IzyheatApp> createState() => _IzyheatAppState();
}

class _IzyheatAppState extends ConsumerState<IzyheatApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.onAppUpdateNotification = () {
      ref.read(appUpdateProvider.notifier).checkForUpdate(force: true);
    };
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.onAppUpdateNotification = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appUpdateProvider.notifier).onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep app-wide dynamic live updates active across all screens and roles
    ref.watch(realtimeSubscriptionProvider);
    // Manage device push notification registration when user is logged in
    ref.watch(fcmTokenLifecycleProvider);
    // Watch app update state for mandatory gating & optional banner
    final updateState = ref.watch(appUpdateProvider);

    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final profile = ref.watch(currentProfileProvider);
    final isCustomer = profile?.primaryRole == UserRole.customer;

    // Automatically flush queue when online status is restored
    ref.listen<bool>(isOnlineProvider, (previous, next) {
      if (next == true) {
        ref.read(offlineQueueProvider).processQueue(ref);
        ref.read(appUpdateProvider.notifier).checkForUpdate();
      }
    });

    // Reset and invalidate cached catalog settings & CRM providers on login / logout / role change
    ref.listen<Profile?>(currentProfileProvider, (previous, next) {
      if (previous?.id != next?.id || previous?.primaryRole != next?.primaryRole) {
        CatalogRepository.clearCache();
        try {
          ref.read(quotationRepositoryProvider).clearCache();
        } catch (_) {}
        ref.invalidate(quotationRepositoryProvider);
        ref.invalidate(quotationSettingsProvider);
        ref.invalidate(prospectsProvider);
        ref.invalidate(leadsProvider);
      }
    });

    return MaterialApp.router(
      title: 'IZYHEAT',
      scaffoldMessengerKey: notificationMessengerKey,
      debugShowCheckedModeBanner: false,

      theme: isCustomer
          ? cust_theme.AppTheme.lightTheme
          : AppTheme.light.copyWith(
              textTheme: GoogleFonts.interTextTheme(AppTheme.light.textTheme),
            ),
      darkTheme: isCustomer
          ? cust_theme.AppTheme.darkTheme
          : AppTheme.dark.copyWith(
              textTheme: GoogleFonts.interTextTheme(AppTheme.dark.textTheme),
            ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return ValueListenableBuilder<bool>(
          valueListenable: GlobalClickGuard.isBusyNotifier,
          builder: (context, isBusy, _) {
            if (updateState.isMandatoryBlocking) {
              return const MandatoryUpdateScreen();
            }

            return AbsorbPointer(
              absorbing: isBusy,
              child: Column(
                children: [
                  const OptionalUpdateBanner(),
                  Expanded(child: child ?? const SizedBox.shrink()),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
