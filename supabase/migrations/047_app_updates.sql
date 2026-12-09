-- ============================================================
-- IZYHEAT Sales App — Migration 047:
-- Module A: Automatic Application Updates & Release Management
-- ============================================================

-- ─── 1. APP RELEASES ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.app_releases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  platform text NOT NULL DEFAULT 'android',
  release_channel text NOT NULL DEFAULT 'production'
    CHECK (release_channel IN ('production', 'testing')),
  version_name text NOT NULL,
  build_number integer NOT NULL CHECK (build_number > 0),
  min_supported_build integer NOT NULL CHECK (min_supported_build > 0),
  release_title text NOT NULL,
  release_notes text,
  apk_storage_path text NOT NULL,
  apk_size_bytes bigint NOT NULL CHECK (apk_size_bytes > 0),
  sha256 text NOT NULL,
  is_mandatory boolean NOT NULL DEFAULT true,
  send_push_notification boolean NOT NULL DEFAULT true,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'published', 'withdrawn')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  published_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  UNIQUE (platform, release_channel, build_number)
);

CREATE INDEX IF NOT EXISTS idx_app_releases_lookup
  ON public.app_releases (platform, release_channel, status, build_number DESC);

ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow admin manage app_releases" ON public.app_releases;
CREATE POLICY "Allow admin manage app_releases"
  ON public.app_releases FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );

-- ─── 2. APP VERSION POLICY ───────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.app_version_policy (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  platform text NOT NULL DEFAULT 'android',
  release_channel text NOT NULL DEFAULT 'production'
    CHECK (release_channel IN ('production', 'testing')),
  latest_release_id uuid REFERENCES public.app_releases(id) ON DELETE SET NULL,
  latest_version_name text NOT NULL,
  latest_build_number integer NOT NULL CHECK (latest_build_number > 0),
  min_supported_build integer NOT NULL CHECK (min_supported_build > 0),
  apk_storage_path text NOT NULL,
  apk_size_bytes bigint NOT NULL CHECK (apk_size_bytes > 0),
  sha256 text NOT NULL,
  release_title text NOT NULL,
  release_notes text,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (platform, release_channel)
);

ALTER TABLE public.app_version_policy ENABLE ROW LEVEL SECURITY;

-- Readable by anon & authenticated so pre-login update checks always work
DROP POLICY IF EXISTS "Allow public read app_version_policy" ON public.app_version_policy;
CREATE POLICY "Allow public read app_version_policy"
  ON public.app_version_policy FOR SELECT TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "Allow admin manage app_version_policy" ON public.app_version_policy;
CREATE POLICY "Allow admin manage app_version_policy"
  ON public.app_version_policy FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );

-- ─── 3. APP UPDATE EVENTS ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.app_update_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  release_id uuid REFERENCES public.app_releases(id) ON DELETE SET NULL,
  user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  platform text NOT NULL DEFAULT 'android',
  release_channel text NOT NULL DEFAULT 'production',
  installed_build integer NOT NULL,
  target_build integer NOT NULL,
  event_type text NOT NULL CHECK (
    event_type IN (
      'checked',
      'prompted',
      'download_started',
      'download_completed',
      'download_failed',
      'hash_mismatch',
      'install_launched',
      'install_cancelled',
      'install_completed'
    )
  ),
  error_message text,
  device_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_app_update_events_release
  ON public.app_update_events (release_id, created_at DESC);

ALTER TABLE public.app_update_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow insert app_update_events" ON public.app_update_events;
CREATE POLICY "Allow insert app_update_events"
  ON public.app_update_events FOR INSERT TO anon, authenticated
  WITH CHECK (user_id IS NULL OR user_id = auth.uid());

DROP POLICY IF EXISTS "Allow admin read app_update_events" ON public.app_update_events;
CREATE POLICY "Allow admin read app_update_events"
  ON public.app_update_events FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );

-- ─── 4. RELEASE AUDIT LOGS ───────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.release_audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  release_id uuid REFERENCES public.app_releases(id) ON DELETE SET NULL,
  action text NOT NULL,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_release_audit_logs_created
  ON public.release_audit_logs (created_at DESC);

ALTER TABLE public.release_audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow admin read release_audit_logs" ON public.release_audit_logs;
CREATE POLICY "Allow admin read release_audit_logs"
  ON public.release_audit_logs FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );

DROP POLICY IF EXISTS "Allow admin insert release_audit_logs" ON public.release_audit_logs;
CREATE POLICY "Allow admin insert release_audit_logs"
  ON public.release_audit_logs FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );

-- ─── 5. PRIVATE STORAGE BUCKET FOR LATEST APK ────────────────────────────────
INSERT INTO storage.buckets (id, name, public)
VALUES ('app-releases', 'app-releases', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Allow admin manage app-releases objects" ON storage.objects;
CREATE POLICY "Allow admin manage app-releases objects"
  ON storage.objects FOR ALL TO authenticated
  USING (
    bucket_id = 'app-releases'
    AND EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  )
  WITH CHECK (
    bucket_id = 'app-releases'
    AND EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = auth.uid() AND (role = 'admin' OR 'admin' = ANY(roles))
    )
  );
