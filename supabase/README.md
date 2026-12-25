# Supabase

This directory holds the local configuration for your Supabase project, along with the migrations, functions, and seed data you add over time. Commit it to version control, but leave out local CLI state such as `.temp/` and any file with secrets, like `functions/.env`.

Run `supabase --help` to see what the CLI can do, or read the [local development guide](https://supabase.com/docs/guides/local-development).

[Supabase](https://supabase.com) is an open source Postgres development platform.

## Nyasa Bytes database

The schema is defined by `migrations/20261223000000_init_nyasa_bytes_schema.sql` followed by the forward hardening migration `migrations/20261223230000_review_hardening.sql`; apply them in timestamp order. The hardening migration adds/replaces constraints and indexes before installing dependent status/subtype/email triggers, and finally enables RLS for the new consent table and revokes audit mutation privileges. The migrations enable row-level security and deny client-role access by default. Do not expose password hashes or account-token hashes through client APIs. Trusted server-side mutations must use the Supabase `service_role` key; never ship that key to a browser or other client.

`seed.sql` contains lookup values and clearly marked development fixtures, including an unapproved local-only consent text. Apply migrations and seed data locally with `npx supabase db reset`. Run `verify_schema.sql` against that local database to exercise positive/negative registration, subtype, programme, status-history, audit, privacy, and email-job cases. Do not run `supabase db push` against any remote project without explicit approval.

The original v1.2 schema has 27 tables, but its ER diagram header says 26. This revision adds `consent_version`, making the implemented schema 28 tables. Event registration remains the recorded OI-2 schema decision; any external business sign-off is still outstanding. `email_job.email_type` remains non-empty text because the specification defines no finite value list. Email retry, stable dedupe keys, terminal timestamps, and 30-/90-day retention eligibility are enforced/documented by the hardening migration.

Subtype generated discriminators, composite foreign keys, membership guards, and a parent type-change trigger prevent cross-type or multiple-subtype membership. Registration FKs restrict deletion of used programmes, events, and learners; shared learners must be anonymised across all registrations via `public.anonymise_learner(uuid)`. Server code can set transaction-local `app.status_actor_id` before status changes to preserve staff attribution; absent that setting, automatic history rows are labeled `SYSTEM`. The audit table has append-only triggers and revoked UPDATE/DELETE/TRUNCATE privileges.

### Diagram updates

Update the ER diagram count to 28 for this revised schema and resolve its original 26-vs-27 discrepancy against the v1.2 section 1 and relational caption. Add `learner` and its one-to-many `registration` relationship, `consent_version` references from `registration` and `enquiry`, and the revised registration XOR/unique rules. Show content subtype discriminator guards, programme fee/deadline rules, `media_usage.sort_order`, email retry/dedupe/retention fields, and system/staff status-history attribution.
