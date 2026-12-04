import { useState } from 'react'
import type { Book } from '../types'
import './BookEditor.css'

interface Props {
  book: Book
  onSave: (updated: Partial<Book> & { id: string }) => void
  onClose: () => void
}

export default function BookEditor({ book, onSave, onClose }: Props) {
  const [title, setTitle] = useState(book.title)
  const [author, setAuthor] = useState(book.author ?? '')
  const [pages, setPages] = useState(book.number_of_pages?.toString() ?? '')
  const [year, setYear] = useState(book.first_publish_year?.toString() ?? '')
  const [publisher, setPublisher] = useState(book.publisher ?? '')
  const [coverUrl, setCoverUrl] = useState(book.primary_cover_url ?? '')
  const [isbn10, setIsbn10] = useState((book.isbn10 ?? []).join(', '))
  const [isbn13, setIsbn13] = useState((book.isbn13 ?? []).join(', '))
  const [saving, setSaving] = useState(false)

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    setSaving(true)

    const parseArray = (val: string) => {
      const items = val.split(',').map(s => s.trim()).filter(Boolean)
      return items.length > 0 ? items : null
    }

    onSave({
      id: book.id,
      title: title.trim(),
      author: author.trim() || null,
      number_of_pages: pages ? parseInt(pages, 10) : null,
      first_publish_year: year ? parseInt(year, 10) : null,
      publisher: publisher.trim() || null,
      primary_cover_url: coverUrl.trim() || null,
      isbn10: parseArray(isbn10),
      isbn13: parseArray(isbn13),
    })
  }

  return (
    <div className="editor-overlay" onClick={onClose}>
      <div className="editor-panel" onClick={(e) => e.stopPropagation()}>
        <div className="editor-header">
          <h3>Edit Book</h3>
          <button className="close-btn" onClick={onClose}>×</button>
        </div>

        <form onSubmit={handleSubmit}>
          <div className="editor-body">
            <div className="editor-cover-col">
              {coverUrl ? (
                <img src={coverUrl} alt="" className="editor-cover" />
              ) : (
                <div className="editor-no-cover">No cover</div>
              )}
              <label>
                Cover URL
                <input
                  type="url"
                  value={coverUrl}
                  onChange={(e) => setCoverUrl(e.target.value)}
                  placeholder="https://..."
                />
              </label>
            </div>

            <div className="editor-fields">
              <label>
                Title
                <input
                  type="text"
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  required
                />
              </label>

              <label>
                Author
                <input
                  type="text"
                  value={author}
                  onChange={(e) => setAuthor(e.target.value)}
                />
              </label>

              <div className="field-row">
                <label>
                  Pages
                  <input
                    type="number"
                    value={pages}
                    onChange={(e) => setPages(e.target.value)}
                    min="0"
                  />
                </label>
                <label>
                  First Published Year
                  <input
                    type="number"
                    value={year}
                    onChange={(e) => setYear(e.target.value)}
                  />
                </label>
              </div>

              <label>
                Publisher
                <input
                  type="text"
                  value={publisher}
                  onChange={(e) => setPublisher(e.target.value)}
                />
              </label>

              <label>
                ISBN-10 <span className="hint">(comma-separated)</span>
                <input
                  type="text"
                  value={isbn10}
                  onChange={(e) => setIsbn10(e.target.value)}
                  placeholder="0123456789"
                />
              </label>

              <label>
                ISBN-13 <span className="hint">(comma-separated)</span>
                <input
                  type="text"
                  value={isbn13}
                  onChange={(e) => setIsbn13(e.target.value)}
                  placeholder="9780123456789"
                />
              </label>

              <div className="readonly-info">
                <span>Work Key: <code>{book.work_key ?? '—'}</code></span>
                <span>Rating: {book.average_rating?.toFixed(1) ?? '—'} ({book.review_count ?? 0} reviews)</span>
              </div>
            </div>
          </div>

          <div className="editor-footer">
            <button type="button" className="cancel-btn" onClick={onClose}>Cancel</button>
            <button type="submit" className="save-btn" disabled={saving}>
              {saving ? 'Saving...' : 'Save Changes'}
            </button>
          </div>
        </form>
      </div>
    </div>
  )
}
