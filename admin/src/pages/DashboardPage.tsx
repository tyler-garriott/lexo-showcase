import { useState, useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../supabaseClient'
import './DashboardPage.css'

interface Metrics {
  usersTotal: number
  usersToday: number
  usersThisWeek: number
  postsTotal: number
  postsToday: number
  postsThisWeek: number
  postsByType: Record<string, number>
  booksTotal: number
  booksMissingCovers: number
  booksMissingPages: number
  booksMissingAuthors: number
}

export default function DashboardPage() {
  const [metrics, setMetrics] = useState<Metrics | null>(null)
  const [loading, setLoading] = useState(true)
  const navigate = useNavigate()

  useEffect(() => {
    fetchMetrics()
  }, [])

  async function fetchMetrics() {
    setLoading(true)

    const todayStart = new Date()
    todayStart.setHours(0, 0, 0, 0)
    const todayISO = todayStart.toISOString()

    const weekStart = new Date()
    weekStart.setDate(weekStart.getDate() - 7)
    weekStart.setHours(0, 0, 0, 0)
    const weekISO = weekStart.toISOString()

    const [
      usersTotal,
      usersToday,
      usersThisWeek,
      postsTotal,
      postsToday,
      postsThisWeek,
      postsByType,
      booksTotal,
      booksMissingCovers,
      booksMissingPages,
      booksMissingAuthors,
    ] = await Promise.all([
      supabase.from('profiles').select('*', { count: 'exact', head: true }),
      supabase.from('profiles').select('*', { count: 'exact', head: true }).gte('created_at', todayISO),
      supabase.from('profiles').select('*', { count: 'exact', head: true }).gte('created_at', weekISO),
      supabase.from('posts').select('*', { count: 'exact', head: true }),
      supabase.from('posts').select('*', { count: 'exact', head: true }).gte('created_at', todayISO),
      supabase.from('posts').select('*', { count: 'exact', head: true }).gte('created_at', weekISO),
      supabase.from('posts').select('type'),
      supabase.from('books').select('*', { count: 'exact', head: true }),
      supabase.from('books').select('*', { count: 'exact', head: true }).is('primary_cover_url', null),
      supabase.from('books').select('*', { count: 'exact', head: true }).is('number_of_pages', null),
      supabase.from('books').select('*', { count: 'exact', head: true }).is('author', null),
    ])

    const typeCounts: Record<string, number> = {}
    if (postsByType.data) {
      for (const row of postsByType.data) {
        typeCounts[row.type] = (typeCounts[row.type] || 0) + 1
      }
    }

    setMetrics({
      usersTotal: usersTotal.count ?? 0,
      usersToday: usersToday.count ?? 0,
      usersThisWeek: usersThisWeek.count ?? 0,
      postsTotal: postsTotal.count ?? 0,
      postsToday: postsToday.count ?? 0,
      postsThisWeek: postsThisWeek.count ?? 0,
      postsByType: typeCounts,
      booksTotal: booksTotal.count ?? 0,
      booksMissingCovers: booksMissingCovers.count ?? 0,
      booksMissingPages: booksMissingPages.count ?? 0,
      booksMissingAuthors: booksMissingAuthors.count ?? 0,
    })

    setLoading(false)
  }

  if (loading) return <div className="loading">Loading metrics…</div>
  if (!metrics) return <div className="loading">Failed to load metrics</div>

  const postTypeLabels: Record<string, string> = {
    progress_update: 'Progress Updates',
    review: 'Reviews',
    started_reading: 'Started Reading',
    finished_reading: 'Finished Reading',
    list_share: 'List Shares',
  }

  return (
    <div className="dashboard">
      <div className="dashboard-header">
        <h2>Dashboard</h2>
        <button className="refresh-btn" onClick={fetchMetrics}>Refresh</button>
      </div>

      {/* Users & Posts side by side */}
      <div className="section-row">
        <div className="section-card">
          <h3>Users</h3>
          <div className="stat-row">
            <Stat label="Total" value={metrics.usersTotal} />
            <Stat label="This Week" value={metrics.usersThisWeek} />
            <Stat label="Today" value={metrics.usersToday} />
          </div>
        </div>
        <div className="section-card">
          <h3>Posts</h3>
          <div className="stat-row">
            <Stat label="Total" value={metrics.postsTotal} />
            <Stat label="This Week" value={metrics.postsThisWeek} />
            <Stat label="Today" value={metrics.postsToday} />
          </div>
          {Object.entries(metrics.postsByType).length > 0 && (
            <div className="post-types">
              {Object.entries(metrics.postsByType)
                .sort((a, b) => b[1] - a[1])
                .map(([type, count]) => (
                  <div key={type} className="post-type-row">
                    <span className="post-type-label">{postTypeLabels[type] ?? type}</span>
                    <span className="post-type-count">{count.toLocaleString()}</span>
                  </div>
                ))}
            </div>
          )}
        </div>
      </div>

      {/* Data Quality section */}
      <div className="section-card full-width">
        <h3>Book Data Quality</h3>
        <p className="section-subtitle">
          {metrics.booksTotal.toLocaleString()} total books in catalog
        </p>
        <div className="quality-grid">
          <button
            className={`quality-card ${metrics.booksMissingCovers > 0 ? 'warning' : 'ok'}`}
            onClick={() => navigate('/books?filter=missing-cover')}
          >
            <span className="quality-value">{metrics.booksMissingCovers.toLocaleString()}</span>
            <span className="quality-label">Missing Covers</span>
          </button>
          <button
            className={`quality-card ${metrics.booksMissingPages > 0 ? 'warning' : 'ok'}`}
            onClick={() => navigate('/books?filter=missing-pages')}
          >
            <span className="quality-value">{metrics.booksMissingPages.toLocaleString()}</span>
            <span className="quality-label">Missing Page Counts</span>
          </button>
          <button
            className={`quality-card ${metrics.booksMissingAuthors > 0 ? 'warning' : 'ok'}`}
            onClick={() => navigate('/books?filter=missing-author')}
          >
            <span className="quality-value">{metrics.booksMissingAuthors.toLocaleString()}</span>
            <span className="quality-label">Missing Authors</span>
          </button>
        </div>
      </div>
    </div>
  )
}

function Stat({ label, value }: { label: string; value: number }) {
  return (
    <div className="stat">
      <div className="stat-value">{value.toLocaleString()}</div>
      <div className="stat-label">{label}</div>
    </div>
  )
}
