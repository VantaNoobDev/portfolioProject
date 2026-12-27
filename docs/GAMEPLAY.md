# Gameplay

## Controls
| Action | Key | Needs |
| --- | --- | --- |
| Sprint (toggle) | LeftShift | - |
| Crouch (toggle) | LeftControl | - |
| Dash (1s cooldown) | Q | - |
| Slide | C | unlock, max sprint speed, on ground |
| Double jump | Space in air | unlock |
| Wall run | move along a wall in air | unlock |
| Shop | B | - |

Dash and slide don't change sprint state. Crouch cancels sprint.

## Course setup
If nothing is tagged `CourseStart`, `CourseBuilderService` generates a short default course.
Tag parts `CourseStart`, `CourseFinish` and `CourseCheckpoint`. Each checkpoint needs a number
attribute `Order` (1..n, no gaps). The timer restarts while you touch the start pad.
Medal times and rewards are in `config/CourseConfig.luau`. Runs under 3s or over 10min pay nothing.

## Adding an unlock
1. Add `{ Id, Name, Price }` to `config/UnlockConfig.luau`. Ids are saved, so never rename one.
2. Gate the behaviour with `owns("YourId")` in `AbilityService`.

## API (server)
- `UnlockService:Purchase(Player, Id)` returns `"Success" | "NotReady" | "Unknown" | "Owned" | "TooExpensive"`.
- `UnlockService:Reward(Player, Amount)` returns `boolean`. `Amount` must be a positive whole number.

## Security
The server owns coins, purchases and course timing. Movement runs on the client, so exploiters can use
locked moves. Pads reached faster than `MaxLegitSpeed` allows void the run, and payouts have a cooldown. This limits
teleport farming but does not stop a script that waits an honest amount of time between teleports.

## Code style
Follow `modules/StateMachine.luau`: `--!strict`, a header comment, `--//` sections, `const` where the value
never changes, PascalCase locals and parameters, camelCase private functions.
