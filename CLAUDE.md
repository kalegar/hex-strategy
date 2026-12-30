# Hex Strategy

A turn-based fantasy 4X game on a hex grid, in Godot 4.7. The design is in [docs/DESIGN.md](docs/DESIGN.md); how to run and test is in [README.md](README.md).

## Software design pillars

- **Simple over complex.** Favour straightforward, easy-to-follow implementations over complex or clever ones, unless performance requires otherwise.
- **Make it fun first, optimize it later.** Don't over-engineer for performance unless not doing so would clearly cause headaches down the road.
- **Test-driven development.** First write failing tests that cover the GitHub issue's acceptance criteria, then implement, then confirm the tests pass. Don't adjust tests to fit the code. Tests fit the requirements: report any discrepancy to the developer, who decides how to proceed.
- **Data-driven.** As far as possible, game features are data, so that non-programmers on the team can add and tweak things during development.
- **2D and 3D in parity.** A change to what the map shows or does covers both views, or at least files a follow-up issue for the 3D view.
- **The AI uses every system.** A change that adds a game system teaches the AI to use it, or at least files a follow-up issue.

## Working on an issue

1. Branch from an up-to-date `main` as `<issue number>-short-name`.
2. Write the failing tests for the acceptance criteria, and run them to see them fail.
3. Implement, then run the whole suite. Check visual changes in the running game.
4. Before any commit or push, the whole suite must pass, including failures that were there before your work: fix them as part of it. Leave no warnings either, where they can be fixed. A test that fails only sometimes is failing.
5. Report, and ask before committing, pushing or opening a pull request. The developer merges.
