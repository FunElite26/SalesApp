-- ============================================================
-- IZYHEAT Sales App — Migration 048:
-- Super Admin Role, RLS Isolation & App Releases Restriction
-- ============================================================

-- 1. Add 'super_admin' to user_role enum
ALTER TYPE public.user_role ADD VALUE IF NOT EXISTS 'super_admin';

-- 2. Helper: check if a user is Super Admin
CREATE OR REPLACE FUNCTION public.is_super_admin(check_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = check_user_id
      AND deleted_at IS NULL
      AND is_active = true
      AND (
        role::text = 'super_admin'
        OR (roles IS NOT NULL AND 'super_admin' = ANY(roles))
      )
  );
$$;

-- 3. Update has_role_access() so super_admin has full access across all modules
CREATE OR REPLACE FUNCTION public.has_role_access(roles_to_check text[], check_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = check_user_id
      AND deleted_at IS NULL
      AND (
        role::text = ANY(roles_to_check)
        OR (roles IS NOT NULL AND roles && roles_to_check)
        OR role::text IN ('admin', 'super_admin')
        OR (roles IS NOT NULL AND ('admin' = ANY(roles) OR 'super_admin' = ANY(roles)))
        OR (
          (role::text = 'service_head' OR (roles IS NOT NULL AND 'service_head' = ANY(roles)))
          AND roles_to_check && ARRAY[
            'service_head',
            'installation',
            'complaints',
            'boq',
            'crm_staff',
            'sales',
            'sales_head'
          ]::text[]
        )
      )
  );
$$;

-- 4. Update get_my_role() so existing RLS policies treating 'admin' as top-level
--    also grant full access to 'super_admin'
CREATE OR REPLACE FUNCTION public.get_my_role()
RETURNS public.user_role
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_role public.user_role;
  v_roles text[];
BEGIN
  SELECT role, roles INTO v_role, v_roles
  FROM public.profiles
  WHERE id = auth.uid() AND deleted_at IS NULL
  LIMIT 1;

  -- Priority 1: Super Admin / Admin
  IF (v_roles IS NOT NULL AND ('super_admin' = ANY(v_roles) OR 'admin' = ANY(v_roles)))
     OR v_role::text IN ('super_admin', 'admin') THEN
    RETURN 'admin'::public.user_role;
  END IF;

  -- Priority 2: Manager
  IF (v_roles IS NOT NULL AND 'manager' = ANY(v_roles)) OR v_role = 'manager'::public.user_role THEN
    RETURN 'manager'::public.user_role;
  END IF;

  -- Priority 3: Sales Head
  IF (v_roles IS NOT NULL AND 'sales_head' = ANY(v_roles)) OR v_role = 'sales_head'::public.user_role THEN
    RETURN 'sales_head'::public.user_role;
  END IF;

  -- Priority 4: Service Head
  IF (v_roles IS NOT NULL AND 'service_head' = ANY(v_roles)) OR v_role = 'service_head'::public.user_role THEN
    RETURN 'service_head'::public.user_role;
  END IF;

  IF v_role IS NOT NULL THEN
    RETURN v_role;
  END IF;

  IF EXISTS (SELECT 1 FROM public.customer_profiles WHERE id = auth.uid()) THEN
    RETURN 'customer'::public.user_role;
  END IF;

  RETURN NULL;
END;
$function$;

-- 5. Protect super_admin profiles from modification/escalation by non-super-admins
CREATE OR REPLACE FUNCTION public.protect_super_admin_profiles()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_caller_is_super_admin boolean;
  v_target_was_super_admin boolean := false;
  v_target_becomes_super_admin boolean := false;
BEGIN
  -- Allow service_role / SQL editor / migrations (where auth.uid() is NULL)
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;

  v_caller_is_super_admin := public.is_super_admin(auth.uid());

  IF TG_OP = 'UPDATE' THEN
    v_target_was_super_admin :=
      OLD.role::text = 'super_admin'
      OR (OLD.roles IS NOT NULL AND 'super_admin' = ANY(OLD.roles));
  END IF;

  v_target_becomes_super_admin :=
    NEW.role::text = 'super_admin'
    OR (NEW.roles IS NOT NULL AND 'super_admin' = ANY(NEW.roles));

  IF (v_target_was_super_admin OR v_target_becomes_super_admin) AND NOT v_caller_is_super_admin THEN
    RAISE EXCEPTION 'Only Super Admin can create or modify Super Admin accounts';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_super_admin_profiles ON public.profiles;
CREATE TRIGGER trg_protect_super_admin_profiles
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_super_admin_profiles();

-- 6. Restrict App Releases & Storage to Super Admin ONLY
DROP POLICY IF EXISTS "Allow admin manage app_releases" ON public.app_releases;
CREATE POLICY "Allow super_admin manage app_releases"
  ON public.app_releases FOR ALL TO authenticated
  USING (public.is_super_admin(auth.uid()))
  WITH CHECK (public.is_super_admin(auth.uid()));

DROP POLICY IF EXISTS "Allow admin manage app_version_policy" ON public.app_version_policy;
CREATE POLICY "Allow super_admin manage app_version_policy"
  ON public.app_version_policy FOR ALL TO authenticated
  USING (public.is_super_admin(auth.uid()))
  WITH CHECK (public.is_super_admin(auth.uid()));

DROP POLICY IF EXISTS "Allow admin read app_update_events" ON public.app_update_events;
CREATE POLICY "Allow super_admin read app_update_events"
  ON public.app_update_events FOR SELECT TO authenticated
  USING (public.is_super_admin(auth.uid()));

DROP POLICY IF EXISTS "Allow admin read release_audit_logs" ON public.release_audit_logs;
CREATE POLICY "Allow super_admin read release_audit_logs"
  ON public.release_audit_logs FOR SELECT TO authenticated
  USING (public.is_super_admin(auth.uid()));

DROP POLICY IF EXISTS "Allow admin insert release_audit_logs" ON public.release_audit_logs;
CREATE POLICY "Allow super_admin insert release_audit_logs"
  ON public.release_audit_logs FOR INSERT TO authenticated
  WITH CHECK (public.is_super_admin(auth.uid()));

DROP POLICY IF EXISTS "Allow admin manage app-releases objects" ON storage.objects;
CREATE POLICY "Allow super_admin manage app-releases objects"
  ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'app-releases' AND public.is_super_admin(auth.uid()))
  WITH CHECK (bucket_id = 'app-releases' AND public.is_super_admin(auth.uid()));
