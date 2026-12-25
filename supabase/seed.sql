INSERT INTO public.enquiry_topic (code, label, staff_group)
VALUES
  ('GENERAL', 'General enquiry', 'ADMINISTRATOR'),
  ('SERVICES', 'Services', 'CONTENT_MANAGER'),
  ('TRAINING', 'Training', 'TRAINING_MANAGER')
ON CONFLICT (code) DO UPDATE
SET label = EXCLUDED.label,
    staff_group = EXCLUDED.staff_group;

INSERT INTO public.service_category (name, display_order)
VALUES
  ('General services', 0),
  ('Seed-only test category', 999)
ON CONFLICT (name) DO UPDATE
SET display_order = EXCLUDED.display_order;

INSERT INTO public.app_setting (key, value)
VALUES
  ('default_currency', 'MWK'),
  ('seed_mode', 'development')
ON CONFLICT (key) DO UPDATE
SET value = EXCLUDED.value;

INSERT INTO public.consent_version (version, consent_text, requires_reconciliation)
VALUES (
  'LOCAL-TEST-1',
  'Development fixture only. Replace with approved consent wording before production use.',
  true
)
ON CONFLICT (version) DO UPDATE
SET consent_text = EXCLUDED.consent_text,
    requires_reconciliation = EXCLUDED.requires_reconciliation;

-- Non-production fixture for local development only.
INSERT INTO public.content_item (
  id, item_type, title, slug, state, version_no, working_copy
)
VALUES (
  'd35c1b3e-4107-4c50-8b66-3b1cfd07d003',
  'SERVICE',
  'Seed-only example service',
  'seed-only-example-service',
  'DRAFT',
  1,
  '{"seed_fixture": true}'::jsonb
)
ON CONFLICT (id) DO UPDATE
SET item_type = EXCLUDED.item_type,
    title = EXCLUDED.title,
    slug = EXCLUDED.slug,
    state = EXCLUDED.state,
    version_no = EXCLUDED.version_no,
    working_copy = EXCLUDED.working_copy,
    updated_at = now();

INSERT INTO public.service (
  id, category_id, short_description, detail, display_order, is_featured
)
SELECT
  'd35c1b3e-4107-4c50-8b66-3b1cfd07d003',
  category.id,
  'Local seed fixture; not a production offering.',
  'This service exists only to validate the local schema and seed workflow.',
  999,
  false
FROM public.service_category AS category
WHERE category.name = 'Seed-only test category'
ON CONFLICT (id) DO UPDATE
SET category_id = EXCLUDED.category_id,
    short_description = EXCLUDED.short_description,
    detail = EXCLUDED.detail,
    display_order = EXCLUDED.display_order,
    is_featured = EXCLUDED.is_featured;
