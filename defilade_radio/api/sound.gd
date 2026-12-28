extends RefCounted
## One sound that a mod has handed over. It is read and looked through beside the game, so it isn't ready at once, but it can be given
## to every call right away.

signal ready

const LOADING := 0
const GOOD := 1
const BAD := 2

var _state := LOADING
var _why := ""
var _seconds := 0.0
var _kind := ""
var _file := ""                      # where it is read from again, if it had to leave the memory
var _bytes := PackedByteArray()
var _reader := Callable()            # gives the bytes, if the mod reads them itself
var _clip := {}                      # gain, from, to
var _title := ""
var _given := ""                     # what the log calls it: the file as the mod wrote it
var _artist := ""
var _n := 0                          # of the mod


## Whether it can be played.
func is_ready() -> bool:
	return _state == GOOD


## Whether it is still being read.
func is_loading() -> bool:
	return _state == LOADING


## Why it can't be played, or "". One of the codes in docs/api.md.
func why() -> String:
	return _why


## How long it is heard. Until it is ready, what you said with "seconds", or 0.
func seconds() -> float:
	return _seconds


## "ogg", "mp3", "wav" or "qoa", by what is in it and not by its name. "" until it is ready.
func kind() -> String:
	return _kind
