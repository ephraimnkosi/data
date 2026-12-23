CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

CREATE TYPE public.staff_role AS ENUM (
  'ADMINISTRATOR',
  'CONTENT_MANAGER',
  'TRAINING_MANAGER'
);

CREATE TYPE public.staff_state AS ENUM (
  'INVITED',
  'ACTIVE',
  'REMOVED'
);

CREATE TYPE public.account_token_purpose AS ENUM (
  'INVITE',
  'RESET'
);

CREATE TYPE public.content_item_type AS ENUM (
  'SERVICE',
  'PROJECT',
  'PROGRAMME',
  'EVENT',
  'PAGE_CONTENT',
  'ANNOUNCEMENT'
);

CREATE TYPE public.content_state AS ENUM (
  'DRAFT',
  'PUBLISHED',
  'ARCHIVED'
);

CREATE TYPE public.media_mime_type AS ENUM (
  'PNG',
  'JPEG'
);

CREATE TYPE public.event_status AS ENUM (
  'UPCOMING',
  'PLANNED',
  'COMPLETED'
);

CREATE TYPE public.programme_registration_status AS ENUM (
  'OPEN',
  'COMING_SOON',
  'IN_PROGRESS',
  'COMPLETED',
  'CLOSED'
);

CREATE TYPE public.registration_status AS ENUM (
  'IN_REVIEW',
  'RESOLVED'
);

CREATE TYPE public.enquiry_status AS ENUM (
  'NEW',
  'CONTACTED',
  'ARCHIVED'
);

-- v1.2 does not enumerate email-job status values; these define the queue lifecycle.
CREATE TYPE public.email_job_status AS ENUM (
  'PENDING',
  'PROCESSING',
  'SENT',
  'FAILED'
);

CREATE TABLE public.staff_account (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  email text NOT NULL,
  password_hash text,
  role public.staff_role NOT NULL,
  state public.staff_state NOT NULL DEFAULT 'INVITED'
);

CREATE UNIQUE INDEX staff_account_email_lower_uq
  ON public.staff_account (lower(email));
CREATE INDEX staff_account_state_idx
  ON public.staff_account (state);

CREATE TABLE public.instructor (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL
);

CREATE TABLE public.content_item (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_type public.content_item_type NOT NULL,
  title text NOT NULL,
  slug text NOT NULL,
  state public.content_state NOT NULL DEFAULT 'DRAFT',
  version_no integer NOT NULL DEFAULT 1 CHECK (version_no > 0),
  working_copy jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT content_item_type_slug_key UNIQUE (item_type, slug),
  CONSTRAINT content_item_id_type_key UNIQUE (id, item_type)
);

CREATE INDEX content_item_state_idx ON public.content_item (state);
CREATE INDEX content_item_slug_idx ON public.content_item (slug);

CREATE TABLE public.account_token (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id uuid NOT NULL REFERENCES public.staff_account (id) ON DELETE CASCADE,
  purpose public.account_token_purpose NOT NULL,
  token_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  used_at timestamptz
);

CREATE INDEX account_token_staff_id_idx ON public.account_token (staff_id);
CREATE INDEX account_token_expires_at_idx ON public.account_token (expires_at);

CREATE TABLE public.staff_assignment (
  staff_id uuid NOT NULL REFERENCES public.staff_account (id) ON DELETE CASCADE,
  content_item_id uuid NOT NULL REFERENCES public.content_item (id) ON DELETE CASCADE,
  PRIMARY KEY (staff_id, content_item_id)
);

CREATE INDEX staff_assignment_content_item_id_idx
  ON public.staff_assignment (content_item_id);

CREATE TABLE public.instructor_assignment (
  staff_id uuid NOT NULL REFERENCES public.staff_account (id) ON DELETE CASCADE,
  instructor_id uuid NOT NULL REFERENCES public.instructor (id) ON DELETE CASCADE,
  PRIMARY KEY (staff_id, instructor_id)
);

CREATE INDEX instructor_assignment_instructor_id_idx
  ON public.instructor_assignment (instructor_id);

CREATE TABLE public.audit_entry (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid REFERENCES public.staff_account (id) ON DELETE SET NULL,
  action text NOT NULL,
  item_type text NOT NULL,
  item_id uuid NOT NULL,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX audit_entry_actor_id_idx ON public.audit_entry (actor_id);
CREATE INDEX audit_entry_occurred_at_idx ON public.audit_entry (occurred_at);

CREATE FUNCTION public.reject_audit_entry_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'audit_entry is append-only'
    USING ERRCODE = '55000';
END;
$$;

CREATE TRIGGER audit_entry_no_update_or_delete
  BEFORE UPDATE OR DELETE ON public.audit_entry
  FOR EACH ROW EXECUTE FUNCTION public.reject_audit_entry_mutation();

CREATE TRIGGER audit_entry_no_truncate
  BEFORE TRUNCATE ON public.audit_entry
  FOR EACH STATEMENT EXECUTE FUNCTION public.reject_audit_entry_mutation();

CREATE TABLE public.app_setting (
  key text PRIMARY KEY,
  value text NOT NULL
);

CREATE TABLE public.content_version (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  content_item_id uuid NOT NULL REFERENCES public.content_item (id) ON DELETE CASCADE,
  version_no integer NOT NULL CHECK (version_no > 0),
  snapshot jsonb NOT NULL,
  published_by uuid NOT NULL REFERENCES public.staff_account (id),
  published_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT content_version_item_version_key UNIQUE (content_item_id, version_no)
);

CREATE INDEX content_version_published_at_idx
  ON public.content_version (published_at);
CREATE INDEX content_version_published_by_idx
  ON public.content_version (published_by);

CREATE TABLE public.slug_redirect (
  item_type public.content_item_type NOT NULL,
  old_slug text NOT NULL,
  content_item_id uuid NOT NULL,
  PRIMARY KEY (item_type, old_slug),
  CONSTRAINT slug_redirect_content_item_type_fk
    FOREIGN KEY (content_item_id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE
);

CREATE INDEX slug_redirect_content_item_id_idx
  ON public.slug_redirect (content_item_id);

CREATE TABLE public.media (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  storage_key text NOT NULL UNIQUE,
  display_name text NOT NULL,
  alt_text text NOT NULL,
  mime_type public.media_mime_type NOT NULL,
  size_bytes bigint NOT NULL CHECK (size_bytes >= 0),
  uploaded_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX media_uploaded_at_idx ON public.media (uploaded_at);

CREATE TABLE public.media_usage (
  media_id uuid NOT NULL REFERENCES public.media (id) ON DELETE CASCADE,
  content_item_id uuid NOT NULL REFERENCES public.content_item (id) ON DELETE CASCADE,
  field_name text NOT NULL,
  PRIMARY KEY (media_id, content_item_id, field_name)
);

CREATE INDEX media_usage_content_item_id_idx
  ON public.media_usage (content_item_id);

CREATE TABLE public.service_category (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  display_order integer NOT NULL DEFAULT 0
);

CREATE TABLE public.project (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('PROJECT'::public.content_item_type) STORED,
  disclosure text,
  problem text NOT NULL,
  solution text NOT NULL,
  screenshot_description text,
  CONSTRAINT project_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE
);

CREATE TABLE public.service (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('SERVICE'::public.content_item_type) STORED,
  category_id uuid NOT NULL REFERENCES public.service_category (id),
  related_project_id uuid REFERENCES public.project (id) ON DELETE SET NULL,
  short_description text NOT NULL,
  detail text NOT NULL,
  target_audience text,
  problems_solved text,
  key_deliverables text,
  button_label text,
  display_order integer NOT NULL DEFAULT 0,
  is_featured boolean NOT NULL DEFAULT false,
  CONSTRAINT service_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE
);

CREATE INDEX service_category_id_idx ON public.service (category_id);
CREATE INDEX service_related_project_id_idx ON public.service (related_project_id);

CREATE TABLE public.technology (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE
);

CREATE TABLE public.project_technology (
  project_id uuid NOT NULL REFERENCES public.project (id) ON DELETE CASCADE,
  technology_id uuid NOT NULL REFERENCES public.technology (id) ON DELETE CASCADE,
  PRIMARY KEY (project_id, technology_id)
);

CREATE INDEX project_technology_technology_id_idx
  ON public.project_technology (technology_id);

CREATE TABLE public.page_content (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('PAGE_CONTENT'::public.content_item_type) STORED,
  content_type text NOT NULL,
  fields jsonb NOT NULL,
  CONSTRAINT page_content_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE
);

CREATE TABLE public.announcement (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('ANNOUNCEMENT'::public.content_item_type) STORED,
  body text NOT NULL,
  show_from timestamptz,
  show_until timestamptz,
  CONSTRAINT announcement_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE,
  CONSTRAINT announcement_show_window_check
    CHECK (show_from IS NULL OR show_until IS NULL OR show_until >= show_from)
);

CREATE INDEX announcement_show_from_idx ON public.announcement (show_from);
CREATE INDEX announcement_show_until_idx ON public.announcement (show_until);

CREATE TABLE public.event (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('EVENT'::public.content_item_type) STORED,
  event_type text NOT NULL,
  starts_at timestamptz,
  location_or_format text NOT NULL,
  description text NOT NULL,
  event_status public.event_status NOT NULL,
  registration_link text,
  CONSTRAINT event_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE
);

CREATE INDEX event_starts_at_idx ON public.event (starts_at);
CREATE INDEX event_status_idx ON public.event (event_status);

CREATE TABLE public.programme (
  id uuid PRIMARY KEY,
  item_type public.content_item_type
    GENERATED ALWAYS AS ('PROGRAMME'::public.content_item_type) STORED,
  instructor_id uuid REFERENCES public.instructor (id) ON DELETE SET NULL,
  format text NOT NULL,
  level text NOT NULL,
  topic text NOT NULL,
  short_description text NOT NULL,
  description text NOT NULL,
  duration text NOT NULL,
  skills text[] NOT NULL DEFAULT ARRAY[]::text[],
  learning_outcomes jsonb,
  curriculum jsonb,
  faqs jsonb,
  prerequisites text,
  payment_instructions text,
  start_date date,
  registration_deadline date,
  fee_mwk numeric(12, 2) CHECK (fee_mwk IS NULL OR fee_mwk >= 0),
  is_free boolean NOT NULL DEFAULT false,
  is_featured boolean NOT NULL DEFAULT false,
  registration_status public.programme_registration_status NOT NULL DEFAULT 'COMING_SOON',
  CONSTRAINT programme_content_item_type_fk
    FOREIGN KEY (id, item_type)
    REFERENCES public.content_item (id, item_type)
    ON DELETE CASCADE,
  CONSTRAINT programme_open_requirements_check
    CHECK (
      registration_status <> 'OPEN'
      OR (
        start_date IS NOT NULL
        AND registration_deadline IS NOT NULL
        AND registration_deadline < start_date
        AND (fee_mwk IS NOT NULL OR is_free = true)
      )
    )
);

CREATE INDEX programme_instructor_id_idx ON public.programme (instructor_id);
CREATE INDEX programme_start_date_idx ON public.programme (start_date);
CREATE INDEX programme_registration_deadline_idx
  ON public.programme (registration_deadline);
CREATE INDEX programme_registration_status_idx
  ON public.programme (registration_status);

CREATE TABLE public.learner (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name text NOT NULL,
  email text NOT NULL,
  current_experience text,
  learning_comment text
);

CREATE UNIQUE INDEX learner_email_lower_uq ON public.learner (lower(email));

CREATE TABLE public.enquiry_topic (
  code text PRIMARY KEY,
  label text NOT NULL,
  staff_group text NOT NULL
);

CREATE TABLE public.enquiry (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  topic_code text NOT NULL REFERENCES public.enquiry_topic (code),
  service_id uuid REFERENCES public.service (id) ON DELETE SET NULL,
  owner_id uuid REFERENCES public.staff_account (id) ON DELETE SET NULL,
  name text NOT NULL,
  email text NOT NULL,
  message text NOT NULL,
  organisation text,
  timeframe text,
  budget_range text,
  consent_version text NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  status public.enquiry_status NOT NULL DEFAULT 'NEW',
  notes text,
  anonymised_at timestamptz
);

CREATE INDEX enquiry_service_id_idx ON public.enquiry (service_id);
CREATE INDEX enquiry_owner_id_idx ON public.enquiry (owner_id);
CREATE INDEX enquiry_received_at_idx ON public.enquiry (received_at);
CREATE INDEX enquiry_status_idx ON public.enquiry (status);
CREATE INDEX enquiry_email_lower_idx ON public.enquiry (lower(email));

CREATE TABLE public.registration (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  programme_id uuid REFERENCES public.programme (id),
  event_id uuid REFERENCES public.event (id),
  learner_id uuid NOT NULL REFERENCES public.learner (id),
  consent_version text NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  status public.registration_status NOT NULL DEFAULT 'IN_REVIEW',
  notes text,
  anonymised_at timestamptz,
  CONSTRAINT registration_exactly_one_target_check
    CHECK ((programme_id IS NOT NULL) <> (event_id IS NOT NULL))
);

CREATE UNIQUE INDEX registration_programme_learner_uq
  ON public.registration (programme_id, learner_id)
  WHERE programme_id IS NOT NULL;
CREATE INDEX registration_event_id_idx ON public.registration (event_id);
CREATE INDEX registration_learner_id_idx ON public.registration (learner_id);
CREATE INDEX registration_received_at_idx ON public.registration (received_at);
CREATE INDEX registration_status_idx ON public.registration (status);

CREATE TABLE public.status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  registration_id uuid REFERENCES public.registration (id) ON DELETE CASCADE,
  enquiry_id uuid REFERENCES public.enquiry (id) ON DELETE CASCADE,
  from_status text,
  to_status text NOT NULL,
  changed_by uuid NOT NULL REFERENCES public.staff_account (id),
  changed_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT status_history_exactly_one_target_check
    CHECK ((registration_id IS NOT NULL) <> (enquiry_id IS NOT NULL))
);

CREATE INDEX status_history_registration_id_idx
  ON public.status_history (registration_id);
CREATE INDEX status_history_enquiry_id_idx ON public.status_history (enquiry_id);
CREATE INDEX status_history_changed_at_idx ON public.status_history (changed_at);

CREATE TABLE public.email_job (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email_type text NOT NULL,
  recipient text NOT NULL,
  registration_id uuid REFERENCES public.registration (id) ON DELETE SET NULL,
  enquiry_id uuid REFERENCES public.enquiry (id) ON DELETE SET NULL,
  staff_id uuid REFERENCES public.staff_account (id) ON DELETE SET NULL,
  status public.email_job_status NOT NULL DEFAULT 'PENDING',
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at timestamptz,
  last_error text
);

-- v1.2 does not enumerate email_type values, so this remains text.
CREATE INDEX email_job_registration_id_idx ON public.email_job (registration_id);
CREATE INDEX email_job_enquiry_id_idx ON public.email_job (enquiry_id);
CREATE INDEX email_job_staff_id_idx ON public.email_job (staff_id);
CREATE INDEX email_job_status_next_attempt_idx
  ON public.email_job (status, next_attempt_at);
CREATE INDEX email_job_recipient_lower_idx
  ON public.email_job (lower(recipient));

-- Hash-bearing tables are not readable by client roles, independently of RLS.
REVOKE SELECT ON TABLE public.staff_account, public.account_token
  FROM anon, authenticated;

-- Subtype rows cascade on parent deletion. Their generated item_type values and
-- composite FKs prevent mismatched types and reject parent type changes while a
-- subtype exists (the default ON UPDATE action is NO ACTION).

-- With no client-facing permissive policies, RLS denies all anon/authenticated
-- access. Trusted server-side mutations use service_role, which bypasses RLS.
DO $$
DECLARE
  table_name text;
BEGIN
  FOREACH table_name IN ARRAY ARRAY[
    'staff_account',
    'account_token',
    'staff_assignment',
    'instructor_assignment',
    'audit_entry',
    'app_setting',
    'content_item',
    'content_version',
    'slug_redirect',
    'media',
    'media_usage',
    'service_category',
    'service',
    'project',
    'technology',
    'project_technology',
    'page_content',
    'announcement',
    'event',
    'instructor',
    'programme',
    'learner',
    'enquiry_topic',
    'enquiry',
    'registration',
    'status_history',
    'email_job'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', table_name);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', table_name);
    EXECUTE format(
      'CREATE POLICY deny_client_access ON public.%I AS RESTRICTIVE '
      'FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)',
      table_name
    );
  END LOOP;
END;
$$;
