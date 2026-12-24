#!/usr/bin/env bash
# In-game check for Tool Belt slice 1: the belt item, its storage and menu.
#
# A launcher-built game carrying this flat SDK package (the belt item, its
# content and its Rust all live in one `.hmod`), one offscreen creative launch in
# The End on a floor, then:
#   1. the belt has two slots and starts empty;
#   2. `/toolbelt put` inserts a tool, `/toolbelt take` moves it back;
#   3. a stackable item (stone) is refused by the default rule, and a third
#      tool is refused when both slots are full;
#   4. `/toolbelt menu` opens the belt menu and it lists the belt's contents;
#   5. a click on a belt slot moves that stack to the player;
#   6. a right-click with the belt and an off-hand tool inserts the off-hand
#      stack (the click path);
#   7. a shulker box (a container) is refused, so no belt-box-belt nesting;
#   8. the belt's and the pouch's carried recipes craft in a real crafting table,
#      consuming their ingredients, and the belt pattern without its iron ingot
#      stays empty (`tools/craft_check.py`);
#   9. a pouch takes a belt from two slots to nine in a real anvil, one pouch and
#      the jar's level cost per step, keeping the stored tool; leather and a
#      nine-slot belt produce no result (`tools/anvil_check.py`);
#  10. with CONTROL_GAME, the same world on a game without the package knows no
#      belt and no `/toolbelt`;
#  11. a bundle (container-bearing) is refused like the shulker box;
#  12. both click paths on the delivered bytes: `right_click_block` insert on a
#      chest (the chest does not open; with an empty hand the same click does),
#      `right_click_block` menu-open and the open menu refreshing after a
#      `/toolbelt put` while it is open, a sneak extract through `use_item`
#      (air) and one through `right_click_block` (block) — every readout exact;
#  13. the swap key (`ctl key r tap`, the registered `key.toolbelt.open`
#     bind) trades the held stack with belt slot 0 in both directions, exact
#      readout and parsed held stack each way; a plain stackable in hand
#      swaps nothing;
#  14. the radial wheel (`ctl key r down` opens the mod screen): picking
#     belt slot 1 from the screen with a pickaxe held makes the held stack
#     the axe and puts the pickaxe in slot 1 with slot 0's pickaxe kept,
#     exact parsed held stack and readout; a plain stackable picked from
#     the screen swaps nothing; Escape closes the screen swapping nothing.
#     (SELFTEST inverts in leg 16, after every prior leg.)
#  15. the belt's tooltip line: hovering the anvil-upgraded size-9 belt in the
#      inventory draws `Upgrades: 7 (9 slots)` (read from the screenshot after
#      the run), a plain tool's hover draws no belt line, and the belt's
#      tooltip box is strictly larger than a plain diamond's.
#  16. the dyed belt: a belt and one red dye craft one belt whose parsed
#      `minecraft:dyed_color` is exactly 0xB02E26 with both ingredients
#      consumed (belt + stone crafts nothing), and hovering a dyed belt draws
#      the tinted model — strongly-red icon pixels the plain belt's frame has
#      none of, read from the screenshots after the run.
#      SELFTEST=1 inverts in leg 23 below, not here.
#  25. creative tab (0.2.15, re-gated at c666da0): `/toolbelt creativetabs`
#     reads `creative_tabs()`, `built_creative_tabs()`, `tabs_showing(belt)`
#     and the search tab back and prints CT lines (horizon-ctl has no direct
#     creative-catalog command). In the default shape the belt+pouch are
#     appended to minecraft:tools_and_utilities after every default stack and
#     join the search list; with `creativeTabProbe = lane` in the server
#     config, across a relaunch, the hook keeps the belt append and adds
#     InsertBefore (pouch), InsertAfter (nine-slot belt) and Remove (the tab's
#     first default stack), each asserted by parsed index. `SELFTEST=creativetab`
#     expects the tab absent and fails on the belt's presence.
#  24. the hopper bridge: AUDIT-CLOSED at 0.2.15 - the vanilla hopper does
#     not compose into the belt item handler at this pin (hosted evidence:
#     pickaxe lands in chest slot 1 beside the belt, belt untouched); see
#     notes.md hopperbridge section. No leg remains here.
#  23. minecraftHasNoCircles: false (upstream default) draws pie-arc wedge
#     sectors and picks slot 2 exactly; true restores today's filled tiles;
#     SELFTEST inverts the wedge pick in this leg.
#  22. clipMouseToCircle: a beyond-radius point on slot 2's angle selects
#     and trades it with the key on (hover screenshot read after the run);
#     SELFTEST inverts the traded held stack in this leg.
#  21. allowClickOutsideBounds: a press beyond the outer radius on slot 2's
#     angle cancels by default and trades with the key on; the hub centre
#     stays inert; SELFTEST inverts the traded held stack in this leg.
#  20. releaseToSwap: with the client key on, letting go of the open key
#     over slot 2 trades it (hover screenshot read after the run), over the
#     hub is inert, and with an empty hand extracts; SELFTEST inverts the
#     traded held stack in this leg.
#  19. occupied-only display: the wheel shows occupied slots (plus insert
#     when the hand is non-empty and not all slots show), and the client
#     displayEmptySlots=true setting shows every slot with no insert;
#     SELFTEST inverts the widget labels in that leg.
#  18. the server config: the game-written toolbelt-server.toml defaults
#     refuse stone byte-identical; rewritten (whitelist stone, blacklist
#     pickaxe, allowAllNonStackableItems=false, anvilUpgrading=off) and the
#     same world relaunched, the stone enters exactly (count drops), an
#     unlisted axe and the blacklisted pickaxe are refused, and the anvil
#     gives no result. SELFTEST inverts the configured stone expectation.
#  17. the radial remainder (runs after leg 14, before the recipe legs):
#     the cycle keys (comma/period while the wheel is open) exchange the
#     held stack with the next/previous OCCUPIED belt slot with wraparound,
#     skipping an empty slot (parsed held stack + exact readout each way);
#     the insert sector (the wheel's last sector) puts the held stack in
#     the first empty slot leaving occupied slots untouched, and with an
#     empty hand swaps nothing. SELFTEST inverts at the end of this leg.
#
# SELFTEST=1 inverts in leg 23 below (after every prior leg has run green
# in the same run): it proves the assertions are not vacuous. Earlier legs'
# SELFTEST inversions were removed as the inversion moved down.
set -euo pipefail
trap 'echo "FAILED at line $LINENO: $BASH_COMMAND" >&2' ERR

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/toolbelt
# The launcher's own control client (`launcher-game.sh env <mod>` exports CTL).
# It must be the pin's, so there is no fallback to another build's binary.
CTL=${CTL:-}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/toolbelt-e2e.sock}
SELFTEST=${SELFTEST:-0}
# Where the in-game screenshots land: the harness's own dirs, rooted at the
# caller's SHOT_DIR when one is set (the hosted workflow exports e2e-shots/ as an
# artifact; the local default stays /tmp/opencode). PNG_ROOT is captured before
# SHOT_DIR is reused below as the tooltip dir's name.
PNG_ROOT=${SHOT_DIR:-/tmp/opencode}

BELT=toolbelt:belt

[ -n "$CTL" ] || {
    echo "missing CTL: run eval \"\$(ports/tools/launcher-game.sh env toolbelt)\"" >&2
    exit 1
}
[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -n "$GAME" ] || {
    echo "missing GAME: point it at a launcher-built horizon-client that carries toolbelt" >&2
    echo "  horizon-launcher native-build $PORT --instance <i> --trust-native-code" >&2
    exit 1
}

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}"/toolbelt-home.XXXXXX)
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")"
rm -f "$SOCK"
cd "$SCRATCH"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
say() { echo "== $* =="; }
count_item() { ctl inventory | jq -r --arg i "$1" '.counts[$i] // 0'; }
info() {
    ctl chat "/toolbelt info" >/dev/null
    ctl wait 3 >/dev/null
    ctl messages 6 | jq -r '.chat[]' | grep -m1 -E "^toolbelt:belt " || true
}
belt_has() { info | grep -q -- "$1"; }
belt_not_has() { ! info | grep -q -- "$1"; }
belt_text() { info | sed -n 's/.*contents=\[\(.*\)\]/\1/p'; }
belt_slots() { info | sed -n 's/.*slots=\([0-9]*\)\/.*/\1/p'; }
give_hotbar() { # item
    ctl command "item replace entity @s hotbar.0 with $1 1" >/dev/null
    ctl wait 3 >/dev/null
}
select_belt() { ctl select 1 >/dev/null; ctl wait 2 >/dev/null; }
sneaking() { ctl state | jq -r '.player.sneaking // false'; }
open_menu() {
    ctl chat "/toolbelt menu" >/dev/null
    ctl wait 5 >/dev/null
    ctl wait-for screen container --timeout 10 >/dev/null \
        || fail "the belt menu did not open (screen=$(ctl state | jq -r '.screen // ""'))"
}

cleanup() {
    local status=$?
    echo "EXIT:$status"
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" || true
}
trap cleanup EXIT

say "launch (offscreen renderer, creative, the package compiled into the game)"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 10
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl command "clear @s" >/dev/null
ctl wait 5

say "the belt has two slots and starts empty"
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl give minecraft:diamond_sword 1 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl give minecraft:stone 64 >/dev/null
ctl wait 5
select_belt
line=$(info)
echo "readout: $line"
echo "$line" | grep -q "size=2" || fail "a new belt is not size 2: $line"
[ "$(belt_slots)" = 0 ] || fail "a new belt is not empty: $line"

say "/toolbelt help lists its eleven usages"
ctl chat "/toolbelt help" >/dev/null
ctl wait 4
help_lines=$(ctl messages 12 | jq -r '.chat[]' | grep -c '^/toolbelt ' || true)
echo "help lists: $help_lines usages"
[ "$help_lines" = 11 ] || fail "/toolbelt help did not list eleven usages (got $help_lines)"

say "put and take a tool"
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
echo "$line" | grep -q "minecraft:iron_pickaxe" || fail "the pickaxe was not inserted: $line"
[ "$(belt_slots)" = 1 ] || fail "the belt does not hold one stack: $line"
[ "$(count_item minecraft:iron_pickaxe)" = 0 ] || fail "the pickaxe stayed in the inventory"
ctl chat "/toolbelt take 0 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
echo "$line" | grep -q "minecraft:iron_pickaxe" && fail "the pickaxe was not taken: $line"
[ "$(count_item minecraft:iron_pickaxe)" = 1 ] || fail "the pickaxe did not return to the inventory"

say "control: a stackable item is refused by the default rule"
before=$(info)
ctl chat "/toolbelt put minecraft:stone 64" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
echo "$line" | grep -q "minecraft:stone" && fail "a stackable stone went into the belt: $line"
[ "$(count_item minecraft:stone)" = 64 ] || fail "the refused stone left the inventory"
echo "$before" | grep -q "contents=\[\]" || fail "the belt was not empty before the stone control: $before"

say "capacity: two slots, a third tool is refused"
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 3
ctl chat "/toolbelt put minecraft:diamond_sword 1" >/dev/null
ctl wait 3
line=$(info)
echo "readout: $line"
[ "$(belt_slots)" = 2 ] || fail "the belt does not hold two stacks: $line"
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
[ "$(belt_slots)" = 2 ] || fail "a full belt took a third tool: $line"
[ "$(count_item minecraft:iron_axe)" = 1 ] || fail "the refused axe left the inventory"

say "the menu shows the held belt's contents"
open_menu
menu=$(ctl menu)
echo "$menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot >= 300 and .stack.item == "minecraft:iron_pickaxe")] | length')" = 1 ] \
    || fail "the menu does not show the pickaxe in a belt slot: $menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot >= 300 and .stack.item == "minecraft:diamond_sword")] | length')" = 1 ] \
    || fail "the menu does not show the sword in a belt slot: $menu"

say "a click on a belt slot moves that stack to the player"
ctl click-slot 300 >/dev/null || fail "cannot click belt menu slot 300"
ctl wait 4
menu=$(ctl menu)
echo "$menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot >= 300 and .stack.item == "minecraft:iron_pickaxe")] | length')" = 0 ] \
    || fail "the clicked pickaxe is still in a belt slot: $menu"
[ "$(count_item minecraft:iron_pickaxe)" = 1 ] || fail "the pickaxe did not reach the player"
line=$(info)
echo "readout: $line"
[ "$(belt_slots)" = 1 ] || fail "the belt did not lose the clicked stack: $line"
ctl close >/dev/null
ctl wait 4

say "a right-click with an off-hand tool inserts it (use_item path, exact readout)"
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl command "item replace entity @s weapon.offhand with minecraft:iron_shovel 1" >/dev/null
ctl wait 4
select_belt
ctl wait 2
before=$(info)
echo "readout before: $before"
[ "$before" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] || fail "the fresh belt before the air click is not exactly empty: $before"
ctl look 0 -90 >/dev/null
ctl wait 2
ctl use-item >/dev/null
ctl wait 5
line=$(info)
echo "readout: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_shovel(1)]" ] || fail "the air click (use_item) did not insert exactly the off-hand shovel: $line"
off=$(ctl inventory | jq -r '.offhand.item // "none"')
echo "offhand after: $off"
[ "$off" != "minecraft:iron_shovel" ] || fail "the off-hand still holds the inserted shovel"

say "control: a container-bearing stack (a shulker box) is refused"
ctl command "clear @s minecraft:stone" >/dev/null
ctl wait 3
ctl give minecraft:shulker_box 1 >/dev/null
ctl wait 4
before=$(info)
ctl chat "/toolbelt put minecraft:shulker_box 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
echo "$line" | grep -q "minecraft:shulker_box" && fail "a shulker box went into the belt: $line"
[ "$(count_item minecraft:shulker_box)" = 1 ] || fail "the refused shulker box left the inventory"
[ "$before" = "$line" ] || fail "the refused shulker box changed the belt: '$before' -> '$line'"

# SELFTEST=1 inverts in the dyed leg below, after every prior leg has
# run green in the same run (see the end of that leg).

say "an extraction that does not fit keeps the tool in the belt"
# Fill every inventory slot and the off hand, then ask for a belt slot back. The
# old extraction removed the stack from the belt before giving it, so a full
# inventory destroyed the tool; the belt must be unchanged instead.
ctl command "clear @s minecraft:stone" >/dev/null
ctl wait 3
before=$(info)
echo "readout before: $before"
for _ in $(seq 1 36); do ctl command "give @s minecraft:stone 64" >/dev/null; done
ctl command "item replace entity @s weapon.offhand with minecraft:stone 64" >/dev/null
ctl wait 4
ctl chat "/toolbelt take 0 1" >/dev/null
ctl wait 4
after=$(info)
echo "readout after:  $after"
[ "$before" = "$after" ] || fail "a full inventory changed the belt: '$before' -> '$after'"
ctl command "clear @s minecraft:stone" >/dev/null
ctl wait 3

say "control: a container-bearing bundle is refused (review-fix regression)"
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:bundle 1 >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before: $before"
[ "$before" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] || fail "the fresh belt before the bundle control is not exactly empty: $before"
ctl chat "/toolbelt put minecraft:bundle 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout: $line"
[ "$line" = "$before" ] || fail "a bundle went into the belt (container-bearing refusal regressed): '$before' -> '$line'"
[ "$(count_item minecraft:bundle)" = 1 ] || fail "the refused bundle left the inventory"

say "both click paths: the chest click inserts (right_click_block) and does not open the chest"
ctl command "execute in minecraft:the_end run setblock 2 64 0 minecraft:chest" >/dev/null
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 4
ctl command "clear @s" >/dev/null
ctl wait 4
ctl interact 2 64 0 west >/dev/null || fail "cannot right-click the chest block with an empty hand"
ctl wait 5
screen=$(ctl state | jq -r '.screen // ""')
echo "screen after the empty-hand chest click: $screen"
[ "$screen" = container ] || fail "differential failed: the chest did not open for an empty hand, so no-open below proves nothing"
ctl close >/dev/null
ctl wait 4
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl command "item replace entity @s weapon.offhand with minecraft:iron_axe 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before: $before"
[ "$before" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] || fail "the fresh belt before the block click is not exactly empty: $before"
ctl interact 2 64 0 west >/dev/null || fail "cannot right-click the chest block with the belt"
ctl wait 6
line=$(info)
echo "readout after block-click insert: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]" ] || fail "right_click_block did not insert exactly the off-hand axe: $line"
off=$(ctl inventory | jq -r '.offhand.item // "none"')
echo "offhand after block-click insert: $off"
[ "$off" != "minecraft:iron_axe" ] || fail "the off-hand still holds the axe the block click should have inserted"
screen=$(ctl state | jq -r '.screen // ""')
echo "screen after block-click insert: $screen"
[ "$screen" != container ] || fail "the chest opened on the belt's block click (right_click_block did not take the click)"
ctl block 2 64 0 | grep -q "minecraft:chest" || fail "the chest block changed under the belt click: $(ctl block 2 64 0)"

say "right_click_block opens the belt menu, and the open menu refreshes"
ctl wait 4
ctl interact 2 64 0 west >/dev/null || fail "cannot right-click the chest block to open the belt menu"
ctl wait-for screen container --timeout 10 >/dev/null \
    || fail "the belt menu did not open on the block click (screen=$(ctl state | jq -r '.screen // ""'))"
menu=$(ctl menu)
echo "$menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot == 300 and .stack.item == "minecraft:iron_axe")] | length')" = 1 ] \
    || fail "the block-click menu does not show the axe in belt slot 300: $menu"
line=$(info)
echo "readout with menu open: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]" ] || fail "opening the belt menu changed the belt: $line"
# Refresh: put the pickaxe into the belt while its menu is open; the next
# server ticks must push the new contents into the open menu.
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 8
screen=$(ctl state | jq -r '.screen // ""')
echo "screen after the in-menu put: $screen"
[ "$screen" = container ] || fail "the belt menu closed during the in-menu put, so no refresh could be observed"
menu=$(ctl menu)
echo "$menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot == 300 and .stack.item == "minecraft:iron_axe")] | length')" = 1 ] \
    || fail "after the in-menu put the menu lost the axe: $menu"
[ "$(echo "$menu" | jq '[.slots[] | select(.slot == 301 and .stack.item == "minecraft:iron_pickaxe")] | length')" = 1 ] \
    || fail "the open belt menu did not refresh to show the newly put pickaxe in slot 301: $menu"
line=$(info)
echo "readout after in-menu put: $line"
[ "$line" = "toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_axe(1),1:minecraft:iron_pickaxe(1)]" ] || fail "the in-menu put did not insert exactly the pickaxe: $line"
ctl close >/dev/null
ctl wait 4

say "sneak extract through use_item (air), exact readout"
before=$(info)
echo "readout before: $before"
[ "$before" = "toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_axe(1),1:minecraft:iron_pickaxe(1)]" ] || fail "the belt before the sneak extract is not the expected two tools: $before"
ctl key shift down >/dev/null
ctl wait 3
[ "$(sneaking)" = true ] || fail "the player is not sneaking after 'key shift down'"
ctl look 0 -90 >/dev/null
ctl wait 2
ctl use-item >/dev/null || fail "cannot sneak-use the belt in the air"
ctl wait 6
ctl key shift up >/dev/null
ctl wait 3
[ "$(sneaking)" = false ] || fail "the player is still sneaking after 'key shift up'"
line=$(info)
echo "readout after air sneak extract: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[1:minecraft:iron_pickaxe(1)]" ] || fail "the sneak extract (use_item) did not take exactly the first occupied slot: $line"
[ "$(count_item minecraft:iron_axe)" = 1 ] || fail "the sneak-extracted axe did not reach the inventory"

say "sneak extract through right_click_block (block), exact readout"
ctl key shift down >/dev/null
ctl wait 3
[ "$(sneaking)" = true ] || fail "the player is not sneaking for the block sneak extract"
ctl interact 2 64 0 west >/dev/null || fail "cannot sneak-right-click the chest block with the belt"
ctl wait 6
ctl key shift up >/dev/null
ctl wait 3
[ "$(sneaking)" = false ] || fail "the player is still sneaking after the block sneak extract"
line=$(info)
echo "readout after block sneak extract: $line"
[ "$line" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] || fail "the block sneak extract (right_click_block) did not empty the belt exactly: $line"
[ "$(count_item minecraft:iron_pickaxe)" = 1 ] || fail "the block-extracted pickaxe did not reach the inventory"
screen=$(ctl state | jq -r '.screen // ""')
echo "screen after block sneak extract: $screen"
[ "$screen" != container ] || fail "the chest opened on the sneak block click instead of the belt extracting"

say "swap key: ctl key r trades the held stack with belt slot 0, both directions exact"
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
before=$(info)
echo "readout before the swap gesture: $before"
[ "$before" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]" ] || fail "the belt before the swap gesture does not hold exactly the axe in slot 0: $before"
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl wait 4
ctl select minecraft:iron_pickaxe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the swap gesture: $held_now"
[ "$held_now" = "minecraft:iron_pickaxe" ] || fail "the pickaxe is not held before the swap gesture: $held_now"
ctl key r tap >/dev/null || fail "ctl key r tap was refused"
ctl wait 6
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the swap gesture: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the swap key did not trade the held pickaxe for belt slot 0's axe: $held_now"
select_belt
line=$(info)
echo "readout after the swap gesture: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_pickaxe(1)]" ] || fail "the swap key did not put exactly the held pickaxe in belt slot 0: $line"
[ "$(count_item minecraft:iron_pickaxe)" = 0 ] || fail "the swapped-in pickaxe is still counted in the inventory"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the reverse swap gesture: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the reverse swap gesture: $held_now"
ctl key r tap >/dev/null || fail "ctl key r tap (reverse) was refused"
ctl wait 6
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the reverse swap gesture: $held_now"
[ "$held_now" = "minecraft:iron_pickaxe" ] || fail "the reverse swap did not trade the held axe back for belt slot 0's pickaxe: $held_now"
select_belt
line=$(info)
echo "readout after the reverse swap: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]" ] || fail "the reverse swap did not restore exactly the axe in belt slot 0: $line"

say "swap key control: a plain stackable in hand swaps nothing"
select_belt
before=$(info)
echo "readout before the plain-stack swap gesture: $before"
[ "$before" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_axe(1)]" ] || fail "the belt before the plain-stack control is not exactly the axe in slot 0: $before"
ctl give minecraft:stone 64 >/dev/null
ctl wait 4
ctl select minecraft:stone >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the plain-stack swap gesture: $held_now"
[ "$held_now" = "minecraft:stone" ] || fail "the stone is not held before the plain-stack swap gesture: $held_now"
ctl key r tap >/dev/null || fail "ctl key r tap (plain-stack control) was refused"
ctl wait 6
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the plain-stack swap gesture: $held_now"
[ "$held_now" = "minecraft:stone" ] || fail "the plain stone swapped out of the hand against belt slot 0: $held_now"
select_belt
line=$(info)
echo "readout after the plain-stack swap gesture: $line"
[ "$line" = "$before" ] || fail "the plain stone changed the belt: '$before' -> '$line'"
[ "$(count_item minecraft:stone)" = 64 ] || fail "the plain stone left the inventory on the swap gesture"

say "radial wheel: key r down opens the screen, a sector pick trades with that belt slot"
# Setup exact: the belt holds [0:iron_pickaxe, 1:iron_axe] and a second
# pickaxe is held. Picking sector 1 from the wheel must make the held stack
# the axe and put the held pickaxe in belt slot 1, with belt slot 0's pickaxe
# untouched — a pick that wrongly took slot 0 would leave the held pickaxe
# held (pickaxe for pickaxe) and fail below.
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
before=$(info)
echo "readout before the radial pick: $before"
[ "$before" = "toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_pickaxe(1),1:minecraft:iron_axe(1)]" ] \
    || fail "the belt before the radial pick is not exactly pickaxe slot 0, axe slot 1: $before"
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl wait 4
ctl select minecraft:iron_pickaxe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the radial pick: $held_now"
[ "$held_now" = "minecraft:iron_pickaxe" ] || fail "the second pickaxe is not held before the radial pick: $held_now"
ctl key r down >/dev/null || fail "ctl key r down was refused"
ctl wait 20 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the radial open: $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open as a mod screen (screen=$screen_now)"
# The sector-1 anchor point comes from the parsed ui bounds (the parsed
# screen can still be widget-less under load; retry the parse).
radial_anchor_1() { # -> "X Y" GUI px of the slot-1 anchor, or empty
    jq -r '[.widgets[]? | select(.label == "1") | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)][0] // empty' <<<"$1"
}
PT1=""
for attempt in 1 2 3 4 5 6; do
    ui_r=$(ctl ui)
    PT1=$(radial_anchor_1 "$ui_r")
    if [ -n "$PT1" ]; then
        break
    fi
    echo "  radial ui parse attempt $attempt has no slot-1 anchor yet; waiting"
    ctl wait 10 >/dev/null
done
echo "  radial widgets (parsed): $(jq -c '[.widgets[]? | {id, label, bounds}]' <<<"$ui_r")"
echo "  radial slot-1 anchor centre (parsed ui bounds): $PT1"
[ -n "$PT1" ] || fail "no parsed radial anchor for belt slot 1: $ui_r"
RADIAL_DIR=${TOOLBELT_RADIAL_PNG_DIR:-$PNG_ROOT/toolbelt-radialmenu}
mkdir -p "$RADIAL_DIR"
ctl screenshot "$RADIAL_DIR/radial-open.png" >/dev/null 2>&1 || fail "the radial open screenshot did not run"
echo "  radial screenshot: $RADIAL_DIR/radial-open.png (expect a wheel: slot 0 pickaxe icon, slot 1 axe icon, Tool Belt hub, NO insert tile on a full belt, matching the parsed readout above)"
ctl click-at $PT1 >/dev/null || fail "the radial sector-1 click failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 6 >/dev/null
held_after_pick=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the radial pick: $held_after_pick"
[ "$held_after_pick" = "minecraft:iron_axe" ] || fail "picking belt slot 1 from the wheel did not make the held stack the axe: $held_after_pick"
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the radial pick: $screen_now"
[ "$screen_now" != "mod" ] || fail "the radial wheel stayed open after the pick"
select_belt
line=$(info)
echo "readout after the radial pick: $line"
[ "$line" = "toolbelt:belt size=2 slots=2/2 contents=[0:minecraft:iron_pickaxe(1),1:minecraft:iron_pickaxe(1)]" ] \
    || fail "the radial pick did not put the held pickaxe in belt slot 1 with belt slot 0's pickaxe restored/kept: $line"
[ "$(count_item minecraft:iron_pickaxe)" = 0 ] || fail "a loose pickaxe is still counted after the radial pick"

say "radial wheel control: a plain stackable picked from the screen swaps nothing"
select_belt
before=$(info)
echo "readout before the plain-stack radial pick: $before"
ctl give minecraft:stone 64 >/dev/null
ctl wait 4
ctl select minecraft:stone >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the plain-stack radial pick: $held_now"
[ "$held_now" = "minecraft:stone" ] || fail "the stone is not held before the plain-stack radial pick: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (plain control) was refused"
ctl wait 20 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the radial open (plain control): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the plain-stack control (screen=$screen_now)"
PT1=""
for attempt in 1 2 3 4 5 6; do
    ui_r=$(ctl ui)
    PT1=$(radial_anchor_1 "$ui_r")
    if [ -n "$PT1" ]; then
        break
    fi
    echo "  radial ui parse attempt $attempt (plain control) has no slot-1 anchor yet; waiting"
    ctl wait 10 >/dev/null
done
[ -n "$PT1" ] || fail "no parsed radial anchor for belt slot 1 (plain control): $ui_r"
ctl click-at $PT1 >/dev/null || fail "the plain-control radial sector click failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 6 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the plain-stack radial pick: $held_now"
[ "$held_now" = "minecraft:stone" ] || fail "the plain stone swapped out of the hand from the wheel: $held_now"
select_belt
line=$(info)
echo "readout after the plain-stack radial pick: $line"
[ "$line" = "$before" ] || fail "the plain stone changed the belt from the wheel: '$before' -> '$line'"
[ "$(count_item minecraft:stone)" = 64 ] || fail "the plain stone left the inventory on the radial pick"

say "radial wheel cancel: Escape closes the screen and swaps nothing"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the radial cancel: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the radial cancel: $held_now"
select_belt
before=$(info)
echo "readout before the radial cancel: $before"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
ctl key r down >/dev/null || fail "ctl key r down (cancel) was refused"
ctl wait 20 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the radial open (cancel): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the cancel control (screen=$screen_now)"
ctl key esc tap >/dev/null || fail "ctl key esc tap was refused"
ctl wait 6 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after Escape: $screen_now"
[ "$screen_now" = "playing" ] || fail "Escape did not close the radial wheel (screen=$screen_now)"
ctl key r up >/dev/null 2>&1 || true
ctl wait 4 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the radial cancel: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "Escape-cancel changed the held stack: $held_now"
select_belt
line=$(info)
echo "readout after the radial cancel: $line"
[ "$line" = "$before" ] || fail "Escape-cancel changed the belt: '$before' -> '$line'"

# SELFTEST=1 inverts at the end of the radial-remainder leg below (after
# every prior leg, this one included, has run green in the same run); the
# dyed leg's own inversion is then unreachable in a selftest run.

say "radial remainder: cycle keys walk occupied slots with wraparound, insert sector fills the first empty slot"
# Setup: a nine-slot belt given directly with its size component (the
# anvil chain itself is proven in its own leg below), holding exactly
# pickaxe slot 0 / shovel slot 2 with slot 1 empty, so a cycle that lands
# on slot 1 is visibly wrong. A chat pick of slot 2 first sets the tracked
# last-traded slot, so every cycle below has a known start whatever
# earlier legs traded.
ctl command "clear @s" >/dev/null
ctl command "give @s toolbelt:belt[toolbelt:belt_size=9] 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl give minecraft:iron_shovel 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
before=$(info)
echo "readout after the sized-belt seed: $before"
[ "$before" = "toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]" ] \
    || fail "the seeded belt is not size 9 holding exactly the pickaxe: $before"
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt put minecraft:iron_shovel 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt take 1" >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before the cycle gestures: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the belt before the cycle gestures is not exactly pickaxe slot 0 + shovel slot 2: $before"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the setting pick: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the setting pick: $held_now"
ctl chat "/toolbelt pick 2" >/dev/null
ctl wait 5
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the setting pick: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the setting pick of slot 2 did not make the held stack the shovel: $held_now"
select_belt
line=$(info)
echo "readout after the setting pick: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the setting pick did not put exactly the axe in slot 2: $line"
cycle_with_key() { # key-name -> parsed held stack after the gesture
    ctl key r down >/dev/null || fail "ctl key r down (cycle) was refused"
    ctl wait 15 >/dev/null
    screen_now=$(ctl state | jq -r '.screen // ""')
    echo "screen with the wheel open (cycle $1): $screen_now" >&2
    [ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the cycle key (screen=$screen_now)"
    ctl key "$1" tap >/dev/null || fail "ctl key $1 tap was refused"
    ctl wait 10 >/dev/null
    ctl key r up >/dev/null 2>&1 || true
    ctl wait 5 >/dev/null
    screen_now=$(ctl state | jq -r '.screen // ""')
    echo "screen after the cycle key $1: $screen_now" >&2
    [ "$screen_now" != "mod" ] || fail "the radial wheel stayed open after the cycle key $1"
    ctl inventory | jq -r '.held.item // empty'
}
# Next from slot 2 wraps to slot 0: held shovel <-> slot 0 pickaxe.
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
held_now=$(cycle_with_key key.keyboard.period)
echo "held after cycle next (wrap 2->0): $held_now"
[ "$held_now" = "minecraft:iron_pickaxe" ] || fail "cycle next from slot 2 did not wrap to slot 0's pickaxe: $held_now"
select_belt
line=$(info)
echo "readout after cycle next (wrap 2->0): $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_shovel(1),2:minecraft:iron_axe(1)]" ] \
    || fail "cycle next wrap did not put exactly the shovel in slot 0: $line"
# Next from slot 0 skips the empty slot 1 to slot 2: held pickaxe <-> axe.
ctl select minecraft:iron_pickaxe >/dev/null
ctl wait 3
held_now=$(cycle_with_key key.keyboard.period)
echo "held after cycle next (0->2 over empty 1): $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "cycle next from slot 0 did not skip empty slot 1 to slot 2's axe: $held_now"
select_belt
line=$(info)
echo "readout after cycle next (0->2 over empty 1): $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_shovel(1),2:minecraft:iron_pickaxe(1)]" ] \
    || fail "cycle next skip did not put exactly the pickaxe in slot 2: $line"
# Previous from slot 2 returns to slot 0: held axe <-> shovel.
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(cycle_with_key key.keyboard.comma)
echo "held after cycle prev (2->0): $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "cycle prev from slot 2 did not return to slot 0's shovel: $held_now"
select_belt
line=$(info)
echo "readout after cycle prev (2->0): $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_axe(1),2:minecraft:iron_pickaxe(1)]" ] \
    || fail "cycle prev did not put exactly the axe in slot 0: $line"
# Previous from slot 0 wraps to slot 2: held shovel <-> pickaxe.
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
held_now=$(cycle_with_key key.keyboard.comma)
echo "held after cycle prev (wrap 0->2): $held_now"
[ "$held_now" = "minecraft:iron_pickaxe" ] || fail "cycle prev from slot 0 did not wrap to slot 2's pickaxe: $held_now"
select_belt
line=$(info)
echo "readout after cycle prev (wrap 0->2): $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_axe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "cycle prev wrap did not put exactly the shovel in slot 2: $line"
say "insert sector: the held stack lands in the first empty slot, occupied slots untouched"
radial_anchor_plus() { # -> "X Y" GUI px of the insert-sector anchor, or empty
    jq -r '[.widgets[]? | select(.label == "+") | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)][0] // empty' <<<"$1"
}
open_wheel_for_insert() {
    ctl select minecraft:iron_pickaxe >/dev/null 2>&1 || true
    ctl wait 3 >/dev/null
    ctl key r down >/dev/null || fail "ctl key r down (insert) was refused"
    ctl wait 15 >/dev/null
    screen_now=$(ctl state | jq -r '.screen // ""')
    echo "screen with the wheel open (insert): $screen_now"
    [ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the insert sector (screen=$screen_now)"
    PTPLUS=""
    for attempt in 1 2 3 4 5 6; do
        ui_r2=$(ctl ui)
        PTPLUS=$(radial_anchor_plus "$ui_r2")
        if [ -n "$PTPLUS" ]; then
            break
        fi
        echo "  insert anchor parse attempt $attempt has no '+' anchor yet; waiting"
        ctl wait 10 >/dev/null
    done
    echo "  radial widgets (parsed, insert): $(jq -c '[.widgets[]? | {id, label, bounds}]' <<<"$ui_r2")"
    echo "  insert anchor centre (parsed ui bounds): $PTPLUS"
    [ -n "$PTPLUS" ] || fail "no parsed insert-sector anchor in the wheel: $ui_r2"
    WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_r2")
    echo "  wheel widget labels (parsed, insert): $WHEEL_LABELS"
    [ "$WHEEL_LABELS" = "0,2,+" ] \
        || fail "the wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
}
open_wheel_for_insert
ctl screenshot "$RADIAL_DIR/radial-insert.png" >/dev/null 2>&1 || fail "the insert wheel screenshot did not run"
echo "  radial insert screenshot: $RADIAL_DIR/radial-insert.png (expect the wheel with the '+' insert tile last, matching the parsed readout)"
ctl click-at $PTPLUS >/dev/null || fail "the insert sector click failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the insert: '${held_now:-none}'"
[ -z "$held_now" ] || fail "the insert left a stack in hand: $held_now"
select_belt
line=$(info)
echo "readout after the insert: $line"
[ "$line" = "toolbelt:belt size=9 slots=3/9 contents=[0:minecraft:iron_axe(1),1:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the insert did not put exactly the held pickaxe in the first empty slot 1 with occupied slots untouched: $line"
say "insert sector control: an empty hand inserts nothing"
ctl command "item replace entity @s hotbar.8 with minecraft:air 1" >/dev/null
ctl select 9 >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the empty-hand insert: '${held_now:-none}'"
[ -z "$held_now" ] || fail "the hand is not empty before the empty-hand insert: $held_now"
select_belt
before=$(info)
echo "readout before the empty-hand insert: $before"
ctl command "item replace entity @s hotbar.8 with minecraft:air 1" >/dev/null
ctl select 9 >/dev/null
ctl wait 3
ctl key r down >/dev/null || fail "ctl key r down (empty-hand insert) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (empty-hand insert): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the empty-hand insert (screen=$screen_now)"
WHEEL_LABELS=""
for attempt in 1 2 3 4 5 6; do
    ui_r2=$(ctl ui)
    WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_r2")
    if [ -n "$WHEEL_LABELS" ]; then
        break
    fi
    echo "  wheel label parse attempt $attempt (empty hand) has no widgets yet; waiting"
    ctl wait 10 >/dev/null
done
echo "  wheel widget labels (parsed, empty hand): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,1,2" ] \
    || fail "the empty-hand wheel does not hide the insert sector (labels: $WHEEL_LABELS, expected exactly occupied slots 0, 1 and 2)"
ctl screenshot "$RADIAL_DIR/radial-emptyhand.png" >/dev/null 2>&1 || fail "the empty-hand wheel screenshot did not run"
echo "  radial empty-hand screenshot: $RADIAL_DIR/radial-emptyhand.png (expect occupied tiles 0, 1 and 2 only, no '+' insert tile)"
ctl key esc tap >/dev/null || fail "ctl key esc tap (empty-hand insert) was refused"
ctl wait 6 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 4 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after Escape (empty-hand insert): $screen_now"
[ "$screen_now" = "playing" ] || fail "Escape did not close the empty-hand wheel (screen=$screen_now)"
# The insert action itself stays inert with an empty hand.
ctl chat "/toolbelt insert" >/dev/null
ctl wait 4
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the empty-hand insert: '${held_now:-none}'"
[ -z "$held_now" ] || fail "the empty-hand insert put a stack in hand: $held_now"
select_belt
line=$(info)
echo "readout after the empty-hand insert: $line"
[ "$line" = "$before" ] || fail "the empty-hand insert changed the belt: '$before' -> '$line'"
# SELFTEST=1 no longer inverts here: the inversion moved to the server
# config leg below (after every prior leg, this one included, green).

say "the carried recipes craft in a real crafting table"
ctl command "clear @s" >/dev/null
ctl command "execute in minecraft:the_end run setblock 5 64 5 minecraft:crafting_table" >/dev/null
ctl wait 3
python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 5 64 5 \
    || fail "the carried recipes did not craft"

say "a pouch upgrades a belt to nine slots at an anvil, at the jar's level costs"
# The anvil script switches the player to survival in The End for the level
# costs; the dragon kills that fixture mid-chain (dead screen at the
# nine-slot control, wearing slice 2026-12-14, twice in a row). Resistance
# keeps it alive, as in the tooltip leg below; it does not touch XP costs.
ctl command "effect give @s minecraft:resistance 9999 255" >/dev/null
ctl command "execute in minecraft:the_end run setblock 16 48 16 minecraft:anvil" >/dev/null
ctl wait 3
python3 "$PORT/tools/anvil_check.py" "$SOCK" "$CTL" 16 48 16 \
    || fail "the anvil upgrade chain did not hold"

say "tooltip: the belt line over the size-9 belt, none over a plain tool (offscreen hover screenshots)"
# The anvil left a size-9 belt holding the pickaxe, held (parsed exact). Its
# tooltip must read the size component: `Upgrades: 7 (9 slots)`. No ctl reply
# carries tooltip text, so this leg parses the slot geometry, screenshots all
# three hovers (read after the run), and compares tooltip-box pixels: the
# belt's two-line box against a plain diamond's name-only box. The plain
# iron_pickaxe hover is the control a reader checks for the belt line's
# absence (its own attribute lines are vanilla's).
line=$(info)
echo "readout: $line"
[ "$line" = "toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]" ] \
    || fail "the belt before the tooltip leg is not the anvil's exact size-9 belt: $line"
ctl command "item replace entity @s inventory.9 with minecraft:iron_pickaxe 1" >/dev/null
ctl command "item replace entity @s inventory.10 with minecraft:diamond 5" >/dev/null
ctl wait 5 >/dev/null
ctl command "gamemode survival @s" >/dev/null
ctl wait 5 >/dev/null
# The End's dragon kills a survival player mid-hover (seen in a SELFTEST run:
# the diamond frame was the death screen). Resistance keeps the fixture alive
# for the few seconds the hovers take; it does not touch the tooltip surface.
ctl command "effect give @s minecraft:resistance 9999 255" >/dev/null
ctl wait 3 >/dev/null
ctl open-inventory >/dev/null
ctl wait 12 >/dev/null
# The parsed screen can still be slot-less under load; retry the parse (the
# fixtures must all be present before any hover point is trusted).
screen_t=""
for attempt in 1 2 3 4 5 6; do
    screen_t=$(ctl screen)
    if jq -e '.slots[]? | select(.item == "toolbelt:belt")' <<<"$screen_t" >/dev/null 2>&1; then
        break
    fi
    echo "  inventory screen parse attempt $attempt has no belt slot yet; waiting"
    ctl wait 10 >/dev/null
done
echo "  inventory screen slots (parsed): $(jq -c '[.slots[]? | select(.item == "toolbelt:belt" or .item == "minecraft:diamond") | {slot, item, count}]' <<<"$screen_t")"
BELT_TSLOT=$(jq -r '[.slots[]? | select(.item == "toolbelt:belt")][0].slot // empty' <<<"$screen_t")
PICK_TSLOT=$(jq -r '[.slots[]? | select(.item == "minecraft:iron_pickaxe")][0].slot // empty' <<<"$screen_t")
DIAMOND_TSLOT=$(jq -r '[.slots[]? | select(.item == "minecraft:diamond")][0].slot // empty' <<<"$screen_t")
echo "  screen slots: belt=$BELT_TSLOT pickaxe=$PICK_TSLOT diamond=$DIAMOND_TSLOT"
[ -n "$BELT_TSLOT" ] && [ -n "$PICK_TSLOT" ] && [ -n "$DIAMOND_TSLOT" ] \
    || fail "the hover fixtures are not all in the parsed inventory screen: $(jq -c '.slots[0:6]' <<<"$screen_t")"
slot_centre_t() { # slot_centre_t SCREEN_SLOT -> "X Y" GUI px (parsed bounds centre)
    jq -r --arg id "slot-$1" '.widgets[]? | select(.id == $id) | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)' <<<"$ui_t"
}
# The parsed widget list can still be empty under load; retry it like the
# screen parse above (the hover points must all parse before any screenshot).
BELT_PT=""; PICK_PT=""; DIAMOND_PT=""
for attempt in 1 2 3 4 5 6; do
    ui_t=$(ctl ui)
    BELT_PT=$(slot_centre_t "$BELT_TSLOT")
    PICK_PT=$(slot_centre_t "$PICK_TSLOT")
    DIAMOND_PT=$(slot_centre_t "$DIAMOND_TSLOT")
    if [ -n "$BELT_PT" ] && [ -n "$PICK_PT" ] && [ -n "$DIAMOND_PT" ]; then
        break
    fi
    echo "  ui bounds parse attempt $attempt incomplete (belt='$BELT_PT' pickaxe='$PICK_PT' diamond='$DIAMOND_PT'); waiting"
    ctl wait 10 >/dev/null
done
echo "  hover points (parsed ui bounds): belt at $BELT_PT, pickaxe at $PICK_PT, diamond at $DIAMOND_PT"
[ -n "$BELT_PT" ] && [ -n "$PICK_PT" ] && [ -n "$DIAMOND_PT" ] \
    || fail "no parsed ui bounds for the hover slots: $(jq -c '.widgets[]? | select(.id | startswith("slot-")) | {id, bounds}' <<<"$ui_t" | head -c 600)"
SHOT_DIR=${TOOLBELT_TOOLTIP_PNG_DIR:-$PNG_ROOT/toolbelt-tooltiprow}
mkdir -p "$SHOT_DIR"
hover_at() { # hover_at "X Y"
    ctl scroll-at $1 0 >/dev/null
    ctl wait 14 >/dev/null
}
hover_at "$BELT_PT"
ctl screenshot "$SHOT_DIR/tooltip-belt.png" >/dev/null 2>&1 || fail "the belt hover screenshot did not run"
echo "  belt hover screenshot: $SHOT_DIR/tooltip-belt.png (expect verbatim: Upgrades: 7 (9 slots), matching the parsed size=9 readout)"
hover_at "$PICK_PT"
ctl screenshot "$SHOT_DIR/tooltip-pickaxe.png" >/dev/null 2>&1 || fail "the plain pickaxe hover screenshot did not run"
echo "  plain pickaxe hover screenshot: $SHOT_DIR/tooltip-pickaxe.png (expect no Upgrades line)"
hover_at "$DIAMOND_PT"
ctl screenshot "$SHOT_DIR/tooltip-diamond.png" >/dev/null 2>&1 || fail "the plain diamond hover screenshot did not run"
echo "  plain diamond hover screenshot: $SHOT_DIR/tooltip-diamond.png (expect name only)"
ctl close >/dev/null
ctl wait 6 >/dev/null
ctl command "gamemode creative @s" >/dev/null
ctl wait 4 >/dev/null
for f in tooltip-belt tooltip-pickaxe tooltip-diamond; do
    [ -s "$SHOT_DIR/$f.png" ] || fail "the $f screenshot is missing or empty: $SHOT_DIR/$f.png"
    echo "  $f.png: $(stat -c%s "$SHOT_DIR/$f.png") bytes"
done
tooltip_box_px() { # tooltip_box_px PNG -> dark-fill pixel count in the inventory region
    # Scoped to the inventory window's lower part (where every slot hover here
    # draws its tooltip): the whole-frame count also includes the world
    # background behind the GUI, which drifts between frames and swamps the
    # one-line tooltip difference. Inside the crop the background is the same
    # GUI in all three frames; only the tooltip box changes.
    python3 - "$1" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
px = im.load()
w, h = im.size
x0, x1 = int(w * 0.26), int(w * 0.75)
y0, y1 = int(h * 0.47), int(h * 0.92)
n = 0
for y in range(y0, y1):
    for x in range(x0, x1):
        r, g, b = px[x, y]
        if r < 48 and g < 32 and 8 < b < 96:
            n += 1
print(n)
PY
}
BOX_BELT=$(tooltip_box_px "$SHOT_DIR/tooltip-belt.png")
BOX_PICKAXE=$(tooltip_box_px "$SHOT_DIR/tooltip-pickaxe.png")
BOX_DIAMOND=$(tooltip_box_px "$SHOT_DIR/tooltip-diamond.png")
echo "  tooltip-box dark pixels: belt(size9)=$BOX_BELT pickaxe(plain tool)=$BOX_PICKAXE diamond(plain)=$BOX_DIAMOND"
# SELFTEST=1 inverts in the dyed leg below (after every prior leg), so a
# selftest run proves every prior leg green first.
[ "$BOX_BELT" -gt "$BOX_DIAMOND" ] \
    || fail "the belt tooltip box ($BOX_BELT dark px) is not larger than the plain diamond's ($BOX_DIAMOND dark px) — the Upgrades line was not drawn"
echo "tooltip PASS: the size-9 belt hover draws a strictly larger tooltip box than the plain diamond's name-only box (parsed geometry, screenshots taken); exact wording is read from the PNGs after the run and must be verbatim 'Upgrades: 7 (9 slots)' with no such line over the plain pickaxe"

say "dyed belt: belt + one red dye crafts the exact dyed_color, and the hovered belt draws tinted"
# tools/dye_check.py crafts in the table at 5 64 5 (belt + stone first, which
# must craft nothing), asserts the result slot's parsed output id and its exact
# dyed_color (one red dye = 0xB02E26), takes the result and asserts both
# ingredients were consumed, then gives one plain belt as the visual control.
# Resistance covers the End hover seconds, as in the tooltip leg.
ctl command "effect give @s minecraft:resistance 9999 255" >/dev/null
ctl wait 3 >/dev/null
DYED_OUT=$(python3 "$PORT/tools/dye_check.py" "$SOCK" "$CTL" 5 64 5) \
    || { echo "$DYED_OUT"; fail "the dyed belt did not craft with its exact dyed_color"; }
echo "$DYED_OUT"
DYED_RGB=$(grep -oE 'parsed dyed_color rgb: [0-9]+' <<<"$DYED_OUT" | grep -oE '[0-9]+$' || true)
echo "  dyed belt parsed dyed_color rgb: $DYED_RGB (want 11546150 = 0xB02E26)"
[ "$DYED_RGB" = "11546150" ] \
    || fail "the crafted belt's parsed dyed_color is '$DYED_RGB', not exactly one red dye (0xB02E26)"
ctl command "gamemode survival @s" >/dev/null
ctl wait 5 >/dev/null
ctl command "effect give @s minecraft:resistance 9999 255" >/dev/null
ctl wait 3 >/dev/null
ctl open-inventory >/dev/null
ctl wait 12 >/dev/null
# Both belts must parse in the inventory screen, told apart only by the
# dyed_color component: the dyed one carries it, the plain control does not.
screen_d=""
for attempt in 1 2 3 4 5 6; do
    screen_d=$(ctl screen)
    if jq -e '[.slots[]? | select(.item == "toolbelt:belt" and ((.components // "") | tostring | contains("dyed_color")))] | length == 1' <<<"$screen_d" >/dev/null 2>&1 \
        && jq -e '[.slots[]? | select(.item == "toolbelt:belt" and (((.components // "") | tostring | contains("dyed_color")) | not))] | length >= 1' <<<"$screen_d" >/dev/null 2>&1; then
        break
    fi
    echo "  dyed inventory parse attempt $attempt incomplete; waiting"
    ctl wait 10 >/dev/null
done
echo "  inventory belts (parsed): $(jq -c '[.slots[]? | select(.item == "toolbelt:belt") | {slot, count, components}]' <<<"$screen_d")"
DYED_DSLOT=$(jq -r '[.slots[]? | select(.item == "toolbelt:belt" and ((.components // "") | tostring | contains("dyed_color")))][0].slot // empty' <<<"$screen_d")
PLAIN_DSLOT=$(jq -r '[.slots[]? | select(.item == "toolbelt:belt" and (((.components // "") | tostring | contains("dyed_color")) | not))][0].slot // empty' <<<"$screen_d")
echo "  screen slots: dyed belt=$DYED_DSLOT plain belt=$PLAIN_DSLOT"
[ -n "$DYED_DSLOT" ] && [ -n "$PLAIN_DSLOT" ] \
    || fail "the dyed and plain belts are not both parsed in the inventory screen: $(jq -c '[.slots[]? | select(.item == "toolbelt:belt")]' <<<"$screen_d")"
ui_d=""
for attempt in 1 2 3 4 5 6; do
    ui_d=$(ctl ui)
    DYED_PT=$(jq -r --arg id "slot-$DYED_DSLOT" '.widgets[]? | select(.id == $id) | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)' <<<"$ui_d")
    PLAIN_PT=$(jq -r --arg id "slot-$PLAIN_DSLOT" '.widgets[]? | select(.id == $id) | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)' <<<"$ui_d")
    if [ -n "$DYED_PT" ] && [ -n "$PLAIN_PT" ]; then
        break
    fi
    echo "  dyed ui bounds parse attempt $attempt incomplete (dyed='$DYED_PT' plain='$PLAIN_PT'); waiting"
    ctl wait 10 >/dev/null
done
echo "  hover points (parsed ui bounds): dyed belt at $DYED_PT, plain belt at $PLAIN_PT"
[ -n "$DYED_PT" ] && [ -n "$PLAIN_PT" ] \
    || fail "no parsed ui bounds for the dyed/plain belt hover slots"
DYED_DIR=${TOOLBELT_DYED_PNG_DIR:-$PNG_ROOT/toolbelt-dyedrow}
mkdir -p "$DYED_DIR"
hover_at "$DYED_PT"
ctl screenshot "$DYED_DIR/dyed-belt.png" >/dev/null 2>&1 || fail "the dyed belt hover screenshot did not run"
echo "  dyed belt hover screenshot: $DYED_DIR/dyed-belt.png (expect the belt icon in slot $DYED_DSLOT visibly red-tinted, agreeing with the parsed dyed_color 0xB02E26)"
hover_at "$PLAIN_PT"
ctl screenshot "$DYED_DIR/plain-belt.png" >/dev/null 2>&1 || fail "the plain belt hover screenshot did not run"
echo "  plain belt hover screenshot: $DYED_DIR/plain-belt.png (expect the belt icon in slot $PLAIN_DSLOT brown, untinted)"
ctl close >/dev/null
ctl wait 6 >/dev/null
ctl command "gamemode creative @s" >/dev/null
ctl wait 4 >/dev/null
for f in dyed-belt plain-belt; do
    [ -s "$DYED_DIR/$f.png" ] || fail "the $f screenshot is missing or empty: $DYED_DIR/$f.png"
    echo "  $f.png: $(stat -c%s "$DYED_DIR/$f.png") bytes"
done
red_px() { # red_px PNG -> strongly-red pixel count in the inventory region
    # Same crop as the tooltip leg. Strong red (R-G >= 80 at R >= 90) is the
    # dyed texture (grayscale, up to white) times red dye's (176,46,38): the
    # plain belt's browns top out near R-G 42 and the GUI is neutral gray, so
    # an untinted or undyed draw counts ~0 and the assertion below fails.
    python3 - "$1" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
px = im.load()
w, h = im.size
x0, x1 = int(w * 0.26), int(w * 0.75)
y0, y1 = int(h * 0.47), int(h * 0.92)
n = 0
for y in range(y0, y1):
    for x in range(x0, x1):
        r, g, b = px[x, y]
        if r >= 90 and r - g >= 80 and r - b >= 60:
            n += 1
print(n)
PY
}
RED_DYED=$(red_px "$DYED_DIR/dyed-belt.png")
RED_PLAIN=$(red_px "$DYED_DIR/plain-belt.png")
echo "  strongly-red pixels in the inventory region: dyed frame=$RED_DYED plain frame=$RED_PLAIN"
[ "$RED_DYED" -gt "$RED_PLAIN" ] \
    || fail "the dyed belt hover frame has no more strongly-red pixels ($RED_DYED) than the plain belt's ($RED_PLAIN) — the tinted model was not drawn"
# SELFTEST=1 no longer inverts here: the inversion moved to the server
# config leg below (after every prior leg, this one included, green).
echo "dyed PASS: belt + stone crafted nothing, belt + one red dye crafted one toolbelt:belt with parsed dyed_color exactly 0xB02E26 and both ingredients consumed, and the dyed belt's hover frame drew the tinted model (strongly-red pixels $RED_DYED vs the plain belt's $RED_PLAIN; the read-opened PNGs must show the red belt icon agreeing with the parsed component)"

say "server config: written defaults refuse stone, rewritten settings across a relaunch admit only the whitelist"
CFG_FILE=""
for f in $(find "$SCRATCH" -name 'toolbelt-server.toml'); do CFG_FILE=$f; done
[ -n "$CFG_FILE" ] || fail "no toolbelt-server.toml was written under $SCRATCH (config registration missing)"
echo "  config file: $CFG_FILE"
grep -E '^(whitelist|blacklist|allowAllNonStackableItems|anvilUpgrading) =' "$CFG_FILE" || true
grep -qx 'whitelist = \[\]' "$CFG_FILE" || fail "the written default whitelist is not empty: $CFG_FILE"
grep -qx 'blacklist = \[\]' "$CFG_FILE" || fail "the written default blacklist is not empty: $CFG_FILE"
grep -qx 'allowAllNonStackableItems = true' "$CFG_FILE" || fail "the written default allowAllNonStackableItems is not true: $CFG_FILE"
grep -qx 'anvilUpgrading = auto' "$CFG_FILE" || fail "the written default anvilUpgrading is not auto: $CFG_FILE"
# Default config refuses stone byte-identical (fresh belt, exact readout).
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:stone 64 >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before the default-config stone put: $before"
[ "$before" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] \
    || fail "the belt before the default-config stone put is not exactly empty: $before"
ctl chat "/toolbelt put minecraft:stone 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout after the default-config stone put: $line"
[ "$line" = "$before" ] || fail "the default config admitted stone: '$before' -> '$line'"
[ "$(count_item minecraft:stone)" = 64 ] || fail "the default-config stone put moved stone out of the inventory"
# Rewrite the settings and relaunch the same world on the same game dir.
ctl quit >/dev/null 2>&1 || true
sleep 2
sed -i 's/^whitelist = .*/whitelist = ["minecraft:stone"]/' "$CFG_FILE"
sed -i 's/^blacklist = .*/blacklist = ["minecraft:iron_pickaxe"]/' "$CFG_FILE"
sed -i 's/^allowAllNonStackableItems = .*/allowAllNonStackableItems = false/' "$CFG_FILE"
sed -i 's/^anvilUpgrading = .*/anvilUpgrading = off/' "$CFG_FILE"
echo "  rewritten settings:"
grep -E '^(whitelist|blacklist|allowAllNonStackableItems|anvilUpgrading) =' "$CFG_FILE" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:stone 64 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl wait 5
select_belt
before=$(info)
echo "readout before the configured stone put: $before"
[ "$before" = "toolbelt:belt size=2 slots=0/2 contents=[]" ] \
    || fail "the belt before the configured stone put is not exactly empty: $before"
ctl chat "/toolbelt put minecraft:stone 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout after the configured stone put: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:stone(1)]" ] \
    || fail "the whitelisted stone did not enter the belt exactly: $line"
[ "$(count_item minecraft:stone)" = 63 ] \
    || fail "the configured stone put did not drop the stone count 64->63 (count=$(count_item minecraft:stone))"
# SELFTEST=1 no longer inverts here: the inversion moved to the client
# display leg below (after every prior leg, this one included, green).
# allowAllNonStackableItems=false refuses an unlisted non-stackable...
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
line2=$(info)
echo "readout after the flag-off axe put: $line2"
[ "$line2" = "$line" ] || fail "allowAllNonStackableItems=false admitted the unlisted axe: '$line' -> '$line2'"
[ "$(count_item minecraft:iron_axe)" = 1 ] || fail "the flag-off axe put moved the axe out of the inventory"
# ...and the blacklisted pickaxe is refused too.
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
line2=$(info)
echo "readout after the blacklisted pickaxe put: $line2"
[ "$line2" = "$line" ] || fail "the blacklisted pickaxe entered the belt: '$line' -> '$line2'"
[ "$(count_item minecraft:iron_pickaxe)" = 1 ] || fail "the blacklisted pickaxe put moved the pickaxe out of the inventory"
# anvilUpgrading=off: a belt and a pouch in a real anvil produce no result.
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl command "item replace entity @s hotbar.1 with toolbelt:pouch 1" >/dev/null
ctl command "execute in minecraft:the_end run fill 15 48 16 17 49 17 minecraft:air" >/dev/null
ctl command "execute in minecraft:the_end run setblock 15 47 16 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run setblock 16 47 16 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run setblock 16 48 16 minecraft:anvil" >/dev/null
ctl wait 3
# Teleport until the player is actually beside the anvil (position-verified;
# under load a teleport can take many ticks to land).
LANDED=0
for tp_try in 1 2 3 4 5 6; do
    ctl command "execute in minecraft:the_end run tp @s 15.5 48 16.5" >/dev/null
    ctl wait 12 >/dev/null
    POS_OK=$(ctl state | jq -r '[(.player.position[0] - 15.5 | fabs) < 0.6, (.player.position[2] - 16.5 | fabs) < 0.6, (.player.position[1] - 48 | fabs) < 1.6] | all')
    echo "  tp try $tp_try beside anvil: $POS_OK"
    if [ "$POS_OK" = "true" ]; then
        LANDED=1
        break
    fi
done
[ "$LANDED" = 1 ] || fail "the player never landed beside the anvil for the off control"
ctl select 5 >/dev/null
ctl wait 2
# Face-arg interact clicks the west face directly (no crosshair needed,
# probe-proven); the aim loop below is only the fallback.
station_now=""
for face_try in 1 2 3; do
    ctl interact 16 48 16 west >/dev/null || true
    for poll_try in 1 2 3 4 5; do
        ctl wait 10 >/dev/null
        station_now=$(ctl menu | jq -r '.station // ""')
        [ "$station_now" = "Anvil" ] && break
    done
    [ "$station_now" = "Anvil" ] && break
done
if [ "$station_now" != "Anvil" ]; then
    # Aim until the crosshair actually rests on the anvil (turns can still
    # be in flight under load); the station assertion below is unchanged.
    AIMED_OK=0
    for aim_try in 1 2 3 4 5 6 7 8; do
        ctl look-at-block 16 48 16 west >/dev/null || true
        ctl look -90 49.55 >/dev/null || true
        ctl wait 10 >/dev/null
        AIM_POS=$(ctl looking-at | jq -c '.block.pos // empty')
        echo "  anvil aim try $aim_try: looking-at pos $AIM_POS"
        if [ "$AIM_POS" = "[16,48,16]" ]; then
            AIMED_OK=1
            break
        fi
    done
    [ "$AIMED_OK" = 1 ] || fail "the anvil aim never settled for the off control (last looking-at pos: $AIM_POS)"
    ctl interact 16 48 16 west >/dev/null || {
        ctl look-at-block 16 48 16 west >/dev/null || true
        ctl wait 8 >/dev/null
        ctl interact 16 48 16 west >/dev/null || fail "the anvil interact was refused for the off control"
    }
    ctl wait 6
    station_now=$(ctl menu | jq -r '.station // ""')
fi
echo "  anvil station with anvilUpgrading=off: $station_now"
[ "$station_now" = "Anvil" ] || fail "the anvil did not open as an Anvil station for the off control (station=$station_now)"
belt_slot_id=$(ctl menu | jq -r '[.slots[]? | select(.stack.item == "toolbelt:belt" and .slot < 36) | .slot][0] // empty')
pouch_slot_id=$(ctl menu | jq -r '[.slots[]? | select(.stack.item == "toolbelt:pouch" and .slot < 36) | .slot][0] // empty')
echo "  anvil input slots (parsed): belt=$belt_slot_id pouch=$pouch_slot_id"
[ -n "$belt_slot_id" ] && [ -n "$pouch_slot_id" ] || fail "could not parse the belt+pouch slots for the anvil-off control"
ctl click-slot "$belt_slot_id" shift >/dev/null
ctl wait 4
ctl click-slot "$pouch_slot_id" shift >/dev/null
ctl wait 4
anvil_result=$(ctl menu | jq -r '.info.result // empty')
echo "  anvil result with anvilUpgrading=off: '${anvil_result:-none}'"
[ -z "$anvil_result" ] || fail "anvilUpgrading=off still produced an anvil result: $anvil_result"
ctl close >/dev/null 2>&1 || true
echo "config PASS: defaults refused stone byte-identical; whitelist=[stone] admitted exactly one stone (count 64->63) with allowAllNonStackableItems=false, the unlisted axe and blacklisted pickaxe stayed refused, and anvilUpgrading=off gave no anvil result"

say "client display config: displayEmptySlots=true across a relaunch shows every slot and hides insert"
CLIENT_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-client.toml'); do CLIENT_CFG=$f; done
[ -n "$CLIENT_CFG" ] || fail "no toolbelt-client.toml was written under $SCRATCH (client config registration missing)"
echo "  client config file: $CLIENT_CFG"
grep -E '^displayEmptySlots =' "$CLIENT_CFG" || true
grep -qx 'displayEmptySlots = false' "$CLIENT_CFG" || fail "the written default displayEmptySlots is not false: $CLIENT_CFG"
ctl quit >/dev/null 2>&1 || true
sleep 2
# The server-config leg left its rewritten settings in this scratch home;
# reset them so the belt seed below inserts under the defaults.
SERVER_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-server.toml'); do SERVER_CFG=$f; done
[ -n "$SERVER_CFG" ] || fail "no toolbelt-server.toml found to reset for the display leg"
sed -i 's/^whitelist = .*/whitelist = []/' "$SERVER_CFG"
sed -i 's/^blacklist = .*/blacklist = []/' "$SERVER_CFG"
sed -i 's/^allowAllNonStackableItems = .*/allowAllNonStackableItems = true/' "$SERVER_CFG"
sed -i 's/^anvilUpgrading = .*/anvilUpgrading = auto/' "$SERVER_CFG"
sed -i 's/^displayEmptySlots = .*/displayEmptySlots = true/' "$CLIENT_CFG"
grep -E '^displayEmptySlots =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s hotbar.0 with $BELT 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
line=$(info)
echo "readout before the displayEmptySlots wheel: $line"
[ "$line" = "toolbelt:belt size=2 slots=1/2 contents=[0:minecraft:iron_pickaxe(1)]" ] \
    || fail "the belt before the displayEmptySlots wheel is not exactly pickaxe slot 0: $line"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the displayEmptySlots wheel: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the displayEmptySlots wheel: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (displayEmptySlots) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (displayEmptySlots=true): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the displayEmptySlots leg (screen=$screen_now)"
WHEEL_LABELS=""
for attempt in 1 2 3 4 5 6; do
    ui_r3=$(ctl ui)
    WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_r3")
    if [ -n "$WHEEL_LABELS" ]; then
        break
    fi
    echo "  wheel label parse attempt $attempt (displayEmptySlots) has no widgets yet; waiting"
    ctl wait 10 >/dev/null
done
echo "  wheel widget labels (parsed, displayEmptySlots=true): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,1" ] \
    || fail "displayEmptySlots=true does not show exactly slots 0 and 1 with no insert (labels: $WHEEL_LABELS)"
ctl screenshot "$RADIAL_DIR/radial-displayempty.png" >/dev/null 2>&1 || fail "the displayEmptySlots wheel screenshot did not run"
echo "  radial displayEmptySlots screenshot: $RADIAL_DIR/radial-displayempty.png (expect tile 0 with the pickaxe icon, tile 1 empty with no icon, Tool Belt hub, NO '+' tile)"
ctl key esc tap >/dev/null || fail "ctl key esc tap (displayEmptySlots) was refused"
ctl wait 6 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 4 >/dev/null
# SELFTEST=1 no longer inverts here: the inversion moved to the
# releaseToSwap leg below (after every prior leg, this one included, green).
echo "display PASS: displayEmptySlots=true shows every slot (labels 0,1) and hides insert, where the false default showed occupied slots plus insert"

say "releaseToSwap: letting go of the open key trades the hovered sector"
CLIENT_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-client.toml'); do CLIENT_CFG=$f; done
[ -n "$CLIENT_CFG" ] || fail "no toolbelt-client.toml found for the releaseToSwap leg"
grep -E '^releaseToSwap =' "$CLIENT_CFG" || true
grep -qx 'releaseToSwap = false' "$CLIENT_CFG" || fail "the written default releaseToSwap is not false: $CLIENT_CFG"
ctl quit >/dev/null 2>&1 || true
sleep 2
sed -i 's/^displayEmptySlots = .*/displayEmptySlots = false/' "$CLIENT_CFG"
sed -i 's/^releaseToSwap = .*/releaseToSwap = true/' "$CLIENT_CFG"
grep -E '^(displayEmptySlots|releaseToSwap) =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
# Seed a nine-slot belt holding exactly pickaxe slot 0 + shovel slot 2
# (given with its size component; the anvil chain is proven in its own leg).
ctl command "clear @s" >/dev/null
ctl command "give @s toolbelt:belt[toolbelt:belt_size=9] 1" >/dev/null
ctl give minecraft:iron_pickaxe 1 >/dev/null
ctl give minecraft:iron_axe 1 >/dev/null
ctl give minecraft:iron_shovel 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_pickaxe 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt put minecraft:iron_shovel 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt take 1" >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before the release gestures: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the belt before the release gestures is not exactly pickaxe slot 0 + shovel slot 2: $before"
wheel_anchor() { # label -> "X Y" GUI px of that anchor, or empty
    jq -r --arg lab "$1" '[.widgets[]? | select(.label == $lab) | (.bounds | if type == "array" then "\((.[0] + .[2] / 2) | floor) \(((.[1] + .[3] / 2) | floor))" else "\((.x + .w / 2) | floor) \(((.y + .h / 2) | floor))" end)][0] // empty' <<<"$2"
}
open_wheel_hover() { # -> parsed ui in $ui_rel, labels asserted by caller next
    ctl key r down >/dev/null || fail "ctl key r down (release leg) was refused"
    ctl wait 15 >/dev/null
    screen_now=$(ctl state | jq -r '.screen // ""')
    echo "screen with the wheel open (release leg): $screen_now"
    [ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the release leg (screen=$screen_now)"
    ui_rel=$(ctl ui)
    echo "  radial widgets (parsed, release): $(jq -c '[.widgets[]? | {id, label, bounds}]' <<<"$ui_rel")"
}
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the release gesture: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the release gesture: $held_now"
open_wheel_hover
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, release open): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the release-leg wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=""
for attempt in 1 2 3 4 5 6; do
    ui_rel=$(ctl ui)
    PT2=$(wheel_anchor "2" "$ui_rel")
    if [ -n "$PT2" ]; then
        break
    fi
    echo "  slot-2 anchor parse attempt $attempt has no anchor yet; waiting"
    ctl wait 10 >/dev/null
done
echo "  slot-2 anchor centre (parsed ui bounds): $PT2"
[ -n "$PT2" ] || fail "no parsed slot-2 anchor for the release hover: $ui_rel"
ctl scroll-at $PT2 0 >/dev/null
ctl wait 10 >/dev/null
ctl screenshot "$RADIAL_DIR/radial-release-hover.png" >/dev/null 2>&1 || fail "the release hover screenshot did not run"
echo "  radial release-hover screenshot: $RADIAL_DIR/radial-release-hover.png (expect the slot-2 tile highlighted as hovered, shovel icon, Tool Belt hub)"
ctl key r up >/dev/null 2>&1 || true
ctl wait 8 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after letting go (releaseToSwap): $screen_now"
[ "$screen_now" = "playing" ] || fail "the wheel stayed open after the release trade (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the release trade: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] \
    || fail "letting go over slot 2 did not trade the held axe for slot 2's shovel: $held_now"
select_belt
line=$(info)
echo "readout after the release trade: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the release trade did not put exactly the axe in slot 2 with slot 0 kept: $line"
# SELFTEST=1 no longer inverts here: the inversion moved to the
# allowClickOutsideBounds leg below (after every prior leg, this included).
say "release control: letting go over the hub trades nothing"
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
open_wheel_hover
HUB_PT=$(jq -r '[.widgets[]?.bounds | if type == "array" then . else [.x, .y, .w, .h] end] | "\((((map(.[0]) | min) + (map(.[0] + .[2]) | max)) / 2 | floor)) \((((map(.[1]) | min) + (map(.[1] + .[3]) | max)) / 2 | floor))"' <<<"$ui_rel")
echo "  hub centre (parsed from anchor bounds): $HUB_PT"
[ -n "$HUB_PT" ] || fail "could not parse the hub centre for the release control"
ctl scroll-at $HUB_PT 0 >/dev/null
ctl wait 10 >/dev/null
ctl screenshot "$RADIAL_DIR/radial-release-hub.png" >/dev/null 2>&1 || fail "the release hub screenshot did not run"
echo "  radial release-hub screenshot: $RADIAL_DIR/radial-release-hub.png (expect no tile highlighted, pointer over the hub)"
ctl key r up >/dev/null 2>&1 || true
ctl wait 8 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the hub release: $screen_now"
[ "$screen_now" = "playing" ] || fail "the wheel stayed open after the hub release (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the hub release: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the hub release changed the held stack: $held_now"
select_belt
line=$(info)
echo "readout after the hub release: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the hub release changed the belt: $line"
say "release control: letting go over slot 2 with an empty hand extracts it"
ctl command "item replace entity @s hotbar.8 with minecraft:air 1" >/dev/null
ctl select 9 >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the empty-hand release: '${held_now:-none}'"
[ -z "$held_now" ] || fail "the hand is not empty before the empty-hand release: $held_now"
open_wheel_hover
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, empty-hand release open): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2" ] \
    || fail "the empty-hand release wheel does not show exactly slots 0 and 2 (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
[ -n "$PT2" ] || fail "no parsed slot-2 anchor for the empty-hand release: $ui_rel"
ctl scroll-at $PT2 0 >/dev/null
ctl wait 10 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 8 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the empty-hand release: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] \
    || fail "letting go over slot 2 with an empty hand did not extract the axe: $held_now"
select_belt
line=$(info)
echo "readout after the empty-hand release: $line"
[ "$line" = "toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]" ] \
    || fail "the empty-hand release did not leave exactly the pickaxe in slot 0: $line"
echo "release PASS: releaseToSwap trades the hovered slot 2 on let-go (held and readout exact), the hub release is inert, and an empty-hand release extracts slot 2"

say "allowClickOutsideBounds: an outside press cancels by default and trades with the key on"
# Current launch state (release leg end): size-9 belt [0:pickaxe], axe in
# inventory. Rebuild [0:pickaxe, 2:axe] with the shovel in hand.
select_belt
before=$(info)
echo "readout before the outside setup puts: $before"
[ "$before" = "toolbelt:belt size=9 slots=1/9 contents=[0:minecraft:iron_pickaxe(1)]" ] \
    || fail "the belt before the outside setup is not exactly pickaxe slot 0: $before"
ctl give minecraft:iron_shovel 1 >/dev/null
ctl wait 4
select_belt
ctl chat "/toolbelt put minecraft:iron_shovel 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt put minecraft:iron_axe 1" >/dev/null
ctl wait 4
ctl chat "/toolbelt take 1" >/dev/null
ctl wait 4
select_belt
before=$(info)
echo "readout before the outside presses: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the belt before the outside presses is not exactly pickaxe slot 0 + axe slot 2: $before"
outside_point() { # hub-pt anchor-pt -> "X Y" at distance 80 from hub along the anchor ray
    local hx hy px py
    read hx hy <<<"$1"
    read px py <<<"$2"
    awk -v hx="$hx" -v hy="$hy" -v px="$px" -v py="$py" 'BEGIN { printf "%d %d", hx + (px-hx)*80/45, hy + (py-hy)*80/45 }'
}
hub_centre() { # ui-json -> "X Y" midpoint of the anchor bounds
    jq -r '[.widgets[]?.bounds | if type == "array" then . else [.x, .y, .w, .h] end] | "\((((map(.[0]) | min) + (map(.[0] + .[2]) | max)) / 2 | floor)) \((((map(.[1]) | min) + (map(.[1] + .[3]) | max)) / 2 | floor))"' <<<"$1"
}
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the default outside press: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the shovel is not held before the default outside press: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (outside default) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (outside default): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the outside default (screen=$screen_now)"
ui_rel=$(ctl ui)
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, outside default): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the outside-default wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
HUB_PT=$(hub_centre "$ui_rel")
echo "  hub centre (parsed): $HUB_PT; slot-2 anchor (parsed): $PT2"
[ -n "$PT2" ] && [ -n "$HUB_PT" ] || fail "could not parse hub/anchor for the outside default press"
OP_PT=$(outside_point "$HUB_PT" "$PT2")
echo "  outside press point (parsed geometry, distance 80 on slot 2's ray): $OP_PT"
ctl scroll-at $OP_PT 0 >/dev/null
ctl wait 10 >/dev/null
ctl screenshot "$RADIAL_DIR/radial-outside-default.png" >/dev/null 2>&1 || fail "the outside-default screenshot did not run"
echo "  radial outside-default screenshot: $RADIAL_DIR/radial-outside-default.png (expect NO tile highlighted: outside selection is off)"
ctl click-at $OP_PT >/dev/null || fail "the default outside press failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the default outside press: $screen_now"
[ "$screen_now" = "playing" ] || fail "the default outside press did not cancel the wheel (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the default outside press: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the default outside press changed the held stack: $held_now"
select_belt
line=$(info)
echo "readout after the default outside press: $line"
[ "$line" = "$before" ] || fail "the default outside press changed the belt: '$before' -> '$line'"
# Rewrite the client setting and relaunch the same world.
ctl quit >/dev/null 2>&1 || true
sleep 2
CLIENT_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-client.toml'); do CLIENT_CFG=$f; done
[ -n "$CLIENT_CFG" ] || fail "no toolbelt-client.toml found for the outside leg"
if grep -q '^allowClickOutsideBounds =' "$CLIENT_CFG"; then
    sed -i 's/^allowClickOutsideBounds = .*/allowClickOutsideBounds = true/' "$CLIENT_CFG"
else
    echo 'allowClickOutsideBounds = true' >> "$CLIENT_CFG"
fi
sed -i 's/^releaseToSwap = .*/releaseToSwap = false/' "$CLIENT_CFG"
grep -E '^(displayEmptySlots|releaseToSwap|allowClickOutsideBounds) =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
select_belt
before=$(info)
echo "readout before the outside-bounds press: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the belt after relaunch is not exactly pickaxe slot 0 + axe slot 2: $before"
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the outside-bounds press: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the shovel is not held before the outside-bounds press: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (outside bounds) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (outside bounds): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the outside-bounds leg (screen=$screen_now)"
ui_rel=$(ctl ui)
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, outside bounds open): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the outside-bounds wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
HUB_PT=$(hub_centre "$ui_rel")
echo "  hub centre (parsed): $HUB_PT; slot-2 anchor (parsed): $PT2"
[ -n "$PT2" ] && [ -n "$HUB_PT" ] || fail "could not parse hub/anchor for the outside-bounds press"
OP_PT=$(outside_point "$HUB_PT" "$PT2")
echo "  outside press point (parsed geometry, distance 80 on slot 2's ray): $OP_PT"
ctl scroll-at $OP_PT 0 >/dev/null
ctl wait 10 >/dev/null
ctl screenshot "$RADIAL_DIR/radial-outside-hover.png" >/dev/null 2>&1 || fail "the outside-bounds hover screenshot did not run"
echo "  radial outside-bounds hover screenshot: $RADIAL_DIR/radial-outside-hover.png (expect the slot-2 tile highlighted from outside the ring)"
ctl click-at $OP_PT >/dev/null || fail "the outside-bounds press failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the outside-bounds press: $screen_now"
[ "$screen_now" = "playing" ] || fail "the wheel stayed open after the outside-bounds trade (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the outside-bounds press: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] \
    || fail "the outside press did not trade the held shovel for slot 2's axe: $held_now"
select_belt
line=$(info)
echo "readout after the outside-bounds press: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the outside press did not put exactly the shovel in slot 2 with slot 0 kept: $line"
# SELFTEST=1 no longer inverts here: the inversion moved to the
# clipMouseToCircle leg below (after every prior leg, this one included).
say "outside control: a hub-centre press is inert even with the key on"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
ctl key r down >/dev/null || fail "ctl key r down (hub control) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (hub control): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the hub control (screen=$screen_now)"
ui_rel=$(ctl ui)
HUB_PT=$(hub_centre "$ui_rel")
echo "  hub centre (parsed): $HUB_PT"
ctl click-at $HUB_PT >/dev/null || fail "the hub-centre press failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the hub-centre press: $screen_now"
[ "$screen_now" = "playing" ] || fail "the wheel stayed open after the hub-centre press (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the hub-centre press: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the hub-centre press changed the held stack: $held_now"
select_belt
line=$(info)
echo "readout after the hub-centre press: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the hub-centre press changed the belt: $line"
echo "outside PASS: the default outside press cancels byte-identical, allowClickOutsideBounds=true trades slot 2 from outside the ring, and the hub centre stays inert"

say "clipMouseToCircle: a beyond-radius point selects its sector with the key on"
ctl quit >/dev/null 2>&1 || true
sleep 2
CLIENT_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-client.toml'); do CLIENT_CFG=$f; done
[ -n "$CLIENT_CFG" ] || fail "no toolbelt-client.toml found for the clip leg"
if grep -q '^clipMouseToCircle =' "$CLIENT_CFG"; then
    sed -i 's/^clipMouseToCircle = .*/clipMouseToCircle = true/' "$CLIENT_CFG"
else
    echo 'clipMouseToCircle = true' >> "$CLIENT_CFG"
fi
sed -i 's/^allowClickOutsideBounds = .*/allowClickOutsideBounds = false/' "$CLIENT_CFG"
grep -E '^(displayEmptySlots|releaseToSwap|allowClickOutsideBounds|clipMouseToCircle) =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
select_belt
before=$(info)
echo "readout before the clip press: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the belt after relaunch is not exactly pickaxe slot 0 + shovel slot 2: $before"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the clip press: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the clip press: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (clip leg) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (clip leg): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the clip leg (screen=$screen_now)"
ui_rel=$(ctl ui)
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, clip open): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the clip-leg wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
HUB_PT=$(hub_centre "$ui_rel")
echo "  hub centre (parsed): $HUB_PT; slot-2 anchor (parsed): $PT2"
[ -n "$PT2" ] && [ -n "$HUB_PT" ] || fail "could not parse hub/anchor for the clip press"
OP_PT=$(outside_point "$HUB_PT" "$PT2")
echo "  beyond-radius point (parsed geometry, distance 80 on slot 2's ray): $OP_PT"
ctl scroll-at $OP_PT 0 >/dev/null
ctl wait 10 >/dev/null
ctl screenshot "$RADIAL_DIR/radial-clip-hover.png" >/dev/null 2>&1 || fail "the clip hover screenshot did not run"
echo "  radial clip hover screenshot: $RADIAL_DIR/radial-clip-hover.png (expect the slot-2 tile highlighted from beyond the outer radius)"
ctl click-at $OP_PT >/dev/null || fail "the clip beyond-radius press failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen after the clip press: $screen_now"
[ "$screen_now" = "playing" ] || fail "the wheel stayed open after the clip press (screen=$screen_now)"
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the clip press: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] \
    || fail "the beyond-radius press with clipMouseToCircle did not trade the held axe for slot 2's shovel: $held_now"
select_belt
line=$(info)
echo "readout after the clip press: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the clip press did not put exactly the axe in slot 2 with slot 0 kept: $line"
# SELFTEST=1 no longer inverts here: the inversion moved to the
# minecraftHasNoCircles leg below (after every prior leg, this one included).
echo "clip PASS: clipMouseToCircle selects and trades slot 2 from beyond the outer radius (held and readout exact), where the off default left the same point unselected"

say "minecraftHasNoCircles: false draws wedge sectors, true restores today's tiles"
set_client_key() { # key value - rewrite or append in the client toml
    if grep -q "^$1 =" "$CLIENT_CFG"; then
        sed -i "s/^$1 = .*/$1 = $2/" "$CLIENT_CFG"
    else
        echo "$1 = $2" >> "$CLIENT_CFG"
    fi
}
ctl quit >/dev/null 2>&1 || true
sleep 2
CLIENT_CFG=""
for f in $(find "$SCRATCH" -name 'toolbelt-client.toml'); do CLIENT_CFG=$f; done
[ -n "$CLIENT_CFG" ] || fail "no toolbelt-client.toml found for the nocircles leg"
set_client_key clipMouseToCircle false
set_client_key minecraftHasNoCircles false
grep -E '^(displayEmptySlots|releaseToSwap|allowClickOutsideBounds|clipMouseToCircle|minecraftHasNoCircles) =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
select_belt
before=$(info)
echo "readout before the wedge pick: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the belt after relaunch is not exactly pickaxe slot 0 + axe slot 2: $before"
ctl select minecraft:iron_shovel >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the wedge pick: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] || fail "the shovel is not held before the wedge pick: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (wedge leg) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (wedges): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the wedge leg (screen=$screen_now)"
ui_rel=$(ctl ui)
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, wedges): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the wedge wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
HUB_PT=$(hub_centre "$ui_rel")
echo "  hub centre (parsed): $HUB_PT; slot-2 anchor (parsed): $PT2"
[ -n "$PT2" ] && [ -n "$HUB_PT" ] || fail "could not parse hub/anchor for the wedge pick"
ctl screenshot "$RADIAL_DIR/radial-wedge.png" >/dev/null 2>&1 || fail "the wedge wheel screenshot did not run"
echo "  radial wedge screenshot: $RADIAL_DIR/radial-wedge.png (expect pie-arc wedge sectors at the parsed anchor angles, slot 0 pickaxe icon, slot 2 axe icon, '+' wedge, Tool Belt hub)"
ctl click-at $PT2 >/dev/null || fail "the wedge slot-2 pick click failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the wedge pick: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] \
    || fail "the wedge pick did not trade the held shovel for slot 2's axe: $held_now"
select_belt
line=$(info)
echo "readout after the wedge pick: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the wedge pick did not put exactly the shovel in slot 2 with slot 0 kept: $line"
if [ "$SELFTEST" = 1 ]; then
    [ "$held_now" = "minecraft:iron_shovel" ] \
        || fail "SELFTEST (selftest, must fail): the wedge pick traded slot 2 (observed held: '$held_now'), the nocircles check is alive"
fi
say "minecraftHasNoCircles=true restores today's filled tiles"
ctl quit >/dev/null 2>&1 || true
sleep 2
set_client_key minecraftHasNoCircles true
grep -E '^minecraftHasNoCircles =' "$CLIENT_CFG" || true
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
select_belt
before=$(info)
echo "readout before the tiles pick: $before"
[ "$before" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_shovel(1)]" ] \
    || fail "the belt after the tiles relaunch is not exactly pickaxe slot 0 + shovel slot 2: $before"
ctl select minecraft:iron_axe >/dev/null
ctl wait 3
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held before the tiles pick: $held_now"
[ "$held_now" = "minecraft:iron_axe" ] || fail "the axe is not held before the tiles pick: $held_now"
ctl key r down >/dev/null || fail "ctl key r down (tiles leg) was refused"
ctl wait 15 >/dev/null
screen_now=$(ctl state | jq -r '.screen // ""')
echo "screen with the wheel open (tiles): $screen_now"
[ "$screen_now" = "mod" ] || fail "the radial wheel did not open for the tiles leg (screen=$screen_now)"
ui_rel=$(ctl ui)
WHEEL_LABELS=$(jq -r '[.widgets[]? | .label // empty] | join(",")' <<<"$ui_rel")
echo "  wheel widget labels (parsed, tiles): $WHEEL_LABELS"
[ "$WHEEL_LABELS" = "0,2,+" ] || fail "the tiles wheel does not show exactly slots 0, 2 and insert (labels: $WHEEL_LABELS)"
PT2=$(wheel_anchor "2" "$ui_rel")
echo "  slot-2 anchor (parsed): $PT2"
[ -n "$PT2" ] || fail "no parsed slot-2 anchor for the tiles pick: $ui_rel"
ctl screenshot "$RADIAL_DIR/radial-tiles.png" >/dev/null 2>&1 || fail "the tiles wheel screenshot did not run"
echo "  radial tiles screenshot: $RADIAL_DIR/radial-tiles.png (expect today's filled square tiles, slot 0 pickaxe, slot 2 shovel, '+' tile)"
ctl click-at $PT2 >/dev/null || fail "the tiles slot-2 pick click failed"
ctl wait 8 >/dev/null
ctl key r up >/dev/null 2>&1 || true
ctl wait 5 >/dev/null
held_now=$(ctl inventory | jq -r '.held.item // empty')
echo "held after the tiles pick: $held_now"
[ "$held_now" = "minecraft:iron_shovel" ] \
    || fail "the tiles pick did not trade the held axe for slot 2's shovel: $held_now"
select_belt
line=$(info)
echo "readout after the tiles pick: $line"
[ "$line" = "toolbelt:belt size=9 slots=2/9 contents=[0:minecraft:iron_pickaxe(1),2:minecraft:iron_axe(1)]" ] \
    || fail "the tiles pick did not put exactly the axe in slot 2 with slot 0 kept: $line"
echo "nocircles PASS: minecraftHasNoCircles=false draws wedge sectors and picks slot 2 exactly; true restores today's tiles and trades the same way"

say "creative tab: the belt joins its tab through the edit lane, and the probe's ordered edits land exactly"
# horizon-ctl has no direct creative-catalog command: the port's
# /toolbelt creativetabs reads creative_tabs(), built_creative_tabs(),
# tabs_showing(belt) and the search tab back and prints CT lines.
creative_tab_readback() {
    ctl chat "/toolbelt creativetabs" >/dev/null
    ctl wait 4 >/dev/null
    ctl messages 24 | jq -r '.chat[]' | grep '^CT ' || true
}
ct_line() { printf '%s\n' "$CT_OUT" | grep -m1 "^CT $1" || true; }
ct_value() { ct_line "$1" | sed "s/^CT $1//"; }
ct_entry() { printf '%s' "$1" | tr ',' '\n' | tail -n "$2" | head -n 1; }
ct_index() { printf '%s' "${1%%:*}"; }
ct_code() { printf '%s' "${1#*:}"; }
assert_search() {
    local search_line search_belt search_pouch
    search_line=$(ct_line "search ")
    echo "  search: $search_line"
    search_belt=$(printf '%s' "$search_line" | sed -n 's/.* belt=\([0-9]*\).*/\1/p')
    search_pouch=$(printf '%s' "$search_line" | sed -n 's/.* pouch=\([0-9]*\).*/\1/p')
    [ "${search_belt:-0}" -ge 1 ] || fail "the search list does not include the belt: $search_line"
    [ "${search_pouch:-0}" -ge 1 ] || fail "the search list does not include the pouch: $search_line"
}
CT_OUT=$(creative_tab_readback)
echo "$CT_OUT"
tabs_line=$(ct_line "tabs=")
echo "$tabs_line" | grep -q ' built=yes' || fail "the built creative catalog is not available: '$tabs_line'"
default_belt=$(ct_value "default-belt=")
built_belt=$(ct_value "built-belt=")
echo "  belt tabs: default '$default_belt' built '$built_belt'"
# The vanilla search tab is registry-wide, so the belt is in it by default:
# the category tab is the membership the hook owns.
printf '%s' "$default_belt" | grep -q 'minecraft:tools_and_utilities' \
    && fail "the belt is already in minecraft:tools_and_utilities by default (it must come from the hook): $default_belt"
for belt_tab_list in "$default_belt" "$built_belt"; do
    printf '%s' "$belt_tab_list" | tr ',' '\n' | grep -v -E '^(minecraft:search|minecraft:tools_and_utilities)$' | grep -q . \
        && fail "the belt shows in an unexpected tab: $belt_tab_list"
done
printf '%s' "$built_belt" | grep -q 'minecraft:tools_and_utilities' \
    || fail "the built catalog does not show the belt in minecraft:tools_and_utilities: $built_belt"
tail_default=$(ct_value "tail-default=")
tail_built=$(ct_value "tail-built=")
echo "  tools tab tail: default '$tail_default' built '$tail_built'"
printf '%s' "$tail_default" | grep -q 'toolbelt:belt' && fail "the default tools tab already holds the belt: $tail_default"
last_entry=$(ct_entry "$tail_built" 1)
prev_entry=$(ct_entry "$tail_built" 2)
[ "$(ct_code "$prev_entry")" = toolbelt:belt ] || fail "the built tools tab's second-to-last entry is not the belt: $tail_built"
[ "$(ct_code "$last_entry")" = toolbelt:pouch ] || fail "the built tools tab's last entry is not the pouch: $tail_built"
[ "$(ct_index "$last_entry")" = "$(( $(ct_index "$prev_entry") + 1 ))" ] || fail "the appended belt and pouch are not adjacent: $tail_built"
removed_line=$(ct_line "removed=")
echo "  removed probe: $removed_line"
printf '%s' "$removed_line" | grep -q ' default=1 built=1' || fail "the default shape removed a stack from its tab: $removed_line"
assert_search
if [ "$SELFTEST" = creativetab ]; then
    if printf '%s' "$built_belt" | grep -q 'minecraft:tools_and_utilities'; then
        fail "SELFTEST (selftest: must fail): the belt is shown in minecraft:tools_and_utilities (observed '$built_belt'), the creative-tab check is alive"
    fi
fi
echo "creative tab PASS: the default catalog holds no belt, the built catalog holds it in minecraft:tools_and_utilities (and the search list) appended after every default stack with the pouch adjacent, nothing removed, and the search list carries both items"

say "creative tab probe: lane edits (insert before/after, remove) across a relaunch"
CFG_FILE=""
for f in $(find "$SCRATCH" -name 'toolbelt-server.toml'); do CFG_FILE=$f; done
[ -n "$CFG_FILE" ] || fail "no toolbelt-server.toml found for the creative probe"
sed -i 's/^creativeTabProbe = .*/creativeTabProbe = lane/' "$CFG_FILE"
grep -E '^creativeTabProbe =' "$CFG_FILE" || true
ctl quit >/dev/null 2>&1 || true
sleep 2
rm -f "$SOCK"
"$CTL" --socket "$SOCK" launch \
    --game "$GAME" --world ToolBeltE2E --seed 20261109 --creative --offscreen --wait \
    --game-dir "$SCRATCH/game" --resources "$RES"
ctl wait-ready 180
ctl command "execute in minecraft:the_end run tp @s 0.5 64 0.5" >/dev/null
ctl wait 5
ctl command "execute in minecraft:the_end run fill -8 63 -8 8 63 8 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill -8 64 -8 8 72 8 minecraft:air" >/dev/null
ctl wait 3
CT_OUT=$(creative_tab_readback)
echo "$CT_OUT"
tabs_line=$(ct_line "tabs=")
echo "$tabs_line" | grep -q ' built=yes' || fail "the built creative catalog is not available after the probe relaunch: '$tabs_line'"
printf '%s' "$(ct_value "default-belt=")" | grep -q 'minecraft:tools_and_utilities' \
    && fail "the lane probe changed the default catalog: $(ct_value "default-belt=")"
tail_built=$(ct_value "tail-built=")
echo "  tools tab tail (lane): '$tail_built'"
lane_last=$(ct_entry "$tail_built" 1)
lane_mid=$(ct_entry "$tail_built" 2)
lane_first=$(ct_entry "$tail_built" 3)
[ "$(ct_code "$lane_first")" = toolbelt:pouch ] || fail "InsertBefore did not put the pouch before the belt: $tail_built"
[ "$(ct_code "$lane_mid")" = toolbelt:belt ] || fail "the belt is not the middle lane entry: $tail_built"
[ "$(ct_code "$lane_last")" = toolbelt:belt/9 ] || fail "InsertAfter did not put the nine-slot belt after the belt: $tail_built"
[ "$(ct_index "$lane_mid")" = "$(( $(ct_index "$lane_first") + 1 ))" ] || fail "the pouch is not directly before the belt: $tail_built"
[ "$(ct_index "$lane_last")" = "$(( $(ct_index "$lane_mid") + 1 ))" ] || fail "the nine-slot belt is not directly after the belt: $tail_built"
removed_line=$(ct_line "removed=")
echo "  removed probe: $removed_line"
printf '%s' "$removed_line" | grep -q ' default=1 built=0' || fail "Remove did not take the tab's first default stack: $removed_line"
assert_search
sed -i 's/^creativeTabProbe = .*/creativeTabProbe = default/' "$CFG_FILE"
grep -E '^creativeTabProbe =' "$CFG_FILE" || true
echo "creative tab probe PASS: with creativeTabProbe=lane the hook's InsertBefore (pouch), InsertAfter (nine-slot belt) and Remove (the tab's first default stack) each changed the parsed catalog exactly, and the search list still carries both items"



if [ -n "$CONTROL_GAME" ]; then
    say "control: the same world on a game without the package"
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -f "$SOCK"
    "$CTL" --socket "$SOCK" launch \
        --game "$CONTROL_GAME" --world ToolBeltNoMod --seed 20261109 --creative --offscreen --wait \
        --game-dir "$SCRATCH/game" --resources "$RES"
    ctl wait-ready 180
    ctl give "$BELT" 1 >/dev/null 2>&1 || true
    ctl wait 3
    [ "$(count_item "$BELT")" = 0 ] || fail "the control game knew the belt item"
    echo "  without the package: give $BELT added nothing"
    ctl chat "/toolbelt info" >/dev/null
    ctl wait 3
    if ctl messages 6 | jq -r '.chat[]' | grep -q "^toolbelt:belt "; then
        fail "the control game's /toolbelt answered"
    fi
    echo "  without the package: /toolbelt answered nothing"
fi

echo "PASS: the belt stores tools, refuses stackables, overflow and container-bearing shulker boxes and bundles, shows them in its menu, gives one back on a click, takes an off-hand tool on a right-click by both click paths (right_click_block insert without opening the chest, use_item in the air), opens and refreshes its menu from a block click, sneak-extracts exactly through both paths, trades the held stack with belt slot 0 on the swap key in both directions while a plain stack swaps nothing, opens its radial wheel on the swap key and picks belt slot 1 from the screen (held becomes the axe, the pickaxe lands in slot 1 with slot 0 kept) while a plain stack picked from the screen swaps nothing and Escape cancels, keeps a tool in the belt when the inventory cannot take it, its belt and pouch recipes craft in a table, a belt with one red dye crafts the exact dyed_color 0xB02E26 tinted model while belt + stone crafts nothing, a pouch takes it from two to nine anvil slots at the jar's level costs, and its tooltip draws the Upgrades line over the size-9 belt (strictly larger box than a plain diamond's, verbatim wording read from the screenshots), and its server config defaults refuse stone while a rewritten whitelist admits it exactly with the flag off, the blacklist refusing its pickaxe and anvilUpgrading=off giving no anvil result across a relaunch, and its wheel shows occupied slots only (insert hidden with an empty hand or a full belt) while displayEmptySlots=true shows every slot, and with releaseToSwap on letting go of the open key trades the hovered slot (inert over the hub, extracting with an empty hand), and a press outside the ring cancels by default but trades its sector with allowClickOutsideBounds on, and clipMouseToCircle selects and trades from beyond the ring likewise, and minecraftHasNoCircles=false draws wedge sectors that pick slot 2 exactly (true keeps today's tiles)"
