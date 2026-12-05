-- Preserve foreign keys, IDs and the existing professional account records.
ALTER TYPE public.user_role RENAME VALUE 'professional' TO 'worker';
ALTER TYPE public.user_role ADD VALUE 'super_admin';
