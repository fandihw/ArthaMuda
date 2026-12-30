BEGIN;

CREATE TABLE public.categories (
    id uuid PRIMARY KEY,
    parent_id uuid,
    name text NOT NULL,
    name_key text NOT NULL,
    icon_key text NOT NULL,
    color_key text NOT NULL,
    archived_at timestamptz(6),
    -- Only roots expose an ID here, so the FK also protects reparenting.
    root_id uuid GENERATED ALWAYS AS (
        CASE WHEN parent_id IS NULL THEN id END
    ) STORED UNIQUE,
    CONSTRAINT categories_name_key_normalized CHECK (
        name_key <> '' AND
        name_key = lower(btrim(regexp_replace(name, '[[:space:]]+', ' ', 'g')))
    ),
    UNIQUE NULLS NOT DISTINCT (parent_id, name_key),
    UNIQUE (id, parent_id),
    CONSTRAINT categories_parent_id_fkey FOREIGN KEY (parent_id)
        REFERENCES public.categories(id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT categories_parent_root_fkey FOREIGN KEY (parent_id)
        REFERENCES public.categories(root_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

REVOKE ALL ON public.categories FROM PUBLIC, arthamuda_dev_user;
GRANT SELECT ON public.categories TO arthamuda_dev_user;

COMMIT;
