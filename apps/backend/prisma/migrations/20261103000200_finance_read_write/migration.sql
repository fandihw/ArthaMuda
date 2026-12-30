BEGIN;
GRANT SELECT, DELETE ON public.transactions TO arthamuda_dev_user;
GRANT UPDATE (category_id,subcategory_id,type,amount_idr,transaction_date,transaction_time,note,version,updated_at)
    ON public.transactions TO arthamuda_dev_user;
ALTER TABLE public.idempotency_records ALTER COLUMN resource_id DROP NOT NULL;
CREATE TABLE public.balance_adjustments (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    balance_before_idr numeric(30,0) NOT NULL,
    delta_idr numeric(30,0) NOT NULL CHECK (delta_idr <> 0),
    balance_after_idr numeric(30,0) NOT NULL,
    idempotency_key uuid NOT NULL,
    created_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (balance_before_idr <> 'NaN' AND delta_idr <> 'NaN' AND balance_after_idr <> 'NaN'
           AND balance_before_idr + delta_idr = balance_after_idr),
    UNIQUE (user_id,idempotency_key)
);
GRANT SELECT (user_id,delta_idr), INSERT (id,user_id,balance_before_idr,delta_idr,balance_after_idr,idempotency_key)
    ON public.balance_adjustments TO arthamuda_dev_user;
GRANT SELECT (created_at) ON public.users TO arthamuda_dev_user;
GRANT UPDATE (revoked_at) ON public.sessions TO arthamuda_dev_user;
COMMIT;
