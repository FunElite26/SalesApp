-- ============================================================
-- IZYHEAT Sales App — Migration 051:
-- Factory Order Step 2: Store Items & Store Items PDF URL
-- ============================================================

ALTER TABLE public.factory_orders
  ADD COLUMN IF NOT EXISTS store_items jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS store_items_pdf_url text;
