BEGIN;

-- Rollback for Migration 017 (removes only newly added index and columns; preserves all user rows)
DROP INDEX IF EXISTS public.idx_users_email_lower_unique;

ALTER TABLE public.users
  DROP COLUMN IF EXISTS email_verification_last_sent_at,
  DROP COLUMN IF EXISTS email_verification_pending_email,
  DROP COLUMN IF EXISTS email_verification_otp_attempts,
  DROP COLUMN IF EXISTS email_verification_otp_expires_at,
  DROP COLUMN IF EXISTS email_verification_otp_hash,
  DROP COLUMN IF EXISTS password_reset_last_sent_at,
  DROP COLUMN IF EXISTS password_reset_otp_attempts,
  DROP COLUMN IF EXISTS password_reset_otp_expires_at,
  DROP COLUMN IF EXISTS password_reset_otp_hash,
  DROP COLUMN IF EXISTS token_version,
  DROP COLUMN IF EXISTS email_verified_at;

COMMIT;
