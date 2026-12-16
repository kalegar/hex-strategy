extends GutTest
## Confirms the test runner works. Remove once real tests exist.


func test_project_is_named() -> void:
	var project_name: String = ProjectSettings.get_setting("application/config/name")
	assert_eq(project_name, "Hex Strategy")
