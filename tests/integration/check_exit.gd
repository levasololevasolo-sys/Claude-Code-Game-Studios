## Ends a scenario check without leaking audio at exit.
## A check that quits on the frame a sound starts (a boss death sting, the run
## win music) leaves that playback in the AudioServer mix list, and the engine
## reports «resources still in use at exit» for the stream. run_checks.sh counts
## that as a leak and the check goes red although nothing in the game leaked.
## quit() stops every audio player in the tree, gives the mix thread a short
## real-time moment to drop the stopped playbacks, then quits with the code.
class_name CheckExit
extends RefCounted

## Real seconds between stopping the players and quitting.
const DRAIN_S: float = 0.2
const PLAYER_TYPES: Array[String] = ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]

## Stops all audio under the tree root of `node`, waits DRAIN_S, then quits
## with `code`. Safe to call more than once: the last call's code wins, as with
## SceneTree.quit().
static func quit(node: Node, code: int = 0) -> void:
	var tree := node.get_tree()
	if tree == null:
		return
	stop_audio(tree.root)
	await tree.create_timer(DRAIN_S, true, false, true).timeout
	tree.quit(code)

## Stops every audio player under `root`, including internal children.
static func stop_audio(root: Node) -> void:
	for t in PLAYER_TYPES:
		for p in root.find_children("*", t, true, false):
			p.stop()
