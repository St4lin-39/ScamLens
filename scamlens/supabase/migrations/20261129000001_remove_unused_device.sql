BEGIN;

-- At Sprint 3 closeout, public.device was empty and all 32 scans had a
-- NULL device_id. All scans were retained after the manual schema cleanup.

-- Fail rather than let RLS hide rows from the safety checks.
SET LOCAL row_security = off;

DO $$
BEGIN
  -- Keep concurrent writes out between the checks and the schema changes.
  IF to_regclass('public.scanning') IS NOT NULL THEN
    LOCK TABLE public.scanning IN ACCESS EXCLUSIVE MODE;
  END IF;

  IF to_regclass('public.device') IS NOT NULL THEN
    LOCK TABLE public.device IN ACCESS EXCLUSIVE MODE;

    IF EXISTS (SELECT 1 FROM public.device) THEN
      RAISE EXCEPTION 'Cannot remove public.device: it contains rows';
    END IF;
  END IF;

  -- The column may already have been removed manually.
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute
    WHERE attrelid = to_regclass('public.scanning')
      AND attname = 'device_id'
      AND NOT attisdropped
  ) THEN
    IF EXISTS (SELECT 1 FROM public.scanning WHERE device_id IS NOT NULL) THEN
      RAISE EXCEPTION 'Cannot remove public.scanning.device_id: it contains associations';
    END IF;
  END IF;
END;
$$;

ALTER TABLE IF EXISTS public.scanning
  DROP CONSTRAINT IF EXISTS scanning_device_id_fkey RESTRICT,
  DROP COLUMN IF EXISTS device_id RESTRICT;

DROP TABLE IF EXISTS public.device RESTRICT;

COMMIT;
