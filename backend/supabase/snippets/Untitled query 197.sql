select indexname, tablename, indexdef
from pg_indexes
where schemaname = 'public'
  and tablename in ('shelf_books', 'reading_sessions')
order by tablename, indexname;