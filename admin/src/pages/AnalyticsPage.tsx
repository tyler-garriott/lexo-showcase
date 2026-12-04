import { useState, useEffect } from 'react'
import { supabase } from '../supabaseClient'
import './AnalyticsPage.css'

interface TopReader {
  user_id: string
  username: string
  display_name: string | null
  total_pages: number
  session_count: number
}

interface PopularBook {
  book_id: string
  title: string
  author: string | null
  shelved_count: number
  average_rating: number | null
}

interface DailyActivity {
  date: string
  sessions: number
  events: number
}

export default function AnalyticsPage() {
  const [topReaders, setTopReaders] = useState<TopReader[]>([])
  const [popularBooks, setPopularBooks] = useState<PopularBook[]>([])
  const [dailyActivity, setDailyActivity] = useState<DailyActivity[]>([])
  const [loading, setLoading] = useState(true)
  const [activeTab, setActiveTab] = useState<'readers' | 'books' | 'activity'>('readers')

  useEffect(() => {
    fetchAnalytics()
  }, [])

  async function fetchAnalytics() {
    setLoading(true)
    await Promise.all([fetchTopReaders(), fetchPopularBooks(), fetchDailyActivity()])
    setLoading(false)
  }

  async function fetchTopReaders() {
    // Get reading events with user info to compute top readers by pages read
    const { data: events } = await supabase
      .from('reading_events')
      .select('user_id, progress_value')

    if (!events || events.length === 0) {
      setTopReaders([])
      return
    }

    // Aggregate by user
    const userMap = new Map<string, { total_pages: number; session_count: number }>()
    for (const e of events) {
      const existing = userMap.get(e.user_id) ?? { total_pages: 0, session_count: 0 }
      existing.total_pages += e.progress_value ?? 0
      existing.session_count += 1
      userMap.set(e.user_id, existing)
    }

    // Get top 10 user IDs
    const sorted = [...userMap.entries()]
      .sort((a, b) => b[1].total_pages - a[1].total_pages)
      .slice(0, 10)

    const userIds = sorted.map(([id]) => id)

    // Fetch profiles
    const { data: profiles } = await supabase
      .from('profiles')
      .select('id, username, display_name')
      .in('id', userIds)

    const profileMap = new Map(profiles?.map((p) => [p.id, p]) ?? [])

    setTopReaders(
      sorted.map(([id, stats]) => ({
        user_id: id,
        username: profileMap.get(id)?.username ?? 'unknown',
        display_name: profileMap.get(id)?.display_name ?? null,
        total_pages: stats.total_pages,
        session_count: stats.session_count,
      }))
    )
  }

  async function fetchPopularBooks() {
    // Get shelf_books to count how many users shelved each book
    const { data: shelfData } = await supabase
      .from('shelf_books')
      .select('book_id')

    if (!shelfData || shelfData.length === 0) {
      setPopularBooks([])
      return
    }

    const bookCounts = new Map<string, number>()
    for (const sb of shelfData) {
      bookCounts.set(sb.book_id, (bookCounts.get(sb.book_id) ?? 0) + 1)
    }

    const topBookIds = [...bookCounts.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 15)
      .map(([id]) => id)

    const { data: books } = await supabase
      .from('books')
      .select('id, title, author, average_rating')
      .in('id', topBookIds)

    const bookMap = new Map(books?.map((b) => [b.id, b]) ?? [])

    setPopularBooks(
      topBookIds.map((id) => ({
        book_id: id,
        title: bookMap.get(id)?.title ?? 'Unknown',
        author: bookMap.get(id)?.author ?? null,
        shelved_count: bookCounts.get(id) ?? 0,
        average_rating: bookMap.get(id)?.average_rating ?? null,
      }))
    )
  }

  async function fetchDailyActivity() {
    // Fetch reading sessions from last 30 days
    const thirtyDaysAgo = new Date()
    thirtyDaysAgo.setDate(thirtyDaysAgo.getDate() - 30)
    const since = thirtyDaysAgo.toISOString()

    const [sessionsRes, eventsRes] = await Promise.all([
      supabase.from('reading_sessions').select('started_at').gte('started_at', since),
      supabase.from('reading_events').select('created_at').gte('created_at', since),
    ])

    const dayMap = new Map<string, { sessions: number; events: number }>()

    // Initialize last 30 days
    for (let i = 29; i >= 0; i--) {
      const d = new Date()
      d.setDate(d.getDate() - i)
      const key = d.toISOString().split('T')[0]
      dayMap.set(key, { sessions: 0, events: 0 })
    }

    for (const s of sessionsRes.data ?? []) {
      const key = s.started_at?.split('T')[0]
      if (key && dayMap.has(key)) {
        dayMap.get(key)!.sessions += 1
      }
    }

    for (const e of eventsRes.data ?? []) {
      const key = e.created_at?.split('T')[0]
      if (key && dayMap.has(key)) {
        dayMap.get(key)!.events += 1
      }
    }

    setDailyActivity(
      [...dayMap.entries()].map(([date, stats]) => ({
        date,
        sessions: stats.sessions,
        events: stats.events,
      }))
    )
  }

  if (loading) return <div className="loading">Loading analytics…</div>

  return (
    <div className="analytics">
      <div className="analytics-header">
        <h2>Reading Analytics</h2>
        <button className="refresh-btn" onClick={fetchAnalytics}>Refresh</button>
      </div>

      <div className="tab-bar">
        <button className={activeTab === 'readers' ? 'active' : ''} onClick={() => setActiveTab('readers')}>
          Top Readers
        </button>
        <button className={activeTab === 'books' ? 'active' : ''} onClick={() => setActiveTab('books')}>
          Popular Books
        </button>
        <button className={activeTab === 'activity' ? 'active' : ''} onClick={() => setActiveTab('activity')}>
          Daily Activity
        </button>
      </div>

      {activeTab === 'readers' && (
        <div className="tab-content">
          {topReaders.length === 0 ? (
            <p className="analytics-empty">No reading data yet</p>
          ) : (
            <table className="analytics-table">
              <thead>
                <tr>
                  <th>#</th>
                  <th>User</th>
                  <th>Pages Read</th>
                  <th>Reading Events</th>
                </tr>
              </thead>
              <tbody>
                {topReaders.map((reader, i) => (
                  <tr key={reader.user_id}>
                    <td>{i + 1}</td>
                    <td>
                      <span className="user-name">{reader.display_name ?? reader.username}</span>
                      <span className="user-handle">@{reader.username}</span>
                    </td>
                    <td>{reader.total_pages.toLocaleString()}</td>
                    <td>{reader.session_count.toLocaleString()}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      )}

      {activeTab === 'books' && (
        <div className="tab-content">
          {popularBooks.length === 0 ? (
            <p className="analytics-empty">No shelf data yet</p>
          ) : (
            <table className="analytics-table">
              <thead>
                <tr>
                  <th>#</th>
                  <th>Book</th>
                  <th>Times Shelved</th>
                  <th>Avg Rating</th>
                </tr>
              </thead>
              <tbody>
                {popularBooks.map((book, i) => (
                  <tr key={book.book_id}>
                    <td>{i + 1}</td>
                    <td>
                      <span className="book-title">{book.title}</span>
                      {book.author && <span className="book-author">{book.author}</span>}
                    </td>
                    <td>{book.shelved_count.toLocaleString()}</td>
                    <td>{book.average_rating != null ? book.average_rating.toFixed(1) : '—'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      )}

      {activeTab === 'activity' && (
        <div className="tab-content">
          {dailyActivity.length === 0 ? (
            <p className="analytics-empty">No activity data yet</p>
          ) : (
            <>
              <div className="activity-chart">
                {dailyActivity.map((day) => {
                  const maxVal = Math.max(...dailyActivity.map((d) => d.sessions + d.events), 1)
                  const height = ((day.sessions + day.events) / maxVal) * 100
                  return (
                    <div key={day.date} className="chart-bar-wrapper" title={`${day.date}: ${day.sessions} sessions, ${day.events} events`}>
                      <div className="chart-bar" style={{ height: `${Math.max(height, 2)}%` }} />
                    </div>
                  )
                })}
              </div>
              <div className="chart-labels">
                <span>{dailyActivity[0]?.date}</span>
                <span>{dailyActivity[dailyActivity.length - 1]?.date}</span>
              </div>
              <table className="analytics-table activity-table">
                <thead>
                  <tr>
                    <th>Date</th>
                    <th>Sessions</th>
                    <th>Progress Events</th>
                  </tr>
                </thead>
                <tbody>
                  {[...dailyActivity].reverse().map((day) => (
                    <tr key={day.date}>
                      <td>{day.date}</td>
                      <td>{day.sessions}</td>
                      <td>{day.events}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </>
          )}
        </div>
      )}
    </div>
  )
}
