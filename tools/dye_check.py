#!/usr/bin/env python3
"""Dye a belt in a real crafting table and read its colour back.

Called by `tools/e2e.sh` with the open game's control socket. Uses the
harness's crafting grid (`ctl screen`: slots 100-108 row-major, result 200):

1. control: a belt and a stone (not a dye) craft nothing — the dye recipe is
   not "any two items", so the assertion below can fail;
2. a belt and one red dye craft exactly one `toolbelt:belt` whose parsed
   `minecraft:dyed_color` component is exactly red dye's colour 0xB02E26
   (11546150, vanilla's single-dye identity), and taking the result consumes
   both ingredients.

Leaves one dyed belt and one plain belt (the visual control) in the
inventory for the caller's hover screenshots. Exits 1 on the first mismatch.
"""
import json
import re
import subprocess
import sys

BELT = "toolbelt:belt"
RED_DYE = "minecraft:red_dye"
RED_DYE_RGB = 0xB02E26


def dyed_rgb(slot):
    """The exact dyed_color RGB a parsed slot carries, in any of the shapes
    the component is written in (bare int, {rgb: …}, or a 3-list). The
    screen reply carries components as one JSON/SNBT string
    (`{"minecraft:dyed_color":11546150}`), which is parsed here too."""
    comps = slot.get("components")
    if isinstance(comps, str):
        match = re.search(r"dyed_color\D{0,40}?(-?\d{1,8})\b", comps)
        return int(match.group(1)) & 0xFFFFFF if match else None
    value = (comps or {}).get("minecraft:dyed_color") if isinstance(comps, dict) else None
    if value is None:
        return None
    if isinstance(value, int):
        return value & 0xFFFFFF
    if isinstance(value, list) and len(value) == 3 and all(
        isinstance(v, int) for v in value
    ):
        return (value[0] << 16) | (value[1] << 8) | value[2]
    if isinstance(value, dict):
        for key in ("rgb", "color", "value"):
            if isinstance(value.get(key), int):
                return value[key] & 0xFFFFFF
    return ("unparsed", value)


def main():
    sock, ctl, x, y, z = sys.argv[1:6]

    def run(*args):
        out = subprocess.run([ctl, "--socket", sock, *args], text=True, capture_output=True)
        try:
            return json.loads(out.stdout)
        except json.JSONDecodeError:
            raise SystemExit(f"ctl {' '.join(args)}: {out.stdout}{out.stderr}")

    def wait(ticks=4):
        run("wait", str(ticks))

    def slots():
        screen = run("screen")
        if "slots" not in screen:
            raise SystemExit(f"no menu is open: {screen}")
        return screen["slots"]

    def slots_by_id():
        return {s["slot"]: s for s in slots()}

    def find(item):
        for slot in slots():
            if slot.get("item") == item and slot.get("count", 0) > 0:
                return slot["slot"]
        raise SystemExit(f"missing ingredient {item} in the inventory")

    def result():
        stack = [s for s in slots() if s["slot"] == 200]
        if not stack or not stack[0].get("item"):
            return None
        return stack[0]

    def place(item, targets):
        slot = find(item)
        run("click-slot", str(slot))
        wait(1)
        for target in targets:
            run("click-slot", str(target), "right")
            wait(1)
        run("click-slot", str(slot))
        wait(2)

    def setup(items):
        try:
            run("close")
        except SystemExit:
            pass
        wait(5)
        run("setblock", x, y, z, "minecraft:air")
        run("setblock", x, y, z, "minecraft:crafting_table")
        wait(2)
        # Repair the stand floor and teleport dimension-qualified until the
        # player is actually beside the table (dragon charges and slow
        # teleports under load otherwise leave the interact out of reach).
        # The whole footprint under the standing corner is filled: with only
        # two of the four blocks the player can drop through the missing
        # corner of an End crater (hosted run 50197172901 landed at y=62 for
        # a y=64 target).
        for dx in (-1, 0):
            for dz in (0, 1):
                run("command", f"execute in minecraft:the_end run setblock {int(x)+dx} {int(y)-1} {int(z)+dz} minecraft:stone")
        landed = False
        for _tp in range(6):
            run("command", f"execute in minecraft:the_end run tp @s {float(x) - 0.5} {y} {float(z) + 0.5}")
            wait(12)
            pos = (run("state").get("player") or {}).get("position") or []
            if len(pos) == 3 and abs(pos[0] - (float(x) - 0.5)) < 0.6 and abs(pos[2] - (float(z) + 0.5)) < 0.6 and abs(pos[1] - float(y)) < 1.6:
                landed = True
                break
            for dx in (-1, 0):
                for dz in (0, 1):
                    run("command", f"execute in minecraft:the_end run setblock {int(x)+dx} {int(y)-1} {int(z)+dz} minecraft:stone")
        if not landed:
            raise SystemExit(f"the player never landed beside the crafting table: {pos}")
        run("command", "clear @s")
        for item, count in items:
            run("give", item, str(count))
        wait(3)
        # Hold a stone, never the belt: with the belt selected the interact
        # would take the belt's own right_click_block (menu/insert) instead of
        # opening the crafting table (the anvil leg's documented trap).
        run("command", "item replace entity @s hotbar.8 with minecraft:stone 1")
        run("select", "9")
        wait(2)
        # Face-arg interact clicks the west face directly (no crosshair
        # needed); retry until the crafting grid is actually open. A table
        # that did not open yet raises from slots(), so each attempt catches
        # it instead of aborting the loop (hosted flakes under load).
        opened = False
        for attempt in range(1, 7):
            run("interact", x, y, z, "west")
            wait(10)
            try:
                opened = 200 in slots_by_id()
            except SystemExit as error:
                print(f"debug table open {attempt}: {error}")
            if opened:
                break
        if not opened:
            raise SystemExit(
                f"the crafting grid (result slot 200) is not open: {run('state')}"
            )

    failures = []

    # 1. Control: belt + stone crafts nothing.
    setup([(BELT, 1), ("minecraft:stone", 1)])
    place(BELT, ["100"])
    place("minecraft:stone", ["101"])
    got = result()
    print(f"belt + stone (control): {json.dumps(got)}")
    if got is not None:
        failures.append(f"belt + stone crafted {got}, expected no result")

    # 2. Belt + one red dye crafts one dyed belt with the exact colour.
    setup([(BELT, 1), (RED_DYE, 1)])
    place(BELT, ["100"])
    place(RED_DYE, ["101"])
    got = result()
    print(f"belt + red dye: {json.dumps(got)}")
    rgb = dyed_rgb(got) if got else None
    print(f"parsed dyed_color rgb: {rgb!r} (want {RED_DYE_RGB:#x} = {RED_DYE_RGB})")
    if not got or got.get("item") != BELT or got.get("count") != 1:
        failures.append(f"belt + red dye crafted {got}, expected 1 {BELT}")
    elif rgb != RED_DYE_RGB:
        failures.append(
            f"dyed belt colour is {rgb!r}, expected exactly {RED_DYE_RGB:#x} from one red dye"
        )
    else:
        run("click-slot", "200", "shift")
        wait(5)
        counts = run("inventory")["counts"]
        print(f"after taking the result: inventory counts={json.dumps(counts)}")
        if counts.get(BELT, 0) != 1:
            failures.append(f"dyed belt reached the inventory as {counts.get(BELT, 0)}")
        if counts.get(RED_DYE, 0) != 0:
            failures.append("the red dye was not consumed")
        # The plain control for the caller's screenshots.
        run("give", BELT, "1")
        wait(4)
        counts = run("inventory")["counts"]
        print(f"with the plain control belt given: belt count={counts.get(BELT, 0)}")

    run("close")
    wait(3)
    if failures:
        for failure in failures:
            print(f"FAIL: {failure}", file=sys.stderr)
        raise SystemExit(1)
    print(
        "dye PASS: belt + stone crafts nothing; belt + one red dye crafts one "
        f"toolbelt:belt with dyed_color exactly {RED_DYE_RGB:#x} and consumes both ingredients"
    )


if __name__ == "__main__":
    main()
