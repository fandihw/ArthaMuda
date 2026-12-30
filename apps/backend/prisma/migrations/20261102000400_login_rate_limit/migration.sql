BEGIN;

CREATE TABLE public.rate_limit_events (
    id uuid PRIMARY KEY,
    rule text NOT NULL CHECK (rule IN ('login_failure')),
    subject_digest bytea NOT NULL CHECK (octet_length(subject_digest) = 32),
    occurred_at timestamptz(6) NOT NULL,
    expires_at timestamptz(6) NOT NULL CHECK (expires_at > occurred_at)
);
CREATE INDEX rate_limit_events_rule_subject_digest_occurred_at_idx
    ON public.rate_limit_events(rule, subject_digest, occurred_at);
CREATE INDEX rate_limit_events_expires_at_idx ON public.rate_limit_events(expires_at);

GRANT SELECT (email, password_hash, timezone) ON public.users TO arthamuda_dev_user;
GRANT INSERT (id, user_id, token_hash, issued_at, expires_at)
    ON public.sessions TO arthamuda_dev_user;
GRANT SELECT, INSERT ON public.rate_limit_events TO arthamuda_dev_user;

COMMIT;
