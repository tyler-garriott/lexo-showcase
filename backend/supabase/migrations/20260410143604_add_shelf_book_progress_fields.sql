alter table public.shelf_books
add column if not exists current_page integer;

alter table public.shelf_books
add column if not exists started_at timestamp with time zone;

alter table public.shelf_books
add column if not exists finished_at timestamp with time zone;

alter table public.shelf_books
add column if not exists last_read_at timestamp with time zone;

alter table public.shelf_books
add column if not exists read_number integer default 1;
