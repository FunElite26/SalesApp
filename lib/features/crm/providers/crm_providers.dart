import '../../../core/models/crm_date_filter.dart';
// lib/features/crm/providers/crm_providers.dart

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/prospect_model.dart';
import '../data/models/lead_model.dart';
import '../data/models/communication_model.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/user_role.dart';
import '../../../core/providers/supabase_provider.dart';
import '../../../core/services/notification_backend_helper.dart';
import '../../auth/providers/auth_provider.dart';

// --- PROSPECTS ---

final prospectsProvider = StateNotifierProvider<ProspectsNotifier, AsyncValue<List<Prospect>>>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final profile = ref.watch(currentProfileProvider);
  final isAdminOrSalesHead = (profile?.primaryRole.isAdminEquivalent == true) ||
      profile?.primaryRole == UserRole.manager ||
      profile?.primaryRole == UserRole.salesHead ||
      ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false) ||
      (profile?.roles.contains(UserRole.salesHead) ?? false);
  return ProspectsNotifier(supabase, profile?.id, isAdminOrSalesHead, profile);
});

class ProspectsNotifier extends StateNotifier<AsyncValue<List<Prospect>>> {
  final SupabaseClient _supabase;
  final String? _userId;
  final bool _isAdmin;
  final Profile? _profile;
  RealtimeChannel? _realtimeChannel;

  CrmDateFilter _currentDateFilter = const CrmDateFilter();
  CrmDateFilter get currentDateFilter => _currentDateFilter;

  ProspectsNotifier(this._supabase, this._userId, this._isAdmin, [this._profile]) : super(const AsyncValue.loading()) {
    load();
    _initRealtime();
  }

  void _initRealtime() {
    try {
      _realtimeChannel = _supabase
          .channel('crm_prospects_realtime_${DateTime.now().millisecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'crm_prospects',
            callback: (payload) {
              load();
            },
          )
          .subscribe();
    } catch (_) {}
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> load({CrmDateFilter? dateFilter, bool refresh = false}) async {
    if (dateFilter != null) _currentDateFilter = dateFilter;
    if (refresh && !state.hasValue) state = const AsyncValue.loading();
    try {
      dynamic query = _supabase.from('crm_prospects').select();

      // Non-admins see only their own prospects or assigned to them
      if (!_isAdmin && _userId != null) {
        final isSalesStaff = _profile?.primaryRole == UserRole.sales ||
            _profile?.primaryRole == UserRole.crmStaff ||
            (_profile?.roles.contains(UserRole.sales) ?? false) ||
            (_profile?.roles.contains(UserRole.crmStaff) ?? false);
        if (isSalesStaff) {
          query = query.or('created_by.eq.$_userId,assigned_to.eq.$_userId');
        } else {
          query = query.eq('created_by', _userId);
        }
      }

      // Choice: Filter prospects by created_at (when prospect was registered into CRM)
      if (_currentDateFilter.startDate != null) {
        query = query.gte('created_at', _currentDateFilter.startDate!.toIso8601String());
      }
      if (_currentDateFilter.endDate != null) {
        query = query.lte('created_at', _currentDateFilter.endDate!.toIso8601String());
      }

      query = query.order('created_at', ascending: false);
      final List<dynamic> response = await query;
      final rawList = List<Map<String, dynamic>>.from(response);

      final userIds = <String>{};
      for (final r in rawList) {
        if (r['created_by'] != null) userIds.add(r['created_by'] as String);
        if (r['assigned_to'] != null) userIds.add(r['assigned_to'] as String);
      }

      final profileMap = <String, Map<String, dynamic>>{};
      if (userIds.isNotEmpty) {
        try {
          final profiles = await _supabase
              .from('profiles')
              .select('id, full_name, role, roles')
              .inFilter('id', userIds.toList());
          for (final p in (profiles as List)) {
            profileMap[p['id'] as String] = Map<String, dynamic>.from(p as Map);
          }
        } catch (_) {
          try {
            final profiles = await _supabase
                .from('profiles')
                .select('id, full_name')
                .inFilter('id', userIds.toList());
            for (final p in (profiles as List)) {
              profileMap[p['id'] as String] = Map<String, dynamic>.from(p as Map);
            }
          } catch (_) {}
        }
      }

      final prospects = rawList.map((json) {
        final creatorId = json['created_by'] as String?;
        final assigneeId = json['assigned_to'] as String?;
        final creatorProf = creatorId != null ? profileMap[creatorId] : null;
        final assigneeProf = assigneeId != null ? profileMap[assigneeId] : null;

        return Prospect.fromJson({
          ...json,
          'creator': creatorProf,
          'creator_name': creatorProf?['full_name'],
          'creator_role': creatorProf?['role'],
          'assignee': assigneeProf,
          'assignee_name': assigneeProf?['full_name'],
        });
      }).toList();

      if (mounted) state = AsyncValue.data(prospects);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> assignProspect({required String prospectId, required String salesUserId}) async {
    String? cleanNotes;
    try {
      final pRow = await _supabase.from('crm_prospects').select('notes').eq('id', prospectId).maybeSingle();
      if (pRow != null && pRow['notes'] != null) {
        final rawNotes = pRow['notes'] as String;
        cleanNotes = rawNotes
            .replaceAll(RegExp(r'\[REASSIGNMENT_REQUEST:[^\]]*\]'), '')
            .replaceAll(RegExp(r'\n\s*\n'), '\n')
            .trim();
      }
    } catch (_) {}

    final updateData = <String, dynamic>{
      'assigned_to': salesUserId,
      'reassignment_requested': false,
      'reassignment_reason': null,
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (cleanNotes != null) {
      updateData['notes'] = cleanNotes;
    }

    try {
      await _supabase.from('crm_prospects').update(updateData).eq('id', prospectId);
    } catch (_) {
      await _supabase.from('crm_prospects').update({
        'assigned_to': salesUserId,
        if (cleanNotes != null) 'notes': cleanNotes,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', prospectId);
    }

    try {
      String assignerName = 'Admin/Sales Head';
      if (_userId != null) {
        final p = await _supabase.from('profiles').select('full_name').eq('id', _userId).maybeSingle();
        if (p != null && p['full_name'] != null) assignerName = p['full_name'] as String;
      }

      NotificationBackendHelper.notifyUser(
        supabase: _supabase,
        userId: salesUserId,
        title: 'New Prospect Assigned',
        body: 'New prospect/lead/customer is assigned to you by $assignerName.',
        type: 'assigned',
      );
    } catch (_) {}

    await load();
  }

  Future<void> unassignProspect({required String prospectId}) async {
    final updateData = <String, dynamic>{
      'assigned_to': null,
      'reassignment_requested': false,
      'reassignment_reason': null,
      'updated_at': DateTime.now().toIso8601String(),
    };
    try {
      await _supabase.from('crm_prospects').update(updateData).eq('id', prospectId);
    } catch (_) {
      await _supabase.from('crm_prospects').update({
        'assigned_to': null,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', prospectId);
    }
    await load();
  }

  Future<void> requestTransfer({
    required String prospectId,
    String? reason,
    String? prospectName,
  }) async {
    final note = reason ?? 'Requested by salesperson';

    // 1. Update prospect record
    try {
      await _supabase.from('crm_prospects').update({
        'reassignment_requested': true,
        'reassignment_reason': note,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', prospectId);
    } catch (_) {
      try {
        final current = await _supabase.from('crm_prospects').select('notes').eq('id', prospectId).maybeSingle();
        final existingNotes = current?['notes'] as String? ?? '';
        final newNotes = '$existingNotes\n[REASSIGNMENT_REQUEST: $note]'.trim();
        await _supabase.from('crm_prospects').update({'notes': newNotes}).eq('id', prospectId);
      } catch (_) {}
    }

    // 2. Notify Admins
    try {
      final staffResponse = await _supabase.from('profiles').select('id, role, roles');
      final adminIds = <String>{};
      for (final s in (staffResponse as List? ?? [])) {
        final role = (s['role'] as String? ?? '').toLowerCase();
        final rolesList = (s['roles'] is List) ? (s['roles'] as List).map((e) => e.toString().toLowerCase()).toList() : [];
        if (role == 'admin' || role == 'manager' || role == 'sales_head' ||
            rolesList.contains('admin') || rolesList.contains('manager') || rolesList.contains('sales_head')) {
          if (s['id'] != null) adminIds.add(s['id'] as String);
        }
      }

      for (final aid in adminIds) {
        await _supabase.from('notifications').insert({
          'user_id': aid,
          'title': 'Prospect Reassignment Requested ⚠️',
          'body': 'Sales rep requested reassignment for prospect "${prospectName ?? 'Prospect'}". Reason: $note',
          'type': 'prospect_transfer_request',
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}

    await load();
  }

  Future<void> cancelReassignmentRequest({
    required String prospectId,
    String? prospectName,
  }) async {
    try {
      await _supabase.from('crm_prospects').update({
        'reassignment_requested': false,
        'reassignment_reason': 'Request Cancelled by Salesperson',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', prospectId);
    } catch (_) {
      try {
        final current = await _supabase.from('crm_prospects').select('notes').eq('id', prospectId).maybeSingle();
        final existingNotes = (current?['notes'] as String? ?? '')
            .replaceAll(RegExp(r'\[REASSIGNMENT_REQUEST:[^\]]*\]'), '')
            .trim();
        final newNotes = '$existingNotes\n[REASSIGNMENT_CANCELLED]'.trim();
        await _supabase.from('crm_prospects').update({'notes': newNotes}).eq('id', prospectId);
      } catch (_) {}
    }

    try {
      final staffResponse = await _supabase.from('profiles').select('id, role, roles');
      final adminIds = <String>{};
      for (final s in (staffResponse as List? ?? [])) {
        final role = (s['role'] as String? ?? '').toLowerCase();
        final rolesList = (s['roles'] is List) ? (s['roles'] as List).map((e) => e.toString().toLowerCase()).toList() : [];
        if (role == 'admin' || role == 'manager' || role == 'sales_head' ||
            rolesList.contains('admin') || rolesList.contains('manager') || rolesList.contains('sales_head')) {
          if (s['id'] != null) adminIds.add(s['id'] as String);
        }
      }

      for (final aid in adminIds) {
        await _supabase.from('notifications').insert({
          'user_id': aid,
          'title': 'Prospect Reassignment Cancelled ℹ️',
          'body': 'Sales rep cancelled the reassignment request for prospect "${prospectName ?? 'Prospect'}".',
          'type': 'prospect_transfer_cancelled',
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}

    await load();
  }

  static String normalizePhone(String? phone) {
    if (phone == null) return '';
    String digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  static String normalizeName(String? name) {
    if (name == null) return '';
    return name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<Map<String, dynamic>> checkDuplicate({
    required String name,
    required String phone,
    String? excludeId,
  }) async {
    try {
      final res = await _supabase.rpc('check_duplicate_prospect', params: {
        'p_name': name.trim(),
        'p_mobile': phone.trim(),
        if (excludeId != null && excludeId.isNotEmpty) 'p_exclude_id': excludeId,
      });
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return {'is_duplicate': false};
    } catch (e) {
      debugPrint('check_duplicate_prospect RPC error: $e');
      final normPhone = normalizePhone(phone);
      final normName = normalizeName(name);

      final localProspects = state.value ?? [];
      for (final p in localProspects) {
        if (excludeId != null && p.id == excludeId) continue;
        if (normPhone.isNotEmpty && normalizePhone(p.phone) == normPhone) {
          final owner = p.assignedByName ?? p.createdByName ?? 'Sales Staff';
          return {
            'is_duplicate': true,
            'duplicate_field': 'mobile',
            'existing_name': p.name,
            'existing_owner_name': owner,
            'message': 'A prospect with this mobile number already exists ("${p.name}", owned by $owner)',
          };
        }
        if (normName.isNotEmpty && normalizeName(p.name) == normName) {
          final owner = p.assignedByName ?? p.createdByName ?? 'Sales Staff';
          return {
            'is_duplicate': true,
            'duplicate_field': 'name',
            'existing_name': p.name,
            'existing_owner_name': owner,
            'message': 'A prospect with this name already exists ("${p.name}", owned by $owner)',
          };
        }
      }
      return {'is_duplicate': false};
    }
  }

  Future<Prospect?> addProspect({
    required String name,
    required String phone,
    String? email,
    String? address,
    String? gst,
    String? company,
    String source = 'Manual',
    String? notes,
  }) async {
    if (_userId == null) return null;
    try {
      // Pre-check for duplicate prospect across company
      final dupCheck = await checkDuplicate(name: name, phone: phone);
      if (dupCheck['is_duplicate'] == true) {
        throw Exception(dupCheck['message'] ?? 'A duplicate prospect already exists.');
      }
      bool isSalesOrSalesHead = _profile?.primaryRole == UserRole.sales ||
          _profile?.primaryRole == UserRole.salesHead ||
          (_profile?.roles.contains(UserRole.sales) ?? false) ||
          (_profile?.roles.contains(UserRole.salesHead) ?? false);

      if (!isSalesOrSalesHead) {
        try {
          final myProf = await _supabase.from('profiles').select('role, roles').eq('id', _userId).maybeSingle();
          if (myProf != null) {
            final r = (myProf['role'] as String? ?? '').toLowerCase();
            final roles = (myProf['roles'] is List)
                ? (myProf['roles'] as List).map((e) => e.toString().toLowerCase()).toList()
                : [];
            if (r == 'sales' || r == 'sales_head' || roles.contains('sales') || roles.contains('sales_head')) {
              isSalesOrSalesHead = true;
            }
          }
        } catch (_) {}
      }

      final data = {
        'name': name.trim(),
        'phone': phone.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
        if (gst != null && gst.trim().isNotEmpty) 'gst': gst.trim(),
        if (company != null && company.trim().isNotEmpty) 'company': company.trim(),
        'source': source,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (isSalesOrSalesHead) 'assigned_to': _userId,
        'created_by': _userId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final response = await _supabase.from('crm_prospects').insert(data).select().single();
      final newProspect = Prospect.fromJson(response);
      await load();
      return newProspect;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('23505') || errStr.contains('unique') || errStr.contains('normalized_mobile') || errStr.contains('unique_name')) {
        if (errStr.contains('mobile') || errStr.contains('phone')) {
          throw Exception('A prospect with this mobile number already exists.');
        } else {
          throw Exception('A prospect with this name already exists.');
        }
      }
      rethrow;
    }
  }

  Future<void> updateProspect({
    required String prospectId,
    String? name,
    String? phone,
    String? email,
    String? address,
    String? gst,
    String? company,
    String? source,
    String? notes,
  }) async {
    try {
      if (name != null || phone != null) {
        final current = state.value?.where((p) => p.id == prospectId).firstOrNull;
        final checkName = name ?? current?.name ?? '';
        final checkPhone = phone ?? current?.phone ?? '';

        final dupCheck = await checkDuplicate(
          name: checkName,
          phone: checkPhone,
          excludeId: prospectId,
        );
        if (dupCheck['is_duplicate'] == true) {
          throw Exception(dupCheck['message'] ?? 'A duplicate prospect already exists.');
        }
      }

      final data = <String, dynamic>{
        if (name != null) 'name': name.trim(),
        if (phone != null) 'phone': phone.trim(),
        if (email != null) 'email': email.trim(),
        if (address != null) 'address': address.trim(),
        if (gst != null) 'gst': gst.trim(),
        if (company != null) 'company': company.trim(),
        if (source != null) 'source': source,
        if (notes != null) 'notes': notes.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      };
      await _supabase.from('crm_prospects').update(data).eq('id', prospectId);
      await load();
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('23505') || errStr.contains('unique') || errStr.contains('normalized_mobile') || errStr.contains('unique_name')) {
        if (errStr.contains('mobile') || errStr.contains('phone')) {
          throw Exception('A prospect with this mobile number already exists.');
        } else {
          throw Exception('A prospect with this name already exists.');
        }
      }
      rethrow;
    }
  }

  Future<void> deleteProspect({
    required String prospectId,
    bool deleteCustomer = false,
    String? customerId,
  }) async {
    try {
      if (deleteCustomer && customerId != null && customerId.isNotEmpty) {
        try {
          await _supabase.from('customers').delete().eq('id', customerId);
        } catch (_) {}
      }

      try {
        await _supabase.from('crm_leads').delete().eq('prospect_id', prospectId);
      } catch (_) {}

      await _supabase.from('crm_prospects').delete().eq('id', prospectId);
      await load();
    } catch (e) {
      rethrow;
    }
  }

  Future<String?> convertToLead({
    required String prospectId,
    required String prospectName,
    required String contactPhone,
    required String productName,
    required double estimatedValue,
    DateTime? expectedDate,
    String? notes,
    String? capacity,
    List<Map<String, dynamic>>? components,
  }) async {
    if (_userId == null) return null;
    try {
      String? converterName;
      try {
        final p = await _supabase.from('profiles').select('full_name').eq('id', _userId).single();
        converterName = p['full_name'] as String?;
      } catch (_) {}

      // Carry forward assigned salesperson from prospect if present
      final prospectRecord = state.value?.where((p) => p.id == prospectId).firstOrNull;
      final assignedSalesperson = prospectRecord?.assignedTo;

      final leadData = {
        'prospect_id': prospectId,
        'prospect_name': prospectName,
        'contact_phone': contactPhone,
        'product_name': productName.trim(),
        'estimated_value': estimatedValue,
        if (expectedDate != null) 'expected_date': expectedDate.toIso8601String(),
        'status': 'New',
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (capacity != null && capacity.trim().isNotEmpty) 'capacity': capacity.trim(),
        if (components != null && components.isNotEmpty) 'components': components,
        if (assignedSalesperson != null) 'assigned_to': assignedSalesperson,
        'converted_by': _userId,
        if (converterName != null) 'converted_by_name': converterName,
        'created_by': _userId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final leadRes = await _supabase.from('crm_leads').insert(leadData).select().single();
      final leadId = leadRes['id'] as String;

      // Update prospect
      await _supabase.from('crm_prospects').update({
        'converted_to_lead_id': leadId,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', prospectId);

      await load();
      return leadId;
    } catch (e) {
      rethrow;
    }
  }
}

final prospectByIdProvider = Provider.family<Prospect?, String>((ref, id) {
  final prospectsAsync = ref.watch(prospectsProvider);
  return prospectsAsync.value?.where((p) => p.id == id).firstOrNull;
});

// --- LEADS ---

final leadsProvider = StateNotifierProvider<LeadsNotifier, AsyncValue<List<Lead>>>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final profile = ref.watch(currentProfileProvider);
  final isAdminOrSalesHead = (profile?.primaryRole.isAdminEquivalent == true) ||
      profile?.primaryRole == UserRole.manager ||
      profile?.primaryRole == UserRole.salesHead ||
      profile?.primaryRole == UserRole.serviceHead ||
      ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false) ||
      (profile?.roles.contains(UserRole.salesHead) ?? false) ||
      (profile?.roles.contains(UserRole.serviceHead) ?? false);
  return LeadsNotifier(supabase, profile?.id, isAdminOrSalesHead);
});

class LeadsNotifier extends StateNotifier<AsyncValue<List<Lead>>> {
  final SupabaseClient _supabase;
  final String? _userId;
  final bool _isAdmin;
  RealtimeChannel? _realtimeChannel;

  CrmDateFilter _currentDateFilter = const CrmDateFilter();
  CrmDateFilter get currentDateFilter => _currentDateFilter;

  LeadsNotifier(this._supabase, this._userId, this._isAdmin) : super(const AsyncValue.loading()) {
    load();
    _initRealtime();
  }

  void _initRealtime() {
    try {
      _realtimeChannel = _supabase
          .channel('crm_leads_realtime_${DateTime.now().millisecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'crm_leads',
            callback: (payload) {
              load();
            },
          )
          .subscribe();
    } catch (_) {}
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> load({CrmDateFilter? dateFilter, bool refresh = false}) async {
    if (dateFilter != null) _currentDateFilter = dateFilter;
    if (refresh && !state.hasValue) state = const AsyncValue.loading();
    try {
      dynamic query = _supabase.from('crm_leads').select();

      if (!_isAdmin && _userId != null) {
        query = query.or('created_by.eq.$_userId,assigned_to.eq.$_userId');
      }

      // Choice: Filter leads by created_at (when lead opportunity was created in CRM)
      if (_currentDateFilter.startDate != null) {
        query = query.gte('created_at', _currentDateFilter.startDate!.toIso8601String());
      }
      if (_currentDateFilter.endDate != null) {
        query = query.lte('created_at', _currentDateFilter.endDate!.toIso8601String());
      }

      query = query.order('created_at', ascending: false);
      final List<dynamic> response = await query;

      final userIds = <String>{};
      for (final r in response) {
        if (r['created_by'] != null) userIds.add(r['created_by'] as String);
        if (r['assigned_to'] != null) userIds.add(r['assigned_to'] as String);
      }

      Map<String, Map<String, dynamic>> profilesMap = {};
      if (userIds.isNotEmpty) {
        try {
          final profs = await _supabase
              .from('profiles')
              .select('id, full_name, role, roles')
              .inFilter('id', userIds.toList());
          for (final p in (profs as List? ?? [])) {
            profilesMap[p['id'] as String] = Map<String, dynamic>.from(p as Map);
          }
        } catch (_) {
          try {
            final profs = await _supabase
                .from('profiles')
                .select('id, full_name')
                .inFilter('id', userIds.toList());
            for (final p in (profs as List? ?? [])) {
              profilesMap[p['id'] as String] = Map<String, dynamic>.from(p as Map);
            }
          } catch (_) {}
        }
      }

      final leads = response.map((json) {
        final creatorProf = profilesMap[json['created_by']];
        final assigneeProf = profilesMap[json['assigned_to']];

        return Lead.fromJson({
          ...(json as Map<String, dynamic>),
          'creator': creatorProf,
          'creator_name': creatorProf?['full_name'],
          'assignee': assigneeProf,
          'assignee_name': assigneeProf?['full_name'],
        });
      }).toList();
      if (mounted) state = AsyncValue.data(leads);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<Lead?> addDirectLead({
    String? prospectId,
    required String prospectName,
    String? contactPhone,
    required String productName,
    required double estimatedValue,
    DateTime? expectedDate,
    String? notes,
    String? capacity,
    List<Map<String, dynamic>>? components,
  }) async {
    if (_userId == null) return null;
    try {
      // 1. Carry forward or create prospect record
      String? finalProspectId = prospectId;
      String? assignedSalesperson;

      if (finalProspectId != null && finalProspectId.trim().isNotEmpty) {
        try {
          final pRec = await _supabase
              .from('crm_prospects')
              .select('assigned_to')
              .eq('id', finalProspectId)
              .maybeSingle();
          if (pRec != null && pRec['assigned_to'] != null) {
            assignedSalesperson = pRec['assigned_to'] as String?;
          }
        } catch (_) {}
      } else if (contactPhone != null && contactPhone.trim().isNotEmpty) {
        try {
          final normContactPhone = ProspectsNotifier.normalizePhone(contactPhone);

          final existingP = await _supabase
              .from('crm_prospects')
              .select('id, assigned_to, name, phone')
              .or('normalized_mobile.eq.' + normContactPhone + ',phone.eq.' + contactPhone.trim())
              .limit(1);

          if (existingP.isNotEmpty) {
            finalProspectId = existingP.first['id'] as String;
            assignedSalesperson = existingP.first['assigned_to'] as String?;
          } else {
            // Check duplicate by name or mobile via RPC
            final dupCheck = await _supabase.rpc('check_duplicate_prospect', params: {
              'p_name': prospectName.trim(),
              'p_mobile': contactPhone.trim(),
            });

            if (dupCheck is Map && dupCheck['is_duplicate'] == true) {
              if (dupCheck['duplicate_field'] == 'mobile') {
                final pRow = await _supabase.from('crm_prospects')
                    .select('id, assigned_to')
                    .eq('normalized_mobile', normContactPhone)
                    .maybeSingle();
                if (pRow != null) {
                  finalProspectId = pRow['id'] as String;
                  assignedSalesperson = pRow['assigned_to'] as String?;
                }
              } else {
                throw Exception(dupCheck['message'] ?? 'A prospect with this name already exists.');
              }
            }

            if (finalProspectId == null) {
              final prospectRes = await _supabase.from('crm_prospects').insert({
                'name': prospectName.trim(),
                'phone': contactPhone.trim(),
                'source': 'Manual',
                'created_by': _userId,
                'created_at': DateTime.now().toIso8601String(),
                'updated_at': DateTime.now().toIso8601String(),
              }).select().single();
              finalProspectId = prospectRes['id'] as String;
            }
          }
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          if (errStr.contains('23505') || errStr.contains('unique') || errStr.contains('normalized_mobile') || errStr.contains('unique_name')) {
            if (errStr.contains('mobile') || errStr.contains('phone')) {
              throw Exception('A prospect with this mobile number already exists.');
            } else {
              throw Exception('A prospect with this name already exists.');
            }
          }
          rethrow;
        }
      }

      final leadData = {
        if (finalProspectId != null) 'prospect_id': finalProspectId,
        'prospect_name': prospectName.trim(),
        if (contactPhone != null) 'contact_phone': contactPhone.trim(),
        'product_name': productName.trim(),
        'estimated_value': estimatedValue,
        if (expectedDate != null) 'expected_date': expectedDate.toIso8601String(),
        'status': 'New',
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (capacity != null && capacity.trim().isNotEmpty) 'capacity': capacity.trim(),
        if (components != null && components.isNotEmpty) 'components': components,
        if (assignedSalesperson != null) 'assigned_to': assignedSalesperson,
        'created_by': _userId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final leadRes = await _supabase.from('crm_leads').insert(leadData).select().single();
      final newLead = Lead.fromJson(leadRes);

      if (finalProspectId != null) {
        await _supabase.from('crm_prospects').update({
          'converted_to_lead_id': newLead.id,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', finalProspectId);
      }

      await load();
      return newLead;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateStatus(String leadId, String status) async {
    try {
      await _supabase.from('crm_leads').update({
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);
      await load();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> assignLead({required String leadId, required String salesUserId}) async {
    String? cleanNotes;
    try {
      final lRow = await _supabase.from('crm_leads').select('notes').eq('id', leadId).maybeSingle();
      if (lRow != null && lRow['notes'] != null) {
        final rawNotes = lRow['notes'] as String;
        cleanNotes = rawNotes
            .replaceAll(RegExp(r'\[REASSIGNMENT_REQUEST:[^\]]*\]'), '')
            .replaceAll(RegExp(r'\n\s*\n'), '\n')
            .trim();
      }
    } catch (_) {}

    final updateData = <String, dynamic>{
      'assigned_to': salesUserId,
      'reassignment_requested': false,
      'reassignment_reason': null,
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (cleanNotes != null) {
      updateData['notes'] = cleanNotes;
    }

    try {
      await _supabase.from('crm_leads').update(updateData).eq('id', leadId);
    } catch (_) {
      await _supabase.from('crm_leads').update({
        'assigned_to': salesUserId,
        if (cleanNotes != null) 'notes': cleanNotes,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);
    }

    try {
      String assignerName = 'Admin/Sales Head';
      if (_userId != null) {
        final p = await _supabase.from('profiles').select('full_name').eq('id', _userId).maybeSingle();
        if (p != null && p['full_name'] != null) assignerName = p['full_name'] as String;
      }
      
      NotificationBackendHelper.notifyUser(
        supabase: _supabase,
        userId: salesUserId,
        title: 'New Lead Assigned',
        body: 'New prospect/lead/customer is assigned to you by $assignerName.',
        type: 'assigned',
      );
    } catch (_) {}

    await load();
  }

  Future<void> unassignLead({required String leadId}) async {
    final updateData = <String, dynamic>{
      'assigned_to': null,
      'reassignment_requested': false,
      'reassignment_reason': null,
      'updated_at': DateTime.now().toIso8601String(),
    };
    try {
      await _supabase.from('crm_leads').update(updateData).eq('id', leadId);
    } catch (_) {
      await _supabase.from('crm_leads').update({
        'assigned_to': null,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);
    }
    await load();
  }

  Future<void> requestTransfer({
    required String leadId,
    String? reason,
    String? leadName,
  }) async {
    final note = reason ?? 'Requested by salesperson';

    // 1. Update lead record
    try {
      await _supabase.from('crm_leads').update({
        'reassignment_requested': true,
        'reassignment_reason': note,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);
    } catch (_) {
      try {
        final current = await _supabase.from('crm_leads').select('notes').eq('id', leadId).maybeSingle();
        final existingNotes = current?['notes'] as String? ?? '';
        final newNotes = '$existingNotes\n[REASSIGNMENT_REQUEST: $note]'.trim();
        await _supabase.from('crm_leads').update({'notes': newNotes}).eq('id', leadId);
      } catch (_) {}
    }

    // 2. Notify Admins
    try {
      final staffResponse = await _supabase.from('profiles').select('id, role, roles');
      final adminIds = <String>{};
      for (final s in (staffResponse as List? ?? [])) {
        final role = (s['role'] as String? ?? '').toLowerCase();
        final rolesList = (s['roles'] is List) ? (s['roles'] as List).map((e) => e.toString().toLowerCase()).toList() : [];
        if (role == 'admin' || role == 'manager' || role == 'sales_head' ||
            rolesList.contains('admin') || rolesList.contains('manager') || rolesList.contains('sales_head')) {
          if (s['id'] != null) adminIds.add(s['id'] as String);
        }
      }

      for (final aid in adminIds) {
        await _supabase.from('notifications').insert({
          'user_id': aid,
          'title': 'Lead Reassignment Requested ⚠️',
          'body': 'Sales rep requested reassignment for lead "${leadName ?? 'Lead'}". Reason: $note',
          'type': 'lead_transfer_request',
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}

    await load();
  }

  Future<void> cancelTransfer({
    required String leadId,
    String? leadName,
  }) async {
    try {
      await _supabase.from('crm_leads').update({
        'reassignment_requested': false,
        'reassignment_reason': 'Request Cancelled by Salesperson',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);
    } catch (_) {
      try {
        final current = await _supabase.from('crm_leads').select('notes').eq('id', leadId).maybeSingle();
        final existingNotes = (current?['notes'] as String? ?? '')
            .replaceAll(RegExp(r'\[REASSIGNMENT_REQUEST:[^\]]*\]'), '')
            .trim();
        final newNotes = '$existingNotes\n[REASSIGNMENT_CANCELLED]'.trim();
        await _supabase.from('crm_leads').update({'notes': newNotes}).eq('id', leadId);
      } catch (_) {}
    }

    try {
      final staffResponse = await _supabase.from('profiles').select('id, role, roles');
      final adminIds = <String>{};
      for (final s in (staffResponse as List? ?? [])) {
        final role = (s['role'] as String? ?? '').toLowerCase();
        final rolesList = (s['roles'] is List) ? (s['roles'] as List).map((e) => e.toString().toLowerCase()).toList() : [];
        if (role == 'admin' || role == 'manager' || role == 'sales_head' ||
            rolesList.contains('admin') || rolesList.contains('manager') || rolesList.contains('sales_head')) {
          if (s['id'] != null) adminIds.add(s['id'] as String);
        }
      }

      for (final aid in adminIds) {
        await _supabase.from('notifications').insert({
          'user_id': aid,
          'title': 'Lead Reassignment Cancelled ℹ️',
          'body': 'Sales rep cancelled the reassignment request for lead "${leadName ?? 'Lead'}".',
          'type': 'lead_transfer_cancelled',
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}

    await load();
  }

  Future<void> updateLead({
    required String leadId,
    String? prospectId,
    String? prospectName,
    String? contactPhone,
    String? productName,
    double? estimatedValue,
    DateTime? expectedDate,
    String? status,
    String? notes,
    String? capacity,
    List<Map<String, dynamic>>? components,
    DateTime? reminderDate,
    String? reminderNote,
  }) async {
    final data = <String, dynamic>{
      if (prospectId != null) 'prospect_id': prospectId,
      if (prospectName != null) 'prospect_name': prospectName.trim(),
      if (contactPhone != null) 'contact_phone': contactPhone.trim(),
      if (productName != null) 'product_name': productName.trim(),
      if (estimatedValue != null) 'estimated_value': estimatedValue,
      if (expectedDate != null) 'expected_date': expectedDate.toIso8601String(),
      if (status != null) 'status': status,
      if (notes != null) 'notes': notes.trim(),
      if (capacity != null) 'capacity': capacity.trim(),
      if (components != null) 'components': components,
      if (reminderDate != null) 'reminder_date': reminderDate.toUtc().toIso8601String(),
      if (reminderNote != null) 'reminder_note': reminderNote.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (estimatedValue != null) {
      final currentLeads = state.value ?? [];
      final existingLead = currentLeads.where((l) => l.id == leadId).firstOrNull;
      if (existingLead != null &&
          existingLead.estimatedValue != estimatedValue &&
          existingLead.status != 'Won' &&
          existingLead.status != 'Lost') {
        data['status'] = 'Negotiating';
      }
    }

    await _supabase.from('crm_leads').update(data).eq('id', leadId);
    await load();
  }

  Future<void> setReminder({
    required String leadId,
    required DateTime reminderDate,
    String? reminderNote,
  }) async {
    final utcDate = reminderDate.toUtc();
    await _supabase.from('crm_leads').update({
      'reminder_date': utcDate.toIso8601String(),
      if (reminderNote != null) 'reminder_note': reminderNote.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', leadId);
    await load();
  }

  Future<void> addReminder({
    required String leadId,
    required DateTime reminderDate,
    String? reminderNote,
  }) async {
    final utcDate = reminderDate.toUtc();
    final newReminder = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'date_time': utcDate.toIso8601String(),
      'note': reminderNote?.trim() ?? '',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

    final currentLeads = state.value ?? [];
    final currentLead = currentLeads.where((l) => l.id == leadId).firstOrNull;
    final List<dynamic> currentReminders = currentLead?.reminders != null
        ? List<dynamic>.from(currentLead!.reminders)
        : [];
    currentReminders.add(newReminder);

    await _supabase.from('crm_leads').update({
      'reminders': currentReminders,
      'reminder_date': utcDate.toIso8601String(),
      if (reminderNote != null) 'reminder_note': reminderNote.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', leadId);
    await load();
  }

  Future<void> deleteReminder({
    required String leadId,
    required String reminderId,
  }) async {
    final currentLeads = state.value ?? [];
    final currentLead = currentLeads.where((l) => l.id == leadId).firstOrNull;
    final List<dynamic> currentReminders = currentLead?.reminders != null
        ? List<dynamic>.from(currentLead!.reminders)
        : [];
    currentReminders.removeWhere((r) => r is Map && r['id'] == reminderId);

    DateTime? nextDate;
    String? nextNote;
    for (final r in currentReminders) {
      if (r is Map && r['date_time'] != null) {
        final d = DateTime.tryParse(r['date_time'].toString());
        if (d != null && (nextDate == null || d.isBefore(nextDate))) {
          nextDate = d;
          nextNote = r['note']?.toString();
        }
      }
    }

    await _supabase.from('crm_leads').update({
      'reminders': currentReminders,
      'reminder_date': nextDate?.toIso8601String(),
      'reminder_note': nextNote,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', leadId);
    await load();
  }

  Future<void> deleteLead({
    required String leadId,
    bool deleteCustomer = false,
    String? customerId,
  }) async {
    try {
      if (deleteCustomer && customerId != null && customerId.isNotEmpty) {
        try {
          await _supabase.from('customers').delete().eq('id', customerId);
        } catch (_) {}
      }

      try {
        await _supabase.from('crm_communications').delete().eq('lead_id', leadId);
      } catch (_) {}

      try {
        await _supabase.from('quotations').delete().eq('lead_id', leadId);
      } catch (_) {}

      // Reset converted_to_lead_id on any prospect linked to this lead
      try {
        await _supabase
            .from('crm_prospects')
            .update({'converted_to_lead_id': null})
            .eq('converted_to_lead_id', leadId);
      } catch (_) {}

      await _supabase.from('crm_leads').delete().eq('id', leadId);
      await load();
    } catch (e) {
      rethrow;
    }
  }

  Future<String?> convertToCustomer({
    required String leadId,
    required String customerName,
    required String phone,
    String? email,
    String? address,
    String? gstNumber,
    String? notes,
  }) async {
    if (_userId == null) return null;
    try {
      // Get current user's full name
      String? staffName;
      try {
        final prof = await _supabase.from('profiles').select('full_name').eq('id', _userId).maybeSingle();
        staffName = prof?['full_name'] as String?;
      } catch (_) {}

      // Find current lead for assignee
      final currentLead = (state.value ?? []).where((l) => l.id == leadId).firstOrNull;

      // 1. Check if customer already exists by phone to avoid duplicates
      String customerId;
      final existingCustRes = await _supabase
          .from('customers')
          .select('id, address, email, gst_number, notes')
          .eq('phone', phone.trim())
          .limit(1);

      if (existingCustRes.isNotEmpty) {
        final existing = existingCustRes.first;
        customerId = existing['id'] as String;

        // Backfill any newly provided fields if empty on existing customer
        final updates = <String, dynamic>{
          'updated_at': DateTime.now().toIso8601String(),
        };
        if ((existing['address'] == null || (existing['address'] as String).isEmpty) &&
            address != null && address.trim().isNotEmpty) {
          updates['address'] = address.trim();
        }
        if ((existing['email'] == null || (existing['email'] as String).isEmpty) &&
            email != null && email.trim().isNotEmpty) {
          updates['email'] = email.trim();
        }
        if ((existing['gst_number'] == null || (existing['gst_number'] as String).isEmpty) &&
            gstNumber != null && gstNumber.trim().isNotEmpty) {
          updates['gst_number'] = gstNumber.trim();
        }
        if (updates.length > 1) {
          try {
            await _supabase.from('customers').update(updates).eq('id', customerId);
          } catch (_) {}
        }
      } else {
        final customerData = {
          'customer_name': customerName.trim(),
          'company_name': customerName.trim(),
          'contact_person': customerName.trim(),
          'phone': phone.trim(),
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
          if (gstNumber != null && gstNumber.trim().isNotEmpty) 'gst_number': gstNumber.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          'created_by': _userId,
          if (currentLead?.assignedTo != null) 'assigned_to': currentLead!.assignedTo,
          'converted_by': _userId,
          'converted_by_name': staffName ?? 'Staff',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        };

        final custRes = await _supabase.from('customers').insert(customerData).select().single();
        customerId = custRes['id'] as String;

        // Ensure customer_profiles does not store synthetic/random emails when email is omitted
        try {
          final cleanEmail = (email != null && email.trim().isNotEmpty) ? email.trim() : null;
          await _supabase
              .from('customer_profiles')
              .update({'email': cleanEmail})
              .eq('phone', phone.trim());
        } catch (_) {}
      }

      // 2. Lookup product_id intelligently (matching base product name to avoid defaulting to Boom Barrier)
      String? productId;
      final rawProductName = currentLead?.productName.trim() ?? '';
      if (rawProductName.isNotEmpty) {
        try {
          final allProdsRes = await _supabase.from('products').select('id, name, base_specs');
          final allProds = (allProdsRes as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

          // A) Exact name match
          for (final p in allProds) {
            final pName = (p['name'] as String? ?? '').trim();
            if (pName.toLowerCase() == rawProductName.toLowerCase()) {
              productId = p['id'] as String;
              break;
            }
          }

          // B) Base product name match (e.g. "Heat Pump - 8KW" -> base name "Heat Pump")
          if (productId == null && rawProductName.contains(' - ')) {
            final baseName = rawProductName.split(' - ').first.trim().toLowerCase();
            for (final p in allProds) {
              final pName = (p['name'] as String? ?? '').trim().toLowerCase();
              if (pName == baseName || baseName.contains(pName) || pName.contains(baseName)) {
                productId = p['id'] as String;
                break;
              }
            }
          }

          // C) Multi-product comma list (e.g. "Heat Pump - 8kW, Tank 500L") -> match first component
          if (productId == null && rawProductName.contains(',')) {
            final firstPart = rawProductName.split(',').first.trim();
            final baseFirst = firstPart.split(' - ').first.trim().toLowerCase();
            for (final p in allProds) {
              final pName = (p['name'] as String? ?? '').trim().toLowerCase();
              if (pName == baseFirst || baseFirst.contains(pName) || pName.contains(baseFirst)) {
                productId = p['id'] as String;
                break;
              }
            }
          }

          // D) Substring / token matching
          if (productId == null) {
            final lowerRaw = rawProductName.toLowerCase();
            for (final p in allProds) {
              final pName = (p['name'] as String? ?? '').trim().toLowerCase();
              if (lowerRaw.contains(pName) || pName.contains(lowerRaw)) {
                productId = p['id'] as String;
                break;
              }
            }
          }

          // E) Check linked_items in base_specs (items treated as products)
          if (productId == null) {
            final lowerRaw = rawProductName.toLowerCase();
            for (final p in allProds) {
              final specs = p['base_specs'] as Map<String, dynamic>? ?? {};
              final linkedList = (specs['linked_items'] as List?)
                      ?.map((e) => e.toString().toLowerCase())
                      .toList() ??
                  [];
              for (final item in linkedList) {
                if (item == lowerRaw || lowerRaw.contains(item) || item.contains(lowerRaw)) {
                  productId = p['id'] as String;
                  break;
                }
              }
              if (productId != null) break;
            }
          }
        } catch (_) {}
      }

      // If still not matched, fallback only if absolutely necessary
      if (productId == null) {
        try {
          final firstProd = await _supabase.from('products').select('id').limit(1);
          if (firstProd.isNotEmpty) {
            productId = firstProd.first['id'] as String;
          }
        } catch (_) {}
      }

      // 3. Check if a quotation was actually generated for this lead
      String? quotationIdToLink;
      try {
        final quots = await _supabase
            .from('quotations')
            .select('id')
            .eq('lead_id', leadId)
            .order('revision', ascending: false)
            .limit(1);
        if (quots.isNotEmpty) {
          quotationIdToLink = quots.first['id'] as String;
        }
      } catch (_) {}

      // If no quotation was generated in the lead, start deal at Step 1 ('quotation')
      final String initialStep = quotationIdToLink != null ? 'sales_order' : 'quotation';

      // 4. Auto-create Deal in sales_pipelines with current creation timestamp
      String? pipelineId;
      if (productId != null) {
        try {
          List<Map<String, dynamic>>? steps;
          try {
            final wfRes = await _supabase
                .from('workflow_templates')
                .select('steps')
                .eq('product_id', productId)
                .maybeSingle();
            if (wfRes != null && wfRes['steps'] is List) {
              steps = List<Map<String, dynamic>>.from(
                  (wfRes['steps'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
            }
          } catch (_) {}

          final nowIso = DateTime.now().toIso8601String();
          final pipelineRes = await _supabase.from('sales_pipelines').insert({
            'customer_id': customerId,
            'product_id': productId,
            'created_by': _userId,
            'current_step': initialStep,
            'status': 'in_progress',
            if (steps != null) 'steps_config': steps,
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
            'created_at': nowIso,
            'updated_at': nowIso,
          }).select().single();
          pipelineId = pipelineRes['id'] as String;
        } catch (e) {
          debugPrint('Error inserting sales_pipelines on lead conversion: $e');
        }
      }

      if (pipelineId != null) {
        NotificationBackendHelper.notifyRoles(
          supabase: _supabase,
          roles: const ['boq', 'factory', 'purchase'],
          title: 'New Deal Added',
          body: 'Recent deal added for product: ${currentLead?.productName ?? "Product"}.',
          type: 'assigned',
          relatedPipelineId: pipelineId,
        );
      }

      // 5. Link quotation to deal if one existed & set order_date to current date
      if (quotationIdToLink != null) {
        try {
          final nowIso = DateTime.now().toIso8601String();
          await _supabase.from('quotations').update({
            'is_final': true,
            'status': 'confirmed',
            'order_date': nowIso,
            if (pipelineId != null) 'pipeline_id': pipelineId,
            if (productId != null) 'product_id': productId,
            'updated_at': nowIso,
          }).eq('id', quotationIdToLink);
        } catch (_) {}
      }

      // 5. Update lead status to 'Won' and set converted_to_customer_id, converted_by, converted_by_name
      await _supabase.from('crm_leads').update({
        'status': 'Won',
        'converted_to_customer_id': customerId,
        'converted_by': _userId,
        'converted_by_name': staffName ?? 'Staff',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', leadId);

      await load();
      return customerId;
    } catch (e) {
      rethrow;
    }
  }
}

final leadByIdProvider = Provider.family<Lead?, String>((ref, id) {
  final leadsAsync = ref.watch(leadsProvider);
  return leadsAsync.value?.where((l) => l.id == id).firstOrNull;
});

// --- COMMUNICATIONS (FOR LEADS ONLY) ---

final leadCommunicationsProvider = StateNotifierProvider.family<LeadCommunicationsNotifier, AsyncValue<List<Communication>>, String>((ref, leadId) {
  final supabase = ref.watch(supabaseClientProvider);
  final profile = ref.watch(currentProfileProvider);
  return LeadCommunicationsNotifier(supabase, leadId, profile?.id, profile?.fullName);
});

class LeadCommunicationsNotifier extends StateNotifier<AsyncValue<List<Communication>>> {
  final SupabaseClient _supabase;
  final String leadId;
  final String? _userId;
  final String? _userName;

  LeadCommunicationsNotifier(this._supabase, this.leadId, this._userId, [this._userName]) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    try {
      List<dynamic> response;
      try {
        response = await _supabase
            .from('crm_communications')
            .select('*, profiles:logged_by(full_name)')
            .eq('lead_id', leadId)
            .order('created_at', ascending: false);
      } catch (_) {
        response = await _supabase
            .from('crm_communications')
            .select('*')
            .eq('lead_id', leadId)
            .order('created_at', ascending: false);
      }

      var logs = response.map((json) => Communication.fromJson(json as Map<String, dynamic>)).toList();

      // Resolve missing names directly from profiles table
      final missingUserIds = logs
          .where((l) => (l.loggedByName == null || l.loggedByName!.isEmpty) && l.loggedBy.isNotEmpty)
          .map((l) => l.loggedBy)
          .toSet()
          .toList();

      if (missingUserIds.isNotEmpty) {
        try {
          final profileRows = await _supabase
              .from('profiles')
              .select('id, full_name')
              .filter('id', 'in', missingUserIds);

          final Map<String, String> nameMap = {};
          for (final row in profileRows) {
            final pid = row['id']?.toString();
            final pname = row['full_name']?.toString();
            if (pid != null && pname != null && pname.trim().isNotEmpty) {
              nameMap[pid] = pname.trim();
            }
          }

          if (nameMap.isNotEmpty) {
            logs = logs.map((l) {
              if (l.loggedByName == null || l.loggedByName!.isEmpty) {
                final found = nameMap[l.loggedBy];
                if (found != null) {
                  return l.copyWith(loggedByName: found);
                }
              }
              return l;
            }).toList();
          }
        } catch (_) {}
      }

      state = AsyncValue.data(logs);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> logCommunication({
    required String type,
    required String summary,
  }) async {
    if (_userId == null) return;
    try {
      final data = {
        'lead_id': leadId,
        'type': type,
        'summary': summary.trim(),
        'logged_by': _userId,
        'created_at': DateTime.now().toIso8601String(),
      };

      try {
        if (_userName != null && _userName.isNotEmpty) {
          final dataWithName = Map<String, dynamic>.from(data);
          dataWithName['logged_by_name'] = _userName;
          await _supabase.from('crm_communications').insert(dataWithName);
        } else {
          await _supabase.from('crm_communications').insert(data);
        }
      } catch (_) {
        // Fallback if logged_by_name column is not in crm_communications schema
        await _supabase.from('crm_communications').insert(data);
      }

      // Auto-update lead status to 'In Progress' if currently 'New'
      try {
        final leadRes = await _supabase.from('crm_leads').select('status').eq('id', leadId).maybeSingle();
        if (leadRes != null && leadRes['status'] == 'New') {
          await _supabase.from('crm_leads').update({
            'status': 'In Progress',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', leadId);
        }
      } catch (_) {}
      await load();
    } catch (e) {
      rethrow;
    }
  }
}

// --- SOURCES ---
final crmSourcesProvider = StateNotifierProvider<CrmSourcesNotifier, AsyncValue<List<String>>>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return CrmSourcesNotifier(supabase);
});

class CrmSourcesNotifier extends StateNotifier<AsyncValue<List<String>>> {
  final SupabaseClient _supabase;
  static const List<String> defaultSources = [
    'Cold Call',
    'Exhibition',
    'IndiaMart',
    'JustDial',
    'Manual',
    'Referral',
    'Social Media',
    'Walk-in',
    'Website',
    'WhatsApp',
  ];

  CrmSourcesNotifier(this._supabase) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load({bool refresh = false}) async {
    if (refresh) state = const AsyncValue.loading();
    try {
      final res = await _supabase
          .from('crm_sources')
          .select('name')
          .order('name');
      final list = (res as List)
          .map((r) => r['name'] as String)
          .where((n) => n.trim().isNotEmpty)
          .toList();
      if (list.isEmpty) {
        for (final s in defaultSources) {
          try {
            await _supabase.from('crm_sources').insert({'name': s});
          } catch (_) {}
        }
        state = const AsyncValue.data(defaultSources);
      } else {
        state = AsyncValue.data(list);
      }
    } catch (e) {
      state = const AsyncValue.data(defaultSources);
    }
  }

  Future<void> addSource(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await _supabase.from('crm_sources').insert({'name': trimmed});
    } catch (_) {}
    await load();
  }

  Future<void> updateSource(String oldName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    try {
      await _supabase.from('crm_sources').update({'name': trimmed}).eq('name', oldName);
    } catch (_) {}
    await load();
  }

  Future<void> deleteSource(String name) async {
    try {
      await _supabase.from('crm_sources').delete().eq('name', name);
    } catch (_) {}
    await load();
  }
}

// --- INTERACTION TYPES ---
final crmInteractionTypesProvider = StateNotifierProvider<CrmInteractionTypesNotifier, AsyncValue<List<String>>>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return CrmInteractionTypesNotifier(supabase);
});

class CrmInteractionTypesNotifier extends StateNotifier<AsyncValue<List<String>>> {
  final SupabaseClient _supabase;
  static const List<String> defaultTypes = [
    'Call',
    'WhatsApp',
    'Email',
    'Meeting',
    'Note',
    'Site Visit',
    'Demo',
  ];

  CrmInteractionTypesNotifier(this._supabase) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load({bool refresh = false}) async {
    if (refresh) state = const AsyncValue.loading();
    try {
      final res = await _supabase
          .from('crm_interaction_types')
          .select('name')
          .order('name');
      final list = (res as List)
          .map((r) => r['name'] as String)
          .where((n) => n.trim().isNotEmpty)
          .toList();
      if (list.isEmpty) {
        for (final t in defaultTypes) {
          try {
            await _supabase.from('crm_interaction_types').insert({'name': t});
          } catch (_) {}
        }
        state = const AsyncValue.data(defaultTypes);
      } else {
        state = AsyncValue.data(list);
      }
    } catch (e) {
      state = const AsyncValue.data(defaultTypes);
    }
  }

  Future<void> addType(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await _supabase.from('crm_interaction_types').insert({'name': trimmed});
    } catch (_) {}
    await load();
  }

  Future<void> updateType(String oldName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    try {
      await _supabase.from('crm_interaction_types').update({'name': trimmed}).eq('name', oldName);
    } catch (_) {}
    await load();
  }

  Future<void> deleteType(String name) async {
    try {
      await _supabase.from('crm_interaction_types').delete().eq('name', name);
    } catch (_) {}
    await load();
  }
}

/// Metadata for quotations linked to CRM leads
class LeadQuotationMeta {
  final String quotationId;
  final String quotationNumber;
  final DateTime? quotationDate;
  final DateTime? approvalDate;
  final String status;
  final String? approverName;
  final double grandTotal;

  const LeadQuotationMeta({
    required this.quotationId,
    required this.quotationNumber,
    this.quotationDate,
    this.approvalDate,
    this.status = 'draft',
    this.approverName,
    this.grandTotal = 0.0,
  });

  bool get isApproved => status == 'confirmed' || approvalDate != null;
  bool get isPendingApproval => status == 'pending_approval';
  bool get isRejected => status == 'rejected';
}

/// Provider to get a map of lead ID -> latest quotation metadata (dates, approval, number, status)
final leadQuotationsMetaMapProvider = FutureProvider<Map<String, LeadQuotationMeta>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  try {
    dynamic res;
    try {
      res = await supabase
          .from('quotations')
          .select('id, lead_id, quotation_number, order_date, created_at, approved_at, confirmed_at, status, grand_total, revision, approver:profiles!quotations_approved_by_fkey(full_name)')
          .not('lead_id', 'is', null)
          .order('revision', ascending: false)
          .order('created_at', ascending: false);
    } catch (_) {
      res = await supabase
          .from('quotations')
          .select('id, lead_id, quotation_number, order_date, created_at, approved_at, confirmed_at, status, grand_total, revision')
          .not('lead_id', 'is', null)
          .order('revision', ascending: false)
          .order('created_at', ascending: false);
    }

    final map = <String, LeadQuotationMeta>{};
    for (final row in (res as List)) {
      final leadId = row['lead_id'] as String?;
      if (leadId == null || leadId.isEmpty) continue;
      if (!map.containsKey(leadId)) {
        final qDate = row['order_date'] != null
            ? DateTime.tryParse(row['order_date'].toString())?.toLocal()
            : DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal();
        final aDate = row['approved_at'] != null
            ? DateTime.tryParse(row['approved_at'].toString())?.toLocal()
            : (row['confirmed_at'] != null
                ? DateTime.tryParse(row['confirmed_at'].toString())?.toLocal()
                : null);
        final approverMap = row['approver'] as Map<String, dynamic>?;

        map[leadId] = LeadQuotationMeta(
          quotationId: row['id'] as String? ?? '',
          quotationNumber: row['quotation_number'] as String? ?? '',
          quotationDate: qDate,
          approvalDate: aDate,
          status: row['status'] as String? ?? 'draft',
          approverName: approverMap?['full_name'] as String?,
          grandTotal: (row['grand_total'] is num) ? (row['grand_total'] as num).toDouble() : 0.0,
        );
      }
    }
    return map;
  } catch (e) {
    debugPrint('Error fetching lead quotations meta: $e');
    return <String, LeadQuotationMeta>{};
  }
});

/// Provider to get the set of lead IDs that currently have quotations awaiting approval.
final leadsWithPendingQuotationApprovalProvider =
    FutureProvider<Set<String>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  try {
    final res = await supabase
        .from('quotations')
        .select('lead_id')
        .eq('status', 'pending_approval');
    final set = <String>{};
    for (final row in (res as List)) {
      final leadId = row['lead_id'] as String?;
      if (leadId != null && leadId.isNotEmpty) {
        set.add(leadId);
      }
    }
    return set;
  } catch (e) {
    debugPrint('Error fetching pending quotation approvals: $e');
    return <String>{};
  }
});

/// Provider to get the set of lead IDs that currently have approved/confirmed quotations.
final leadsWithApprovedQuotationProvider =
    FutureProvider<Set<String>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  try {
    // In DB, approved quotations have status 'confirmed' or approved_at is not null
    final res = await supabase
        .from('quotations')
        .select('lead_id, status, approved_at')
        .or('status.eq.confirmed,approved_at.not.is.null');
    final set = <String>{};
    for (final row in (res as List)) {
      final leadId = row['lead_id'] as String?;
      if (leadId != null && leadId.isNotEmpty) {
        set.add(leadId);
      }
    }
    return set;
  } catch (e) {
    debugPrint('Error fetching approved quotation leads: $e');
    return <String>{};
  }
});

/// Provider to get the set of lead IDs that currently have rejected quotations.
final leadsWithRejectedQuotationProvider =
    FutureProvider<Set<String>>((ref) async {
  final supabase = ref.watch(supabaseClientProvider);
  try {
    final res = await supabase
        .from('quotations')
        .select('lead_id')
        .eq('status', 'rejected');
    final set = <String>{};
    for (final row in (res as List)) {
      final leadId = row['lead_id'] as String?;
      if (leadId != null && leadId.isNotEmpty) {
        set.add(leadId);
      }
    }
    return set;
  } catch (e) {
    debugPrint('Error fetching rejected quotation leads: $e');
    return <String>{};
  }
});


// --- CRM WON CUSTOMERS PROVIDER ---

final crmWonCustomersProvider = StateNotifierProvider<CrmWonCustomersNotifier, AsyncValue<List<Lead>>>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final profile = ref.watch(currentProfileProvider);
  final isAdminOrSalesHead = (profile?.primaryRole.isAdminEquivalent == true) ||
      profile?.primaryRole == UserRole.manager ||
      profile?.primaryRole == UserRole.salesHead ||
      profile?.primaryRole == UserRole.serviceHead ||
      ((profile?.roles.any((r) => r.isAdminEquivalent) == true) ?? false) ||
      (profile?.roles.contains(UserRole.salesHead) ?? false) ||
      (profile?.roles.contains(UserRole.serviceHead) ?? false);
  return CrmWonCustomersNotifier(supabase, profile?.id, isAdminOrSalesHead);
});

class CrmWonCustomersNotifier extends StateNotifier<AsyncValue<List<Lead>>> {
  final SupabaseClient _supabase;
  final String? _userId;
  final bool _isAdmin;
  RealtimeChannel? _realtimeChannel;

  CrmDateFilter _currentDateFilter = const CrmDateFilter();
  CrmDateFilter get currentDateFilter => _currentDateFilter;

  CrmWonCustomersNotifier(this._supabase, this._userId, this._isAdmin) : super(const AsyncValue.loading()) {
    load();
    _initRealtime();
  }

  void _initRealtime() {
    try {
      _realtimeChannel = _supabase
          .channel('crm_won_customers_realtime_')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'crm_leads',
            callback: (payload) {
              load();
            },
          )
          .subscribe();
    } catch (_) {}
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> load({CrmDateFilter? dateFilter, bool refresh = false}) async {
    if (dateFilter != null) _currentDateFilter = dateFilter;
    if (refresh && !state.hasValue) state = const AsyncValue.loading();
    try {
      dynamic query = _supabase.from('crm_leads').select().or('status.eq.Won,converted_to_customer_id.not.is.null');

      if (!_isAdmin && _userId != null) {
        query = query.or('created_by.eq.$_userId,assigned_to.eq.$_userId');
      }

      // Choice: Filter converted customers by updated_at (date the deal was won/converted)
      if (_currentDateFilter.startDate != null) {
        query = query.gte('updated_at', _currentDateFilter.startDate!.toIso8601String());
      }
      if (_currentDateFilter.endDate != null) {
        query = query.lte('updated_at', _currentDateFilter.endDate!.toIso8601String());
      }

      query = query.order('updated_at', ascending: false);
      final List<dynamic> response = await query;

      final userIds = <String>{};
      for (final r in response) {
        if (r['created_by'] != null) userIds.add(r['created_by'] as String);
        if (r['assigned_to'] != null) userIds.add(r['assigned_to'] as String);
      }

      Map<String, Map<String, dynamic>> profilesMap = {};
      if (userIds.isNotEmpty) {
        try {
          final profs = await _supabase
              .from('profiles')
              .select('id, full_name, role, roles')
              .inFilter('id', userIds.toList());
          for (final p in (profs as List? ?? [])) {
            profilesMap[p['id'] as String] = Map<String, dynamic>.from(p as Map);
          }
        } catch (_) {}
      }

      final leads = response.map((json) {
        final creatorProf = profilesMap[json['created_by']];
        final assigneeProf = profilesMap[json['assigned_to']];

        return Lead.fromJson({
          ...(json as Map<String, dynamic>),
          'creator': creatorProf,
          'creator_name': creatorProf?['full_name'],
          'assignee': assigneeProf,
          'assignee_name': assigneeProf?['full_name'],
        });
      }).toList();
      if (mounted) state = AsyncValue.data(leads);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }
}
