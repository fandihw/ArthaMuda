BEGIN;

CREATE TABLE public.users (
    id uuid PRIMARY KEY,
    email text NOT NULL UNIQUE CHECK (email <> '' AND email = lower(btrim(email))),
    password_hash text NOT NULL,
    email_verified_at timestamptz(6),
    created_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    balance_version bigint NOT NULL DEFAULT 0 CHECK (balance_version >= 0),
    timezone text NOT NULL
);

CREATE TABLE public.sessions (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    token_hash bytea NOT NULL UNIQUE CHECK (octet_length(token_hash) = 32),
    issued_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at timestamptz(6) NOT NULL,
    revoked_at timestamptz(6),
    CHECK (expires_at = issued_at + interval '168 hours')
);
CREATE INDEX sessions_user_id_idx ON public.sessions(user_id);

REVOKE ALL ON public.users, public.sessions FROM PUBLIC, arthamuda_dev_user;
GRANT SELECT (id, email_verified_at) ON public.users TO arthamuda_dev_user;
GRANT SELECT (user_id, token_hash, issued_at, expires_at, revoked_at)
    ON public.sessions TO arthamuda_dev_user;

COMMIT;
