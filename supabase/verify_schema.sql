-- Run against a fresh local database after `npx supabase db reset`.
-- The transaction rolls back all verification fixtures.
BEGIN;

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
    'PROGRAMME',
    'Valid verification programme',
    'schema-verification-programme',
    'DRAFT'
  ),
  (
    'f6a290a2-730d-4d76-a81d-d133be1c9003',
    'PROGRAMME',
    'Invalid verification programme',
    'schema-verification-invalid-programme',
    'DRAFT'
  );

INSERT INTO public.programme (
  id, format, level, topic, short_description, description, duration, skills,
  start_date, registration_deadline, fee_mwk, registration_status
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9002',
  'Online',
  'Beginner',
  'Verification',
  'A valid fixture.',
  'A valid programme used to test the constraints.',
  'One week',
  ARRAY['testing'],
  DATE '2027-02-01',
  DATE '2027-01-31',
  100.00,
  'OPEN'
);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.programme (
      id, format, level, topic, short_description, description, duration,
      registration_status
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9003',
      'Online',
      'Beginner',
      'Verification',
      'An invalid fixture.',
      'An OPEN programme missing its required dates and fee.',
      'One week',
      'OPEN'
    );
    RAISE EXCEPTION 'Invalid OPEN programme was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: invalid OPEN programme was rejected';
  END;
END;
$$;

INSERT INTO public.learner (id, full_name, email)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9004',
  'Schema Verification Learner',
  'schema-verification-learner@example.invalid'
);

INSERT INTO public.registration (
  id, programme_id, learner_id, consent_version
)
VALUES (
  'f6a290a2-730d-4d76-a81d-d133be1c9005',
  'f6a290a2-730d-4d76-a81d-d133be1c9002',
  'f6a290a2-730d-4d76-a81d-d133be1c9004',
  'verification'
);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.registration (
      id, programme_id, learner_id, consent_version
    )
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9006',
      'f6a290a2-730d-4d76-a81d-d133be1c9002',
      'f6a290a2-730d-4d76-a81d-d133be1c9004',
      'verification'
    );
    RAISE EXCEPTION 'Duplicate programme registration was unexpectedly accepted';
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'PASS: duplicate programme registration was rejected';
  END;
END;
$$;

DO $$
BEGIN
  BEGIN
    INSERT INTO public.registration (learner_id, consent_version)
    VALUES (
      'f6a290a2-730d-4d76-a81d-d133be1c9004',
      'verification'
    );
    RAISE EXCEPTION 'Registration without a target was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: registration XOR violation was rejected';
  END;

  BEGIN
    INSERT INTO public.status_history (to_status, changed_by)
    VALUES (
      'IN_REVIEW',
      'f6a290a2-730d-4d76-a81d-d133be1c9001'
    );
    RAISE EXCEPTION 'Status history without a target was unexpectedly accepted';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: status_history XOR violation was rejected';
  END;
END;
$$;

ROLLBACK;
