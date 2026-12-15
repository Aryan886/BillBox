# BillBox — decisions for v1

Flutter app for storing photos and PDFs of bills month by month and exporting them for a CA (chartered accountant).
Full original brief: PROJECT_BRIEF.md (if present).

## How to work with me
- I'm a B.Tech Computer Engineering student. I know Dart and I'm learning Flutter architecture.
- Build one milestone at a time. Explain what each piece does and why before moving on.
- Before each milestone, list the packages added, the `pubspec.yaml` changes and any Android config.
- Prefer simple, readable code over clever abstractions.
- Run a quality check using the /simplify skill once the changes are implemented
- Then run a code-review after you commit some changes, then fix those issues and commit a new fixed version(after clarifying with me what needs to fixed and changes which you'll be making). 
- Do not add unnecessary fallbacks, double same use case function

## v1 scope (everything except PDF export)
1. **Add bills**: a "+" button opens a sheet with Camera, Gallery (multi-select) and Files (images + PDFs). Adding from inside a month folder pre-selects that month.
2. **Share-in** from WhatsApp, Gmail and other apps: images and PDFs, one or many. Handle both cold start (app closed) and warm start (app open). Opens the same Save to month sheet.
3. **Save to month sheet**:
   - Defaults to the current month.
   - 4×3 month grid ordered Apr→Mar with `‹ FY 2026–27 ›` arrows. Any month is selectable, future ones included.
   - Required **category** chips under the grid: GST, Kaccha bill, Client Receipt. None preselected (Save is disabled until one is tapped), except from "+" inside a category or label folder, which preselects it. One category per batch.
   - One optional note per batch. The note is the bill's **label**.
   - After saving, a snackbar "Saved to <Mon YYYY>" with a "View" action.
4. **Saving**:
   - Images are compressed to JPEG (long edge max 1600px, quality ~75; this also converts HEIC). PDFs are stored unchanged.
   - Process one file at a time behind a blocking progress dialog ("Saving 12 of 50…"). Skip failures and report them at the end ("48 saved, 2 failed").
5. **Storage**:
   - Per-month folders in the app docs dir: `bills/YYYY-MM/<uuid>.jpg|.pdf`. The DB stores the relative path.
   - Moving a bill: move the file first, then update the DB, and move the file back if the DB update fails.
6. **Home screen**: month folders in sections per financial year, newest first. 2-column grid of tiles (thumbnail, "Apr 2026", "7 bills"). Empty months are hidden.
7. **Month → Category → Label screens**:
   - Month: always the three category tiles (latest thumbnail or a placeholder, name, count incl. "0 bills") in a 2-column grid.
   - Category: one tile per label (notes matched ignoring case and spaces, spelled like the earliest bill's note), then bills without a note as a 3-column grid.
   - Label: 3-column thumbnail grid. PDFs show a first-page thumbnail with a PDF badge.
   - Emptying a label folder goes back to its category; emptying the month goes back to Home.
8. **Viewer**:
   - Swipes only through the folder it was opened from (a label folder, or a category's loose bills).
   - Images: `InteractiveViewer` inside a `PageView` (pinch zoom, swipe between bills).
   - PDFs: `pdfx` viewer.
9. **Bill actions**: move to another month and/or category (one sheet, preset to the current ones), edit note, delete with confirmation.
10. **Multi-select**: long-press to start, bulk move and bulk delete, inside one label folder or one category's loose bills (never across categories).
11. **ZIP export**:
    - Month checklist with "Select FY xxxx–yy", "Select all" and "Clear".
    - One folder per month (`2026-04_Apr/`), inside it one folder per category that has bills (`GST/`, `Kaccha bill/`, `Client Receipt/`), inside that one folder per label (`Electricity/`, same grouping as the app, characters illegal in file names become `_`); bills without a note sit loose in the category folder. A bill whose file is missing from storage is left out, and the result screen warns about it. Files named by date added + counter within their final folder (`2026-04-12_01.jpg`); PDFs stay PDFs. ZIP named `BillBox_2026-04_to_2027-03.zip`.
    - Show progress and the final size; warn if over 100 MB.
    - Result screen buttons: **Share** (share sheet) and **Save to device** (folder picker).

**Later (not v1):** combined PDF export, plus the brief's out-of-scope list (cloud backup, OCR, categories/totals, document scanning, duplicate detection, app lock, profiles).

## Tech stack
| Need | Package |
|---|---|
| Platform | Android only, minSdk 24 (Android 7.0+), applicationId `com.aryankhade.billbox` |
| State | `flutter_riverpod`, no codegen (Notifier / AsyncNotifier) |
| Database | `sqflite` (plain SQL, single `bills` table) |
| Camera and gallery | `image_picker` |
| Files and Save to device | `file_picker` |
| Share-in | `flutter_sharing_intent` (chosen over `receive_sharing_intent` in #14) |
| Compression | `flutter_image_compress` |
| PDF viewing and thumbnails | `pdfx` |
| ZIP | `archive` |
| Share out | `share_plus` |
| Helpers | `path_provider`, `path`, `uuid`, `intl` |

## Data model
```
Bill: id TEXT uuid PK, year INT, month INT (1-12),
      category TEXT 'gst'|'kaccha'|'clientReceipt', file_path TEXT (relative),
      file_type TEXT 'image'|'pdf', source TEXT 'camera'|'gallery'|'file'|'share',
      note TEXT NULL, added_at INT (epoch ms), size_bytes INT
```
Month folders are derived with `GROUP BY year, month`. Category and label folders are split in Dart from one month's bills (`lib/utils/label_folders.dart`). Changing only a bill's category is a DB update; the file stays in `bills/YYYY-MM/`.
Financial year: `month >= 4 ? year : year - 1` → "FY {fy}–{fy+1}".

## Milestones
1. Project setup (packages, Android minSdk and permissions, folder structure)
2. Data layer + FY utils with unit tests
3. Import from camera/gallery/files + Save to month sheet
4. Home + month screens, viewer, move / edit note / delete, multi-select
5. Share-in from WhatsApp (cold and warm start)
6. ZIP export (Share + Save to device)
7. Polish (empty states, errors, app icon, release APK)
