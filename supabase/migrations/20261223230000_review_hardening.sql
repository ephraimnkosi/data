CREATE TABLE public.consent_version (
  version text PRIMARY KEY,
  consent_text text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  requires_reconciliation boolean NOT NULL DEFAULT false
);

INSERT INTO public.consent_version (version, consent_text, requires_reconciliation)
SELECT versions.version,
       'Original consent wording is not available in the source records and requires reconciliation.',
       true
FROM (
  SELECT consent_version AS version FROM public.registration
  UNION
  SELECT consent_version AS version FROM public.enquiry
) AS versions
ON CONFLICT (version) DO NOTHING;

ALTER TABLE public.registration
  ADD CONSTRAINT registration_consent_version_fk
  FOREIGN KEY (consent_version)
  REFERENCES public.consent_version (version)
  ON DELETE RESTRICT;

ALTER TABLE public.enquiry
  ADD CONSTRAINT enquiry_consent_version_fk
  FOREIGN KEY (consent_version)
  REFERENCES public.consent_version (version)
  ON DELETE RESTRICT;

CREATE INDEX registration_consent_version_idx
  ON public.registration (consent_version);
CREATE INDEX enquiry_consent_version_idx
  ON public.enquiry (consent_version);
CREATE INDEX enquiry_topic_code_idx
  ON public.enquiry (topic_code);

ALTER TABLE public.media_usage
  ADD COLUMN sort_order integer NOT NULL DEFAULT 0
  CHECK (sort_order >= 0);

CREATE INDEX media_usage_order_idx
  ON public.media_usage (content_item_id, field_name, sort_order);

ALTER TABLE public.programme
  ADD CONSTRAINT programme_fee_free_consistency_check
  CHECK (
    (is_free AND (fee_mwk IS NULL OR fee_mwk = 0))
    OR
    (NOT is_free AND fee_mwk IS NOT NULL AND fee_mwk > 0)
  ),
  ADD CONSTRAINT programme_deadline_before_start_check
  CHECK (
    registration_deadline IS NULL
    OR (
      start_date IS NOT NULL
      AND registration_deadline < start_date
    )
  );

CREATE FUNCTION public.guard_programme_registration_window()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.registration_status = 'OPEN'
     AND NEW.registration_deadline < CURRENT_DATE THEN
    RAISE EXCEPTION 'An OPEN programme must have a current or future registration deadline'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER programme_registration_window_insert_guard
  BEFORE INSERT ON public.programme
  FOR EACH ROW EXECUTE FUNCTION public.guard_programme_registration_window();

CREATE TRIGGER programme_registration_window_update_guard
  BEFORE UPDATE OF registration_status, registration_deadline, start_date,
    fee_mwk, is_free ON public.programme
  FOR EACH ROW EXECUTE FUNCTION public.guard_programme_registration_window();

CREATE UNIQUE INDEX registration_event_learner_uq
  ON public.registration (event_id, learner_id)
  WHERE event_id IS NOT NULL;

ALTER TABLE public.registration
  DROP CONSTRAINT registration_programme_id_fkey,
  DROP CONSTRAINT registration_event_id_fkey,
  DROP CONSTRAINT registration_learner_id_fkey,
  ADD CONSTRAINT registration_programme_id_fkey
    FOREIGN KEY (programme_id) REFERENCES public.programme (id) ON DELETE RESTRICT,
  ADD CONSTRAINT registration_event_id_fkey
    FOREIGN KEY (event_id) REFERENCES public.event (id) ON DELETE RESTRICT,
  ADD CONSTRAINT registration_learner_id_fkey
    FOREIGN KEY (learner_id) REFERENCES public.learner (id) ON DELETE RESTRICT;

ALTER TABLE public.service
  DROP CONSTRAINT service_category_id_fkey,
  ADD CONSTRAINT service_category_id_fkey
    FOREIGN KEY (category_id)
    REFERENCES public.service_category (id)
    ON DELETE RESTRICT;

ALTER TABLE public.content_version
  DROP CONSTRAINT content_version_published_by_fkey,
  ADD CONSTRAINT content_version_published_by_fkey
    FOREIGN KEY (published_by)
    REFERENCES public.staff_account (id)
    ON DELETE RESTRICT;

ALTER TABLE public.enquiry
  DROP CONSTRAINT enquiry_topic_code_fkey,
  ADD CONSTRAINT enquiry_topic_code_fkey
    FOREIGN KEY (topic_code)
    REFERENCES public.enquiry_topic (code)
    ON DELETE RESTRICT;

ALTER TABLE public.status_history
  ALTER COLUMN changed_by DROP NOT NULL,
  ADD COLUMN change_source text NOT NULL DEFAULT 'STAFF',
  ADD CONSTRAINT status_history_change_source_check
    CHECK (
      (change_source = 'STAFF' AND changed_by IS NOT NULL)
      OR (change_source = 'SYSTEM' AND changed_by IS NULL)
    );

ALTER TABLE public.status_history
  DROP CONSTRAINT status_history_registration_id_fkey,
  DROP CONSTRAINT status_history_enquiry_id_fkey,
  DROP CONSTRAINT status_history_changed_by_fkey,
  ADD CONSTRAINT status_history_registration_id_fkey
    FOREIGN KEY (registration_id)
    REFERENCES public.registration (id)
    ON DELETE CASCADE,
  ADD CONSTRAINT status_history_enquiry_id_fkey
    FOREIGN KEY (enquiry_id)
    REFERENCES public.enquiry (id)
    ON DELETE CASCADE,
  ADD CONSTRAINT status_history_changed_by_fkey
    FOREIGN KEY (changed_by)
    REFERENCES public.staff_account (id)
    ON DELETE RESTRICT;

ALTER TABLE public.audit_entry
  DROP CONSTRAINT audit_entry_actor_id_fkey,
  ADD CONSTRAINT audit_entry_actor_id_fkey
    FOREIGN KEY (actor_id)
    REFERENCES public.staff_account (id)
    ON DELETE RESTRICT;

CREATE INDEX status_history_changed_by_idx
  ON public.status_history (changed_by);

CREATE FUNCTION public.record_submission_status_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  actor_setting text;
  actor_id uuid;
BEGIN
  actor_setting := NULLIF(current_setting('app.status_actor_id', true), '');

  IF actor_setting IS NULL THEN
    IF TG_TABLE_NAME = 'registration' THEN
      INSERT INTO public.status_history (
        registration_id, from_status, to_status, changed_by, change_source
      )
      VALUES (NEW.id, OLD.status::text, NEW.status::text, NULL, 'SYSTEM');
    ELSE
      INSERT INTO public.status_history (
        enquiry_id, from_status, to_status, changed_by, change_source
      )
      VALUES (NEW.id, OLD.status::text, NEW.status::text, NULL, 'SYSTEM');
    END IF;
  ELSE
    actor_id := actor_setting::uuid;
    IF TG_TABLE_NAME = 'registration' THEN
      INSERT INTO public.status_history (
        registration_id, from_status, to_status, changed_by, change_source
      )
      VALUES (NEW.id, OLD.status::text, NEW.status::text, actor_id, 'STAFF');
    ELSE
      INSERT INTO public.status_history (
        enquiry_id, from_status, to_status, changed_by, change_source
      )
      VALUES (NEW.id, OLD.status::text, NEW.status::text, actor_id, 'STAFF');
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER registration_status_history
  AFTER UPDATE OF status ON public.registration
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION public.record_submission_status_change();

CREATE TRIGGER enquiry_status_history
  AFTER UPDATE OF status ON public.enquiry
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION public.record_submission_status_change();

ALTER TABLE public.learner
  ADD COLUMN anonymised_at timestamptz;

CREATE FUNCTION public.anonymise_learner(p_learner_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  anonymised_time timestamptz := now();
BEGIN
  UPDATE public.learner
  SET full_name = 'Anonymised learner',
      email = 'anonymised+' || id::text || '@invalid.example',
      current_experience = NULL,
      learning_comment = NULL,
      anonymised_at = COALESCE(anonymised_at, anonymised_time)
  WHERE id = p_learner_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Learner % does not exist', p_learner_id
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.registration
  SET notes = NULL,
      anonymised_at = COALESCE(anonymised_at, anonymised_time)
  WHERE learner_id = p_learner_id;

  UPDATE public.email_job AS job
  SET recipient = 'anonymised+' || job.id::text || '@invalid.example'
  WHERE job.registration_id IN (
    SELECT registration.id
    FROM public.registration AS registration
    WHERE registration.learner_id = p_learner_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.anonymise_learner(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.anonymise_learner(uuid) TO service_role;

ALTER TABLE public.email_job
  ADD COLUMN dedupe_key text,
  ADD COLUMN max_attempts integer NOT NULL DEFAULT 5
    CHECK (max_attempts > 0),
  ADD COLUMN retry_base_seconds integer NOT NULL DEFAULT 60
    CHECK (retry_base_seconds > 0),
  ADD COLUMN last_attempt_at timestamptz,
  ADD COLUMN delivered_at timestamptz,
  ADD COLUMN failed_at timestamptz,
  ADD COLUMN retention_until timestamptz;

UPDATE public.email_job
SET email_type = CASE
      WHEN length(btrim(email_type)) = 0 THEN 'legacy_unknown'
      ELSE email_type
    END,
    dedupe_key = id::text,
    delivered_at = CASE
      WHEN status = 'SENT' THEN now()
      ELSE delivered_at
    END,
    failed_at = CASE
      WHEN status = 'FAILED' THEN now()
      ELSE failed_at
    END,
    last_attempt_at = CASE
      WHEN attempts > 0 THEN COALESCE(last_attempt_at, now())
      ELSE last_attempt_at
    END,
    next_attempt_at = CASE
      WHEN status = 'PENDING' THEN COALESCE(next_attempt_at, now())
      ELSE next_attempt_at
    END,
    retention_until = CASE
      WHEN status = 'SENT' THEN now() + interval '30 days'
      WHEN status = 'FAILED' THEN now() + interval '90 days'
      ELSE retention_until
    END;

ALTER TABLE public.email_job
  ALTER COLUMN dedupe_key SET NOT NULL,
  ALTER COLUMN next_attempt_at SET DEFAULT now(),
  ADD CONSTRAINT email_job_type_not_blank_check
    CHECK (length(btrim(email_type)) > 0),
  ADD CONSTRAINT email_job_status_timestamps_check
    CHECK (
      (status = 'SENT') = (delivered_at IS NOT NULL)
      AND (status = 'FAILED') = (failed_at IS NOT NULL)
      AND (status IN ('SENT', 'FAILED')) = (retention_until IS NOT NULL)
    );

CREATE UNIQUE INDEX email_job_dedupe_key_uq
  ON public.email_job (dedupe_key);

CREATE FUNCTION public.enforce_email_job_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  delay_seconds integer;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'PENDING' THEN
      RAISE EXCEPTION 'Email jobs must be enqueued as PENDING'
        USING ERRCODE = '23514';
    END IF;
    NEW.next_attempt_at := COALESCE(NEW.next_attempt_at, now());
    RETURN NEW;
  END IF;

  IF NEW.email_type IS DISTINCT FROM OLD.email_type
     OR NEW.dedupe_key IS DISTINCT FROM OLD.dedupe_key THEN
    RAISE EXCEPTION 'Email job type and deduplication key are immutable'
      USING ERRCODE = '55000';
  END IF;

  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  IF OLD.status = 'PENDING' AND NEW.status = 'PROCESSING' THEN
    IF OLD.attempts >= OLD.max_attempts THEN
      RAISE EXCEPTION 'Email job has exhausted its attempt limit'
        USING ERRCODE = '23514';
    END IF;
    NEW.attempts := OLD.attempts + 1;
    NEW.last_attempt_at := now();
    NEW.next_attempt_at := NULL;
  ELSIF OLD.status = 'PROCESSING' AND NEW.status = 'PENDING' THEN
    IF OLD.attempts >= OLD.max_attempts THEN
      NEW.status := 'FAILED';
      NEW.failed_at := now();
      NEW.retention_until := now() + interval '90 days';
      NEW.next_attempt_at := NULL;
    ELSE
      delay_seconds := LEAST(
        OLD.retry_base_seconds::numeric
          * power(2, LEAST(GREATEST(OLD.attempts - 1, 0), 16)),
        86400
      )::integer;
      NEW.next_attempt_at := now() + make_interval(secs => delay_seconds);
    END IF;
  ELSIF OLD.status = 'PROCESSING' AND NEW.status = 'SENT' THEN
    NEW.delivered_at := now();
    NEW.failed_at := NULL;
    NEW.retention_until := now() + interval '30 days';
    NEW.next_attempt_at := NULL;
  ELSIF OLD.status = 'PROCESSING' AND NEW.status = 'FAILED' THEN
    NEW.delivered_at := NULL;
    NEW.failed_at := now();
    NEW.retention_until := now() + interval '90 days';
    NEW.next_attempt_at := NULL;
  ELSE
    RAISE EXCEPTION 'Invalid email job status transition: % -> %',
      OLD.status, NEW.status
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER email_job_lifecycle_guard
  BEFORE INSERT OR UPDATE ON public.email_job
  FOR EACH ROW EXECUTE FUNCTION public.enforce_email_job_lifecycle();

CREATE FUNCTION public.guard_content_subtype_membership()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  expected_type public.content_item_type := TG_ARGV[0]::public.content_item_type;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.content_item
    WHERE id = NEW.id AND item_type = expected_type
  ) THEN
    RAISE EXCEPTION 'Subtype % does not match content item type %',
      TG_TABLE_NAME, expected_type
      USING ERRCODE = '23514';
  END IF;

  IF (TG_TABLE_NAME <> 'service' AND EXISTS (SELECT 1 FROM public.service WHERE id = NEW.id))
     OR (TG_TABLE_NAME <> 'project' AND EXISTS (SELECT 1 FROM public.project WHERE id = NEW.id))
     OR (TG_TABLE_NAME <> 'programme' AND EXISTS (SELECT 1 FROM public.programme WHERE id = NEW.id))
     OR (TG_TABLE_NAME <> 'event' AND EXISTS (SELECT 1 FROM public.event WHERE id = NEW.id))
     OR (TG_TABLE_NAME <> 'page_content' AND EXISTS (SELECT 1 FROM public.page_content WHERE id = NEW.id))
     OR (TG_TABLE_NAME <> 'announcement' AND EXISTS (SELECT 1 FROM public.announcement WHERE id = NEW.id)) THEN
    RAISE EXCEPTION 'Content item % already belongs to another subtype', NEW.id
      USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER service_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.service
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('SERVICE');
CREATE TRIGGER project_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.project
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('PROJECT');
CREATE TRIGGER programme_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.programme
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('PROGRAMME');
CREATE TRIGGER event_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.event
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('EVENT');
CREATE TRIGGER page_content_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.page_content
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('PAGE_CONTENT');
CREATE TRIGGER announcement_subtype_membership_guard
  BEFORE INSERT OR UPDATE ON public.announcement
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_subtype_membership('ANNOUNCEMENT');

CREATE FUNCTION public.prevent_content_item_type_change_with_subtype()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.item_type IS DISTINCT FROM OLD.item_type
     AND (
       EXISTS (SELECT 1 FROM public.service WHERE id = OLD.id)
       OR EXISTS (SELECT 1 FROM public.project WHERE id = OLD.id)
       OR EXISTS (SELECT 1 FROM public.programme WHERE id = OLD.id)
       OR EXISTS (SELECT 1 FROM public.event WHERE id = OLD.id)
       OR EXISTS (SELECT 1 FROM public.page_content WHERE id = OLD.id)
       OR EXISTS (SELECT 1 FROM public.announcement WHERE id = OLD.id)
     ) THEN
    RAISE EXCEPTION 'Cannot change content item type while its subtype row exists'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER content_item_type_change_guard
  BEFORE UPDATE OF item_type ON public.content_item
  FOR EACH ROW EXECUTE FUNCTION public.prevent_content_item_type_change_with_subtype();

ALTER TABLE public.consent_version ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.consent_version FORCE ROW LEVEL SECURITY;
CREATE POLICY deny_client_access ON public.consent_version AS RESTRICTIVE
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

REVOKE UPDATE, DELETE, TRUNCATE
  ON public.audit_entry FROM PUBLIC, anon, authenticated, service_role;
