alter table public.shelf_books
add constraint shelf_books_current_page_check
check (current_page is null or current_page >= 0);

alter table public.shelf_books
add constraint shelf_books_number_of_pages_check
check (number_of_pages is null or number_of_pages > 0);

alter table public.shelf_books
add constraint shelf_books_page_bounds_check
check (
  current_page is null
  or number_of_pages is null
  or current_page <= number_of_pages
);

alter table public.shelf_books
add constraint shelf_books_read_number_check
check (read_number >= 1);
