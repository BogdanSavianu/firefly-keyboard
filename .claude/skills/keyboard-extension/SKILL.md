---
name: keyboard-extension
description: What iOS allows a custom keyboard and what breaks one - the text proxy, the globe key, height, touches on transparent pixels, memory, Full Access, App Groups, haptics, where the system keyboard replaces ours. Use when touching the keyboard extension, its Info.plist, its touch handling, its storage, or when a keyboard disappears, loses taps, types twice or is not offered in an app.
---

# Custom keyboard extension: what iOS allows

Each fact carries its source, so you know how far to trust it:
**[Apple]** current documentation, **[Apple 2017]** the archived guide, **[iikb]**, **[Hex]**, **[Lyklabord]** measured by an
open keyboard (links in `docs/research.md`), **[check]** nobody has proved it on a phone yet. When you prove or disprove one on a
phone, change its mark and add the date.

## Shape

- An app plus an extension (`UIInputViewController`). The app does setup, settings, statistics and anything that needs the network.
- Keep all behavior in a package without UIKit (`KeyboardCore`): it can then be tested on the Mac in seconds.
- `APPLICATION_EXTENSION_API_ONLY = YES` on everything the extension links.
- Info.plist, `NSExtensionAttributes` [Apple]: `PrimaryLanguage` (one value; change `primaryLanguage` at runtime when the language
  changes), `IsASCIICapable` true, `PrefersRightToLeft` false, `RequestsOpenAccess`.
- Without `CFBundleVersion` and `CFBundleShortVersionString` in the extension's own Info.plist, installing fails with "Invalid placeholder
  attributes" [ours, simulator].
- Entering a new attribute on a keyboard that is already added may need removing and adding it again in Settings [iikb].

## Where ours is not shown

- Password fields, and `phonePad` and `namePhonePad` fields, always show the system keyboard [Apple].
- An app can refuse all custom keyboards (`shouldAllowExtensionPointIdentifier`) [Apple].
- **When our process ends while it starts, iOS shows its own keyboard, also when the user never added it** [ours, simulator]. The user sees "the
  wrong keyboard opened". Treat every crash as severe. The app's health screen counts openings that did not finish.
- **After an install, each app that was still open can show Apple's keyboard once** ("no such plugin (uuid not found)" in that app's log), then ours again [ours,
  simulator, 3 of 4]. Ask when the last install was before looking for a crash. In tests, start the app anew after an install.
- A frozen main thread does not bring Apple's keyboard: the panel stays empty, also for 25 seconds, then ours comes [ours, simulator]. So look for what ends the
  process. `Crumbs` says how far a start got, `StallWatch` notes freezes: both are on the health page.
- **Never ask `UIPasteboard` anything on the main thread**, not even `changeCount`: with a Mac nearby it can take many seconds [others]. `PhoneClipboard` asks
  beside it, and `ClipboardWatch` decides what a late answer may still read.
- Count crashes by "Terminating app" in the simulator's log; the report files come up to a minute late. A crash in `ExtensionFoundation`
  (`___nsx_pingHost`) right after the extension was killed by force is iOS's own; see [docs/decisions.md](../../../docs/decisions.md) [ours].

## Touches

- **iOS does not deliver touches that land on fully transparent pixels** [iikb]. About a fifth of ours is gaps. Give the view
  under the keys a fill of at least 1 in 255 (`UIColor(white: 0, alpha: 0.004)`; 0.001 rounds to nothing), and test a tap in every gap [ours].
- Use one touch surface that finds the key itself, not a button per key. The nearest key gets the tap; no tap is lost.
- A second finger landing finishes the key still held (rollover), before the new key is chosen. Otherwise fast typing comes out
  in the wrong order [iikb].
- Letters are typed when the finger lifts; shift, delete and the layer keys act when it lands [iikb, as Apple's do].
- Handle `touchesCancelled`: it must not leave a key lit. A touch still on its key was a tap cut short, by the phone folding or an app coming
  up, and is typed, also when the thumb rolled a little. One that went far, or up from the bottom row, was a system gesture and types nothing
  [ours].
- **Every key that waits for its finger to lift is a letter in this sense**: return pressed before "o" comes before "o". And letters that landed
  while shift was down are capitals, whichever finger lifts first [ours: both were wrong].
- A slow press is not a hold. What a hold types first is the plain letter, except on a, i, s and t; and space that did not move the cursor is a
  space [ours].
- **What a key does can end every finger before the call returns**: emoji close the keys, a layer key changes them. End a finger first, then
  act, and look it up by its id afterwards, never by its place in the list. A key pressed at random in the middle of anything is the test
  (`anyKeyAtAnyMoment`) [ours: the emoji key crashed the keyboard].
- **A touch that no subview takes comes to us**, also between the buttons of a panel that covers the keys. Beside the emoji's delete it pressed
  the hidden return [ours].
- System gesture recognizers delay touches near the bottom and side edges [check on the Duo in each posture].

## The text field

- All we get is `textDocumentProxy`: insert, delete backward, move the cursor, and some text before and after it. Apple gives no
  maximum length for that text, and `textDidChange` receives nil [Apple].
- The host may report late, cut the text at a sentence, or repeat our own edit. Keep our own copy of the text around the cursor
  and a **ledger of the edits we made** (text before and after each). A report that matches the ledger is ours; anything else is
  the user or the app, and then the word in progress is dropped, never guessed [Lyklabord, azooKey].
- Double spaces and eaten letters come from exactly this. Write those tests first.
- **Nothing may keep the controller alive.** iOS makes a new controller each time the keyboard comes back, in the same process. One kept by its
  own view (a stored `target`) made iOS talk to freed objects, and the next opening crashed in `viewWillAppear` [ours, simulator].
- **iOS keeps the input view of every controller it has shown**, on 27.3 through its own cached traits, with all that is in it: 3 MB each time
  the keyboard came up, 27 to 60 MB after twelve. So the controller takes everything out of its input view in `deinit` [ours, simulator].
- **Volume**: `AVAudioSession.outputVolume` can only be read, and there is no call to set it [Apple]. What apps do is move the `UISlider` inside an
  `MPVolumeView`, which Apple does not support. Whether it works from a keyboard, and without Full Access: [check on the phone]. The simulator's has no
  slider. Reading it takes 46 ms the first time (simulator), so never on the main thread, and the knob starts where it was last. MediaPlayer is opened only once the knob is there, so others don't pay for it (`SystemVolume`) [ours].
- What a process shows for the first time is slow: ten SF Symbols took 125 ms, the first page of emoji 66 ms. Ask for them once off the main
  thread when typing pauses [ours, simulator].
- Read the proxy never after `viewWillDisappear`: it is torn down while the controller lives on, and reading it crashes [iikb].
- Respect the field: `keyboardType`, `returnKeyType`, `autocorrectionType`, `autocapitalizationType`, `textContentType`,
  `isSecureTextEntry`. No autocorrect in email, URL, number, one-time-code and no-autocorrect fields, and
  nothing learned, logged or counted there (`FieldTraits`).
- **An app can refuse letters or take them away** (a full field, a sent message). A correction made then deletes what was there before. The proxy
  shows our own edits at once, whether or not the app takes them, and `textDidChange` is not called for them. If the app made something else of
  them, the truth comes with a `textDidChange` 20 to 35 ms later [ours, measured, simulator 27.3]. A field that is empty by then refused
  the text; one that empties later was sent, and nothing may be put back into it.
  So nothing is replaced while the proxy shows another text than we think (`TypingEngine.makeSure`), and 0.3 s after a correction we look whether
  the app took it (`checkReplacement`). Delete after a return never brings a correction back: in a chat it would send [ours, tests].
- Delete removes a whole visible character (emoji, letters with marks), not one code point.
- iOS has no API for underlines in the host's text or for corrections beside the cursor [Apple 2017].
- `UILexicon` (`requestSupplementaryLexicon`) gives the user's text replacements and names from Contacts, without Full Access [Apple]. A name has
  the same letters on both sides, all others are replacements, and those can be made of signs ("@@") that no list of words finds [ours]. Its closure
  comes on another queue: where the main actor is the default, write `{ @Sendable lexicon in … }` and pass only strings on, or the keyboard
  crashes while it starts [ours].
- iOS may let the controller go while its view or the text's proxy is still asked for something. Never `unowned` [ours].

**Web pages teach nothing, since a private window can't be told from a normal one** [ours, iOS 27.3, Safari in the simulator: every trait the
same, in both, dark and light]. WebKit's "don't learn from this" is not public, and is only set for fields that once held a password. What tells a
page from an app, the same in Safari and in an app's `WKWebView`:

| | `autocorrectionType` | `keyboardAppearance` |
|---|---|---|
| Field on a page | always `.yes` or `.no` | always `.default` |
| UIKit, SwiftUI, Messages | mostly `.default` | always `.light` or `.dark` |

`FieldTraits` needs both, so an app that asks for autocorrection still teaches. Between two fields of a page iOS says `.default` to both for a moment, so
after a private field that counts as private still. Mail and other apps that write in a web view count as pages too. Look at both again on every new iOS: were pages to say light or dark, they would
teach, and no test of ours would see it.

## Globe key

- Show it when `needsInputModeSwitchKey` is true. It can change; read it on every layout pass [Apple].
- It must be a UIKit control that passes the real event to `handleInputModeList(from:with:)` for `.allTouchEvents`. A SwiftUI
  gesture that calls `advanceToNextInputMode()` loses the list on a long press [Apple].
- On the open, turned Duo, where Apple's keyboard may be split, iOS 27.2's switch to the next keyboard can end the app being typed in [iikb,
  Hex]. There we don't pass on the lift, so a tap opens the list, and never call `advanceToNextInputMode()`.
- `UITextInputMode.activeInputModes` can be read in the extension: `primaryLanguage == "emoji"` is Apple's emoji keyboard. No keyboard can be chosen by
  name, a tap goes to the next in the user's list: a button meant for one of them must not pass on the lift either, so that the list opens, unless that one is
  next: `textInputMode` is ours in `activeInputModes`, in the user's order. From Apple's emoji, ABC goes to Apple's letters when some are on, else back to ours [ours, simulator].
- **A list whose finger never left scrolls by itself**, as if the finger were held at its lower edge. A lift passed on later is ignored. An event of our
  own that says the finger moved, to the height of the list's middle and beside it, holds it still, and rows can be tapped [ours, simulator with 12
  keyboards].
- **`documentIdentifier` can be missing** once the field has gone, though Apple's header promises one: Swift then ends the process. Ask for it with
  `perform(#selector(getter:))` [ours, simulator, crash report].
- Stickers and Genmoji cannot be put in by a keyboard: `UITextDocumentProxy` is a `UIKeyInput`, and `insertAdaptiveImageGlyph` belongs to `UITextInput`
  [SDK 27.3].
- The app reads the user's list in order from `UserDefaults.standard`, "AppleKeyboards": "en_US@sw=QWERTY;hw=Automatic", "emoji@sw=Emoji", and another company's by
  its identifier alone (`PhoneKeyboards`). iOS adds a new one at the end. The order changes under Settings › General › Keyboard › Keyboards › Edit, and no
  public address opens that page: `openSettingsURLString` opens the app's own, with its switches under Keyboards [ours, simulator].
  Just after an install that row may be missing for a while. Later the same simulator stayed at the front of Settings, though Settings had the right address
  in its log: say where the switch is in words too. [phone: check]
- A `UITextContentType` of our own reaches the extension: that is how the app says that a field is for practice (`UITextContentType.practice`). A text's
  caret in SwiftUI (`TextSelection`) may still point into a longer text from before: asking where that is ends the app [ours, simulator].

## Size

- On iOS 27 the system draws a round gray panel around our view, 7 points wider on each side when folded (452 of 466). **Nothing we draw outside
  our view shows**, not even with `clipsToBounds` off on every view above it, so the panel keeps its color. Leave our background clear and lay
  the keys on it [ours, simulator].
- **An app cannot draw over an open keyboard**, not with a window of its own at any level. What should pass into the real one has to end exactly where that comes up, and
  fade once it is drawn: on the open phone it has 16 points under it and 11 above it inside iOS's gray. While the extension loads, iOS shows a gray strip along the bottom
  [ours, simulator].
- `UIView.performWithoutAnimation` around `becomeFirstResponder` and `resignFirstResponder` leaves out iOS's slide [ours, simulator].
- The height comes from the Auto Layout constraints of what is inside the input view. Do not set a frame. iikb found a plain
  height constraint on the input view ignored; Apple's documentation says to use one. [check]
- Nothing can be drawn above the keyboard's top edge [Apple 2017]. Without a suggestion bar the top row's pop-up opens beside the key, or the
  thumb hides it.
- Width is the system's. On the Duo it changes while the keyboard is on screen, when the phone folds. Never read `UIScreen`.

## Memory

- Apple gives no number and says it varies by model [Apple]. Projects report kills at 48 to 66 MB, and Hex 131 to 177 MB on newer
  phones. **Read `os_proc_available_memory()` on the phone at launch and write it down**, instead of trusting any of these.
- Our budget: 40 MB in normal use, whatever the phone allows. The iPhone Duo allows 176 MB [ours, phone].
- **One process holds a keyboard for each app somebody typed in, and none of them goes when its app does.** With pictures and a light each, a few apps
  took us from 45 to 119 MB, then the process ended while somebody typed, with no crash report [ours, phone; the second keyboard counted in the
  simulator with `heap`]. Only the keyboard that is seen keeps its pictures (`KeyboardView.rest`), and draws them again when its app is back. In
  one app nothing grows, however often it opens: look for this with two, and by folding.
- **iOS also makes keyboards that it never shows, and keeps them** (`viewDidLoad` and a layout at the size of the screen, never `viewWillAppear`), as when the
  phone is folded [ours, simulator]. So nothing is drawn, no thread or Metal starts and nothing connects before `viewWillAppear`; only the height is set. Count all
  that were made: the health page counted those that were shown, said 1, and we looked elsewhere. When the memory before the first picture of a new
  keyboard (`words`) is high, others are still there.
  They are in a window, in an active scene, so `window != nil` says nothing about being seen. A keyboard that draws itself without `viewWillAppear`
  must not count as seen until it is touched, or it stays so for good [ours: a safety net for blank keyboards did that]. And whatever wakes a keyboard has to
  go through all of `viewWillAppear` before a letter is typed: until the field is read, a private one looks ordinary [ours, found in review].
- **What all keyboards of the process share must not know anything of one of them.** The words were read once for all, and held the places of the keys: a hidden
  keyboard, laid out at 466 points when the phone was folded [ours, simulator's log], moved the keys under the one in use, and most words came out wrong until that one laid out its
  keys again [ours, simulated typing]. No test had two keyboards. Test whatever is shared with two that are laid out differently, and with one laid out in the middle of a word.
- iOS gives our window only the width of our keys and adds the margin at the side itself: 7 points closed, 75 open [ours, simulator]. A wrong margin can't be seen
  from inside.
- A keyboard can change the phone's volume by moving the slider inside `MPVolumeView`. iOS shows its own sign too [ours, phone, with Full Access; without
  it not tried].
- What connects to a part of the phone (haptics engine, `MPVolumeView`, Metal's queue and pipelines) is made once for the process and handed on, never by
  the controller. The simulator has no haptics and doesn't count graphics. The health page has the memory at the first and the last opening, and how
  many keyboards there are: read it after each install.
- iOS can warn a hundred times a second. Write nothing to a file for each, and answer once a second at most: what is dropped and drawn again
  each time takes more memory than it gives.
- **iOS writes no report when it ends a keyboard for its memory.** So the keyboard writes a note at the first warning (`Health.Shortage`): how much, for
  what (`vm_region_recurse_64`, by kind), what was open. Ask for the file that the health page shares first (`Tools/read-health` reads it), not for the phone's logs.
- **Never end the process ourselves, not even hidden.** When it ended twice within seconds while nobody saw it, iOS showed Apple's keyboard from then
  on [ours, simulator, iOS 27.3]. An own process that is killed while hidden may be why Apple's keyboard sometimes comes up instead.
- A thread with a run loop of its own needs an `autoreleasepool` around each turn and each callback, or what Metal leaves there can stay.
- With less than 36 MB left the light doesn't start, and a warning with less than 28 takes it away: a pressed key brightens instead.
- **Emoji drawn as text stay in memory**, 112 KB each, with a font nobody can empty: scrolling through them took us to 102 MB. Draw them with a
  copy of the font and let it go after a few [Hex, ours, simulator].
- Word lists are memory-mapped files, never parsed into dictionaries. No large images. Core ML with `.cpuAndNeuralEngine`; a model's
  first load in a process costs more than the ones after it [Hex].
- Read the words after the keys are shown, off the main thread, once per process [ours].
- On `didReceiveMemoryWarning` drop caches and the model first. Typing must go on without them.
- The process outlives the keyboard: hiding it does not end it [Apple]. Stop display links and timers in `viewWillDisappear`.

## Full Access (`RequestsOpenAccess`)

| | Without | With |
|---|---|---|
| Typing, suggestions, learning in the extension's own container | yes | yes |
| Reading the App Group | yes [Apple] | yes |
| Writing to the App Group (statistics and heat map shown in the app) | no [Apple] | yes |
| Haptics | no [iikb] | yes |
| Network | no [Apple] | yes, used only for dictation in the cloud, when somebody chose it |
| Key clicks (`playInputClick`) | [check]: Apple's 2017 guide says no | yes |

- **Clipboard**: `UIPasteboard` gives a keyboard nothing without Full Access. With it, iOS asks the person before each reading, until "Paste from
  Other Apps" in the app's page in Settings is on Allow. The answer is noted under the app, not the extension. The number of changes, the types and
  `hasStrings` can be read without a question. Nothing says which of the two it is, so we tell by the time: what comes back in half a second was
  not asked. `string` stops the keyboard for as long as the question is up: load from `itemProviders` instead [ours, simulator 27.3; there the
  question can't be shown and counts as no].
- To see it in the simulator: `simctl pbcopy` leaves the clipboard empty, `agent-device clipboard write` works [ours].
- `RequestsOpenAccess` is true since haptics, and since the app shows what was learned.
- What the keyboard keeps is written to the shared container when it can be, to its own when not (`KeptFile`). The copy that was saved most often
  by the keyboard is the one that counts, never the one with the newest date: the app may have changed an old one.
- The app can't reach the keyboard's own container, nor what the keyboard has in its hands. To delete everything it counts up in the settings,
  and every copy from before counts as gone. To delete one word it notes that in the shared copy, and the keyboard does the same to its own.
- Both containers go into backups by default [Apple]. What was typed must not leave the phone, so `KeptFile` marks its files
  `isExcludedFromBackup`, after each write, since an atomic write makes a new file.
- **Everything important must work without it.** Check `hasFullAccess` each time the keyboard appears; it can change.
- The container of an App Group can be nil (wrong signing). Every read on the way to showing keys has a fallback.
- The extension's only networking code is `ElevenLabs.swift`. That is a promise to the user that anybody can check in the source, and `PromiseTests`
  does. It gets sound, a key, the names of the languages, and to clean them up the words that came back for that sound. Nothing that was typed. A key that begins with `sk-or-` goes to OpenRouter with the sound, any other to
  ElevenLabs, never both, and what is no key of either to nobody.
- What a language model gives back is checked before it is written (`CleanUp.keeps`): it may answer, translate or stop halfway, whatever it was told. If in doubt, or if it takes too
  long, the words stay as they were heard. No check finds every wrong answer, so what was heard is one tap away (`EditHistory.divide`). In one line: a new line sends the message in some fields.
- A key for a service is in the Keychain (`ServiceKey`), never in the settings: those are a plain file that goes into backups. The App Group's name works as the
  Keychain's access group, so the app writes it and the keyboard reads it, with no entitlement of its own [ours, simulator 27.3; on the phone: check].
- A cloud that refuses or doesn't answer: the model on the phone writes the words, if it was downloaded and 60 MB are free, and a refused key is told after them. Otherwise the
  sound waits in memory for another tap.
- `URLSession`: a task made in a session that was closed raises an exception that Swift can't catch, and the keyboard is gone in every app. So nothing closes it by
  hand: its owner is a class, and closes it when the last question has let go.

## Microphone

Apple's guide says keyboards have none [Apple 2017], and iOS refuses to record from one directly. Hex does it on iOS 26 and later: a hidden
`WKWebView` records with `getUserMedia` under the app's own microphone permission, and Apple's speech recognition turns it into text on the phone
(`ios/HEXKeyboard/KeyboardWebCapture.swift`, `KeyboardLocalDictation.swift`, `ios/docs/dictation.md`). It needs 32 MB free to begin, and Lockdown
Mode turns it off.

So does ours (`Keyboard/Microphone.swift`, needs Full Access): it works on the phone, asks nothing in the keyboard, and the app has to have the permission. App and
extension both need `NSMicrophoneUsageDescription`. The first start takes a second or two, since the page has to load, and later ones 0.1 s: one must see when it
begins to hear. The page is kept while the keyboard is open. The simulator hears only a tone: a `sentence.pcm` in the App Group (16-bit, 16 kHz) is read in its place.

- `Dictation` (package) decides, `Dictator` (extension) does, `DictationStage` shows. Every answer carries the round it was asked in, since a page, a model and a
  reader can each answer after somebody cancelled.
- What was said is written as pasted text is: nothing is learned from it. Never in a private field, and never in another one than it began in.
- The first opening takes a second or more, and tests that hear something at once don't see what goes wrong after it: the blocks counted that time as
  owed, and threw away all that was said. Try it with the keyboard just started, too.
- Another sound can take the microphone away for good [Hex]. The page looks after itself (`heal`) and Keyboard health counts it. Not yet seen on our phone.
- `SpeechReader` needs `Expected`: the chosen languages, their words, and `Keyboard/Speech` with a sentence in each (a new language needs one there). Numbers in `docs/decisions.md`.
- Letting only some pieces through can leave no way on: the model is sure of a Cyrillic letter, everything else is hopeless, and there is no reading left. "Nothing here" always stays.
- A reading of nothing is always the surest one. Readings that began differently can't be compared by their probability alone: each letter has to count.
- **The page gets the microphone as it is, and that may be quiet.** Turn the sound up before a model reads it (`SpeechReader.evened`), and measure with quiet recordings that
  have silence around the words: loud ones hid for a day that one Romanian word in six was wrong. Turned up, a silence becomes "Thank you.", also the one after the last word of
  a long dictation: ask `VoiceDetector.hasVoice` about each part.
- `VoiceDetector` tells when somebody stops. Loudness alone missed the voice in most noisy recordings. Without its file dictation ends only with a tap.
- A half-finished `UIVisualEffectView` blur (`Haze`) has to be stopped before it goes. Its mask must be a view.

Which recognizer, measured on the Mac with one clip of each sentence of FLEURS' dev part (147 Romanian, 150 English, people reading), words wrong:

| | Romanian | English | Size |
|---|---|---|---|
| Parakeet Ultra (CC BY 4.0) | 10.4 % | 6.0 % | 633 MB |
| Parakeet Redux | 11.0 % | 7.2 % | 214 MB |
| Parakeet v3 | 13.6 % | 7.0 % | 469 MB |
| Apple's `DictationTranscriber`, told the language | 19.5 % | 14.8 % | in iOS |

Numbers written as digits count as wrong for all. Two languages in one sentence: 24 sentences by two computer voices, about a quarter of the words wrong with
each Parakeet, but the voices change abruptly there: real speech has to show it. In the keyboard Hex measured a peak of 66 to 96 MB with a model loaded, which
itself lies in the Neural Engine's memory [Hex, iPhone 17 Pro].
