-- ============================================================
-- IZYHEAT Sales App — Migration 050:
-- Per-ABI APK Variants for Split-Per-ABI Support (< 50 MB)
-- ============================================================

ALTER TABLE public.app_releases
  ADD COLUMN IF NOT EXISTS abi_variants jsonb NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.app_version_policy
  ADD COLUMN IF NOT EXISTS abi_variants jsonb NOT NULL DEFAULT '{}'::jsonb;
