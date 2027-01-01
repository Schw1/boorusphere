Unofficial fork of Boorusphere 1.5.4 for iOS and Android: an unsigned IPA for sideloading (Sideloadly, AltStore) and signed Android APKs with the same features.

## New
<!-- Changes for the next release go here, one '- ' entry each. -->
- **Fix: random on Danbooru:** searches with many posts ended with HTTP 500 when "random" was on. Danbooru is now asked to draw some random posts instead of sorting everything it found; scrolling on draws the next ones. This also helps For you and "More like this".

## In 1.5.4-ios.21
- **For you: better picks:** the found posts are ranked by how well their tags fit what you like, without one tag taking over. What is special to your taste counts most: tags you like far more often than they come up anyway, and artists, characters and series count double. Tags that are common everywhere hardly matter.
- **For you: no repeats:** posts the feed already showed don't come back, not even from another booru. If a load brings fewer than 20 new ones, the feed looks through more pages first, and only then fills up with known ones.
- **For you: familiar or new:** a slider under Your feedback sets the share of posts from newly discovered tags (0 to 50 %, at first 20 %). There are never more than that while there are enough others. A tag you have liked only once or twice in a big library can be discovered too.
- **For you: tag pairs:** up to two searches ask for two tags that often come together in what you like: a character or series with a motif, or else two motifs. They show the newest posts first; if a pair finds nothing, the first tag is searched alone, in the order you chose.
- **For you: learns what worked:** tags whose posts in the feed you liked, favorited or sent to Monbooru come up more often.
- **For you: bigger sample:** the feed learns from 600 posts of your Monbooru library instead of 300. If part of them takes too long to load, it goes on with the rest.
- **More like this:** a new button at the side of every post finds similar ones: by the same artist, with the same characters, and with what is special about the picture, the most alike first. It can also look on another server.
- **For you: your feed stays:** leaving the page or closing the app keeps the feed and the place you were at. "Previous feed" brings back the one before a refresh.
- **For you: artists:** a new tab shows the newest posts of artists you like (two posts or more) or follow, with a number when there are new ones since your last visit, also at For you in the menu. Artists with new posts come first and have a dot. Follow an artist in the details of a post or by name, or hide one. Your choices are part of the backup.
- **For you: learns better:** recent likes count up to twice as much as those from a year ago, and downloads count as likes now.
- **For you: why:** the details of a post tell which tags it was found with and why it fits, each with more, less or never.
- **Versions of a picture** (with and without text, other outfits …) are one tile with "+4" in For you, if the booru links them to each other. Tap the number to see all of them, on the tile or at the side of the opened picture. For searches, turn it on with "Group versions of a picture" in the settings.
- **Way back:** a search opened from For you, the details of a post or another search has a back button next to the search field. On iOS, a swipe from the left edge goes back as well.
- **Monbooru, several posts:** the selection is free again right after sending; you can go on and select the next posts while monloader is still working. A message tells the result once all of them are done.
- **Monbooru history:** a new button checks for sends without a good result (e.g. "No result" after the app was closed) whether the picture is in Monbooru: by its md5 in Monbooru, then by asking monloader for the job. What isn't there or stays unclear can be sent again from the message; monloader skips duplicates. Opening the history checks sends without a result by itself.
- **Fix:** paging through posts of For you goes on with the posts loaded meanwhile, instead of stopping at the end of those there when the post was opened.
- **Fix: endless loading:** with many blocked tags, or posts that are already shown, loading could stay on the spinner forever. After four such pages in a row the app now says so and offers to keep looking. Unblocking a tag also brings back the posts that were skipped.
- **Fix: servers that don't answer:** requests to boorus now have a time limit (10 s to connect, 20 s without an answer) instead of loading for minutes or forever. The error says which server didn't answer.
- **Fix: refreshing while more loads:** results of the old list no longer end up in the new one.
- **Fix: archives on Danbooru-type servers:** with "Display original content" on, posts whose original is a .zip showed "Failed to load image"; they now show the picture.
- **Fix: big scans in the reader:** archive pages are shown at no more than 4096 px on their longest side, like other pictures, so huge ones no longer use up the memory.
- **Backup:** if a backup can't be created (e.g. no free storage), the app says so instead of showing "Creating backup..." forever.
- **Restore:** if a backup brings another address for a server or for monloader, the stored token and the login data in the URL suffix don't go along with it. Enter them again in the settings. "Reset to default" also deletes the tokens of the removed servers.
- **Servers:** removing a server asks first, as its API token is deleted too.
- **Monbooru:** sending several posts no longer waits up to 10 seconds per post for the duplicate check when Monbooru can't be reached.
- **Translated:** error messages and the position in the post viewer are now in the app's language (so far English and German).

## In 1.5.4-ios.20
- **For you: your say:** each tag above the feed has a button for "More like this" (comes up as often as your most common tags, even without favorites), "Less of this" (rarely searched) or "Never show it" (no longer searched, and its posts are left out of the feed; the tag blocker is not touched). In a post opened from the feed, thumbs at the side: up counts like a favorite without being one, down hides the post and its tags count less. Long-pressed posts can be marked "Not interested" too. The tune button lists everything you told the feed, to take it back. Kept in backups with the settings.
- **For you: more variety:** each refresh searches twice as many tags: 8 on one server (10 with all servers; nhentai stays at 4), drawn from all your tags, also those of a single post; common ones still come up more often. Besides them, the feed searches about one new tag for every four that it found among their results (an artist, character or series counts double), marked with a compass. At most five searches run at the same time, so a booru isn't asked too much at once.
- **For you: your Monbooru:** with a Monbooru server set up, a random sample of 300 posts from your Monbooru library counts like favorites, so the feed works without any favorites. The sample is fetched again every 30 minutes; if Monbooru can't be reached, the feed goes on with the last one (or without it). Posts already in Monbooru (that the feed knows of) are left out of the feed. The tune button shows what the feed learned from.
- **For you: thumbs down, fairer:** a thumbs down no longer takes a full point off every tag of the post, which threw out tags of just a few liked posts after one thumbs down. A tag now weighs less in proportion to how often it comes with posts you didn't like (two liked, two thumbs down: half as much); only "Never show it" removes it. Tags that are in several of your thumbs down but hardly in what you like are probably why: the feed no longer suggests them as new tags, and the tune button lists them with "Less of this" and "Never show it".
- **For you: order:** a new button chooses how the feed asks for each tag's posts: newest first, random (old posts too) or mixed (the default: every other tag at random). Only for the feed; searches keep their own order.
- **Monbooru:** sending a post no longer shows a "Sent to Monbooru" banner, nor one when it was added, so paging on to the next pictures isn't covered by it. The cloud icon in the post shows how it went, and the Monbooru history lists every result. A banner still appears when sending fails.
- **Under the hood:** the whole code was gone through and tidied up: the Gelbooru-style boorus share one parser, repeated parts were merged and unused ones removed. Nothing should look or work differently.

## In 1.5.4-ios.19
- **New home:** the project is now at github.com/Schw1/boorusphere (formerly boorusphere-ios), as it is no longer iOS-only. Update checks and the nhentai tag list use the new address; older versions keep working through GitHub's redirect.
- **Changelog:** the in-app changelog now lists the changes of each release, including those of 1.5.4-ios.18.

## In 1.5.4-ios.18
- **Related posts:** the post details show the parent post, other versions and child posts, and the pools the post is in (Danbooru, e621), each opening a search. Pools open in their reading order on Danbooru. Shown for Danbooru, e621, Gelbooru, Safebooru and Moebooru (yande.re, Konachan).
- **App data out of sight (iOS):** favorites, servers, settings and the other app data were stored in the folder the Files app shows (Files → On My iPhone → Boorusphere), where they could be deleted by accident and showed login data. They are now kept where only the app sees them; the first start of this version moves them over. Downloads and backups stay in the Files app.
- **Fix:** downloads with a `%` in the file name failed; names in other scripts (e.g. Japanese) became `____.jpg`. Names are now kept readable, with the post id when nothing readable is left.
- **Fix:** very large originals (e.g. 10000 × 10000 px) with "Load original" could close the app. Pictures larger than 4096 px are now shown at 4096 px on their longest side.
- **Restore:** a server whose address in the backup differs from the one on this device loses its stored API token, so it is never sent to another address. Enter it again in the server settings.
- **Local network:** addresses like `nas`, `*.fritz.box`, `*.internal` and local IPv6 addresses count as local: no plain-HTTP warning for their token, and their icons are not looked up at DuckDuckGo.
- Settings dialogs (sort, language, rating, parser, download quality and filter) use the current Flutter radio buttons; under the hood the app was tidied up (no analyzer findings, more tests).

## In 1.5.4-ios.17
- **Server list in the menu:** only pinned servers and the active one are listed; all servers are in a list that opens on tap. Pin or unpin with the pin icon or a long press. Pins are in backups (with the server list).
- **Fix:** blocked tags no longer show up in the tag suggestions while typing.
- **Fix:** the favorite heart and the download mark stay on a post after its score or tags changed on the server.
- **Restore:** a backup only replaces favorites, servers, blocked tags, search history and settings once that part of the backup could be read; a broken entry is skipped instead of leaving the data half restored.
- **Faster:** pages load quicker with many blocked tags; the first nhentai search no longer stutters; following jobs after "Send to Monbooru" reuses one connection.
- **Caches:** server icons are kept between app starts (for 7 days). Cached images older than 7 days are removed when the app starts; "Clear cache" also removes the server icons.
- **Privacy:** API requests no longer send their own address (with login data from the URL suffix) as Referer, only the server's address. Links in the post details only open web addresses; a source that is plain text is shown as text.

## In 1.5.4-ios.16
- **For you:** new feed in the menu with posts of the current server for tags you like, learned from your favorites and what you sent to Monbooru. Each refresh picks other tags and starts at a random result page; the server button switches the server or searches all boorus at once; tap a tag to search it.
- **Translation notes:** translated Danbooru and yande.re/konachan images, and Monbooru images with annotations (from its booru lookups), show boxes over the speech bubbles; tap one for its text. The translate button in the viewer hides them. Shown while the image isn't zoomed.
- **Continue reading:** new list in the menu with the galleries and Monbooru archives you read recently, newest first, with the page you left off. Long-press to select entries and remove them from the list. Galleries read before this version show up once you open them again.
- **Saved searches:** save the current search (menu → Saved searches) and see how many posts are new since you last opened it, for every server. Checked when the app starts and when the list is opened (pull down to check again). Searches with their own `order:` get no count.
- **Faster reading:** the reader loads the next pages in the background.
- **Monbooru history:** menu → Monbooru history lists the posts you sent with their result (added, already there, failed and why). Failed ones can be sent again, swipe left to remove an entry (only from the list), or remove all successful ones with the button at the top; sends without a result are asked for again when the list opens. Errors from monloader now include its reason (e.g. `Error 400: …`).
- **Backups** now also include reading progress, the Continue reading list and saved searches (new checkbox, on by default).
- **nhentai:** related galleries in the gallery details. Tags are typed like on Danbooru (`big_breasts -netorare english`); the app turns them into nhentai's `tag:"…"` form. Words that aren't tags search titles; put a title in quotes (`"school days"`) to keep it a title search. The old form still works.
- **Fix:** posts with more than 64 tags (often rule34) were rejected by monloader (`Error 400: at most 64 tags`); the first 64 are sent now.

## In 1.5.4-ios.15
- Sending an nhentai gallery to Monbooru added the app's search tokens as extra tags (`tag:_big_breasts`, `language:english`, `category:manga`). Now only the tags gallery-dl reads from the gallery are used.

## In 1.5.4-ios.14
- **Reading progress:** galleries and Monbooru CBZ archives remember the last page read; the Read button continues there, the thumbnail shows the progress.
- **nhentai tag suggestions** while typing in the search (also `tag:`, `artist:`, `-tag:` …). Search results now know their tags, so blocked tags hide galleries too.

## In 1.5.4-ios.13
- **Sort button:** the search bar has a sort button next to rating and random, with what the server supports, e.g. Danbooru rank/score/favorites/oldest, Gelbooru score/oldest, Monbooru oldest/file size. Remembered per server.
- **nhentai:** can be added as a server (Servers → Add, address `https://nhentai.net`). Galleries open in the reader. The search bar gets a sort button (newest, popular today/this week/this month/all time) instead of the rating; `order:rank` etc. in the search does the same, e.g. `language:english order:rank`. A language button filters English, Japanese or Chinese galleries. Random order shuffles the result pages.

## In 1.5.4-ios.12
- **Android:** APKs for Android, signed with this fork's own key. The app ID is `io.github.schw1.boorusphere`, so it installs next to the original Boorusphere (move your data with Backup and Restore). Updates can be installed from the app.
- **Send several posts to Monbooru:** long-press a thumbnail (timeline or Favorites) to select posts, then send them in one go.
- **Result after sending:** the app follows the monloader job and shows whether the post was added, was already in Monbooru, or failed (and why). Needs read scope on the monloader token in addition to write.
- **Duplicates:** the send button shows a check mark when the post is already in your Monbooru server (from the server list), and asks before sending it again. Batch sends skip those posts.
- **CBZ archives from Monbooru:** shown with their cover and a **Read** button that opens a page reader (swipe left to right, zoom, page slider).
- **Video seek bar:** new button in the video toolbar for a bigger seek bar with times and 10-second jumps.
- **Signature warning:** two days before the sideloading signature expires, a banner reminds you to install the app again. About shows the date.
- **Moving to another device:** "Include login data" in the backup dialog now also includes the API tokens (Monbooru servers, monloader), e.g. to move from iPhone to Android. Off by default, automatic backups never include them.
- **Update notice on iOS:** the drawer and About page show when a newer release is out, with a link to it.

## Earlier in 1.5.4-ios
- **Another zoom step:** the grid button now goes down to two columns less than the width-based default (e.g. 2 columns on a tablet in portrait), for even bigger thumbnails.
- **Requires iOS 14 or later** (was iOS 13).

## Security
- The monloader token ("Send to Monbooru") is now stored in the iOS Keychain instead of the app database and is no longer part of backups. An existing token is moved automatically.
- Login data in a server's URL suffix (e.g. `api_key=…`) is left out of backups unless you check **Include login data**. Restoring such a backup on the same device keeps your keys.
- Built with Flutter 3.41 and updated dependencies (including a file_picker security fix).

## New in ios.9
- Monbooru server icons load (icons linked from the server's login/start page).
- Backups can include the monloader settings (address and token for "Send to Monbooru"; the token is stored in plain text in the backup file).
- Zoom step with one column less.

## New in ios.7
- **Native Monbooru support:** add your Monbooru instance under Servers → Add with an API token (`read` scope). The token is stored in the iOS Keychain, only on this device, not in backups.
- **Automatic backups:** Settings → Backup and Restore. Runs when the app is opened (daily or weekly) and keeps the newest 1/3/5/10 automatic backups; manual backups are never deleted.
- **Random order:** "random" toggle next to the rating filter in the search bar, for every supported booru type.
- **Server icons** are loaded from the server itself first, so self-hosted servers like Monbooru get their icon. Local addresses are no longer sent to DuckDuckGo.
- The in-app changelog now lists the iOS changes.

## Included from earlier releases
- Send to Monbooru (via monloader), Save to Photos, app language support for the new features, version shown in the app, app icon and restore fixes.

## Installation
- **iOS:** download `boorusphere-unsigned.ipa` and install it with Sideloadly over the existing app (same Apple ID, don't delete the app first, so your data is kept). With a free Apple ID the signature expires after 7 days. Developer Mode must be enabled on the iPhone.
- **Android:** `boorusphere-arm64-v8a.apk` fits most phones; `boorusphere-universal.apk` works everywhere.
