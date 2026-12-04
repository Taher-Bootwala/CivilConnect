-- ============================================================================
-- CivilHand: Google OAuth, Date of Birth (DOB), and Expanded Profile Schema Update
-- Run this script in the Supabase SQL Editor (Dashboard -> SQL Editor -> New Query)
-- ============================================================================

-- 1. Make phone column nullable (to allow initial Google OAuth sign-in before phone is saved)
ALTER TABLE public.profiles 
  ALTER COLUMN phone DROP NOT NULL;

-- 2. Add first_name, last_name, gender, dob, and age columns to public.profiles
ALTER TABLE public.profiles 
  ADD COLUMN IF NOT EXISTS first_name TEXT,
  ADD COLUMN IF NOT EXISTS last_name TEXT,
  ADD COLUMN IF NOT EXISTS gender TEXT,
  ADD COLUMN IF NOT EXISTS dob DATE,
  ADD COLUMN IF NOT EXISTS age INT;

-- 3. Update existing profiles with first_name and last_name from full_name if empty
UPDATE public.profiles
SET 
  first_name = COALESCE(first_name, split_part(full_name, ' ', 1)),
  last_name = COALESCE(last_name, CASE 
    WHEN position(' ' in full_name) > 0 
    THEN substring(full_name from position(' ' in full_name) + 1)
    ELSE '' 
  END)
WHERE first_name IS NULL OR last_name IS NULL;

-- 4. Create or Replace Trigger Function to handle Google OAuth and Email Signups automatically
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
DECLARE
  v_full_name TEXT;
  v_first_name TEXT;
  v_last_name TEXT;
  v_role user_role := 'customer';
BEGIN
  -- Extract full name from raw user metadata
  v_full_name := COALESCE(
    NEW.raw_user_meta_data->>'full_name',
    NEW.raw_user_meta_data->>'name',
    ''
  );

  -- Extract given name or derive from full name
  v_first_name := COALESCE(
    NEW.raw_user_meta_data->>'given_name',
    split_part(v_full_name, ' ', 1),
    ''
  );

  -- Extract family name or derive from full name
  v_last_name := COALESCE(
    NEW.raw_user_meta_data->>'family_name',
    CASE 
      WHEN position(' ' in v_full_name) > 0 
      THEN substring(v_full_name from position(' ' in v_full_name) + 1)
      ELSE '' 
    END
  );

  -- Determine role if specified in metadata
  IF NEW.raw_user_meta_data->>'role' = 'professional' THEN
    v_role := 'professional';
  ELSIF NEW.raw_user_meta_data->>'role' = 'admin' THEN
    v_role := 'admin';
  ELSE
    v_role := 'customer';
  END IF;

  -- Upsert into public.profiles
  INSERT INTO public.profiles (
    id,
    role,
    full_name,
    first_name,
    last_name,
    email,
    phone,
    avatar_url,
    is_active,
    created_at,
    updated_at
  )
  VALUES (
    NEW.id,
    v_role,
    v_full_name,
    v_first_name,
    v_last_name,
    NEW.email,
    NEW.phone,
    COALESCE(NEW.raw_user_meta_data->>'avatar_url', NEW.raw_user_meta_data->>'picture'),
    TRUE,
    NOW(),
    NOW()
  )
  ON CONFLICT (id) DO UPDATE SET
    email = COALESCE(EXCLUDED.email, public.profiles.email),
    full_name = CASE WHEN public.profiles.full_name = '' THEN EXCLUDED.full_name ELSE public.profiles.full_name END,
    first_name = COALESCE(public.profiles.first_name, EXCLUDED.first_name),
    last_name = COALESCE(public.profiles.last_name, EXCLUDED.last_name),
    avatar_url = COALESCE(public.profiles.avatar_url, EXCLUDED.avatar_url),
    updated_at = NOW();

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 5. Ensure the auth trigger is active on auth.users
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT OR UPDATE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 6. Add/Verify RLS Policies on profiles so users can read and update their own full profile
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  CREATE POLICY "Users can view all active profiles"
    ON public.profiles FOR SELECT
    USING (is_active = TRUE);
EXCEPTION WHEN duplicate_object THEN null; END $$;

DO $$ BEGIN
  CREATE POLICY "Users can update their own profile"
    ON public.profiles FOR UPDATE
    USING (auth.uid() = id)
    WITH CHECK (auth.uid() = id);
EXCEPTION WHEN duplicate_object THEN null; END $$;

DO $$ BEGIN
  CREATE POLICY "Users can insert their own profile"
    ON public.profiles FOR INSERT
    WITH CHECK (auth.uid() = id);
EXCEPTION WHEN duplicate_object THEN null; END $$;

