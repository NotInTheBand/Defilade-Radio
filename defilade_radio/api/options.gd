extends RefCounted
## Looks through the options of a call. Whatever is unknown or of the wrong kind is left out and named, and nothing of it reaches the engine.

const NUMBER := "a number"
const TEXT := "a text"
const YES := "true or false"
const PLACE := "a Vector3"
const OFTEN := "a number or true"


## `known`: name -> [kind, usual, least, most] or [TEXT, usual, [allowed]]. `tell`: (text). Always gives all names. `also`: names that the call looks at itself.
func read(call_: String, given: Variant, known: Dictionary, tell: Callable, also := []) -> Dictionary:
	var out := {}
	for name_ in known:
		out[name_] = known[name_][1]
	if not given is Dictionary:
		if given != null:
			tell.call("%s: the options have to be a Dictionary." % call_)
		return out
	for name_ in given:
		if not known.has(name_):
			tell.call("%s: there is no option \"%s\". It knows: %s." % [call_, str(name_).left(40), ", ".join(also + known.keys())])
			continue
		var kind: Array = known[name_]
		var value: Variant = given[name_]
		if (value is float or value is int) and (kind[1] is float) and float(value) == kind[1]:
			out[name_] = kind[1]           # the usual one may lie outside of the range, such as -1 for "chance"
		elif kind[0] == OFTEN and value is bool and value:
			out[name_] = true
		elif kind[0] in [NUMBER, OFTEN] and (value is float or value is int) and is_finite(value):
			out[name_] = clampf(float(value), kind[2], kind[3])
			if out[name_] != float(value):
				tell.call("%s: \"%s\" goes from %s to %s, so %s became %s." % [call_, name_, kind[2], kind[3], value, out[name_]])
		elif kind[0] == TEXT and value is String:
			if kind.size() > 2 and not value in kind[2]:
				tell.call("%s: \"%s\" can't be \"%s\", only: %s." % [call_, name_, value.left(40), ", ".join(kind[2])])
			else:
				out[name_] = plain(value)
		elif kind[0] == YES and value is bool or kind[0] == PLACE and value is Vector3 and value.is_finite():
			out[name_] = value
		else:
			tell.call("%s: \"%s\" has to be %s." % [call_, name_, kind[0]])
	return out


## Text from a mod, fit to be shown: one line, not endless, nothing that turns the writing round.
static func plain(text: Variant, most := 100) -> String:
	var out := ""
	for letter in str(text).left(most * 4):
		var code := letter.unicode_at(0)
		if code >= 32 and not (code >= 0x7f and code < 0xa0) and not (code >= 0x200b and code <= 0x200f) and not (code >= 0x2028 and code <= 0x202e) and not (code >= 0x2060 and code <= 0x206f) and code != 0xfeff:
			out += letter
		if out.length() >= most:
			break
	return out.strip_edges()
