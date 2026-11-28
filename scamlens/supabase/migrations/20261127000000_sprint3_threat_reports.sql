BEGIN;

CREATE TABLE public.threat_report (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporting_user_id UUID NOT NULL DEFAULT auth.uid()
    REFERENCES public.user(id) ON DELETE CASCADE,
  report_url TEXT NOT NULL,
  text_message TEXT,
  evidence TEXT,
  state VARCHAR(8) NOT NULL DEFAULT 'PENDING',
  created_in TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT threat_report_url_check CHECK (
    report_url ~ '[^[:space:]]' AND octet_length(report_url) <= 2048
  ),
  CONSTRAINT threat_report_text_message_check CHECK (
    octet_length(text_message) <= 16000
  ),
  CONSTRAINT threat_report_evidence_check CHECK (
    evidence ~ '[^[:space:]]' AND octet_length(evidence) <= 1024
  ),
  CONSTRAINT threat_report_state_check CHECK (
    state IN ('PENDING', 'APPROVED', 'REJECTED')
  )
);

CREATE INDEX idx_threat_report_owner_created_in
  ON public.threat_report (reporting_user_id, created_in DESC, id DESC);

ALTER TABLE public.threat_report ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE public.threat_report
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.threat_report TO authenticated;
GRANT INSERT (report_url, text_message, evidence)
  ON TABLE public.threat_report TO authenticated;

CREATE POLICY "Users can view their own threat reports"
  ON public.threat_report FOR SELECT TO authenticated
  USING (reporting_user_id = (SELECT auth.uid()));

CREATE POLICY "Users can submit their own pending threat reports"
  ON public.threat_report FOR INSERT TO authenticated
  WITH CHECK (reporting_user_id = (SELECT auth.uid()) AND state = 'PENDING');

CREATE FUNCTION public.enforce_threat_report_state()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.state IS DISTINCT FROM 'PENDING' THEN
      RAISE EXCEPTION 'New threat reports must start in PENDING'
        USING ERRCODE = '23514';
    END IF;
  ELSIF OLD.state IN ('APPROVED', 'REJECTED') AND (
    NEW.state IS DISTINCT FROM OLD.state
    OR NEW.report_url IS DISTINCT FROM OLD.report_url
  ) THEN
    RAISE EXCEPTION 'A finalized threat report cannot change state or URL'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.publish_approved_threat_report_ioc()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $$
DECLARE
  existing_active BOOLEAN;
BEGIN
  -- Domain prepares a local URL candidate. Publish the exact reviewed value.
  IF NEW.report_url !~ '^https?://[^/?#@[:space:]]+([/?]|$)'
    OR NEW.report_url ~ '[#[:space:][:cntrl:]]' THEN
    RAISE EXCEPTION 'IOC publication requires a prepared HTTP(S) URL'
      USING ERRCODE = '22023',
        HINT = 'Review the exact URL candidate before approving. It must have an authority and no user info, fragment or unescaped whitespace.';
  END IF;

  INSERT INTO public.indicator_of_compromise
    (type, value, attack_type, detection_source, active)
  VALUES ('URL', NEW.report_url, 'MALICIOUS_URL', 'COMMUNITY_VERIFIED', TRUE)
  ON CONFLICT ON CONSTRAINT uq_ioc_type_value DO NOTHING;

  IF NOT FOUND THEN
    -- Lock the existing row against concurrent deactivation through commit.
    SELECT active INTO existing_active
    FROM public.indicator_of_compromise
    WHERE type = 'URL' AND value = NEW.report_url
    FOR SHARE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'The conflicting IOC could not be read'
        USING HINT = 'Check moderator permissions and retry the approval.';
    END IF;

    IF NOT existing_active THEN
      RAISE EXCEPTION 'Cannot approve a report for an inactive IOC'
        USING ERRCODE = '23514',
          HINT = 'Review the IOC in indicator_of_compromise. Explicitly reactivate it if warranted, then retry approval, or reject the report.';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_threat_report_state()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.publish_approved_threat_report_ioc()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER enforce_threat_report_state
  BEFORE INSERT OR UPDATE OF state, report_url ON public.threat_report
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_threat_report_state();

CREATE TRIGGER publish_approved_threat_report_ioc
  AFTER UPDATE OF state ON public.threat_report
  FOR EACH ROW
  WHEN (OLD.state = 'PENDING' AND NEW.state = 'APPROVED')
  EXECUTE FUNCTION public.publish_approved_threat_report_ioc();

COMMIT;
