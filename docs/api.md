# Every call of Radio's API

Version 1.1. **Draft, 28 December 2026: Radio isn't published yet.** Made from [api.json](api.json) by `dev/api/guide.py`, so change it there. Begin with [quick-start.md](quick-start.md).

No call ever stops your mod. What can't be done gives `null`, `false` or 0, and `radio.last_problem()` says why. Every signal comes without arguments. Numbers outside of their range are brought back into it, and what is unknown is left out; both are named in DefiladeSE's log.

- [Finding Radio](#finding-radio)
- [radio](#radio)
- [A sound](#a-sound)
- [What plays](#what-plays)
- [A takeover](#a-takeover)
- [A station](#a-station)
- [A list of songs](#a-list-of-songs)
- [A station without code](#a-station-without-code)
- [Codes](#codes)

## Finding Radio

Through DefiladeSE's events, in the window's process.

| Event | | With it | |
| --- | --- | --- | --- |
| `defilade_radio_connect` | you send it | `{"api": api, "version": 1}` | Asks for the radio. The answer is written into the Dictionary you sent, and is there when `emit` returns. May also hold `"needs": ["music"]`, the parts you can't do without, and `"debug": true`, so that every mistake is written into the log and not only the first 20 in a minute. |
| `defilade_radio_here` | you hear it | `{"version", "minor"}` | Radio has started, perhaps after your mod, or again. Connect now. |
| `defilade_radio_gone` | you hear it | `{"version", "minor"}` | Radio was switched off or is being reloaded. What you hold stays harmless and does nothing. |

In your Dictionary afterwards:

| Field | |
| --- | --- |
| `radio` | The object with all calls, or null. |
| `why` | "" or why there is none: a code from the list below. If it isn't in the Dictionary at all, nobody answered: Radio is missing or off. |
| `version_there` | The API's version in this Radio. |
| `minor_there` | And its minor number. |
| `radio_version` | The mod's version, to show to the player. |

Parts for `needs` and `has`: `sounds`, `voices`, `noises`, `places`, `chimes`, `music`, `widget`, `stations`.

## radio

What you get when you connect, one for each mod. **Keep it in a variable of your mod:** once nobody holds it, everything it began ends.

- signal `closed`: Radio is gone, or your connection was ended.
- signal `volume_changed`: The player moved a volume. Radio applies it by itself, so few mods need this.

### `is_open()` → bool

Whether it still works.

### `info()` → Dictionary

`{"version", "minor", "radio_version", "parts"}`, or `{}` without Radio.

### `has(part)` → bool

Whether this Radio has a part.

### `last_problem()` → String

Why the last call did nothing, as a code, or "".

### `volume(kind)` → float

What the player hears of `"music"`, `"voices"`, `"noises"`, `"sounds"` or `"signals"`, 0 to 1. Only for a mod that shows it: Radio has applied it already.

### `load_sound(file, options = {})` → sound

A file inside of your mod's folder, such as `"sounds/rain.ogg"`. Always gives a sound, which may be used at once, before it has been read.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `gain` | a number, -24 to 12 | 0 | Decibels louder or softer. |
| `from` | a number, 0 to 36000 | 0 | Second at which it begins. |
| `to` | a number, 0 to 36000 | 0 | Second at which it ends. 0 is the end of the file. |
| `seconds` | a number, 0 to 36000 | 0 | How long it is heard, if you know. A list of long songs then begins as soon as its first song is read, not all of them. |
| `now` | true or false | false | Read it at once, in this picture. Only for a short sound that has to be there now. |
| `title` | a text | "" | What the player reads when it is music. Usually the file's name. |
| `artist` | a text | "" | Who made it, beside the title. |

### `load_bytes(bytes, options = {})` → sound

The same from the bytes of a file, a `PackedByteArray`. For many long songs you may give a function instead that reads and returns the bytes. It runs beside the game, perhaps several times: it may touch nothing but the file, and it has to come to an end.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `gain` | a number, -24 to 12 | 0 | Decibels louder or softer. |
| `from` | a number, 0 to 36000 | 0 | Second at which it begins. |
| `to` | a number, 0 to 36000 | 0 | Second at which it ends. 0 is the end of the file. |
| `seconds` | a number, 0 to 36000 | 0 | How long it is heard, if you know. A list of long songs then begins as soon as its first song is read, not all of them. |
| `now` | true or false | false | Read it at once, in this picture. Only for a short sound that has to be there now. |
| `title` | a text | "" | What the player reads when it is music. Usually the file's name. |
| `artist` | a text | "" | Who made it, beside the title. |

### `check_bytes(bytes)` → Dictionary

Looks through a sound without playing it: `{"why", "kind", "seconds", "rate", "channels"}`. `why` is "" for a good one, or a sentence.

### `say(sound, options = {})` → playing

Somebody says something. Each mod has one voice: a new one ends the one before. Music and sounds get softer meanwhile, by themselves.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `by` | one of `near`, `radio`, `shout`, `thought` | near | `near` is plain, `radio` sounds like a field radio, `shout` and `thought` are louder and softer. |
| `from` | a number, 0 to 36000 | 0 | Begin at this second. |
| `pauses` | true or false | false | Waits while the battle is paused. |
| `loudness` | a number, 0 to 1 | 1 | Of what the player has set. |

### `play(sounds, options = {})` → playing

Anything else: a click, rain, a siren in a town. One sound, or an Array of them that play one after the other. At most 16 are heard at a time, the quietest wait.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `loudness` | a number, 0 to 1 | 1 | Of what the player has set. |
| `fade` | a number, 0 to 600 | 0 | Seconds until it is that loud. |
| `at` | a Vector3 | none | Where it is. Without it, it is everywhere. |
| `radius` | a number, 0 to 100000 | 0 | Metres around `at` in which it is as loud as at `at` itself. |
| `reach` | a number, 1 to 100000 | 200 | Metres from there until nothing is heard any more. |
| `repeat` | a number or true, 1 to 1000 | 1 | How often, or `true` for until you stop it. |
| `shuffle` | true or false | false | Several sounds in another order each time. |
| `one` | true or false | false | One of the sounds each time, not all of them. |
| `pause` | a number, 0 to 36000 | 0 | Seconds of silence between two of them. |
| `pause_up_to` | a number, 0 to 36000 | 0 | With it, the silence is as long as chance wants, from `pause` to this. |
| `seed` | a number, from 0 | -1 | The same number gives the same order and silences on every PC. -1: chance. |
| `pauses` | true or false | false | Waits while the battle is paused. |
| `starts` | a number, from 0 | -1 | The second of your `clock` at which it began, for a player who joins late. -1: now. |
| `speed` | a number, 0.8 to 1.25 | 1 | Since 1.1. 1.25 is a quarter faster and higher, 0.8 a fifth slower and lower, so that ten steps out of three files don't sound alike. It is over sooner or later with it. An older Radio leaves it out and names it in the log. |

### `chime(kind, urgent = false)` → bool

A short tone of Radio's own: `"new"`, `"done"`, `"failed"` or `"ask"`. Never two within a second, except with `urgent`.

### `clock(seconds)`

Only for a mod with a battle time of its own: call it in every step. What has `pauses` then waits while this stands still, and `starts` counts by it. Without it, `pauses` follows the pause of the game.

### `listen_from(where)`

From where sounds with a place are heard, if not from the game's camera: a function that gives `{"at": Vector3, "high": metres above it}`, or null for nowhere. Radio calls it in every picture, so it may follow somebody who walks, and should be quick. Without `side`, nobody hears whether a sound is left or right. Since 1.1 it may also give `"side": true`: left and right are as on the screen then, and `"wide"` is how many metres away a sound comes fully from one side (1 to 10000, usual 60, about 15 for somebody on foot). An older Radio leaves both out. Without an argument the camera counts again.

### `stop_all(fade = 0.0)`

Ends all voices and sounds that your mod began. Not the music of `take_over`.

### `close()`

Ends everything at once. Call it in `_mod_unload`. To go on, connect again.

### `noises(text, options = {})` → sound

A sound that talks this text in short noises, as in an old game, to give to `say`. Ready at once. Null for a text without a letter.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `kind` | one of `blip`, `soft`, `mumble`, `gruff`, `squeak`, `robot`, `teletype`, `whisper` | "" | Which noise. Without it, `who` decides. |
| `pitch` | a number, 50 to 200 | 0 | 100 is usual, 50 is low, 200 is high. 0: `who` decides. |
| `who` | a text | "" | A name. The same name always gets the same voice. |
| `by` | one of `near`, `radio`, `shout`, `thought` | near | As in `say`. Give both the same. |
| `seconds` | a number, 0 to 600 | 0 | The text has to be done after this time. 0: as long as it takes. |

### `noise_times(text, seconds = 0.0)` → PackedFloat32Array

When each letter should appear, in seconds, so that text and noises go together.

### `prepare_noises(options = {})`

These noises will be needed soon. They are made bit by bit, so that the first line doesn't hold up a picture.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `kind` | one of `blip`, `soft`, `mumble`, `gruff`, `squeak`, `robot`, `teletype`, `whisper` | "" | Which noise. Without it, `who` decides. |
| `pitch` | a number, 50 to 200 | 0 | 100 is usual, 50 is low, 200 is high. 0: `who` decides. |
| `who` | a text | "" | A name. The same name always gets the same voice. |
| `by` | one of `near`, `radio`, `shout`, `thought` | near | As in `say`. Give both the same. |
| `seconds` | a number, 0 to 600 | 0 | The text has to be done after this time. 0: as long as it takes. |

### `noise_voices(people)` → Dictionary

Voices for several people, so that no two sound alike. Give `{"anna": {}, "ben": {"kind": "robot"}}`, get `{"anna": {"kind", "pitch"}, ...}`.

### `take_over(options)` → takeover

Asks the player whether your music may play in place of theirs. For a mission. Don't wait for the answer: steer at once, and your music goes on unheard until there is a yes.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `title` | a text | "" | Needed. What the player reads in the question, such as the mission's name. |
| `lists` | a Dictionary |  | Your music: `{"quiet": ["music/a.ogg", sound], "fight": {"songs": [...], "shuffle": true}}`. See "A list of songs". Without a song that can be played nobody is asked, and `take_over` gives null. A list without any, `{"none": []}`, is silence. |
| `music` | true or false | true | false: only the widget is meant, not the music. |
| `hide_widget` | true or false | false | Asks to hide the radio on the screen, too. The player's key (J, if they haven't changed it) brings it back at any time. |
| `own_question` | true or false | false | You show the question in your own window, such as a briefing, and pass the answer on with `reply`. Then Radio doesn't ask as well. |

### `add_station(options)` → station

A station of your own on the player's dial. It asks for nothing, because nobody has to tune in. At most 10 for each mod. Without any code: see "A station without code".

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `name` | a text | "" | Needed. What stands on the dial. |
| `songs` | an Array |  | Needed. Up to 100: a file, a sound, or `{"file", "title", "artist", "gain", "from", "to"}`. A file is only read once somebody listens. |
| `dial` | a number, 30 to 87.5 | 0 | The place you would like, in steps of 0.5. If it is taken, the station gets the next free one. 0: anywhere. |
| `mission` | a text | "" | The title of the mission it belongs to. Then the player sees that it goes away with it. |
| `shuffle` | true or false | false | In another order each time. |

### `rest(on)`

The player's own music waits, for a film or while somebody listens to something in your window. Say `rest(false)` afterwards. The player can go on with their music at any time.

### `make_room(what)` → bool

The radio is in the way of your own window. `true`: your window fills the screen, and the radio stays away until `make_room(false)`. Or an Array of up to 8 `Rect2`, in pixels of the screen, that have to stay free: the radio then stands somewhere else. The music goes on, and the player's key brings a hidden radio back. A mission that wants it hidden asks with `hide_widget` instead.

## A sound

From `load_sound`, `load_bytes` and `noises`. Give it to `say`, `play`, `take_over` and `add_station`, also before it is ready and as often as you like.

- signal `ready`: It has been read, or can't be. Ask `why()`.

### `is_ready()` → bool

It can be played.

### `is_loading()` → bool

It is still being read.

### `why()` → String

Why it can't be played, as a code, or "".

### `seconds()` → float

How long it is heard. Until it is ready, what you said with `seconds`, or 0.

### `kind()` → String

`"ogg"`, `"mp3"`, `"wav"` or `"qoa"`, by what is in it.

## What plays

From `say` and `play`. You don't have to keep it.

- signal `finished`: Once, however it ended: by itself, by `stop`, by the next voice, or because Radio is gone.

### `is_playing()` → bool

It goes on, also while it is still being read, waits for the battle, or is too far away.

### `is_heard()` → bool

It can be heard right now.

### `at()` → float

Seconds into a voice. -1 for anything else.

### `stop(fade = 0.0)`

A voice stops at once.

### `set_loudness(value, fade = 0.0)`

0 to 1, for a sound from `play`.

### `move_to(place)`

Where a sound with `at` is now. Call it about once a second, it glides there.

## A takeover

From `take_over`. **Call everything at once, without asking for the answer first.** Until a yes and after a no the music goes on unheard, so a later yes finds it where it should be. One for each mod: a new one ends the one before. Of several mods, one after the other has its turn.

- signal `changed`: Another answer. Ask `answer()`.
- signal `song_changed`: Another song, or silence. Ask `playing()`.

### `answer()` → String

`"waiting"` (another mod has its turn), `"asking"`, `"yes"`, `"no"` or `"over"`. No answer counts as no. The player can change their mind at any time.

### `by_setting()` → bool

Whether the answer is the player's setting for every mission, so nobody was asked this time. An editor can then say why its maker hears nothing.

### `is_heard()` → bool

Whether your music can be heard now.

### `hides_widget()` → bool

Whether the radio is hidden for you now.

### `reply(yes)` → bool

Only after `own_question`: what the player pressed in your window. Counts once, while `answer()` is `"asking"`. Never call it by yourself. Where the player has just taken the radio back for the third time or more, a yes counts for nothing for a minute. The same goes for `rest` and for hiding the radio, each by itself.

### `play(list, options = {})` → bool

Plays one of your `lists` in place of what played before. A list that plays already goes on, also with another `seed`: call `stop` first to begin it anew.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `fade` | a number, 0 to 60 | 2 | Seconds for the change. |
| `after` | true or false | false | Only at the end of the song that plays. |
| `back` | true or false | false | Once, and then back to the list that played before. |
| `seed` | a number, from 0 | -1 | The same number gives the same order on every PC. -1: chance. |
| `turn` | a number, 0 to 99 | 0 | With which song a list begins that isn't shuffled, counted from 0. |
| `gone` | a number, 0 to 360000 | -1 | It was asked this many seconds ago, for a player who joins late. -1: now. |

### `next(options = {})` → bool

The next song, or what waits for the end of this one.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `fade` | a number, 0 to 60 | 2 | Seconds for the change. |
| `gone` | a number, 0 to 360000 | -1 | It was asked this many seconds ago, for a player who joins late. -1: now. |

### `stop(options = {})` → bool

Silence, also for the player's own radio. To let that play, use `lend`.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `fade` | a number, 0 to 60 | 2 | Seconds for the change. |
| `gone` | a number, 0 to 360000 | -1 | It was asked this many seconds ago, for a player who joins late. -1: now. |

### `set_loudness(value, options = {})` → bool

0 to 1 of what the player has set, never louder.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `fade` | a number, 0 to 60 | 2 | Seconds for the change. |
| `gone` | a number, 0 to 360000 | -1 | It was asked this many seconds ago, for a player who joins late. -1: now. |

### `lend(on = true, options = {})` → bool

The player's own radio plays for a while, your music goes on unheard. `false`: you are back. Meanwhile a `play` with `back` is heard once, and then the player's radio goes on.

| Option | Kind | Usual | |
| --- | --- | --- | --- |
| `after` | true or false | false | Only at the end of the song that plays. |

### `widget(how)` → bool

`"shown"`, `"hidden"` (only with `hide_widget`) or `"locked"`: no next song and no turning. The volume and "Take back" always work. Without it, a player who turns the knob takes the radio back, and `answer()` is `"no"`.

### `change_list(list_name, list)` → bool

Puts another list in the place of one, or adds one. If it plays, it goes on where it is. For editors.

### `near_end(song, seconds = 4.0)` → bool

To the last seconds of a song of the list that plays, to hear how it goes on. `song` is its `place` in `playing()`. For editors.

### `playing(pauses = false)` → Dictionary

`{"list", "song", "place", "title", "at", "seconds", "since", "rests"}`, also while it isn't heard. `song` counts from 0 in your list, `place` in the order they play now, and `since` is how long the list has played. `{}` is silence. With `true` you also get it in a pause between two songs: then it is about the song that comes, and `rests` says in how many seconds.

### `end()`

The mission is over. The player's radio goes on where it was.

## A station

From `add_station`.

- signal `removed`: It is gone, by you or with Radio.

### `is_there()` → bool

Whether it is on the dial.

### `remove()`

Takes it off the dial.

## A list of songs

An Array of songs, or a Dictionary with `"songs"` and these. A song is a file, a sound, or `{"file", "title", ...}` with the options of `load_sound`.

| Field | Kind | Usual | |
| --- | --- | --- | --- |
| `shuffle` | true or false | false | In another order each time. |
| `once` | true or false | false | Once through, then silence. |
| `loudness` | a number, 0.01 to 1 | 1 | Of what the player has set. |
| `fade` | a number, 0 to 60 | 0 | Seconds in which one song goes over into the next. |
| `pause` | a number, 0 to 3600 | 0 | Seconds of silence between two songs. |

## A station without code

`radio_station.json`, at most 256 KB. Beside your `mod.json`. The fields are those of `add_station`, and `"format": 1`.

```json
{
  "format": 1,
  "name": "Example station",
  "dial": 71.5,
  "songs": [
    { "file": "music/first.wav", "title": "The first one", "artist": "Nobody" },
    "music/second.wav"
  ]
}
```

## Codes

| Code | |
| --- | --- |
| `closed` | Radio or your mod's connection is gone. Connect again when `defilade_radio_here` comes. |
| `wrong_value` | Something you gave has the wrong kind, or a name that doesn't exist. The log says which. |
| `wrong_request` | `connect` without your own `api` or a version, or a call without something it needs, such as a title or, for `take_over`, a song that can be played. The log says what. |
| `radio_too_old` | Only for `why`: this Radio doesn't know the version or a part in `needs`. The log names it, in case it is only misspelled. |
| `no_screen` | Only for `why`: this process has no window, such as the one that works out a battle. Nobody would hear anything. |
| `bad_path` | The file isn't named as one inside of your mod's folder. |
| `wrong_kind` | Neither .ogg, .mp3, .wav nor .qoa, by its name or by what is in it. |
| `no_file` | It isn't there or can't be read. |
| `too_large` | More than 100 MB, or a text of more than 2,000 letters. |
| `damaged` | It can't be played, or isn't an ordinary sound. |
| `no_sound` | `say` or `play` got no sound. |
| `too_many` | 120 sounds go on already, or there are 10 stations of your mod. Mostly a call that runs in every frame. |
| `nothing_to_say` | A text without a single letter, for `noises`. |
| `over` | This takeover has ended. |
