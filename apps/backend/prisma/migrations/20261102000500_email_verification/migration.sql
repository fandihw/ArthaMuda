BEGIN;

ALTER TABLE public.rate_limit_events DROP CONSTRAINT rate_limit_events_rule_check,
    ADD CONSTRAINT rate_limit_events_rule_check
    CHECK (rule IN ('login_failure','verification_source','verification_issue'));

CREATE TABLE public.email_verification_challenges (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    email text NOT NULL,
    purpose text NOT NULL CHECK (purpose = 'registration'),
    code_digest bytea NOT NULL CHECK (octet_length(code_digest) = 32),
    sent_at timestamptz(6) NOT NULL,
    expires_at timestamptz(6) NOT NULL CHECK (expires_at = sent_at + interval '10 minutes'),
    attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count BETWEEN 0 AND 5),
    consumed_at timestamptz(6),
    invalidated_at timestamptz(6),
    UNIQUE (id,user_id)
);
CREATE INDEX email_challenges_user_purpose_sent_idx
    ON public.email_verification_challenges(user_id,purpose,sent_at DESC);
GRANT INSERT (id,email,password_hash,timezone), UPDATE (email_verified_at,updated_at)
    ON public.users TO arthamuda_dev_user;
GRANT SELECT, INSERT (id,user_id,email,purpose,code_digest,sent_at,expires_at),
    UPDATE (attempt_count,consumed_at,invalidated_at)
    ON public.email_verification_challenges TO arthamuda_dev_user;

COMMIT;
