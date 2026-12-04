alter table "public"."profiles" add column "daily_minute_goal" integer default 30;

alter table "public"."profiles" add column "yearly_book_goal" integer;

alter table "public"."profiles" add column "yearly_book_goal_year" integer;

set check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.delete_account(target_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  sentinel_id UUID := '00000000-0000-0000-0000-000000000000';
BEGIN

  -- 1. Likes
  DELETE FROM public.likes WHERE user_id = target_id;

  -- 2. Reassign comments to sentinel so replies are preserved
  UPDATE public.comments
    SET user_id = sentinel_id
    WHERE user_id = target_id;

  -- 3. Posts
  DELETE FROM public.posts WHERE user_id = target_id;

  -- 4. Reading events
  DELETE FROM public.reading_events WHERE user_id = target_id;

  -- 5. Reading sessions
  DELETE FROM public.reading_sessions WHERE user_id = target_id;

  -- 6. List books
  DELETE FROM public.list_books
    WHERE list_id IN (
      SELECT id FROM public.lists WHERE user_id = target_id
    );

  -- 7. Lists
  DELETE FROM public.lists WHERE user_id = target_id;

  -- 8. Follows (both directions)
  DELETE FROM public.follows
    WHERE follower_id = target_id OR following_id = target_id;

  -- 9. Shelf books
  DELETE FROM public.shelf_books WHERE user_id = target_id;

  -- 10. Profile
  DELETE FROM public.profiles WHERE id = target_id;

  -- 11. Auth user
  DELETE FROM auth.users WHERE id = target_id;

END;
$function$
;


