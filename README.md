# Nyasa Bytes database

PostgreSQL schema and seed data for Nyasa Bytes, managed with the Supabase CLI.

## Local workflow

```powershell
npx supabase start
npx supabase db reset
```

After the local database is available, run `supabase/verify_schema.sql` using a PostgreSQL client to check the registration XOR and uniqueness constraints and the `OPEN` programme requirements. See [supabase/README.md](./supabase/README.md) for the schema notes and access policy.
