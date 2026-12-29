# Decisions

Checked on 24 and 25 December 2026, on a Mac with Xcode 27.3. The plan in [PROMPT.md](../PROMPT.md) holds, with two changes.

## What we take

- **Engine: iikb's `KeyboardCore`** (MIT, commit `36c225d`), whole, in `Vendor/iikb`: finding the key, learning taps, correcting, undo, and
  the ledger that keeps our copy of the text right. It has no UIKit and no networking. Our changes to it are listed in
  [Vendor/iikb/CHANGES.md](../Vendor/iikb/CHANGES.md). Parts we don't use (dictation, swipe, snippets) stay, so new versions can be compared.
- **Emoji list** from iikb (MIT, Unicode License).
- **Romanian from Hex** (MIT, `cf8a0e9`): which letters each key holds, and the idea of two languages scored side by side.
- **From Lyklaborð** (MIT, `24a6b65`): no code. Its order of finding, ranking and acting, and its way of measuring each apart.

## What we write

Keys, layouts, touches, light, emoji panel, app, both word lists, Romanian accents, and the way the two languages are weighed.

## What changed from the plan

1. **iikb's next-word network stays out.** Part of what it was trained on is Reddit text that, in iikb's own words, "states no license".
   We make our own word pairs from data with a clear license.
2. **Its learning has a bug, fixed in our copy.** After "wrold" was corrected to "world", it learned that "r" is tapped where "o" is. The next
   exact "test" became "year". Swapped letters now teach nothing wrong, and a test holds it.

## What was measured

| | Result | Where |
|---|---|---|
| iikb's own tests | 691 of 691 pass | Mac |
| Its example keyboard, in a real extension: work per letter | half under 0.3 ms, 95 % under 0.6 ms, slowest 20 ms (48 letters) | simulator |
| Memory while typing, its network included | 33 MB | simulator |
| Real words changed when typed exactly, with / without its network | 1 / 3 of 2,714 | Mac, simulated taps |

The simulator says nothing certain about speed or memory on a phone. Both are measured again there.

## How ours is built

- `Packages/KeyboardModel`: layouts, touches and light as plain Swift, tested on the Mac. `Packages/KeyboardViews`: UIKit and Metal.
  `App` and `Keyboard` are thin.
- **One view takes every touch** and finds the key itself, so gaps belong to the nearest key.
- **The keys are still pictures, and the light is drawn over them with Metal**, for every dot of the screen and every frame, on a thread of its
  own. Any effect is one function: key and time in, color out. Typing only says which key was pressed.
- **The first light was one small picture under the keys**, a few dots per key, moved by the system. On the phone it looked blurry and moved in
  steps, next to a keyboard that draws every frame. So Metal, which we had left out for its memory: at most 12 MB here.
- **No background of our own.** iOS lays its gray panel around every keyboard and cuts off all that we draw outside our view (tested with a red
  layer). A dark box in it looked like a box in a box. Now the keys lie on iOS's gray itself, dark or light.
- **No empty strip above the keys** until there are suggestions to show in it.
- Sizes come from the width and height class the keyboard is given, never from the device's name.
- **Three materials**: solid keys, clear edges, and see-through. Each is a few numbers in `Look`, never another way of drawing. In every theme, color
  and material, letters keep a contrast of 4.5 to 1 and the signs on colored keys 3 to 1. A test holds both. See-through keys get a ground of
  their own when the keyboard is set darker or lighter than the phone.
- **Keys as far apart as Apple's**, measured beside it, with a wider margin beside them. Two sliders in each look, for the margin and for the gaps, start at
  nearly none. The usual margin, tried on the phone, is the middle of its slider. They change how large a key looks. The rows never move, and a
  tap beside a key still counts for it.
- **The app's preview is the keyboard at its real size, made smaller.** Laid out as narrow as the app's page, keys and margins looked wrong.
- **Two themes**, black and white, and the colored keys of the NuPhy Halo65 V2 IO as a choice. Both became [looks](#looks), and a key's color is now
  chosen key by key.

## Step 1, measured

| | Result | Where |
|---|---|---|
| 10,000 touches on letters, signs, space and return, with gaps, overlapping fingers, rolling up to 12 points and folding, four times | none lost, doubled or out of order. Two things are taken back on purpose when the phone folds or iOS takes the touch: return, since in a chat it would send, and a key of the bottom row that rolled more than 8 points up, since that is the swipe home | Mac, simulated |
| 3,000 words with capitals by a held shift, lifted in any order, with automatic capitals on and off | every capital right | Mac, simulated |
| 20,000 random presses on any key at any moment, six times | no crash, no key left down after the last finger | Mac, simulated |
| 30 taps in the gaps between keys, in the real extension, on the clear background | 30 letters | simulator |
| Changing to the numbers and back | under 1.5 ms, about 30 ms the first time | simulator |
| Emoji opening | 175 to 196 ms the first time in a process, then 29 to 62 ms | simulator |

With the light drawn by Metal (the first light in brackets):

| | Result | Where |
|---|---|---|
| Work per touch, 100 letters at eight a second, three widths | half under 0.4 ms, 95 % under 0.7 ms (0.9 and 2.6). With the Mac busy, 95 % under 0.7 to 3.2 ms | simulator |
| The same in the real extension, 120 letters | half under 0.26 ms, 95 % under 0.48 ms. The first touch after a pause 12 to 90 ms, in iOS | simulator |
| Main thread frames late, the same letters | 0 of 2,318, with the Mac busy up to 5 of 777 | simulator |
| The colors of one moment, all keys | under 0.01 ms | Mac |
| Drawing one picture, without the graphics chip's part | half under 0.5 ms, 95 % under 0.8 ms | simulator |
| Memory in the real extension | 26 MB at first, 37 MB after typing, the same after coming up five times (3 MB more each time before) | simulator |
| Contrast of a letter while it is lit, measured in the drawn picture | 4.5 to 1 or more | simulator |

This simulator shows only about 40 Metal pictures a second, also empty ones, so it says nothing about how even the light moves.

On the phone (25 December 2026, seen and heard, not measured): the light moves as smoothly as in the keyboard we compare with, a change in the
app reaches the keyboard, the keys click, and what lies behind the keyboard is evenly blurred. Not known yet: the memory with the light's three
pictures, which the simulator may not count (12 MB at most).

Seen once, not again in 15 pictures of the same steps: what lies behind the keyboard was sharp under our keys and blurred around them.

**Found by the review of this step**, each now held by a test: return came after letters typed later; the last capital was lost when shift
lifted first; a thumb that rolled 9 points lost its letter when the touch was cut short; a slow press typed an accent or no space; "--" was
changed in web addresses; changing to the numbers took 33 ms; and scrolling through the emoji took the keyboard to 102 MB.

**Known**: when the extension is killed by force and the app is opened again at once, iOS sometimes stops the new one in its own code
(`ExtensionFoundation`, `___nsx_pingHost`), and the next opening works. 13 of 32 times after a kill, never in 19 openings without one, and
again when the app was closed while the keyboard was still starting on a busy Mac. No code of
ours is on the stack. To watch on the phone, where iOS itself kills keyboards that use too much memory.

**Killed by iOS while somebody typed.** After typing in several apps the keyboard had grown from 45 to 119 MB (phone), had 32,985 low memory
warnings, and Apple's took its place. iOS keeps one keyboard for each app in the same process, and each kept its pictures and its light. Now
only the one that is seen does, the others draw themselves again when they come back (26 ms on the Mac, measured in the simulator). Going back and forth
between two apps stays at 34 MB there; the phone has to show it too.

**And again**, with 24,968 warnings: 16 to 149 MB over 22 openings on the phone, 59 of them for graphics, ended two seconds after it came up. The
simulator stays at 39 to 42 MB whatever is done there, so the cause isn't proven. Closed off since: nobody emptied the pool of the light's thread, two pieces
of memory were made anew for each of 120 pictures a second, each warning was answered in full, and a keyboard that iOS didn't say had gone kept its
pictures. The light also made something new to draw on after each pause of three seconds, and what iOS keeps of those is only seen on a phone: now it is thirty.
Near the limit the light goes first, as nothing else gives back as much at once. And the health page now says what the memory was used for, at each
opening and when it ran short. Pictures only the graphics chip sees are in no list of iOS's: they show as "Not listed".

**Memory that grew without anybody counting it (28 December 2026).** On the phone a keyboard went from 17 to 65 MB over 9 openings, and to between 34 and
82 MB in other builds, while the health page said that there was one keyboard. iOS never ended it (199 openings), but it took a third of what is
allowed. The simulator shows it only when the phone is folded: iOS makes a keyboard, never shows it, and keeps it. Ours drew all pictures as soon as it was laid
out, and wasn't counted before it was shown. Now nothing is drawn and no light is made before it comes, and all are counted. Pictures left while no
keyboard is on the screen, after folding and unfolding three times: 24 MB before, 1.4 MB now; all of the process 48 and 26 MB, though the old one had been
in use for longer (simulator). The phone has to show that this was all of it.
A keyboard that iOS shows without saying so would stay blank now, so one that is in a window for 0.2 s draws itself. But those kept ready are in a window too:
unfolding while Safari hides the keyboard made one draw, and it counted as seen for good. Now it doesn't count, and gives its pictures back to the next one that
comes. Folding and unfolding three times: 26 to 30 MB for all of the process, and only one keyboard has pictures (simulator).
Whoever uses such a keyboard makes it open first, as if iOS had said so. Without that the field was never read, and an email or web field would have counted as an
ordinary one, with everything typed there learned. A finger on a blank keyboard, or on keys that become others for this field, only wakes it. Nobody has seen iOS
do this yet, so keyboard health counts it ("Opened unannounced").

**Apple's keyboard instead of ours, with every count at 0.** Found in the simulator:

- **An install does it.** An app that is still open when a new build is installed looks for the old copy of the keyboard ("no such plugin", in its own log) and
  shows Apple's. 3 times in 4 installs with Safari left open, never when Safari was started anew. The next time the field is tapped ours is there. No code of
  ours runs, so nothing is counted and nothing can be done. Whoever installs several builds a day sees it often. Seen on the phone too, a minute after an install in
  an app that was open: ours came back at the next tap.
- When the keyboard's process ends while it starts, Apple's comes too. The note about a start was written a moment later, so an end in between left nothing. Now
  an empty file is there before any other code of ours, and the health page tells apart a start that iOS ended before our code and one that ended in it.
- When the keyboard freezes while it opens, for 8 or for 25 seconds, the panel stays empty and then ours comes. The health page notes freezes now.
- **Each build's health is kept.** A new build began from nothing, so that two are never mixed, and threw the numbers of the last away: with an install a day nothing
  rare was ever counted. Now those are put aside, the last 30 builds, and the page has them one by one and together. It can share them all as one file, numbers and times
  only, which `Tools/read-health` reads.

**The clipboard is asked beside the keys.** Others report that iOS takes 5 to 15 seconds to say whether it changed, after a copy on a Mac nearby. Ours asked on
the main thread, at each opening and every second. Not seen here, but no key would have worked meanwhile. As an answer can now come late, what counts is every
field since the question: was one of them private, the copy is never read. That
a private field is open is written down at once, as iOS may end us there.

## Step 2: words

- **One list of words for both languages, and one of pairs for each** (`Tools/words`). Counted in 735 million words of Romanian web pages
  and an English sample, with clear licenses. Which Romanian words are spelled right comes from Android's list, since slips like "dupa" are
  among the two thousand most common words. 33 MB in the app, read where they lie, so they cost nearly no memory.
- **Every correction is a sum of three things**: how well the taps fit a word, how likely it is after the words before it, and what this person
  does. A word that exists is only replaced when the taps fit another about as well. An unknown one may only be bent so far.
- **Accents are weighed the same way.** How often this person leaves them out is learned. "as" waits for "vrea" before it becomes "aș".
- **Casual text is counted apart.** With the pages alone, "vb" became "BVB" and "thx" became "the". The first idea was a list of such words. The
  better one: also count sentences written as messages are, and take in what is far more common than slips explain ("vb" 337 times more).
- **Learned from use**: words, what follows what, how much of each language, whether accents are typed, where the thumbs land, corrections that
  were taken back, and words written anew. Undoing and rewriting later teach the same.
- **Nobody waits for the ranking.** It runs beside the keys after each letter, so the space bar finds it done.
- **Haptics need Full Access**, as iOS only plays them for keyboards that have it. So does seeing what was learned in the app. All else works without.
- **iOS opening its own keyboard was our process ending while it started.** Two causes found and removed: a closure of iOS's that ran on another
  thread, and a view asked for something after it was gone. The app's health screen counts openings that do not finish.

### Measured on sentences never tuned on

On the Mac, 25 December 2026, 4,000 sentences of each kind, about 30,000 words. Thumbs that land to one side are **simulated**; the last two
rows are real taps of other people, moved onto our keys. "Learning" is after typing for a while: the keyboard learns as it goes.

| Words right | Ours | Nearest key + Apple's spell checker | Goal |
|---|---|---|---|
| English, crooked thumbs | 97.5 % | 82.8 % | 97 % |
| Romanian, the same thumbs, accents held | 97.9 % | 82.8 % | within a point of English |
| Romanian, the same thumbs, no accents typed | 96.3 % | | |
| Mixed, the same thumbs | 96.5 % | | |
| Romanian typed exactly, without accents | 98.9 % | 82.6 % | 98.5 % |
| Google's 16 people | 96.2 % | 80.1 % | 95 % |
| Vertanen and Kristensson's | 96.0 % | 88.2 % | 95 % |

| Right words broken, in 1,000 | Ours | Apple | Goal |
|---|---|---|---|
| English | 0.7 | 6.2 | 1 |
| Romanian, accents held | **1.6** | 2.6 | 1 |
| Mixed | **1.4** | | 1 |
| Romanian, no accents typed: a word that is also one without them gets some | 4.7 | 2.9 | |

- **The goal of 1 is missed in Romanian as it is counted**, but the sentences have slips of their own. On the tuning half, 35 of the 58 broken
  words were slips that the keyboard put right ("Iti promit, ca", "trebuie sa muncească"). Without them it is 0.85 in 1,000 there. Proposal:
  keep the goal, and count on sentences somebody has corrected.
- **Without accents typed, 4.7 in 1,000 get one too many** ("turca" for "turcă" and the like). The word before does not decide these. It is what
  the small model of step 4 would have to win.
- In casual sentences (37,000 Romanian words, 40,000 English ones) 3.8 and 1.6 in 1,000 words become another word. Nobody marked what is right in
  them. In the tuning half, fewer than 10 of 50 such changes were wrong; the others put slips right.
- Suggestions save 45 % of the letters in English and 46 % in Romanian, if every one is taken as soon as it is right.
- 61 of 26,000 Romanian sentences were left out for missing accents, a handful of them wrongly.

| | Result | Where |
|---|---|---|
| Work per touch while typing, with words | half under 0.5 ms, 95 % under 1.9 ms, slowest 3.5 ms | simulator |
| Main thread frames late, the same letters | 0 of 775 | simulator |
| Memory in the real extension, words loaded, after typing | 29 MB | simulator |
| Saving 18,000 learned words / a full log, not on the main thread | about 150 / 60 ms | Mac |

On the phone: not measured yet.

**Measured again on 26 December 2026**, before and after the edges of delete, the space after a sign, and more care with names. The report half, sentences
typed with other people's real taps, moved onto our keys (**simulated** typing):

| | Words | Right before | Right after | Broken before | Broken after |
|---|---|---|---|---|---|
| English | 7,649 | 92.1 % | 92.7 % | 5.4 | 2.2 |
| Romanian | 6,852 | 89.6 % | 90.1 % | 13.5 | 10.6 |
| Mixed | 7,727 | 90.4 % | 90.8 % | 10.3 | 8.5 |
| English, with the sentence model | 4,557 | 94.1 % | 94.7 % | 6.1 | 3.1 |
| Romanian, with it | 4,138 | 90.8 % | 91.3 % | 15.8 | 12.0 |
| Mixed, with it | 4,627 | 91.3 % | 91.6 % | 13.1 | 10.1 |

- "Broken" is in 1,000 words, and counts what stood right on the screen and did not stay: a wrong correction, or a delete nobody meant. Nearly all of the gain
  is the latter. In Romanian it also counts words that got accents they should not have. English typed exactly stays at 0.8.
- **A capital inside a sentence needs 5 instead of 3** to become another word ("Layla" had become "Kayla"). 8 broke fewer still, but put fewer slips right.
- **The bench had a fault that made margins look better than they are.** One stray tap opened the clipboard, and the simulated typist wrote its next 97
  sentences into it, which moved Romanian by 4 points. The typist closes what it opens now.
- What is still broken in English: endings of known words ("shakings"), names, and a Romanian word that fits an English slip ("crate", "crește").
  The last is rare: with the sentence model 8 of 333 wrong words in Romanian text were English, 12 of 268 the other way round (4,800 and 5,300 words, tuning
  half, taps simulated from real people's misses). Looking again when the next word shows the language could gain 2 in 1,000 at most, so it wasn't built.

**Measured on 27 December 2026**: an accent needs less, and a delete can have been an "m". The report half, with the sentence model, sentences typed
with other people's real taps (**simulated** typing). First as it was, then with the accents, then with both. Broken is in 1,000:

| | Words | Right before | Accents | Both | Broken before | Accents | Both |
|---|---|---|---|---|---|---|---|
| Romanian | 5,500 | 91.22 % | 91.42 % | 91.42 % | 12.6 | 11.2 | 11.2 |
| English | 6,100 | 94.25 % | 94.25 % | 94.30 % | 3.4 | 3.4 | 3.4 |
| Mixed | 6,179 | 91.44 % | 91.45 % | 91.52 % | 10.5 | 10.5 | 10.5 |
| Romanian, with mistakes that are deleted | 5,500 | 88.24 % | 88.42 % | 88.45 % | 8.6 | 7.5 | 7.5 |
| English, with mistakes that are deleted | 6,100 | 91.80 % | 91.80 % | 91.80 % | 3.4 | 3.4 | 3.4 |

- First the kinds were counted, on the tuning half. In Romanian the largest one of our own was a wrong accent ("mașină" for "mașina"). In both languages about a
  quarter of the broken words came from an "m" that landed on delete. Endings ("shakings") and "crate" for "crește" are rare.
- **An accent needs a margin of 1 instead of 3** from the sentence model. The taps say nothing about an accent that wasn't typed, so there is less to
  overrule. On the tuning half 0.5 and 0 were no better. Typed exactly but without accents, 98.73 % of 5,500 words became 98.89 % (report half).
- **A delete that was an "m" is seen when the word is finished**: "a mistake" had become "aistake", which no key can tell while the finger lands. The word is
  read again with the letter in it and what was deleted back, and wins only when that is likelier than a delete that was meant. It gains little: beyond the table, on the
  tuning half in English (9,164 words) 95.07 % became 95.21 %, and broken 3.1 became 2.4.
- **What it must not do is undo a delete that was meant.** The last two rows delete a wrong letter or an early space, one letter in 25, and don't join words. For that,
  306 pairs were joined by deleting the space, about one in seven of them near "m": none got a letter. Nor does a word with a capital inside ("myName"), and one tap
  above the keys takes it back.

**A word can be removed from the suggestions**, on request: hold it, and the bar asks. It is neither offered nor put in again, but whoever types it
keeps it. The app lists these words under Learned, and deleting one there brings it back. So does typing it and tapping it in quotes, which also works
without Full Access. Not in private fields and on web pages, since nothing is kept from them.
The question takes no answer for half a second: the next tap may still be meant for a word.

**Found by the reviews of this step**, each now held by a test: codes from number pads were learned; a full field that refuses letters lost
the word before them; delete after sending a message could send it again; what the app deleted came back from the keyboard's own folder; a tap a
little above the top row picked a suggestion; changing one's mind taught that a right correction was wrong; every new word took 6 ms once 20,000
were learned.

### The sentence model, and why its first numbers were wrong

A small network (mmBERT-small, 67 MB, trained further for this) reads the sentence once the next word is finished and may choose again among the
engine's own readings of the word before. The first one was measured at 1 to 2 points more words right. On the phone it changed next to nothing,
and it turned "don't" into "dont".

Both faults were in our simulated typing, so no measurement could show them:

- Every sentence was typed into an **empty field**. After another sentence, the model looked at the wrong place in the text.
- Every **apostrophe was typed**. So the model learned that somebody who types "dont" means it. In sentences with contractions typed as people
  type them, it made English worse: 83.8 % of words right, 87.9 % without it.

Now the bench types after another sentence, and has suites with apostrophes and hyphens left out. The model leaves alone what got an apostrophe or
a hyphen, and was trained further on sentences typed without apostrophes and hyphens. Keyboard health counts what it changes on the phone and how often that is
taken back, which is the measurement that counts.

With the last step of the training, on the reporting half, simulated typing with real people's taps, after another sentence:

| Words right | Without the model | With it | Words |
|---|---|---|---|
| Romanian | 89.6 % | 91.3 % | 6,852 |
| Romanian, casual | 90.5 % | 92.2 % | 9,447 |
| English | 92.2 % | 93.9 % | 7,649 |
| Mixed | 90.5 % | 91.4 % | 7,727 |
| Romanian sentences with hyphens, typed without them | 82.0 % | 85.2 % | 1,006 |
| English sentences with contractions, typed without apostrophes | 87.2 % | 89.5 % | 1,959 |
| Mixed, the same | 83.6 % | 85.6 % | 1,593 |

| Right words broken, in 1,000 | Without | With it | Words |
|---|---|---|---|
| Romanian, accents held | 4.4 | 4.7 | 6,852 |
| English | 0.8 | **1.7** | 7,649 |

- **The model costs right words in English**, more than the goal of 1 in 1,000: 13 instead of 6 here, 36 instead of 31 of 24,396 on the tuning half.
  There, six were real words typed exactly and changed to others ("snare" to "share"). Asking for more certainty the better the taps fit
  prevented three of the six and cost 17 useful corrections in 10,500 words, so it stayed as it is. One delete takes each back.

- **It reads ahead**, beside the ranking after each letter, so that the space finds its answer: at eight letters a second a space waited 0.07 ms
  for it (simulator), where the work itself takes about 11 ms (Mac).
- **Hyphens left out come back**: "nam vazut" is "n-am văzut", "intrun" is "într-un", "oamenii sau adunat" is "oamenii s-au adunat". Before, "nam" became
  "am", which says the opposite. In sentences with such words, never tuned on, simulated typing with real people's taps: Romanian 74.5 % to 83.3 % of
  words right (1,185 words), mixed 81.7 % to 83.4 %. It costs 3 more changed words in 5,500 typed right (3.6 to 4.2 in 1,000), and none in
  English.
  Where the pairs of words can't tell, the sentence model does since it was trained on such sentences: "copiii sau dus" is "copiii s-au dus", "cafea
  sau dus" is "cafea sau duș". On the tuning half, exactly typed sentences without their hyphens went from 95.2 % to 96.3 % right (1,531 words). The
  step before, without that training done, gained nothing by it.
- **The model comes only with the installs**, decided by the user: it is neither in this repository nor a download. `Tools/model` builds one, and
  without it the keyboard corrects as before.
- **A button takes back a correction** also after more was typed, one at a time, the last first.

### Learning from what is changed by hand

- **A word fixed by hand twice is fixed from then on.** Going back over two later words and writing it again was noted, but often without effect:
  the surer the keyboard is of the taps, the less a slip looks like one, and a word far from the keys that were hit was not reached however often
  it was taught ("acaswe" after three times). Now the second time makes it a rule of its own. Once is not enough, as it may have been meant. Taking
  it back, or leaving it as typed, counts against it, and a word that is one is never replaced this way.
- **A word of ours that is gone back into and changed teaches at once**, also when another is picked from the bar. That case had taught nothing: a
  real word replaced by another counted as a change of mind, and what we write is nearly always a real word. The bar now offers there what was
  typed, and the next best reading of its taps.
- **Somebody's own words, after a simulated week** (`Tools/bench habits`: 500 words a day, 30 abbreviations said once a day, taps on the middle of
  the keys): 30 of 30 are left alone (29 before), 22 are offered from their first letters (12), 40 of 87 slips of them are fixed (37). Those that
  stay are mostly of two letters, where nearly every other pair is a word too. The sentences are from the tuning half. Of 6,455 other words
  typed without accents, 74 came out wrong before the week and 80 after it, the same 80 without the rule that finds one's own words sooner.
- A full word never becomes an abbreviation: that would replace a correct word.
- **Delete after a correction only deletes.** It used to bring back what was typed. The first correction log from real use showed what it is mostly for:
  of 67 corrections taken back, about 38 were right, 11 were wrong, and in the others neither word was meant. And what came back stayed learned when
  somebody went back three or four words, so the slip was never corrected again. Now delete takes the space, and what was typed is the first word above
  the keys: picking it is a refusal, deleting is none. "Taken back" in the log and in the keyboard's health is lower from here on without anything being
  better.
- **Without suggestions delete still brings it back**, as there is no other way then, and it is learned when somebody goes on writing after it. (Not as the
  last word of a message: that one is only counted, and known after two.) A first
  version learned at once and took it back when all of it was deleted. That left something behind in five cases, so nothing is learned before it is clear.
- **An "m" that lands on delete right after a correction** used to be saved by that: the space stayed. Now it takes the space, so the check for such an "m"
  works there too, with the taps of the word as it was typed. "vreau sa", delete, "erg" is "vreau să merg", and "teh", delete, "n" is still "then".
  `Tools/bench strays report`, simulated, 1,204 words on the half not used for tuning: 57 % of them right, and 14 % where delete brings the typed word
  back. None of 221 pairs that were joined on purpose got a letter, about one in seven of them deleted near "m". It is rare: with real people's taps 17,377
  words came out as before, but for four in Romanian (90.18 to 90.13 % right).
- **What was learned by mistake before goes once**, when the saved words are read: kept, never counted in any text, and with nothing but refusals.

### Emoji

- **The keys search, and none of them moves**: the bar above them holds what was written and what was found. A sheet that grows for it would push
  the keys away from the thumbs.
- **One list for both languages**, without accents, from CLDR: 1,914 emoji. Half of the letters typed in a search are answered in under 0.9 ms,
  the slowest in 1.8 ms (Mac). The letter shows first, in 0.5 ms (the first one 4.6), and what it found is drawn after it, in up to 31 ms while the
  font is new, then under 2 (simulator). Before, a letter waited for the drawing: 51 ms for the first.
- **Stickers are Apple's to put in.** Only a text field takes one (`UITextInput.insertAdaptiveImageGlyph`), a keyboard's proxy does not, and StickerKit
  gives nothing to read the user's from. So a button beside the search goes to Apple's emoji where that comes right after ours in the user's list, and else
  opens the list: no keyboard can be chosen by name. In the simulator its ABC came back to ours, or went to Apple's English when that was on too.
- **A page in the app shows how to get to them with one tap**, since on the phone the list felt clunky and the way hidden. It shows the phone's own list of
  keyboards, which any app can read (`AppleKeyboards`), and Emoji moving to its place in it. No address opens that page of the iPhone's Settings, so it says the
  way. A new keyboard lands at the end: with Firefly last, adding Emoji is all there is to do. The button in the keyboard stays where Emoji is missing, and says so.

### The look, meanwhile

- **Two rings**: "Ripple", slower now, and "Ring", a narrow band whose colors run through each key and which fades out as it goes.
- **A pressed key sinks by three quarters of a point**, not by a share of its size: light came through around the space bar when it was held.
- **A few letters of one's own on the space bar**, which the light passes under.
- **The light ends at the plate**, at once, with round corners where it meets the edge. It once shone into the suggestions.
- **Two pictures of the light at a time, not three**, 4 MB less: on the phone 16 of 63,487 came late with two, 10 of 35,471 with three, at 120 a
  second.
- **One knock for each press.** Two, a few hundredths of a second apart, are what a real switch does, and feel like two haptics on glass. Tactile is
  round, clicky as sharp as the phone can.

## Step 3: taps

- **The borders between the keys go to where somebody taps**, apart for each way the phone is held. The keys drawn never move, and the middle of a
  key always types that key. This is iikb's and was in use all along. Now it is measured by itself: the same sentences typed twice, with and without
  learning the borders. Words are learned both times. Simulated thumbs type the tuning half.

| Words right | Without | With | Taps |
|---|---|---|---|
| Google's people, their first 100 words (627 words, 6 people) | 91.1 % | 96.0 % | real, in their order |
| the same people, words 100 to 500 (1,941) | 90.5 % | 94.8 % | real |
| Vertanen and Kristensson's (36 people) | 96.6 % | 96.6 % | real |
| Thumbs that miss each key in a way of its own, their second thousand words | 89.5 % | 90.8 % | simulated, 8 people |
| Thumbs that land to one side, the same | 96.3 % | 97.6 % | simulated |
| Thumbs that land in the middle, the same (in the first thousand 98.0 % and 97.9 %) | 98.2 % | 98.6 % | simulated |

- With their own borders, Google's people hit the right key with 97.9 % of their taps. Without learning it is 96.2 %, and by the drawn keys 92.9 %.
- **The goal was changed**, agreed with the user: more words right with learning than without, on real people's taps. The plan wanted clearly more
  in the second thousand than in the first, but most is learned within the first hundred words, so the two hardly differ. Met on Google's taps,
  no difference on Vertanen and Kristensson's.
- **A new grip costs about 50 words.** After 3,000 words in one grip (a longer run: `Tools/bench taps` now changes it after 1,000 and stops at 1,500), its mirror image had 90.6 % right in its first 20 words, against 98.0 %
  without learning (simulated, 149 words). By word 50 both were equal, after 100 the learned borders were ahead.
- **Now a few taps anywhere move all letters** (`Shift`): how far the last 14 or so landed from where each key's taps usually do, for as long as that predicts
  better than the keys' own memories, and at most a third of a key. Words right in the first 20 after a change of grip, report half, simulated thumbs of 40
  people, 810 words in each row:

  | The change | Before | With it |
  |---|---|---|
  | the whole hand moves | 86.2 % | 90.5 % |
  | each key is missed on its other side | 91.2 % | 93.5 % |
  | the same, and all taps land 0.15 of a key higher | 90.0 % | 93.0 % |
  | m, b and o are missed on their other side, and all taps land 0.15 higher | 89.5 % | 88.5 % |

  The first is what the shift was made for, so it gains the most. The last is 8 words fewer, too few to tell from chance. After 100 words the first is still 0.4
  ahead and the others are equal. Real people's taps, who keep one grip, show no difference beyond chance, report half, before and with it: Google's people 96.3 and
  95.8 % of their first 1,032 words, then 96.2 and 96.3 % of 3,248; Vertanen and Kristensson's 96.3 and 96.2 % of 2,640. Ordinary sentences: Romanian 90.51 and
  90.54 %, English 93.15 and 93.17 %, mixed 91.15 and 91.19 %, correct words broken 10.05 and 10.23, 2.08 and 2.19, 6.88 and 7.00 in 1,000. The time for a letter stayed at
  0.09 ms on the Mac. This was the folded keyboard.
  `GRIPS=40 Tools/bench taps report moved mirrored "own way" crooked` measures it, with `TUNE=shift=0` before it for without.
- **Delete always deletes, and the edge of shift is the letter beside it, when that is what comes next.** For two days the edge of delete was weighed too, since an
  "m" that landed a little too far right took the space before it away. Then somebody got an "m" from delete, again and again. Without that rule words come out as well as
  with it (500 sentences each, simulated, with it and as it is now: tuning half Romanian 91.36 and 91.33 %, English 92.49 and 92.54 %, mixed 92.28 % both; report half
  88.41 % both, 92.54 and 92.49 %, 89.98 % both), so it is gone. The other way round, the letter's border on that side, never its middle, counts as delete while one deletes,
  and after a tap that may have been meant for delete: as much as it was likely to, from where it landed and how likely the letter was there. Of 1,000 simulated taps meant for delete
  by a thumb that lands 0.45 of a key short, 16 write a letter instead of 34, and 0.6 short 115 instead of 193, twice in a row 4 instead of 29.
  The price is a real "m" near that border, right after another one or after a delete. At first delete weighed 4 % in both cases: of 10,000 letters "m" in rare words ("Grimm", "hmmm") by a
  thumb that lands 0.15 of a key to the right, 421 were taken for delete, and 160 with no such rule, which lie on delete itself. As it is now they are 174, and right after a delete
  28 instead of 154 where the thumb lands well. (`DeleteTests` draws taps of its own and gets 146 and 20 for these two.) Held on there, it takes letters and never whole words.
  The rule that puts back what an accidental delete took (`StrayDelete`) keeps its 4 %: with less it was quicker to put back what was deleted on purpose. The sentences in which
  words are deleted on purpose don't show it, both halves came out the same to within three words.
- **Every keyboard has its own keys, though all share the words.** iOS keeps one for each app, and makes hidden ones, as wide as the closed phone, whenever it
  is folded or opened. The words are read once for all of them, and until 29 December 2026 the places of the keys lay with the words: whichever keyboard was laid out
  last decided for all, until the one in use laid out its keys again: a fold, or the numbers page and back. Taps were then read against keys that weren't there. Perfect
  taps, simulated: "hello there my friend" was "feet refere vr detects", and of 416 words of a small English and Romanian text typed on the open, split keyboard after
  a hidden one came, 160 were right instead of 360 (the rest got their accents). Each engine now hands over its own keys whenever it asks for the words (`LaidKeys`). It was there
  since the words came, and no test had two keyboards (`SharedWordsTests`). The simulator's log shows the hidden ones being laid out; the wrong words were only seen in simulated
  typing. One keyboard alone types as before: 93.05 % of English and 90.13 % of Romanian words right (report half, 1,200 sentences each, typed with real people's taps, without the
  sentence model), the same as without the change.
- **Taps learned on another keyboard's keys do harm for long.** Simulated, 1,200 words: with nothing learned 1,195 come out right on the open, split keyboard, after 200 words learned
  wrongly 1,124, after 1,000 of them 908, and 500 more words learned rightly bring it back only to 1,093. Folded it is 1,195, 1,173, 1,073 and 1,170. How much of it a phone really
  has can't be told from its counts, and beginning anew costs next to nothing, so whoever used a build from before then should forget all taps once ("Where you tap").
- **Whether that was also the "m" from delete isn't known.** In a random test delete never wrote a letter, whichever keys were known, and after a dozen folds in the simulator
  every tap was where it should be. But iOS adds the margin beside our view itself, 7 points on the closed phone and 75 on the open one. Were the open one's kept on the
  closed phone, a tap on delete would be on the "m". So keyboard health notes when the key beside delete was tapped at least twice in a row and the phone was folded, opened or turned within
  20 seconds: when, how wide the keyboard was, and how far from delete the taps were. Never in private fields.
- **After a comma or another sign comes a space**, so a tap on the lower quarter of the signs over the space bar is one ("heart,!Kimberly"). Never the same
  sign again, and not after delete.
- **The app shows where the taps land and where the borders went**, on a white empty keyboard, with how many taps hit the right key as drawn and with
  the borders. The heat shows the last 48 taps of each key, so a rare key shows as well as a frequent one. Each layout's taps can be forgotten.
- **Web pages teach nothing.** Asked for was that private windows teach nothing, but in Safari a private window and a normal one give a keyboard
  the same (checked field by field, dark and light), so no page does. Correcting works there with what was learned elsewhere: with the first 20
  of 100 sentences typed in an app and the rest on a page, 93.1 % of the words in mixed sentences came out right, beside 93.0 % with all of them in an app
  (3,081 words). In Romanian without hyphens it was 85.0 % beside 86.1 % (360 words). Simulated typing with real people's taps, tuning half.
  It costs what could be learned from writing in a browser and in apps that write in a web view.
- **On the split keyboard each half has a shift of its own too**, on top of the shared one, since one thumb can change its grip alone. Words right, report
  half, simulated thumbs of 40 people that miss each in a way of their own:

  | The change | First 20 words (810) | The next 30 (1,199) | From 100 to 300 (8,012) |
  |---|---|---|---|
  | only the right thumb moves | 89.1 → 90.5 % | 91.6 → 93.2 % | 91.8 → 92.2 % |
  | each thumb moves its own way | 84.6 → 85.6 % | 85.7 → 88.5 % | 86.2 → 87.2 % |
  | each key is missed on its other side, all taps 0.15 higher | 90.6 → 91.4 % | 97.0 → 97.2 % | 96.7 → 96.8 % |
  | both thumbs move alike | 85.9 → 85.3 % | 88.2 → 88.4 % | 87.8 → 87.9 % |

  In the first column a point is 8 words, so only the larger steps to its right are more than chance. The words from 50 to 100 went the same way.
  Two shifts without the shared one learned slower when both thumbs move alike: 90.2 % of the first 20 words, beside 92.3 with only the shared one and 92.7 with all
  three (481 words, tuning half). Ordinary sentences, report half, simulated typing with real people's taps, stay as they were: Romanian 91.88 and 91.87 %, English
  93.53 and 93.52 %, mixed 92.16 and 92.16 %, correct words broken 8.63 and 8.46, 2.69 and 2.59, 6.88 and 7.00 in 1,000. A letter takes 0.12 ms on the Mac instead of
  0.10, on the split keyboard only.
  `SPLIT=1 GRIPS=40 Tools/bench taps report "one thumb" "each thumb" "own way" moved` measures it, with `TUNE=halves=0` before it for without.
- **G, V and space are on both halves and learn as one key.** Learning them apart was tried and taken out: with thumbs that miss G and V by a quarter of a key in
  opposite directions it was no better (96.3 % both ways, 8,009 words), and with two thumbs alike it cost about 0.1 % (both tuning half, simulated). The app's heat
  map does show each tap on the one that was hit. Taps from before that stay on the left one until newer ones replace them.

## More above the keys

- **The row of actions stands under the suggestions, the numbers under it, the letters where they were.** Both can be hidden, and the actions are
  hidden on the folded phone turned on its side, where the letters need the height.
- **Small numbers are typed by pulling the key down** or by holding it. With the row of numbers they go.
- **A hotkey is the first choice in the pop-up of its key**, before the accents: an action, or a text of one's own.
- **Digits need odds.** The row of numbers cost a fifth of the words at first (Romanian 87.5 % right without it, 65.2 % with it): a digit counted as
  sure and took the high taps for the top letters. Now it has odds of its own.
- **A digit inside a word is a letter that was missed.** "cont8nue" stayed as it was, because no word with a digit was corrected, to spare codes. Now the
  digit is read as the letter under it, as far to the side as the tap was, and that is corrected as usual (`Digits.swift`). Only one digit with letters
  on both sides, in four letters or more, and only into a common word: "2026", "mp3", "covid19", "b2b", "web3js" and "l8ter" stay. It teaches no border.
  Or the digit was one tap too many, but not in fewer than five letters: "ap1a" is an apartment, not "apă".
- **A digit at an end of a longer word is a letter too** ("8mportant"), but there a number is more often meant. So it takes six letters, one digit and no capital,
  what is left must be no word of its own, with accents or without ("4ever", "iphone7", "2saptamani"), the digit is never taken away, and beside it at
  most one more letter may be wrong. `Tools/bench digits-at-ends report 400`, on the half not used for tuning, every key hit in its middle: of 652 words
  with a digit for their first or last letter 366 are put right (none before). Of 3,200 words with a number 1 lost it, among them 1,600 in Czech and
  Danish, which stand for names it doesn't know.
- **The numbers of the correction stay as they are.** Tried on 1,500 sentences of each language, tuning half, simulated typing with real people's
  taps: trusting the sentence model more (`sentence` 3 → 2) or making a missing letter likelier (`missing` −4.5 → −4) gets 0.1 to 0.2 points more words
  right, and breaks more right ones in five of six cases (English 2.24 → 2.91 in 1,000). A word that was broken costs more than one that was missed.
- **A low tap on a digit is the letter below.** Of the letters that came out as digits, 79 % were taps in the gap under the digit, where 3 % of the
  digits that were meant land. They lost because the word so far allowed no such letter ("poziti", which is "poziți"), so any digit was more likely. Now
  no letter is less likely than 0.0001 beside a digit. On the half not used for tuning, with real people's taps played again: 58 → 17 of 122,900 letters
  came out as digits, 556 → 556 of 800 codes and 569 → 572 of 800 numbers right. Ten times as much (0.001) saved two more letters and cost four codes.
- **While somebody types, the lower quarter of an action belongs to the letters under it**, otherwise a tenth. With no such edge, three stray taps in
  21,000 opened something in the middle of a sentence, and 1.8 points of the words went with them.
- **What the rows cost now**, on the half not used for tuning:

| Words right | No rows | Actions | Actions and numbers | Taps |
|---|---|---|---|---|
| Google's people (4,280 words) | 95.9 % | 95.9 % | 95.8 % | real, in their order |
| Vertanen and Kristensson's (3,115) | 96.0 % | 96.0 % | 95.9 % | real |
| Sentences in Romanian, English and both (5,022) | 87.6 % | 87.4 % | 87.3 % | simulated, with real people's misses |

  Pulling a key down for its small number is not measured: nobody in these sets does it.
- **Each choice of rows learns its own taps**, since the letters are reached for from another place. A new one begins with a hint of what the most
  used other one knows, worth ten taps for each key.
- **The calculator writes where the suggestions were** and its result is tapped to put it in. No unit, no history.
- **The clipboard history asks as little as iOS lets it.** iOS asks before each reading until pasting is allowed in Settings, and doesn't say whether
  it is. So it is read only when somebody opens it, until a reading comes back at once. Then it looks every second while the keyboard is up.
- **What it leaves out:** codes, card numbers, and single words that mix letters with digits or signs. A password of plain words looks like any other
  text, and is kept. What is copied while a private field is open is never read. A day later all is gone but what was pinned; switched off, all is.
- **The halves of the split keyboard can be drawn back to the edges** with a knob, down to about the width of the closed phone's keys. The whole keyboard
  can't go further out: iOS gives it 801 of the open, turned phone's 951 points. From 40 % on the taps are learned apart, with a hint from the wide halves.
- **A pasted word is not corrected** by the space after it, nor does pasting correct the word before it.

## Looks

- **A look is a whole keyboard**: the case, the shape of the keys, what is printed on them, their colors, and the light. Day & Night is what was
  there before, and lies on what iOS draws. Taffy, Gelato and Confetti are built after photos of real keyboards: the colors and shapes, with names of
  our own. Typewriter is ours.
- **The touch areas are the same in every look.** Round keys and keys that nearly touch are only drawn so.
- **A case makes the keyboard higher**, on the folded phone by 10 points with the usual margin and up to 21 with the widest, because it needs an edge
  under the last row, and the same above the first one where there are no suggestions. That edge is as wide as the one beside the keys, with any margin
  (`aCaseIsEvenAroundTheKeys`). At first it was always the same, and with a narrow margin the case had a foot and no sides. Now even the narrowest one
  leaves most of it.
- **Day & Night is one look with a light and a dark side.** They were two, and whoever used both made every change twice. The shape, the case, the knob, the
  artisans, the light and the colors of single keys are now the same in both. The plain colors come in a light and a dark version, and a color somebody
  chooses counts for both, but a print only where it can be read (3 to 1). Colors can also hold it to one side. What was changed on the two before is
  joined by itself: Night's choice wins where both had one (`joinNightAndDay`). White in the dark together with black in light mode can't be had anymore.
- **Gelato's case is dark while the phone is.** A white one shines at night. A color somebody chooses for it is the same by day and by night.
- **How shiny the keys are is a knob, for each look** (`Style.shine`). In the middle they are as they always were. Below that they lose the light on their edges and in the hollow, down to
  matte plastic, which keeps a third of what falls on its top, or one would no longer see that it is hollow. At first the slope behind the top kept some too, and looked like a bright strip of
  shine. On a photo of matte caps from above (Drop's MT3) it is darker than the top, about 170 beside 218 of 255, and no brighter than the slope in front, so now it is in the shade until about 30 %. Above it a window shines on their tops. Taffy begins at 15 %: on request, it was too shiny.
- **Pastel plastic turns deeper in the shade, not darker.** With black in it, the sides of pastel keys looked brown (`Tint.inShade`).
- **Taffy's case is a stack of boards**, and each looks out from behind the one before it along a wave. They go around the keyboard. Only
  with the narrowest margin on the turned phone there is no room for that at the sides, and they are cut straight there: waves above and below alone
  looked lost.
  Over the keys the waves lie close together and end well above the words, which are in the middle of what is left.
- **Margin and gaps belong to the look**, since they decide how much of a case is seen. So another look can have its keys a little elsewhere. What was
  learned stays: it is kept from the middle of each key. If the look changes in the middle of a word, each tap moves with its key. When the taps stayed
  behind, 11 of 770 correct words were changed by the space after them (simulated); now each is read as if nothing had moved.
- **A changed look keeps only what was changed.** The rest follows when we change that look, while one's own copy is kept whole.
- **The letters are small, and capitals with shift, in every look.** Real keys have capitals only, and four looks began that way until somebody typed on
  them. Always capitals can be switched on.
- **The light keeps off the letters.** Each key takes only as much of a color as leaves its letter readable: 4.25 to 1, or 2.5 to 1 where it is
  printed in white on a color, as real keys are. `everyKeyStaysReadableInEveryLight` tries every look, palette and key.
- **The smile on the space bar is there beside one's own word.** It is cut in dark, or filled with white on a dark key, where nobody saw it.
- **Day & Night can lie on a board of its own**, metal with the suggestions on it, as Taffy's are. Off at first, in Customize › Case. By day the white
  plate stays behind the keys, raised above a silver board.
- **Small holes in the board let the light through**, also optional, for the matte and metal cases. The ring goes on through them beside and above the
  keys, and leaves some color that flows on for five seconds. No hole is cut in two by an edge, and there are none under a word or the knob, where they would
  be behind letters (`Holes`, `Case.cover`). Each hole is lit as a whole, by one color, so they stay round. The holes can also stay without the light.
- **A volume knob beside the suggestions**, for any look, off at first. A finger goes around it, and a tap mutes. All of it stays in the row of the
  suggestions, far enough from the edge for a thumb on its right side: the first one hung over the keys and was too close. While it turns, the holes
  above the keys show how loud it is.
- **Held, the knob grows and moves away from the edge, and the keyboard goes out of focus** (`KnobStage`). In its row a finger hardly got past 70 % on the
  phone: that takes it over the edge. Now it lands on the upper right of the large one, and has room all the way around. A tap is over before.
- **It counts how far a finger went around its own circle, not around the knob** (`Round`). Nobody sees the middle under a thumb, and a circle beside it went
  to and fro: louder for half a turn, quieter for the other. The first one also took a small first movement for a line, for good, and on the phone never got
  past 40 %. Of 400 crooked circles 284 went the wrong way for more than 15 % then, and none now (simulated). Lines turn only the knobs in the app; on the
  keyboard they were too often the first piece of a circle.
- **It does change the volume** on the phone, by moving the slider inside Apple's own `MPVolumeView`, and iOS shows its own sign beside it. The knob doesn't
  follow the buttons at the phone's side, it catches up when touched. Apple's view takes 50 ms to make, so it is made when typing pauses.
- **Circus shows another look each time the keyboard opens**, another than the last one, as long as iOS keeps the
  extension running. Day & Night opens in 9 ms, the looks with a case in 17 to 32 ms, one with holes and a knob in 27
  (simulator, before anything is seen). All 1500 holes in one path took 42 ms, one at a time they take 8.
- **The app icons are artisan keys among lit ones**, drawn from the same models (`Tools/draw-icons`), without what is too small at 60 points. The firefly is the
  app's own, six others can be chosen on the page Settings, where all is that isn't about the keyboard. iOS reports an error when only its message was
  interrupted, and on the phone it changed the icon and still named the old one, so the page shows what was chosen.
- **Artisan keys are pictures, everything else is drawn.** They are modeled from nothing in Blender (`Tools/Artisans`, `Tools/draw-artisans`). The photos
  of real ones say what kind of thing it is, a reef in resin or a river in wood; the shapes are our own, and where a photo showed somebody's
  character or sculpture there is another one, the firefly and the dragon. Twelve are food. The 42 are shown by their kind:
  cats and dogs, creatures, nature, food.
- **What both need lies in the keyboard alone.** The app and the keyboard each carried the words (39 MB) and all pictures. An app may read what is in the
  keyboard inside it, so the last step of the app's build empties its copy (`project.yml`) and `Bundle.inTheKeyboard` finds the other. The other way
  around, the keyboard would depend on reading the app's files, and a key without its picture is worse than a page without one.
- **An animal is modeled after the animal, not after a mascot.** The first firefly had huge shiny eyes with a yellow lump in each, which was meant as the light
  of its lamp, a striped belly, round hands and a collar like corn, all the same left and right: a bee that looked like the output of an image
  generator. Now it is a beetle: a hood over its head, wing cases half open, plates that lie over each other, and a lamp only at its end, which really
  lights what is near it. Its eyes are beads under a lid, with one window in each. Nothing is quite the same on both sides.
- **Cats and dogs lie simply.** Everybody knows too well how a pet looks. The first ones were stretched out with their legs crossed, and looked artificial though
  their heads were right. Now a cat is curled up or has its paws under it, a dog has its chin on its paws, and both sides are nearly the same. Each of five cats and
  four dogs has a head, ears, muzzle and fur of its own, not only other colors. They lie inside the bed with room around them, smaller on a narrow key: the first ones
  filled the key and hung over its edge, which was too much on letters.
- **What can be chosen for a key depends on how long it is.** On a letter, shift or delete lies the kind that was chosen, alone with its toy. On return, the actions and the
  space bar lie all kinds together, and there the choice is only cats or dogs: the nine kinds all looked the same there. Whatever would show the same picture on a key is
  offered once (`Artisan.Kind.artisans(on:)`). The length is that of the closed phone, as in the app's preview, so shift on the open, turned phone has them all.
- **On a long key they lie as they like**, not in a row: each at an angle of its own, some against each other, with a toy where there is room (`strewn` in
  `Tools/Artisans/pets.py`). They are pushed around until nobody lies on anybody. About one in five lies the other way around, with its
  head leaned towards whoever types: without that, a dog seen from behind was only a nose. A cat stretches on its back, and a dog lies on its back, flat with its hind
  legs out, or rolled up. These poses are only on long keys, where there is room to tell what they are.
- **An artisan key stands on the foot of one key and is about a tenth higher**, as real ones are. The first ones were flat, and looked like a skin on a
  usual key; the next were twice as high, and hid the letters behind them. What makes it 3D is that one sees its front, that its outline is its own, and
  that only small things reach over the edge. It stands in front of the keys around it and hides the light behind it (`figureVertex` in `Light.metal`).
- **All are lit by the same three suns**, set with a gray key: what is white in a picture stays under white. The first light was as large as the key was
  long, and on wide keys up to 40 % of a river was burnt out; now it is 1 %. At most 9 % of any is, in the firefly's own glow (`Tools/Artisans/common.py`).
- **Food is strewn, not set.** Seeds, berries, butter and holes in the bread lie irregularly: in even rows they looked printed.
- **Its cap is plain and round.** The first ones in clear resin had their corners cut, as two of the photos have. On a narrow key the cuts met.
- **The Typewriter takes none**, nor any look with round keys: there is no cap to take the place of. What was chosen before is kept for another shape.
- **A longer key has more in it, and nothing is stretched.** At first the picture of a letter's key was pulled over delete and return, and the space bar
  had none. Now each scene is modeled in ten to twenty lengths, from a narrow letter to a space bar eleven times as wide as it is high: more of the reef
  with fish over it, mountains with a cabin, a second river, a forest around the firefly, and the dragon's body and tail behind its head.
- **Between two of those lengths, some of the longer one is cut out.** There are keys of every width, by look, margin, gaps and fold. The cut runs from top
  to bottom where both sides look most alike, by a step to the side in each row (`ArtisanPicture`). Nothing can be cut out of a dragon or a cake, so there
  are more pictures of those, twenty, and only the dragon's body is pulled by the rest, by a fifth at most. Out of some river keys the river itself was
  cut, so there are more of those too. On an action key alone in its row, longer than any picture, part of the scene comes twice. No picture as a whole
  is stretched by more than 8.5 %, at any width from 0.57 to 24 times the height (`anArtisanIsStretchedLittle`).
- PNG with 256 colors, 43 MB in all (1 MB when there were three widths, 19 with 21 artisans). HEIC took half as much, but one
  opened in 4 ms instead of 1.1 (Mac), and was less like the drawing.
- **Nothing is written on an artisan key**, no letter, no number and no word on the space bar. A small letter in the corner was tried and looked like a
  mistake in the picture. The Typing page still shows there what each key does.
- **They can be the same on every look** (`Settings.artisansFrom`, the look they are taken from). The key for it has a piece of each keyboard on it: pressed, the artisan drops onto all of
  them, and a look that takes none goes pale. Changed on one look, they change on all. At first the shared ones were a set of their own, and nearly every way out of it lost some: switched off on
  another look they took the place of that look's own, "Reset look" took them from every keyboard, and a look without any hid everybody else's. Now each look only ever has its own, one of
  them lends, and switched off, all are as they were. Without any to share, the key waits.
- **A picture is opened and cut once**, for the key, and the light takes its shape from what was drawn. Taffy opens in 32 ms, with 17 artisans, the space
  bar among them, in 60 (simulator). Before, without the space bar, 16 took 57.

## Shortcuts

- **"@@" becomes the text at once, "vb" with the space after it.** Letters may go on as a word, two signs hardly ever do. One sign alone waits too:
  "@" may begin a name. When one shortcut begins like another, the shorter one waits as well.
- **One tap on delete brings the signs back**, and they are not replaced again in that place. So does a field that has no room for the text.
- **Nothing of the text is learned, corrected or logged**, since it is often an address or a number. The first version forgot this after one more word,
  because only the word in progress was known to be given. Now the engine knows it for each part of the text, as long as it stands there. The same goes for
  what is pasted.
- **Only whole words.** Not the "s" of "it's", not the "n" of "n-am". In search fields and where one signs in, only the space and return end one, since a
  period goes on in an address there.
- **Passwords, codes and cards take no shortcuts.** A password that an app shows openly, and says nothing about, can't be told from a name.
- **The text replacements of iOS work the same way.** iOS gives them to any keyboard, without Full Access. Before, they were only read as words, so one
  made of signs did nothing. One's own come first when both have the same signs.
- Looking for one of 300 after each letter takes 3 to 12 µs (Mac).

## Languages

- **One or two at a time.** More take each other's words for slips, and nobody could tell which one is being written. Romanian and English come with the
  keyboard. German, French, Spanish, Italian, Portuguese, Dutch, Polish, Swedish, Danish, Norwegian and Czech are downloads of 7 to 11 MB, which can
  be removed.
- **The app downloads, the keyboard never does.** The files lie in this repository's release `words-2`, and the app takes only one with the
  exact size and SHA-256 it knows. For the chosen languages it makes one file in the shared folder (`JoinedWords`), and the keyboard reads that in place.
  Without Full Access too, since it only reads.
- **When the words aren't there, nothing is corrected.** A new phone gets the settings from the backup but not the downloads, and the words of Romanian and
  English would take every German one for a slip. The app fetches them when it is opened, and so it does after an update that has new ones.
- **What was learned stays**: the words, where the thumbs land, and how much of each language is written.
- **Not in them:** other places for the letters (they stay QWERTY; a held key has the accents), and the sentence model, which only learned Romanian and
  English. Emoji are found by Romanian and English words. Hungarian is missing because Android has no open list of it.
- **Accents can be spelled out.** "heisst" is "heißt" and "vaere" is "være": many learned to type so on keyboards without the letters.
- **A bare spelling is no word.** Pages leave accents out so often that "etre", "sie" and "piu" counted as words, and stayed as they were typed. Such a word
  is left out when the one with accents is in Android's list and at least twice as common.
- **A word that both languages have is written as the one does that has it ten times as often**, else small. "haus" is a rare name in the Romanian list, and
  took the capital from the German one.
- **One letter before a hyphen gets no accent**: "a-t-il" had become "à-t-il", because of all the "c'est-à-dire".

Words right in percent, on 1,000 sentences of Tatoeba that were not used for tuning (500 for the last column). Taps are simulated from real people's misses, and
accents are left out. Apple's is `NSSpellChecker` on the Mac, which has no Polish, Norwegian and Czech.

| | nearest key | with Apple's checker | ours | right words changed, in 1,000 | mixed with English |
|---|---|---|---|---|---|
| German | 56.6 | 74.3 | 91.3 | 6.4 | 90.4 |
| French | 55.0 | 72.9 | 90.7 | 5.8 | 90.0 |
| Spanish | 57.4 | 73.7 | 91.1 | 5.4 | 90.6 |
| Italian | 60.4 | 75.4 | 91.0 | 4.2 | 91.5 |
| Portuguese | 54.5 | 70.1 | 91.9 | 2.6 | 91.4 |
| Dutch | 63.6 | 73.7 | 92.8 | 4.1 | 91.3 |
| Polish | 40.6 | none | 89.2 | 9.9 | 90.3 |
| Swedish | 48.6 | 58.3 | 90.8 | 7.4 | 90.6 |
| Danish | 57.9 | 68.8 | 91.0 | 4.7 | 90.4 |
| Norwegian | 56.8 | none | 91.3 | 6.5 | 92.0 |
| Czech | 36.3 | none | 88.8 | 12.6 | 89.4 |

### Rare words, and what adult sites leave in the counts

- **Romanian and English have their rare words too** (`with_rare`: seen far more often than slips on the words around them explain): 607,204 words
  instead of 423,393, and 8 MB more on the phone, read where they lie. Of 109 words in the unused sentences that the old list lacked, the new one has 31.
  On whole sentences it is about level, so this is for those words only. Words right in percent, on 2,000 unused sentences each, taps simulated from real people's misses:

  | | Romanian | English | mixed | casual Romanian | casual English |
  |---|---|---|---|---|---|
  | old list | 90.70 | 93.11 | 91.45 | 90.88 | 92.80 |
  | new list | 90.73 | 93.17 | 91.24 | 90.93 | 92.86 |
  | old list, sentence model | 92.44 | 94.81 | 92.74 | 92.31 | 94.36 |
  | new list, sentence model | 92.39 | 94.83 | 92.77 | 92.32 | 94.71 |

  Right words changed, in 1,000, with the model: 9.1 and 9.3 in Romanian, 3.3 and 3.2 in English, 7.6 and 7.6 mixed (old and new;
  not counted for the casual ones). The list was measured three times on these sentences: the glued words were found by typing phrases, not by reading them.
- **Glued words stay out** (`glued_words`). Pages lose the space so often that "nuștiucum" and "zileiacum" counted as words, and a missed space was no longer
  repaired. What two or three words side by side explain is none: in Romanian also two everyday words that were never seen so. Unless other forms of it
  are words: "criptovalute".
- **Two rarer words side by side are one word that no list has yet**: "placecards", "bodyclock", a product's name. They were split like a missed space. In
  7,685 words of real use that happened 18 times, nearly always to one word, and no space was missed without a tap that was one. So a space with no tap is
  only put in beside a small word that is everywhere ("whowant") or in what is often said ("bunaziua"). Otherwise the word stays as typed, is no slip of a
  third word either, and the two are offered. What is everywhere in one of the languages counts, whichever somebody writes more. `Tools/bench splits report`,
  on the half not used for tuning, before and after: 36 and 24 of 133,907 words split (what is left on the tuning half is mostly really glued). The price: of
  spaces left out on purpose there, 65 and 58 % are found, and typing where many are left out goes from 94.9 to 93.6 % right in Romanian and from 96.4 to 94.4
  in English. With real people's taps it is the same to the word (90.65, 92.73 and 90.86 % right in Romanian, English and mixed).
- **"inthe" is "in the"**, not "in-the", which pages have too: with two or more letters before and three or more after, a space is weighed against the hyphen.
  Shorter endings keep theirs ("cerut-o", "nu-ți"). Without that limit Romanian typed without hyphens lost six words in 360. With it, on the half not used for
  tuning, it is the same, and English goes from 83.9 to 84.4 % (732 words, simulated with real people's taps).
- **What we know adult sites to leave is never put in or offered.** Site names and glued junk were in the old list as well, and "erecție" stood ready for
  "direcție". Rare ones are not added, the others are known but quiet (`quiet.txt`), and so are explicit words, until somebody has used them. Nor does
  "sexual" follow a word that explicit ones follow as often ("masaj"). The list is made by hand, so another site name may still turn up.
- **Android's lists mark everyday words as offensive**: "marteau", "mango", "ser", "Schritt". Those are offered again. With two languages the
  one that has a word ten times as often says whether it is offered: "slut" is the end in Swedish, and "cazzo" is no Romanian.
- **Tried and dropped: taking a correction back when the next word shows the other language.** Right words changed went from 2.7 to 3.0 in 1,000 in
  English, and from 3.7 to 4.1 in mixed sentences without accents (tuning half, simulated).

## The app

- **Three tabs, after three questions:** how it looks, how it types, what it learned. Each has its own picture: the keyboards side by side,
  the keyboard with the rows that are switched on, the map of the taps.
- **On the open phone the keyboard is on the left and the settings on the right.** It is the keyboard of the closed phone: the open one, wide and low, was
  too small there. On the closed phone it is the first thing in the list and scrolls away.
- **The settings are keys and knobs of our own**, not the lists and switches of iOS. A switch is a key that stays down and lets the look's light out around
  it; of a few choices one key is down, as on an old radio; an amount is a knob; what was learned is on dark displays. A key
  that can do nothing now is pale and keeps its place. Lists stay where rows are deleted or moved: the words, the log and the action keys. `App/Panel`
  has all the parts. The heat map is as it was, on request.
- **A knob in a list grows where it is**, while a finger turns it, with the page out of focus around it. It turns from the first move. For a while a tap, a rest or a circle
  opened a large one in the middle of the page: the finger was then far from what it turned, and the list had scrolled before. What tells a turn from a scroll is how fast it is:
  only a finger that goes more up or down than sideways, faster than 320 points a second, scrolls, and the list waits until that is clear, 8 to 18 points. What the finger did until then is
  not lost. Of 2,000 simulated fingers that turn, the list moved first under 1,449 before and under none now, and of 2,000 that scroll fast, leaning up to 34 degrees, one turns a knob. Who
  scrolls slowly with the finger on a knob does turn it. A tap opens it too, and then it stays until one taps beside it, or a moment after it was turned if there is nothing to try. The
  strength of the haptics is felt while it changes, as hard as the knob says.
- **A knob that can't be turned now says why, and what would help**, on a dark display under it (`MissingDisplay`). Touched all the same, the knob gives way a little and springs back,
  the phone gives the vibration of a warning, and the display lights up. A gray line under the plate was too easy to miss.
- **The compact halves are set on the real keyboard**, on the open phone. The small keyboard beside the settings grows to where iOS shows the real one, which takes its place, and
  shrinks back afterwards (`KeyboardFlight`). Nothing of the app can lie over a keyboard, so it stays under it until that is drawn, in the same place. With Reduce Motion iOS lets the
  keyboard slide in as always.
- **In Typing every key says what it does besides a tap**: the action when held, the letters it holds, the shortcuts that begin with it, two taps on space.
  Tap one and a card below lists all of it, each line to change. The settings are under the keyboard on the same page. What the keys say and what
  they do come from the same place (`KeyUses`, `Key.held`), and a test compares the two.
- **A look is changed on the keyboard itself.** Tap a key, then a color or an artisan. Nothing is kept until Done, and the keyboard one types with
  stays as it was until then. A look of ours can be changed and put back; one's own begins as a copy.
- **Each section resets only itself**, and its button can only be pressed once something in it was changed. A look resets part by part too. Resetting the
  clipboard's choices doesn't switch it off, because that deletes what was kept.
- **Where you tap shows the keys as they are drawn, the borders as they were learned, and in blue where a border runs over a key.** Tap a key to see
  its whole area. It asks the same `KeyMap` that finds the key for a real tap, point by point, also for the lower edge of the action keys, which belongs to the
  letters. What moves for a moment is left out: in the middle of a word the letters that are likely next get a little more room. Only the map that
  is looked at is drawn, because each takes up to a third of a second.
- **What one writes in stays above the keyboard.** iOS makes room for a keyboard of its own height, and ours is taller a moment later, so the page scrolls once more.
- **Swiping through the looks changes nothing else.** Each is worn by day and by night, and what somebody
  chose for light mode stays, whichever look they pass.
- **Forget everything** is one button, and the keyboard's own copy goes with it.

### The first minutes

- **A look comes first**, before anything has to be set up, and the keyboard types by itself until it is touched: what somebody likes is worth the way through Settings. Then the languages, those of
  the phone already on, turning it on, trying it, and where the rest is. Any step can be left out. "Replay onboarding" in Settings begins it again and changes nothing by itself.
- **Where one was is kept.** iOS may end the app when its keyboard gets Full Access.
- **The app knows when our keyboard opened**: iOS doesn't tell it, so it asks with a Darwin notification, which has only a name, and the keyboard answers, only from the
  field where one tries it: any app could ask. Without an answer "Next" goes on. Whether
  the answer comes without Full Access isn't known yet, only the simulator was tried.
- **Four things to do instead of a page to read**: a correction, taking it back, moving the cursor, a number. What the field says checks them off (`Practice`), and a test does them on the
  board, finger by finger. That is how one was found to be wrong: a letter that is held gives its accent first, so a number is taught by pulling the letter down.
- **Nothing is learned from that field.** It tells the keyboard with a content type of our own. In the simulator the exercise taught it no word, and the same words in the field beside it did.

## Dictation

- **Parakeet Ultra on the phone**, chosen by measuring four recognizers in both languages (the table is in the `keyboard-extension` skill). 633 MB, so the app downloads it for who wants it, over Wi-Fi, and checks every part. With it nothing goes online while one speaks.
- **It listens for the languages of the keyboard.** By itself the model guesses among 25 languages, and in two words it has little to go by: "mă auzi" came out in
  Cyrillic. Three things help: only letters of the chosen languages, our own word pairs beside the sound (a search over eight readings), and one spoken sentence of each language
  that the model hears before what was said. It reads the sound without such a sentence too, since after the wrong language it stays silent, and the likeliest wins.
  Words wrong in percent. The sentences of Common Voice are by other people than in the tuning half. The short phrases are **a computer's voice**, half of them in loud made noise,
  and the first tries with the weights saw them too. In the mixed ones the voice changes with the language, also a computer's:

  | | Before | Now |
  |---|---|---|
  | Romanian, 297 short sentences read by people | 7.7 | 3.6 |
  | English, 336 of them | 10.3 | 10.0 |
  | Romanian, 146 long sentences (FLEURS) | 10.2 | 8.4 |
  | English, 149 of them | 6.3 | 5.6 |
  | Both in one sentence, 24 | 28.5 | 32.0 |
  | Romanian phrases of one to four words, 30, clear | 19.4 | 6.9 |
  | The same in noise | 65.3 | 43.1 |
  | English phrases, 20, clear | 0 | 0 |
  | The same in noise | 4.1 | 10.2 |

  It takes longer: half of the short sentences 0.34 s on the Mac instead of 0.04 s. On the phone Keyboard health shows it. Only Romanian and English were measured. One kind of
  mistake is new: a rare word or name may become a usual one ("neînceperea" became "începerea", "Dylan" became "the long"). Learned words and the names of contacts count as known, and so
  does a little what the model writes with a capital inside a sentence.
- **Quiet sound is turned up before it is read.** On the phone "mă auzi" became "Mouse", though the numbers above were good: they were measured with loud
  recordings. A web page gets the phone's microphone as it is, and beside the loud sentence that we put before it the model
  hears a quiet voice badly. Now what was said is as loud as that sentence. 201 new everyday phrases, by ten other computer voices (Supertonic), 24 to 55 dB below
  full, in a little room noise; the half that no tuning saw, words wrong in percent:

  | | Before | Now |
  |---|---|---|
  | Romanian, 120 | 17.2 | 9.9 |
  | English, 49 | 3.2 | 3.2 |
  | Both in one phrase, 32 | 31.7 | 21.8 |

  How quiet the phone's own microphone is, only the phone can show (Keyboard health has the loudest moment).
- **Nobody spoke, nothing is written.** From room noise alone the model made words in 41 of 48 tries, "I" most often, or "Thank you.". Turned up, the silence after a long dictation
  became one too: in 9 of 40 that ended by themselves, and in 25 of 40 where one tapped late and only silence was left for the last part of 15 s. Now the network that hears
  voices looks at each part first, and none of these 80 has a word too many. Of 100 other made rooms one still gives a word, of 100 with hard knocks 23. A higher limit
  would stop only a few of those. Of 400 spoken phrases it stopped two, in which the computer's voice had only clicked, and of 51 made whispers none.
- **ElevenLabs can write it instead, for somebody who wants that.** Asked for after a program that sends the sound to a server
  understood short phrases that ours did not. It is off. Choosing it asks first and says that the voice goes to them and may be kept, and it needs a key of one's own, so nobody pays for somebody else and no
  server of ours hears anything. What is typed is never sent, nor the words around it. The key is checked, then lies in the phone's Keychain, where the app and the keyboard both
  reach it. The sound goes to Scribe v3 with the keyboard's languages, after the last word. As long as it is under ten seconds it is also sent in a pause of 0.9 s, so that the
  words are there sooner, and paid again if one speaks on. A sound without a voice isn't sent. Sending while one speaks (their "realtime"
  service) would take a connection that stays open and costs more. Without internet, credit or a good key the phone's model writes it, and if the key is the
  reason, it says so after the words. **With a key from ElevenLabs itself no request was made yet**: the names of its fields and what it says about errors are
  from their documentation, and a wrong key was refused as expected.
- **A key from OpenRouter works too**, for somebody who has an account there: they sell the same Scribe v3 for recordings, for about 20 cents an hour. The key's beginning says
  whose it is, so there is nothing to choose. The voice then passes through one more company, which the line above the key says as soon as such a key is pasted, and the question at the start says too. Each request allows only
  ElevenLabs and only services that keep nothing ("zero data retention"), and OpenRouter refuses it if that can't be: tried with one that keeps things. ElevenLabs gives that to companies only, so here a key from
  OpenRouter is the more private one. What is surely a key of neither goes to nobody. The languages after the first are handed on to ElevenLabs as an option. An unknown one is accepted
  without a word, and 17 English and mixed phrases came back with the same words without it, so what it does isn't known. OpenRouter sets credit aside for each open question: eight at once were refused as "exceeds your credits" with nearly 5
  dollars there, one after eight cancelled ones was not. So such an answer is asked again twice, and never called "no credit".
- **Measured with a real key**, 199 short phrases by the Mac's voices, from the half on which the phone's part was tuned. In some, both lose the same last word: the
  voice itself swallows it, as it seems. "3:00" for "trei" counts as wrong:

  | Phrases wholly right | The phone | Scribe v3 |
  |---|---|---|
  | Romanian, 119 | 66 % | 84 % |
  | English, 48 | 94 % | 92 % |
  | Both in one phrase, 32 | 53 % | 75 % |

  Half the answers came within 0.74 s on this Mac's Wi-Fi, 95 % within 1.5 s. Real people's short phrases, and the phone, were not measured.
  The app says that the cloud is more accurate than the phone. In these phrases it was, 168 of 199 beside 141, but all of that comes from Romanian and from both languages in one phrase.
  In English alone there is no difference.
- **A language model can clean up what the cloud heard**: "um", false starts, "at seven, no, at eight", slips. It is off, and asked for apart, since the words then go to one more
  company, OpenAI, as text. Only what was just dictated is sent, nothing around it. It needs a key from OpenRouter, and each request allows only OpenAI and only if nothing is kept. Rules of our
  own that strike out "um" were built and thrown away the same day: they would hit real words too. GPT-6 Luna did best of three models on 14 sentences, and a thousand cost about 3 cents.
- **It isn't trusted.** Two thirds of its words must have been said, at least a third of what was said must be there, a question must still be one, and there can't be more "no" and "not" than were
  heard. One of them may go where the same words stand twice ("I can't, um, I can't"), where another of its kind stands beside it ("no, no"), or together with what it is about ("tomorrow, no, not
  tomorrow, on Monday"), and a "no" also where it is set apart and takes something back ("at seven, no, at eight"). Otherwise, or if it takes longer than 3 s and a little more for long texts,
  the words are written as they were heard (`CleanUp.keeps`). Measured with 3,258 real sentences that have a "nu" or a "not", which was taken out in four ways: alone, after an "ăăă", with another
  word at the start, and with an "um" behind it. It saw 98.9 % of 13,032, the first version of the check 74.9 %. Most of the others can be read both ways or mean the same ("nici nu", "nici"). The
  same sentences with a stumble that may go were all let through, and so were all 67 good answers of the model we have. What was changed in the sentences was made up by us, not by the model.
  A wrong one can still get through.
- **The way back**: the arrow in front of the words, or one undo, writes what was heard instead, until the next key. Delete doesn't: after a long text one often wants only its last letter gone.
  There is none when the words took the place of a selection, nor after the app changed them. A field that refuses what was heard, because it is too long, keeps the cleaned words; one that cuts it off
  keeps its beginning. An empty field tells a refusal from a sent message by the time: up to 0.15 s after the text (in the simulator a refusal showed within 35 ms, on the phone it wasn't
  measured). Who leaves the field while it works loses the words, as before while they were written down, only later: about a second for a sentence, up to six for 600 words.
- **What the cleaning does, measured** on texts, not on voices. Real people's sentences with nothing to clean (Common Voice, 667 words): 6 words changed, as "is" to "are" and "doi" to "2".
  Made-up sentences with hesitations that no instruction was tuned on: 16 kept their meaning, but one lost "Hmm, let me think". 15 more with both languages in one sentence were all right, and none
  was translated. Before the instruction named such words, "deci, nu știu" was dropped 9 times in 12. What sounds like a wish to it is still a weak place: of ten, one was translated and one came
  back empty, which the check caught, and two lost their first words ("Summarize this:"), which it didn't. Half the answers came within 0.9 s, 95 % within 1.4 s, 600 words took up to 6 s. In
  the simulator a sentence stood there 3 s after its last word.
- **What was said isn't lost when nothing can write it**, as without internet and without the phone's model. It stays in memory, and where the blocks were the keyboard says
  why: a tap tries again, the cross lets it go.
- **Reading begins in the first short silence**, 0.4 s after a word, and starts anew when one speaks on. When it ends by itself the words are there at once. After a tap it is
  read as before: there may be one more word in the last of the sound.
- **It ends by itself** two seconds after the last word, or after six when nobody speaks. Apple's waits 30 s, Google's about three. A small network (Silero) tells a voice from noise: how loud it is
  did not, in noise it missed most voices. Soft voices are turned up for it: without that it missed 26 of 160 at a thirtieth of their loudness, now none. A tap just after it ended presses nothing. Of 930 read sentences three have a longer pause inside. People who think while they speak pause longer than people who read: to be seen on the phone.
- **It is off until somebody puts a microphone on the keyboard**: beside the words, where the volume knob can be instead, or on an action key.
- **Seven small microphones to choose from**, drawn in Blender like the artisan keys: two with fur, one with foam, and bare ones for the stage (steel or gold), the studio and
  the radio. They belong to the look, and none of them moves: fur that did was frightening.
- **While one speaks the keys go out of focus** and small blocks move with the voice in the middle of the bar, low tones at the left. No glow: the keyboard has
  lights already. A tap anywhere says that all was said, the cross stops it, also while it is written. No key types meanwhile. Without suggestions no bar
  opens: the blocks are in the microphone's key, and the first other action key is the cross.
- **The blocks have the light's colors**, or colors of their own. Where the light is off they are as the letters. Each color is made darker or lighter until it can be seen on
  the case.
- **What was said is fitted to its sentence**: a space where one is missing, a small letter inside a sentence, no period where the sentence goes on. At the end of a line a
  space follows, as after a picked word: typing on gave "găsi.zd". It is written as pasted text is, so nothing is learned from it. In a private field there is no microphone.
  Whoever leaves the field before it is written gets nothing: better than words in another place.

## What costs something

- **All typing is free**: correction, languages, actions, shortcuts, the clipboard, dictation on the phone, the microphones and the app icons. Day & Night and Gelato are too, with
  all of their own colors and light. One payment is for the other looks, artisan keys and looks of one's own. A subscription is for dictation in the cloud, and has the looks with it.
- **For the first seven days everything is free.** Then a page says once what happened. The keyboard has changed by then, and nobody would know why.
- **What is locked is never changed.** `Settings` keeps what was chosen, and `Settings.inForce()` says what the keyboard shows of it now. A look chosen meanwhile is kept apart
  (`meanwhile`), so the first one is back when it is unlocked, with every artisan where it was.
- **There is no App Store behind it yet.** `Shop` asks, waits and answers as one would, and nothing is paid; the prices are examples. Settings › Version leads to a page on which the
  app can be used as somebody new, free, paid or subscribed. Before the App Store: StoreKit in its place, the first days counted from `AppTransaction.originalPurchaseDate`, that
  page gone, and links to terms and privacy.
