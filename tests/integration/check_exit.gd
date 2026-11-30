## Ends a scenario check without leaking audio at exit.
## A check that quits on the frame a sound starts (a boss death sting, the run
## win music) leaves that playback in the AudioServer mix list, and the engine
## reports «resources still in use at exit» for the stream. run_checks.sh counts
## that as a leak and the check goes red although nothing in the game leaked.
##
## A fixed short wait was not enough on a loaded CI runner: the mix thread of
## the dummy driver had not dropped the stopped playbacks yet, or a pending
## timer (a quantized stinger, a music fade) started a player again inside the
## wait, and the leak gate went red at random (mus_swamp*.ogg, amb_swamp.wav,
## OggPacketSequencePlayback). quit() now:
## 1. turns off processing of the whole tree and closes the Audio autoload and
##    its music (`closed`), so no script or delayed cue starts audio again;
## 2. stops every player, clears its stream and keeps a weak reference to each
##    playback it had;
## 3. waits until every one of those playbacks is freed by the AudioServer and
##    no player plays (stopping again any that did), at least DRAIN_S and at
##    most MAX_WAIT_S real seconds, then quits with the code.
class_name CheckExit
extends RefCounted

## Real seconds always waited after stopping the players.
const DRAIN_S: float = 0.2
## Real seconds at most spent waiting for the AudioServer to drop the playbacks.
const MAX_WAIT_S: float = 5.0
## Real seconds between two looks at the playbacks.
const STEP_S: float = 0.05
const PLAYER_TYPES: Array[String] = ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]

## Stops all audio under the tree root of `node`, waits until the AudioServer
## let go of it, then quits with `code`. Safe to call more than once: the last
## call's code wins, as with SceneTree.quit().
static func quit(node: Node, code: int = 0) -> void:
	var tree := node.get_tree()
	if tree == null:
		return
	tree.root.process_mode = Node.PROCESS_MODE_DISABLED
	for n in tree.root.find_children("*", "Node", true, false):
		if n.process_mode == Node.PROCESS_MODE_ALWAYS or n.process_mode == Node.PROCESS_MODE_WHEN_PAUSED:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	# Delayed cues (SceneTreeTimers fire whatever the process mode) must not
	# start a sound after the last look: the Audio autoload and its music close.
	var au := tree.root.get_node_or_null("Audio")
	if au:
		au.set("closed", true)
		var mu: Variant = au.get("music")
		if mu is Object and is_instance_valid(mu):
			(mu as Object).set("closed", true)
	var refs := stop_audio(tree.root)
	var waited := 0.0
	while waited < MAX_WAIT_S:
		await tree.create_timer(STEP_S, true, false, true).timeout
		waited += STEP_S
		refs.append_array(stop_audio(tree.root))
		if waited >= DRAIN_S and not _alive(refs) and not _any_playing(tree.root):
			break
	if _alive(refs):
		push_warning("CheckExit: audio playbacks still held after %.1f s" % MAX_WAIT_S)
	# An observation for run_checks.sh, which prints it under a leak at exit.
	print("[check-exit] %s" % exit_note(tree.root, refs, waited))
	tree.quit(code)

## One line on the state the check quits in: object and resource counts, the
## playbacks still held, and every audio player that still has a stream.
static func exit_note(root: Node, refs: Array[WeakRef], waited: float) -> String:
	var held := 0
	for r in refs:
		if r.get_ref() != null:
			held += 1
	var with_stream: Array[String] = []
	for t in PLAYER_TYPES:
		for p in root.find_children("*", t, true, false):
			if p.stream != null or p.playing:
				with_stream.append("%s(%s%s)" % [p.get_path(), p.stream.resource_path if p.stream else "-", " playing" if p.playing else ""])
	return "waited %.2f s, objects %d, resources %d, playbacks held %d/%d, players with a stream: %s" % [
		waited, int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), held, refs.size(),
		", ".join(with_stream) if not with_stream.is_empty() else "none"]

## Stops every audio player under `root` (internal children too), clears its
## stream and returns weak references to the playbacks it held.
static func stop_audio(root: Node) -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for t in PLAYER_TYPES:
		for p in root.find_children("*", t, true, false):
			if p.has_stream_playback():
				refs.append(weakref(p.get_stream_playback()))
			p.stop()
			p.stream = null
	return refs

static func _alive(refs: Array[WeakRef]) -> bool:
	for r in refs:
		if r.get_ref() != null:
			return true
	return false

static func _any_playing(root: Node) -> bool:
	for t in PLAYER_TYPES:
		for p in root.find_children("*", t, true, false):
			if p.playing:
				return true
	return false
