
  create table "public"."reading_sessions" (
    "id" uuid not null default gen_random_uuid(),
    "user_id" uuid not null,
    "book_id" uuid not null,
    "started_at" timestamp with time zone,
    "finished_at" timestamp with time zone,
    "current_page" integer,
    "progress_updated_at" timestamp with time zone,
    "read_number" integer not null default 0
      );


alter table "public"."profiles" add column "header_url" text;

alter table "public"."shelf_books" add column "number_of_pages" integer;

CREATE UNIQUE INDEX reading_sessions_pkey ON public.reading_sessions USING btree (id);

alter table "public"."reading_sessions" add constraint "reading_sessions_pkey" PRIMARY KEY using index "reading_sessions_pkey";

alter table "public"."reading_sessions" add constraint "reading_sessions_shelf_fkey" FOREIGN KEY (user_id, book_id) REFERENCES public.shelf_books(user_id, book_id) ON DELETE RESTRICT not valid;

alter table "public"."reading_sessions" validate constraint "reading_sessions_shelf_fkey";

set check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into public.profiles (id, username)
  values (new.id, new.raw_user_meta_data->>'username');
  return new;
end;
$function$
;

grant delete on table "public"."reading_sessions" to "anon";

grant insert on table "public"."reading_sessions" to "anon";

grant references on table "public"."reading_sessions" to "anon";

grant select on table "public"."reading_sessions" to "anon";

grant trigger on table "public"."reading_sessions" to "anon";

grant truncate on table "public"."reading_sessions" to "anon";

grant update on table "public"."reading_sessions" to "anon";

grant delete on table "public"."reading_sessions" to "authenticated";

grant insert on table "public"."reading_sessions" to "authenticated";

grant references on table "public"."reading_sessions" to "authenticated";

grant select on table "public"."reading_sessions" to "authenticated";

grant trigger on table "public"."reading_sessions" to "authenticated";

grant truncate on table "public"."reading_sessions" to "authenticated";

grant update on table "public"."reading_sessions" to "authenticated";

grant delete on table "public"."reading_sessions" to "service_role";

grant insert on table "public"."reading_sessions" to "service_role";

grant references on table "public"."reading_sessions" to "service_role";

grant select on table "public"."reading_sessions" to "service_role";

grant trigger on table "public"."reading_sessions" to "service_role";

grant truncate on table "public"."reading_sessions" to "service_role";

grant update on table "public"."reading_sessions" to "service_role";


  create policy "overwrite 1oj01fe_0"
  on "storage"."objects"
  as permissive
  for update
  to authenticated
using ((bucket_id = 'avatars'::text));



  create policy "overwrite 1oj01fe_1"
  on "storage"."objects"
  as permissive
  for select
  to public
using ((bucket_id = 'avatars'::text));



  create policy "upload 1oj01fe_0"
  on "storage"."objects"
  as permissive
  for insert
  to authenticated
with check ((bucket_id = 'avatars'::text));



