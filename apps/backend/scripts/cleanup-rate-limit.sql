-- Run as the local maintenance identity, one bounded batch per invocation.
DELETE FROM public.rate_limit_events
WHERE id IN (
    SELECT id FROM public.rate_limit_events
    WHERE expires_at <= statement_timestamp()
    ORDER BY expires_at, id LIMIT 200
    FOR UPDATE SKIP LOCKED
);
