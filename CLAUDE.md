# mm6-redux

A Godot 4.7 walk-through of Might and Magic VI, built from the files of the user's own
copy of the game. `godot/README.md` describes the viewer, its tools and the self-test;
`docs/FORMATS.md` the game's file formats; `Makefile` the setup steps.

## Workflow: one worktree, one branch, one pull request per feature

Several agents work on this project at once, so every change is made in its own git
worktree, never in the main checkout (which stays on `main`).

1. **Start.** Make a worktree on a new branch named for the feature: Claude Code's
   worktree tool, or `git worktree add ../mm6-redux-<feature> -b <feature> origin/main`.
   In it, run `make worktree build`. It links the game files from the main checkout.
   If the branch's build scripts are the ones the main checkout's build was made with,
   it clones that build copy-on-write, in seconds and with almost no disk. Otherwise it
   builds the Godot assets, which takes about half an hour and 11 GB. Then it imports
   them. Done when `make build` ends without errors. After a rebase that brings a new
   `tools/build_godot.py`, `make build` builds again by itself.
2. **Work and commit** on the branch. Commit in small steps with messages that say
   what changed and why.
3. **Test.** Done when every check that the change touches is green:
   - Godot code or a tool feeding the build: `make build` and `make selftest`, all
     checks PASS (the window must stay visible; see "Self-test" in `godot/README.md`).
   - Anything a quest goes through (scripts, buildings, doors, travel, collision, the
     party's start): also `make quests`, every quest SOLVED or BLOCKED as `TODO.md`
     says (headless, about twelve minutes; `make quests QUESTS="83 126"` plays only
     some, for a first look).
   - HD terrain or relief: `make hd`, and the checks of the skill that covers it.
   - Creature models: the checks of the `sprite-to-3d` skill.
   - Docs only: none.
4. **Pull request.** `git push -u origin <feature>`, then `gh pr create` with what
   changed and how it was tested (which checks, their result).
5. **Merge** as soon as step 3 is green: `git fetch origin && git rebase origin/main`,
   re-run the checks if the rebase brought in changes, push, then
   `gh pr merge --squash --delete-branch`. A feature that is not complete or not
   green stays an open pull request, with what is missing said in its description.
6. **Clean up.** Leave the worktree, `git worktree remove ../mm6-redux-<feature>`,
   and `git pull` in the main checkout.

## What goes in the repository

- The game and everything decoded or built from it stay local and ignored (see
  `.gitignore`): `game/`, `extracted/`, `godot/mm6_redux/assets/`, `terrain_hd/`,
  `textures_bump/`, `.godot/`. The repository is public and the game's files are
  copyrighted, so they and the data decoded from them are never committed.
  `make init`, `make build` and `make hd` make all of it again.
- Creature models, upscaled textures and wide room pictures in `assets/models/`,
  `assets/textures_hd/` and `assets/houses_hd/` are Git LFS files (`.gitattributes`). They are AI-generated, inspired by the game
  rather than copied from it, and are meant to be published. They cost credits to
  make: commit every new or changed one with the feature that made it. The Godot folders `models/`,
  `textures_hd/` and `houses_hd/` hold symlinks into `assets/`; commit the links and the
  `.import` files (`houses_hd/` has none: Godot does not import it).

## Agent skills

### Issue tracker

GitHub Issues in `waagbo/mm6-redux`, through the `gh` CLI; `TODO.md` stays the list of quest blockers. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels, each named for its role: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root, made when first needed. See `docs/agents/domain.md`.
