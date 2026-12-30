extends SceneTree
## Runs the whole test suite, each full game in a process of its own:
##
##   godot --headless --path . -s tools/run_tests.gd [-- --timeout=SECONDS]
##
## Exits with 1 if a test fails, a script has an error, or the time limit passes.

const LOGS: String = "user://test_logs"
## For the whole run.
const TIMEOUT: int = 600
const POLL_MS: int = 200


func _init() -> void:
	quit(_run())


func _run() -> int:
	var started: int = Time.get_ticks_msec()
	var deadline: int = started + _timeout() * 1000
	DirAccess.make_dir_recursive_absolute(LOGS)

	# So that new class names and files are known to every process.
	print("Importing...")
	var import: int = _start(["--import"], "import")
	while OS.is_process_running(import):
		if Time.get_ticks_msec() > deadline:
			OS.kill(import)
			print("The import ran past the time limit.")
			return 1
		OS.delay_msec(POLL_MS)

	var slow: Dictionary = {}
	for path: String in TestPlan.SLOW:
		var names: Array[String] = TestPlan.test_names(FileAccess.get_file_as_string(path))
		var wrong: Array[String] = TestPlan.clashes(names)
		if names.is_empty():
			wrong.append("%s: listed as slow, and has no tests" % path)
		if not wrong.is_empty():
			print("\n".join(wrong))
			return 1
		slow[path] = names
	var jobs: Array[TestPlan.Job] = TestPlan.jobs(TestPlan.find_scripts("res://tests/"), slow)

	var running: Dictionary[int, int] = {}
	for i: int in jobs.size():
		var args: Array[String] = ["-s", "addons/gut/gut_cmdln.gd"]
		args.append_array(jobs[i].args)
		running[i] = _start(args, str(i))
	print("Running %d processes..." % jobs.size())

	var failed: int = 0
	while not running.is_empty():
		OS.delay_msec(POLL_MS)
		var late: bool = Time.get_ticks_msec() > deadline
		for i: int in running.keys():
			var alive: bool = OS.is_process_running(running[i])
			if alive and not late:
				continue
			var code: int = -1 if alive else OS.get_process_exit_code(running[i])
			if alive:
				OS.kill(running[i])
			running.erase(i)
			var found: Array[String] = TestPlan.problems(
				FileAccess.get_file_as_string(_log(str(i))), code, alive, jobs[i].scripts
			)
			var seconds: float = (Time.get_ticks_msec() - started) / 1000.0
			print("%s  %s (%.0f s)" % ["ok    " if found.is_empty() else "FAILED", jobs[i].label, seconds])
			if not found.is_empty():
				failed += 1
				print("  " + "\n  ".join(found))
				print("  Full log: " + ProjectSettings.globalize_path(_log(str(i))))
	print("%s in %.0f s" % [
		"All tests passed" if failed == 0 else "%d of %d processes FAILED" % [failed, jobs.size()],
		(Time.get_ticks_msec() - started) / 1000.0
	])
	return 0 if failed == 0 else 1


func _start(args: Array, name: String) -> int:
	var all: PackedStringArray = [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path(_log(name)),
	]
	all.append_array(PackedStringArray(args))
	return OS.create_process(OS.get_executable_path(), all)


func _log(name: String) -> String:
	return LOGS.path_join(name + ".log")


func _timeout() -> int:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--timeout="):
			return argument.get_slice("=", 1).to_int()
	return TIMEOUT
