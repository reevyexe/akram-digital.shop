-- Retire the unused player-card catalogue.
-- Guard against dropping any card data or profile references.
DO $guard$
DECLARE
  has_cards boolean := false;
  has_favorites boolean := false;
BEGIN
  IF to_regclass('public.player_cards') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.player_cards)' INTO has_cards;
  END IF;

  IF to_regclass('public.player_profiles') IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema='public'
         AND table_name='player_profiles'
         AND column_name='favorite_card_id'
     ) THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.player_profiles WHERE favorite_card_id IS NOT NULL)'
      INTO has_favorites;
  END IF;

  IF has_cards OR has_favorites THEN
    RAISE EXCEPTION 'Refusing to retire player cards while card records or profile references exist.'
      USING ERRCODE = '23514';
  END IF;
END;
$guard$;

ALTER TABLE public.player_profiles
  DROP COLUMN IF EXISTS favorite_card_id;

DROP TABLE IF EXISTS public.player_cards;
