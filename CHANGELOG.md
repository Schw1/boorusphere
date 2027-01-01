## 1.5.4
* For you: better picks: the found posts are ranked by how well their tags fit what you like, without one tag taking over. What is special to your taste counts most: tags you like far more often than they come up anyway, and artists, characters and series count double. Tags that are common everywhere hardly matter.
* For you: no repeats: posts the feed already showed don't come back, not even from another booru. If a load brings fewer than 20 new ones, the feed looks through more pages first, and only then fills up with known ones.
* For you: familiar or new: a slider under Your feedback sets the share of posts from newly discovered tags (0 to 50 %, at first 20 %). There are never more than that while there are enough others. A tag you have liked only once or twice in a big library can be discovered too.
* For you: tag pairs: up to two searches ask for two tags that often come together in what you like: a character or series with a motif, or else two motifs. They show the newest posts first; if a pair finds nothing, the first tag is searched alone, in the order you chose.
* For you: learns what worked: tags whose posts in the feed you liked, favorited or sent to Monbooru come up more often.
* For you: bigger sample: the feed learns from 600 posts of your Monbooru library instead of 300. If part of them takes too long to load, it goes on with the rest.
* More like this: a new button at the side of every post finds similar ones: by the same artist, with the same characters, and with what is special about the picture, the most alike first. It can also look on another server.
* For you: your feed stays: leaving the page or closing the app keeps the feed and the place you were at. "Previous feed" brings back the one before a refresh.
* For you: artists: a new tab shows the newest posts of artists you like (two posts or more) or follow, with a number when there are new ones since your last visit, also at For you in the menu. Artists with new posts come first and have a dot. Follow an artist in the details of a post or by name, or hide one. Your choices are part of the backup.
* For you: learns better: recent likes count up to twice as much as those from a year ago, and downloads count as likes now.
* For you: why: the details of a post tell which tags it was found with and why it fits, each with more, less or never.
* Versions of a picture (with and without text, other outfits …) are one tile with "+4" in For you, if the booru links them to each other. Tap the number to see all of them, on the tile or at the side of the opened picture. For searches, turn it on with "Group versions of a picture" in the settings.
* Way back: a search opened from For you, the details of a post or another search has a back button next to the search field. On iOS, a swipe from the left edge goes back as well.
* Monbooru, several posts: the selection is free again right after sending; you can go on and select the next posts while monloader is still working. A message tells the result once all of them are done.
* Monbooru history: a new button checks for sends without a good result (e.g. "No result" after the app was closed) whether the picture is in Monbooru: by its md5 in Monbooru, then by asking monloader for the job. What isn't there or stays unclear can be sent again from the message; monloader skips duplicates. Opening the history checks sends without a result by itself.
* Fix: paging through posts of For you goes on with the posts loaded meanwhile, instead of stopping at the end of those there when the post was opened.
* Fix: endless loading: with many blocked tags, or posts that are already shown, loading could stay on the spinner forever. After four such pages in a row the app now says so and offers to keep looking. Unblocking a tag also brings back the posts that were skipped.
* Fix: servers that don't answer: requests to boorus now have a time limit (10 s to connect, 20 s without an answer) instead of loading for minutes or forever. The error says which server didn't answer.
* Fix: refreshing while more loads: results of the old list no longer end up in the new one.
* Fix: archives on Danbooru-type servers: with "Display original content" on, posts whose original is a .zip showed "Failed to load image"; they now show the picture.
* Fix: big scans in the reader: archive pages are shown at no more than 4096 px on their longest side, like other pictures, so huge ones no longer use up the memory.
* Backup: if a backup can't be created (e.g. no free storage), the app says so instead of showing "Creating backup..." forever.
* Restore: if a backup brings another address for a server or for monloader, the stored token and the login data in the URL suffix don't go along with it. Enter them again in the settings. "Reset to default" also deletes the tokens of the removed servers.
* Servers: removing a server asks first, as its API token is deleted too.
* Monbooru: sending several posts no longer waits up to 10 seconds per post for the duplicate check when Monbooru can't be reached.
* Translated: error messages and the position in the post viewer are now in the app's language (so far English and German).
* For you: your say: each tag above the feed has a button for "More like this" (comes up as often as your most common tags, even without favorites), "Less of this" (rarely searched) or "Never show it" (no longer searched, and its posts are left out of the feed; the tag blocker is not touched). In a post opened from the feed, thumbs at the side: up counts like a favorite without being one, down hides the post and its tags count less. Long-pressed posts can be marked "Not interested" too. The tune button lists everything you told the feed, to take it back. Kept in backups with the settings.
* For you: more variety: each refresh searches twice as many tags: 8 on one server (10 with all servers; nhentai stays at 4), drawn from all your tags, also those of a single post; common ones still come up more often. Besides them, the feed searches about one new tag for every four that it found among their results (an artist, character or series counts double), marked with a compass. At most five searches run at the same time, so a booru isn't asked too much at once.
* For you: your Monbooru: with a Monbooru server set up, a random sample of 300 posts from your Monbooru library counts like favorites, so the feed works without any favorites. The sample is fetched again every 30 minutes; if Monbooru can't be reached, the feed goes on with the last one (or without it). Posts already in Monbooru (that the feed knows of) are left out of the feed. The tune button shows what the feed learned from.
* For you: thumbs down, fairer: a thumbs down no longer takes a full point off every tag of the post, which threw out tags of just a few liked posts after one thumbs down. A tag now weighs less in proportion to how often it comes with posts you didn't like (two liked, two thumbs down: half as much); only "Never show it" removes it. Tags that are in several of your thumbs down but hardly in what you like are probably why: the feed no longer suggests them as new tags, and the tune button lists them with "Less of this" and "Never show it".
* For you: order: a new button chooses how the feed asks for each tag's posts: newest first, random (old posts too) or mixed (the default: every other tag at random). Only for the feed; searches keep their own order.
* Monbooru: sending a post no longer shows a "Sent to Monbooru" banner, nor one when it was added, so paging on to the next pictures isn't covered by it. The cloud icon in the post shows how it went, and the Monbooru history lists every result. A banner still appears when sending fails.
* Under the hood: the whole code was gone through and tidied up: the Gelbooru-style boorus share one parser, repeated parts were merged and unused ones removed. Nothing should look or work differently.
* New home: the project is now at github.com/Schw1/boorusphere (formerly boorusphere-ios), as it is no longer iOS-only. Update checks and the nhentai tag list use the new address; older versions keep working through GitHub's redirect.
* Changelog: the in-app changelog now lists the changes of each release, including those of 1.5.4-ios.18.
* Related posts: the post details show the parent post, other versions and child posts, and the pools the post is in (Danbooru, e621), each opening a search. Pools open in their reading order on Danbooru. Shown for Danbooru, e621, Gelbooru, Safebooru and Moebooru (yande.re, Konachan).
* App data out of sight (iOS): favorites, servers, settings and the other app data were stored in the folder the Files app shows (Files → On My iPhone → Boorusphere), where they could be deleted by accident and showed login data. They are now kept where only the app sees them; the first start of this version moves them over. Downloads and backups stay in the Files app.
* Fix: downloads with a % in the file name failed; names in other scripts (e.g. Japanese) became ____.jpg. Names are now kept readable, with the post id when nothing readable is left.
* Fix: very large originals (e.g. 10000 × 10000 px) with "Load original" could close the app. Pictures larger than 4096 px are now shown at 4096 px on their longest side.
* Restore: a server whose address in the backup differs from the one on this device loses its stored API token, so it is never sent to another address. Enter it again in the server settings.
* Local network: addresses like nas, *.fritz.box, *.internal and local IPv6 addresses count as local: no plain-HTTP warning for their token, and their icons are not looked up at DuckDuckGo.
* Settings dialogs (sort, language, rating, parser, download quality and filter) use the current Flutter radio buttons; under the hood the app was tidied up (no analyzer findings, more tests).
* iOS port (unofficial): unsigned IPA built with GitHub Actions; videos via media_kit (incl. WebM); downloads and backups in the Files app
* iOS: native Monbooru support (browse a Monbooru instance with an API token stored in the iOS Keychain)
* iOS: "Send to Monbooru" button (via monloader) for images and videos
* iOS: optional "Save to Photos" for downloads
* iOS: automatic backups (daily or weekly, keeps the newest backups)
* iOS: random order toggle in the search bar for every supported booru type
* iOS: server icons are loaded from the server itself, including icons linked from its start or login page (fixes Monbooru); local addresses are no longer sent to DuckDuckGo
* iOS: monloader settings (Send to Monbooru) can be included in backups
* iOS: two additional zoom steps with one or two columns less (bigger thumbnails, mainly for tablets)
* iOS: installed version is always shown in the drawer and About page
* iOS: new features follow the app language (English, German)
* Android APK of the fork (own app ID, signed releases, updater on this fork)
* Send several posts to Monbooru at once (long-press to select), with the result shown after sending
* Duplicate check against the Monbooru server before sending
* Read CBZ archives from Monbooru
* Video seek bar with times and 10-second jumps
* Backups with "Include login data" also carry the API tokens (to move to another device)
* nhentai.net can be added as a server (galleries with reader, sort button and `order:rank`, random order, language filter)
* Fix: nhentai galleries sent to Monbooru no longer get the app's search tokens as tags (e.g. `tag:_big_breasts`, `language:english`)
* nhentai tag suggestions while typing; reading progress for galleries and Monbooru archives
* Continue reading list; saved searches with a count of new posts; reader preloads the next pages; nhentai related galleries
* Monbooru send history with results and resend; backups include reading progress and saved searches
* Menu: pinned servers, the others in a collapsible list
* "For you" feed from favorites and Monbooru sends; translation notes over Danbooru/Moebooru images
* Fix: posts with more than 64 tags were rejected by monloader
* nhentai: tags typed like on Danbooru (`big_breasts`), converted to nhentai's search syntax; Continue reading: select entries to remove
* Fix: blocked tags no longer show up in tag suggestions; favorites and downloads are recognized after a post's score or tags changed
* Restoring a backup only replaces data once its file could be read; a broken entry is skipped instead of stopping the restore
* Faster: pages with many blocked tags, the first nhentai search, following monloader jobs; server icons are kept between app starts; cached images older than 7 days are removed at start
* Privacy: the Referer of API requests is only the server's address (no login data from the URL suffix); post links only open web addresses
* Sort button in the search bar for boorus that support it (e.g. Danbooru: rank, score, favorites, oldest), remembered per server
* iOS: warning before the sideloading signature expires; update notice with a link to the release
* iOS: fixed app icon and empty server list after restoring a backup
* Update dependencies
* perf: move calculating filtered posts to load time
* Add hint to add API key on 401

## 1.5.3

* Fix e621 search returning an error

## 1.5.2

* Fix videos not playing from Gelbooru

## 1.5.1

* Maybe fix download issue

## 1.5.0

* Update Flutter
* Add ability to add an api key before scanning server

## 1.4.10

* Add easy way to append api key to server URLs

## 1.4.9

* Add german translation - Thanks @LorenorZorro3000

## 1.4.8

* Fix download indicator

## 1.4.7

* Add post count to tag suggestions
* Support for autocomplete.php (Safebooru and others)

## 1.4.6

* Stream videos instead of waiting for the full download
* Hide pause overlay on initial video load

## 1.4.5

* Fix backstack exit got blocked by the double back-tap prompt
* Fix update app button did not work properly

## 1.4.4

* Fix unable to exit app with double back-tap

## 1.4.3

* Update th-th, ja-jp, and uwu translation (@rinme)
* Fix download failed on danbooru (@makisukurisu)
* Update Flutter to 3.22.2

## 1.4.2

* Add zh-TW translation (@xperiazu21)
* Add zh-Hans translation (@History-exe)
* Update UK translation (@CakesTwix)

## 1.4.1

* Fix BooruOnRails web post url scanning
* Fix downloading images that has special characters name
* Fix scanning issues on realbooru
* Improve scanning mechanism
* Initial support for Szurubooru
* Japanese and Thai translation update (by @rinme)
* Update flutter to 3.10.5

## 1.4.0

* Add warning popup when using menu > clear all on Downloads screen
* Fix built-in updater did not works (bug since 1.3.8)
* Fix search suggestion and history filtering method
* Fix some jank on homepage caused by unnecessary layout rebuilds
* Optimize search screen UI performance
* Show recent changelog after updating the app
* Update flutter to 3.10.4

## 1.3.9
* Fix video player keeps playing when navigating to the next screen
* Apply high-framerate workaround for crappy OS such as OxygenOS
* Cleanup previous routes when pressing Home on sidebar
* Fix some UI performance issue

## 1.3.8
* Update flutter to 3.10.1
* Add UwUgish (or UwUnglish? oh my lord...) language (by @rinme and @Tienisto)

## 1.3.7
* Fix search suggestion text is not properly decoded/unescaped
* Relax search suggestion fetching update
* Update Turkish translation (by @kyoyacchi)
* Update Ukrainian translation (by @CakesTwix)

## 1.3.6
* DownloadsPage: add option to filter downloads by status
* Several UI updates, fixes, and improvement
* Update Indonesian language

## 1.3.5
* Fix backup archive creation after 1.3.2 (caused by download quality selection)

## 1.3.4
* Add buffering indicator to the video player
* Add pull-to-refresh on home screen
* Fix backup archive creation after 1.3.0 (caused by rating selection)
* Fix restoring large backup archive
* Update flutter to 3.7.7

## 1.3.3
* Update Turkish translation (by @kyoyacchi)

## 1.3.2
* Add option to select default quality when downloading
* Add support for booru-on-rails
* Add support for parsing post score
* Fix wrong page number starting point causing some of content to be missing
* Improve image zoom scaling algorithm
* Improve search suggestion
* Improve thumbnails rendering and limit it's height on very long picture (such as manga)
* Improve server url scanner
* Update Japanese and Thai translation (by @rinme)
* Update Ukrainian translation (by @CakesTwix)

## 1.3.1
* Add support for "rating:sensitive" parse and selection
* Fix buggy back-stack on search screen and homepage's sidebar
* Fix rating selection query compatibility issue
* Fix some UI bug on favorites-page's content viewer
* Update Bahasa Indonesia

## 1.3.0
* Add rating selection to search screen
* Add settings to only blur content on timeline
* Fix favorites page bottom bar
* Fix restore data permission on Android 12
* Initial support for backstack navigation
* Remove safe-mode on settings page (replaced with rating selection)

## 1.2.9
* Fix loading danbooru image on unstable connection
* Update Flutter to 3.7.0

## 1.2.8
* Add Russian translation (by @wheremyfiji)
* Add Ukrainian translation (by @CakesTwix)
* Update Flutter engine to 3.3.10

## 1.2.7
* Add Filipino language (by @maisans-maid)
* Add Japanese language (by @rinme)
* Add Turkish language (by @kyoyacchi)
* Fix add-button did not replace typed word on search screen
* Fix Keyboard Incognito settings always keep getting reset
* Fix nomedia creation issues
* Fix video player late fullscreen exit
* Improve tag blocker mechanism
* Initial support for backup and restore app data
* Update Indonesia translations
* Update Thai translations (by @rinme and @altinat)

## 1.2.6
* Add Thai language (by @altinat)
* Improve and fix several issues on video player
* Fix download status and progress not showing properly
* Keep screen awake when opening post viewer

## 1.2.5
* Add support for Incognito Keyboard mode (Settings -> Safe Mode -> Incognito Keyboard)
* Fix scanner is being blocked on some site (such as e621)
* Fix video player crash while loading source

## 1.2.4
* Fix parser error when post(s) contains a tag ended with percent

## 1.2.3
* Add support for Shimmie2-powered boorus
* Fix tags encoding issues
* Fix searching tag that has been blocked resulting in endless loading
* Other small bugfix and improvement on server scanner and parser

## 1.2.2
* Add Indonesian language (Bahasa Indonesia)
* A lot code architectural changes for more maintainable codebase
* Settings: add option to switch language (currently only English and Indonesian)
* Fix crash issues when tyring to update app due to missing permission
* Small UI fixes and improvements

## 1.2.1
* Fix tag suggestion for E621
* Fix settings > server > show original content not saved properly
* Fix metadata parsing issues on konachan and yandere
* Fix broken Gelbooru (XML) parser
* Fix content not properly loaded on Moebooru-based websites


## 1.2.0
* Add support for parsing E621
* Add settings to show original content on post preview
* Update flutter engine to 3.3.7 (actual fix for downloader crashing issues on Android 13)

## 1.1.9
* Fix favorite button color on day mode UI
* Fix video post did not recognized as video on rule34
* Preload previous and next post (only applied to photo post, not video)

## 1.1.8
* Fix flutter engine crashing when downloading files on Android 13

## 1.1.7
* Remove problematic Android 13 notification workaround (for some unknown reason it leads to app crashing on production build)

## 1.1.6
* Add option to disable UI Blur (might helps on low-end devices)
* Add support for Favorite posts
* Add workaround for downloader notification issues on Android 13
* Fix app update version checker
* Fix several UI issues
* Handle API origin redirection when scanning server
* Improve tag suggestion result

## 1.1.5
* Fixup load more button keep trying to load page endlessly

## 1.1.4
* Add support for custom server API address
* Add support for in-app-update
* Fix load-more did not work occasionally especially when post limit is at below 40
* Fix server data editing issues
* Fix several UI inconsistency
* Parse categorized tags for server that supports it (like danbooru)

## 1.1.3
* Revamp several UI elements
* Fix app cannot be closed after using "search tag" or "add tag to current search"
* Fix search history did not sorted properly
* Fix placeholder image did not get de-blurred after clicking show button
* Fix video player state inconsistency issues
* Improve double-back to close consistency

## 1.1.2
* Add option to clear image cache at settings
* Add option to hide downloaded media from gallery at settings
* Add option to set posts limit per load at settings
* Add changelogs viewer at about page
* Auto-load-more content on post viewer
* Downloads: Add option to redownload media when the file is missing
* Fix content loading issues 3dbooru (make sure to clear cache at settings after updating)
* Fix duplicated content issues while parsing api result
* Fix fullscreen restoration issues on Android 9 and below
* Improve search suggestion handling
* Various UI fixes and improvement

## 1.1.1
* Add download dialog and allow for downloading sample image (if exists)
* Add option to group downloaded files by server on Downloads page
* Add Settings option to blur content that rated as explicit
* Add support for Safebooru tag suggestion
  (you may need to reset server at Server -> "Reset to default" to update it)
* Add support for scanning old Danbooru v1.13.0 API (for example: 3dbooru)
* Add support for various booru post details (rating, sample image, resolution, art source)
* Add support to display sample image (lower version of original image) if exist
* Fix pause button can't be used while loading video
* Improve API parser stability
* Improve server scanning methods
* Several UI fixes and improvement
* Show preview image on Downloads page

## 1.1.0
* Add support for Android 13 themed icon
* Add option to edit existing server data
* Allow any server except last to be removed
* Add download progress indicator on Downloads Page
* Add About Page
* App icon update
* Fix all history did not show up on blank input
* Fix downloaded content did not appears on android gallery
* Fix duplicated tags when using append button on search suggestion
* Fix filename display issues on Downloads Page
* Fix retry button did not retry the current page

## 1.0.9
* New feature: Download content directly from the app!
* New UI: Material Design 3 with wallpaper-based color theme for Android 12
* Add more option to manipulate search tags on the floating action button
* Fix parsing Gelbooru API result
* Fix crashing when a server is removed
* Fix video player cannot be muted early
* Fix various UI-related issues
* Improve API transactions stability

## 1.0.8
* Fix clicking URLs did not open external browser
* Fix some minor issues on suggestion, favicon, and custom server scanning.

## 1.0.7
* New feature: Custom booru server
* UI Layout and theming improvement
* Fix deprecated code and update dependencies

## 1.0.6
* Add double back trigger to close app
* Improve search suggestion handling
* Improve video player implementation
* Update several deprecated code and dependencies
* and many other improvement under the hood

## 1.0.5
* Add copy-to-clipboard button to links on the post info page
* Add clear-all button for the search history
* Fix blocked tag list cannot be scrolled
* Fix safe mode for Danbooru
* Muting video volume is now persistent
* New pitch black theme option for the dark mode
* Now you can search the tag directly when selecting the list of tags on the post info page
* Several minor fix and enhancements for the UIs
* Update several deprecated code and dependencies

## 1.0.4
* Add a feature for blocking a particular tags from search result and history
* Several UI Improvement on Search bar (tag suggestion and history) and sidebar
* Now History entries can be removed by swipe it left
* Search suggestion and history entries on-click behaviour are changed, from adding to the search bar to directly search the particular entry.
* However, + button is added because it's really handy for searching multiple tags like before.
* Sidebar now shows the server's web icon instead of basic globe icon

## 1.0.3
* Properly sort search history from latest entry down to the oldest entry
* Fix similar search query are being saved to history (the already saved one are still exists, we have to manually clear it)
* Improve thumbnail quality especially on 2x and 3x grid
* Migrate Tags UI from flutter_tags to simple TextButton
* Update app dependencies

## 1.0.2
* Auto-scroll to the last opened post when go back to home
* Fix Search bar color did not updated when changing theme
* Implement simple update checker based on pubspec.yaml
* Improve Search suggestion behavior
* Make tags safe from being covered by floating action button
* Migrate video player from video_player package to better_player
* Theme switcher can also be persist and has an option to respect system theme
* Beautify drawer menu
* Show displayed source info on the Post Detail (for video post that has zip source)

## 1.0.1
* New Feature: Tag Search History
* Breaking changes: Migrate the settings storage from SharedPreferences to Hivedb.
  any changes on previous version not be preserved (selected server, grid number, safe mode).
* Improved Post tags UI

## 1.0.0
* Initial release
