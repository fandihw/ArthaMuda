BEGIN;
ALTER TABLE public.email_verification_challenges DROP CONSTRAINT email_verification_challenges_purpose_check,
    ADD CHECK (purpose IN ('registration','password_reset'));
CREATE TABLE public.password_reset_authorizations (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    challenge_id uuid NOT NULL UNIQUE,
    token_hash bytea NOT NULL UNIQUE CHECK (octet_length(token_hash)=32),
    expires_at timestamptz(6) NOT NULL,
    used_at timestamptz(6),
    FOREIGN KEY (challenge_id,user_id) REFERENCES public.email_verification_challenges(id,user_id) ON DELETE CASCADE
);
GRANT SELECT, INSERT (id,user_id,challenge_id,token_hash,expires_at), UPDATE (used_at)
    ON public.password_reset_authorizations TO arthamuda_dev_user;
GRANT UPDATE (password_hash) ON public.users TO arthamuda_dev_user;
COMMIT;
