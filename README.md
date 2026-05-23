# DailyWordsWatch

A standalone watchOS SwiftUI app for learning five English words each day from your Notion `English words` page.

## Features

- Picks a stable set of 5 words from the current date.
- Loads vocabulary from `DailyWordsWatch/VocabularySource.json` immediately.
- Can refresh vocabulary from a hosted JSON URL and cache it on the watch.
- Includes `Scripts/sync-notion-words.mjs` to refresh that JSON from Notion.
- Lets you mark words as remembered.
- Double-tap a word card to remove it from the current day.
- Persists today's remembered and removed words locally.
- Schedules 9:00 AM local notifications with each day's 5 words.
- Uses watch-friendly SwiftUI animations and haptic feedback.

## Sync From Notion

The watch app does not embed a Notion API token. To refresh the vocabulary, create a Notion integration, share the `English words` page with it, then run:

```sh
NOTION_TOKEN=secret_xxx node Scripts/sync-notion-words.mjs
```

The default Notion page is:

```text
54a15ea0-9470-401c-924d-92ec468d4aaa
```

You can override it with `NOTION_PAGE_ID=...`.

## Remote Refresh

The watch app cannot safely store a Notion token. Instead, publish `VocabularySource.json` to a public HTTPS URL, then put that URL in `VocabularyBank.remoteSourceURLString` in `DailyWordsWatch/Vocabulary.swift`.

This repo includes `public/VocabularySource.json` for static hosting. The Notion sync script updates both the bundled app JSON and this hosted copy.

Then deploy the `public` folder with your static host. For Vercel, from this project folder:

```sh
vercel --yes
```

Use the deployed URL plus `/VocabularySource.json` as `remoteSourceURLString`. This project is currently configured to use:

```text
https://daily-words-watch.vercel.app/VocabularySource.json
```

When the watch app opens, it uses the cached or bundled vocabulary first, then refreshes the remote JSON in the background. You only need to rebuild the watch app when the remote URL changes, not every time the vocabulary changes.

## Daily Reminders

When the app opens, it asks for notification permission if needed and schedules a rolling set of 9:00 AM local reminders for the next 14 days. Each reminder includes that day's 5 terms. The schedule is refreshed whenever the app refreshes vocabulary, so newly published words can appear in future reminders without reinstalling the app.

For testing, the app also schedules one same-day reminder about 20 seconds after launch. Opening the app again reschedules that test reminder.

## Open

Open `DailyWordsWatch.xcodeproj` in Xcode, then run the `DailyWordsWatch` scheme on a watchOS simulator.
