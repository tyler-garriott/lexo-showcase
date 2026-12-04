alter table "public"."posts" drop constraint "posts_post_id_fkey";

alter table "public"."posts" drop constraint "posts_type_check";

alter table "public"."posts" drop column "post_id";

alter table "public"."posts" add column "rating" numeric(2,1);

alter table "public"."posts" add column "reading_session_id" uuid;

alter table "public"."reading_sessions" drop column "current_page";

alter table "public"."reading_sessions" add column "duration" interval;

alter table "public"."reading_sessions" add column "progress_max" integer not null default 0;

alter table "public"."reading_sessions" add column "progress_unit" text not null default 'page'::text;

alter table "public"."reading_sessions" add column "progress_value" integer not null default 0;

alter table "public"."posts" add constraint "posts_reading_session_id_fkey" FOREIGN KEY (reading_session_id) REFERENCES public.reading_sessions(id) not valid;

alter table "public"."posts" validate constraint "posts_reading_session_id_fkey";

alter table "public"."posts" add constraint "rating_range" CHECK (((rating IS NULL) OR ((rating >= (0)::numeric) AND (rating <= (5)::numeric)))) not valid;

alter table "public"."posts" validate constraint "rating_range";

alter table "public"."posts" add constraint "posts_type_check" CHECK ((type = ANY (ARRAY['progress_update'::text, 'review'::text, 'list_share'::text, 'started_reading'::text, 'finished_reading'::text]))) not valid;

alter table "public"."posts" validate constraint "posts_type_check";


