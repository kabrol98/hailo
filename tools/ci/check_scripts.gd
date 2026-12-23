extends SceneTree
## Compiles every script named on the command line, in one process
## (tools/ci/check_scripts.sh): parse errors, type errors and missing members,
## each printed by the engine with its file and line. One process shares what
## the scripts preload, so 170 files take seconds; a Godot per file took a
## minute or more.


func _init() -> void:
	var bad := 0
	var files := OS.get_cmdline_user_args()
	for f in files:
		var s: Script = ResourceLoader.load("res://" + f, "GDScript")
		# a test or tool script must also be one that can run
		if s == null or not (s.can_instantiate() or s.is_abstract()):
			bad += 1
			print("✗ %s" % f)
	print("SCRIPTS CHECKED: %d scripts, %d broken" % [files.size(), bad])
	quit(1 if bad else 0)
