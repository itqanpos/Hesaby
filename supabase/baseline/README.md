# Database baseline (production schema reference)

`hesaby_production_baseline.sql` is a **schema-only** snapshot of the production
database (72 tables, 216 functions, 103 triggers, 199 RLS policies, 3 views,
172 indexes, and grants), built from the production catalog itself.

## What it is for

The migrations in `supabase/migrations/` **do not rebuild production**. A large
part of the system (the whole sales-rep app, `admin_*` helpers,
`create_invoice_atomic`, `next_*_number`, the cash triggers) was created
straight in the database and never written as a migration. This file is the
emergency reference for what production actually contains.

## What it is not

* **No data.** Schema only.
* **No owners.** Roles and ownership are stripped; grants follow Supabase's
  aggregated patterns (`authenticated`, `anon`, `service_role`).
* **Never run against production.** It is a reference, not a migration.

## Rule going forward

Every new function, trigger or policy change ships as a migration in
`supabase/migrations/` **in the same pull request** as the code that needs it,
so this file stays a snapshot and the gap does not grow again.

## Redactions

The key inside `public.notify_send_push()` is replaced with
`PUT_PUSH_SECRET_HERE` (the function already treats a `PUT_%` value as a no-op).
The real value is a Supabase secret key stored **in the function body** in
production; it is not committed here. It should be rotated and moved to a
Postgres setting (`current_setting('app.push_secret', true)`) so the schema
never carries a credential again.
