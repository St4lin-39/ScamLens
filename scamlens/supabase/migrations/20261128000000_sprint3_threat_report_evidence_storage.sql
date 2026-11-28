BEGIN;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'threat-report-evidence',
  'threat-report-evidence',
  false,
  5242880,
  ARRAY['image/jpeg', 'image/png']
);

-- Keep existing permissive policies from widening access to this bucket.
CREATE POLICY threat_report_evidence_require_own_path
  ON storage.objects AS RESTRICTIVE FOR ALL TO anon, authenticated
  USING (
    bucket_id <> 'threat-report-evidence'
    OR (
      current_user = 'authenticated'
      AND COALESCE((SELECT auth.jwt() ->> 'is_anonymous'), 'false') = 'false'
      AND name ~ (
        '^' || (SELECT auth.uid())::text
        || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|jpeg|png)$'
      )
    )
  );

CREATE POLICY threat_report_evidence_insert
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'threat-report-evidence');

CREATE POLICY threat_report_evidence_select
  ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'threat-report-evidence');

CREATE POLICY threat_report_evidence_block_update
  ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon, authenticated
  USING (bucket_id <> 'threat-report-evidence')
  WITH CHECK (bucket_id <> 'threat-report-evidence');

CREATE POLICY threat_report_evidence_block_delete
  ON storage.objects AS RESTRICTIVE FOR DELETE TO anon, authenticated
  USING (bucket_id <> 'threat-report-evidence');

ALTER TABLE public.threat_report
  ADD CONSTRAINT threat_report_evidence_path_check CHECK (
    evidence IS NULL
    OR evidence ~ (
      '^' || reporting_user_id::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|jpeg|png)$'
    )
  );

-- Storage RLS limits the lookup to objects the submitting user may read.
CREATE POLICY threat_report_require_uploaded_evidence
  ON public.threat_report AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    evidence IS NULL
    OR EXISTS (
      SELECT 1
      FROM storage.objects AS object
      WHERE object.bucket_id = 'threat-report-evidence'
        AND object.name = threat_report.evidence
    )
  );

COMMIT;
