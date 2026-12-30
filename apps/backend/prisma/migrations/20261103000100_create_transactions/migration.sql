BEGIN;

CREATE TABLE public.transactions (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    category_id uuid NOT NULL REFERENCES public.categories(root_id) ON DELETE RESTRICT,
    subcategory_id uuid,
    type text NOT NULL CHECK (type IN ('income','expense')),
    amount_idr bigint NOT NULL CHECK (amount_idr BETWEEN 1 AND 999999999999),
    transaction_date date NOT NULL,
    transaction_time time(0) NOT NULL,
    note text CHECK (char_length(note) <= 500),
    version bigint NOT NULL DEFAULT 1 CHECK (version >= 1),
    created_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (subcategory_id,category_id) REFERENCES public.categories(id,parent_id) ON DELETE RESTRICT
);
CREATE INDEX transactions_history_idx ON public.transactions
    (user_id,transaction_date DESC,transaction_time DESC,created_at DESC,id DESC);

CREATE TABLE public.idempotency_records (
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    operation text NOT NULL,
    key uuid NOT NULL,
    fingerprint_version text NOT NULL,
    request_digest bytea NOT NULL CHECK (octet_length(request_digest)=32),
    resource_id uuid NOT NULL,
    changed boolean NOT NULL,
    created_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id,operation,key)
);

GRANT SELECT (balance_version), UPDATE (balance_version) ON public.users TO arthamuda_dev_user;
GRANT INSERT (id,user_id,category_id,subcategory_id,type,amount_idr,transaction_date,transaction_time,note),
      SELECT (created_at,updated_at) ON public.transactions TO arthamuda_dev_user;
GRANT INSERT (user_id,operation,key,fingerprint_version,request_digest,resource_id,changed),
      SELECT (user_id,operation,key,fingerprint_version,request_digest,resource_id,changed)
      ON public.idempotency_records TO arthamuda_dev_user;

COMMIT;
