-- Index the owner_products.partner_id foreign key so partner lookups
-- and referenced-row deletes/updates do not require a full table scan.
CREATE INDEX IF NOT EXISTS idx_owner_products_partner_id
  ON public.owner_products (partner_id);
