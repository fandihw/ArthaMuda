BEGIN;
CREATE TABLE public.account_deletion_checks (
    user_id uuid PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE
);
GRANT SELECT, INSERT ON public.account_deletion_checks TO arthamuda_dev_user;
GRANT DELETE ON public.users TO arthamuda_dev_user;
COMMIT;
