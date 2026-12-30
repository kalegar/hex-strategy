class_name TestPlan
## What each process of the test runner runs, and what counts as a failure. See
## run_tests.gd.

## Scripts whose tests each play a whole game, so each test gets its own process.
const SLOW: Array[String] = ["res://tests/unit/test_ai_domination.gd"]


## One process's share.
class Job:
	var label: String
	## For GUT's command line.
	var args: Array[String] = []
	## How many scripts it should run.
	var scripts: int = 1


## Every test script under a folder, as GUT finds them.
static func find_scripts(dir: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if file.begins_with("test_") and file.ends_with(".gd"):
			found.append(dir.path_join(file))
	for folder: String in DirAccess.get_directories_at(dir):
		found.append_array(find_scripts(dir.path_join(folder)))
	found.sort()
	return found


static func test_names(source: String) -> Array[String]:
	var pattern: RegEx = RegEx.create_from_string("(?m)^func (test_\\w+)")
	var names: Array[String] = []
	for found: RegExMatch in pattern.search_all(source):
		names.append(found.get_string(1))
	return names


## `slow` gives the test names of each slow script, by path. The other scripts
## share the first job.
static func jobs(scripts: Array[String], slow: Dictionary) -> Array[Job]:
	var rest: Array[String] = scripts.filter(
		func(path: String) -> bool: return not slow.has(path)
	)
	var first: Job = Job.new()
	first.label = "all but the full games"
	first.args.assign(["-gdir=", "-gtest=" + ",".join(rest)])
	first.scripts = rest.size()
	var result: Array[Job] = [first]
	for path: String in slow:
		for test: String in slow[path]:
			var job: Job = Job.new()
			job.label = test
			job.args.assign(["-gdir=", "-gtest=" + path, "-gunit_test_name=" + test])
			result.append(job)
	return result


## Slow tests that could not be run alone, as GUT also runs any whose name holds
## the one asked for.
static func clashes(names: Array[String]) -> Array[String]:
	var found: Array[String] = []
	for name: String in names:
		for other: String in names:
			if other != name and other.contains(name):
				found.append("%s is part of %s: rename one of them" % [name, other])
	return found


## What went wrong in one process, from its log. Empty if nothing did.
static func problems(
	log: String, exit_code: int, timed_out: bool, scripts: int
) -> Array[String]:
	var colors: RegEx = RegEx.create_from_string("\\x1b\\[[0-9;]*m")
	var found: Array[String] = []
	var script: String = ""
	var test: String = ""
	var lines: PackedStringArray = colors.sub(log, "", true).split("\n")
	for i: int in lines.size():
		var line: String = lines[i]
		# It repeats the failures.
		if line.begins_with("= Run Summary"):
			break
		if line.begins_with("res://"):
			script = line.strip_edges()
			test = ""
		elif line.begins_with("* test"):
			test = line.trim_prefix("* ").strip_edges()
		elif line.contains("[Failed]") or line.contains("SCRIPT ERROR") \
				or line.contains("Parse Error"):
			var problem: String = "%s %s: %s" % [script, test, line.strip_edges()]
			# Godot names the file on the line after a script error.
			if i + 1 < lines.size() and lines[i + 1].strip_edges().begins_with("at:"):
				problem += " " + lines[i + 1].strip_edges()
			# One in a loop is told once.
			if not found.has(problem):
				found.append(problem)
	if timed_out:
		found.append("ran past the time limit, at %s %s" % [script, test])
		return found
	if exit_code != 0:
		found.append("exit code %d" % exit_code)
	if not log.contains("Run Summary"):
		found.append("stopped before the summary, at %s %s" % [script, test])
	elif _count(log, "Tests") == 0:
		found.append("ran no tests")
	elif _count(log, "Scripts") != scripts:
		found.append("ran %d of %d scripts" % [_count(log, "Scripts"), scripts])
	return found


## A total from GUT's summary, or 0.
static func _count(log: String, name: String) -> int:
	var found: RegExMatch = RegEx.create_from_string("(?m)^%s +(\\d+)" % name).search(log)
	return 0 if found == null else found.get_string(1).to_int()
