// lib/features/quotation_generator/providers/quotation_generator_providers.dart

import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/user_role.dart';
import '../../../core/providers/supabase_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/quotation_supabase_repository.dart';
import '../data/deal_quotations_repository.dart';
import '../data/qg_proposals_repository.dart';
import '../data/qg_settings_repository.dart';
import '../models/deal_quotation_item.dart';
import '../models/generator_company_settings.dart';
import '../models/generator_quotation.dart';
import '../models/heat_pump_model.dart';
import '../models/all_in_one_model.dart';
import '../models/pool_heat_pump_model.dart';
import '../services/quote_number_service.dart';

final quotationRepositoryProvider = Provider<QuotationSupabaseRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return QuotationSupabaseRepository(supabase);
});

final dealQuotationsRepositoryProvider = Provider<DealQuotationsRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return DealQuotationsRepository(supabase);
});

final qgProposalsRepositoryProvider = Provider<QgProposalsRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return QgProposalsRepository(supabase);
});

final qgSettingsRepositoryProvider = Provider<QgSettingsRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return QgSettingsRepository(supabase);
});

final dealQuotationsProvider = FutureProvider.autoDispose<List<DealQuotationItem>>((ref) async {
  final repo = ref.watch(dealQuotationsRepositoryProvider);
  final profile = ref.watch(currentProfileProvider);

  final isElevated = ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false) ||
      (profile?.roles.contains(UserRole.manager) ?? false) ||
      (profile?.roles.contains(UserRole.salesHead) ?? false) ||
      (profile?.primaryRole.isAdminEquivalent == true) ||
      profile?.primaryRole == UserRole.manager ||
      profile?.primaryRole == UserRole.salesHead;

  return repo.getDealQuotations(
    currentUserId: profile?.id,
    currentUserName: profile?.fullName,
    canViewAll: isElevated,
  );
});

// Backward compatibility alias
final quotationLocalRepositoryProvider = quotationRepositoryProvider;

// ─── SETTINGS PROVIDER ────────────────────────────────────────────────────────

class SettingsNotifier extends StateNotifier<AsyncValue<GeneratorCompanySettings>> {
  final QuotationSupabaseRepository _repo;

  SettingsNotifier(this._repo) : super(const AsyncValue.loading()) {
    loadSettings();
  }

  Future<void> loadSettings() async {
    try {
      final s = await _repo.getSettings();
      state = AsyncValue.data(s);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> updateSettings(GeneratorCompanySettings newSettings) async {
    await _repo.saveSettings(newSettings);
    state = AsyncValue.data(newSettings);
  }

  Future<void> saveModel(HeatPumpModel model) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = List<HeatPumpModel>.from(current.models);
    final idx = updatedModels.indexWhere((m) => m.id == model.id);
    if (idx >= 0) {
      updatedModels[idx] = model;
    } else {
      updatedModels.add(model);
    }
    final updatedSettings = current.copyWith(models: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<void> deleteModel(String id) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = current.models.where((m) => m.id != id).toList();
    final updatedSettings = current.copyWith(models: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<void> saveAllInOneModel(AllInOneModel model) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = List<AllInOneModel>.from(current.allInOneModels);
    final idx = updatedModels.indexWhere((m) => m.id == model.id);
    if (idx >= 0) {
      updatedModels[idx] = model;
    } else {
      updatedModels.add(model);
    }
    final updatedSettings = current.copyWith(allInOneModels: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<void> deleteAllInOneModel(String id) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = current.allInOneModels.where((m) => m.id != id).toList();
    final updatedSettings = current.copyWith(allInOneModels: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<void> savePoolModel(PoolHeatPumpModel model) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = List<PoolHeatPumpModel>.from(current.poolModels);
    final idx = updatedModels.indexWhere((m) => m.id == model.id);
    if (idx >= 0) {
      updatedModels[idx] = model;
    } else {
      updatedModels.add(model);
    }
    final updatedSettings = current.copyWith(poolModels: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<void> deletePoolModel(String id) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updatedModels = current.poolModels.where((m) => m.id != id).toList();
    final updatedSettings = current.copyWith(poolModels: updatedModels);
    await updateSettings(updatedSettings);
  }

  Future<int> applyDomesticImageToRange({
    required String imagePath,
    required double minKw,
    required double maxKw,
  }) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    int count = 0;
    final updatedModels = current.models.map((m) {
      if (m.displayCapacityKw >= minKw && m.displayCapacityKw <= maxKw) {
        count++;
        return m.copyWith(defaultImagePath: imagePath);
      }
      return m;
    }).toList();
    final updatedSettings = current.copyWith(models: updatedModels);
    await updateSettings(updatedSettings);
    return count;
  }

  Future<int> applyAioImageToRange({
    required String imagePath,
    required int minLtr,
    required int maxLtr,
    required bool isWallMounted,
  }) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    int count = 0;
    final updatedModels = current.allInOneModels.map((m) {
      if (m.isWallMounted == isWallMounted &&
          m.tankVolumeLitres >= minLtr &&
          m.tankVolumeLitres <= maxLtr) {
        count++;
        return m.copyWith(defaultImagePath: imagePath);
      }
      return m;
    }).toList();
    final updatedSettings = current.copyWith(allInOneModels: updatedModels);
    await updateSettings(updatedSettings);
    return count;
  }

  Future<int> applyPoolImageToRange({
    required String imagePath,
    required double minKw,
    required double maxKw,
  }) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    int count = 0;
    final updatedModels = current.poolModels.map((m) {
      if (m.capacityKw >= minKw && m.capacityKw <= maxKw) {
        count++;
        return m.copyWith(defaultImagePath: imagePath);
      }
      return m;
    }).toList();
    final updatedSettings = current.copyWith(poolModels: updatedModels);
    await updateSettings(updatedSettings);
    return count;
  }


  Future<void> setCoverImage(String? path) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updated = current.copyWith(defaultCoverImagePath: path);
    await updateSettings(updated);
  }

  Future<void> setBannerImage(String? path) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updated = current.copyWith(defaultBannerImagePath: path);
    await updateSettings(updated);
  }

  Future<void> setStampImage(String? path) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    final updated = current.copyWith(stampImagePath: path);
    await updateSettings(updated);
  }

  Future<void> setTypeImage(String type, String? path) async {
    final current = state.valueOrNull ?? await _repo.getSettings();
    GeneratorCompanySettings updated;
    switch (type) {
      case 'domestic':
        updated = current.copyWith(domesticHpImagePath: path);
        break;
      case 'allInOne':
        updated = current.copyWith(allInOneImagePath: path);
        break;
      case 'allInOneWall':
        updated = current.copyWith(allInOneWallImagePath: path);
        break;
      case 'swimmingPool':
        updated = current.copyWith(swimmingPoolImagePath: path);
        break;
      default:
        return;
    }
    await updateSettings(updated);
  }
}

final quotationSettingsProvider =
    StateNotifierProvider<SettingsNotifier, AsyncValue<GeneratorCompanySettings>>((ref) {
  final repo = ref.watch(quotationRepositoryProvider);
  return SettingsNotifier(repo);
});

// ─── QUOTATIONS HISTORY PROVIDER ──────────────────────────────────────────────

class QuotationsHistoryNotifier extends StateNotifier<AsyncValue<List<GeneratorQuotation>>> {
  final QuotationSupabaseRepository _repo;
  final String? _currentUserId;
  final String? _currentUserName;
  final bool _canViewAll;

  QuotationsHistoryNotifier(
    this._repo, {
    String? currentUserId,
    String? currentUserName,
    bool canViewAll = true,
  })  : _currentUserId = currentUserId,
        _currentUserName = currentUserName,
        _canViewAll = canViewAll,
        super(const AsyncValue.loading()) {
    loadQuotations();
  }

  Future<void> loadQuotations() async {
    try {
      final list = await _repo.getAllQuotations(
        currentUserId: _currentUserId,
        currentUserName: _currentUserName,
        canViewAll: _canViewAll,
      );
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> saveQuotation(GeneratorQuotation quotation, {Uint8List? pdfBytes}) async {
    await _repo.saveQuotation(quotation, pdfBytes: pdfBytes);
    await loadQuotations();
  }

  Future<void> deleteQuotation(String id) async {
    await _repo.deleteQuotation(id);
    await loadQuotations();
  }

  Future<GeneratorQuotation> duplicateQuotation(GeneratorQuotation q) async {
    final settings = await _repo.getSettings();
    final nextNum = await _repo.getAndIncrementNextRunningNumber();
    final now = DateTime.now();
    final newRef = QuoteNumberService.formatQuoteRef(
      prefix: settings.quotePrefix,
      date: now,
      runningNumber: nextNum,
    );

    final duplicated = q.copyWith(
      id: const Uuid().v4(),
      quoteRefNo: newRef,
      date: now,
      status: 'Draft',
      createdAt: now,
      updatedAt: now,
    );

    await _repo.saveQuotation(duplicated);
    await loadQuotations();
    return duplicated;
  }
}

final quotationsHistoryProvider =
    StateNotifierProvider<QuotationsHistoryNotifier, AsyncValue<List<GeneratorQuotation>>>((ref) {
  final repo = ref.watch(quotationRepositoryProvider);
  final profile = ref.watch(currentProfileProvider);

  final isElevated = ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false) ||
      (profile?.roles.contains(UserRole.manager) ?? false) ||
      (profile?.roles.contains(UserRole.salesHead) ?? false) ||
      (profile?.primaryRole.isAdminEquivalent == true) ||
      profile?.primaryRole == UserRole.manager ||
      profile?.primaryRole == UserRole.salesHead;

  return QuotationsHistoryNotifier(
    repo,
    currentUserId: profile?.id,
    currentUserName: profile?.fullName,
    canViewAll: isElevated,
  );
});
