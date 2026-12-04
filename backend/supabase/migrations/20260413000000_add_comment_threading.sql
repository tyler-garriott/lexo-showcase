-- Add parent_id to comments for threaded/nested replies.

ALTER TABLE public.comments ADD COLUMN parent_id uuid;

ALTER TABLE public.comments ADD CONSTRAINT comments_parent_id_fkey
  FOREIGN KEY (parent_id) REFERENCES public.comments(id) ON DELETE CASCADE;

CREATE INDEX idx_comments_parent_id ON public.comments(parent_id);
