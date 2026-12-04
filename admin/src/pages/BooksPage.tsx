import { useState, useEffect, useCallback } from 'react'
import { useSearchParams } from 'react-router-dom'
import { supabase } from '../supabaseClient'
import type { Book } from '../types'
import BookEditor from '../components/BookEditor'
import './BooksPage.css'

type QualityFilter = 'missing-cover' | 'missing-pages' | 'missing-author' | null
type SortOption = 'title' | 'author' | 'number_of_pages' | 'first_publish_year'

const SORT_OPTIONS: { value: SortOption; label: string }[] = [
  { value: 'title', label: 'Title' },
  { value: 'author', label: 'Author' },
  { value: 'number_of_pages', label: 'Page Count' },
  { value: 'first_publish_year', label: 'Year' },
]

const FILTER_OPTIONS: { value: QualityFilter; label: string }[] = [
  { value: null, label: 'All Books' },
  { value: 'missing-cover', label: 'Missing Covers' },
  { value: 'missing-pages', label: 'Missing Page Counts' },
  { value: 'missing-author', label: 'Missing Authors' },
]

export default function BooksPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const [books, setBooks] = useState<Book[]>([])
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(false)
  const [editingBook, setEditingBook] = useState<Book | null>(null)
  const [totalCount, setTotalCount] = useState(0)
  const [page, setPage] = useState(0)
  const [sort, setSort] = useState<SortOption>('title')
  const [sortAsc, setSortAsc] = useState(true)
  const PAGE_SIZE = 25

  const activeFilter = (searchParams.get('filter') as QualityFilter) ?? null

  const setFilter = (filter: QualityFilter) => {
    if (filter) {
      setSearchParams({ filter })
    } else {
      setSearchParams({})
    }
    setPage(0)
  }

  const fetchBooks = useCallback(async () => {
    setLoading(true)

    let query = supabase
      .from('books')
      .select('*', { count: 'exact' })
      .order(sort, { ascending: sortAsc, nullsFirst: false })
      .range(page * PAGE_SIZE, (page + 1) * PAGE_SIZE - 1)

    if (search.trim()) {
      query = query.or(
        `title.ilike.%${search.trim()}%,author.ilike.%${search.trim()}%,work_key.ilike.%${search.trim()}%`
      )
    }

    if (activeFilter === 'missing-cover') {
      query = query.is('primary_cover_url', null)
    } else if (activeFilter === 'missing-pages') {
      query = query.is('number_of_pages', null)
    } else if (activeFilter === 'missing-author') {
      query = query.is('author', null)
    }

    const { data, count, error } = await query

    if (error) {
      console.error('Error fetching books:', error)
    } else {
      setBooks(data ?? [])
      setTotalCount(count ?? 0)
    }

    setLoading(false)
  }, [search, page, activeFilter, sort, sortAsc])

  useEffect(() => {
    fetchBooks()
  }, [fetchBooks])

  const handleSearchSubmit = (e: React.FormEvent) => {
    e.preventDefault()
    setPage(0)
    fetchBooks()
  }

  const handleSave = async (updated: Partial<Book> & { id: string }) => {
    const { id, ...fields } = updated
    const { error } = await supabase
      .from('books')
      .update(fields)
      .eq('id', id)

    if (error) {
      alert(`Save failed: ${error.message}`)
      return
    }

    setEditingBook(null)
    fetchBooks()
  }

  const totalPages = Math.ceil(totalCount / PAGE_SIZE)

  return (
    <div className="books-page">
      <h2>Book Metadata Editor</h2>

      <div className="filter-bar">
        {FILTER_OPTIONS.map((opt) => (
          <button
            key={opt.value ?? 'all'}
            className={`filter-btn ${activeFilter === opt.value ? 'active' : ''}`}
            onClick={() => setFilter(opt.value)}
          >
            {opt.label}
          </button>
        ))}
      </div>

      <div className="search-sort-row">
        <form className="search-bar" onSubmit={handleSearchSubmit}>
          <input
            type="text"
            placeholder="Search by title, author, or work key..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
          <button type="submit">Search</button>
        </form>
        <div className="sort-controls">
          <label>Sort by</label>
          <select value={sort} onChange={(e) => { setSort(e.target.value as SortOption); setPage(0) }}>
            {SORT_OPTIONS.map((opt) => (
              <option key={opt.value} value={opt.value}>{opt.label}</option>
            ))}
          </select>
          <button
            className="sort-dir-btn"
            onClick={() => setSortAsc((v) => !v)}
            title={sortAsc ? 'Ascending' : 'Descending'}
          >
            {sortAsc ? '↑' : '↓'}
          </button>
        </div>
      </div>

      <div className="books-meta">
        {totalCount} book{totalCount !== 1 ? 's' : ''} found
        {totalPages > 1 && (
          <span className="pagination">
            <button disabled={page === 0} onClick={() => setPage(p => p - 1)}>Prev</button>
            <span>Page {page + 1} of {totalPages}</span>
            <button disabled={page >= totalPages - 1} onClick={() => setPage(p => p + 1)}>Next</button>
          </span>
        )}
      </div>

      {loading ? (
        <p className="loading-text">Loading...</p>
      ) : (
        <table className="books-table">
          <thead>
            <tr>
              <th>Cover</th>
              <th>Title</th>
              <th>Author</th>
              <th>Pages</th>
              <th>Year</th>
              <th>Issues</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            {books.map((book) => {
              const issues: string[] = []
              if (!book.primary_cover_url) issues.push('No cover')
              if (!book.number_of_pages) issues.push('No pages')
              if (!book.author) issues.push('No author')

              return (
                <tr key={book.id}>
                  <td>
                    {book.primary_cover_url ? (
                      <img
                        src={book.primary_cover_url}
                        alt=""
                        className="cover-thumb"
                      />
                    ) : (
                      <div className="no-cover">?</div>
                    )}
                  </td>
                  <td>{book.title}</td>
                  <td>{book.author ?? '—'}</td>
                  <td>{book.number_of_pages ?? '—'}</td>
                  <td>{book.first_publish_year ?? '—'}</td>
                  <td>
                    {issues.length > 0 ? (
                      <div className="issue-badges">
                        {issues.map((issue) => (
                          <span key={issue} className="issue-badge">{issue}</span>
                        ))}
                      </div>
                    ) : (
                      <span className="all-good">✓</span>
                    )}
                  </td>
                  <td>
                    <button className="edit-btn" onClick={() => setEditingBook(book)}>
                      Edit
                    </button>
                  </td>
                </tr>
              )
            })}
            {books.length === 0 && (
              <tr>
                <td colSpan={7} className="empty">No books found</td>
              </tr>
            )}
          </tbody>
        </table>
      )}

      {editingBook && (
        <BookEditor
          book={editingBook}
          onSave={handleSave}
          onClose={() => setEditingBook(null)}
        />
      )}
    </div>
  )
}
