CREATE TABLE IF NOT EXISTS public.device (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES public.user(id) ON DELETE SET NULL,
    uuid_device VARCHAR(255) UNIQUE NOT NULL,
    model_device VARCHAR(255) NOT NULL,
    operating_system VARCHAR(255) NOT NULL,
    version_os VARCHAR(255) NOT NULL,
    token_push TEXT,
    last_access TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
  );

  ALTER TABLE public.device ENABLE ROW LEVEL SECURITY;
  GRANT SELECT, INSERT, UPDATE, DELETE ON public.device TO authenticated;

  DO $$
  BEGIN
    IF NOT EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = 'device'
        AND policyname = 'Users can manage their own devices'
    ) THEN
      CREATE POLICY "Users can manage their own devices"
        ON public.device FOR ALL TO authenticated
        USING (user_id = (SELECT auth.uid()) OR user_id IS NULL);
    END IF;
  END
  $$;

  CREATE TABLE IF NOT EXISTS public.scanning (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT auth.uid()
      REFERENCES public.user(id) ON DELETE CASCADE,
    device_id UUID REFERENCES public.device(id) ON DELETE SET NULL,
    source VARCHAR(10) NOT NULL CHECK (source IN ('QR', 'SMS')),
    content_raw TEXT NOT NULL,
    normalized_url TEXT NOT NULL,
    extracted_domain VARCHAR(255),
    created_in TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
  );

  CREATE INDEX IF NOT EXISTS idx_scanning_owner_created_in
    ON public.scanning (user_id, created_in DESC, id DESC);

  CREATE TABLE IF NOT EXISTS public.risk_test (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scanning_id UUID UNIQUE NOT NULL
      REFERENCES public.scanning(id) ON DELETE CASCADE,
    semaphore VARCHAR(10) NOT NULL CHECK (semaphore IN ('GREEN', 'YELLOW', 'RED')),
    risk_score INTEGER NOT NULL CHECK (risk_score BETWEEN 0 AND 100),
    user_message TEXT NOT NULL,
    processing_time_ms INTEGER NOT NULL DEFAULT 0 CHECK (processing_time_ms >= 0),
    created_in TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
  );

  CREATE TABLE IF NOT EXISTS public.heuristic_detail (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    risk_test_id UUID NOT NULL
      REFERENCES public.risk_test(id) ON DELETE CASCADE,
    rule_name VARCHAR(100) NOT NULL,
    impersonated_brand_id UUID
      REFERENCES public.official_brand(id) ON DELETE SET NULL,
    result VARCHAR(50) NOT NULL,
    assigned_risk_weight INTEGER NOT NULL DEFAULT 0,
    technical_evidence TEXT
  );

  CREATE INDEX IF NOT EXISTS idx_heuristic_detail_risk_test_id
    ON public.heuristic_detail (risk_test_id);

  ALTER TABLE public.scanning ENABLE ROW LEVEL SECURITY;
  ALTER TABLE public.risk_test ENABLE ROW LEVEL SECURITY;
  ALTER TABLE public.heuristic_detail ENABLE ROW LEVEL SECURITY;

  GRANT SELECT, INSERT, DELETE ON public.scanning TO authenticated;
  GRANT SELECT, INSERT ON public.risk_test TO authenticated;
  GRANT SELECT, INSERT ON public.heuristic_detail TO authenticated;

  CREATE POLICY "Users can view their own scans"
    ON public.scanning FOR SELECT TO authenticated
    USING (user_id = (SELECT auth.uid()));

  CREATE POLICY "Users can insert their own scans"
    ON public.scanning FOR INSERT TO authenticated
    WITH CHECK (user_id = (SELECT auth.uid()));

  CREATE POLICY "Users can delete their own scans"
    ON public.scanning FOR DELETE TO authenticated
    USING (user_id = (SELECT auth.uid()));

  CREATE POLICY "Users can view their own risk tests"
    ON public.risk_test FOR SELECT TO authenticated
    USING (
      EXISTS (
        SELECT 1 FROM public.scanning s
        WHERE s.id = risk_test.scanning_id AND s.user_id = (SELECT auth.uid())
      )
    );

  CREATE POLICY "Users can insert their own risk tests"
    ON public.risk_test FOR INSERT TO authenticated
    WITH CHECK (
      EXISTS (
        SELECT 1 FROM public.scanning s
        WHERE s.id = risk_test.scanning_id AND s.user_id = (SELECT auth.uid())
      )
    );

  CREATE POLICY "Users can view their own heuristic details"
    ON public.heuristic_detail FOR SELECT TO authenticated
    USING (
      EXISTS (
        SELECT 1
        FROM public.risk_test rt
        JOIN public.scanning s ON s.id = rt.scanning_id
        WHERE rt.id = heuristic_detail.risk_test_id
          AND s.user_id = (SELECT auth.uid())
      )
    );

  CREATE POLICY "Users can insert their own heuristic details"
    ON public.heuristic_detail FOR INSERT TO authenticated
    WITH CHECK (
      EXISTS (
        SELECT 1
        FROM public.risk_test rt
        JOIN public.scanning s ON s.id = rt.scanning_id
        WHERE rt.id = heuristic_detail.risk_test_id
          AND s.user_id = (SELECT auth.uid())
      )
    );

  CREATE OR REPLACE FUNCTION public.record_scan_with_details(
    p_source VARCHAR(10),
    p_content_raw TEXT,
    p_normalized_url TEXT,
    p_extracted_domain VARCHAR(255),
    p_semaphore VARCHAR(10),
    p_risk_score INTEGER,
    p_user_message TEXT,
    p_processing_time_ms INTEGER,
    p_heuristics JSONB DEFAULT '[]'::jsonb
  )
  RETURNS UUID
  LANGUAGE plpgsql
  SECURITY INVOKER
  SET search_path = public, pg_temp
  AS $$
  DECLARE
    v_scanning_id UUID;
    v_risk_test_id UUID;
    v_item JSONB;
  BEGIN
    INSERT INTO public.scanning (
      user_id, source, content_raw, normalized_url, extracted_domain
    )
    VALUES (
      auth.uid(), p_source, p_content_raw, p_normalized_url, p_extracted_domain
    )
    RETURNING id INTO v_scanning_id;

    INSERT INTO public.risk_test (
      scanning_id, semaphore, risk_score, user_message, processing_time_ms
    )
    VALUES (
      v_scanning_id, p_semaphore, p_risk_score, p_user_message, p_processing_time_ms
    )
    RETURNING id INTO v_risk_test_id;

    IF jsonb_typeof(p_heuristics) = 'array' THEN
      FOR v_item IN SELECT * FROM jsonb_array_elements(p_heuristics)
      LOOP
        INSERT INTO public.heuristic_detail (
          risk_test_id,
          rule_name,
          impersonated_brand_id,
          result,
          assigned_risk_weight,
          technical_evidence
        )
        VALUES (
          v_risk_test_id,
          COALESCE(v_item->>'rule_name', 'LOCAL_HEURISTIC'),
          NULLIF(v_item->>'impersonated_brand_id', '')::UUID,
          COALESCE(v_item->>'result', 'OBSERVED'),
          COALESCE((v_item->>'assigned_risk_weight')::INTEGER, 0),
          v_item->>'technical_evidence'
        );
      END LOOP;
    END IF;

    RETURN v_scanning_id;
  END;
  $$;

  GRANT EXECUTE ON FUNCTION public.record_scan_with_details(
    VARCHAR, TEXT, TEXT, VARCHAR, VARCHAR, INTEGER, TEXT, INTEGER, JSONB
  ) TO authenticated;
