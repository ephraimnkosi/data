# Supabase

This directory holds the local configuration for your Supabase project, along with the migrations, functions, and seed data you add over time. Commit it to version control, but leave out local CLI state such as `.temp/` and any file with secrets, like `functions/.env`.

Run `supabase --help` to see what the CLI can do, or read the [local development guide](https://supabase.com/docs/guides/local-development).

[Supabase](https://supabase.com) is an open source Postgres development platform.

## Nyasa Bytes database

The schema is defined in `migrations/20261223000000_init_nyasa_bytes_schema.sql`. It enables row-level security and denies client-role access by default. Do not expose password hashes or account-token hashes through client APIs. Trusted server-side mutations must use the Supabase `service_role` key; never ship that key to a browser or other client.

`seed.sql` contains lookup values and clearly marked development fixtures. Apply migrations and seed data locally with `npx supabase db reset`. Run `verify_schema.sql` against that local database to exercise the registration and `OPEN` programme constraints. Do not run `supabase db push` against a production project without explicit approval.

The v1.2 section 1 listing and relational-model caption say 27 tables; the ER diagram header says 26, so the diagram count is inconsistent by one. The ER-diagram caption describes main entities and cardinalities, while supporting records are shown in the relational model. The specification names `email_job.status` but does not enumerate its values; the migration uses `PENDING`, `PROCESSING`, `SENT`, and `FAILED`. Event registrations are included as requested, although the source marks that relationship as depending on open issue OI-2; the issue's business decision remains unresolved.

The schema leaves `email_job.email_type` as text because v1.2 does not define an allowed-value list. Each content subtype cascades on parent deletion and has a generated, fixed `item_type` discriminator with a composite foreign key; changing a parent's `item_type` while a subtype exists is rejected by the foreign key's default `ON UPDATE NO ACTION`.
