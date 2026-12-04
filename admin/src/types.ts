export interface Book {
  id: string
  title: string
  author: string | null
  primary_cover_url: string | null
  published_date: string | null
  isbn10: string[] | null
  isbn13: string[] | null
  work_key: string | null
  review_count: number | null
  average_rating: number | null
  cover_urls: string[] | null
  publisher: string | null
  number_of_pages: number | null
  first_publish_year: number | null
  created_at: string | null
  updated_at: string | null
}

export interface Profile {
  id: string
  username: string
  display_name: string | null
  role: string
}
