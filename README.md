# Parkour Course

A Roblox parkour game: server-timed runs pay coins, coins unlock moves (double jump, slide, wall run).

- Server-authoritative economy and purchases, rate-limited remotes, teleport plausibility checks
- ProfileStore persistence (through DataServiceTyped) with versioned migrations
- Small service framework (`ServiceBag`) with unit tests, strict type check and CI

A fresh build includes a default course. See [docs/GAMEPLAY.md](docs/GAMEPLAY.md).

## Setup

```
rokit install        # installs rojo, wally, wally-package-types
wally install        # creates Packages/ (the project tree expects it)
npm run gen:rojo     # writes default.project.json from the contents of src/
npm run serve        # regenerates the tree and starts rojo serve
```

Or build a place file: `npm run build`. Before committing, run `npm run validate`.

While developing, run `npm run watch:rojo` (the VS Code build task does this) so
`default.project.json` follows files you add, remove or rename.

## How `src/` maps into the game

`default.project.json` is **generated**, never edit it by hand. See `tools/genRojoTree.js` for the rules.

| Source | Becomes |
| --- | --- |
| `src/network/Foo.luau` | `ReplicatedStorage.Network.Foo` |
| `src/modules/Foo.luau` | `ReplicatedStorage.Shared.Modules.Foo` |
| `src/config/Foo.luau` | `ReplicatedStorage.Shared.Config.Foo` |
| `src/data/Data.luau` | `ReplicatedStorage.Shared.Data.Data` |
| `src/services/Foo/Server.luau` | `ServerScriptService.Services.Foo.FooServer` |
| `src/services/Foo/Client.luau` | `ReplicatedStorage.Shared.Services.Foo.FooClient` |
| `src/ui/**` | `ReplicatedStorage.UI` (mapped as-is) |
| `src/startup/*` | the Server / Client entry scripts |

Every ModuleScript under `Services`, `UI/Controllers` that exports `init` or `start` is a
**service**. `Bootstrapper` puts them in one `ServiceBag` per side and runs `init`, then `start`, and `destroy` on
shutdown, resolving dependencies between services for you (`bag:GetService(Other)`). New to this?
Read **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** before adding a service.

## Testing and validation

```
npm run validate                 # everything below, with a pass / fail / skipped report
npm run validate -- --require-all   # same, but a missing tool is a failure (this is what CI uses)
```

| Script | What it does | Needs |
| --- | --- | --- |
| `npm run test:gen` | tests for the Rojo tree generator | Node 22+ |
| `npm run test:luau` | tests for the pure modules and the bootstrapper | `luau` |
| `npm run typecheck` | strict check with real Roblox types | `rojo`, `luau-lsp`, `Packages/` |
| `npm test` | `test:gen` and `test:luau` | |
| `npm run validate` | everything above plus a Rojo build | |

`luau` comes from https://github.com/luau-lang/luau/releases (CI pins `0.748`). Missing tools are reported as
skipped; `--require-all` makes that a failure.

**Writing Luau tests.** Add `tests/specs/Thing.spec.luau` returning `function(test, expect) ... end`, then list it in
`tests/run.luau`. Only modules without Roblox APIs can be tested this way.

**CI** (`.github/workflows/ci.yml`) runs two jobs: `checks` (everything except the build) and `build`
(installs the tools from `rokit.toml`, runs `wally install`, then builds with Rojo).

### Tooling notes

- The codebase uses Luau's `const` keyword. Current upstream Luau accepts it, but **selene (0.33.0) cannot parse it**,
  so `selene.toml` is not usable on this code and there is deliberately no lint step. If you need selene, switch back to `local`.
- All modules are `--!strict`. The dynamic `require(variable)` call in `ModuleLoader.load`
  is written as `(require :: any)(...)`, because strict mode rejects `require` on a path it can't resolve statically.

## Changing saved data

Never edit `schemaVersion` by hand. Update `PlayerData` and `Template` in `src/data/Data.luau`, then append one
migration to `Steps`.
