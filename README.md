# Lexo

**A social reading tracker for iOS, built with SwiftUI and Supabase.**

Lexo helps readers build a reading habit. You time your reading sessions, log page progress, keep a daily streak, scan books in with the camera, and share reviews and updates with friends in a social feed.

Lexo was built by a six-person team for EECS 401/402 Senior Design at the University of Tennessee (2026). This repository is a public snapshot of our private team repo. It is shared as a portfolio piece, with credentials removed.

> **My role (Tyler Garriott):** I worked mostly on the iOS client. I built the reading-session system and its Live Activity / Dynamic Island, the multi-book barcode scanner, the social layer (posts, reviews, likes, threaded comments), and the Supabase integration behind most of these features. The sections below describe that work in detail.

---

## Tech Stack

| Layer | Technology |
|---|---|
| iOS app | Swift, SwiftUI, Observation (`@Observable`), async/await |
| System integrations | ActivityKit + WidgetKit (Live Activities), VisionKit (`DataScannerViewController`), Sign in with Apple |
| Backend | Supabase (PostgreSQL, Auth, Row Level Security), SQL migrations |
| Book data | OpenLibrary API (search, ISBN lookup, covers) |
| Admin panel | React + TypeScript + Vite |

---

## What I Built

### 1. Reading Sessions and the Live Activity / Dynamic Island

This is the core of the app. You start a timer when you sit down to read, and the session stays visible everywhere: in the app, on the Lock Screen, and in the Dynamic Island.

- **Global session state.** [`ReadingSessionManager`](ios/lexo/lexo/Services/ReadingSessionManager.swift) is a single `@Observable` object. Both the full-screen reading view and the mini "now reading" bar react to it.
- **Accurate pause/resume.** Time is tracked as segments: `accumulatedDuration` plus the current segment's start time. Paused time is never counted.
- **Live Activity that ticks without updates.** The widget uses `Text(date, style: .timer)`, so the system renders the clock and the app doesn't push an update every second. To make the system timer show the correct total after a pause, I compute a "virtual" start date, `now - elapsed`. While paused, the widget shows a frozen formatted value.
- **Cover art in the widget extension.** Widget extensions can't download images over the network, so cover images are written into a shared **App Group** container and the Live Activity reads them from there. Separate small and large covers serve the compact and expanded Dynamic Island layouts. See [`ReadingSessionLiveActivity.swift`](ios/lexo/Reading%20Session/ReadingSessionLiveActivity.swift).
- **Full Dynamic Island support.** Expanded, compact, and minimal presentations, plus the Lock Screen banner.
- **Crash recovery.** Every 30 seconds, and on every state change, the active session is saved to disk. If the app is killed in the middle of a session, it finds the orphaned session on the next launch and offers to resume or discard it. Discarding also deletes the matching database row.
- **Database-backed history.** Each session becomes a `reading_sessions` row. When the session ends, the reader logs their page progress, which creates `reading_events`. [`SupabaseReadingSessionService`](ios/lexo/lexo/Supabase/SupabaseReadingSessionService.swift) also groups those events into separate "read-throughs" for books that are read more than once.

### 2. Reading Streaks and Profile Stats

- `fetchReadingStreak` fetches both reading events and completed sessions from the last 60 days, **concurrently** with `async let`. It merges them into a set of days the user read, then counts back from today. Today doesn't break the streak until it's over, so a user who hasn't read *yet* today keeps their streak.
- It also returns a 7-day activity strip for the profile. I connected the profile stats and the streak UI to live database data.
- The service also powers the "friends reading now" feature: an `ActiveReader` query that shows which people you follow are in a session right now or read recently.

### 3. Barcode Scanner (scan a whole shelf at once)

[`BarcodeScannerView`](ios/lexo/lexo/Views/BarcodeScannerView.swift)

- Wraps VisionKit's `DataScannerViewController` in a `UIViewControllerRepresentable` and restricts it to EAN-13/EAN-8 barcodes.
- **Validates ISBNs before any network call.** It accepts 13-digit codes with a 978/979 prefix and 10-digit codes with an optional `X` check digit. Other barcodes are ignored, such as UPC codes on non-book products.
- **Scans many books in one go.** Results are de-duplicated in the scanner coordinator and again in the view. Each ISBN gets its own async OpenLibrary lookup, so a slow lookup doesn't block the others. Each scan shows a loading or failed card while its lookup runs and gives haptic feedback. Scanned books collect in a sheet, where each one can be filed onto a shelf.
- The scanner UI uses iOS 26 Liquid Glass materials.

### 4. Social Feed: Posts, Reviews, Likes, Threaded Comments

[`SupabasePostService`](ios/lexo/lexo/Supabase/SupabasePostService.swift), [`PostDetailView`](ios/lexo/lexo/Views/PostDetailView.swift), [`ReviewSheet`](ios/lexo/lexo/Views/ReviewSheet.swift), [`HomeView`](ios/lexo/lexo/Views/HomeView.swift)

- **Home feed** with cursor-based pagination (`fetchHomePosts(before:)`). Each post loads its author's profile, the book, and any related reading event through PostgREST embedded selects.
- **Reviews** with half-star ratings. If you open the review sheet for a book you've already reviewed, it loads your existing review so you can edit it.
- **Likes** on posts and comments. The UI updates immediately (optimistic updates). If the server call fails, the like and its count roll back, and repeated taps are ignored while a request is still in flight. The counts are kept in sync on the post and comment rows.
- **Threaded comments.** `CommentNode.buildTree` turns the flat comment list into a two-level tree. Replies nested deeper are moved up under their top-level comment, so the UI only has to render two levels. Deleting a comment also deletes all its replies (`collectSubtreeIDs`). The UI shows reply-to labels and asks for confirmation before deleting.
- Post styles are shared across the feed, profile, and detail screens, and tapping a book in a post opens its detail page.

### 5. Supabase Integration and Auth

- I set up the Supabase client for iOS ([`SupabaseManager`](ios/lexo/lexo/Supabase/SupabaseManager.swift)). The URL and key come from an `.xcconfig` file that is passed through `Info.plist`, so credentials stay out of the source code.
- Email/password sign-in and the Sign in with Apple capability ([`AuthViewModel`](ios/lexo/lexo/Supabase/AuthViewModel.swift)).
- Book upload and normalization from OpenLibrary into the `books` table. User shelves/statuses in [`SupabaseUserBookService`](ios/lexo/lexo/Supabase/SupabaseUserBookService.swift).
- Contributed schema migrations in [`backend/supabase/migrations`](backend/supabase/migrations).

---

## Repository Structure

```
ios/lexo/
├── lexo/                 SwiftUI app
│   ├── Views/            Screens (Home, Profile, Post detail, Scanner, Reading session…)
│   ├── Services/         ReadingSessionManager, OpenLibraryService
│   ├── Supabase/         Data-access services (posts, sessions, books, auth)
│   ├── Models/           Codable database models
│   └── Lists/            Shelves / reading lists
├── Reading Session/      Widget extension: Live Activity + Dynamic Island
└── Shared/               Code shared between the app and the extension
backend/supabase/         Postgres schema migrations and config
admin/                    React/TypeScript admin panel
```

## Running It

1. Open `ios/lexo/lexo.xcodeproj` in Xcode 26 or later.
2. Put your own Supabase project URL and publishable key in `ios/lexo/Config.xcconfig`. Or start a local stack with `supabase start` from `backend/` and use `http://127.0.0.1:54321`. Apply the migrations in `backend/supabase/migrations`.
3. To run Live Activities on a device, set your own team and App Group ID in Signing & Capabilities.
4. Build and run. The barcode scanner needs a physical device.

## Team

Tyler Garriott · Cheyenne Hooper · Sourya Korisapati · Gavin Picard · Justin Prebola · Ryan Wolpert

The other features in this repo (the discover page, book detail and review graph, lists, calendar view, admin panel, and more) were built by my teammates. They are included so the app is complete.
