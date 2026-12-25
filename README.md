# Nyasa Bytes database

PostgreSQL schema and seed data for Nyasa Bytes, managed with the Supabase CLI.

## Design decisions (ADR notes)

- **Content subtypes:** the six subtype tables use fixed generated `item_type` values and composite foreign keys to `content_item(id, item_type)`. Guards reject a mismatched or second subtype, and a parent item's type cannot change while its subtype row exists. Deleting a parent cascades to its subtype.
- **Registrations (OI-2):** event registration remains supported. Exactly one of `programme_id` or `event_id` is required; partial unique indexes allow at most one registration per learner and programme, and per learner and event. OI-2's external business sign-off should still be tracked separately.
- **Programmes:** free programmes may have no fee or a zero fee; paid programmes require a positive fee. Any supplied registration deadline requires a start date and must precede it. `OPEN` programmes require both dates, a fee/free designation, and a deadline that has not passed. A trigger prevents opening or keeping a programme open past its deadline.
- **Consent and learner privacy:** consent text is versioned in `consent_version` and referenced by enquiries and registrations. Existing versions without recoverable source text are marked for reconciliation; the local seed wording is not production consent. `anonymise_learner(uuid)` scrubs the learner once across all registrations and their queued email recipients while retaining registration, consent, and status history. Registration prevents deleting a referenced learner.
- **Media and emails:** `media_usage.sort_order` orders media per content item and field. Email jobs have `PENDING`, `PROCESSING`, `SENT`, and `FAILED` states, attempt limits and exponential retry scheduling. `email_type` is non-empty text because the specification gives no vocabulary; legacy blank values are normalized to `legacy_unknown`. Producers must supply a stable `dedupe_key`; uniqueness prevents duplicate enqueueing. Sent/failed jobs receive 30-/90-day `retention_until` dates; a separately managed retention task must purge eligible rows.
- **Integrity and history:** case-insensitive email uniqueness is enforced for staff and learners; FK columns are indexed. Delete actions are explicit: owned/association rows cascade, submissions and consent references restrict deletion, optional assignments use `SET NULL`, and status history cascades with its submission while staff attribution is restricted. Status transitions are recorded automatically; server code sets transaction-local `app.status_actor_id` for staff actions, otherwise the history row is attributed to `SYSTEM`. `audit_entry` is append-only through update/delete/truncate triggers and revoked mutation privileges.

## Diagram / specification sync

The original v1.2 section 1 and relational-model caption count 27 tables, while the ER diagram header says 26. The original schema has 27 tables; this revision adds `consent_version`, so the revised schema has 28. Update the diagram header and caption to the agreed count, include the `learner` entity and its one-to-many `registration` relationship, and show `consent_version` referenced by both `registration` and `enquiry`. Update the registration XOR and per-target uniqueness, subtype discriminator/composite-FK guards, programme free/paid/deadline rules, media ordering, email-job lifecycle/dedupe/retention fields, and status-history system attribution.

## Local workflow

```powershell
npx supabase start
npx supabase db reset
```

After the local database is available, run `supabase/verify_schema.sql` using a PostgreSQL client. The script runs positive and negative checks in a transaction and rolls back its fixtures. See [supabase/README.md](./supabase/README.md) for Supabase access and migration notes. Do not link or push to a remote project without explicit approval.
