-- ============================================================
-- 1. FIX: likes.user_id FK references posts instead of profiles
-- ============================================================

ALTER TABLE public.likes
  DROP CONSTRAINT likes_user_id_fkey;

ALTER TABLE public.likes
  ADD CONSTRAINT likes_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- ============================================================
-- 2. FIX: Remove duplicate foreign key constraints
-- ============================================================

ALTER TABLE public.comments
  DROP CONSTRAINT IF EXISTS comments_user_id_fkey1;

ALTER TABLE public.list_books
  DROP CONSTRAINT IF EXISTS list_books_book_id_fkey1;

ALTER TABLE public.shelf_books
  DROP CONSTRAINT IF EXISTS shelf_books_book_id_fkey1;

ALTER TABLE public.shelf_books
  DROP CONSTRAINT IF EXISTS shelf_books_shelf_id_fkey1;

-- ============================================================
-- 3. FIX: Add content, book_id, list_id to posts
-- ============================================================

ALTER TABLE public.posts
  ADD COLUMN content text,
  ADD COLUMN book_id uuid REFERENCES public.books(id),
  ADD COLUMN list_id uuid REFERENCES public.lists(id);

-- ============================================================
-- 4. FIX: Add bio to profiles
-- ============================================================

ALTER TABLE public.profiles
  ADD COLUMN bio text;

-- ============================================================
-- 5. FIX: Add UNIQUE to profiles.username
-- ============================================================

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_username_unique UNIQUE (username);

-- ============================================================
-- 6. FIX: Add primary key to follows
-- ============================================================

ALTER TABLE public.follows
  ADD PRIMARY KEY (follower_id, following_id);

-- ============================================================
-- 7. FIX: Unique constraints on likes (partial indexes)
-- ============================================================

CREATE UNIQUE INDEX likes_user_post_unique
  ON public.likes (user_id, post_id) WHERE post_id IS NOT NULL;

CREATE UNIQUE INDEX likes_user_comment_unique
  ON public.likes (user_id, comment_id) WHERE comment_id IS NOT NULL;

CREATE UNIQUE INDEX likes_user_list_unique
  ON public.likes (user_id, list_id) WHERE list_id IS NOT NULL;

-- ============================================================
-- 8. FIX: Unique constraint on list_books
-- ============================================================

ALTER TABLE public.list_books
  ADD CONSTRAINT list_books_list_book_unique UNIQUE (list_id, book_id);

-- ============================================================
-- 9. DESIGN: Drop shelves table, simplify shelf_books
--    A book's "shelf" is just its reading_status on shelf_books.
--    No row = not on any shelf (the "none" state in Swift).
-- ============================================================

ALTER TABLE public.shelf_books
  DROP CONSTRAINT IF EXISTS shelf_books_shelf_id_fkey;

ALTER TABLE public.shelf_books
  DROP COLUMN shelf_id;

DROP TABLE IF EXISTS public.shelves;

ALTER TABLE public.shelf_books
  DROP CONSTRAINT shelf_books_reading_status_check;

ALTER TABLE public.shelf_books
  ADD CONSTRAINT shelf_books_reading_status_check
  CHECK (reading_status IN ('reading', 'readlist', 'read'));

ALTER TABLE public.shelf_books
  ALTER COLUMN reading_status SET NOT NULL;

ALTER TABLE public.shelf_books
  ADD CONSTRAINT shelf_books_user_book_unique UNIQUE (user_id, book_id);

-- ============================================================
-- 10. DESIGN: Enrich books table to match Swift SavedBook fields
-- ============================================================

ALTER TABLE public.books
  ADD COLUMN IF NOT EXISTS publisher text,
  ADD COLUMN IF NOT EXISTS number_of_pages integer,
  ADD COLUMN IF NOT EXISTS first_publish_year integer;

-- ============================================================
-- 11. AUTH: Auto-create profile row on user signup
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (id, username)
  VALUES (
    new.id,
    COALESCE(
      new.raw_user_meta_data->>'username',
      'user_' || left(new.id::text, 8)
    )
  );
  RETURN new;
END;
$$;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
