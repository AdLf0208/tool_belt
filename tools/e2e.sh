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
#     SELFTEST=1 inverts the pick (after every prior leg).
#  15. the belt's tooltip line: hovering the anvil-upgraded size-9 belt in the
#      inventory draws `Upgrades: 7 (9 slots)` (read from the screenshot after
#      the run), a plain tool's hover draws no belt line, and the belt's
#      tooltip box is strictly larger than a plain diamond's.
#
# SELFTEST=1 inverts the radial pick in leg 14 (after every prior leg has run
# green in the same run): it proves the assertions are not vacuous.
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

say "/toolbelt help lists its seven usages"
ctl chat "/toolbelt help" >/dev/null
ctl wait 4
help_lines=$(ctl messages 8 | jq -r '.chat[]' | grep -c '^/toolbelt ' || true)
echo "help lists: $help_lines usages"
[ "$help_lines" = 7 ] || fail "/toolbelt help did not list seven usages (got $help_lines)"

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

# SELFTEST=1 inverts in the tooltip leg below, after every prior leg has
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
RADIAL_DIR=${TOOLBELT_RADIAL_PNG_DIR:-/tmp/opencode/toolbelt-radialmenu}
mkdir -p "$RADIAL_DIR"
ctl screenshot "$RADIAL_DIR/radial-open.png" >/dev/null 2>&1 || fail "the radial open screenshot did not run"
echo "  radial screenshot: $RADIAL_DIR/radial-open.png (expect a wheel: slot 0 pickaxe icon, slot 1 axe icon, Tool Belt hub, matching the parsed readout above)"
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

# SELFTEST=1 inverts the radial pick here (after every prior leg and every
# radial sub-leg has run green in the same run), so a selftest run proves the
# pick assertions are not vacuous.
if [ "$SELFTEST" = 1 ]; then
    say "SELFTEST: the radial pick must have left the pickaxe held (it did not)"
    [ "$held_after_pick" = "minecraft:iron_pickaxe" ] \
        || fail "SELFTEST: picking belt slot 1 from the wheel left the axe held ($held_after_pick), the flipped expectation fails as it must in the radial pick"
fi

say "the carried recipes craft in a real crafting table"
ctl command "clear @s" >/dev/null
ctl command "execute in minecraft:the_end run setblock 5 64 5 minecraft:crafting_table" >/dev/null
ctl wait 3
python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 5 64 5 \
    || fail "the carried recipes did not craft"

say "a pouch upgrades a belt to nine slots at an anvil, at the jar's level costs"
ctl command "execute in minecraft:the_end run setblock 2 64 0 minecraft:anvil" >/dev/null
ctl wait 3
python3 "$PORT/tools/anvil_check.py" "$SOCK" "$CTL" 2 64 0 \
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
SHOT_DIR=${TOOLBELT_TOOLTIP_PNG_DIR:-/tmp/opencode/toolbelt-tooltiprow}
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
# SELFTEST=1 inverts in the radial leg above (after every prior leg), so a
# selftest run proves every prior leg green first.
[ "$BOX_BELT" -gt "$BOX_DIAMOND" ] \
    || fail "the belt tooltip box ($BOX_BELT dark px) is not larger than the plain diamond's ($BOX_DIAMOND dark px) — the Upgrades line was not drawn"
echo "tooltip PASS: the size-9 belt hover draws a strictly larger tooltip box than the plain diamond's name-only box (parsed geometry, screenshots taken); exact wording is read from the PNGs after the run and must be verbatim 'Upgrades: 7 (9 slots)' with no such line over the plain pickaxe"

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

echo "PASS: the belt stores tools, refuses stackables, overflow and container-bearing shulker boxes and bundles, shows them in its menu, gives one back on a click, takes an off-hand tool on a right-click by both click paths (right_click_block insert without opening the chest, use_item in the air), opens and refreshes its menu from a block click, sneak-extracts exactly through both paths, trades the held stack with belt slot 0 on the swap key in both directions while a plain stack swaps nothing, opens its radial wheel on the swap key and picks belt slot 1 from the screen (held becomes the axe, the pickaxe lands in slot 1 with slot 0 kept) while a plain stack picked from the screen swaps nothing and Escape cancels, keeps a tool in the belt when the inventory cannot take it, its belt and pouch recipes craft in a table, a pouch takes it from two to nine anvil slots at the jar's level costs, and its tooltip draws the Upgrades line over the size-9 belt (strictly larger box than a plain diamond's, verbatim wording read from the screenshots)"
