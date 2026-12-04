-- Split reading_sessions: move progress tracking into a new reading_events table.
-- reading_sessions keeps only timer/duration data; reading_events records every progress update.

-- 1. Create reading_events table
CREATE TABLE public.reading_events (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    book_id uuid NOT NULL,
    created_at timestamptz DEFAULT now(),
    progress_value integer NOT NULL DEFAULT 0,
    progress_max integer NOT NULL DEFAULT 0,
    progress_unit text NOT NULL DEFAULT 'page'::text,
    session_id uuid,
    source text NOT NULL DEFAULT 'manual'::text,
    CONSTRAINT reading_events_pkey PRIMARY KEY (id),
    CONSTRAINT reading_events_source_check CHECK (source = ANY (ARRAY['manual'::text, 'session'::text])),
    CONSTRAINT reading_events_session_id_fkey FOREIGN KEY (session_id) REFERENCES public.reading_sessions(id),
    CONSTRAINT reading_events_shelf_fkey FOREIGN KEY (user_id, book_id) REFERENCES public.shelf_books(user_id, book_id) ON DELETE RESTRICT
);

-- 2. Indexes
CREATE INDEX idx_reading_events_user_id ON public.reading_events(user_id);
CREATE INDEX idx_reading_events_book_id ON public.reading_events(book_id);
CREATE INDEX idx_reading_events_user_book ON public.reading_events(user_id, book_id);
CREATE INDEX idx_reading_events_created_at ON public.reading_events(created_at DESC);
CREATE INDEX idx_reading_events_session_id ON public.reading_events(session_id);

-- 3. Grants
GRANT ALL ON TABLE public.reading_events TO anon;
GRANT ALL ON TABLE public.reading_events TO authenticated;
GRANT ALL ON TABLE public.reading_events TO service_role;

-- 4. Migrate existing progress data from reading_sessions into reading_events
INSERT INTO public.reading_events (user_id, book_id, created_at, progress_value, progress_max, progress_unit, session_id, source)
SELECT user_id, book_id,
       COALESCE(progress_updated_at, finished_at, started_at, now()),
       progress_value, progress_max, progress_unit,
       id, 'session'
FROM public.reading_sessions
WHERE progress_value > 0 OR progress_max > 0;

-- 5. Add reading_event_id to posts
ALTER TABLE public.posts ADD COLUMN reading_event_id uuid;

-- 6. Back-fill: point existing posts at the migrated reading_events
UPDATE public.posts p
SET reading_event_id = re.id
FROM public.reading_events re
WHERE p.reading_session_id IS NOT NULL
  AND re.session_id = p.reading_session_id;

-- 7. Drop old FK + column on posts
ALTER TABLE public.posts DROP CONSTRAINT posts_reading_session_id_fkey;
ALTER TABLE public.posts DROP COLUMN reading_session_id;

-- 8. Add new FK from posts → reading_events
ALTER TABLE public.posts ADD CONSTRAINT posts_reading_event_id_fkey
    FOREIGN KEY (reading_event_id) REFERENCES public.reading_events(id) NOT VALID;
ALTER TABLE public.posts VALIDATE CONSTRAINT posts_reading_event_id_fkey;

-- 9. Drop progress columns from reading_sessions (now lives in reading_events)
ALTER TABLE public.reading_sessions DROP COLUMN progress_value;
ALTER TABLE public.reading_sessions DROP COLUMN progress_max;
ALTER TABLE public.reading_sessions DROP COLUMN progress_unit;
ALTER TABLE public.reading_sessions DROP COLUMN progress_updated_at;
