-- Run against a fresh local database after `npx supabase db reset`.
-- Positive and negative fixtures are all rolled back at the end.
BEGIN;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM (
      VALUES
        ('staff_account'), ('account_token'), ('staff_assignment'),
        ('instructor_assignment'), ('audit_entry'), ('app_setting'),
        ('content_item'), ('content_version'), ('slug_redirect'), ('media'),
        ('media_usage'), ('service_category'), ('service'), ('project'),
        ('technology'), ('project_technology'), ('page_content'),
        ('announcement'), ('event'), ('instructor'), ('programme'), ('learner'),
        ('enquiry_topic'), ('enquiry'), ('registration'), ('status_history'),
        ('email_job'), ('consent_version')
    ) AS expected(table_name)
    LEFT JOIN pg_class AS relation
      ON relation.relname = expected.table_name
     AND relation.relnamespace = 'public'::regnamespace
     AND relation.relkind = 'r'
    WHERE relation.oid IS NULL
       OR NOT relation.relrowsecurity
       OR NOT relation.relforcerowsecurity
  ) THEN
    RAISE EXCEPTION 'A Nyasa Bytes table is missing forced row-level security';
  END IF;

  IF has_table_privilege('anon', 'public.staff_account', 'SELECT')
     OR has_table_privilege('authenticated', 'public.staff_account', 'SELECT')
     OR has_table_privilege('anon', 'public.account_token', 'SELECT')
     OR has_table_privilege('authenticated', 'public.account_token', 'SELECT') THEN
    RAISE EXCEPTION 'A client role can SELECT password/token hash tables';
  END IF;

  IF has_table_privilege('anon', 'public.audit_entry', 'UPDATE')
     OR has_table_privilege('anon', 'public.audit_entry', 'DELETE')
     OR has_table_privilege('anon', 'public.audit_entry', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.audit_entry', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.audit_entry', 'DELETE')
     OR has_table_privilege('authenticated', 'public.audit_entry', 'TRUNCATE')
     OR has_table_privilege('service_role', 'public.audit_entry', 'UPDATE')
     OR has_table_privilege('service_role', 'public.audit_entry', 'DELETE')
     OR has_table_privilege('service_role', 'public.audit_entry', 'TRUNCATE') THEN
    RAISE EXCEPTION 'A role has a direct audit_entry mutation privilege';
  END IF;
  RAISE NOTICE 'PASS: all 28 tables force RLS and client roles cannot SELECT hash tables';
  RAISE NOTICE 'PASS: audit_entry UPDATE/DELETE/TRUNCATE privileges are revoked';
END;
$$;

INSERT INTO public.staff_account (id, name, email, role, state)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9001',
  'Schema Verification Staff',
  'schema-verification@example.invalid',
  'TRAINING_MANAGER',
  'ACTIVE'
);

INSERT INTO public.content_item (id, item_type, title, slug, state)
VALUES
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9002',
    'SERVICE',
    'Subtype guard fixture',
    'schema-verify-subtype-guard',
    'DRAFT'
  ),
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9003',
    'PROGRAMME',
    'Paid programme fixture',
    'schema-verify-paid-programme',
    'DRAFT'
  ),
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9004',
    'PROGRAMME',
    'Free programme fixture',
    'schema-verify-free-programme',
    'DRAFT'
  ),
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9005',
    'EVENT',
    'Event fixture',
    'schema-verify-event',
    'DRAFT'
  ),
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9006',
    'PROGRAMME',
    'Invalid deadline fixture',
    'schema-verify-invalid-deadline',
    'DRAFT'
  );

INSERT INTO public.service (
  id, category_id, short_description, detail
)
SELECT
  'f6a290a2-730d-4d76-a81d-d133be1c9002',
  id,
  'Subtype guard fixture',
  'A valid service subtype used by schema verification.'
FROM public.service_category
ORDER BY display_order, id
LIMIT 1;

DO $$
BEGIN
  BEGIN
    INSERT INTO public.project (id, problem, solution)
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9002',
      'Wrong subtype',
      'This row must be rejected.'
    );
    RAISE EXCEPTION 'Cross-subtype membership was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation OR foreign_key_violation THEN
      RAISE NOTICE 'PASS: cross-subtype membership was rejected';
  END;

  BEGIN
    UPDATE public.content_item
    SET item_type = 'PROJECT'
    WHERE id = 'f6a290a2-730d-4d76-a81d-d133be1c9002';
    RAISE EXCEPTION 'Changing type with an existing subtype was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation OR foreign_key_violation THEN
      RAISE NOTICE 'PASS: content item type change with subtype was rejected';
  END;
END;
$$;

INSERT INTO public.programme (
  id, format, level, topic, short_description, description, duration, skills,
  start_date, registration_deadline, fee_mwk, is_free, registration_status
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9003',
  'Online', 'Beginner', 'Verification', 'Paid fixture.',
  'Valid paid programme used by the verification script.',
  'One week', ARRAY['testing'],
  CURRENT_DATE + 60, CURRENT_DATE + 30, 100.00, false, 'OPEN'
);

INSERT INTO public.programme (
  id, format, level, topic, short_description, description, duration, skills,
  start_date, registration_deadline, fee_mwk, is_free, registration_status
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9004',
  'Online', 'Beginner', 'Verification', 'Free fixture.',
  'Valid free programme used by the verification script.',
  'One week', ARRAY['testing'],
  CURRENT_DATE + 60, CURRENT_DATE + 30, NULL, true, 'COMING_SOON'
);

INSERT INTO public.event (
  id, event_type, starts_at, location_or_format, description, event_status
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9005',
  'Workshop',
  now() + interval '60 days',
  'Online',
  'Event used to verify event registration uniqueness.',
  'UPCOMING'
);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      start_date, registration_deadline, fee_mwk, registration_status
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'Online', 'Beginner', 'Verification', 'Invalid fixture.',
      'An OPEN programme with a past deadline.',
      'One week', CURRENT_DATE + 30, CURRENT_DATE - 1, 100.00, 'OPEN'
    );
    RAISE EXCEPTION 'Past OPEN programme deadline was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: invalid OPEN/deadline programme was rejected';
  END;

  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      fee_mwk, registration_status
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'Online', 'Beginner', 'Verification', 'Missing dates fixture.',
      'An OPEN paid programme without required dates.',
      'One week', 100.00, 'OPEN'
    );
    RAISE EXCEPTION 'OPEN programme without dates was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: OPEN programme without required dates was rejected';
  END;

  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      start_date, registration_deadline, fee_mwk, is_free
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'Online', 'Beginner', 'Verification', 'Invalid fee fixture.',
      'A free programme with a positive fee.',
      'One week', CURRENT_DATE + 30, CURRENT_DATE + 10, 100.00, true
    );
    RAISE EXCEPTION 'Inconsistent free/paid programme was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: inconsistent free/paid programme was rejected';
  END;

  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      start_date, registration_deadline, fee_mwk, registration_status
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'Online', 'Beginner', 'Verification', 'Invalid date-order fixture.',
      'A programme whose registration deadline is not before its start.',
      'One week', CURRENT_DATE + 30, CURRENT_DATE + 30, 100.00, 'COMING_SOON'
    );
    RAISE EXCEPTION 'Deadline equal to start date was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: registration deadline not before start was rejected';
  END;

  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      registration_deadline, fee_mwk
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'Online', 'Beginner', 'Verification', 'Missing start fixture.',
      'A deadline without a start date.',
      'One week', CURRENT_DATE + 10, 100.00
    );
    RAISE EXCEPTION 'Deadline without start date was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: deadline without start date was rejected';
  END;
END;
$$;

INSERT INTO public.learner (id, full_name, email, current_experience, learning_comment)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9007',
  'Schema Verification Learner',
  'schema-verification-learner@example.invalid',
  'Local test experience',
  'Local test comment'
);

INSERT INTO public.enquiry (
  id, topic_code, name, email, message, consent_version
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9010',
  'GENERAL',
  'Schema Verification Enquiry',
  'schema-verification-enquiry@example.invalid',
  'Local verification fixture.',
  'LOCAL-TEST-1'
);

INSERT INTO public.registration (
  id, programme_id, learner_id, consent_version
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9008',
  'f6a290a2-730d-4d76-a81d-d133be1c9003',
  'f6a290a2-730d-4d76-a81d-d133be1c9007',
  'LOCAL-TEST-1'
);

INSERT INTO public.registration (
  id, event_id, learner_id, consent_version
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9009',
  'f6a290a2-730d-4d76-a81d-d133be1c9005',
  'f6a290a2-730d-4d76-a81d-d133be1c9007',
  'LOCAL-TEST-1'
);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.registration (
      programme_id, learner_id, consent_version
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9003',
      'f6a290a2-730d-4d76-a81d-d133be1c9007',
      'LOCAL-TEST-1'
    );
    RAISE EXCEPTION 'Duplicate programme registration was unexpectedly accepted';
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'PASS: duplicate programme registration was rejected';
  END;

  BEGIN
    INSERT INTO public.registration (
      event_id, learner_id, consent_version
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9005',
      'f6a290a2-730d-4d76-a81d-d133be1c9007',
      'LOCAL-TEST-1'
    );
    RAISE EXCEPTION 'Duplicate event registration was unexpectedly accepted';
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'PASS: duplicate event registration was rejected';
  END;

  BEGIN
    INSERT INTO public.registration (learner_id, consent_version)
    VALUES ('f6a290a2-730d-4d76-a81d-d133be1c9007', 'LOCAL-TEST-1');
    RAISE EXCEPTION 'Registration without a target was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: registration XOR violation was rejected';
  END;

  BEGIN
    INSERT INTO public.registration (
      programme_id, event_id, learner_id, consent_version
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9003',
      'f6a290a2-730d-4d76-a81d-d133be1c9005',
      'f6a290a2-730d-4d76-a81d-d133be1c9007',
      'LOCAL-TEST-1'
    );
    RAISE EXCEPTION 'Registration with two targets was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: registration two-target XOR violation was rejected';
  END;

  BEGIN
    INSERT INTO public.status_history (to_status, changed_by)
    VALUES ('IN_REVIEW', 'f6a290a2-730d-4d76-a81d-d133be1c9001');
    RAISE EXCEPTION 'Status history without a target was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: status_history XOR violation was rejected';
  END;

  BEGIN
    INSERT INTO public.status_history (
      registration_id, enquiry_id, to_status, changed_by
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9008',
      'f6a290a2-730d-4d76-a81d-d133be1c9010',
      'IN_REVIEW',
      'f6a290a2-730d-4d76-a81d-d133be1c9001'
    );
    RAISE EXCEPTION 'Status history with two targets was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: status_history two-target XOR violation was rejected';
  END;
END;
$$;

UPDATE public.enquiry
SET status = 'CONTACTED'
WHERE id = 'f6a290a2-730d-4d76-a81d-d133be1c9010';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.status_history
    WHERE enquiry_id = 'f6a290a2-730d-4d76-a81d-d133be1c9010'
      AND from_status = 'NEW'
      AND to_status = 'CONTACTED'
      AND change_source = 'SYSTEM'
      AND changed_by IS NULL
  ) THEN
    RAISE EXCEPTION 'Automated enquiry status attribution was not recorded';
  END IF;
  RAISE NOTICE 'PASS: automated enquiry status transition was attributed to SYSTEM';
END;
$$;

UPDATE public.registration
SET status = 'RESOLVED'
WHERE id = 'f6a290a2-730d-4d76-a81d-d133be1c9008';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.status_history
    WHERE registration_id = 'f6a290a2-730d-4d76-a81d-d133be1c9008'
      AND from_status = 'IN_REVIEW'
      AND to_status = 'RESOLVED'
      AND change_source = 'SYSTEM'
      AND changed_by IS NULL
  ) THEN
    RAISE EXCEPTION 'Automated registration status attribution was not recorded';
  END IF;
  RAISE NOTICE 'PASS: automated status transition was attributed to SYSTEM';
END;
$$;

SELECT set_config(
  'app.status_actor_id',
  'f6a290a2-730d-4d76-a81d-d133be1c9001',
  true
);
UPDATE public.registration
SET status = 'IN_REVIEW'
WHERE id = 'f6a290a2-730d-4d76-a81d-d133be1c9008';
SELECT set_config('app.status_actor_id', '', true);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.status_history
    WHERE registration_id = 'f6a290a2-730d-4d76-a81d-d133be1c9008'
      AND from_status = 'RESOLVED'
      AND to_status = 'IN_REVIEW'
      AND change_source = 'STAFF'
      AND changed_by = 'f6a290a2-730d-4d76-a81d-d133be1c9001'
  ) THEN
    RAISE EXCEPTION 'Staff status transition attribution was not recorded';
  END IF;
  RAISE NOTICE 'PASS: staff status transition retained actor attribution';
END;
$$;

INSERT INTO public.email_job (
  email_type, recipient, registration_id, dedupe_key
)
VALUES (
  'registration_confirmation',
  'schema-verification-learner@example.invalid',
  'f6a290a2-730d-4d76-a81d-d133be1c9008',
  'verify:registration:confirmation:one'
);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.email_job (
      email_type, recipient, registration_id, dedupe_key
    )
    VALUES (
      'registration_confirmation',
      'schema-verification-learner@example.invalid',
      'f6a290a2-730d-4d76-a81d-d133be1c9008',
      'verify:registration:confirmation:one'
    );
    RAISE EXCEPTION 'Duplicate email notification was unexpectedly accepted';
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'PASS: duplicate email notification was rejected';
  END;
END;
$$;

UPDATE public.email_job
SET status = 'PROCESSING'
WHERE dedupe_key = 'verify:registration:confirmation:one';
UPDATE public.email_job
SET status = 'PENDING', last_error = 'Temporary verification failure'
WHERE dedupe_key = 'verify:registration:confirmation:one';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.email_job
    WHERE dedupe_key = 'verify:registration:confirmation:one'
      AND attempts = 1
      AND next_attempt_at > now()
  ) THEN
    RAISE EXCEPTION 'Email retry/backoff was not scheduled';
  END IF;
  RAISE NOTICE 'PASS: email attempt count and exponential backoff were recorded';
END;
$$;

UPDATE public.email_job
SET status = 'PROCESSING'
WHERE dedupe_key = 'verify:registration:confirmation:one';
UPDATE public.email_job
SET status = 'SENT'
WHERE dedupe_key = 'verify:registration:confirmation:one';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.email_job
    WHERE dedupe_key = 'verify:registration:confirmation:one'
      AND delivered_at IS NOT NULL
      AND retention_until >= delivered_at + interval '30 days'
  ) THEN
    RAISE EXCEPTION 'Delivered email retention was not set';
  END IF;
  RAISE NOTICE 'PASS: delivered email retention was set';
END;
$$;

INSERT INTO public.email_job (
  email_type, recipient, dedupe_key, max_attempts
)
VALUES (
  'verification_terminal_failure',
  'schema-verification@example.invalid',
  'verify:email:terminal-failure',
  1
);
UPDATE public.email_job
SET status = 'PROCESSING'
WHERE dedupe_key = 'verify:email:terminal-failure';
UPDATE public.email_job
SET status = 'PENDING', last_error = 'Exhausted attempts'
WHERE dedupe_key = 'verify:email:terminal-failure';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.email_job
    WHERE dedupe_key = 'verify:email:terminal-failure'
      AND status = 'FAILED'
      AND failed_at IS NOT NULL
      AND retention_until >= failed_at + interval '90 days'
  ) THEN
    RAISE EXCEPTION 'Exhausted email job was not terminally failed/retained';
  END IF;
  RAISE NOTICE 'PASS: exhausted email job is FAILED with retention';
END;
$$;

INSERT INTO public.audit_entry (actor_id, action, item_type, item_id)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9001',
  'schema_verify',
  'REGISTRATION',
  'f6a290a2-730d-4d76-a81d-d133be1c9008'
);

DO $$
DECLARE
  audit_id uuid;
BEGIN
  SELECT id INTO audit_id
  FROM public.audit_entry
  WHERE action = 'schema_verify'
  ORDER BY occurred_at DESC
  LIMIT 1;

  BEGIN
    UPDATE public.audit_entry
    SET action = 'tampered'
    WHERE id = audit_id;
    RAISE EXCEPTION 'audit_entry UPDATE was unexpectedly accepted';
  EXCEPTION
    WHEN SQLSTATE '55000' THEN
      RAISE NOTICE 'PASS: audit_entry UPDATE was rejected';
  END;

  BEGIN
    DELETE FROM public.audit_entry WHERE id = audit_id;
    RAISE EXCEPTION 'audit_entry DELETE was unexpectedly accepted';
  EXCEPTION
    WHEN SQLSTATE '55000' THEN
      RAISE NOTICE 'PASS: audit_entry DELETE was rejected';
  END;
END;
$$;

SELECT public.anonymise_learner('f6a290a2-730d-4d76-a81d-d133be1c9007');

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.learner
    WHERE id = 'f6a290a2-730d-4d76-a81d-d133be1c9007'
      AND anonymised_at IS NOT NULL
      AND email = 'anonymised+f6a290a2-730d-4d76-a81d-d133be1c9007@invalid.example'
      AND learning_comment IS NULL
  ) THEN
    RAISE EXCEPTION 'Learner anonymisation was not applied';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.registration
    WHERE learner_id = 'f6a290a2-730d-4d76-a81d-d133be1c9007'
      AND anonymised_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Anonymisation did not cover all registrations';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.email_job
    WHERE registration_id IN (
      SELECT id FROM public.registration
      WHERE learner_id = 'f6a290a2-730d-4d76-a81d-d133be1c9007'
    )
      AND recipient = 'schema-verification-learner@example.invalid'
  ) THEN
    RAISE EXCEPTION 'Anonymisation did not scrub queued email recipients';
  END IF;
  RAISE NOTICE 'PASS: learner anonymisation covered identity and all registrations';
END;
$$;

ROLLBACK;
