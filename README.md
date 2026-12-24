# Tool Belt for Horizon

A port of **Tool Belt 2.2.10** (`gigaherz/ToolBelt`, BSD-3-Clause) to Horizon
26.3. One flat `.hmod` carries the belt item, its model/texture/lang/recipe and
the native code that stores tools in it.

## What it does

- `toolbelt:belt` — a `max_stack_size: 1` item with two to nine slots of its
  own, held in `toolbelt:belt_size` and `toolbelt:belt_contents` on the stack,
  so a saved, thrown or picked-up belt keeps everything it holds.
- **Right click** with an allowed **off-hand** stack inserts it; while
  **sneaking** it moves the first stored tool back to the inventory; otherwise
  it opens the belt menu, whose slots give a stack back on a click.
- The default rule is upstream's `ConfigData.isItemStackAllowed`: no bundles, no
  belts, and only non-stackable items.
- The **swap key** (`R` by default, rebindable) trades the main-hand stack
  with belt slot 0 — the slot-0 minimum of upstream's radial swap; a stack the
  belt refuses swaps nothing.
- `/toolbelt put <item> [count]`, `take <slot> [count]`, `info`, `menu`, `swap`,
  `help` drive the same storage from the keyboard.
- `toolbelt:pouch` — the belt pouch, crafted from string, leather and a gold
  ingot, and the belt's upgrade material: a belt in an anvil's left slot with a
  pouch on the right grows by one slot, from two to nine, for the original's
  level costs (3, 5, 8, 12, 15, 20 and 30 levels), keeping everything the belt
  holds.
- The belt and the pouch join the creative **tools** tab, and
  `/toolbelt creativetabs` reads the creative catalog back: which tabs show the
  belt, the tools tab's tail, and the search list's counts.

Not ported yet: wearing the belt (Curios or the mod's own slot), the
sewing-kit upgrades, the hopper bridge, warping the pointer onto the wheel's
ring, the custom menu background and the player layer renderer. `notes.md` has
the full gap list.

## Build and check

The package is built by the launcher against the pinned game build; the SDK is
fetched into `.horizon/sdk/` (gitignored) and never packed.

```sh
cargo test                              # the pure engine and the glue's tests
cargo clippy --all-targets -- -D warnings
cargo fmt --check
rm -f Cargo.lock                        # a packed lock changes the artifact
cargo horizon-mod build                 # -> target/horizon-mod/toolbelt.hmod
cargo horizon-mod check toolbelt.hmod
cargo horizon-mod fits toolbelt.hmod --build nightly
```

`src/runtime.rs` is the storage engine: size clamping, the insert rule, stack
merging, extraction, the component round-trip and the two anvil-upgrade rules.
It knows nothing about the game; `src/lib.rs` is the glue (`mod_api` types only).

## Licence

BSD-3-Clause, the original mod's licence; the notice travels inside the package
as [`LICENSE`](LICENSE) and [`LICENSE-NOTICE.md`](LICENSE-NOTICE.md). The
carried assets, models, lang files and the belt recipe are Tool Belt's own,
read from the exact ATM10 jar.
