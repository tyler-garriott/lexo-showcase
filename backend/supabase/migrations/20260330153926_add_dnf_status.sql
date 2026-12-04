ALTER TABLE public.shelf_books
  DROP CONSTRAINT shelf_books_reading_status_check;

ALTER TABLE public.shelf_books
  ADD CONSTRAINT shelf_books_reading_status_check
  CHECK (reading_status IN ('reading', 'readlist', 'read', 'dnf'));
