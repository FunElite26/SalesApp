-- Migration 046: Add product_warranty to sales_orders
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'sales_orders' AND column_name = 'product_warranty'
  ) THEN
    ALTER TABLE public.sales_orders ADD COLUMN product_warranty TEXT;
  END IF;
END $$;

