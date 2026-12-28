extends Node
## Work that takes too long for a picture (files, looking through songs), one after the other on another core.
## `then` is called with the result in a later picture, never after `let_go`.

var _waiting := []                   # [job, then]
var _id := -1
var _then := Callable()
var _got := []


## Without `then` it is something to write, and that is still done when the mod is switched off.
func run(job: Callable, then := Callable()) -> void:
	_waiting.append([job, then])
	_next()


func _next() -> void:
	if _id >= 0 or _waiting.is_empty():
		return
	var one: Array = _waiting.pop_front()
	var job: Callable = one[0]
	var got := []
	_got = got
	_then = one[1]
	_id = WorkerThreadPool.add_task(func() -> void: got.append(job.call()))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_seconds: float) -> void:
	if _id < 0 or not WorkerThreadPool.is_task_completed(_id):
		return
	WorkerThreadPool.wait_for_task_completion(_id)
	_id = -1
	var then := _then
	var out: Variant = _got[0]
	_next()
	if not then.is_null():
		then.call(out)


# Also when nobody said so: a job may not outlive this node.
func _exit_tree() -> void:
	let_go()


func let_go() -> void:
	if _id >= 0:
		WorkerThreadPool.wait_for_task_completion(_id)
		_id = -1
	for one in _waiting:
		if one[1].is_null():
			one[0].call()
	_waiting.clear()
	set_process(false)
