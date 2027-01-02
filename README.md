# Glean

An Android Hacker News reader and personal reading library that turns saved links, comments, videos, and thoughts into a weekly roundup.

## The workflow

1. **Read:** browse HN, search, open discussions, and save directly from a story or comment. Tap a saved article’s bookmark again, or choose **Remove saved comment** in a comment’s long-press menu, to unsave. Removed items stay in Archived with their notes, and Undo restores them. Share links or selected text from another Android app into Glean. Capture saves locally first; titles and other metadata load afterward.
2. **Saved:** search the library, add a private thought, long-press to select multiple items and archive with undo, and include items in this week's draft. Notes autosave when text changes; cursor movement and selection do not trigger saves. Prose fields request sentence capitalization from your keyboard. A checked **Added this week** button tracks membership in the current draft. Saving a known HN item or canonical URL reuses the existing bookmark.
3. **This week:** add saved items or select multiple gallery photos, drag cards into any order, and tap a card to edit its public text, quote, attribution, or source link. Articles, quotes, photos, videos, and web links can be interleaved. Each photo is its own card with an optional caption and explanation; use the drag handle or Move up / Move down. There are no mandatory content sections.
4. Edit the issue title and optional opening, read the rendered preview, and publish. Glean generates Markdown; no Markdown editor is required. Private notes only become public when you explicitly copy them into a card.

In Saved, long-press any card (or tap **Select items**) to enter selection mode. Tap more cards, use **Select all** for the current search/filter, then **Archive selected**. Archived items can be selected and restored together. Back or the close button exits selection. Archiving preserves notes and any cards already in an issue.

After a successful upload, the included saves automatically move to **Archived**. Your notes and editable roundup cards are kept. Use the **Published** filter to find previously published saves, labeled with their issue week; swipe an archived item to restore it to Saved. Failed uploads leave saves in place. On upgrade, items already marked published move to Archived once.

Drafts persist on the phone. Issue history keeps older drafts and published issues available. Publishing again updates the same issue file rather than appending duplicate content. Glean checks the remote file SHA and stops if somebody changed the file independently. An upload confirmation and a live-page check distinguish a GitHub commit from a completed Pages deployment.

## My Hacker News activity

Open the menu in **Read** to see your username and karma. Tap your username or **My activity** to find your latest comments. You can also go there from the **Reply sent** message or your HN account in Settings.

Each comment shows its story, age, direct replies and points when HN provides them. Tap a comment to read that branch immediately, then tap **Full discussion** for the rest of the thread. **Submissions** lists stories you posted. Pull down to refresh or use the button at the end of either list for older entries.

Glean uses your existing HN session to read your own comment scores. Points are the score HN displays, not a breakdown of votes. If the session expires, you can still see public activity and sign in again for points. Activity stays in memory and is excluded from your library, backups and roundups unless you explicitly save a comment.

## Photos, video, and links

Gallery photos are copied into the local draft, so moving or deleting the original does not break the issue. Glean rotates them upright, resizes the longest edge to at most 2400 pixels, converts to JPEG, and removes source metadata (including EXIF/GPS). Animated images use their first frame. The preview shows local photos before you connect GitHub. Photos are included in library backups.

Published article headings include a small linked Hacker News icon beside the article link. Saved-comment attribution stays inside the quote and links directly to that comment; there is no duplicate discussion link beneath it. The in-app preview uses an inline **HN** link in the same position.

Publishing uploads each photo to `assets/<content-hash>.jpg` inside your selected publishing folder before writing the Markdown. For `_roundup`, that means `_roundup/assets/` in GitHub and `/roundup/assets/` on the website. Retries reuse identical uploads and never overwrite a different image. Removing a photo from an issue removes its reference; already-published image files remain in GitHub so older revisions keep working.

YouTube links use a responsive, privacy-enhanced player on the website. Tap a video card in **This week** to preview the frame. **Auto** uses portrait (9:16) for `/shorts/` and landscape (16:9) for other links. Select **Portrait** for a vertical video shared as a `youtu.be` or watch link. **Start at** accepts minutes and seconds or total seconds. Changing it edits the public link on that card and leaves the saved bookmark alone. Add an optional caption in the public thought field.

The reader preview shows the chosen shape and opens YouTube externally. The published title links to YouTube in case embedding is disabled. URLs in notes and excerpts also become clickable links.

## GitHub and gapp.in

In Settings, choose **Connect GitHub**, copy the device code, and approve Glean at GitHub. No client secret or pasted PAT is required. The bundled public OAuth client ID is `Ov23liRaL0nYAN77ycqb`; device flow must be enabled on that registration. The app requests `public_repo` access and lists writable public repositories. Existing PAT connections remain readable during migration; reconnecting replaces them with the device-flow session.

For the companion website:

- Repository: `ganeshapp/ganeshapp.github.io`
- Folder: `_roundup`
- Branch: the site's publishing branch
- Site URL: `https://www.gapp.in` (the existing custom domain)

The website changes must be deployed before first use: a Jekyll `roundup` collection, `roundup` layout, and `/roundup/` index. Glean writes `_roundup/2026-W46.md`, for example, with a permalink of `/roundup/2026-W46/`. The Roundup index and site search discover it automatically.

For another build, override the public client ID with `--dart-define=GITHUB_CLIENT_ID=...`. Tokens stay in platform secure storage and are excluded from backups.

## Comment exports for AI

From a discussion's overflow menu, choose **Export discussion for AI**. Select 10, 30, or 50 top-level threads and 2 or 3 reply levels. Android WorkManager downloads up to 300 comments in the background, retries interrupted downloads, and resumes pending work after restart. Android's battery and network policies can delay execution.

Open **Comment exports** in the sidebar to inspect, share, retry, or delete an export. The JSON preserves reply hierarchy, authors, source URLs, sibling rank, missing branches, and sampling limits. Glean does not call an AI service itself.

- **Share for AI** sends a `.txt` file containing the insight prompt and the complete exported JSON together.
- **Share as text** sends that same content as plain text; long discussions automatically use a text attachment to avoid Android's share-size limit.
- **Save for AI** saves the combined file directly to your device. If Gemini is absent from the Android share sheet, use this and attach the saved file in Gemini. No Slack detour or separate prompt copy is needed. Android only lists apps that accept the selected share type; Glean cannot force an app to accept attachments.
- **JSON options** retains raw JSON sharing and **Save JSON to device**. **Copy insight prompt** and **Inspect JSON** remain available.

HN's API does **not** expose comment vote counts. Exports use HN's ranked display order, not an invented vote threshold. Limited or interrupted samples are labeled explicitly. See the [official HN API](https://github.com/HackerNews/API).

Tap a comment to collapse its thread. Links have extra touch space on each line, so tapping just beside a link opens it and keeps the thread expanded. Long-press actions include **Copy text** and **Select text…** for copying just a few lines.

## Backup and migration

Settings can export or restore a JSON backup of saved items, private notes, ordered drafts, publication history, photos, and completed comment exports. Backups have a 200 MB limit. Restore replaces the local library after confirmation; GitHub credentials stay on the device. Database version 5 keeps existing cards in Auto mode and remembers manual video orientation choices in drafts and backups. Both old version 1 backups and photo-inclusive version 2 backups can be restored. Previously generated Markdown files are left in their existing location and are not imported as editable issues.

## Development

Requires Flutter 3.29+ / Dart 3.7+ and an Android SDK. Android 5.0+ is supported.

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter run
flutter build apk --release --split-per-abi
```

The prose editor includes a narrowly scoped Android touch workaround for [Flutter’s virtual-keyboard Shift selection bug](https://github.com/flutter/flutter/issues/184744). Single touch taps place the caret; long press, double tap, and mouse Shift-selection keep their normal behavior. The shared Flutter SDK is unchanged.

The repository's existing release build configuration uses the local debug signing key. Keep the same signing key when updating an installed build; use a dedicated release keystore for wider distribution.

Tests cover bulk selection/filtered select-all/archive/restore/undo, large-library archive transactions, article icon and quote-attribution output, v1/v2/v3 database migrations, Android touch selection with a stuck Shift modifier, sentence-capitalization input configuration, quote contrast, reactive draft membership, automatic publication archiving, photo import/recovery, image normalization, media publishing and upload retries, AI sharing/save formats, persistent mixed ordering, private/public text boundaries, autosave, URL deduplication, backup validation, comment hierarchy and sampling, OAuth polling, safe GitHub updates, and phone layouts. Optional test artifacts:

```sh
GLEAN_SITE_FIXTURE=/tmp/roundup-fixture.md flutter test test/roundup_repository_test.dart
GLEAN_TEST_FONT_DIR="$FLUTTER_ROOT/bin/cache/artifacts/material_fonts" \
GLEAN_TEST_SCREENSHOTS=/tmp/glean-screenshots flutter test test/widget_test.dart
```

## License

MIT
