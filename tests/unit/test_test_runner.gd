extends GutTest
## The runner that plays the full games in parallel (#207): what each process
## runs, and what counts as a failure.

const OTHER: String = "res://tests/unit/test_a.gd"
const SLOW: String = "res://tests/unit/test_games.gd"

const PASSED: String = """res://tests/unit/test_a.gd
* test_one
Scripts              1
Tests                1
---- All tests passed! ----
= Run Summary
"""


func test_every_test_script_is_found() -> void:
	var found: Array[String] = TestPlan.find_scripts("res://tests/")
	assert_has(found, "res://tests/unit/test_test_runner.gd")
	assert_does_not_have(found, "res://tests/support/turns.gd")
	var files: Array = Array(DirAccess.get_files_at("res://tests/unit/")).filter(
		func(file: String) -> bool: return file.ends_with(".gd")
	)
	assert_eq(found.size(), files.size())


func test_the_full_games_are_marked_slow() -> void:
	assert_has(TestPlan.SLOW, "res://tests/unit/test_ai_domination.gd")
	for path: String in TestPlan.SLOW:
		assert_true(FileAccess.file_exists(path), path)


func test_test_names_are_read_from_a_script() -> void:
	var source: String = "func test_one() -> void:\n\tpass\n\nfunc _help():\n\tpass\n\nfunc test_two():\n"
	assert_eq(TestPlan.test_names(source), ["test_one", "test_two"] as Array[String])


func test_each_slow_test_has_a_process_and_the_rest_share_one() -> void:
	var jobs: Array[TestPlan.Job] = TestPlan.jobs(
		[OTHER, SLOW] as Array[String], {SLOW: ["test_x", "test_y"]}
	)
	assert_eq(jobs.size(), 3)
	assert_eq(jobs[0].args, ["-gdir=", "-gtest=" + OTHER] as Array[String])
	assert_eq(jobs[0].scripts, 1)
	assert_eq(jobs[1].args, ["-gdir=", "-gtest=" + SLOW, "-gunit_test_name=test_x"] as Array[String])
	assert_eq(jobs[2].args, ["-gdir=", "-gtest=" + SLOW, "-gunit_test_name=test_y"] as Array[String])


## GUT runs every test whose name holds the one asked for.
func test_a_slow_name_inside_another_is_reported() -> void:
	assert_eq(TestPlan.clashes(["test_on_seas", "test_on_shores"] as Array[String]), [] as Array[String])
	var found: Array[String] = TestPlan.clashes(["test_on_seas", "test_on_seas_again"] as Array[String])
	assert_eq(found.size(), 1)


func test_no_slow_name_in_the_game_clashes() -> void:
	for path: String in TestPlan.SLOW:
		var names: Array[String] = TestPlan.test_names(FileAccess.get_file_as_string(path))
		assert_gt(names.size(), 0, path)
		assert_eq(TestPlan.clashes(names), [] as Array[String], path)


func test_a_clean_run_has_no_problems() -> void:
	assert_eq(TestPlan.problems(PASSED, 0, false, 1), [] as Array[String])


func test_a_failure_names_the_test() -> void:
	var log: String = PASSED.replace("* test_one\n", "* test_one\n    [Failed]:  1 != 2\n")
	var report: String = "\n".join(TestPlan.problems(log, 1, false, 1))
	for part: String in ["test_a.gd", "test_one", "1 != 2"]:
		assert_string_contains(report, part)


func test_a_script_error_fails_even_if_gut_passes() -> void:
	var log: String = PASSED.replace("* test_one\n", "* test_one\nSCRIPT ERROR: Invalid call\n")
	var report: String = "\n".join(TestPlan.problems(log, 0, false, 1))
	assert_string_contains(report, "SCRIPT ERROR: Invalid call")
	assert_string_contains(report, "test_one")


func test_a_hang_says_where_it_stopped() -> void:
	var report: String = "\n".join(
		TestPlan.problems("res://tests/unit/test_a.gd\n* test_one\n", -1, true, 1)
	)
	assert_string_contains(report, "time limit")
	assert_string_contains(report, "test_one")


func test_a_run_that_stops_short_fails() -> void:
	assert_ne(TestPlan.problems("", 0, false, 1), [] as Array[String], "no summary")
	assert_ne(TestPlan.problems(PASSED, 0, false, 2), [] as Array[String], "a script left out")
	assert_ne(
		TestPlan.problems(PASSED.replace("Tests                1", "Tests                0"), 0, false, 1),
		[] as Array[String], "nothing ran"
	)
	assert_ne(TestPlan.problems(PASSED, 1, false, 1), [] as Array[String], "exit code")


func test_the_summary_is_not_reported_again() -> void:
	var log: String = PASSED.replace("* test_one\n", "* test_one\n    [Failed]:  1 != 2\n") \
			+ "res://tests/unit/test_a.gd\n    [Failed]:  1 != 2\n"
	var report: Array[String] = TestPlan.problems(log, 1, false, 1)
	assert_eq(report.size(), 2, "the failure and the exit code: %s" % [report])


func test_a_script_error_says_where() -> void:
	var log: String = "SCRIPT ERROR: Parse Error: nothing\n   at: reload (res://tests/unit/test_b.gd:5)\n" + PASSED
	assert_string_contains("\n".join(TestPlan.problems(log, 0, false, 1)), "test_b.gd:5")
