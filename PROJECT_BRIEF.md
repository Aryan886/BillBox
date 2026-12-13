# BillBox — Project Brief (working name)

> Paste this into Claude Code at the start of the project, or save it in the repo root as `PROJECT_BRIEF.md` (or into `CLAUDE.md`).

## How I want to work with you

- I'm a B.Tech Computer Engineering student. I know Dart, but I'm still learning Flutter app architecture.
- **Guide me step by step.** Build one milestone at a time, explain what each piece does and why, and let me write or understand the code before moving on. Don't dump the whole app at once.
- Before each milestone, tell me which packages we're adding and what changes in `pubspec.yaml`, plus any Android/iOS config.
- Prefer simple, readable code over clever abstractions.

## The idea

A mobile app for storing photos and PDFs of bills **month by month**. The user chooses which month each bill belongs to. Bills come from the camera, the gallery, files, or from **WhatsApp via the Share button**. Months show up as folders. The user can **export any months they choose as a ZIP or PDF** and share it with their CA (chartered accountant) or anyone else.

## Target user

Individuals, freelancers and small business owners in India who collect bills all year and have to send them to a CA, usually per **financial year (April–March)**.

## MVP scope (v1)

### 1. Add bills
- Capture from the **camera**
- Pick from the **gallery** (multi-select)
- Pick **PDF/image files** from storage
- **Receive shared images/PDFs from other apps** (WhatsApp, Gmail, etc.) by registering as a share target
- After picking, show a **"Save to month" bottom sheet**:
  - Defaults to the current month
  - Month/year picker to choose another month
  - Optional note/label (e.g. "Electricity", "Amazon")
- Compress images on save (e.g. max ~1600px on the long edge, JPEG quality ~75) so exports stay small

### 2. Month folders
- Home screen: grid/list of month folders like **"Apr 2026"**, newest first, each showing a bill count and a thumbnail
- A folder is created automatically when its first bill is saved. Empty months aren't shown.
- Group or filter by **financial year** (e.g. FY 2025–26 = Apr 2025 → Mar 2026)
- Folder screen: thumbnail grid of bills
- Bill viewer: full-screen view with zoom (and a PDF viewer for PDF bills)
- Actions on a bill: **move to another month**, edit note, delete (with confirmation)
- Multi-select in a folder for bulk move/delete

### 3. Export
- Export screen: checklist of months, plus quick selects:
  - **"Select FY 2025–26"** (all 12 months of a financial year)
  - Select all / clear
- Formats:
  - **ZIP**: one subfolder per month (`2026-04_Apr/`), files named `2026-04-12_Electricity_01.jpg`. Original PDFs are kept as PDFs.
  - **PDF**: a single combined PDF with a **header page for each month** ("April 2026 — 7 bills"), then one bill per page, scaled to fit A4. Pages from PDF bills are merged in.
- Show progress during export and the final file size
- Hand the file to the **system share sheet** (WhatsApp, Gmail, Drive, etc.)
- Warn if the file is over ~100 MB (WhatsApp document limit)

### 4. Storage
- **Local-only, offline, no login** in v1
- Files are copied into the app's private documents directory; never reference the original gallery path, since it can get deleted
- Metadata goes in a local SQLite database

## Out of scope for v1 (later)
- Cloud backup/sync (Google Drive export first, then maybe Supabase)
- OCR for amount/date/vendor
- Categories and amount totals per month
- Auto document cropping/scanning (`google_mlkit_document_scanner`)
- Duplicate detection
- App lock (biometric/PIN)
- Multiple profiles (personal vs business)

## Tech stack (suggested; challenge it if something's better)

| Need | Package |
|---|---|
| Framework | Flutter (Android first, iOS later) |
| Camera / gallery | `image_picker` |
| Files (PDF/images) | `file_picker` |
| Share-in from WhatsApp etc. | `receive_sharing_intent` (or a maintained alternative) |
| Image compression | `flutter_image_compress` |
| Database | `sqflite` or `drift` |
| App storage paths | `path_provider`, `path` |
| ZIP export | `archive` |
| PDF export | `pdf` (+ `printing` if needed to rasterize/merge PDF pages) |
| PDF viewing | `pdfx` or similar |
| Share out | `share_plus` |
| State management | Keep it simple: `provider` or `riverpod` (explain the tradeoff to me) |

## Data model (starting point)

```
Bill
  id            TEXT (uuid) PK
  year          INTEGER        -- e.g. 2026
  month         INTEGER        -- 1-12
  file_path     TEXT           -- relative path inside app docs dir
  file_type     TEXT           -- 'image' | 'pdf'
  source        TEXT           -- 'camera' | 'gallery' | 'file' | 'share'
  note          TEXT NULL
  added_at      INTEGER        -- epoch ms
  size_bytes    INTEGER
```

Month folders are **derived** (`GROUP BY year, month`), not stored as a table.
Financial year of a bill: `month >= 4 ? year : year - 1` → "FY {fy}–{fy+1}".

## Suggested folder structure

```
lib/
  main.dart
  models/bill.dart
  data/
    database.dart
    bill_repository.dart
  services/
    file_storage_service.dart
    import_service.dart
    share_intent_service.dart
    export_zip_service.dart
    export_pdf_service.dart
  screens/
    home_screen.dart          -- month folders
    month_screen.dart         -- bills in a month
    bill_viewer_screen.dart
    export_screen.dart
  widgets/
    save_to_month_sheet.dart
    month_tile.dart
  utils/
    fy_utils.dart
    month_format.dart
```

## Milestones

1. **Project setup**: Flutter project, packages, Android permissions, folder structure
2. **Data layer**: Bill model, SQLite DB, repository with CRUD + "list months" query, FY utils with unit tests
3. **Import from camera/gallery/files**: copy and compress into app storage, plus the Save to month sheet
4. **Home + month screens**: folder grid, bill grid, viewer, move/delete
5. **Share-in from WhatsApp**: register intent filters, handle cold start and warm start
6. **ZIP export**: month selection screen, FY quick select, share sheet
7. **PDF export**: header pages, image fitting, merging PDF bills, progress, size warning
8. **Polish**: empty states, error handling, app icon, release APK

## Edge cases to handle
- A WhatsApp share arriving while the app is closed vs. already open
- A big multi-select (50+ photos) during import
- HEIC images from iPhones shared over WhatsApp
- Very large PDFs; the export running out of memory (process bills one at a time)
- A source file deleted after import (shouldn't matter, since we copy it)
- Low storage space during export

## Open questions
- Final app name?
- Should a bill default to the current month, or should we try to guess the month from the photo's date?
- Android only for v1, or iOS as well?
