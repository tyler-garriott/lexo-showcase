import { Routes, Route, Navigate, NavLink } from 'react-router-dom'
import DashboardPage from './pages/DashboardPage'
import BooksPage from './pages/BooksPage'
import AnalyticsPage from './pages/AnalyticsPage'
import './App.css'

export default function App() {
  return (
    <div className="app">
      <header className="app-header">
        <h1>Lexo Admin</h1>
        <nav className="app-nav">
          <NavLink to="/" end>Dashboard</NavLink>
          <NavLink to="/books">Books</NavLink>
          <NavLink to="/analytics">Analytics</NavLink>
        </nav>
      </header>
      <main>
        <Routes>
          <Route path="/" element={<DashboardPage />} />
          <Route path="/books" element={<BooksPage />} />
          <Route path="/analytics" element={<AnalyticsPage />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </main>
    </div>
  )
}
