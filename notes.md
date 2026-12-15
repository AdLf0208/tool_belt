# Tool Belt → Horizon

Ported from **Tool Belt 2.2.10** (`gigaherz/ToolBelt`, **BSD-3-Clause**),
Minecraft Java 1.21.1 NeoForge, read from
`ports/_shared/upstream/toolbelt` at commit
`2737d42e947d96745450cfb066db0b0c60549bbe` (2026-06-26). The upstream source
was read for behaviour only; this is a clean-room Rust rewrite. The exact
ATM10 jar is `ToolBelt-1.21.1-2.2.10.jar`, SHA-1
`96862e5d8df67d63b749fc15d18262f3736d1828`, SHA-256
`918b35093dfaf8033115acd8dacd8978e325dcba36355f8d1a938ee92d5ab4ff`
(provenance: [`../_shared/carry-work/toolbelt/SOURCE.md`](../_shared/carry-work/toolbelt/SOURCE.md)).
**LOCAL-ONLY** until the maintainer approves publishing (ARCHITECTURE.md §8).

**Format: the SDK package (2026-11-18).** This port was migrated from the
retired `.hnmod` container to the flat SDK package — see
[`## Migration to the SDK format`](#migration-to-the-sdk-format) for the file
map, the helper mapping and every trap. `src/runtime.rs` **carries** the retired
`mixins/toolbelt/runtime.rs`, the review-fix `container_bearing` rule and the
0.2.2 anvil-upgrade rules (see [`## Slice 2`](#slice-2--the-belt-upgrade-the-pouch-and-the-anvil-022));
its pre-0.2.2 file was SHA-256
`e6ed170244c7e46e112dfc406efe5abe9ef8efb259ef29be8674226706ceba78`.
Version **0.2.5**; the retired submission was `toolbelt` 0.1.0 (PR **#573**,
closed by the format purge). Pin: SDK nightly
**`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`** (2026-12-06) + horizon-mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (0.2.3 recut from `0a875da`, which
0.2.2 had repinned from `0b14f8a`; see the recut section below. 0.2.4 adds the
slot-0 swap key; see the radialtooltip section below. 0.2.5 adds the tooltip
belt lines; see the tooltip section below).

Status: **slices 1 and 2 implemented and verified in-game** — the belt item, its
two-to-nine-slot on-item storage, the insert/extract rules, a belt menu, the
click interactions, the pouch item with both carried recipes, and the anvil
upgrade from two to nine slots. The swap key (slot-0 minimum of upstream's
radial swap) is implemented and verified in-game. The full radial key menu,
wearing/Curios, the sewing-kit upgrades and the server config are deferred
(see Gaps).

## Approach (from the pin's `docs/modpacks.md`)

- **Class `content`, tier `machines`** (`ports/ledger.csv` row `toolbelt`;
  provenance `ports/_shared/source-map/atm10-sources.csv`). This is a
  **machines** agent port, not a data carry: the belt is a container item with
  its own slot storage, a menu and item-component persistence. The content half
  is the belt's models, textures, lang and recipe carried from the exact ATM10
  jar.
- **Licence:** the jar's `META-INF/neoforge.mods.toml` says
  `license="BSD (3 clause)"`, and `LICENSE.txt` is the three-clause BSD text
  (copyright 2024 David Quintana). → **BSD-3-Clause, rank 0 (permissive)**;
  the source map's "MIT" is superseded by the jar. Still local-only until the
  maintainer approves publishing.
- **Carry-over vs agent port:** the belt's item model, the two item textures,
  the GUI texture, all 15 lang files and the shaped belt recipe are carried
  (`assets/toolbelt/**`, `data/toolbelt/**`, 22 files); the storage engine, the
  components, the menu and the interaction are the agent port.

## Slice 1 — the belt item and its storage

- `toolbelt:belt` on the `minecraft:stick` item template, `max_stack_size 1`,
  no cooking fuel (`data/toolbelt/horizon/item/belt.json`).
- Two custom components, registered before content loads (`component_types`):
  `toolbelt:belt_size` (int, clamped **2..=9**, missing reads as 2) and
  `toolbelt:belt_contents` (a list of `{slot, id, count, components?}` entries —
  the item escape beside its position, so a slot's place and its damage,
  enchantments and name survive).
- The pure engine (`src/runtime.rs`): `clamp_size`/`slot_count`, `allows`
  (`ConfigData.isItemStackAllowed`: blacklist, no bundles, no belts, only
  non-stackable items by default), `find_insertion` (merge an equal stack and
  component variant, else the first empty slot, else full), `extract`, and the
  component round-trip (`to_entries`/`from_entries`, slot positions kept).
- **Right-click** with the belt in the main hand: with an allowed **off-hand**
  stack, insert it; while **sneaking**, extract the first occupied slot to the
  inventory; otherwise open the belt menu (deferred to the end of the server
  tick, which is where a menu can be opened).
- The **belt menu** (the pin's native chest menu, one row + the player
  inventory) lists the belt's contents; a click on a belt slot moves that stack
  to the player. It is display-only (the pin's menu slots cannot be rule-limited
  per item), refreshed from the held belt each server tick.
- `/toolbelt put|take|info|menu|help` at permission level 2: the
  headless-testable path over the same runtime/storage code.

### Behaviour read from upstream (and where this port differs)

| Area | Upstream | This port |
|---|---|---|
| storage | `toolbelt:belt_size` + `ItemContainerContents` on the stack | `toolbelt:belt_size` + a custom `belt_contents` list |
| slots | 2..9, default 2, size clamp 2..9 | same |
| slot capacity | a slot's item stack (item's max stack) | same |
| insert rule | blacklist/whitelist, no bundles, no belts, non-stackable by default | blacklist (no whitelist), no bundles, no belts, non-stackable by default |
| insert path | belt menu drag/shift-click | off-hand right-click, `/toolbelt put` |
| extract path | belt menu drag/shift-click, radial swap | belt-menu click, sneak right-click, `/toolbelt take` |
| menu | custom `BeltContainer`/`BeltScreen` | a native chest menu, one row + the player inventory |
| menu texture | `textures/gui/belt.png` | carried but not drawn (the native menu has no custom background) |
| key | radial menu on `R`, swap/cycle keybinds, packets | **not implemented** (see Gaps) |
| wearing | Curios belt slot or the mod's own belt slot; `onWornTick` | **not implemented** (see Gaps) |
| comparator/hopper | item capability (`Capabilities.Item`) | **not implemented** (no item-container capability of our own at this pin) |

### Hooks and helpers (all stamped at the pin)

| Hook | Where | What it does |
|---|---|---|
| `register` | `Hooks::register` | attaches the belt's `ItemPart` to `toolbelt:belt` |
| `component_types` | `Hooks::component_types` | registers `toolbelt:belt_size` and `toolbelt:belt_contents` |
| `right_click_block` | `Hooks::right_click_block` | a block click with the belt: insert / sneak-extract / queue the menu, and cancel the click so the block is not also used |
| `use_item` | `ItemPart::use_item` | the same click in the air |
| `server_tick` | `Hooks::server_tick` | end of a running tick: open queued menus, refresh open ones, age the click guard |
| `menu_clicked` | `Hooks::menu_clicked` | a belt-slot click moves that stack to the player |
| `menu_closed` | `Hooks::menu_closed` | forget the menu state |
| `register_commands` | `Hooks::register_commands` | `toolbelt put|take|info|menu|help` (level 2) and `swap` (level 0) |
| `run_mod_command` | `Hooks::run_mod_command` | runs them with typed arguments |
| `input_key` | `Hooks::input_key` | a press of the registered swap keybind sends `/toolbelt swap` as the player's own chat (0.2.4) |
| `tooltip` | `ItemPart::tooltip` | the belt lines (`Upgrades: N (M slots)`) from the stack's size component (0.2.5) |

Helpers used: `MenusServerHost::{open_menu, menu_set_items, close_menu}`,
`ItemStack::{get, set, to_nbt, from_nbt}`, `EntityRef::capability` with
`ENTITY_ITEMS`, `ItemPlace::{PlayerSlot::extract, edit}`, `LivingRef::{hand_item,
set_hand_item}`, `PlayersHost::player`, `PlayerRef::{inventory_slots,
selected_slot, is_secondary_use_active, tell}`, `ItemsHost::{item_key,
max_stack_size}`, `ItemsRegistrar::item_key`, `HostTransaction::transaction`,
and (0.2.4) `KeyMappingsRegistrar::register_key_mapping`,
`ClientInputClientHost::{mod_key, playing}`, `NetworkClientHost::send_chat`.
No pending hook or helper is named.

## Slice boundary (what this port is)

**In:** the belt item, the 2..9-slot component storage, the insert/extract
rules (including merging and the capacity limit), the belt menu listing the
contents with a click-to-take, the off-hand right-click insert, the sneak
extract, the `/toolbelt` command, and the carried belt content (22 files).

**Out (gaps, next slices):** the full radial menu screen (picking any belt
slot or hotbar slot) and the remaining keybinds (`key.toolbelt.slot`/`cycle.*`)
— 0.2.4 implements the slot-0 swap minimum of `key.toolbelt.open` through the
stamped client→server action route (see the radialtooltip section); wearing
the belt (Curios and the mod's own belt slot) `blocked(no worn-belt
equip/client-readback surface at 11cd443)` (see the wearing gate section);
the `IItemInBelt` per-item tick
(`ItemPart::inventory_tick` is the pin's shape for it); anvil/sewing upgrades;
the pouch item and the dyed belt; the custom screen background and the player
layer renderer; the server whitelist/blacklist config and the
`allowAllNonStackableItems` toggle; a hopper/item-capability bridge
(`ITEM_ITEMS` is the pin's item-container capability, so a `ResourceHandler`
registered through `item_capability` is now possible); sounds and particles.
(The tooltip lines shipped in 0.2.5; see the tooltip section below.)

**Deliberate deviations:**

1. The menu is the pin's native menu, so it has no custom belt texture and
   cannot refuse a stackable item by a slot rule — the belt's own rule is
   enforced by the insert engine (the off-hand click and `/toolbelt put`), and
   the menu is a read/click-to-take view.
2. A sneak/off-hand click mapping substitutes for the radial swap, which needs a
   missing client→server packet surface.
3. `/toolbelt take` places the exact stack (components kept) into the player's
   inventory.
4. `/toolbelt put ... -1` answers "Count must be at least 1." instead of
   inserting one: the typed dispatcher refuses a negative integer where the
   count wants a `u32`, and the retired line parser read `-1` as the default 1.
5. The block click is cancelled on the **server** only, as the retired hook was
   server-side: `right_click_block` reaches the mod on the client too and
   answers `Flow::Continue` there (cancelling on the client would stop the
   interaction packet, and with it the belt action), so a client may predict the
   block's own use for the tick before the server's cancel arrives. The same
   asymmetry existed in the retired format.

## Upstream defects fixed

None found in this slice: the jar's item, component and container behaviour is
internally consistent, and the sizes the code clamps (2..9) match its own data.
The two **[P1] bugs fixed at review of PR #573 were the port's own** — extraction
could delete a tool when the inventory was full, and `/toolbelt put` rebuilt a
plain stack instead of moving the real one — and the new glue keeps both
repairs: every extraction path gives the stack to the player first and removes
only what the player's inventory accepted (`give_to_player`'s count), and `put`
extracts the actual stack and its components through `ItemPlace::PlayerSlot`.

## Migration to the SDK format

*Recipe written 2026-11-18 from `ports/imfast` (the first migration) and
`ports/pocketstorage` (the container/second-migration reference), applied here
to a **content + native** package with an item part, a menu and a command.*

**Why.** Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired
`.hnmod`; the registry closed this port's submission (#573: the campaign's own
`_shared/HANDOVER.md` rows 375/421 and this port's review section name it; a
brief draft said #873, which no record corroborates) with one reason, and an
`.hnmod` no longer loads. The new unit is **one flat `.hmod`**: content,
native code, or both. Pins: nightly
**`0b14f8acfd97fa2c750e42795249dcc981178ca4`**, mixins
**`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`** (launcher 0.2.78).

### 1. Files created, carried and deleted

| Action | Path | Note |
|---|---|---|
| created | `horizon-mod.toml` | the one manifest: id/name/version/api/side/capabilities + `[native]` |
| rewritten | `Cargo.toml` | depends on `horizon-mod-api` from `.horizon/sdk/`; `publish = false` |
| created | `src/runtime.rs` | the old `mixins/toolbelt/runtime.rs`, byte-identical (`cp`, then `cmp`) |
| created | `src/lib.rs` | the one `#[mod_api::horizon_mod] impl Hooks` + the belt's `#[horizon_part] impl ItemPart` (was `support.rs` + 8 hook helpers + 2 modules) |
| carried | `assets/toolbelt/**`, `data/toolbelt/**` | the old `content/assets` + `content/data`, byte-identical (`diff -r`, "CONTENT IDENTICAL") |
| created | `.gitignore` | `/target`, `/.horizon`, `/Cargo.lock` |
| rewritten | `README.md` | it ships inside the `.hmod`; the old one was the **template's** README and described the retired layout |
| rewritten | `LICENSE-NOTICE.md` | it ships too; the "data/minecraft/tags" line described content this mod does not have |
| created | `toolbelt.hmod` | the deliverable, in the port root |
| deleted | `mixins/toolbelt/` | `horizon-mixin.toml` + `support.rs` + 10 helpers + the embedded content `.hmod` |
| deleted | `content/` | the content half is now `assets/` + `data/` at the package root |
| deleted | `compatibility.json`, `rust-toolchain.toml` | the pin is `[native]`; the toolchain is the launcher's (the file is refused by the build) |
| deleted | `Cargo.lock` | a packed lock changes the artifact (trap 5) |
| deleted | `.github/`, `AGENTS.md` | they described the retired staging/CI pipeline |
| deleted | `tools/{horizon.py, package.py, ladder-embed.sh, carry_content.py, test_stage.py, test_template.py, add-notices.py, audit/}` | the retired ladder and packaging are gone |
| retired | `_shared/evidence/toolbelt/retired-hnmod-0.1.0/` | `mixins/`, `content/`, `compatibility.json`, `rust-toolchain.toml`, `Cargo.lock`, the 0.1.0 `.hnmod`, `AGENTS.md`, `README.md`, `FINDINGS.md`, `VALIDATION.md`, `tools/`, `.github/` — the record, not the package |
| kept | `tools/e2e.sh` | the behaviour's fail-capable scenario; it drives the retired staged pipeline and needs a launcher-built game (gap) |

### 2. Manifest mapping

| Old (`mixins/toolbelt/horizon-mixin.toml`) | New (`horizon-mod.toml`) |
|---|---|
| `[mod] id = "toolbelt"` | `id = "toolbelt"` (also the resource namespace) |
| `[mod] version = "0.1.0"` | `version = "0.2.0"` (a resubmission is a new version) |
| `[mod] priority = 100` | gone (listener order is `#[listener(priority = …)]`, unused here) |
| `[compatibility] horizon_revision = "1d63e0a5…"` | `[native] horizon = "0b14f8ac…"` (exact 40-hex) |
| — | `[native] mixins = "e59da909…"` (it moved too: `5a64af93` → `e59da909`) |
| — | `[native] game = "26.3"` |
| `[[module]] runtime` (injected as `crate::game::toolbelt`) | `src/runtime.rs` + `pub mod runtime` |
| `[[module]] state` (`support.rs`) | methods/handlers in `src/lib.rs`, state in `Arc<Mutex<State>>` on the mod |
| `[[injection]] component-types/use-item/use-item-on/server-tick/menu-clicked/menu-closed/register-commands/perform-command` | `impl Hooks` methods + one `ItemPart` (table below) |
| `[[injection]] embedded-content` (`content_root` HEAD) | **removed, not mapped**: one flat `.hmod` carries `assets/`+`data/`, so there is no second half to write out |
| content inside the bundle at `data/toolbelt-content.hmod` | `assets/` + `data/` in the package (nothing embedded) |

### 3. Hook → method, helper → host call

| Old hook (API v1) | Old helper | SDK equivalent |
|---|---|---|
| `component_types` | `component_types.rs` | `Hooks::component_types` → `event.types.push(id)` |
| `use_item` (13) | `use_item.rs` | `ItemPart::use_item(HostSide, &mut UseItemEvent) -> Option<InteractionResult>`; the item is the belt's own part, attached in `register` |
| `use_item_on` (13) | `use_item_on.rs` | **`Hooks::right_click_block`**, not the item's `use_on`: at this pin `use_on` runs *after* the block's own use ("a chest still opens"), and the retired port claimed the click *before* the block. The global hook cancels with `InteractionResult::Success`, so the block is not used and the item does not run |
| `server_tick` (44) | `server_tick.rs` | `Hooks::server_tick`; `event.phase` is `ServerTickPhase::ServerTickEnd { world_running }` (the enum is `#[non_exhaustive]`, so the match keeps a wildcard) |
| `menu_clicked` (10) | `menu_clicked.rs` | `Hooks::menu_clicked`; `event.slot` is the menu slot (our row first) |
| `menu_closed` (10) | `menu_closed.rs` | `Hooks::menu_closed` |
| `register_commands` (8) | `register_commands.rs` | `Hooks::register_commands` → `Command::op(usage, 2)` |
| `perform_command` (8) | `perform_command.rs` | `Hooks::run_mod_command -> Flow`; the line arrives **parsed** (`CommandInvocation`: literals + typed `item`/`integer` arguments) |
| `content_root` (raw target) | `embedded_content.rs` | **removed, not mapped** (one package carries its own content) |
| — | — | `Hooks::register`: `registrar.item_key("toolbelt:belt")` + `registrar.item_part(key, Belt { state })` |

| Old helper (`support.rs`) | SDK call |
|---|---|
| `native_component` / `native_set_component` | `ItemStack::get` / `ItemStack::set` with a `Component` descriptor (`SizeComponent`, `ContentsComponent`) |
| `encode_components` / `decode_components` (the entry's `{damage, extra}`) | `ItemStack::to_nbt` / `ItemStack::from_nbt` — the same `{id, count, components?}` escape, so the retired component shape still reads |
| `game.native_open_menu` / `native_set_menu_items` / `native_close_menu` | `host.open_menu(uuid, 1, title, items, MenuReplace::CloseFirst)` / `menu_set_items` / `close_menu` |
| `game.held()` / `held_mut()` / `held_slot()` | `LivingRef::hand_item` / `set_hand_item` (the game's own equip write, which syncs the client) and `PlayerRef::selected_slot` |
| `game.offhand` (read/write) | `LivingRef::hand_item(Hand::Off)` / `set_hand_item(Hand::Off, …)` |
| `game.native_acting_player()` | `PlayersHost::player(uuid)` — the uuid comes from the event (`click.player`, `event.player`, `CommandSource::Player`) |
| `game.player.shift_key_down` | `PlayerRef::is_secondary_use_active` |
| `game.inventory` (the 36 slots + off hand) | `PlayerRef::inventory_slots` (0..=35 main, 36..=39 armour, 40 off hand), `EntityRef::capability(host, &ENTITY_ITEMS, ())` → `ResourceHandler`, and `ItemPlace::PlayerSlot` |
| `give_to_acting` / `give_to_guest` | `give_to_player`: `ResourceHandler::insert` per index (0..36 then 40); returns **how many fitted**, so a full inventory leaves the tool in the belt (PR #573 P1) |
| `game.native_feedback` | `PlayerRef::tell` |
| `game.native_take_items` (via the inventory walk) | `ItemPlace::PlayerSlot::extract` per slot (the real stack, components included) |
| `write_guest_slot` + `hub.send_inventory` | gone: `ItemPlace::edit` on the player's slot journals and the game syncs it |
| `static STATE: Mutex<Option<State>>` | `Mod { state: Arc<Mutex<State>> }`, shared with the part by an `Arc` clone; every lock is a few map operations and **no host call** (a hook that re-enters the mod cannot deadlock) |

`State` keeps the retired bookkeeping — the click guard, the queued opens, the
open menus — and is now unit-tested (`sdk-test.log`, 6 glue tests): the guard
lasts two ticks and is dropped when spent, a queued open is taken once, a close
for another window keeps this menu, the menu-slot limit, the take default, and
the `Inventory` ↔ `ItemPlace` slot numbering.

### 4. Verification of this migration

| Step | Command | Log | Result |
|---|---|---|---|
| runtime byte-identical | `cmp src/runtime.rs retired/mixins/toolbelt/runtime.rs` | — | identical, SHA-256 `9ba28129…1aa0` (also `unzip -p toolbelt.hmod src/runtime.rs`) |
| TDD red | `cargo test` on the tests-first `src/lib.rs` | not archived | **21 compile errors** (`E0422`/`E0425`/`E0433`: `State`, `place_of`, `take_args`, `belt_slot` did not exist) |
| runtime + glue tests | `cargo test` | `sdk-test.log` | **16 passed**, 0 failed, `TEST_EXIT:0` (10 runtime + 6 glue) |
| the glue tests fail when the mapping is wrong | `place_of(40)` flipped to `Some(40)`, re-run | `sdk-glue-test-red.log` | **FAILED**, `left: Some(40)`, `right: Some(-106)`, `TEST_EXIT:101`; restored, green again |
| formatting | `cargo fmt --check` | `sdk-fmt.log` | `FMT_EXIT:0` |
| lints | `cargo clippy --all-targets -- -D warnings` | `sdk-clippy.log` | `CLIPPY_EXIT:0`, 0 warnings |
| build | `cargo horizon-mod build` (after `rm -f Cargo.lock`) | `sdk-build.log` | `Built ./target/horizon-mod/toolbelt.hmod`, `BUILD_EXIT:0` |
| registry check | `cargo horizon-mod check toolbelt.hmod` (also once through `build-slot.sh run --job sdk-tb --step check`, slot 5, released exit 0) | `sdk-check.log`, `sdk-check-json.log`, `sdk-check-slot.log` | `toolbelt 0.2.0 (native-mod, format native-1/0b14f8a/e59da90, for 26.3)`, **40,939 B**, sha256 `15aee383…eedd`, **CHECK_EXIT:0** |
| fits | `cargo horizon-mod fits toolbelt.hmod --build nightly` | `sdk-fits.log` | `0b14f8a  made for`, `FITS_EXIT:0` |
| surface | `unzip -p toolbelt.hmod uses.json` | `sdk-uses.json` | 298 entries; the hooks, `capability:horizon:entity_items`, `capability:registries`, `macro:horizon_mod`, `macro:horizon_part`, and the host methods listed above |
| package hash | `sha256sum toolbelt.hmod` | `sdk-sha256.txt` | `15aee383066f320bcfa0196255aecc00981fc180a7fe0432cb7e74bd0da0eedd` |
| reproducible | two more `cargo horizon-mod build` runs | — | identical bytes and sha256 each time |
| fresh clone | `.horizon/`, `target/` and `Cargo.lock` removed, then build | — | SDK fetched by itself (`SDK 0b14f8a … in ./.horizon/sdk`), same 40,939 B, same sha256 |

**Deliverable:** `toolbelt.hmod` **40,939 B**
`15aee383066f320bcfa0196255aecc00981fc180a7fe0432cb7e74bd0da0eedd`, **30
entries** (133,092 B unpacked): `horizon-mod.toml`, `Cargo.toml`, `LICENSE`,
`LICENSE-NOTICE.md`, `README.md`, `src/lib.rs`, `src/runtime.rs`, `uses.json`,
20 `assets/toolbelt/**`, 2 `data/toolbelt/**`.

### 5. Gaps after the migration

- **No in-game run of the SDK package.** There is no `horizon-launcher` on this
  box, so the flat package cannot be compiled into a game binary
  (`horizon-launcher native-build <port> --instance <i> --trust-native-code`) and
  `tools/e2e.sh` (which drives the retired staged tree) cannot run. The previous
  slice's fail-capable e2e is what proves the *behaviour* — see below — and this
  job's evidence is the byte-identical runtime, the glue tests, and
  `check`/`fits` on the exact pinned build. **First item of the next slice: a
  launcher-built e2e of this package**, including the two click paths
  (`right_click_block` then `use_item`), the menu refresh and the sneak extract.
- The retired e2e read the belt through `/toolbelt info`; that readout is
  unchanged by the migration (`toolbelt:belt size=… slots=…/… contents=[…]`), so
  the same scenario still has its readout — once a game can be built.
- The rest of the behaviour gaps are unchanged from slice 1 (see Gaps above).
- `MenuItem`-level rules: the native menu still cannot refuse a stackable item
  per slot, so a click into a belt slot is ignored rather than "refused with a
  message" as the upstream screen does.

### 6. Traps this migration hit (the next port must know)

1. **`use_on` is not the old `use_item_on`.** At this pin the item's `use_on`
   runs *after* the block's own use, so a chest opens instead of the belt
   acting; `right_click_block` is the hook that runs before both and can cancel.
   Read the hook's own doc before mapping a retired `use_item_on`.
2. **`use_item`/`use_on` are `ItemPart` methods, not `Hooks` methods.** They do
   not appear on the `Hooks` trait at all: an item's use behaviour is a part
   (`#[horizon_part] impl ItemPart for …`) attached in `Hooks::register` with
   `registrar.item_key(id)` + `registrar.item_part(key, part)`. Only then does
   the item's event reach the mod.
3. **`right_click_block` takes `HostSide`, not `&mut dyn ServerHost`** (the
   engine fires it on both sides), so the method starts with
   `let HostSide::Server(host) = host else { return Flow::Continue }`. A
   `&mut dyn ServerHost` parameter is `E0053`.
4. **`use_item`/`use_on` take `HostSide` too** and return
   `Option<InteractionResult>`; the retired `&mut bool claimed` is gone.
5. **The build refuses anything outside the package schema**, naming the path
   (`error: unexpected package path: …`): the retired `mixins/`, `content/`,
   `compatibility.json` and `rust-toolchain.toml` must be **deleted**, not kept
   beside the new tree.
6. **A leftover `content/` would have been refused**: a content half is
   `assets/<id>/` + `data/<id>/` at the package root, not a nested `.hmod`.
7. **`Cargo.lock` is packed and changes the sha256**; `cargo test`/`clippy`
   write one. `rm -f Cargo.lock` right before `cargo horizon-mod build`, and
   `/Cargo.lock` in `.gitignore`. Verified: no `Cargo.lock` in this package.
8. **`cargo fmt --check`, not `--all`**: the SDK is a path dependency, and
   `--all` reports *its* files (two `build.rs` diffs).
9. **`JavaString` is not exported by `mod_api`.** `Compound` is
   `BTreeMap<JavaString, Tag>`, so `Compound::get(&JavaString)` needs a keyed
   type you cannot name; read with `Tag::get(&str)` on the tag itself, write
   with `entry.insert(KEY.into(), tag)`, and drop a key with
   `Compound::retain(|key, _| key.to_string_lossy() != KEY)`.
10. **`ItemStack.components()` is the patch *without* damage** (damage is a
    scalar field). A merge fingerprint built from it alone would merge a damaged
    tool with a fresh one, so `variant_of` hashes `damage_component()` first and
    then the patch (`Tag`/`BTreeMap` both hash by value).
11. **The two inventory numberings bite again.** `PlayerRef::inventory_slots`
    numbers the armour 36..=39 and the off hand 40, while
    `ItemPlace::PlayerSlot` wants 100..=103 and **`-106`**; only 0..=35 share a
    number. `place_of` maps them and has a test that fails when it is wrong.
12. **`PlayerRef::selected_slot` is the hotbar index (0..8)**, which is also the
    `Inventory` slot of a held hotbar stack — that is the slot the menu
    remembers, as the retired `held_slot()` did.
13. **Writing an inventory slot is `ItemPlace::edit`, in a transaction.** It
    keeps item and count and journals the change; `exchange` cannot carry a
    component-only change (the old resource no longer matches), and the closure
    cannot call the host, so build the new stack *before* the call.
14. **A hand write is the game's equip write** (`LivingRef::set_hand_item`),
    which syncs the client; the retired `hub.send_inventory` resync is gone.
    Its `Err`/`Ok(false)` means the game refused: the belt write paths put the
    tool back into the player instead of duplicating it.
15. **Never hold the state lock across a host call.** `open_menu` can close
    another menu and fire `menu_closed` on the same mod, which would deadlock a
    held lock; every critical section here is map work only (`locked()`).
16. **`ServerTickPhase` is `#[non_exhaustive]`**: keep the wildcard arm, and do
    not treat `ServerTickStart` as the end of a tick.
17. **The package's root files are whitelisted and packed**:
    `horizon-mod.toml`, `Cargo.toml`, `Cargo.lock`, `LICENSE`,
    `LICENSE-NOTICE.md`, `README.md`, `icon.png`, `src/`, `assets/`, `data/`,
    `uses.json`. `README.md` therefore ships — a template README left in place
    becomes the mod's page — and `notes.md`/`FINDINGS.md`/`VALIDATION.md`/`tools/`
    do not.
18. **`build-slot.sh` does not speak this layout** (it runs the retired
    `tools/horizon.py` ladder): run the `cargo horizon-mod` commands directly in
    the port with `CARGO_INCREMENTAL=0`, and the brief's
    `build-slot.sh run --job … --port … --step check -- bash -c 'cd ports/<id> && cargo horizon-mod check <file>.hmod'`
    when a slot lease is wanted.
19. **A 38-character pin reads as missing**: both `[native]` revisions must be
    the exact 40 hex from `sdk.json`, and the mixins commit is `e59da909…`, not
    the old campaign pin.

## Slice 2 — the belt upgrade: the pouch and the anvil (0.2.2)

**The gap line this closes**, from `## Slice boundary` above: *"anvil/sewing upgrades;
the pouch item and the dyed belt"*. It is one family, not three: the jar's pouch exists
**only** as the anvil's upgrade material and as a crafted ingredient
(`ToolBelt.POUCH = ITEMS.registerSimpleItem("pouch")`), and the anvil is the only
upgrade path that does not need another mod (the seven `belt_upgrade_*_via_sewing`
recipes carry `neoforge:mod_loaded sewingkit`, which is not in the registry). Tier
`machines`: a carried item, its recipe and a menu mechanic, no renderer and no entity.

Read from upstream (`gigaherz/ToolBelt` at `2737d42`, `ToolBelt.java` and
`belt/ToolBeltItem.java`):

| Rule | Upstream | This port |
|---|---|---|
| inputs | left item is `BELT`, right item is `POUCH` | same |
| output | `makeUpgradedStack(left)`: the belt with `belt_size + 1` | the left stack cloned, `toolbelt:belt_size` raised |
| level cost | `XP_COSTS = {3, 5, 8, 12, 15, 20, 30}` for 2→3 … 8→9 | `UPGRADE_XP_COSTS`, same table |
| material cost | `setMaterialCost(1)` (one pouch) | `material_cost = 1` |
| nine slots | `getUpgradeXP` answers −1 and the event is cancelled | `upgrade_cost(9) == None`, the hook answers `Flow::Cancel` |
| contents | kept (the copy keeps its container) | kept: only the size component changes |
| config | `enableAnvilUpgrading` (AUTO: on without the sewing kit) | **always on** — the config family is still a gap |

### TDD — red, then green

The pure rules landed first as tests in `src/runtime.rs`
(`an_upgrade_costs_the_jars_seven_level_steps`,
`one_upgrade_adds_one_slot_and_never_past_nine`, `only_the_pouch_upgrades_a_belt`).
Before the implementation existed the run failed to compile:

```
error[E0425]: cannot find value `POUCH_ITEM` in this scope
error[E0425]: cannot find function `upgrade_cost` in this scope
error[E0425]: cannot find function `upgraded_size` in this scope
error[E0425]: cannot find function `is_upgrade_material` in this scope
…
error: could not compile `toolbelt` (lib test) due to 18 previous errors
```

(`../_shared/evidence/toolbelt/upgrade-test-red.log`.) Then the engine
(`upgrade_cost`, `upgraded_size`, `is_upgrade_material`, `POUCH_ITEM`) and the
`anvil_update` hook, and `cargo test`: **20 passed, 0 failed** (`sdk-test.log`
quotes two `test result: ok.` lines: 20 library tests and the 0-test binary).

### The hook

`Hooks::anvil_update` (stamped, `hook:anvil_update`, side both) answers on both sides
with the same pure rule: the belt's size and a pouch in the right input make the left
stack with one more slot, `xp_cost` from the table and `material_cost = 1`; a nine-slot
belt answers `Flow::Cancel`, so no result. Both sides answer because the event fires on
both — the server's menu and the client's copy must agree.

### A `uses.json` name collision, fixed at the source of the record

`cargo horizon-mod check` warned that `type:Item` was "built field by field", and
`fits --build 0b14f8a` refused the package (`does not fit: 1 item changed`). Root cause is
the same class `ports/artifacts` recorded on 2026-11-20: `uses.json` is a **source-text
scan** that resolves a bare type name against the SDK surface, and our
`CommandArgumentValue::Item(..)` pattern in `action_of` was recorded as a build of the
SDK's content-declaration type `Item` — a type this port never touches. Renaming the SDK
variant is not possible, and an `as` alias on the import is resolved back to the variant
(measured: the record stayed), so the one match lives in a small `item_argument!` macro
(the scan does not expand macros) with a comment saying exactly why. `uses.json` is now
truthful: no `type:Item` entry, and `fits --build 0b14f8a` prints `fits`
(`sdk-fits-other.log`).

### Slice 2 ladder (pin `0a875da`, mixins `e59da90`)

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Every step ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0` and
`BUILD_LOCAL=1` (the SDK fetch and the launcher build are local).

| Step | Command | Result | Log |
|---|---|---|---|
| red | `cargo test` with the three new tests only | **18 × `E0425`**, `could not compile` | `upgrade-test-red.log` |
| tests | `cargo test --offline` | `test result: ok. 20 passed; 0 failed` + `TEST_EXIT:0` | `sdk-test.log` |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | `CLIPPY_EXIT:0`, no warning | `sdk-clippy.log` |
| format | `cargo fmt && cargo fmt --check` | `FMT_EXIT:0` | `sdk-fmt.log` |
| build ×2 | `rm -f Cargo.lock && cargo horizon-mod build` | both `BUILD_EXIT:0`, `cmp` identical | `sdk-build.log`, `sdk-build-second.log` |
| registry check | `cargo horizon-mod check toolbelt.hmod` | `48303 bytes, SHA-256 1eb80603…aa20b`, `CHECK_EXIT:0` | `sdk-check.log` |
| fits, pin | `cargo horizon-mod fits toolbelt.hmod --build 0a875da` | `0a875da  made for` | `sdk-fits.log` |
| fits, other | `… --build 0b14f8a` | `0b14f8a  fits`, `FITS_EXIT:0` | `sdk-fits-other.log` |
| gate | `python3 ports/tools/verify-sdk-package.py toolbelt` | `1/1 package(s) verified` | — |
| e2e | `build-slot.sh run --step e2e -- tools/e2e.sh` | `PASS` + `EXIT:0` | `toolbelt-e2e/e2e-launcher-0.2.2.log` |
| e2e control | `GAME=$CONTROL_GAME …` | `FAIL: a new belt is not size 2` + `EXIT:1` | `toolbelt-e2e/e2e-launcher-control-0.2.2.log` |
| e2e selftest | `SELFTEST=1 …` | `FAIL: SELFTEST: … (the check is alive)` + `EXIT:1` | `toolbelt-e2e/e2e-selftest-0.2.2.log` |
| log gate | `check-e2e-logs.py toolbelt-e2e --strict` | `logs=5 ok=5 missing-exit=0 bad-exit=0` | — |

The package: **48,303 B**, SHA-256
`1eb8060368a9f676606d19672b42367aae220502ea62c81e8209f32ac89aa20b`, **35 entries**
(`horizon-mod.toml`, `Cargo.toml`, `LICENSE`, `LICENSE-NOTICE.md`, `README.md`,
`src/lib.rs`, `src/runtime.rs`, `uses.json`, 23 `assets/toolbelt/**`, 4
`data/toolbelt/**`); **no `Cargo.lock`**; `uses.json` 331 entries, `made_for 0a875da`.
The two builds above were run after the in-game leg; the only change between the
package the leg played and the delivered bytes is `README.md` (documentation, packed but
not code), and a third build reproduced these exact bytes from the current sources.

### Files

| Action | Path |
|---|---|
| created | `data/toolbelt/horizon/item/pouch.json` (stick template, cooked-fuel removed: a plain 64-stack item) |
| created | `assets/toolbelt/items/pouch.json`, `assets/toolbelt/models/item/pouch.json` (byte-identical to the jar), `assets/toolbelt/textures/item/pouch.png` (byte-identical, 17,670 B) |
| created | `data/toolbelt/recipe/pouch.json` — the jar's `"sgs" / "l l" / "sls"` shaped recipe, its `neoforge:conditions` dropped like the belt's |
| edited | `src/runtime.rs` (the three rules), `src/lib.rs` (the pouch key, `anvil_update`, `anvil_upgrade`, the `item_argument!` macro), `horizon-mod.toml`/`Cargo.toml` (`0.2.2`, `[native] horizon = 0a875da…`) |
| created | `tools/craft_check.py` (both recipes + the belt pattern without its iron), `tools/anvil_check.py` (the eight steps + two controls) |
| edited | `tools/e2e.sh` (the `/toolbelt help` leg, the recipe leg, the anvil leg; `CTL` now comes from `launcher-game.sh env`) |

### In game (launcher-built package)

`PASS` + `EXIT:0`, `../_shared/evidence/toolbelt-e2e/e2e-launcher-0.2.2.log`. Verbatim:

```
help lists: 5 usages
belt recipe: 1 toolbelt:belt, 0 ingredients left
pouch recipe: 1 toolbelt:pouch, 0 ingredients left
belt pattern without iron: null
belt + leather -> result None, cost 0
step 2->3: result 'toolbelt:belt x1', cost 3, level 200
  taken: belt at slot 8 size 3, pouches 8->7, level 200->197
…
step 8->9: result 'toolbelt:belt x1', cost 30, level 137
  taken: belt at slot 8 size 9, pouches 2->1, level 137->107
nine-slot belt + pouch -> result None, cost 0, pouches 1->1
final readout: toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]
anvil PASS: a pouch takes a belt from two to nine slots at the jar's seven level steps, one pouch each, with the stored tool kept; leather and a nine-slot belt produce no result
```

Every assertion can fail: the leather leg is the same code path with the wrong second
item, the nine-slot leg is the table's missing tenth step, each level drop is checked
against the jar's own distinct step (a constant cost fails at step 2→3), and the tool
inside the belt is checked after every step (an upgrade that rebuilt the stack would lose
it). The control game (`GAME=$CONTROL_GAME`) fails at the first readout —
`FAIL: a new belt is not size 2` + `EXIT:1` (`e2e-launcher-control-0.2.2.log`) — and
`SELFTEST=1` fails as designed (`e2e-selftest-0.2.2.log`). `check-e2e-logs.py
toolbelt-e2e --strict`: `logs=5 ok=5 missing-exit=0 bad-exit=0`.

Two harness facts this leg needed (they cost four probe runs):

- **`ctl interact` with the belt in hand never opens the anvil**: the belt's own
  `right_click_block` takes the click and opens the belt menu. Select another hotbar
  slot first, or the "anvil" is really a 9-slot belt menu (its slot 300 is belt slot 0).
- **An anvil opened by `interact` is a station** (`ctl menu` → `"station": "Anvil"`) with
  inputs at **600/601** and the result at **650**; `click-slot` on the container ids
  300.. does nothing for it. Shift-click (`click-slot N shift`) is the path that moves
  the belt and the pouch in and the result out; the result slot's `components` (read
  with `ctl screen`) carry `toolbelt:belt_size`, which is what the e2e asserts before
  taking it.

## Recut to 11cd443 + launcher e2e click paths (0.2.3)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

The recorded first item of the next work after the SDK migration (see Gaps
after the migration) was a launcher-built e2e of the delivered package
including the two click paths (`right_click_block` then `use_item`), the menu
refresh and the sneak extract. This slice recuts the package to the campaign
pin `11cd443` and proves exactly that, in game, on the delivered bytes. No
behaviour feature was added: `src/lib.rs` and `src/runtime.rs` are unchanged
(runtime SHA-256 `5ae7bad62085…` before, after, and inside the package), and
only the pin identity, the version, and the e2e harness changed.

### Repin gate (logged first)

Full census: `../_shared/evidence/toolbelt-recut-11cd443/gate-repin.txt`
(a copy is in `recut-11cd443/` under this port's evidence). Slot status first:
5/5 running and a waiting queue, **no toolbelt orphan lease to adopt**, and
none was duplicated.

- The delivered 0.2.2 pin is actually `0a875da91dbb…` (manifest and
  `uses.json made_for`); the brief's `0b14f8a` label is the predecessor SDK
  dir that 0.2.0/0.2.1 were built against. The census therefore covers both
  old surfaces against `11cd4438f756…` (749 hooks → 819, additive).
- Variant-inclusive census of the 331 `uses.json` entries against the
  `11cd443` surface: **330 same hash, 0 changed, 1 assoc projection**.
  The one assoc id (`Component::Value`) is a projection of
  `trait:item::item_stack::Component`, whose hash `f8ba799e…` is identical at
  both pins with the `Value` associated type present. Compile at the new pin
  (below) is the deciding check and it passed.
- Hooks used, all present at `11cd443` with the same ids: `register`,
  `anvil_update` (both sides, cancellable), `right_click_block` (both,
  cancellable), `component_types`, `server_tick`, `menu_clicked`,
  `menu_closed`, `register_commands`, `run_mod_command`, and the belt part's
  `ItemPart::use_item` (both, replace). The `ItemPart` trait diff old to new
  is only the additive `get_equip_sound` method. `Command::op` is unchanged.
- Launcher-e2e click surfaces per part (pin `docs/horizon-ctl-commands.md`):
  the block path is `ctl interact X Y Z [FACE]` exercising
  `right_click_block`; the air path is `ctl use-item` exercising
  `ItemPart::use_item`; sneak is a held `ctl key shift down` parsed back
  from `ctl state` (`.player.sneaking`), because `interact --sneak` alone
  does not hold secondary-use at hook time in other ports' measured runs.
  Nothing was absent, so there is no `blocked(symbol)` part.
- `repin-port.sh toolbelt --bump patch` dry-run diff was pin plus version
  only (mixins unchanged); `--apply` then bumped `Cargo.toml` to match.

### What the in-game leg now proves (all on the recut bytes)

New legs in `tools/e2e.sh`, each with an exact `/toolbelt info` readout
before and after (the readout text is unchanged by the recut):

- **Bundle refusal** (container-bearing regression from the review-fix
  slice, beside the existing shulker-box leg): a fresh belt stays exactly
  `toolbelt:belt size=2 slots=0/2 contents=[]` after
  `/toolbelt put minecraft:bundle 1`, and the bundle stays in the inventory.
- **`right_click_block` insert**: a chest at (2,64,0) is clicked with the
  belt in hand and an iron axe in the off hand. The readout becomes exactly
  `toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]`, the
  off hand empties, the screen stays `playing` (the chest does not open),
  and the block is still `minecraft:chest`. Differential: the same click
  with an empty hand opens the chest (`screen` reads `container`), so the
  no-open assertion can fail.
- **`right_click_block` menu-open and menu refresh**: clicking the chest
  again (empty off hand) opens the belt menu (slot 300 shows the axe).
  While it is open, `/toolbelt put minecraft:iron_pickaxe 1` lands and the
  open menu refreshes parsed: slot 301 shows the pickaxe, slot 300 still
  shows the axe, the screen stays `container`, and the readout is exactly
  `toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_axe(1),1:minecraft:iron_pickaxe(1)]`.
- **Sneak extract through `use_item`** (air, aimed up): with shift held
  (parsed `sneaking=true`, released after and parsed `false`), the readout
  goes from the two-tool string above to exactly
  `toolbelt:belt size=2 slots=1/2 contents=[1:minecraft:iron_pickaxe(1)]`
  and the axe is back in the inventory.
- **Sneak extract through `right_click_block`** (block): shift held across
  the chest click empties the belt to exactly
  `toolbelt:belt size=2 slots=0/2 contents=[]`, the pickaxe reaches the
  inventory, and no chest opens.
- The existing `use_item` off-hand leg was strengthened to the same exact
  before/after readouts. All prior legs stay green in the same run: help
  (5 usages), put/take, stone and capacity refusals, menu click-to-take,
  full-inventory extraction safety, `craft_check.py` (both recipes craft,
  ingredients consumed, iron-less control empty) and `anvil_check.py`
  (2 to 9 slots at the jar's seven level costs, leather and nine-slot
  controls), plus the `CONTROL_GAME` leg (no belt, no command without the
  package).

Red-first record, honestly: the first strengthened run failed in the new
harness itself (`ctl select 0` is not a slot — selections are 1-based — and
`set -e` stopped the leg before any product assertion; `red1-launcher.log`).
After that harness fix, a second run failed only at anvil step 5 to 6 on
taking the result out (level and pouch counts raced under machine load,
while the result, cost and result components for that step had already
asserted correctly; `red2-launcher.log`). The rerun is green end to end.
Neither red run implicated the recut product code, and no product code was
changed for either.

### 0.2.3 ladder (evidence in `recut-11cd443/`)

Forwarded first (`BUILD_LOCAL` unset) per step; a scoped-local step was used
only where the forwarded attempt for that exact step is logged failing:

| Step | Route | Result |
|---|---|---|
| build x1 | forwarded | BUILD_EXIT:0, 48,360 B |
| unit | forwarded | 20 passed, TEST_EXIT:0 |
| clippy | forwarded | CLIPPY_EXIT:0, 0 warnings |
| fmt | forwarded | FMT_EXIT:0 |
| build x2 | forwarded | BUILD_EXIT:0, byte-identical |
| check | forwarded (HORIZON_SDK_BASE channel) | CHECK_EXIT:0, 0.2.3 native-1/11cd443/e59da90 |
| fits | forwarded failed exit 2 (signature mismatch on the remote download) → **scoped-local fits only** | `11cd443  made for`, FITS_EXIT:0 |
| verify-sdk-package | local script | 1/1 verified, VERIFY_EXIT:0 |
| launcher build | forwarded failed exit 127 (relative path) then exit 10 (remote lacks ALSA/udev dev files) → **scoped-local build only** | `native-11cd443-e4260a52c026`, toolbelt 0.2.3 compiled |
| e2e default | forwarded failed exit 127 then exit 1 (no CTL/GAME on the remote; legs are `--offscreen`) → **scoped-local e2e only** | PASS + EXIT:0 (`e2e-launcher-11cd443.log`) |
| e2e SELFTEST | scoped-local (same e2e step) | FAIL + EXIT:1 (`e2e-selftest-11cd443.log`) |

The package: **48,360 B**, SHA-256
`d4439eb1265c94d4a50bf31b4b6faf7fe523cf31127e876c68bc41f85b46d6e0`, **35
entries**, no packed `Cargo.lock`, `uses.json` 333 entries with
`made_for 11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`. It supersedes 0.2.2
(48,303 B, SHA-256 `1eb8060368a9f676606d19672b42367aae220502ea62c81e8209f32ac89aa20b`
at retired pin `0a875da`). Held, not published by this slice: the
orchestrator appends the Update record.

Changelog 0.2.3 for the publisher (verbatim):

"Recut to Horizon 11cd443 (mixins unchanged) and bumped to 0.2.3; no
behaviour change in the shipped code. The launcher-built in-game leg now
also proves the two click paths on the delivered bytes: a block click
inserts the off-hand tool without opening the chest, a block click opens
the belt menu and the open menu refreshes after a put, and a sneak extract
lands exactly through both the air and the block paths. A bundle is refused
like a shulker box. All prior legs (commands, refusals, menu click,
crafting recipes, anvil upgrade chain 2 to 9) re-proved green at the new
pin with exact readouts."

## Radial re-gate + swap key, slot-0 minimum (0.2.4)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review

### Gate first (logged)

Full census: `../_shared/evidence/toolbelt-radialtooltip/gate-grep.txt`.
Slot status first: 5/5 running (other ports), 12 waiting, **no toolbelt
orphan lease to adopt**, none duplicated.

- **Client→server action helper PRESENT at `11cd443`** (stamped, in-surface):
  `Registrar::register_key_mapping` registers upstream's swap key
  (`KeyRegistration::new("swap", "key.keyboard.r").label("key.toolbelt.open")`);
  `Hooks::input_key` fires for window and control-socket keys alike and reads
  the bound key back with `ClientHost::mod_key`; `ClientHost::send_chat`
  sends the line as the player's own chat to the server's `run_mod_command`,
  acting-player-scoped. Proven at this pin by `ports/utilityvest` (its radial
  swap keybind by exactly this route; its notes record that the
  `client_tick_post` + `consume_click` route never counted a click for a
  both-side mod in game) and `ports/ironjetpacks` (a `ctl key h tap` in-game
  leg toggles hover through the same route).
- The typed/raw **payload** surface is also present (`add_typed_payload`,
  `ClientHost::send_payload_to_server`, `IPayloadHandler`/`IPayloadContext`)
  but no port in this tree uses it; it is not needed because the action
  helper above is present and proven, so the helper path was taken.
- **`ItemPart::tooltip` surface present** (`hook:tooltip`, collect, client;
  also global `hook:item_tooltip`) — recorded as the fallback and **not
  taken**, because the helper path succeeded.

Verdict: **helper path** — slot-0 swap minimum. The full radial menu screen
(still blocked on choosing among slots/hotbar slots in a client screen) is
not part of this slice; only the swap key's slot-0 trade is implemented.

### What shipped

- **Keybind** `swap` (default `R`, label `key.toolbelt.open`, category
  `key.toolbelt.category` — both carried lang keys). A press while playing
  (`ClientHost::playing`) sends `/toolbelt swap` as the player's own chat;
  the key itself never mutates game state.
- **Server action** `/toolbelt swap` at permission level 0 (every player may
  trade; the other usages stay level 2). It finds the belt in the main
  inventory (not the main hand — the selected slot cannot be the swap's other
  side) and trades the main-hand stack with belt slot 0 under the pure
  `swap_decision` rule: an allowed held stack exchanges (into an empty slot
  0, or out of slot 0 into an empty hand); a held stack the belt refuses
  (plain stackable, belt, bundle, container) swaps nothing. The belt write
  lands first through its inventory place; a refused hand write restores the
  belt (the menu-click safety pattern), so no stack is duplicated or lost.
  Help now lists six usages.
- Pure rules in `src/runtime.rs`: `swap_decision`/`SwapDecision`,
  `swap_presses`, `SWAP_KEY_ID`/`SWAP_KEY_DEFAULT`/`SWAP_COMMAND`.

### TDD — red, then green

Tests first in `src/runtime.rs` (`a_swap_exchanges_an_allowed_held_stack_with_belt_slot_zero`,
`a_swap_refuses_a_plain_stack_and_an_empty_pair`,
`only_a_press_of_the_bound_swap_key_fires`). Red run (forwarded):
**23 compile errors** (`E0425`/`E0433`, `could not compile`), `TEST_EXIT:101`
(`unit-red.log`). Green after the minimal implementation: **23 passed**
(17 runtime + 6 glue), `TEST_EXIT:0`, re-run after `cargo fmt` touched
`lib.rs` on sync-back, still 23 passed.

### In game (launcher-built delivered bytes)

New leg in `tools/e2e.sh` after the sneak-extract legs, every step parsed:

- Setup exact: belt held, readout `toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]`;
  iron pickaxe selected and parsed held from `ctl inventory` (`.held.item`).
- `ctl key r tap` → held parses `minecraft:iron_axe`, readout becomes exactly
  `... contents=[0:minecraft:iron_pickaxe(1)]`, pickaxe inventory count 0.
- Reverse: select the axe (now held), `ctl key r tap` again → held parses
  `minecraft:iron_pickaxe`, readout restored exactly to the axe in slot 0.
- **Plain differential**: a held stone (64) + `ctl key r tap` → held still
  parses `minecraft:stone`, readout byte-identical before/after, stone count
  still 64. The gesture acted (the two directions above prove the key path)
  and the plain stack swapped nothing.
- `SELFTEST=1` now inverts **in this leg** (moved from the early stone block,
  so a selftest run proves every prior leg green first): it asserts the stone
  is in belt slot 0 and fails `FAIL: SELFTEST: ...` + `EXIT:1`.
- All prior recut legs re-proved green **in the same run**: bundle refusal,
  both click paths (`right_click_block` insert without opening the chest,
  empty-hand differential opens it; `use_item` air insert), menu-open and
  in-menu refresh, both sneak extracts exact, full-inventory safety,
  `craft_check.py` (both recipes, iron-less control), `anvil_check.py`
  (2→9 chain, leather and nine-slot controls), and the `CONTROL_GAME` leg.
  No screenshot was taken in this slice (helper path, no rendered claim);
  the tooltip fallback's vision requirement therefore does not arise.

### 0.2.4 ladder (evidence in `toolbelt-radialtooltip/`)

Forwarded first (`BUILD_LOCAL` unset) per step; scoped-local only where the
recut slice already logged a forwarded failure for that exact step:

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 23 compile errors, TEST_EXIT:101 |
| unit / clippy (pre-fmt) | forwarded | 23 passed TEST_EXIT:0 / CLIPPY_EXIT:0 |
| fmt | forwarded | FMT_EXIT:0 (sync-back touched `lib.rs`) |
| unit / clippy (post-fmt) | forwarded | 23 passed / CLIPPY_EXIT:0, 0 warnings |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical (`cmp`) |
| check | forwarded (HORIZON_SDK_BASE channel) | CHECK_EXIT:0, 0.2.4 native-1/11cd443/e59da90 |
| fits | **scoped-local only** (recut precedent: forwarded exit 2, signature mismatch on the remote download) | `11cd443  made for`, FITS_EXIT:0 |
| verify-sdk-package | local script | 1/1 verified, VERIFY_EXIT:0 |
| launcher build | **scoped-local only** (recut precedent: forwarded exit 127 path, then exit 10 remote lacks ALSA/udev) | `native-11cd443-c78a5f48885c`, toolbelt 0.2.4 compiled (one retry after a shared-cache "native build running" refusal) |
| e2e default | **scoped-local only** (recut precedent: forwarded exit 127, then exit 1 no CTL/GAME; legs are `--offscreen`) | PASS + `EXIT:0` (`e2e-launcher-0.2.4.log`) |
| e2e SELFTEST | scoped-local (same e2e step) | FAIL + `EXIT:1` (`e2e-selftest-0.2.4.log`) |

The package: **51,448 B**, SHA-256
`4a905746176496f75173cee5c17727ddc0a746818ec7c676645de60658316e83`, **35
entries**, no packed `Cargo.lock`, `uses.json` 363 entries with
`made_for 11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` (new stamped handles:
`hook:input_key` + fields, `method:Hooks::input_key`,
`method:KeyMappingsRegistrar::register_key_mapping`,
`method:prelude::ClientInputClientHost::{mod_key, playing}`,
`method:prelude::NetworkClientHost::send_chat`). Supersedes 0.2.3 (48,360 B,
SHA-256 `d4439eb1265c94d4a50bf31b4b6faf7fe523cf31127e876c68bc41f85b46d6e0`).
Runtime SHA-256 `a4896d15e9aeb7c3813fd2d63d2d42da6bc4d9ac4ead7e3b64590770a5a2a4a0`.
Held, not published by this slice: the orchestrator appends the Update record.

Changelog 0.2.4 for the publisher (verbatim):

"The swap key from upstream's radial menu, slot-0 minimum: the registered R
keybind (key.toolbelt.open, rebindable) now trades the held stack with belt
slot 0 through a stamped client-to-server action, proved in game in both
directions with exact readouts (a plain stackable in hand swaps nothing).
/toolbelt gains a level-0 swap usage for the same trade; help lists six
usages. No other behaviour changes."

## Tooltip belt lines (0.2.5)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Gate first (logged)

Full census: `../_shared/evidence/toolbelt-tooltiprow/gate-grep.txt`.
Slot status first: 5/5 running (other ports), 15 waiting, **no toolbelt
orphan lease to adopt**, none duplicated.

- **`ItemPart::tooltip` registration PRESENT at `11cd443`**:
  `method:ItemPart::tooltip` — `fn tooltip(&self, _: &dyn ClientHost, _:
  &mut TooltipEvent<'_>)`, side client, hook `hook:tooltip` (collect, the
  scoped part hook at `Item.appendHoverText`); `TooltipEvent` carries
  `stack: &ItemStack` and `lines: &mut Vec<(Text, u32)>` (`u32::MAX` keeps
  the text's own colour). The belt part is already attached in `register`,
  so no new registration is needed. Global `hook:item_tooltip` exists too
  and is not needed.
- **Component size read**: the port's `belt_size(stack)` already reads
  `toolbelt:belt_size` (`ItemStack::get(&SizeComponent)`, clamped 2..=9,
  missing reads 2) for info/menu/anvil; the tooltip reuses that read on the
  client stack. The in-game leg proves the client-side read specifically:
  the anvil's size-9 belt must show 7 upgrades, not the fresh-belt 0.
- **Lang key PRESENT**: carried `assets/toolbelt/lang/en_us.json` holds
  `"text.toolbelt.tooltip": "Upgrades: %s (%s slots)"`. Upstream's
  arguments (read from `gigaherz/ToolBelt` at the jar's commit, behaviour
  only — `ToolBeltItem.appendHoverText`): `size - 2` then `size`, i.e. the
  pouches taken beyond the base two, then the slot count. A fresh belt
  reads `Upgrades: 0 (2 slots)`; the nine-slot belt reads
  `Upgrades: 7 (9 slots)`.
- `Text::translate(key, Vec<Text>)` is in the surface (precedents at this
  pin: tiab, gmut, mekanismcovers, pocketstorage tooltips).

Verdict: **gate green** — implemented, no `blocked(symbol)` part. Version
0.2.5 verified unused against the registry entry on main (0.2.1, 0.2.2;
0.2.3/0.2.4 in open PRs).

### What shipped

- Pure rule in `src/runtime.rs`: `tooltip_args(size) -> (upgrades, slots)`
  (clamped read, `size - 2`, `size`) and `TOOLTIP_KEY`.
- Glue in `src/lib.rs`: `Belt::tooltip` pushes the one translated line with
  `u32::MAX` colour. Only the belt's part is asked, so a plain tool never
  gains the line.

### TDD — red, then green

Test first in `src/runtime.rs`
(`the_tooltip_line_counts_upgrades_beyond_the_base_two`: 2→(0,2), 3→(1,3),
9→(7,9), clamps 0→(0,2) and 40→(7,9), plus the lang key). Red run
(forwarded): **6 compile errors** (`E0425`, `could not compile`),
`TEST_EXIT:101` (`unit-red.log`). Green: **24 passed** (18 runtime + 6
glue), re-run after `cargo fmt`, still 24.

### In game (offscreen, launcher-built delivered bytes)

New leg in `tools/e2e.sh` after the anvil leg, in the same run as every
prior leg (swap-key R legs included, all green):

- The anvil's belt is parsed exact first:
  `toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]`.
  Survival inventory opened; the belt, a plain iron pickaxe and a plain
  diamond fixtures are found by parsed `ctl screen` slots and hovered at
  their parsed `ctl ui` bounds centres (`ctl scroll-at X Y 0`,
  the pocketstorage hover shape).
- **Vision (read-opened PNGs, `tooltiprow/tooltip-*.png`)**: the belt frame
  shows the tooltip box verbatim — `Tool Belt` / `Upgrades: 7 (9 slots)` —
  matching the parsed size-9 readout in the same run (the chat at the
  frame's left shows it too). The plain pickaxe frame shows only
  `Iron Pickaxe` plus vanilla's attribute lines (`4 Attack Damage`,
  `1.2 Attack Speed`) — **no belt line**. The plain diamond frame shows
  `Diamond` only. Vision and parsed component agree; no stop-and-report
  case arose.
- **Pixel differential** (dark-fill count scoped to the inventory region):
  belt 60,940 > diamond 42,196 in the default run. `SELFTEST=1` inverts it
  in this leg (moved from the swap leg, so every prior leg proves green
  first): belt 64,544 vs diamond 45,418, the flipped assertion fails
  `FAIL: SELFTEST: ...` + `EXIT:1`.
- Harness facts this leg needed (recorded, not product changes): the
  parsed screen/ui replies can be slot-less under load (both parses retry),
  the whole-frame pixel count drifts with the world behind the GUI (the
  count is scoped to the inventory region), and the End dragon killed the
  survival fixture mid-hover in one run (a Resistance effect covers the
  few hover seconds; one selftest frame was the death screen).

### 0.2.5 ladder (evidence in `toolbelt-tooltiprow/`)

Forwarded first (`BUILD_LOCAL` unset) per step; scoped-local only where
that exact step's forwarded attempt is logged failing in this slice:

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 6 compile errors, TEST_EXIT:101 |
| unit / clippy | forwarded | 24 passed TEST_EXIT:0 / CLIPPY_EXIT:0 |
| fmt | forwarded | FMT_EXIT:0, FMTCHECK_EXIT:0 |
| unit (post-fmt) | forwarded | 24 passed, TEST_EXIT:0 |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical (`cmp` via sha256) |
| check | forwarded (HORIZON_SDK_BASE channel) | CHECK_EXIT:0, 0.2.5 native-1/11cd443/e59da90 |
| fits | forwarded failed FITS_EXIT:2 (`no SDK release for a build starting 11cd443` on the remote) → **scoped-local fits only** (signature-mismatch precedent, radialtooltip slice) | `11cd443  made for`, FITS_EXIT:0 |
| verify-sdk-package | local script | 1/1 verified, VERIFY_EXIT:0 |
| launcher build | forwarded failed exit 10 (remote lacks ALSA/udev dev files) → **scoped-local build only** (radialtooltip precedent) | `native-11cd443-d7e4f77762ae`, toolbelt 0.2.5 compiled |
| e2e forwarded | forwarded | E2E_EXIT:1, `no exported game for toolbelt` on the remote (`e2e-forwarded-attempt.txt`) |
| e2e default | **scoped-local only** (offscreen precedent, radialtooltip slice: forwarded has no CTL/GAME for this script) | PASS + `EXIT:0` (`e2e-launcher-0.2.5.log`) |
| e2e SELFTEST | scoped-local (same e2e step) | FAIL + `EXIT:1` (`e2e-selftest-0.2.5.log`) |

The package: **52,440 B**, SHA-256
`d2672b3926e3181910c90563f27c5dd626aa86dadb90c616e31af0637e1d368c`, **35
entries**, no packed `Cargo.lock`, `uses.json` 379 entries with
`made_for 11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` (new stamped handles:
`hook:tooltip` + fields, `method:ItemPart::tooltip`,
`handle:text::Text::translate`). Supersedes 0.2.4 (51,448 B,
SHA-256 `4a905746176496f75173cee5c17727ddc0a746818ec7c676645de60658316e83`).
Runtime SHA-256 `0caa37c4418d5e3b44acdd8058723812b5bc895b4d47506e4aa0b6a4a81a0403`.
Held, not published by this slice (0.2.4 was just published as PR #2106):
the orchestrator appends the Update record.

Changelog 0.2.5 for the publisher (verbatim):

"The belt's tooltip line, from upstream's appendHoverText: hovering the
belt now reads Upgrades: N (M slots), N the pouches it took beyond the
base two and M its current slot count, read from the belt_size component
(a fresh belt reads Upgrades: 0 (2 slots), the anvil's nine-slot belt
reads Upgrades: 7 (9 slots)). Proven in game by read-opened offscreen
hover screenshots over the size-9 belt, a plain pickaxe and a plain
diamond in the same run, with the pixel differential inverted under
SELFTEST. No other behaviour changes."

## Full radial menu screen (0.2.6)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Adoption note (provider-outage respawn): the predecessor's gate, runtime
geometry/pick rules, first glue and e2e leg were on disk with manifests bumped
to 0.2.6 and a built candidate package; this slice re-verified each from the
logs/tree, adopted what held, and redid the steps that did not (below).

### Gate first (logged, adopted)

Full census: `../_shared/evidence/toolbelt-radialmenu/gate-grep.txt` (slot
status first: 5/5 running other ports, **no toolbelt orphan lease**, none
duplicated). Upstream semantics cited from gigaherz/ToolBelt (R opens the
wheel on the down edge gated on an allowed hand + a found belt; radii 30/60,
items at 45; sector `i` centred on `((i/n)+0.25)*2PI+PI`; mouse-release pick
or R-release under `releaseToSwap`; click-outside and Escape cancel). Pin
surface at `11cd443` PRESENT on every part: `ScreensClientHost::{mod_screen_open,mod_screen,mod_screen_close}`,
`hook:screen_render_post` + `DrawContext::{fill,text,text_width,size,item_stack}`,
`hook:screen_mouse_button_pressed_pre`, `hook:screen_closing`,
`hook:client_tick_post`, and the 0.2.4 `input_key`+`mod_key`+`send_chat` route
generalised to a level-0 `/toolbelt pick <slot>`. Precedents in tree:
controlling, smithingtemplateviewer, keybindbundles. Verdict: **gate green**,
no `blocked(symbol)` part; wearing/Curios is not this slice.

### What shipped

- Pure rules in `src/runtime.rs`: `sector_center`/`sector_at` at upstream's
  radii and angles (hub and outside the ring pick nothing), `pick_decision`
  (any-slot form of the swap rule), `pick_command`.
- Glue in `src/lib.rs`: R press opens the mod's own screen (`open_radial`,
  client belt read through `PlayerRef::inventory`); `screen_render_post`
  draws the dimmed wheel — one tile per belt slot at the sector centres with
  the stored stack's icon and slot number, the `Tool Belt` hub, and anchor
  buttons whose per-frame rects `ctl ui` reads back; a mouse press on a
  sector queues that slot's pick, anywhere else queues the click-outside
  close (`screen_mouse_button_pressed_pre`, drained in `client_tick_post`);
  `screen_closing` forgets the wheel. Server: `/toolbelt pick <slot>` (level
  0) over the same `swap_with_slot`.
- Deviations from upstream (recorded in the gate): R release with no sector
  picked retains the 0.2.4 slot-0 tap instead of upstream's default
  release=cancel (`releaseToSwap=false` is its off-by-default option); all
  belt slots are shown (upstream's `displayEmptySlots=true` shape) instead of
  occupied-only; the Insert (-1) sector and the `cycle.*` keys are not ported;
  sectors are filled tiles (upstream's own no-circles fallback shape) rather
  than wedges; the pick is taken on mouse press, upstream picks on release.

### Defects found on adoption and fixed (each proved in game)

1. **Stale-binary probe.** The predecessor's first probe (`probe1.log`) used a
   launcher game built before its `inventory()` client-read fix, so the wheel
   never opened (`screen":"playing"`, read-opened PNG shows no wheel). The
   0.2.6 e2e run failed its earlier slot-0 swap leg for the same reason. After
   a fresh launcher build the wheel opens (`screen":"mod"`, probe3).
2. **Key release never reached `input_key` while the screen was open**
   (probe2: `r up` left `screen":"mod"` and the held pickaxe unswapped). While
   a screen is open the release arrives as the screen's own key event, so
   `screen_key_released_pre` now queues the retained slot-0 tap, and
   `client_tick_post` also polls the bound key (`is_key_down`): a wheel left
   idle with the key up queues the tap. Queue precedence, unit-tested:
   sector pick > click-outside close > tap, taken once. Probe3 after the fix:
   release closes to `playing`, held becomes the axe, slot 0 reads back the
   pickaxe.
3. **1px icons.** `DrawContext::item_stack` takes its size in GUI pixels; the
   first build passed `1.0`, drawing a speck (visible in the probe2 PNG). The
   icon is now 16px (`RADIAL_ICON_EDGE`); the e2e radial PNG shows the pickaxe
   and axe icons on their tiles.

### TDD — red, then green

Predecessor red (forwarded): 18 compile errors, TEST_EXIT:101
(`unit-red.log`). Adoption red for the tap queue (forwarded): `E0599`/`E0433`
on `take_radial_action`/`queue_radial_tap`/`RadialAction`, TEST_EXIT:101
(`unit-red3.log`). Green: **30 passed** (22 runtime + 8 glue), including
`a_key_release_queues_the_slot0_tap_once`; clippy collapsible-if in the new
poll fixed, then CLIPPY_EXIT:0.

### In game (offscreen, launcher-built delivered bytes)

All prior legs green in the same run as the new radial leg
(`e2e-launcher-0.2.6.log`, PASS + EXIT:0):

- **Pick from the screen**: belt `[0:iron_pickaxe, 1:iron_axe]`, a second
  pickaxe held; `ctl key r down` parses `screen":"mod"`; clicking the parsed
  slot-1 anchor (`ctl ui` bounds) makes the held stack parse
  `minecraft:iron_axe` with exact readout
  `toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_pickaxe(1),1:minecraft:iron_pickaxe(1)]`
  (slot 0's pickaxe kept, the held pickaxe landed in slot 1), screen closed.
- **Plain-stackable differential**: stone held, sector 1 picked from the
  screen swaps nothing (readout byte-identical, stone count 64).
- **Cancel**: Escape closes the parsed screen to `playing`, swaps nothing.
- **SELFTEST=1** inverts the pick after every prior leg:
  `FAIL: SELFTEST: picking belt slot 1 from the wheel left the axe held` +
  EXIT:1 (`e2e-selftest-0.2.6.log`).
- **Swap both directions** (leg 13, `ctl key r tap`): exact readouts both
  ways, plain stone swaps nothing — green again after the release-routing fix.
- **Vision (read-opened PNGs)**: `radial-open.png` shows the dimmed wheel,
  `Tool Belt` hub, pickaxe icon on tile 0 and axe icon on tile 1, matching the
  parsed `[0:iron_pickaxe,1:iron_axe]` readout in the same frame. The three
  tooltip frames agree with their parsed legs as at 0.2.5 (`Upgrades: 7 (9
  slots)` verbatim over the size-9 belt, no belt line over the plain pickaxe,
  name-only over the diamond). No stop-and-report case arose.
- Prior recut legs (menu, both click paths, sneak extracts, recipes, anvil,
  tooltip pixel differential) all green in the same run.

### 0.2.6 ladder (evidence in `toolbelt-radialmenu/`)

Forwarded first (`BUILD_LOCAL` unset) per step; scoped-local only where that
exact step's forwarded attempt is logged failing:

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | TEST_EXIT:101 (predecessor `unit-red.log`; adoption `unit-red3.log`) |
| unit / clippy | forwarded | 30 passed TEST_EXIT:0 / CLIPPY_EXIT:0 (`sdk-test5.log`, `sdk-clippy3.log`) |
| fmt | forwarded check + local apply | `cargo fmt -p toolbelt` clean, FMT_EXIT:0 (`sdk-fmt3.log`); `--all` also reformats the SDK's own build.rs path deps, so the gate is the package-scoped check |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical sha256 (`sdk-build4.log`, `sdk-build5.log`) |
| check | forwarded | CHECK_EXIT:0, 0.2.6 native-1/11cd443/e59da90 (`sdk-check2.log`) |
| fits | forwarded failed FITS_EXIT:2 (`no SDK release for a build starting 11cd443`) → **scoped-local fits only** (signature-mismatch precedent) | `11cd443  made for`, FITS_EXIT:0 (`sdk-fits-local2.log`) |
| verify-sdk-package | local script | 1/1 verified (`verify-sdk-package2.log`) |
| launcher build | forwarded failed exit 10 (remote lacks ALSA/udev dev files, `launcher-build-forwarded2.log`) → **scoped-local build only** | LAUNCHER_EXIT:0 (`launcher-build-local3.log`) |
| e2e forwarded | forwarded | E2E_EXIT:1, no exported game/CTL on the remote (`e2e-forwarded-attempt.txt`) → **scoped-local e2e only** (offscreen precedent) |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.6.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.6.log`) |

The package: **59,871 B**, SHA-256
`33082c2e829324fd2d25d8467f9bf20c9fa684ccee75be3fa79df07f23046018`, **35
entries**, no packed `Cargo.lock`, `uses.json` 465 entries with
`made_for 11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` (new stamped handles:
`hook:screen_key_released_pre` + fields, `method:Hooks::screen_key_released_pre`,
`method:prelude::ScreensClientHost::{mod_screen_open,mod_screen,mod_screen_close,is_key_down}`).
Supersedes 0.2.5 (52,440 B,
SHA-256 `d2672b3926e3181910c90563f27c5dd626aa86dadb90c616e31af0637e1d368c`).
Runtime SHA-256 `2f165989658f5769d91ffef45cd383ae0f648773e3004ae2191233c75fc8a75e`.
Held, not published by this slice: the orchestrator appends the Update record
via the publisher. The predecessor's failed first e2e (stale launcher binary)
is kept as `superseded-e2e-launcher-0.2.6-stalebinary.log`.

Changelog 0.2.6 for the publisher (verbatim):

"The full radial menu screen, gated first on the pin's client screen surface: pressing the swap key (R by default) now opens the wheel over the world, one sector per belt slot at upstream's angles and radii with the stored stacks' icons, and clicking a sector trades the held stack with that belt slot (new level-0 /toolbelt pick). Letting the key go with no sector picked keeps the slot-0 tap, a click outside the ring cancels, and Escape cancels. Proven in game offscreen: picking belt slot 1 with a pickaxe held makes the held stack the axe with the exact /toolbelt info readout, a plain stackable picked from the screen swaps nothing, Escape swaps nothing, the pick inverted under SELFTEST, and every prior leg (swap both directions, recipes, anvil upgrades, tooltip) green in the same run. The Insert sector and cycle keys are not ported yet."

## Wearing gate (audit-only, no bump, 2026-12-14)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Pin `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`. Slot status first: 3/5 running (other ports), **no toolbelt orphan lease to adopt**, none duplicated. Full census: `../_shared/evidence/toolbelt-wearing/gate-grep.txt`; report: `var/migration/slice-toolbelt-wearing.md`. The silentgear curios precedent was re-derived fresh, not inherited; the two surfaces it did not weigh (`PlaceProvider`, vanilla body slot 41) were measured and judged below.

Upstream semantics (gigaherz/ToolBelt clone `4ffdb40`, behaviour only; the jar's class inventory confirms the same finders/attachment/layer classes): two worn sources behind one finder chain — `BeltFinder.addFinder` inserts at head and `findBelt` returns the first present (`BeltFinder.java:14-30`), the own belt slot registers always and Curios only when loaded (`ToolBelt.java:195-200`), so Curios wins when both exist and the own slot is disabled under AUTO then (`ConfigData.java:224-226`). Curios slot `belt` size 1 bound by the `CuriosTags.BELT` tag (`ToolBelt.java:294-297,417-419`), finder scanning every handler for a belt (`BeltFinderCurios.java:27-71`). Own slot is a serializable player attachment (`slot/BeltAttachment.java:63-69,304-334`) with a menu equip slot (`slot/BeltSlotMenu.java:59`), death-drop/respawn-copy (`BeltAttachment.java:132-191`). Worn tick: `PlayerTickEvent.Post` -> attachment `onWornTick` -> `tickAllSlots` -> each stored item's `IItemInBelt.onWornTick` (`BeltAttachment.java:120-130,352-361`; `belt/ToolBeltItem.java:193-252`) — no item in the upstream tree implements `IItemInBelt`. Render layer: belt+buckle definitions added to player/humanoid renderers, drawn only for a found belt (`client/ToolBeltClient.java:95-123`; `client/ToolBeltLayer.java:65-87`). Radial switch: R opens only with an allowed hand and a found belt, binding that getter; a pick re-resolves `findBelt` server-side and writes through it (`client/ToolBeltClient.java:197-201`; `network/SwapItems.java:40-92`).

Pin verdicts per part at `11cd443`:

- **Slot registration: absent.** No slot registrar trait; `hook:mod_slot_will_change` is an owner-called notification ("the game does not know these slots", `crates/horizon-mod-vocab/src/hooks/mod_slot_will_change.rs:11-12`), `hook:mod_slot_changed` likewise, both recorded `none (Curios' SlotChangeEvent[.Pre])`; `NamedSlotGroup` is storage only, evaluators match vanilla names today (`item/types.rs:341-348`).
- **Storage/equip: backends exist, equip path absent.** `PlaceProvider`/`ItemPlace::Mod` ("stacks live where the mod keeps them (a player's attachments)", `block/item_place.rs:277-305`), player attachments (`Holder::Player`, host-less codec fn pointers, `horizon-mod-runtime/src/attachments.rs:138-146,357-372`) and vanilla body slot 41 (`set_inventory_slot` takes any item, `host/players.rs:1455-1471`; `inventory_slots` server readback 0..42, `:466-474`) are storage backends. None is equippable: `InventoryMenu` has no 41/42 slot, `ItemPlace` has no place for 41 (this port's tested `place_of(41) == None`; utilityvest records the same), the entity-items handler refuses body contents not named `equippable` (`entity/entity_capability.rs:252-256`), and `MenuSlotPlace::ModItem` backs a worn stack's *contents*, not equipping into the place (`item/menu_slot_place.rs:39-54`).
- **Client/ctl readback: absent for worn sources.** The wheel reads `PlayerRef::inventory` (main inventory only, `host/players.rs:460-465`; `local_belt` in `src/lib.rs`); `living_equipment(Body)` is None for a player ("a player has no body or saddle slot", `host/living.rs:191-195`); `ctl inventory` does not report slot 41 (measured in-tree, `ports/utilityvest/tools/e2e-screen.sh:183-189`).
- **Worn tick: dispatch present, source absent.** `hook:player_tick_post` exists (both sides); `ItemPart::inventory_tick` enumerates only 0..35/armour 100..103/off hand -106, no mod place. No worn source to tick and no `IItemInBelt` consumer in the jar.
- **Renderer registration: present, source absent.** `hook:register_entity_layers` + `hook:register_layer_definitions` (client) are catalogued with zero in-tree port precedents; upstream draws only for a found worn belt.
- **Radial pick from worn: blocked by the above.** `/toolbelt pick` binds the main-inventory belt (`swap_with_slot`); the wheel opens only from that same main-inventory read.

Verdicts: wearing `blocked(no worn-belt equip/client-readback surface at 11cd443 — no mod-slot registration (hook:mod_slot_will_change is an owner-called notification only); PlaceProvider/player-attachment/body-41 are server storage backends with no equip GUI or ItemPlace, and client/ctl readback excludes worn sources)`; worn tick and renderer `blocked(no worn-belt source)`. **Audit-only: no code change, no bump** (0.2.7 verified unused; nothing lands to publish). No TDD red was written: with no expressible worn rule there is no behaviour to test red-first. The one harness change is in `tools/e2e.sh` only (not in the package): a Resistance guard before the anvil leg, same documented dragon-kill flake as the tooltip leg — two attempts died on the dead screen at the nine-slot control (`e2e-launcher-attempt1/2-dragonkill.txt` in the wearing evidence), a third hit the known load race on the taken-belt read (`attempt3-loadrace.txt`); the rerun is green end to end.

Ladder on the unchanged 0.2.6 bytes (evidence in `toolbelt-wearing/`; forwarded first per step, `BUILD_LOCAL` unset): unit 30 passed TEST_EXIT:0, clippy CLIPPY_EXIT:0, fmt FMT_EXIT:0, build x2 BUILD_EXIT:0 byte-identical (sha256 `33082c2e829324fd2d25d8467f9bf20c9fa684ccee75be3fa79df07f23046018`, `cmp` equal to the delivered file), check CHECK_EXIT:0; fits forwarded FITS_EXIT:2 (`no SDK release for a build starting 11cd443`) → scoped-local fits only (channel base, full pin hash) `11cd443 made for` FITS_EXIT:0; verify-sdk-package VERIFY_EXIT:0; launcher forwarded LAUNCHER_EXIT:127 (path) then exit 10 (remote lacks ALSA/udev) → scoped-local build only LAUNCHER_EXIT:0; e2e forwarded EXIT:1 (missing CTL, no exported game) → scoped-local e2e only: default PASS + EXIT:0 (`e2e-launcher-0.2.6.log`, radial slot-1 pick, tooltip and swap legs green same run), SELFTEST FAIL + EXIT:1 (`e2e-selftest-0.2.6.log`); `check-e2e-logs.py toolbelt --strict` and `toolbelt-wearing` both exit 0. Screenshots read-opened in this slice (`radial-open.png`: Tool Belt hub, pickaxe tile 0, axe tile 1, chat readout agreeing with the parsed leg; `tooltip-belt.png`: `Upgrades: 7 (9 slots)` verbatim) — no renderer claim is made, and the inventory frame's belt-less player model agrees with the blocked renderer verdict. Package stays **0.2.6, 59,871 B**, sha256 `33082c2e829324fd2d25d8467f9bf20c9fa684ccee75be3fa79df07f23046018`; **not publishable as a new version** (no behaviour change; 0.2.6 itself is already published, PR #2136), and none is attempted.

## Dyed belt + recut to 7ec3f5b (0.2.7)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Owner-directed dispatch during repin adoption (2026-12-14): `var/migration/repin-execution-7ec3f5b.md`
had not landed, so the local pin `ports/_shared/pins/horizon-7ec3f5b`, SDK
`ports/_shared/sdk/7ec3f5b` and launcher 0.2.109 were verified locally instead
(recorded here per the dispatch override). Slot status first: 5/5 running
(other ports), 11 waiting, **no toolbelt orphan lease to adopt**, none
duplicated. Full gate census: `../_shared/evidence/toolbelt-dyedbelt/gate-grep.txt`.

### Recut first (recorded before any new behaviour)

The delivered 0.2.6 named `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`; the
manifest pin moved to `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0` unchanged) and the per-port SDK
cache was staged from `ports/_shared/sdk/7ec3f5b`. Census of the 0.2.6
`uses.json` (465 entries) against the `7ec3f5b` surface: **465 same hash, 0
changed, 0 absent** (`recut-census.txt`) — none of the enumerated breaking
subset (`entity_inside`, `living_breathe`, `server_list_ping`,
`Block.scaffolding_collision`, `SceneBlock.light`, `SpecialModelPart.item_transform`)
is used. Forwarded unit at the new pin before new behaviour: **30 passed**,
TEST_EXIT:0 (`sdk-test-recut.log`). **No glue adaptation was needed**; the
runtime carried over byte-identical into the dye work below.

### Gate first (jar inventory, not the name)

The 2.2.10 jar carries no dyed-belt item and no shaped dyed recipe: the belt
item's model switches on `toolbelt:has_custom_color` to
`toolbelt:item/dyed_belt` (grayscale tintable texture `dyed_belt.png`, 3,528 B,
sha256 `9073cfed…e2e`), and the predicate is exactly
`itemStack.has(DataComponents.DYED_COLOR)` (upstream `HasCustomColor.java:24`;
jar class strings in `ClientEvents$ModBusEvents`/`ToolBeltLayer` agree). Pin
surfaces at `7ec3f5b`, per part: `minecraft:crafting_dye` recipe type PRESENT
(pin `crafting.rs:1306,1961,1097-1099`; prepared 26.3 leather dye recipes are
the same shape); `minecraft:dyed_color` PRESENT with vanilla `apply_dyes`
(`crafting.rs:1255-1280`); the custom condition property PRESENT via
`Hooks::item_model_property` (precedent `ports/powah` slice 35); the
`minecraft:dye` tint leaf PRESENT. **Verdict: gate green, no `blocked(symbol)`
part.** Wearing re-gate at `7ec3f5b` (checklist in
`evidence/toolbelt-wearing/gate-grep.txt`): the only relevant additions are
`hook:menu_slot_pickup` and the `MenuSlotPlace.ModItem` wire variant (contents
of a stack at a mod place, not equipping into it); slot registration, equip
GUI/ItemPlace and client/ctl worn readback are unchanged-absent, so the
wearing verdicts stand re-pinned — see the wearing rows in Coverage. No
wearing code landed.

### Upstream defect fixed

**The 2.2.10 jar ships the dyed model and predicate but no recipe that can
produce a dyed belt** (no `belt_dyed.json` in `data/toolbelt/recipe/`; the
datagen `Recipes` class contains no dye recipe). The port carries the recipe
the upstream datagen declares (`ToolBelt.java:383-393`, generated
`belt_dyed.json` in the newer clone): `minecraft:crafting_dye`, dye
`#minecraft:dyes`, group `dyed_armor`, target/result `toolbelt:belt`. A user
would notice only that dyeing now works as the model always promised.

### What shipped

- Content: `data/toolbelt/recipe/belt_dyed.json` (above);
  `assets/toolbelt/models/item/dyed_belt.json` (the jar's layered model);
  `assets/toolbelt/textures/item/dyed_belt.png` (byte-identical to the jar);
  `assets/toolbelt/items/belt.json` now the jar's conditional — on
  `toolbelt:has_custom_color`, the dyed model with a `minecraft:dye` tint
  (default -1), else the plain belt model.
- Pure rules in `src/runtime.rs`: `HAS_CUSTOM_COLOR_PROPERTY`,
  `DYED_COLOR_COMPONENT`, `RED_DYE_COLOR`, `dyed_look` (the property answered
  exactly when the stack carries `dyed_color`), and `mixed_dye_color`
  (vanilla's average-scaled-by-intensity mix, pinned by test like the pin's
  own `apply_dyes` checks).
- Glue in `src/lib.rs`: `Hooks::item_model_property` answers only this mod's
  property, from the drawn stack's own `minecraft:dyed_color` patch presence
  (`belt_looks_dyed`, upstream's presence test — no colour decode).

### TDD — red, then green

Tests first in `src/runtime.rs` (`a_dyed_belt_draws_dyed_and_a_plain_belt_does_not`,
`dye_mixing_is_vanillas_average_scaled_by_intensity`: one red dye =
`0xB02E26`, blue over red = `0xAD5398`, no colours = none). Red run
(forwarded): **12 × `E0425`**, TEST_EXIT:101 (`unit-red.log`). Green:
**32 passed**, re-run after fmt, still 32 (`sdk-test-final.log`); clippy
caught one hex-grouping lint in a test literal (`0xAD53_98`), fixed and
re-run clean.

### In game (offscreen, launcher-built delivered bytes)

New leg in `tools/e2e.sh` after the tooltip leg, in the same run as every
prior leg (radial pick, swap both directions, recipes, anvil 2 to 9 and the
tooltip differential all green, plus the no-package control leg):

- **Craft** (`tools/dye_check.py`): belt + stone crafts nothing (result
  parsed null). Belt + one red dye crafts exactly one `toolbelt:belt` whose
  result slot parses `{"minecraft:dyed_color":11546150}` — 11546150 =
  `0xB02E26`, one red dye exactly; taking the result leaves belt count 1 and
  red dye 0 (both ingredients consumed). The driver holds a stone when it
  interacts with the table: with the belt selected, the interact would take
  the belt's own `right_click_block` instead of opening the table (the anvil
  leg's documented trap; the first dyed run failed vacuous on exactly that,
  `e2e-launcher-attempt3-dyed-none.log`, then a short probe proved the craft
  before the full run, `probe-dye.log`).
- **Hover**: the inventory screen parses both belts, told apart only by the
  component (slot 7 carries `dyed_color`, slot 0 carries none). Hover
  screenshots at the parsed ui bounds (`dyedrow/dyed-belt.png`,
  `dyedrow/plain-belt.png`).
- **Vision (read-opened PNGs)**: the dyed frame shows the slot-7 belt icon
  visibly **red** (red strap, dark buckle) beside the brown plain belt in
  slot 0, and its tooltip reads `Tool Belt` / `Upgrades: 0 (2 slots)` /
  `Dyed`. The plain frame's tooltip over slot 0 has no `Dyed` line. Vision
  and the parsed component agree in both frames; no stop-and-report case
  arose. The radial frame (`Tool Belt` hub, pickaxe tile 0, axe tile 1,
  chat readout `[0:iron_pickaxe,1:iron_axe]`) and the size-9 tooltip frame
  (`Upgrades: 7 (9 slots)` verbatim) also agree with their parsed legs in
  this same run.
- **Pixel differential**: strongly-red pixels in the inventory region,
  dyed frame 180 vs plain frame 99. The plain frame's baseline is the dyed
  belt's own icon in slot 7 (visible in both frames; the plain hover's
  tooltip box occludes part of it), so the count is supporting evidence
  only — the same-frame red-vs-brown icons above are the tint proof, and a
  failed condition or tint source draws no red icon at all.
- **SELFTEST=1** inverts in this leg (moved from the radial leg, so a
  selftest run proves every prior leg green first): the flipped blue
  expectation (`0x3C44AA`) fails against the parsed `0xB02E26` —
  `FAIL: SELFTEST: …` + `EXIT:1` (`e2e-selftest-0.2.7.log`).

### 0.2.7 ladder (evidence in `toolbelt-dyedbelt/`)

Queue state when placement was chosen: local slots saturated (5/5 running,
11-17 waiting through the slice), so every compile step forwarded
(`BUILD_LOCAL` unset, bare `cargo horizon-mod` via PATH) except where the
fresh logged forwarded failure of the exact step forced scoped-local. The
first forwarded build died on the then-stale remote tool
(`unknown asset kind "calls"`, `sdk-build1.log`); after both machines
rebuilt/pin-synced the tool, forwarded build/check/fits/unit all pass bare.
The pin-built tool was also installed to local `~/.cargo/bin` (previous
11cd443 binary kept as `.bak-11cd443`) so the local launcher build could run.

| Step | Route | Result |
|---|---|---|
| unit (recut, pre-dye) | forwarded | 30 passed, TEST_EXIT:0 (`sdk-test-recut.log`) |
| unit (red) | forwarded | 12 x E0425, TEST_EXIT:101 (`unit-red.log`) |
| unit / clippy | forwarded | 32 passed TEST_EXIT:0 / CLIPPY_EXIT:0 (`sdk-test-final.log`, `sdk-clippy2.log`; first clippy run caught one hex-grouping lint in a test, `sdk-clippy.log`) |
| fmt | forwarded | FMT_EXIT:0, FMTCHECK_EXIT:0 (`sdk-fmt.log`) |
| build x2 | scoped-local x1 + forwarded x1, byte-identical | BUILD_EXIT:0 both, sha256 `f88d21ed…503e8e` (`sdk-build2-local.log`, `sdk-build-forwarded.log`); the first forwarded attempt died on the then-stale remote tool, `unknown asset kind "calls"` (`sdk-build1.log`), before both machines rebuilt the pin tool |
| check | forwarded (HORIZON_SDK_BASE channel) | CHECK_EXIT:0, 0.2.7 native-1/7ec3f5b/e59da90, 64,994 B (`sdk-check.log`) |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 (`sdk-fits-forwarded.log`) |
| verify-sdk-package | local script | 1/1 verified, VERIFY_EXIT:0 (`verify-sdk-package.log`) |
| launcher build | forwarded failed exit 7 (remote has no 7ec nightly/export, `launcher-build-forwarded3.log` after two path 127s); released launcher 0.2.109 then refused the SDK `calls` asset exit 10 locally (`launcher-build-local.log`, `launcher-build-local2.log`) → **scoped-local with `HORIZON_LAUNCHER_OVERRIDE`** (pin-built launcher, shared `launcher-pinbuilt-7ec3f5b` retry identical tag) | `native-7ec3f5b-2834ed7c4f2e`, toolbelt 0.2.7 compiled, LAUNCHER_EXIT:0 (`launcher-build-local4.log`) |
| e2e forwarded | forwarded | E2E_EXIT:1, remote has no 7ec export/nightly (`e2e-forwarded-attempt.log`) |
| e2e default | scoped-local (offscreen leg; queue 5/5 saturated, 11 waiting) | PASS + `EXIT:0` (`e2e-launcher-0.2.7.log`), control leg included |
| e2e SELFTEST | scoped-local (same e2e step) | FAIL + `EXIT:1` (`e2e-selftest-0.2.7.log`) |

The package: **64,994 B**, SHA-256
`f88d21ed10f86a589eb03e5ea4e356a2665f1d5237db68b3cb0c21a72a503e8e`, **38
entries**, no packed `Cargo.lock`, `uses.json` 474 entries with
`made_for 7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (new stamped handles:
`hook:item_model_property` + fields, `method:Hooks::item_model_property`,
`type:ItemModelPropertyEvent` + fields). Supersedes 0.2.6 (59,871 B,
SHA-256 `33082c2e829324fd2d25d8467f9bf20c9fa684ccee75be3fa79df07f23046018`
at `11cd443`). Runtime SHA-256
`d0e25598b79cba855624792d3ef3ab9ecf0f2fca7e312621eca9bca582e10dff`.
Held, not published by this slice: the orchestrator appends the Update record
via the publisher.

Changelog 0.2.7 for the publisher (verbatim):

"Recut to Horizon 7ec3f5b (mixins unchanged; every used surface identical)
and the dyed belt: a belt with a dye in a crafting grid now crafts one belt
carrying that exact dyed_color, and the belt draws its tinted dyed model
whenever the colour is present, keeping its slots and upgrades. Proven in
game offscreen: belt + one red dye crafts exactly dyed_color 0xB02E26 with
both ingredients consumed (belt + stone crafts nothing), the dyed belt's
hover frame draws the red-tinted model against the plain belt's brown, the
colour assertion inverted under SELFTEST, and every prior leg (radial pick,
swap key, recipes, anvil upgrades, tooltip) green in the same run. Wearing
the belt remains blocked: re-gated at 7ec3f5b, no equip/client-readback
surface has landed."

## Radial remainder: Insert sector + cycle keys, wearing re-gate (0.2.8)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Adoption note (provider-outage respawns + owner stop/resume): the gate and the
TDD red (31 × E0425/E0433, TEST_EXIT:101, `unit-red.log`) came from a
predecessor and were re-verified from the artifacts, not redone. The
implementation, ladder and in-game legs were finished here; the owner pause
left `STOPPED.md` in the evidence dir, and this resume fixed only harness
defects (below), assertions unchanged.

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand)

Fresh census `../_shared/evidence/toolbelt-radialremainder/wearing-regrep.txt`
against the 7ec3f5b surface: curio 0, accessor 0; `hook:mod_slot_will_change`
still the owner-called notification; `PlaceProvider` is a storage backend
only (`MenuSlotPlace::ModItem` backs a stack's contents, not equipping);
`PlayerRef::inventory` still main-inventory only. Verdicts re-pinned
unchanged: wearing `blocked(no worn-belt equip/client-readback surface at
7ec3f5b)`; worn tick and renderer `blocked(no worn-belt source)`; radial-from-worn
`blocked(no client worn-belt readback)`. No wearing code landed.

### Gate for the remainder (GREEN, two recorded deviations)

Upstream: the wheel appends one insert item last (`RadialMenuScreen.java:219-224`),
whose click is `trySwap(-1)` — server-side first-empty (merging first, which
this port's non-stackable-only rule makes unreachable); cycle keys are
in-wheel only, hover +/-1 with wraparound, swap on release
(`RadialMenuScreen.java:286-313`). Pin surfaces were all proven in the
0.2.4-0.2.7 slices. Deviations carried: (a) the insert sector is always shown
as the last sector (this port already shows every slot, so the -1 action
stays reachable; an empty-hand insert then swaps nothing server-side);
(b) cycle keys act directly while the wheel is open — comma = previous,
period = next (upstream registers both unbound) — queueing a
`/toolbelt cycle next|prev` exchange resolved server-side from the tracked
last-traded slot, the press-model equivalent of hover-plus-release.

### What shipped

- Pure rules in `src/runtime.rs`: `insert_target` (first empty slot),
  `cycle_target`/`CycleDirection` (occupied walk with wraparound, skipping
  empties; from none, next = first occupied, prev = last), the cycle key ids
  and defaults, `INSERT_COMMAND`/`CYCLE_NEXT_COMMAND`/`CYCLE_PREV_COMMAND`.
- Glue in `src/lib.rs`: two more registered keybinds; the wheel gains the
  insert sector (`+` tile, last of `slots+1` sectors, anchor button labelled
  `+`); `screen_key_pressed_pre` queues a cycle exchange while the wheel is
  open; the client tick sends insert/cycle lines like pick; server
  `/toolbelt insert` (first empty, occupied untouched, empty/refused/full
  move nothing) and `/toolbelt cycle next|prev` (level 0), both recording the
  last-traded slot; help lists ten usages.

### TDD — red adopted, green here

Red (predecessor, forwarded): 31 compile errors, TEST_EXIT:101
(`unit-red.log`). Green: **37 passed** (27 runtime + 10 glue), TEST_EXIT:0
(`unit-green.log`, post-fmt `sdk-test-final.log`); clippy CLIPPY_EXIT:0;
fmt FMT_EXIT:0. One glue compile error on the way (inventory slot index is
`u32`, not `usize`) fixed in the new helper only.

### Harness defects found and fixed (no assertion changed)

1. `cycle_with_key` echoed its screen lines to stdout, which the caller
   captured as the held stack — the first cycle assertion compared against
   the echo text. Fixed by sending those echoes to stderr (`e2e.sh`).
2. The anvil leg's `fresh_anvil` open failed twice in a row on the second
   (own-leg) anvil run with `no face of block [2, 64, 0] is visible`:
   `interact` raycasts and earlier mouse-driven legs had turned the view.
   `tools/anvil_check.py` now faces the block (`look-at-block`) and retries
   the open three times; the station assertion is unchanged — no step
   proceeds until an anvil station is open. Attempts kept as
   `e2e-launcher-attempt1-cyclecapture.log`, `attempt2-anvilopen.log`,
   `attempt3-anvilface.log`, `attempt4-anvilface2.log` (all FAIL + EXIT:1).

### In game (offscreen, launcher-built delivered bytes, same run)

Setup exact: anvil-seeded nine-slot belt holding pickaxe slot 0 + shovel
slot 2 with slot 1 empty; a chat pick of slot 2 sets the tracked slot.
Then, each with parsed held stack and exact `/toolbelt info` readout:

- cycle next (period, wheel open) wraps 2->0: held `minecraft:iron_pickaxe`,
  readout `... contents=[0:minecraft:iron_shovel(1),2:minecraft:iron_axe(1)]`.
- cycle next skips empty slot 1 (0->2): held `minecraft:iron_axe`, readout
  `[0:minecraft:iron_shovel(1),2:minecraft:iron_pickaxe(1)]`.
- cycle prev (comma) 2->0: held `minecraft:iron_shovel`, readout
  `[0:minecraft:iron_axe(1),2:minecraft:iron_pickaxe(1)]`.
- cycle prev wraps 0->2: held `minecraft:iron_pickaxe`, readout
  `[0:minecraft:iron_axe(1),2:minecraft:iron_shovel(1)]`.
- Insert sector click (+ anchor from parsed ui bounds): held empty, readout
  `slots=3/9 contents=[0:minecraft:iron_axe(1),1:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]`
  — the held pickaxe in the first empty slot 1, occupied slots untouched.
- Empty-hand insert: held stays empty, readout byte-identical.
- SELFTEST inverts at the end of this leg: `FAIL: SELFTEST: the empty-hand
  insert left the hand empty (observed held: 'none'), the insert check is
  alive` + EXIT:1 (`e2e-selftest-0.2.8.log`), after every prior leg green.
  The dyed leg's own inversion is unreachable in a selftest run.
- Same default run (`e2e-launcher-0.2.8.log`, PASS + EXIT:0): dyed leg
  (belt + red dye = `dyed_color` 11546150 = 0xB02E26 exact, both consumed,
  belt + stone null), radial-open pick, swap both directions + plain
  differential, recipes, anvil 2->9 at the jar's costs (run twice: the
  cycle setup and its own leg), tooltip differential, control leg.
- Vision (read-opened PNGs in the evidence dir): `radial-open.png` shows
  pickaxe tile 0, axe tile 1 and the `+` insert tile over the Tool Belt hub
  agreeing with the parsed size-2 readout; `radial-insert.png` shows the
  crowded size-9 wheel with the `+` tile, axe/shovel icons and the cycle
  swap chat lines agreeing; `tooltip-belt.png` shows `Upgrades: 7 (9 slots)`
  verbatim; `dyed-belt.png` shows the red-tinted belt icon in slot 7 with
  `Upgrades: 0 (2 slots)` / `Dyed`, agreeing with the parsed component.
  No stop-and-report case arose.

### 0.2.8 ladder (evidence in `toolbelt-radialremainder/`)

Queue state at placement: saturated at dispatch (5/5, 11 waiting), idle at
resume (0/5, 0 waiting); compile steps forwarded bare-PATH, e2e scoped-local
Tier L (offscreen leg + pin-built launcher override, forwarded attempts
logged: launcher exit 127 then 7, e2e missing CTL on the remote).

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded (predecessor) | 31 compile errors, TEST_EXIT:101 (`unit-red.log`) |
| unit / clippy / fmt | forwarded | 37 passed TEST_EXIT:0 / CLIPPY_EXIT:0 / FMT_EXIT:0 (`sdk-test-final.log`, `sdk-clippy.log`, `sdk-fmt.log`) |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical |
| check | forwarded (SDK base channel) | CHECK_EXIT:0, 0.2.8 native-1/7ec3f5b/e59da90, 68,638 B |
| fits | forwarded | `7ec3f5b  made for` (full pin), FITS_EXIT:0 |
| verify-sdk-package | local script | 1/1 verified, VERIFY_EXIT:0 |
| launcher build | forwarded exit 127/7 → **scoped-local with `HORIZON_LAUNCHER_OVERRIDE`** | `native-7ec3f5b-225d1929df36`, toolbelt 0.2.8 compiled, LAUNCHER_EXIT:0 |
| e2e forwarded | forwarded | EXIT:1, missing CTL on the remote (`e2e-forwarded-attempt.log`) |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.8.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.8.log`) |
| gates | local | `check-slice.py toolbelt --strict` exit 0; `check-e2e-logs.py toolbelt --strict` exit 0 (13 logs) and on the slice dir exit 0 (7 logs) |

The package: **68,638 B**, SHA-256
`8679187ee460d60673a18993482332f726c18e5842fb961117505e5ee12394c3`, **38
entries**, no packed `Cargo.lock`, `uses.json` with `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (new stamped handles include
`hook:screen_key_pressed_pre` + fields and `method:Hooks::screen_key_pressed_pre`).
Supersedes 0.2.7 (64,994 B, SHA-256
`f88d21ed10f86a589eb03e5ea4e356a2665f1d5237db68b3cb0c21a72a503e8e`). The two
harness-only fixes after the build (`e2e.sh`, `anvil_check.py`) are not
packed; the delivered bytes are unchanged since the builds above (sha256
re-measured after the e2e runs). Held, not published by this slice: the
orchestrator appends the Update record via the publisher.

Changelog 0.2.8 for the publisher (verbatim):

"The radial remainder: the wheel gains upstream's insert sector (always the
last sector here), which puts the held stack into the first empty belt slot
leaving occupied slots untouched — an empty hand inserts nothing — and the
two cycle keys (comma previous, period next, while the wheel is open) trade
the held stack directly with the next or previous occupied belt slot,
wrapping around and skipping empty slots. Proven in game on a nine-slot
belt holding tools in slots 0 and 2 only: each cycle direction parsed the
held stack and the exact /toolbelt info readout, insert landed in slot 1
with slots 0 and 2 untouched, empty-hand insert changed nothing, inverted
under SELFTEST, and every prior leg (dyed belt, radial pick, swap, recipes,
anvil upgrades, tooltip) green in the same run. Wearing the belt remains
blocked: re-gated at 7ec3f5b, no equip/client-readback surface has landed."

## Server config family + wearing re-gate (0.2.9)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

No new pin since the radial slice, so the checklist was re-derived from
`../_shared/evidence/toolbelt-radialremainder/wearing-regrep.txt` against the
byte-identical 7ec3f5b surface (`../_shared/evidence/toolbelt-serverconfig/gate-grep.txt`):
no slot registrar, `PlaceProvider`/`MenuSlotPlace::ModItem` storage-only,
client readback main-only, no worn tick/renderer source. Verdicts re-pinned
unchanged: wearing `blocked(no worn-belt equip/client-readback surface at
7ec3f5b)`, worn tick/renderer `blocked(no worn-belt source)`, radial-from-worn
`blocked(no client worn-belt readback)`. No wearing code landed.

### Gate (upstream semantics corrected the brief's phrasing)

Upstream `ConfigData.java`: server `whitelist`/`blacklist` default `[]`
(:104/:108), `allowAllNonStackableItems` default **true** (:112), common
`anvilUpgrading` default AUTO (:137, enabled = ON or AUTO-without-sewingkit
:217-218). `isItemStackAllowed` (:249-267): whitelist forces in, blacklist
forces out, else `allowAllNonStackableItems && maxStackSize == 1`. So the
flag can never admit stone at either value — stone enters only via the
whitelist; flag=false admits nothing by default. The brief's
"allow-stackables" assertion was therefore implemented through its upstream
route (whitelist), and the deviation is recorded in the gate log. Pin
surface PRESENT (rangedpumps/bhc precedent, proven in game):
`register_configs` + `ModConfig::new(ROOT, ConfigKind::Server, defaults)`,
`config_loading`/`config_reloading` handing back `ConfigFile::text`.

### What shipped

- Pure rules in `src/runtime.rs`: `Policy` reshaped to upstream precedence
  (whitelist > blacklist > `allow_all_non_stackable && max_stack <= 1`; this
  port's hard belt/bundle/container refusal stands above the whitelist —
  the nesting repair, recorded deviation); `ServerConfig` (the four keys)
  with `policy()`/`anvil_enabled()` (AUTO = enabled, sewing kit absent),
  `parse_config`/`format_config` (upstream key names, tolerant parse);
  `pick_decision_with`/`swap_decision_with` under a configured policy.
- Glue in `src/lib.rs`: registers `toolbelt-server.toml` (server kind, one
  file carrying `anvilUpgrading` too — upstream keeps it common; deviation
  recorded), parses it into `State::config` on loading/reloading, snapshots
  the policy into every insert path (command put, off-hand click, swap/pick,
  insert sector) and gates `anvil_update` on `anvil_enabled()`.

### TDD — red, then green

Tests first (reshaped Policy literals + whitelist-precedence, flag-off and
config round-trip tests): forwarded red **15 compile errors**, TEST_EXIT:101
(`unit-red.log`). Green: **39 passed**, TEST_EXIT:0 (`sdk-test-final.log`);
clippy CLIPPY_EXIT:0; fmt FMT_EXIT:0. One unused-import warning fixed.

### In game (offscreen, launcher-built 0.2.9 bytes, same run)

- Phase 1 (defaults): the game-written `toolbelt-server.toml` under the
  scratch home parses exact (`whitelist = []`, `blacklist = []`,
  `allowAllNonStackableItems = true`, `anvilUpgrading = auto`), and a fresh
  belt's stone put is refused byte-identical (readout
  `toolbelt:belt size=2 slots=0/2 contents=[]` before and after, stone
  count stays 64).
- Phase 2 (rewritten + same world relaunched): `whitelist = ["minecraft:stone"]`,
  `blacklist = ["minecraft:iron_pickaxe"]`,
  `allowAllNonStackableItems = false`, `anvilUpgrading = off`. Then:
  `/toolbelt put minecraft:stone 1` -> readout exactly
  `slots=1/2 contents=[0:minecraft:stone(1)]`, stone count 64->63;
  an unlisted axe put -> refused, readout byte-identical, axe count 1;
  the blacklisted pickaxe put -> refused, readout byte-identical, count 1
  (conjunctive with the flag-off denial; blacklist precedence itself is
  unit-proven); a belt + pouch in a real anvil -> result `none`.
- SELFTEST=1 inverts the configured expectation in this leg (moved from the
  radial leg): `FAIL: SELFTEST: the whitelisted stone entered the belt
  (observed readout: '...contents=[0:minecraft:stone(1)]'), the config check
  is alive` + EXIT:1 (`e2e-selftest-0.2.9.log`).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.9.log`) with every prior
  leg green: dyed (0xB02E26 exact), radial pick/cycle/insert, swap, recipes,
  anvil 2->9 (twice), tooltip, control. Vision read-opened:
  `radial-open.png` (pickaxe/axe/`+` tiles agreeing with the parsed
  readout) and `dyed-belt.png` (red icon + `Dyed` line) agree; the config
  leg itself makes no screenshot claim (parsed readouts only).
- Harness defects (no assertion changed): the fresh-anvil open flaked once
  more under load (teleport arrival) — waits lengthened in
  `tools/anvil_check.py` and the config leg's anvil block; attempt kept as
  `e2e-launcher-attempt1-anvilopen.log`. Not packed.

### 0.2.9 ladder (evidence in `toolbelt-serverconfig/`)

Queue at placement: 3/5 running, 0 waiting at dispatch; compiles forwarded
bare-PATH, launcher/e2e scoped-local (forwarded attempts logged: launcher
exit 7, e2e exit 127 path).

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 15 compile errors, TEST_EXIT:101 (`unit-red.log`) |
| unit / clippy / fmt | forwarded | 39 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical, 71,835 B |
| check | forwarded | CHECK_EXIT:0, 0.2.9 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for` (full pin), FITS_EXIT:0 |
| verify-sdk-package | local | 1/1 verified, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> scoped-local override | `native-7ec3f5b-239d042c0751`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.9.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.9.log`) |
| gates | local | `check-slice.py --strict` exit 0; `check-e2e-logs.py --strict` exit 0 |

The package: **71,835 B**, SHA-256
`ec3b227eb6e0b221fca6182241866a59b81ac70f8a2b6640f67f7848f20cee41`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (new stamped handles include
`hook:register_configs`/`config_loading`/`config_reloading` and the
`Config`/`ConfigFile`/`ConfigKind` types). Supersedes 0.2.8 (68,638 B,
SHA-256 `8679187ee460d60673a18993482332f726c18e5842fb961117505e5ee12394c3`).
Held, not published by this slice.

Changelog 0.2.9 for the publisher (verbatim):

"The server config, upstream's keys in toolbelt-server.toml: whitelist and
blacklist force items in and out of the belt (whitelist winning), the
allowAllNonStackableItems flag gates the default rule, and anvilUpgrading
off disables the anvil upgrade. Proven in game across a relaunch with the
rewritten file: the defaults refuse stone byte-identical, whitelisting
stone with the flag off admits exactly one stone (count dropping 64 to 63),
an unlisted axe and the blacklisted pickaxe stay refused, and the anvil
gives no result with upgrading off — inverted under SELFTEST, with every
prior leg (dyed belt, radial cycle and insert, swap, recipes, anvil chain,
tooltip) green in the same run. Wearing the belt remains blocked: re-gated
at 7ec3f5b, no equip/client-readback surface has landed."

## Occupied-only radial display + wearing re-gate (0.2.10)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

Fresh id census (`../_shared/evidence/toolbelt-occupieddisplay/wearing-regrep.txt`):
curio 0, accessor 0; `hook:mod_slot_will_change` remains the owner-called
notification ("the game does not know these slots"); `PlaceProvider` storage
only; client readback main-only. Verdicts re-pinned unchanged: wearing
`blocked(no worn-belt equip/client-readback surface at 7ec3f5b)`, worn
tick/renderer `blocked(no worn-belt source)`, radial-from-worn
`blocked(no client worn-belt readback)`. No wearing code landed.

### Gate

Upstream visibility (`RadialMenuScreen.java:229-236,264`): a slot sector
shows iff occupied or `displayEmptySlots`; insert shows iff
`!displayEmptySlots && !allVisible && inHand.count > 0`; no visible item
shows the EMPTY hub text. `displayEmptySlots` is a client config key,
default false (`ConfigData.java:189-192`). Pin surfaces PRESENT: client
config registration (`ConfigKind::Client`, keybindspurger precedent),
wheel anchor labels via `ctl ui`, count-parameterised sector geometry, and
the client main-hand read (`LivingRef::hand_item`). Full census:
`../_shared/evidence/toolbelt-occupieddisplay/gate-grep.txt`.

### What shipped

- Pure rules in `src/runtime.rs`: `visible_sectors`/`VisibleSector`
  (occupied-or-display slot rule + insert condition) and
  `parse_display_empty_slots`/`format_client_config`.
- Glue in `src/lib.rs`: registers `toolbelt-client.toml` (client kind) and
  parses `displayEmptySlots` into `State`; the wheel now draws/builds
  anchors for the visible sectors only (rebuilt when belt, hand or setting
  changes them), the mouse press maps through the visible list, and the hub
  shows EMPTY when nothing is visible. This replaces the 0.2.8
  always-shown deviation: on a full belt the insert sector is now hidden
  upstream-style, and with `displayEmptySlots=true` every slot shows and
  insert never does. Cycle/swap semantics are unchanged (server-side).

### TDD — red, then green

Tests first (`only_occupied_slots_and_the_insert_sector_show_by_default`,
`the_client_config_carries_display_empty_slots`): forwarded red **14 compile
errors**, TEST_EXIT:101 (`unit-red.log`). Green: **41 passed**,
TEST_EXIT:0 (`sdk-test-final.log`); clippy clean after one collapsible-if
fix; fmt FMT_EXIT:0.

### In game (offscreen, launcher-built 0.2.10 bytes, same run)

- Size-9 belt, tools in slots 0 and 2 only, tool in hand: parsed wheel
  labels exactly `0,2,+`; screenshot `radial-insert.png` (read-opened)
  shows axe tile 0, shovel tile 2 and the `+` tile over the hub agreeing.
  Picking slot 2 through the cycle legs trades exact (held + readout each
  way, as at 0.2.8); the insert click lands in slot 1 leaving 0 and 2
  untouched.
- Empty hand: parsed labels exactly `0,1,2` (insert filled slot 1 by then;
  no `+`), screenshot `radial-emptyhand.png` shows the three occupied
  tiles only; Escape closes, and `/toolbelt insert` itself is inert
  (held empty, readout byte-identical).
- Client config phase: game-written `toolbelt-client.toml` defaults
  `displayEmptySlots = false`; rewritten `true` + relaunch (server config
  reset to defaults in the same scratch home) -> a size-2 belt with only
  slot 0 occupied shows parsed labels exactly `0,1`; screenshot
  `radial-displayempty.png` shows tile 0 with its icon, tile 1 empty, no
  `+`. Vision and parsed labels agree in all three frames.
- SELFTEST inverts in this last leg (moved from the server-config leg):
  `FAIL: SELFTEST: displayEmptySlots=true showed widgets '0,1' (flipped
  expectation '0,+' fails as it must), the visibility check is alive` +
  EXIT:1 (`e2e-selftest-0.2.10.log`; attempt1 with the wrong polarity kept).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.10.log`): dyed, radial
  pick/cycle/insert, swap, recipes, anvil 2->9, tooltip, server config
  (whitelist/flag/blacklist/anvil-off), control. Harness fixes (not packed):
  expected empty-hand labels corrected to the post-insert occupied set;
  server config reset before the client phase relaunch.

### 0.2.10 ladder (evidence in `toolbelt-occupieddisplay/`)

Queue at placement: 4/5 running, 0 waiting at dispatch; compiles forwarded
bare-PATH, launcher/e2e scoped-local offscreen (forwarded attempts logged:
launcher exit 7, e2e exit 127 path).

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 14 compile errors, TEST_EXIT:101 |
| unit / clippy / fmt | forwarded | 41 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical, 73,331 B |
| check | forwarded | CHECK_EXIT:0, 0.2.10 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 |
| verify-sdk-package | local | 1/1, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> scoped-local override | `native-7ec3f5b-01372ef3747f`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.10.log`; attempts 1-2 kept) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.10.log`) |
| gates | local | check-slice/check-e2e-logs exit 0 (recorded after this section) |

The package: **73,331 B**, SHA-256
`b3ef1b3bb18c806327fceb42d85cc57822d65ce499d485a5d079fc84c7224d2f`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19`. Supersedes 0.2.9 (71,835 B,
SHA-256 `ec3b227eb6e0b221fca6182241866a59b81ac70f8a2b6640f67f7848f20cee41`).
Held, not published by this slice.

Changelog 0.2.10 for the publisher (verbatim):

"The radial wheel now shows what upstream shows: occupied belt slots only,
plus the insert sector when a tool is in hand and not every slot is already
visible — and nothing at all (an EMPTY hub) when the belt is empty. The
client displayEmptySlots setting in toolbelt-client.toml restores the
show-every-slot shape and hides insert. Proven in game offscreen: parsed
wheel widgets are exactly slots 0, 2 and insert on a nine-slot belt holding
only those tools, the insert sector vanishes with an empty hand (and the
insert action itself stays inert), displayEmptySlots=true shows every slot
with no insert across a relaunch, all read open from the screenshots and
inverted under SELFTEST, with every prior leg (config, dyed belt, cycle and
insert trades, swap, recipes, anvil, tooltip) green in the same run.
Wearing the belt remains blocked: re-gated at 7ec3f5b, no
equip/client-readback surface has landed."

## releaseToSwap + wearing re-gate (0.2.11)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

Fresh id census (`../_shared/evidence/toolbelt-releasetoswap/wearing-regrep.txt`):
curio 0, accessor 0, `PlaceProvider` storage-only, no registrar, client
readback main-only. Verdicts re-pinned unchanged: wearing
`blocked(no worn-belt equip/client-readback surface at 7ec3f5b)`, worn
tick/renderer `blocked(no worn-belt source)`, radial-from-worn
`blocked(no client worn-belt readback)`. No wearing code landed.

### Gate

Upstream (`RadialMenuScreen.java:164-187`, `GenericRadialMenu.java:110-125`,
`ConfigData.java:177-180`): client `releaseToSwap` default **false**; the
tick sees the open key up -> `processClick` trades the hovered item (none
hovered -> click-outside close). Pin surfaces PRESENT on all three release
routes (input-key, screen-key-released with its pointer mouse, tick poll —
upstream's own shape), hover sector resolvable at release and stored per
render frame, client config persisted across relaunch (0.2.10 file).
Census: `../_shared/evidence/toolbelt-releasetoswap/gate-grep.txt`.

### What shipped

- Pure rules in `src/runtime.rs`: `release_action` (setting off = retained
  slot-0 tap; on = hovered slot pick / insert / inert close) and the
  `ClientDisplay` struct carrying both client keys
  (`parse_client_display`/`format_client_display` replace the 0.2.10 pair).
- Glue in `src/lib.rs`: `releaseToSwap` parsed from `toolbelt-client.toml`
  into `State::client`; per-frame hovered sector stored on the wheel; all
  three release routes (screen-key with its live pointer, input-key, tick
  poll) resolve through `queue_radial_release`/`release_action`. Default
  false keeps the slot-0 tap byte-identical to 0.2.4-0.2.10.

### TDD — red, then green

Tests first (release decision table + client config round-trip): forwarded
red **15 compile errors**, TEST_EXIT:101 (`unit-red.log`). Green: **42
passed**, TEST_EXIT:0 (`sdk-test-final.log`); clippy clean; fmt FMT_EXIT:0.

### In game (offscreen, launcher-built 0.2.11 bytes, same run)

Setup: `releaseToSwap = true` rewritten across a relaunch (written default
`false` asserted on disk first; `displayEmptySlots` reset false), nine-slot
belt holding pickaxe slot 0 + shovel slot 2, axe in hand, parsed labels
exactly `0,2,+`:

- Pointer hovered over slot 2's parsed anchor (`ctl scroll-at`, no press):
  screenshot `radial-release-hover.png` (read-opened) shows the slot-2 tile
  in its hover shade with the shovel icon, agreeing with the parsed
  anchor/readout. Open key let go -> held parses `minecraft:iron_shovel`,
  readout exactly `[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]`.
- Hub control: pointer over the hub centre (parsed from anchor bounds),
  let go -> wheel closes inert: held still the shovel, readout
  byte-identical; `radial-release-hub.png` shows no tile highlighted.
- Empty-hand control: hover slot 2 + let go -> extracts the axe (held
  parses `minecraft:iron_axe`), readout exactly
  `slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]`.
- SELFTEST inverts in this leg (moved from the client-display leg):
  `FAIL: SELFTEST: letting go over slot 2 traded it (observed held:
  'minecraft:iron_shovel'), the release check is alive` + EXIT:1
  (`e2e-selftest-0.2.11.log`).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.11.log`): default
  client config keeps the slot-0 tap (existing swap leg, both directions +
  plain differential), plus dyed, radial pick/cycle/insert, occupied
  display, server config, recipes, anvil 2->9, tooltip, control.
- Harness defects (not packed; attempts kept): fresh-anvil aim flaked
  repeatedly under saturation — diagnosed by probe (west-face aim) and
  fixed in `tools/anvil_check.py` (west-face `look-at-block`, aim-settle
  loop verified via `looking-at`, longer offer waits); one SELFTEST
  polarity bug in the driver check (string vs int positions) caught by the
  attempt2 log. Attempts 1-4 + selftest attempts 1-2 kept in evidence.

### 0.2.11 ladder (evidence in `toolbelt-releasetoswap/`)

Queue at placement: 4/5 running, 0 waiting at dispatch, saturating to 5/5 +
12 waiting during the e2e attempts; compiles forwarded bare-PATH,
launcher/e2e scoped-local offscreen (forwarded attempts logged: launcher
exit 7, e2e exit 127 path).

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 15 compile errors, TEST_EXIT:101 |
| unit / clippy / fmt | forwarded | 42 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | BUILD_EXIT:0 both, byte-identical, 74,716 B |
| check | forwarded | CHECK_EXIT:0, 0.2.11 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 |
| verify-sdk-package | local | 1/1, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> scoped-local override | `native-7ec3f5b-7f540584a0de`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.11.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.11.log`) |
| gates | local | check-slice/check-e2e-logs exit 0 (recorded after this section) |

The package: **74,716 B**, SHA-256
`81ab7891fdd49c8005a0537ef259a6aafc3859dc7ac08b1d212464109910bc95`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19`. Supersedes 0.2.10 (73,331 B,
SHA-256 `b3ef1b3bb18c806327fceb42d85cc57822d65ce499d485a5d079fc84c7224d2f`).
Held, not published by this slice.

Changelog 0.2.11 for the publisher (verbatim):

"The client releaseToSwap setting: with it on in toolbelt-client.toml,
letting go of the open key trades the sector under the pointer instead of
the retained slot-0 tap (the default, unchanged). Proven in game offscreen
on a nine-slot belt holding tools in slots 0 and 2: hovering slot 2 and
letting go trades exactly that slot (parsed held stack and exact readout),
letting go over the hub changes nothing, and an empty-hand release over a
slot extracts it — inverted under SELFTEST, with every prior leg (dyed
belt, radial pick/cycle/insert, occupied display, swap, recipes, anvil,
tooltip, configs) green in the same run. Wearing the belt remains blocked:
re-gated at 7ec3f5b, no equip/client-readback surface has landed."

## allowClickOutsideBounds + wearing re-gate (0.2.12)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

Fresh id census (`../_shared/evidence/toolbelt-clickoutsidebounds/wearing-regrep.txt`):
curio 0, accessor 0, `PlaceProvider` storage-only, no registrar, client
readback main-only, no worn tick/renderer source. Verdicts re-pinned
unchanged: wearing `blocked(no worn-belt equip/client-readback surface at
7ec3f5b)`, worn tick/renderer `blocked(no worn-belt source)`,
radial-from-worn `blocked(no client worn-belt readback)`. No wearing code.

### Gate (one correction to the brief's phrasing)

Upstream (`GenericRadialMenu.java:452`, `ConfigData.java:185-188`): a sector
is selected iff angle-in-sector **and** `d >= radiusIn` **and**
(`d < radiusOut` or the key on) — outside-bounds extends selection beyond
the *outer* radius only; the hub interior never selects. The brief's
"just inside hub radius" point was therefore implemented as just *outside
the outer radius* (distance 80 on slot 2's ray, parsed from the anchor
geometry), with the hub centre as the inert control. Pin surfaces PRESENT:
press event with pointer, count-parameterised sector geometry, persisted
client config, proven trade route. `clipMouseToCircle` shares upstream's
OR but also warps the pointer; not ported, so outside selection here is
gated on this key alone (recorded). Census:
`../_shared/evidence/toolbelt-clickoutsidebounds/gate-grep.txt`.

### What shipped

- Pure rule in `src/runtime.rs`: `sector_at_with` (distance rule with the
  outside extension; `sector_at` delegates with it off) and the
  `allow_click_outside_bounds` client key in `ClientDisplay`.
- Glue in `src/lib.rs`: press, hover (render) and release-hover resolution
  all pass the setting; default false is byte-identical to 0.2.11.

### TDD — red, then green

Tests first (outside/hub distance table + client config round-trip):
forwarded red **10 compile errors**, TEST_EXIT:101 (`unit-red.log`).
Green: **43 passed**, TEST_EXIT:0 (`sdk-test-final.log`); clippy/fmt clean.

### In game (offscreen, launcher-built 0.2.12 bytes, same run)

Launcher note: forwarded build exit 7 (remote Nightly not synced — known
gap); **released launcher 0.2.110 built the game directly**
(`native-7ec3f5b-47a5e3b07922`, no override needed) — first slice on the
released launcher. E2E forwarded attempt exit 127 (path), scoped-local after.

- Default (key absent/false): press at parsed distance-80 point on slot 2's
  ray (hub 213,108; anchor 252,142; point 282,168) -> wheel cancels, held
  still `minecraft:iron_shovel`, readout byte-identical
  `[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]`;
  `radial-outside-default.png` (read-opened) shows no tile highlighted.
- Key on (rewritten across a relaunch; same point): hover screenshot
  `radial-outside-hover.png` shows the slot-2 tile in its hover shade from
  outside the ring; press -> held `minecraft:iron_axe`, readout exactly
  `[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]`.
- Hub-centre press with the key on: inert (held/readout unchanged exact).
- SELFTEST inverts in this leg (moved from releaseToSwap):
  `FAIL: SELFTEST: the outside press traded slot 2 (observed held:
  'minecraft:iron_axe'), the outside-bounds check is alive` + EXIT:1
  (`e2e-selftest-0.2.12.log`).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.12.log`): dyed, radial
  pick/cycle/insert, occupied display, releaseToSwap, swap, recipes, anvil
  2->9, tooltip, server config, control.
- Harness defects (not packed; attempts 1-7 + probes kept): the fresh-anvil
  aim/tp races under heavy saturation worsened — west-face aim, aim-settle
  loop verified via `looking-at`, numeric look, close-verify, and a
  position-verified re-tp loop in `tools/anvil_check.py`; the config-leg
  anvil interact gained an aim-settle loop. Assertions unchanged throughout.

### 0.2.12 ladder (evidence in `toolbelt-clickoutsidebounds/`)

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 10 compile errors, TEST_EXIT:101 |
| unit / clippy / fmt | forwarded | 43 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | byte-identical, 75,382 B |
| check | forwarded | CHECK_EXIT:0, 0.2.12 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 |
| verify-sdk-package | local | 1/1, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> **released 0.2.110 local** (no override) | `native-7ec3f5b-47a5e3b07922`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local | PASS + `EXIT:0` (`e2e-launcher-0.2.12.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.12.log`) |
| gates | local | check-slice/check-e2e-logs exit 0 (recorded after this section) |

The package: **75,382 B**, SHA-256
`d4f5460dc10fd30bb70c5023dde8864e11d90b55abe68600e3b46f073ff05d92`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19`. Supersedes 0.2.11 (74,716 B,
SHA-256 `81ab7891fdd49c8005a0537ef259a6aafc3859dc7ac08b1d212464109910bc95`).
Held, not published by this slice.

Changelog 0.2.12 for the publisher (verbatim):

"The client allowClickOutsideBounds setting: with it on in
toolbelt-client.toml, a pointer beyond the wheel's outer circle still
activates the sector on its angle — for hover and for presses — while the
hub interior stays inert, and the default off keeps the outside press a
cancel. Proven in game offscreen on a nine-slot belt holding tools in
slots 0 and 2: the same parsed outside point (distance 80 on slot 2's ray)
cancels byte-identical by default and trades slot 2 exactly with the key
on (hover screenshot read-opened showing the highlighted tile from outside
the ring), inverted under SELFTEST, with every prior leg (releaseToSwap,
occupied display, cycle and insert, dyed belt, swap, recipes, anvil,
tooltip, configs) green in the same run on the released launcher 0.2.110
build. Wearing the belt remains blocked: re-gated at 7ec3f5b, no
equip/client-readback surface has landed."

## clipMouseToCircle + wearing re-gate (0.2.13)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

Fresh census (`../_shared/evidence/toolbelt-clipmousetocircle/wearing-regrep.txt`):
curio 0, accessor 0, `PlaceProvider` storage-only, no registrar, client
readback main-only, no worn tick/renderer source. Verdicts re-pinned
unchanged: wearing `blocked(no worn-belt equip/client-readback surface at
7ec3f5b)`, worn tick/renderer `blocked(no worn-belt source)`, radial-from-worn
`blocked(no client worn-belt readback)`. No wearing code landed.

### Gate (warp half blocked, selection half landed)

Upstream (`GenericRadialMenu.java:452,461-496`, `ConfigData.java:183-186`):
with `clipMouseToCircle` (client, default false) the hovered sector is
resolved with the same OR as outside-bounds, and the OS pointer beyond
`radiusOut * 0.975` (window-scaled) is warped back onto the ring. Pin
census: **no pointer-write surface exists** (`warp` = 0 ids;
`mod_screen_grab_pointer` is a relative-motion grab, a different model).
So the warp half is `blocked(mod_screen_pointer_warp)` and this slice lands
the selection half only: the key joins `allowClickOutsideBounds` in the OR
at press/hover/release resolution — user-visible selection/trade behaviour
identical to upstream (upstream's warp only repositions the cursor onto
the same ray inside the ring), deviation recorded. Census:
`../_shared/evidence/toolbelt-clipmousetocircle/gate-grep.txt`.

### What shipped

- Pure rules in `src/runtime.rs`: `clip_mouse_to_circle` client key and
  `clip_point` (upstream's warp-target geometry, pinned by test for when a
  pointer-write surface lands).
- Glue in `src/lib.rs`: press/hover/release resolution pass
  `allow_click_outside_bounds || clip_mouse_to_circle`. Default false is
  byte-identical to 0.2.12.

### TDD — red, then green

Tests first (client round-trip with the new key + warp-target geometry):
forwarded red **5 compile errors**, TEST_EXIT:101 (`unit-red.log`).
Green: **44 passed**, TEST_EXIT:0 (`sdk-test-final.log`); clippy/fmt clean.

### In game (offscreen, launcher-built 0.2.13 bytes, same run)

Launcher: forwarded exit 7 logged; released 0.2.110 local first attempt
hit a shared-instance export race with a concurrent port's build (exit 10,
fresh refusal logged), retry on the released launcher green
(`native-7ec3f5b-52a80adb23e6`, no override).

- Key on (rewritten across a relaunch, outside-bounds reset false):
  size-9 belt `[0:pickaxe, 2:shovel]`, labels exactly `0,2,+`; pointer at
  the parsed distance-80 point on slot 2's ray (282,168) ->
  `radial-clip-hover.png` (read-opened) shows the slot-2 tile in its hover
  shade from beyond the ring with the shovel icon, agreeing with the parsed
  anchor/readout; press -> held `minecraft:iron_shovel`, readout exactly
  `[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]`.
- Default off: the same beyond-radius point stays unselected (outside-default
  leg, byte-identical cancel — green in the same run).
- SELFTEST inverts in this leg (moved from outside-bounds):
  `FAIL: SELFTEST: the beyond-radius press with clip traded slot 2
  (observed held: 'minecraft:iron_shovel'), the clip check is alive` +
  EXIT:1 (`e2e-selftest-0.2.13.log`, on the face-interact driver revision;
  the final landed-check driver was re-proven on the default run below and
  one further SELFTEST attempt flaked at an anvil seed, attempt5 kept).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.13.log`): dyed, radial
  pick/cycle/insert, occupied display, releaseToSwap, outside-bounds, swap,
  recipes, anvil 2->9, tooltip, server config, control.
- Harness defects (not packed; attempts 1-9 + 3 probes kept): fresh-anvil
  tp/aim races under saturation — face-arg `interact` (probe-proven to need
  no crosshair), aim-settle verified via `looking-at`, close-verify,
  position-verified re-tp with landed-check retry. Assertions unchanged.

### 0.2.13 ladder (evidence in `toolbelt-clipmousetocircle/`)

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 5 compile errors, TEST_EXIT:101 |
| unit / clippy / fmt | forwarded | 44 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | byte-identical, 76,055 B |
| check | forwarded | CHECK_EXIT:0, 0.2.13 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 |
| verify-sdk-package | local | 1/1, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> released local (export race exit 10, retry green) | `native-7ec3f5b-52a80adb23e6`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local, released-built game | PASS + `EXIT:0` (`e2e-launcher-0.2.13.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.13.log`) |
| gates | local | check-slice/check-e2e-logs exit 0 (recorded after this section) |

The package: **76,055 B**, SHA-256
`863b88754111ceda9de94b94560504899eee4ab50420e4851d3858e35906f7ee`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19`. Supersedes 0.2.12 (75,382 B,
SHA-256 `d4f5460dc10fd30bb70c5023dde8864e11d90b55abe68600e3b46f073ff05d92`).
Held, not published by this slice.

Changelog 0.2.13 for the publisher (verbatim):

"The client clipMouseToCircle setting: with it on in toolbelt-client.toml,
the wheel selects and trades the sector under a pointer beyond the outer
circle, exactly as upstream's key does (the OS cursor itself is not warped
back at this pin — no pointer-write surface exists yet — so the ring clip
is recorded as blocked on that surface). Proven in game offscreen on a
nine-slot belt holding tools in slots 0 and 2: the parsed beyond-radius
point on slot 2's ray reads hovered (screenshot read-opened) and trades
slot 2 exactly with the key on, stays unselected with it off, inverted
under SELFTEST, with every prior leg (outside-bounds, releaseToSwap,
occupied display, cycle and insert, dyed belt, swap, recipes, anvil,
tooltip, configs) green in the same run on the released launcher 0.2.110
build. Wearing the belt remains blocked: re-gated at 7ec3f5b, no
equip/client-readback surface has landed."

## minecraftHasNoCircles (pie-arc wedges) + wearing re-gate (0.2.14)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

### Wearing re-gate FIRST at 7ec3f5b (verdicts stand, same pin)

Fresh census (`../_shared/evidence/toolbelt-nocircles/wearing-regrep.txt`):
curio 0, accessor 0, `PlaceProvider` storage-only, no registrar, client
readback main-only, no worn tick/renderer source. Verdicts re-pinned
unchanged: wearing `blocked(no worn-belt equip/client-readback surface at
7ec3f5b)`, worn tick/renderer `blocked(no worn-belt source)`,
radial-from-worn `blocked(no client worn-belt readback)`. No wearing code.

### Gate

Upstream (`GenericRadialMenu.java:338-368`, `ConfigData.java:193-196`):
`minecraftHasNoCircles` client default **false** = pie-arc sectors
(`submitPieArc` annulus wedges, radiusIn..radiusOut+4·hoverState between
sector edge angles); true = filled squares. No dedicated arc primitive at
the pin (circle/sector/wedge censuses empty), but
`DrawContext::quad(points, argb)` exists — its surface doc names "a wedge"
as its purpose — so annulus sectors tessellate exactly (corners on the true
arcs at the sector edges). Census:
`../_shared/evidence/toolbelt-nocircles/gate-grep.txt`.

### What shipped

- Pure rules in `src/runtime.rs`: `wedge_quads` (annulus tessellation,
  ≤15° per quad, hover expands the outer radius by upstream's 4px) and the
  `minecraft_has_no_circles` client key.
- Glue in `src/lib.rs`: with the key false (upstream default, now the
  port's default too) sectors draw as wedge quads; true restores today's
  filled tiles byte-identical. Icons, labels, anchors and all trade routes
  unchanged.

### TDD — red, then green

Tests first (wedge annulus/edge/hover geometry + client round-trip):
forwarded red **4 compile errors**, TEST_EXIT:101 (`unit-red.log`).
Green: **45 passed**, TEST_EXIT:0 (`sdk-test-final.log`); clippy/fmt clean.

### In game (offscreen, launcher-built 0.2.14 bytes, same run)

Launcher: forwarded exit 7 logged; released 0.2.110 local first attempt
hit a shared-instance export race (exit 10, fresh refusal logged), retry
green (`native-7ec3f5b-df473d2a52a8`, no override).

- `minecraftHasNoCircles = false` rewritten across a relaunch (clip key
  reset false): size-9 belt `[0:pickaxe, 2:axe]`, parsed labels exactly
  `0,2,+` (hub 213,108; slot-2 anchor 252,142) and
  `radial-wedge.png` (read-opened) shows the continuous annulus ring with
  pickaxe/axe/`+` at their sector positions; slot-2 pick trades exactly
  (held `iron_axe`, readout `[0:pickaxe,2:shovel]`).
- `= true` relaunch: same parsed labels/anchors, `radial-tiles.png` shows
  today's filled square tiles; slot-2 pick trades exactly the other way.
  Vision and parsed geometry agree in both frames.
- SELFTEST inverts in the wedge leg (moved from clipMouseToCircle):
  `FAIL: SELFTEST: the wedge pick traded slot 2 (observed held:
  'minecraft:iron_axe'), the nocircles check is alive` + EXIT:1
  (`e2e-selftest-0.2.14.log`).
- Same default run PASS + EXIT:0 (`e2e-launcher-0.2.14.log`): dyed, radial
  pick/cycle/insert, occupied display, releaseToSwap, outside-bounds, clip,
  swap, recipes, anvil 2->9, tooltip, server config, control.
- Harness defects (not packed; attempts 1-9 + probes kept): fresh-anvil
  tp/aim races under saturation — face-arg interact primary (probe-proven
  no crosshair needed), aim-settle fallback, position-verified re-tp, and
  dragon-cratered floor repair in `tools/anvil_check.py`; config-leg
  interact gained the same face-first form. Assertions unchanged.

### 0.2.14 ladder (evidence in `toolbelt-nocircles/`)

| Step | Route | Result |
|---|---|---|
| unit (red) | forwarded | 4 compile errors, TEST_EXIT:101 |
| unit / clippy / fmt | forwarded | 45 passed / CLIPPY_EXIT:0 / FMT_EXIT:0 |
| build x2 | forwarded | byte-identical, 77,786 B |
| check | forwarded | CHECK_EXIT:0, 0.2.14 native-1/7ec3f5b/e59da90 |
| fits | forwarded | `7ec3f5b  made for`, FITS_EXIT:0 |
| verify-sdk-package | local | 1/1, VERIFY_EXIT:0 |
| launcher build | forwarded exit 7 -> released local (export race exit 10, retry green) | `native-7ec3f5b-df473d2a52a8`, LAUNCHER_EXIT:0 |
| e2e default | scoped-local, released-built game | PASS + `EXIT:0` (`e2e-launcher-0.2.14.log`) |
| e2e SELFTEST | scoped-local | FAIL + `EXIT:1` (`e2e-selftest-0.2.14.log`) |
| gates | local | check-slice/check-e2e-logs exit 0 (recorded after this section) |

The package: **77,786 B**, SHA-256
`cef804971a9ec8f948a7c78f652ef9b5c09b77f2035a1967da21813cd310d9bd`, **38
entries**, no packed `Cargo.lock`, `made_for
7ec3f5b46c2cd06bff377e8080bffef3e7edff19`. Supersedes 0.2.13 (76,055 B,
SHA-256 `863b88754111ceda9de94b94560504899eee4ab50420e4851d3858e35906f7ee`).
Held, not published by this slice.

Changelog 0.2.14 for the publisher (verbatim):

"The minecraftHasNoCircles client setting: with it off (upstream's default)
the radial wheel draws true pie-arc wedge sectors expanding on hover —
tessellated from quads at the sector angles and radii — instead of filled
tiles, with icons, labels and every trade unchanged; on keeps today's
tiles. Proven in game offscreen on a nine-slot belt holding tools in slots
0 and 2: parsed wheel labels and anchors exact in both shapes, the wedge
screenshot read-opened showing the annulus ring at those angles, a slot-2
pick trades exactly in each shape, inverted under SELFTEST, with every
prior leg (clip, outside-bounds, releaseToSwap, occupied display, cycle
and insert, dyed belt, swap, recipes, anvil, tooltip, configs) green in
the same run on the released launcher 0.2.110 build. Wearing the belt and
the pointer warp remain blocked: re-gated at 7ec3f5b, no
equip/client-readback or pointer-write surface has landed."

## Coverage — every family in the jar

| Family (jar) | State | Where |
|---|---|---|
| `toolbelt:belt` item, `belt_size` 2..9 + contents components | tested | `e2e-launcher-0.2.2.log` (readout size/slots/contents legs) |
| insert rule (only non-stackables, no belt/bundle/container) | tested | stone, shulker-box and bundle legs; `runtime.rs` unit tests |
| capacity/merge/extract + full-inventory safety | tested | capacity leg, "extraction that does not fit" leg |
| belt menu (list + click-to-take + refresh while open) | tested | menu leg; block-click open and in-menu put refresh at 0.2.3 |
| off-hand right-click insert (`use_item`), block-click insert (`right_click_block`), sneak extract (both paths), click-to-open | tested | air leg and 0.2.3 click-path legs in `e2e-launcher-11cd443.log`, exact readouts; empty-hand chest differential |
| `/toolbelt put take info menu swap pick insert cycle help` | tested | help (10 usages), put/take/info/menu legs; swap legs via the keybind; pick/insert/cycle from the radial screen and keybinds (0.2.8 leg) |
| belt recipe (shaped) | tested | `craft_check.py` |
| `toolbelt:pouch` item + recipe | tested | `craft_check.py` |
| anvil upgrade (2→9, XP table, one pouch, contents kept) | tested | `anvil_check.py` (leather and nine-slot controls) |
| sewing-kit upgrade recipes | not ported | needs `sewingkit`, not in the registry |
| `key.toolbelt.open` swap key (slot-0 trade, both directions) | tested | 0.2.4 swap leg; re-proven at 0.2.6 in `e2e-launcher-0.2.6.log` both directions with exact readouts and the plain-stack differential (key release now routes through `screen_key_released_pre` + the tick poll while the wheel is open); runtime `swap_decision`/`swap_presses` unit tests |
| full radial menu screen (pick any belt slot from the R-key wheel) | tested | 0.2.6 leg in `e2e-launcher-0.2.6.log`: `ctl key r down` opens the mod screen, clicking the parsed slot-1 anchor trades the held pickaxe for slot 1's axe with the exact readout (slot 0 kept), plain-stackable pick swaps nothing, Escape cancels, SELFTEST inverts; read-opened `radial-open.png` shows pickaxe/axe icons on tiles 0/1 over the `Tool Belt` hub agreeing with the parsed readout. 0.2.8 adds the Insert (-1) sector (always-shown last sector) and the `cycle.*` keys (comma/period direct exchange): cycle next/prev occupied wraparound skipping an empty slot, insert into the first empty slot with occupied slots untouched, empty-hand insert swaps nothing, SELFTEST inverts — exact parsed held stacks and readouts in `e2e-launcher-0.2.8.log`; 0.2.10 makes the display occupied-only upstream-style: parsed wheel labels exactly `0,2,+` on a size-9 belt with tools in 0 and 2, insert hidden with an empty hand (`0,1,2` after the insert filled slot 1) and on a full belt, `displayEmptySlots=true` (client config) shows every slot with no insert — screenshots read-opened agreeing, SELFTEST inverts the labels |
| wearing the belt (Curios / own belt slot, `onWornTick`) | blocked(no worn-belt equip/client-readback surface at 7ec3f5b) | re-gated at 7ec3f5b in the dyed section and again first in the radial-remainder slice: no slot registration added (`hook:mod_slot_will_change` unchanged owner-called), `MenuSlotPlace.ModItem` backs contents not equipping, `PlayerRef::inventory` still main-only; gate logs `evidence/toolbelt-wearing/gate-grep.txt` (11cd443), `evidence/toolbelt-dyedbelt/gate-grep.txt`, `evidence/toolbelt-radialremainder/wearing-regrep.txt` and `evidence/toolbelt-serverconfig/gate-grep.txt` and `evidence/toolbelt-occupieddisplay/gate-grep.txt` and `evidence/toolbelt-releasetoswap/gate-grep.txt` and `evidence/toolbelt-clickoutsidebounds/gate-grep.txt` and `evidence/toolbelt-clipmousetocircle/gate-grep.txt` and `evidence/toolbelt-nocircles/gate-grep.txt` (7ec3f5b) |
| `IItemInBelt` per-item tick | blocked(no worn-belt source) | upstream `tickAllSlots` has no consumer in the jar (no item implements `IItemInBelt`); `hook:player_tick_post` dispatch exists but `inventory_tick` enumerates no mod place |
| dyed belt (dye component model override) | tested | 0.2.7 leg in `e2e-launcher-0.2.7.log`: belt + red dye crafts one `toolbelt:belt` with parsed `minecraft:dyed_color` exactly 11546150 (0xB02E26) and both ingredients consumed (belt + stone null control); read-opened `dyed-belt.png` shows the red-tinted belt icon in slot 7 with a `Dyed` tooltip line agreeing with the parsed component, plain belt brown with no Dyed line; SELFTEST inverts the colour (FAIL/EXIT:1). The 2.2.10 jar's missing dye recipe is recorded under Upstream defects fixed in the dyed section |
| custom screen background, player-layer renderer | blocked(no worn-belt source) | `hook:register_entity_layers`/`register_layer_definitions` are catalogued at 11cd443 (client, no in-tree precedent) but upstream draws only for a found worn belt; screen background remains the native menu deviation |
| tooltips (`text.toolbelt.tooltip`, `Upgrades: %s (%s slots)`) | tested | 0.2.5 `ItemPart::tooltip` leg in `e2e-launcher-0.2.5.log`: read-opened hover screenshots show `Upgrades: 7 (9 slots)` verbatim over the parsed size-9 belt, no belt line over a plain pickaxe, name-only over a plain diamond; cropped pixel differential belt 60,940 > diamond 42,196, inverted under SELFTEST (FAIL/EXIT:1); runtime `tooltip_args` unit test |
| server config: whitelist/blacklist, `allowAllNonStackableItems`, `anvilUpgrading` | tested | 0.2.9 leg in `e2e-launcher-0.2.9.log`: game-written defaults (`[]`, `[]`, true, auto) refuse stone byte-identical; rewritten (whitelist stone, blacklist pickaxe, flag false, anvil off) across a relaunch admits exactly `[0:minecraft:stone(1)]` with count 64->63, refuses the unlisted axe and the blacklisted pickaxe byte-identical, and the anvil gives no result; SELFTEST inverts the configured stone expectation (FAIL/EXIT:1). One server file carries `anvilUpgrading` (upstream common; recorded deviation). `displayEmptySlots` (client) tested at 0.2.10 (see radial row); `releaseToSwap` (client) tested at 0.2.11 (hover slot 2 + let go trades exactly, hub release inert, empty-hand extracts; default false keeps the slot-0 tap); `allowClickOutsideBounds` (client) tested at 0.2.12 (outside press cancels by default, trades slot 2 with the key on, hub inert; hover screenshots read-opened); `clipMouseToCircle` (client) tested for selection at 0.2.13 (beyond-radius hover+trade exact; the pointer warp itself `blocked(mod_screen_pointer_warp)` — no pointer-write surface at 7ec3f5b, `warp` census 0); `minecraftHasNoCircles` (client) tested at 0.2.14 (false = pie-arc wedges via `DrawContext::quad` tessellation, true = today's tiles; screenshots read-opened agreeing, slot-2 pick exact in both); `showBeltOnPlayers`/`beltItemScale` remain not ported (worn-renderer root, blocked above) |
| hopper/item-capability (`Capabilities.Item`) | not ported | nothing to attach it to without the worn belt |
| sounds, particles, creative-tab membership | not ported | cosmetic; `give`/recipes are the tested paths |

## Verification (the retired 0.1.0 slice, still the behaviour's evidence)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

Pin `1d63e0a5a37a7a708eb0b32b49bf0dfeb28ed8a9` / horizon-mixins
`5a64af938ec86b00d53d16a408aabc0038fb3e57` (schema 6). Every build/test/e2e
step ran through `ports/tools/build-slot.sh` with `CARGO_INCREMENTAL=0`.
Evidence: [`../_shared/evidence/toolbelt/`](../_shared/evidence/toolbelt/).

| Step | Command | Result |
|---|---|---|
| runtime tests, red | `cargo test --locked --offline` before the implementation | **0 passed, 10 failed** (`not yet implemented`) |
| runtime tests | `cargo test --locked --offline` | **10 passed**, 0 failed |
| fmt | `cargo fmt --all --check` | exit 0 |
| clippy | `cargo clippy --all-targets --locked --offline -- -D warnings` | clean, **0 warnings** |
| stage | `python3 tools/horizon.py stage --horizon …/horizon-1d63e0a` | `status: ok`, **2 modules, 8 injections** |
| check | `python3 tools/horizon.py check --horizon …` | `cargo_exit: 0`, **0 warnings** (`horizon-check.log`) |
| embedded tests | `python3 tools/horizon.py test --horizon …` | **10 passed; 0 failed; 1240 filtered out** (`horizon-test.log`) |
| fast build + e2e | `build-slot.sh e2e --job tb-1d63e0a-e2e … -- tools/e2e.sh` | runner **exit 0**; `e2e-default.log` ends `PASS: the belt stores tools…` / **`EXIT:0`** |
| e2e selftest | `build-slot.sh e2e --job tb-1d63e0a-selftest … -- env SELFTEST=1 tools/e2e.sh` | runner **exit 1**; `e2e-selftest.log` ends `FAIL: SELFTEST: the no-stackable control did not put the stone in the belt (the check is alive)` / **`EXIT:1`** |
| content carry | `python3 tools/carry_content.py --check` | **23 files, 0 pending**, jar SHA-1 `96862e5d…` |
| content `.hmod` | `cargo-horizon-mod build` in `content/` | exit 0, **14,384 B**, SHA-256 `1a1104f2…867c` (the copy embedded in the 0.1.0 `.hnmod`); the later rebuild with the licence notices inside is 16,060 B `dd21e2c0…a99f` |
| content check | `cargo-horizon-mod check toolbelt.hmod` | exit 0, `toolbelt 2.2.10 (mod, API 0.2, both)`, **"no code"** |
| content check, negative | the same build with the manifest id `ToolBelt` | **exit 1**, `id "ToolBelt" is not [a-z0-9_]{1,64}` |
| native `.hnmod` | `python3 tools/package.py` → `toolbelt.hnmod` | **30,900 B**, SHA-256 `58a9895f…471d`, 14 entries, pins `horizon`/`mixins` |
| `.hmod` loads | the same game with `--dev-mod content/` | give + belt storage worked (see transcript) |
| `.hmod` negative | the same world **without** `--dev-mod` | `give toolbelt:belt` added nothing; `/toolbelt` answered nothing |

E2E transcript (abridged from `e2e-default.log`; every line is a `ctl` reply or
an assertion):

```
readout: toolbelt:belt size=2 slots=0/2 contents=[]
readout: toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_pickaxe(1)]
readout: toolbelt:belt size=2 slots=0/2 contents=[]
readout: toolbelt:belt size=2 slots=0/2 contents=[]            # stone refused
readout: toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_pickaxe(1),1:minecraft:diamond_sword(1)]
readout: toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_pickaxe(1),1:minecraft:diamond_sword(1)]  # axe refused
menu slots: 300 iron_pickaxe, 301 diamond_sword
click-slot 300 -> readout: toolbelt:belt size=2 slots=1/2 contents=[1:minecraft:diamond_sword(1)]
right-click with an off-hand shovel -> readout: toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_shovel(1)]
offhand after: none
without --dev-mod: give toolbelt:belt added nothing
without --dev-mod: /toolbelt answered nothing
PASS: the belt stores tools, refuses stackables and overflow, shows them in its menu,
      gives one back on a click, takes an off-hand tool on a right-click, and registers
      nothing without --dev-mod
EXIT:0
```

Controls that make it fail-capable: a stackable stone and a third tool are
refused (the belt/inventory counts stay put), the no-mod world registers no
item and no command, and `SELFTEST=1` asserts the impossible and exits 1.

## Retired format notes (kept for the record)

### Embedded content — one `.hnmod` deliverable (2026-11-10, retired 2026-11-18)

The retired bundle carried its content half **inside** the native bundle at
`mixins/toolbelt/data/toolbelt-content.hmod`; `embedded_content.rs` wrote it to
`.horizon-cache/` at start and appended it to the dev list from one
`content_root` HEAD injection. One `.hnmod` installed both halves. **The SDK
format retires this**: a flat `.hmod` carries `assets/` + `data/` itself, so the
injection, the embedded copy and `tools/package.py`'s equality check are gone
(see the migration table). Its verification — `EMBEDDED=1` e2e `PASS`/`EXIT:0`,
the unusable-`.horizon-cache` control `EXIT:0`, the `SELFTEST=1` fail leg
`EXIT:1`, and `check-e2e-logs.py toolbelt --strict` green — is in
`evidence/toolbelt/` (`e2e.log`, `e2e-control.log`, `e2e-selftest.log`).

### Review repairs (PR #573, 2026-11-11, carried into the new glue)

*(The retired submission was PR #573 — `_shared/HANDOVER.md` rows 375 and 421,
and this section, which is why the resubmission's changelog supersedes #573.)*

1. Staging is the orchestrator's (horizon-mods#686); the reviewer's own
   follow-up found the exact pinned file in the source repository, so the
   intended bytes are known.
2. **[P1] "Extraction permanently deletes tools when inventory is full"** —
   **fixed**: every extraction path (the sneak click, `/toolbelt take`, the menu
   click) gives the stack first and removes only what the player actually
   accepted, so a full inventory leaves the tool in the belt. In the SDK glue
   that is `give_to_player`'s returned count.
3. **[P1] "`/toolbelt put` destroys item components and resets durability"** —
   **fixed**: `put` moves the real inventory stacks (damage and components
   included, through `ItemPlace::PlayerSlot::extract`) into the belt and gives a
   refused stack back unchanged instead of manufacturing a fresh one.
4. **[P2] "Ship the required BSD notice"** — `LICENSE` and
   `LICENSE-NOTICE.md` travel at the package root, which the packer includes.

## Class + tier, approach, licence (recorded)

Class **content**, tier **machines**; the shape chosen is the tier's (carried
belt content + an on-item container + a menu + item components), not a plain
data item and not a deep entity/renderer port. Licence **BSD-3-Clause → rank 0**
(permissive); local-only until the maintainer approves publishing.

## Changelog for the resubmission (verbatim)

*"Supersedes #573, closed because Horizon retired `.hnmod` (#17992). Changes:
flat SDK package with `api = "0.2"` and `[native]` pinned to `0b14f8a`;
the eight retired injections are now `impl mod_api::Hooks` methods
(`component_types`, `server_tick`, `menu_clicked`, `menu_closed`,
`register_commands`, `run_mod_command`, `right_click_block`) plus one
`ItemPart` for the belt's own `use_item`, attached by a new `register` hook; the
`content_root` embedded-content injection is gone (one package carries its own
`assets/` and `data/`); the belt's slots are read and written through the host's
item components, `ENTITY_ITEMS`/`ItemPlace` for the player's inventory and the
native menu helpers (`open_menu`, `menu_set_items`, `close_menu`); the menu now
opens from the command directly and from a click at the end of the tick;
`runtime.rs` and its 10 tests unchanged. `/toolbelt put|take|info|menu|help`
keep their text and permission level; the parsed arguments are typed
(`item`/`integer`), so a negative count answers "Count must be at least 1."
instead of inserting one."*

## Files

- `horizon-mod.toml` — the only manifest: `id = "toolbelt"`, `version = "0.2.14"`,
  `api = "0.2"`, `side = "both"`, `[native]` pinned to `7ec3f5b` / `e59da90`.
- `Cargo.toml` — one crate; the only dependency is `horizon-mod-api` from
  `.horizon/sdk/`.
- `src/lib.rs` — the one `#[mod_api::horizon_mod] impl Hooks` (16 methods,
  `anvil_update`, the swap-key routes, the 0.2.6 radial screen hooks and the
  0.2.7 `item_model_property` among them) and the belt's `ItemPart`
  (`use_item` plus the 0.2.5 `tooltip`), with 8 glue tests.
- `src/runtime.rs` — the pure engine with its 24 tests (the retired 10 plus the
  container-bearing rule, the three upgrade rules, the swap-key rules, the
  tooltip-args rule, the 0.2.6 radial geometry/pick rules and the 0.2.7
  dyed-look/dye-mix rules).
- `assets/toolbelt/**` (25 files), `data/toolbelt/**` (5 files) — the carried content
  (the pouch's model, definition, texture, recipe and lang, and the dyed
  belt's model, texture and dye recipe, are part of it).
- `LICENSE`, `LICENSE-NOTICE.md`, `README.md` — inside the package.
- `tools/e2e.sh`, `tools/craft_check.py`, `tools/anvil_check.py`,
  `tools/dye_check.py` — the in-game scenario and its recipe/menu drivers
  (they need a launcher-built game).
- `toolbelt.hmod` — the delivered package, **77,786 B**, SHA-256
  `cef804971a9ec8f948a7c78f652ef9b5c09b77f2035a1967da21813cd310d9bd`, 38 entries
  (0.2.14 at `7ec3f5b`; supersedes the 0.2.13 line in the clipmousetocircle section).
- `FINDINGS.md`, `VALIDATION.md`, this file.
- Evidence: `../_shared/evidence/toolbelt/` (`sdk-*.log`, `sdk-uses.json`,
  `sdk-sha256.txt`, `upgrade-test-red.log`, `sdk-fresh-clone.md` for determinism and
  the fresh-clone run, the retired 0.1.0 tree under `retired-hnmod-0.1.0/`) and
  `../_shared/evidence/toolbelt-e2e/` (`e2e-launcher-0.2.2.log`,
  `e2e-launcher-control-0.2.2.log`, `e2e-selftest-0.2.2.log`). Jar kept at
  `../_shared/licence-cache/ToolBelt-1.21.1-2.2.10.jar`.

## Review fixes (2026-11-18, PR #1206)

The reviewer found the nesting check refused belts and bundles but accepted **shulker boxes** as
ordinary non-stackable items, while Horizon lets a belt sit in a shulker box: ordinary players could
build unbounded belt-box-belt nesting.

- **Fix.** `BeltStack` gained `container_bearing`, set by `carries_a_container` from the item id
  (`*_shulker_box`, bundle), the item's default `minecraft:container` component (every shulker box
  declares it) and the stack's own `minecraft:container`/`minecraft:bundle_contents` patch;
  `allows` refuses such a stack. The belt can no longer hold any container-bearing item.
- **Test.** `a_container_bearing_stack_never_enters_a_belt` (permissive policy still refuses a
  shulker box and a bundle; a plain tool still fits).
- **In-game.** A shulker box is offered to the belt and refused (still in the inventory, readout
  unchanged). Evidence: `../_shared/evidence/toolbelt-e2e/e2e-launcher.log` (`PASS` + `EXIT:0`) and
  `e2e-launcher-control.log` (`EXIT:1`); checker green.
- **Runtime file.** The pure engine gained `container_bearing`; its sha256 is now
  `e6ed170244c7e46e112dfc406efe5abe9ef8efb259ef29be8674226706ceba78` (the retired bundle's file was
  `9ba28129…`).
- **Package.** `toolbelt.hmod`, **0.2.1**, 42,104 B, sha256
  `966749f4998da4cc37eaaca0ccef6784bcf6e50ff5160e02ee6fc458f8242079`; two builds byte-identical,
  `check` and `fits --build 0b14f8a` exit 0.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port, rust-review

## Next slice

First, per the blocked-slice rule: re-gate wearing at the next pin before
other work (watch for a mod-slot registrar, an equip surface for a mod place
or body slot, and a client worn-belt readback; the gate logs in
`evidence/toolbelt-wearing/gate-grep.txt` (11cd443),
`evidence/toolbelt-dyedbelt/gate-grep.txt`,
`evidence/toolbelt-radialremainder/wearing-regrep.txt`,
`evidence/toolbelt-serverconfig/gate-grep.txt` and
`evidence/toolbelt-occupieddisplay/gate-grep.txt` and
`evidence/toolbelt-releasetoswap/gate-grep.txt` (7ec3f5b) are the checklist —
`MenuSlotPlace.ModItem` contents-backing and `menu_slot_pickup` are the newest
near-miss surfaces). The next landed slice after that re-gate is the
the hopper/item-capability bridge (Coverage row: upstream exposes the
belt's storage through NeoForge `Capabilities.Item`, so hoppers and pipes
can move tools in and out of a belt item). It fits the tier (content +
machines: the landed storage engine exposed through the pin's
item-container capability instead of through menus/commands). The in-game
assertion that would prove it: a hopper feeding a container holding the
belt inserts a tool into the belt's first empty slot (exact `/toolbelt
info` readout + hopper inventory count dropping), and a hopper extracting
from that container takes the stored tool out exactly, inverted under
`SELFTEST`. Gate the upstream capability shape first and report
`blocked(<symbol>)` precisely per part if it is absent. Sewing-kit
upgrades remain blocked on the `sewingkit` mod not being in the registry,
and the pointer warp stays blocked(mod_screen_pointer_warp).
