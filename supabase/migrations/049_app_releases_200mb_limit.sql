-- ============================================================
-- IZYHEAT Sales App — Migration 049:
-- Increase app-releases Storage Bucket file_size_limit to 200 MB
-- ============================================================

UPDATE storage.buckets
SET
  file_size_limit = 209715200, -- 200 MB (200 * 1024 * 1024)
  allowed_mime_types = ARRAY[
    'application/vnd.android.package-archive',
    'application/octet-stream'
  ]
WHERE id = 'app-releases';
