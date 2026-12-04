create index if not exists idx_shelf_books_user_id
on public.shelf_books (user_id);

create index if not exists idx_shelf_books_book_id
on public.shelf_books (book_id);

create index if not exists idx_shelf_books_user_book
on public.shelf_books (user_id, book_id);

create index if not exists idx_reading_sessions_user_id
on public.reading_sessions (user_id);

create index if not exists idx_reading_sessions_book_id
on public.reading_sessions (book_id);

create index if not exists idx_reading_sessions_user_book
on public.reading_sessions (user_id, book_id);

create index if not exists idx_reading_sessions_started_at
on public.reading_sessions (started_at desc);
