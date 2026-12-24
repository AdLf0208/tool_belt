//! Tool Belt for Horizon: a belt item that stores tools in its own slots.
//!
//! The rules — the belt's 2..=9 slots, which stacks it takes, where an insert
//! goes, what an extract takes — live in [`runtime`], which knows nothing about
//! the game and is byte-identical to the retired `.hnmod` slice. This file is the
//! glue: the belt's two item components, the belt's own item part (a right click
//! inserts the off hand, a sneak right click extracts, anything else opens the
//! menu), the menu's tick-time refresh, the click that gives a stack back, and
//! `/toolbelt put|take|info|menu|help`. `notes.md` records how each retired
//! helper maps onto this file.

pub mod runtime;

use std::collections::BTreeMap;
use std::hash::{Hash, Hasher};
use std::sync::{Arc, Mutex, MutexGuard};

use mod_api::client::widgets::{Button, WidgetId, Widgets};
use mod_api::{
    self, AnvilUpdateEvent, ClientHost, ClientTickPostEvent, Command, CommandArgumentValue,
    CommandInvocation, CommandSource, Component, ComponentTypesEvent, Config as ModConfig,
    ConfigFile, ConfigKind, ConfigLoadingEvent, ConfigReloadingEvent, CreativeTabEdit,
    ENTITY_ITEMS, EditCreativeModeTabContentsEvent, Flow, Hand, Hooks, HostSide, HostTransaction,
    InputKeyEvent, InteractionResult, ItemModelPropertyEvent, ItemPart, ItemPlace, ItemResource,
    ItemStack, KeyAction, KeyRegistration, MenuClickedEvent, MenuClosedEvent, MenuReplace,
    PlayerRef, RegisterCommandsEvent, RegisterConfigsEvent, Registrar, RegistrationContext,
    RightClickBlockEvent, RunModCommandEvent, ScreenClosingEvent, ScreenKeyPressedPreEvent,
    ScreenKeyReleasedPreEvent, ScreenMouseButtonPressedPreEvent, ScreenRenderPostEvent, ServerHost,
    ServerTickEvent, ServerTickPhase, Tag, Text, TooltipEvent, UseItemEvent,
};

use crate::runtime::{
    BELT_ITEM, BUNDLE_ITEM, BeltStack, CYCLE_LEFT_KEY_DEFAULT, CYCLE_LEFT_KEY_ID,
    CYCLE_NEXT_COMMAND, CYCLE_PREV_COMMAND, CYCLE_RIGHT_KEY_DEFAULT, CYCLE_RIGHT_KEY_ID,
    ClientDisplay, CreativeTabProbe, CycleDirection, DEFAULT_SIZE, DYED_COLOR_COMPONENT,
    HAS_CUSTOM_COLOR_PROPERTY, INSERT_COMMAND, Insertion, POUCH_ITEM, Policy, ReleaseAction,
    SWAP_COMMAND, SWAP_KEY_DEFAULT, SWAP_KEY_ID, ServerConfig, SwapDecision, TOOLTIP_KEY,
    VisibleSector, allows, clamp_size, cycle_target, dyed_look, find_insertion,
    format_client_display, format_config, insert_target, is_upgrade_material, parse_client_display,
    parse_config, pick_command, pick_decision_with, release_action, sector_at_with, sector_center,
    slot_count, tail_of, tooltip_args, upgrade_cost, upgraded_size, visible_sectors, wedge_quads,
};

/// The two custom component ids, registered before content loads.
const BELT_SIZE: &str = "toolbelt:belt_size";
const BELT_CONTENTS: &str = "toolbelt:belt_contents";

/// The key of one stored slot's slot number.
const KEY_SLOT: &str = "slot";

/// The component a container item declares (a shulker box's contents) and the one a bundle
/// declares. Either on a stack — in its defaults or its own patch — makes it container-bearing.
const CONTAINER_COMPONENT: &str = "minecraft:container";
const BUNDLE_CONTENTS_COMPONENT: &str = "minecraft:bundle_contents";

/// The menu title, how many rows a belt menu needs (one row holds all nine
/// belt slots) and how many slots that is.
const TITLE: &str = "Tool Belt";
const MENU_ROWS: u8 = 1;
const MENU_SLOTS: usize = 9;

/// A player's main inventory in `ENTITY_ITEMS`' numbering (0..9 the hotbar,
/// 9..36 the rest) and their off hand; 36..40 are the armour, which the belt
/// never touches.
const MAIN_SLOTS: std::ops::Range<usize> = 0..36;
const OFF_HAND_ITEM: usize = 40;

/// The command root, its help text, and the count `/toolbelt take` takes when
/// the line names none.
const ROOT: &str = "toolbelt";

/// The vanilla tab upstream adds its two items to (`ToolBelt.java:145-152`).
const TOOLS_AND_UTILITIES_TAB: &str = "minecraft:tools_and_utilities";

/// The creative catalog's search tab, whose display list is the search list.
const SEARCH_TAB: &str = "minecraft:search";

/// The server settings file (`config/toolbelt-server.toml`, upstream's
/// `ModConfig.Type.SERVER` name for this mod id).
const CONFIG_FILE: &str = "toolbelt-server.toml";

/// The client settings file (`config/toolbelt-client.toml`, upstream's
/// `ModConfig.Type.CLIENT` name for this mod id).
const CLIENT_CONFIG_FILE: &str = "toolbelt-client.toml";
const TAKE_DEFAULT: u32 = 64;

const HELP: [&str; 11] = [
    "/toolbelt put <item> <count>   insert from your inventory",
    "/toolbelt take <slot> <count>  move a belt slot to your inventory",
    "/toolbelt info                 size and contents of the held belt",
    "/toolbelt menu                 open the held belt's menu",
    "/toolbelt swap                 swap the held stack with belt slot 0",
    "/toolbelt pick <slot>          swap the held stack with a belt slot (radial)",
    "/toolbelt insert               put the held stack in the first empty belt slot",
    "/toolbelt cycle next           swap the held stack with the next occupied belt slot",
    "/toolbelt cycle prev           swap the held stack with the previous occupied belt slot",
    "/toolbelt creativetabs         creative tab order and search counts",
    "/toolbelt help                 this text",
];

/// The radial wheel's colours: a dimmed world behind the wheel, the sector
/// tiles at rest and under the pointer (upstream's `backgroundColor` /
/// `backgroundColorHover`), and the hub label.
const RADIAL_DIM: u32 = 0x8000_0000;
const RADIAL_TILE: u32 = 0xFF2A_2A2A;
const RADIAL_TILE_HOVER: u32 = 0xFF55_5555;
const RADIAL_LABEL: u32 = 0xFFFF_FFFF;
/// One sector tile's edge in GUI pixels, and the widget button that anchors
/// it (its rect is what `ctl ui` reads back for the click-at point).
const RADIAL_TILE_EDGE: f32 = 36.0;
const RADIAL_ANCHOR_EDGE: f32 = 28.0;
/// A stored stack's icon on its tile, in GUI pixels (`DrawContext::item_stack`
/// takes the drawn size in pixels, so this is the vanilla 16px icon).
const RADIAL_ICON_EDGE: f32 = 16.0;

/// `toolbelt:belt_size`, an int: the number of slots the belt has. A missing
/// component reads as two, and every read clamps to 2..=9.
struct SizeComponent;

impl Component for SizeComponent {
    type Value = i32;

    fn id(&self) -> &str {
        BELT_SIZE
    }

    fn decode(&self, value: &Tag) -> Option<Self::Value> {
        match value {
            Tag::Int(size) => Some(*size),
            _ => None,
        }
    }

    fn encode(&self, value: Self::Value) -> Tag {
        Tag::Int(value)
    }
}

/// `toolbelt:belt_contents`, one compound per filled slot (`{slot, id, count,
/// components?}` — an item escape beside its position, so a slot's place
/// survives). The shape is the retired slice's, so a belt saved before the
/// migration keeps everything it held.
struct ContentsComponent;

impl Component for ContentsComponent {
    type Value = Vec<Tag>;

    fn id(&self) -> &str {
        BELT_CONTENTS
    }

    fn decode(&self, value: &Tag) -> Option<Self::Value> {
        match value {
            Tag::List(entries) => Some(entries.clone()),
            _ => None,
        }
    }

    fn encode(&self, value: Self::Value) -> Tag {
        Tag::List(value)
    }
}

/// The belt menu a player has open: its window, the inventory slot the belt was
/// in when it opened, and the belt's size then.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct OpenBelt {
    window: i32,
    slot: usize,
    size: u8,
}

/// The open radial wheel: one anchor button per belt slot (its rect, set each
/// frame at the sector's centre, is the point the control socket clicks), the
/// last drawn surface size (the hub for hit-testing), and the slot count the
/// buttons were built for.
struct RadialScreen {
    widgets: Widgets,
    buttons: Vec<WidgetId>,
    size: [f32; 2],
    /// The sectors currently drawn, in wheel order (rebuilt when the belt,
    /// the hand or the display setting changes them).
    visible: Vec<VisibleSector>,
    /// The sector under the pointer as of the last drawn frame (what a
    /// key release trades when `releaseToSwap` is on).
    hovered: Option<VisibleSector>,
}

/// What a session remembers: the menu a right click queued for the next server
/// tick, the belt menus now open, the click guard that makes one physical
/// right click count once (its block path and its air path both fire), and the
/// radial wheel while it is open with the pick or close a mouse press asked
/// for (drained on the next client tick, where the screen can be closed and
/// the pick sent).
#[derive(Default)]
struct State {
    pending: BTreeMap<u128, usize>,
    menus: BTreeMap<u128, OpenBelt>,
    /// Ticks left before another right click is handled for a player.
    guard: BTreeMap<u128, u8>,
    radial: Option<RadialScreen>,
    radial_pick: Option<usize>,
    radial_insert: bool,
    radial_cycle: Option<RadialAction>,
    radial_close: bool,
    radial_tap: bool,
    /// The belt slot each player's last swap/pick/insert/cycle traded with:
    /// the place a cycle key continues from, server-side.
    last_traded: BTreeMap<u128, usize>,
    /// The server settings (`toolbelt-server.toml`), defaults until
    /// `config_loading` hands the file's text back.
    config: ServerConfig,
    /// The client display settings (`toolbelt-client.toml`): upstream's
    /// client keys (defaults false until `config_loading`).
    client: ClientDisplay,
}

/// What the client tick does with a wheel action its hooks queued: trade the
/// held stack with one belt slot (a sector press), trade it with slot 0 (the
/// open key let go with no sector picked — the retained 0.2.4 tap), or close
/// the wheel swapping nothing (a press outside the ring).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum RadialAction {
    Pick(usize),
    Insert,
    CycleNext,
    CyclePrev,
    TapSwap,
    Close,
}

impl State {
    /// Whether this player's last handled click is still the physical one in
    /// progress, so this path must not handle it again.
    fn guarded(&self, uuid: u128) -> bool {
        self.guard.get(&uuid).is_some_and(|ticks| *ticks > 0)
    }

    /// Remembers that a click was just handled: for the next two ticks this
    /// player's other click path is the same physical click.
    fn guard(&mut self, uuid: u128) {
        self.guard.insert(uuid, 2);
    }

    /// One server tick passes: every guard ages and a spent one is dropped, so
    /// the map does not keep an entry per player seen.
    fn tick(&mut self) {
        self.guard.retain(|_, ticks| {
            *ticks = ticks.saturating_sub(1);
            *ticks > 0
        });
    }

    /// Queues the belt menu a click asked for; the last click in a tick wins.
    fn queue_open(&mut self, uuid: u128, slot: usize) {
        self.pending.insert(uuid, slot);
    }

    /// Takes the queued opens out, leaving none behind.
    fn take_pending(&mut self) -> BTreeMap<u128, usize> {
        std::mem::take(&mut self.pending)
    }

    /// Records the belt menu `uuid` now has open.
    fn open(&mut self, uuid: u128, belt: OpenBelt) {
        self.menus.insert(uuid, belt);
    }

    /// The belt menu `uuid` has open, if any.
    fn open_of(&self, uuid: u128) -> Option<OpenBelt> {
        self.menus.get(&uuid).copied()
    }

    /// Forgets the belt menu `uuid` had in `window`; a close for another window
    /// leaves this one alone.
    fn forget_open(&mut self, uuid: u128, window: i32) {
        if self.open_of(uuid).is_some_and(|open| open.window == window) {
            self.menus.remove(&uuid);
        }
    }

    /// Queues the slot-0 tap: the open key was let go while the wheel is open
    /// and no sector was picked. A sector pick or a click-outside close queued
    /// in the same tick outranks it (see `take_radial_action`).
    fn queue_radial_tap(&mut self) {
        self.radial_tap = true;
    }

    /// Queues what letting go of the open key does (`release_action` over
    /// the client setting): the retained slot-0 tap by default, or the
    /// hovered sector's trade under `releaseToSwap` (inert close when
    /// nothing is hovered).
    fn queue_radial_release(&mut self, hovered: Option<VisibleSector>) {
        match release_action(self.client.release_to_swap, hovered) {
            ReleaseAction::TapSwap => self.queue_radial_tap(),
            ReleaseAction::Pick(slot) => self.radial_pick = Some(slot),
            ReleaseAction::Insert => self.radial_insert = true,
            ReleaseAction::Close => self.radial_close = true,
        }
    }

    /// Queues a cycle key's direct exchange (the press-model equivalent of
    /// upstream's hover move plus release pick — see the 0.2.8 notes); the
    /// last cycle press in a tick wins.
    fn queue_radial_cycle(&mut self, action: RadialAction) {
        self.radial_cycle = Some(action);
    }

    /// Whether the wheel is open and no action is queued yet.
    fn radial_open_idle(&self) -> bool {
        self.radial.is_some()
            && self.radial_pick.is_none()
            && !self.radial_insert
            && self.radial_cycle.is_none()
            && !self.radial_close
            && !self.radial_tap
    }

    /// Takes the queued radial action out, leaving none behind: the client
    /// tick sends it once, as the player's own chat. A sector pick outranks a
    /// click-outside close, which outranks the slot-0 tap — whichever the
    /// player's last deliberate gesture was, the tap is only the fallback for
    /// a key let go with nothing else queued.
    fn take_radial_action(&mut self) -> Option<RadialAction> {
        let pick = self.radial_pick.take();
        let insert = std::mem::take(&mut self.radial_insert);
        let cycle = self.radial_cycle.take();
        let close = std::mem::take(&mut self.radial_close);
        let tap = std::mem::take(&mut self.radial_tap);
        match (pick, insert, cycle, close, tap) {
            (Some(slot), _, _, _, _) => Some(RadialAction::Pick(slot)),
            (None, true, _, _, _) => Some(RadialAction::Insert),
            (None, false, Some(action), _, _) => Some(action),
            (None, false, None, true, _) => Some(RadialAction::Close),
            (None, false, None, false, true) => Some(RadialAction::TapSwap),
            (None, false, None, false, false) => None,
        }
    }

    /// Forgets the radial wheel and anything it queued (the screen closed, by
    /// Escape, by a pick, or by being replaced).
    fn forget_radial(&mut self) {
        self.radial = None;
        self.radial_pick = None;
        self.radial_insert = false;
        self.radial_cycle = None;
        self.radial_close = false;
        self.radial_tap = false;
    }

    /// The open menus, as the tick's work list.
    fn open_menus(&self) -> Vec<(u128, OpenBelt)> {
        self.menus
            .iter()
            .map(|(uuid, open)| (*uuid, *open))
            .collect()
    }
}

/// The session state behind one lock. Every critical section is a few map
/// operations and no host call, so a hook that re-enters the mod cannot
/// deadlock, and a poisoned lock is recovered rather than taken as fatal.
fn locked(state: &Mutex<State>) -> MutexGuard<'_, State> {
    state
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// The mod: one `State` shared with the belt's item part, which the `register`
/// hook attaches.
#[derive(Default)]
struct Mod {
    state: Arc<Mutex<State>>,
}

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Once, at startup: attach the belt's part to the belt item, so the item's
    /// own right clicks reach it. The belt is content this package carries, so
    /// its key is requested here and validated after every declaration loads.
    fn register(&self, registrar: &mut dyn Registrar, _context: &RegistrationContext) {
        let belt = registrar.item_key(BELT_ITEM);
        registrar.item_part(
            belt,
            Belt {
                state: Arc::clone(&self.state),
            },
        );
        // The pouch is the anvil's upgrade material: plain content this package
        // carries, so its key is requested here and validated with the belt's.
        registrar.item_key(POUCH_ITEM);
        // Upstream's swap key (`key.toolbelt.open`, "Swap Tool", default R):
        // a press sends `/toolbelt swap` as the player's own chat (see
        // `input_key`), the client->server action route proven at this pin
        // by utilityvest and ironjetpacks.
        registrar.register_key_mapping(
            KeyRegistration::new(SWAP_KEY_ID, SWAP_KEY_DEFAULT)
                .label("key.toolbelt.open")
                .category("key.toolbelt.category"),
        );
        // Upstream's cycle keys (`key.toolbelt.cycle.left`/`cycle.right`):
        // upstream registers both unbound, so this port binds comma/period
        // (rebindable) and acts on them while the wheel is open.
        registrar.register_key_mapping(
            KeyRegistration::new(CYCLE_LEFT_KEY_ID, CYCLE_LEFT_KEY_DEFAULT)
                .label("key.toolbelt.cycle.left")
                .category("key.toolbelt.category"),
        );
        registrar.register_key_mapping(
            KeyRegistration::new(CYCLE_RIGHT_KEY_ID, CYCLE_RIGHT_KEY_DEFAULT)
                .label("key.toolbelt.cycle.right")
                .category("key.toolbelt.category"),
        );
    }

    /// The registered swap/open keybind (`key.toolbelt.open`, default R), read
    /// back from the player's saved binding. A press while playing opens the
    /// radial wheel over the world (upstream's open gesture); letting the key
    /// go with no sector picked keeps the 0.2.4 minimum — the slot-0 swap as
    /// this player's own chat. The key itself never mutates game state; the
    /// server does, through `run_mod_command`.
    fn input_key(&self, host: &mut dyn ClientHost, event: &mut InputKeyEvent<'_>) {
        if !host.playing() {
            return;
        }
        let bound = host.mod_key(ROOT, SWAP_KEY_ID).map(|(key, _mods)| key);
        let is_bound = bound.as_deref().is_some_and(|bound| {
            bound == event.key || event.layout_key.is_some_and(|layout| bound == layout)
        });
        if !is_bound {
            return;
        }
        match event.action {
            KeyAction::Press => {
                if host.mod_screen() != Some(ROOT) {
                    self.open_radial(host);
                }
            }
            KeyAction::Release => {
                if host.mod_screen() == Some(ROOT) {
                    let (release_to_swap, hovered) = {
                        let state = locked(&self.state);
                        (
                            state.client.release_to_swap,
                            state.radial.as_ref().and_then(|radial| radial.hovered),
                        )
                    };
                    match release_action(release_to_swap, hovered) {
                        ReleaseAction::TapSwap => {
                            let _ = host.send_chat(SWAP_COMMAND);
                        }
                        ReleaseAction::Pick(slot) => {
                            let _ = host.send_chat(&pick_command(slot));
                        }
                        ReleaseAction::Insert => {
                            let _ = host.send_chat(INSERT_COMMAND);
                        }
                        ReleaseAction::Close => {}
                    }
                    host.mod_screen_close(ROOT);
                    locked(&self.state).forget_radial();
                }
            }
            KeyAction::Repeat => {}
        }
    }

    /// Once every client tick: a radial mouse press queued a pick (or a
    /// click-outside close), or the open key was let go — send the pick (or
    /// the retained slot-0 tap) as this player's own chat and close the
    /// wheel. The mouse and screen-key hooks only have a read-only host, so
    /// the send and the close wait for this writable tick. The bound key is
    /// also polled here: while the wheel is open its key releases arrive as
    /// screen key events, and the poll catches a release either route missed
    /// (the queue is a flag, so a release seen twice still taps once).
    fn client_tick_post(&self, host: &mut dyn ClientHost, _: &mut ClientTickPostEvent) {
        {
            let bound = host.mod_key(ROOT, SWAP_KEY_ID).map(|(key, _mods)| key);
            if let Some(bound) = bound.as_deref()
                && !host.is_key_down(bound)
            {
                let mut state = locked(&self.state);
                if state.radial_open_idle() {
                    let hovered = state.radial.as_ref().and_then(|radial| radial.hovered);
                    state.queue_radial_release(hovered);
                }
            }
        }
        let Some(action) = locked(&self.state).take_radial_action() else {
            return;
        };
        match action {
            RadialAction::Pick(slot) => {
                let _ = host.send_chat(&pick_command(slot));
            }
            RadialAction::Insert => {
                let _ = host.send_chat(INSERT_COMMAND);
            }
            RadialAction::CycleNext => {
                let _ = host.send_chat(CYCLE_NEXT_COMMAND);
            }
            RadialAction::CyclePrev => {
                let _ = host.send_chat(CYCLE_PREV_COMMAND);
            }
            RadialAction::TapSwap => {
                let _ = host.send_chat(SWAP_COMMAND);
            }
            RadialAction::Close => {}
        }
        host.mod_screen_close(ROOT);
    }

    /// A cycle key pressed while the wheel is open: queue that direction's
    /// direct exchange for the client tick (the press-model equivalent of
    /// upstream's hover-plus-release; the 0.2.8 gate deviation). The bound
    /// keys are read back with `mod_key`, as the swap key's are. A held
    /// cycle key's auto-repeat would queue once per repeat event — the
    /// queue is one slot, and the tick drains it, so repeats collapse to
    /// the exchanges the ticks actually send.
    fn screen_key_pressed_pre(
        &self,
        host: &dyn ClientHost,
        event: &mut ScreenKeyPressedPreEvent<'_>,
    ) -> Flow {
        if host.mod_screen() != Some(ROOT) || event.repeat {
            return Flow::Continue;
        }
        let left = host.mod_key(ROOT, CYCLE_LEFT_KEY_ID).map(|(key, _)| key);
        let right = host.mod_key(ROOT, CYCLE_RIGHT_KEY_ID).map(|(key, _)| key);
        let action = if left.as_deref() == Some(event.key) {
            Some(RadialAction::CyclePrev)
        } else if right.as_deref() == Some(event.key) {
            Some(RadialAction::CycleNext)
        } else {
            None
        };
        match action {
            Some(action) => {
                locked(&self.state).queue_radial_cycle(action);
                Flow::Cancel
            }
            None => Flow::Continue,
        }
    }

    /// The open key let go while the wheel is open: queue the retained
    /// slot-0 tap for the client tick (this hook's host is read-only, so it
    /// cannot send the chat or close the screen itself). `input_key` does
    /// not reach a key release while a screen is open — the release arrives
    /// here instead, as the screen's own key event.
    fn screen_key_released_pre(
        &self,
        host: &dyn ClientHost,
        event: &mut ScreenKeyReleasedPreEvent<'_>,
    ) -> Flow {
        if host.mod_screen() == Some(ROOT) {
            let bound = host.mod_key(ROOT, SWAP_KEY_ID).map(|(key, _mods)| key);
            if bound.as_deref() == Some(event.key) {
                // Hovered sector at the pointer right now (this event
                // carries the screen mouse), for `releaseToSwap`.
                let hovered = {
                    let state = locked(&self.state);
                    state.radial.as_ref().and_then(|radial| {
                        if radial.size == [0.0, 0.0] {
                            None
                        } else {
                            let centre = [radial.size[0] / 2.0, radial.size[1] / 2.0];
                            sector_at_with(
                                event.screen.mouse,
                                centre,
                                radial.visible.len(),
                                state.client.allow_click_outside_bounds
                                    || state.client.clip_mouse_to_circle,
                            )
                            .and_then(|index| radial.visible.get(index).copied())
                        }
                    })
                };
                locked(&self.state).queue_radial_release(hovered);
            }
        }
        Flow::Continue
    }

    /// Our screen is closing (Escape, or another screen replacing it): forget
    /// the wheel and anything it queued.
    fn screen_closing(&self, host: &dyn ClientHost, _: &mut ScreenClosingEvent<'_>) {
        if host.mod_screen() == Some(ROOT) {
            locked(&self.state).forget_radial();
        }
    }

    /// A mouse press over the open wheel: on a sector it queues that slot's
    /// pick; anywhere else (the hub, outside the ring) it queues the
    /// click-outside close with no pick — upstream's cancel. Either way the
    /// press goes no further.
    fn screen_mouse_button_pressed_pre(
        &self,
        host: &dyn ClientHost,
        event: &mut ScreenMouseButtonPressedPreEvent<'_>,
    ) -> Flow {
        if event.button != 0 || host.mod_screen() != Some(ROOT) {
            return Flow::Continue;
        }
        let mut state = locked(&self.state);
        let Some(radial) = state.radial.as_ref() else {
            return Flow::Continue;
        };
        if radial.size == [0.0, 0.0] {
            return Flow::Continue;
        }
        let centre = [radial.size[0] / 2.0, radial.size[1] / 2.0];
        // The wheel's sectors are the currently visible ones (occupied slots
        // and maybe insert); the pressed sector queues that sector's action.
        match sector_at_with(
            event.screen.mouse,
            centre,
            radial.visible.len(),
            state.client.allow_click_outside_bounds || state.client.clip_mouse_to_circle,
        )
        .and_then(|sector| radial.visible.get(sector).copied())
        {
            Some(VisibleSector::Insert) => state.radial_insert = true,
            Some(VisibleSector::Slot(slot)) => state.radial_pick = Some(slot),
            None => state.radial_close = true,
        }
        Flow::Cancel
    }

    /// The wheel draws itself (the game draws nothing for a mod's own
    /// screen): a dimmed background, one tile per belt slot on the ring at
    /// upstream's sector angles, the stored stacks' icons on the tiles, their
    /// slot numbers under them, and the hub label. The anchor buttons are
    /// drawn first and covered by the tiles; their rects are set here, at
    /// the sector centres, so the control socket reads the same points back.
    fn screen_render_post(&self, host: &dyn ClientHost, event: &mut ScreenRenderPostEvent<'_>) {
        if host.mod_screen() != Some(ROOT) {
            return;
        }
        // The belt's stacks as this client sees them, read before any lock is
        // held; the belt may sit in any main-inventory slot.
        let stacks = read_local_belt_slots(host);
        // Upstream visibility: occupied slots only (unless the client
        // displayEmptySlots setting shows every slot), plus the insert
        // sector when its conditions hold (RadialMenuScreen.java:229-264).
        let no_circles = locked(&self.state).client.minecraft_has_no_circles;
        let occupied: Vec<bool> = stacks.iter().map(Option::is_some).collect();
        let visible = visible_sectors(
            &occupied,
            local_hand_nonempty(host),
            locked(&self.state).client.display_empty_slots,
        );
        let sectors = visible.len();
        let draw = &mut *event.draw;
        let size = draw.size();
        let centre = [size[0] / 2.0, size[1] / 2.0];
        let hovered = sector_at_with(
            event.screen.mouse,
            centre,
            sectors,
            locked(&self.state).client.allow_click_outside_bounds
                || locked(&self.state).client.clip_mouse_to_circle,
        );
        let mut state = locked(&self.state);
        let Some(radial) = state.radial.as_mut() else {
            return;
        };
        radial.size = size;
        radial.hovered = hovered.and_then(|index| visible.get(index).copied());
        if radial.visible != visible {
            radial.widgets = Widgets::new();
            radial.buttons = visible
                .iter()
                .map(|sector| {
                    let label = match sector {
                        VisibleSector::Slot(slot) => slot.to_string(),
                        VisibleSector::Insert => "+".to_owned(),
                    };
                    radial.widgets.add_button(Button::new(
                        [0.0, 0.0, RADIAL_ANCHOR_EDGE, RADIAL_ANCHOR_EDGE],
                        Text::literal(label),
                    ))
                })
                .collect();
            radial.visible = visible.clone();
        }
        draw.fill([0.0, 0.0, size[0], size[1]], RADIAL_DIM);
        for (index, button) in radial.buttons.iter().enumerate() {
            let at = sector_center(index, sectors, centre);
            if let Some(button) = radial.widgets.button_mut(*button) {
                button.rect = [
                    at[0] - RADIAL_ANCHOR_EDGE / 2.0,
                    at[1] - RADIAL_ANCHOR_EDGE / 2.0,
                    RADIAL_ANCHOR_EDGE,
                    RADIAL_ANCHOR_EDGE,
                ];
            }
        }
        if radial.widgets.draw(draw, host, event.screen.mouse).is_err() {
            return;
        }
        for (index, sector) in visible.iter().enumerate() {
            let at = sector_center(index, sectors, centre);
            let colour = if hovered == Some(index) {
                RADIAL_TILE_HOVER
            } else {
                RADIAL_TILE
            };
            if no_circles {
                draw.fill(
                    [
                        at[0] - RADIAL_TILE_EDGE / 2.0,
                        at[1] - RADIAL_TILE_EDGE / 2.0,
                        RADIAL_TILE_EDGE,
                        RADIAL_TILE_EDGE,
                    ],
                    colour,
                );
            } else {
                // Upstream's pie-arc sector (the default): annulus wedges
                // tessellated from quads, expanding when hovered.
                for quad in wedge_quads(index, sectors, centre, hovered == Some(index)) {
                    draw.quad(quad, colour);
                }
            }
            match sector {
                VisibleSector::Slot(slot) => {
                    if let Some(Some(stack)) = stacks.get(*slot) {
                        draw.item_stack(
                            stack,
                            [
                                at[0] - RADIAL_ICON_EDGE / 2.0,
                                at[1] - RADIAL_ICON_EDGE / 2.0,
                            ],
                            RADIAL_ICON_EDGE,
                        );
                    }
                    let label = slot.to_string();
                    let label_width = draw.text_width(&label);
                    draw.text(
                        &label,
                        [
                            at[0] - label_width / 2.0,
                            at[1] + RADIAL_TILE_EDGE / 2.0 + 2.0,
                        ],
                        RADIAL_LABEL,
                        true,
                    );
                }
                // The insert sector: a `+` tile (upstream's insert item
                // shows the held stack's icon; the plus keeps it readable).
                VisibleSector::Insert => {
                    let plus_width = draw.text_width("+");
                    draw.text(
                        "+",
                        [at[0] - plus_width / 2.0, at[1] - 4.0],
                        RADIAL_LABEL,
                        true,
                    );
                }
            }
        }
        // Upstream's hub: EMPTY when no item is visible, else the title.
        let hub = if visible.is_empty() { "EMPTY" } else { TITLE };
        let title_width = draw.text_width(hub);
        draw.text(
            hub,
            [centre[0] - title_width / 2.0, centre[1] - 4.0],
            RADIAL_LABEL,
            true,
        );
    }

    /// A belt in an anvil's left slot with a pouch in the right one becomes a
    /// belt with one more slot, for the jar's level cost (`ToolBelt.anvilChange`):
    /// 3 levels for the first step up to 30 for the last, one pouch consumed. The
    /// upgraded stack is the input stack with its `belt_size` raised, so every
    /// stored slot keeps its place and contents. A nine-slot belt has no result.
    /// Both sides answer because the event fires on both: the server's menu and
    /// the client's copy of it must agree on the output.
    fn anvil_update(&self, host: HostSide, event: &mut AnvilUpdateEvent<'_>) -> Flow {
        match host {
            HostSide::Server(server) => anvil_upgrade(&*server, event, &self.state),
            HostSide::Client(client) => anvil_upgrade(&*client, event, &self.state),
        }
    }

    /// A right click on a block with the belt in the main hand: the belt takes
    /// the click before the block's own use, so a chest does not open and the
    /// item's own use does not run. The click is cancelled as used, with the
    /// swing vanilla's `useOn` answers with.
    fn right_click_block(&self, host: HostSide, event: &mut RightClickBlockEvent<'_>) -> Flow {
        let HostSide::Server(host) = host else {
            return Flow::Continue;
        };
        let Some(stack) = event.click.stack else {
            return Flow::Continue;
        };
        if !matches!(event.click.hand, Hand::Main) {
            return Flow::Continue;
        }
        let hand = event.click.hand;
        let uuid = event.click.player;
        match clicked(host, &self.state, stack, hand, uuid) {
            Some(_) => {
                *event.cancellation_result = InteractionResult::Success;
                Flow::Cancel
            }
            None => Flow::Continue,
        }
    }

    /// Before content loads: register the belt's two component ids, so a saved
    /// belt's `toolbelt:belt_size`/`belt_contents` are known, networked
    /// components.
    fn component_types(&self, _context: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        for id in [BELT_SIZE, BELT_CONTENTS] {
            if !event.types.iter().any(|known| known == id) {
                event.types.push(id.to_owned());
            }
        }
    }

    /// The dyed belt's look: the belt item definition switches on this mod's
    /// own `toolbelt:has_custom_color` property, answered exactly as
    /// upstream's `HasCustomColor` answers it — a stack carrying
    /// `minecraft:dyed_color` draws the tinted dyed variant, any other stack
    /// (and any other mod's property) keeps the game's answer.
    fn item_model_property(&self, _host: &dyn ClientHost, event: &mut ItemModelPropertyEvent<'_>) {
        if event.property == HAS_CUSTOM_COLOR_PROPERTY {
            event.value = belt_looks_dyed(event.property, event.stack);
        }
    }

    /// Upstream's `BuildCreativeModeTabContentsEvent` listener
    /// (`ToolBelt.java:145-152`) on the richer edit lane: the belt and the
    /// pouch go into the tools tab. The `Lane` probe (client config, off by
    /// default) keeps the belt append and adds one ordered edit of each other
    /// kind around it, and removes the tab's first default stack, so the
    /// in-game readback can prove every kind against the default catalog.
    fn edit_creative_mode_tab_contents(
        &self,
        host: &dyn mod_api::Host,
        event: &mut EditCreativeModeTabContentsEvent<'_>,
    ) {
        let tab = event.tab.to_string();
        if tab != TOOLS_AND_UTILITIES_TAB {
            return;
        }
        let Some(belt) = item_of(host, BELT_ITEM) else {
            return;
        };
        event.edits.push(CreativeTabEdit::Append {
            stack: belt.clone(),
        });
        let probe = { locked(&self.state).config.creative_tab_probe };
        match probe {
            CreativeTabProbe::Default => {
                if let Some(pouch) = item_of(host, POUCH_ITEM) {
                    event.edits.push(CreativeTabEdit::Append { stack: pouch });
                }
            }
            CreativeTabProbe::Lane => {
                if let Some(pouch) = item_of(host, POUCH_ITEM) {
                    event.edits.push(CreativeTabEdit::InsertBefore {
                        anchor: belt.clone(),
                        stack: pouch,
                    });
                }
                let mut upgraded = belt.clone();
                if upgraded.set(&SizeComponent, 9).is_ok() {
                    event.edits.push(CreativeTabEdit::InsertAfter {
                        anchor: belt,
                        stack: upgraded,
                    });
                }
                if let Some(first) = first_tab_stack(host) {
                    event.edits.push(CreativeTabEdit::Remove { stack: first });
                }
            }
        }
    }

    /// At the end of a running server tick: open the belt menus clicks queued (a
    /// menu cannot be opened inside a use hook) and refresh the open ones from
    /// their belt item.
    fn server_tick(&self, host: &mut dyn ServerHost, event: &mut ServerTickEvent<'_>) {
        let world_running = match event.phase {
            ServerTickPhase::ServerTickEnd { world_running } => world_running,
            // A frozen step advances nothing; neither opens nor refreshes.
            _ => return,
        };
        if !world_running {
            return;
        }
        let (pending, open) = {
            let mut state = locked(&self.state);
            state.tick();
            (state.take_pending(), state.open_menus())
        };
        for (uuid, slot) in pending {
            let Some(player) = host.player(uuid) else {
                continue;
            };
            open_menu(host, &self.state, player, slot);
        }
        for (uuid, belt) in open {
            refresh_menu(host, &self.state, uuid, belt);
        }
    }

    /// A click in an open belt menu: that belt slot's stack goes to the player,
    /// and only what the player's inventory actually took leaves the belt.
    fn menu_clicked(&self, host: &mut dyn ServerHost, event: &mut MenuClickedEvent) {
        let Some(open) = locked(&self.state).open_of(event.uuid) else {
            return;
        };
        if open.window != event.window {
            return;
        }
        let Some(index) = belt_slot(event.slot, open.size) else {
            return;
        };
        let Ok(belt_slot) = i32::try_from(open.slot) else {
            return;
        };
        let Some(player) = host.player(event.uuid) else {
            return;
        };
        let Some(belt) = inventory_stack(host, player, open.slot) else {
            return;
        };
        if !is_belt(&*host, &belt) {
            return;
        }
        let mut slots = read_slots(&*host, &belt, open.size);
        let Some(offered) = slots.get(index).cloned().flatten() else {
            return;
        };
        let placed = give_to_player(host, player, &offered);
        if placed == 0 {
            return;
        }
        take_slot(&mut slots, index, placed);
        let place = ItemPlace::PlayerSlot {
            player: player.uuid(),
            slot: belt_slot,
        };
        let written = with_contents(&*host, &belt, open.size, &slots)
            .is_some_and(|built| write_at(host, &place, built));
        if !written {
            // The game refused the belt write, so the player has the tool and
            // the belt still holds it: take it back rather than duplicate it.
            take_from_player(host, player, &offered, placed);
            return;
        }
        refresh_menu(host, &self.state, event.uuid, open);
    }

    /// The belt menu closed (or another menu replaced it): forget its state.
    fn menu_closed(&self, _host: &mut dyn ServerHost, event: &mut MenuClosedEvent) {
        locked(&self.state).forget_open(event.uuid, event.window);
    }

    /// The server settings live in `config/toolbelt-server.toml` (upstream's
    /// `ModConfig.Type.SERVER` path): the game writes the defaults when the
    /// file is missing and hands the text back at `config_loading`.
    fn register_configs(&self, _host: HostSide, event: &mut RegisterConfigsEvent<'_>) {
        let config = ModConfig::new(
            ROOT,
            ConfigKind::Server,
            &format_config(&ServerConfig::default()),
        )
        .file(CONFIG_FILE);
        event.configs.push(config);
        // The client display setting (upstream's CLIENT `displayEmptySlots`).
        let client = ModConfig::new(
            ROOT,
            ConfigKind::Client,
            &format_client_display(&ClientDisplay::default()),
        )
        .file(CLIENT_CONFIG_FILE);
        event.configs.push(client);
    }

    fn config_loading(&self, _host: HostSide, event: &mut ConfigLoadingEvent<'_>) {
        self.read_config(event.config);
    }

    fn config_reloading(&self, _host: HostSide, event: &mut ConfigReloadingEvent<'_>) {
        self.read_config(event.config);
    }

    /// Declares `/toolbelt put|take|info|menu|help`, at game-master level as the
    /// retired slice declared them.
    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        for usage in [
            format!("{ROOT} put <item:item> [count:integer]"),
            format!("{ROOT} take <slot:integer> [count:integer]"),
            format!("{ROOT} info"),
            format!("{ROOT} menu"),
            format!("{ROOT} creativetabs"),
            format!("{ROOT} help"),
        ] {
            event.commands.push(Command::op(&usage, 2));
        }
        // The swap key's targets: every player may trade their held stack with
        // belt slot 0 (the R tap) or with a picked belt slot (the radial), so
        // these usages sit at permission level 0 - the key paths send them as
        // the player's own chat.
        event.commands.push(Command::op(&format!("{ROOT} swap"), 0));
        event
            .commands
            .push(Command::op(&format!("{ROOT} pick <slot:integer>"), 0));
        event
            .commands
            .push(Command::op(&format!("{ROOT} insert"), 0));
        event
            .commands
            .push(Command::op(&format!("{ROOT} cycle next"), 0));
        event
            .commands
            .push(Command::op(&format!("{ROOT} cycle prev"), 0));
    }

    /// Runs a `/toolbelt` usage for the player who typed it. The dispatcher has
    /// already parsed and resolved the arguments, so this reads them typed
    /// instead of re-parsing a line.
    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        let CommandSource::Player { player, .. } = *event.source else {
            return Flow::Continue;
        };
        let Some(action) = action_of(event.command, &*host) else {
            return Flow::Continue;
        };
        let lines = match action {
            Action::Help => HELP.iter().map(|line| (*line).to_owned()).collect(),
            Action::Info => vec![info_line(host, player)],
            Action::Menu => {
                let slot = held_slot(host, player);
                let opened = open_menu(host, &self.state, player, slot);
                vec![
                    if opened {
                        "Tool Belt menu opened."
                    } else {
                        "Hold the belt first."
                    }
                    .to_owned(),
                ]
            }
            Action::Put { item, count } => vec![put(host, player, &item, count, &self.state)],
            Action::Take { slot, count } => vec![take(host, player, slot, count)],
            Action::Swap => vec![swap_with_slot(host, player, 0, &self.state)],
            Action::Pick { slot } => vec![swap_with_slot(host, player, slot, &self.state)],
            Action::Insert => vec![insert_held(host, player, &self.state)],
            Action::Cycle { direction } => {
                vec![cycle_held(host, player, &self.state, direction)]
            }
            Action::CreativeTabs => creative_readback(&*host),
        };
        for line in lines {
            let _ = player.tell(host, Text::literal(line));
        }
        Flow::Cancel
    }
}

impl Mod {
    /// Keeps our settings slot in step with the server file the game loaded
    /// (another mod's file leaves it alone).
    fn read_config(&self, file: &ConfigFile) {
        if file.mod_id != ROOT {
            return;
        }
        match file.file.as_str() {
            CONFIG_FILE => locked(&self.state).config = parse_config(&file.text),
            CLIENT_CONFIG_FILE => {
                locked(&self.state).client = parse_client_display(&file.text);
            }
            _ => {}
        }
    }

    /// Opens the radial wheel over the world, if this client carries a belt
    /// in its main inventory and no other screen is in the way. The belt read
    /// and the open happen before the state lock is taken; the lock then only
    /// stores the wheel.
    fn open_radial(&self, host: &mut dyn ClientHost) {
        if local_belt(host).is_none() {
            return;
        }
        if !host.mod_screen_open(ROOT) {
            return;
        }
        // The visible sectors (and their anchor buttons) are built by the
        // render hook, which re-reads the belt, the hand and the display
        // setting every frame.
        let mut state = locked(&self.state);
        state.radial = Some(RadialScreen {
            widgets: Widgets::new(),
            buttons: Vec::new(),
            size: [0.0, 0.0],
            visible: Vec::new(),
            hovered: None,
        });
        state.radial_pick = None;
        state.radial_insert = false;
        state.radial_cycle = None;
        state.radial_close = false;
        state.radial_tap = false;
    }
}

/// The belt in the local player's main inventory, as this client sees it (its
/// components are networked, so the stored stacks read the same here). The
/// read is `PlayerRef::inventory` (both sides, local player on a client):
/// `inventory_slots` is server-side only and answers `None` here — the first
/// probe run proved it (the wheel never opened).
fn local_belt(host: &dyn ClientHost) -> Option<ItemStack> {
    let player = host.local_player()?;
    player
        .inventory(host)?
        .into_iter()
        .find(|stack| is_belt(host, stack))
}

/// Whether the local player's main hand holds a stack, as this client sees
/// it (the insert sector's visibility input).
fn local_hand_nonempty(host: &dyn ClientHost) -> bool {
    let Some(player) = host.local_player() else {
        return false;
    };
    host.living(player.entity())
        .and_then(|living| living.hand_item(host, Hand::Main))
        .is_some_and(|stack| stack.count() > 0)
}

/// The local belt's stored stacks by slot, for drawing the wheel; empty when
/// this client carries no belt.
fn read_local_belt_slots(host: &dyn ClientHost) -> Vec<Option<ItemStack>> {
    let Some(belt) = local_belt(host) else {
        return Vec::new();
    };
    let size = belt_size(&belt);
    read_slots(host, &belt, size)
}

/// The belt's own item part: what a right click with the belt does.
struct Belt {
    state: Arc<Mutex<State>>,
}

#[mod_api::horizon_part]
impl ItemPart for Belt {
    /// A right click in the air with the belt: insert the off hand's stack,
    /// sneak to extract, else queue the menu.
    fn use_item(&self, host: HostSide, event: &mut UseItemEvent<'_>) -> Option<InteractionResult> {
        let HostSide::Server(host) = host else {
            return None;
        };
        clicked(host, &self.state, event.stack, event.hand, event.player)
    }

    /// Upstream's tooltip line (`ToolBeltItem.appendHoverText`): how many
    /// upgrades the belt took beyond its base two slots, and how many slots
    /// it has now, read from the stack's own size component. Only the belt's
    /// part is asked, so a plain tool never gains the line.
    fn tooltip(&self, _host: &dyn ClientHost, event: &mut TooltipEvent<'_>) {
        let (upgrades, slots) = tooltip_args(belt_size(event.stack));
        event.lines.push((
            Text::translate(
                TOOLTIP_KEY,
                vec![
                    Text::literal(upgrades.to_string()),
                    Text::literal(slots.to_string()),
                ],
            ),
            u32::MAX,
        ));
    }
}

/// A right click with the belt in the main hand. A consuming answer means the
/// belt took the click — the block is not also used and the item's own use does
/// not run — and `None` leaves the click to the game.
fn clicked(
    host: &mut dyn ServerHost,
    state: &Mutex<State>,
    stack: &ItemStack,
    hand: Hand,
    uuid: u128,
) -> Option<InteractionResult> {
    if !matches!(hand, Hand::Main) || !is_belt(&*host, stack) {
        return None;
    }
    let player = host.player(uuid)?;
    if locked(state).guarded(uuid) {
        return None;
    }
    if sneaking(host, player) {
        extract_into_inventory(host, player, stack, None);
    } else if let Some(offhand) =
        hand_item(host, player, Hand::Off).filter(|s| allowed(&*host, s, &policy_of(state)))
    {
        // The belt keeps what it accepts and the off hand keeps the rest. Both
        // writes are the game's own equip writes, so the client is told as it is
        // for any equip; a refused belt write puts the off hand back.
        let mut belt = stack.clone();
        let leftover = insert_into(&*host, &mut belt, offhand.clone(), &policy_of(state));
        if set_hand(host, player, Hand::Off, leftover)
            && !set_hand(host, player, Hand::Main, Some(belt))
        {
            set_hand(host, player, Hand::Off, Some(offhand));
        }
    } else {
        let slot = held_slot(host, player);
        locked(state).queue_open(uuid, slot);
    }
    locked(state).guard(uuid);
    Some(InteractionResult::Consume)
}

// ---------------------------------------------------------------- components

/// Whether `stack` is the belt.
fn is_belt(host: &dyn mod_api::Host, stack: &ItemStack) -> bool {
    stack.item().id(host) == BELT_ITEM
}

/// An item's own stack limit, with a refused read reading as vanilla's 64.
fn max_stack(host: &dyn mod_api::Host, item: mod_api::ItemKey) -> u32 {
    host.max_stack_size(item).map_or(64, |size| size.max(1))
}

/// The belt's slot count, clamped to 2..=9 as upstream's `setBeltSize` does.
fn belt_size(belt: &ItemStack) -> u8 {
    match belt.get(&SizeComponent) {
        Some(value) => clamp_size(u8::try_from(value).unwrap_or(DEFAULT_SIZE)),
        None => DEFAULT_SIZE,
    }
}

/// A descriptor for the pure engine: item, count, the item's max stack, and a
/// fingerprint of the components (`ItemStack.isSameItemSameComponents`: two
/// stacks only merge when item, damage and components all agree).
fn describe(host: &dyn mod_api::Host, stack: &ItemStack) -> BeltStack {
    BeltStack {
        item: stack.item().id(host),
        count: stack.count(),
        max_stack: max_stack(host, stack.item()),
        variant: variant_of(stack),
        container_bearing: carries_a_container(host, stack),
    }
}

/// A stable fingerprint of a stack's damage and component patch. `Tag` and
/// `Compound` (`BTreeMap`) both hash by value, so equal patches hash equally.
fn variant_of(stack: &ItemStack) -> u64 {
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    stack.damage_component().hash(&mut hasher);
    if let Some(patch) = stack.components() {
        patch.as_nbt().hash(&mut hasher);
    }
    hasher.finish()
}

/// Whether the belt takes `stack` under `policy` (`ConfigData.isItemStackAllowed`).
fn allowed(host: &dyn mod_api::Host, stack: &ItemStack, policy: &Policy) -> bool {
    allows(policy, &describe(host, stack))
}

/// The anvil's belt-upgrade rule, answering for one side: a belt on the left and
/// a pouch on the right make the belt one slot larger for the jar's level cost,
/// and vanilla's result (none for those inputs) is replaced by it. A belt already
/// at nine slots is cancelled, so the anvil offers nothing, as upstream does.
fn anvil_upgrade(
    host: &dyn mod_api::Host,
    event: &mut AnvilUpdateEvent<'_>,
    state: &Mutex<State>,
) -> Flow {
    let update = &mut *event.update;
    if !is_belt(host, &update.left) {
        return Flow::Continue;
    }
    // `anvilUpgrading = off` (upstream refreshLocal): no result, as if the
    // belt and pouch were unrelated inputs.
    if !locked(state).config.anvil_enabled() {
        return Flow::Continue;
    }
    let Some(right) = update.right.as_ref() else {
        return Flow::Continue;
    };
    if !is_upgrade_material(&right.item().id(host)) {
        return Flow::Continue;
    }
    let size = belt_size(&update.left);
    let (Some(cost), Some(next)) = (upgrade_cost(size), upgraded_size(size)) else {
        return Flow::Cancel;
    };
    // The upgraded stack is the input itself with a larger size: the stored
    // slots stay where they are, which is exactly what growing keeps.
    let mut upgraded = update.left.clone();
    if upgraded.set(&SizeComponent, i32::from(next)).is_err() {
        return Flow::Continue;
    }
    update.output = Some(upgraded);
    update.xp_cost = cost;
    update.material_cost = 1;
    Flow::Continue
}

/// A snapshot of the configured insert gate, taken before any host call so
/// no lock is held across one.
fn policy_of(state: &Mutex<State>) -> Policy {
    locked(state).config.policy()
}

/// Whether `stack` can itself hold stacks: a shulker box, a bundle, or any item that declares a
/// `minecraft:container` (or `minecraft:bundle_contents`) component in its defaults or its own
/// patch. Such a stack never enters a belt: Horizon lets a belt sit in a shulker box, so accepting
/// a box as "non-stackable" would let a player build unbounded belt-box-belt nesting.
fn carries_a_container(host: &dyn mod_api::Host, stack: &ItemStack) -> bool {
    let id = stack.item().id(host);
    id.ends_with("_shulker_box")
        || id == BUNDLE_ITEM
        || host
            .item_default_component(stack.item(), CONTAINER_COMPONENT)
            .is_some()
        || stack.components().is_some_and(|patch| {
            has_key(patch.as_nbt(), CONTAINER_COMPONENT)
                || has_key(patch.as_nbt(), BUNDLE_CONTENTS_COMPONENT)
        })
}

/// Whether the belt `stack` draws dyed when its look is asked about through
/// `property`: upstream's presence test (`stack.has(DYED_COLOR)`), read raw
/// off the drawn stack's own component patch — the client snapshot the
/// renderer resolves, never a decode of the colour value.
fn belt_looks_dyed(property: &str, stack: &ItemStack) -> bool {
    let present = stack
        .components()
        .is_some_and(|patch| has_key(patch.as_nbt(), DYED_COLOR_COMPONENT));
    dyed_look(property, present)
}

/// Whether `nbt` holds `key`. A compound is keyed by Java's lossless UTF-16 strings, which the
/// API does not export by name, so the stored units are compared directly.
fn has_key(nbt: &mod_api::Compound, key: &str) -> bool {
    let units: Vec<u16> = key.encode_utf16().collect();
    nbt.iter().any(|(name, _)| name.0 == units)
}

/// The belt's stored stacks by slot, padded to its slot count. An entry that is
/// not a complete item escape, or one past the size, is dropped.
fn read_slots(host: &dyn mod_api::Host, belt: &ItemStack, size: u8) -> Vec<Option<ItemStack>> {
    let mut slots = vec![None; slot_count(size)];
    let Some(entries) = belt.get(&ContentsComponent) else {
        return slots;
    };
    for entry in &entries {
        let Some((index, stack)) = entry_from_tag(host, entry) else {
            continue;
        };
        if let Some(slot) = slots.get_mut(index) {
            *slot = Some(stack);
        }
    }
    slots
}

/// One stored slot as the component's one compound: the item escape
/// (`{id, count, components?}`) beside its position.
fn entry_tag(host: &dyn mod_api::Host, slot: usize, stack: &ItemStack) -> Option<Tag> {
    let mut entry = stack.to_nbt(host)?;
    entry.insert(
        KEY_SLOT.into(),
        Tag::Int(i32::try_from(slot).unwrap_or(i32::MAX)),
    );
    Some(Tag::Compound(entry))
}

/// One stored slot back to a stack, or `None` when the entry is incomplete or
/// names an item this game does not have.
fn entry_from_tag(host: &dyn mod_api::Host, tag: &Tag) -> Option<(usize, ItemStack)> {
    let Tag::Compound(entry) = tag else {
        return None;
    };
    let slot = match tag.get(KEY_SLOT)? {
        Tag::Int(slot) => usize::try_from(*slot).ok()?,
        _ => return None,
    };
    // `Compound` keeps its slot key out of the item escape the stack reads.
    let mut item = entry.clone();
    item.retain(|key, _| key.to_string_lossy() != KEY_SLOT);
    Some((slot, ItemStack::from_nbt(host, &item)?))
}

/// `belt` carrying `slots` as its components: the size and one entry per filled
/// slot. An empty belt still records its size, as the retired slice did.
fn with_contents(
    host: &dyn mod_api::Host,
    belt: &ItemStack,
    size: u8,
    slots: &[Option<ItemStack>],
) -> Option<ItemStack> {
    let mut entries = Vec::with_capacity(slots.len());
    for (index, stack) in slots.iter().enumerate() {
        if let Some(stack) = stack {
            entries.push(entry_tag(host, index, stack)?);
        }
    }
    let mut belt = belt.clone();
    belt.set(&SizeComponent, i32::from(clamp_size(size))).ok()?;
    belt.set(&ContentsComponent, entries).ok()?;
    Some(belt)
}

// ---------------------------------------------------------------- storage ops

/// Inserts as much of `incoming` as fits; returns what did not fit. `belt` is
/// the stack in hand: nothing is written to the world here.
fn insert_into(
    host: &dyn mod_api::Host,
    belt: &mut ItemStack,
    incoming: ItemStack,
    policy: &Policy,
) -> Option<ItemStack> {
    // `ConfigData.isItemStackAllowed`: nothing the belt refuses ever lands,
    // whatever the path (command, click, a future hopper).
    if incoming.count() == 0 || !allowed(host, &incoming, policy) {
        return Some(incoming);
    }
    let size = belt_size(belt);
    let mut slots = read_slots(host, belt, size);
    let mut leftover = Some(incoming);
    // Up to nine slots and one placement a pass: a generous loop bound.
    for _ in 0..64 {
        let Some(current) = leftover.take() else {
            break;
        };
        let descriptions: Vec<Option<BeltStack>> = slots
            .iter()
            .map(|slot| slot.as_ref().map(|stack| describe(host, stack)))
            .collect();
        match find_insertion(&descriptions, size, &describe(host, &current)) {
            Insertion::Merge { slot, room } => {
                let put = room.min(current.count());
                if let Some(Some(existing)) = slots.get_mut(slot) {
                    let _ = existing.set_count(existing.count() + put);
                }
                leftover = current.shrink(put);
            }
            Insertion::Empty { slot } => {
                let put = current.count().min(max_stack(host, current.item()));
                let split = current.clone().split(put);
                if let (Some(piece), Some(target)) = (split.taken, slots.get_mut(slot)) {
                    *target = Some(piece);
                }
                leftover = current.shrink(put);
            }
            Insertion::Full => {
                leftover = Some(current);
                break;
            }
        }
    }
    if let Some(built) = with_contents(host, belt, size, &slots) {
        *belt = built;
    }
    leftover.filter(|stack| stack.count() > 0)
}

/// The stack belt slot `slot` would give at `count`, without touching the belt:
/// the extraction paths hand it to the player first and remove only what the
/// player actually took.
fn peek_from(
    host: &dyn mod_api::Host,
    belt: &ItemStack,
    slot: usize,
    count: u32,
) -> Option<ItemStack> {
    if count == 0 {
        return None;
    }
    let slots = read_slots(host, belt, belt_size(belt));
    let existing = slots.get(slot)?.as_ref()?;
    let taken = count.min(existing.count());
    (taken > 0)
        .then(|| existing.clone().split(taken).taken)
        .flatten()
}

/// Takes up to `count` out of `slots` at `slot`, answering how many were taken.
fn take_slot(slots: &mut [Option<ItemStack>], slot: usize, count: u32) -> u32 {
    let Some(held) = slots.get_mut(slot) else {
        return 0;
    };
    let Some(existing) = held.as_ref() else {
        return 0;
    };
    let taken = count.min(existing.count());
    if taken == 0 {
        return 0;
    }
    let left = existing.count() - taken;
    match left {
        0 => *held = None,
        _ => {
            if let Some(existing) = held.as_mut() {
                let _ = existing.set_count(left);
            }
        }
    }
    taken
}

/// The first occupied slot, for a sneak extract.
fn first_occupied(host: &dyn mod_api::Host, belt: &ItemStack) -> Option<usize> {
    read_slots(host, belt, belt_size(belt))
        .iter()
        .position(Option::is_some)
}

// --------------------------------------------------------------- game access

/// The inventory slot a player's held stack sits in (`Inventory`'s numbering:
/// the hotbar is 0..9).
fn held_slot(host: &mut dyn ServerHost, player: PlayerRef) -> usize {
    player.selected_slot(&*host).unwrap_or(0)
}

/// A player's stack in one inventory slot, by `Inventory`'s numbering.
fn inventory_stack(host: &mut dyn ServerHost, player: PlayerRef, slot: usize) -> Option<ItemStack> {
    let wanted = u32::try_from(slot).ok()?;
    player
        .inventory_slots(&*host)?
        .into_iter()
        .find(|(index, _)| *index == wanted)
        .map(|(_, stack)| stack)
}

/// Whether the player is sneaking (`Player.isSecondaryUseActive`).
fn sneaking(host: &mut dyn ServerHost, player: PlayerRef) -> bool {
    player.is_secondary_use_active(&*host).unwrap_or(false)
}

/// A player's stack in one hand.
fn hand_item(host: &mut dyn ServerHost, player: PlayerRef, hand: Hand) -> Option<ItemStack> {
    host.living(player.entity())?.hand_item(&*host, hand)
}

/// Writes a player's hand: the game's own equip write, so the client is told as
/// it is for any equip. `false` means the game refused and nothing changed.
fn set_hand(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    hand: Hand,
    stack: Option<ItemStack>,
) -> bool {
    let Some(living) = host.living(player.entity()) else {
        return false;
    };
    matches!(living.set_hand_item(host, hand, stack), Ok(true))
}

/// Where a player's slot is for `ItemPlace`: `inventory_slots` counts the armour
/// as 36..=39 and the off hand as 40, while `ItemPlace::PlayerSlot` wants
/// 100..=103 and `-106`. Only the main inventory (0..=35) shares its number.
fn place_of(slot: u32) -> Option<i32> {
    match slot {
        0..=35 => i32::try_from(slot).ok(),
        40 => Some(-106),
        _ => None,
    }
}

/// Adds `stack` to a player's inventory the way vanilla's `Inventory.add` does
/// (a matching stack with room first, then an empty slot) and answers how many
/// fitted — the caller may only take that much out of the belt. Only the main
/// inventory and the off hand are offered, as the retired glue's order did.
fn give_to_player(host: &mut dyn ServerHost, player: PlayerRef, stack: &ItemStack) -> u32 {
    let Some(handler) = player.entity().capability(host, &ENTITY_ITEMS, ()) else {
        return 0;
    };
    let resource = ItemResource::of(stack);
    let asked = stack.count();
    host.transaction(|host, tx| {
        let mut moved = 0;
        for index in MAIN_SLOTS.chain(std::iter::once(OFF_HAND_ITEM)) {
            if moved >= asked {
                break;
            }
            moved += handler.insert(host, tx, index, &resource, asked - moved);
        }
        Ok::<u32, ()>(moved)
    })
    .unwrap_or(0)
}

/// Takes up to `amount` of `stack` back out of a player's inventory: the undo of
/// a `give_to_player` whose belt write the game refused.
fn take_from_player(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    stack: &ItemStack,
    amount: u32,
) -> u32 {
    let Some(handler) = player.entity().capability(host, &ENTITY_ITEMS, ()) else {
        return 0;
    };
    let resource = ItemResource::of(stack);
    host.transaction(|host, tx| {
        let mut moved = 0;
        for index in MAIN_SLOTS.chain(std::iter::once(OFF_HAND_ITEM)) {
            if moved >= amount {
                break;
            }
            moved += handler.extract(host, tx, index, &resource, amount - moved);
        }
        Ok::<u32, ()>(moved)
    })
    .unwrap_or(0)
}

/// Takes `amount` of `stack` out of one inventory place.
fn extract_place(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    slot: u32,
    stack: &ItemStack,
    amount: u32,
) -> u32 {
    let Some(slot) = place_of(slot) else {
        return 0;
    };
    let place = ItemPlace::PlayerSlot {
        player: player.uuid(),
        slot,
    };
    let resource = ItemResource::of(stack);
    host.transaction(|host, tx| Ok::<u32, ()>(place.extract(host, tx, &resource, amount)))
        .unwrap_or(0)
}

/// Writes a belt's contents into the inventory place the belt sits at: one
/// transaction, so all of it lands or the belt is unchanged.
fn write_at(host: &mut dyn ServerHost, place: &ItemPlace, built: ItemStack) -> bool {
    host.transaction(|host, tx| {
        Ok::<bool, ()>(place.edit(host, tx, move |stack| {
            let size = built.get(&SizeComponent);
            let entries = built.get(&ContentsComponent);
            if let Some(size) = size {
                let _ = stack.set(&SizeComponent, size);
            }
            if let Some(entries) = entries {
                let _ = stack.set(&ContentsComponent, entries);
            }
        }))
    })
    .unwrap_or(false)
}

// ------------------------------------------------------------- menu lifecycle

/// Opens the belt's menu for a player whose belt is `slot` of their inventory:
/// one row listing the belt's contents.
fn open_menu(
    host: &mut dyn ServerHost,
    state: &Mutex<State>,
    player: PlayerRef,
    slot: usize,
) -> bool {
    let Some(belt) = inventory_stack(host, player, slot) else {
        return false;
    };
    if !is_belt(&*host, &belt) {
        return false;
    }
    let size = belt_size(&belt);
    let slots = read_slots(&*host, &belt, size);
    let items = menu_items(size, &slots);
    let Ok(window) = host.open_menu(
        player.uuid(),
        MENU_ROWS,
        Text::literal(TITLE),
        items,
        MenuReplace::CloseFirst,
    ) else {
        return false;
    };
    let Some(window) = window else {
        return false;
    };
    locked(state).open(player.uuid(), OpenBelt { window, slot, size });
    true
}

/// Updates an open menu to its belt's current contents, and closes it when the
/// slot no longer holds the belt.
fn refresh_menu(host: &mut dyn ServerHost, state: &Mutex<State>, uuid: u128, open: OpenBelt) {
    let Some(player) = host.player(uuid) else {
        return;
    };
    let Some(stack) = inventory_stack(host, player, open.slot) else {
        return;
    };
    if !is_belt(&*host, &stack) {
        host.close_menu(uuid);
        locked(state).forget_open(uuid, open.window);
        return;
    }
    let slots = read_slots(&*host, &stack, open.size);
    let _ = host.menu_set_items(uuid, open.window, menu_items(open.size, &slots));
}

/// The menu's items: the belt's own slots first, padded to one row.
fn menu_items(size: u8, slots: &[Option<ItemStack>]) -> Vec<Option<ItemStack>> {
    let mut items = vec![None; MENU_SLOTS];
    for (index, stack) in slots.iter().take(usize::from(size)).enumerate() {
        if index < MENU_SLOTS {
            items[index] = stack.clone();
        }
    }
    items
}

/// The belt slot a menu click names, or `None` for a click on one of the
/// player's inventory slots that follow the belt's own row.
fn belt_slot(slot: i32, size: u8) -> Option<usize> {
    let index = usize::try_from(slot).ok()?;
    (index < usize::from(size)).then_some(index)
}

/// Extracts one belt stack into the acting player's inventory, and only what the
/// inventory actually took: a full inventory must never delete the tool between
/// the belt and the player.
fn extract_into_inventory(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    belt: &ItemStack,
    slot: Option<usize>,
) {
    let Some(index) = slot.or_else(|| first_occupied(&*host, belt)) else {
        return;
    };
    let Some(offered) = peek_from(&*host, belt, index, TAKE_DEFAULT) else {
        return;
    };
    let placed = give_to_player(host, player, &offered);
    if placed == 0 {
        return;
    }
    let size = belt_size(belt);
    let mut slots = read_slots(&*host, belt, size);
    take_slot(&mut slots, index, placed);
    if let Some(built) = with_contents(&*host, belt, size, &slots) {
        set_hand(host, player, Hand::Main, Some(built));
    }
}

// ------------------------------------------------------------------- commands

enum Action {
    Help,
    Info,
    Menu,
    Put { item: String, count: u32 },
    Take { slot: usize, count: u32 },
    Swap,
    Pick { slot: usize },
    Insert,
    Cycle { direction: CycleDirection },
    CreativeTabs,
}

/// The item argument of a `/toolbelt` usage, from the dispatcher's parsed value.
///
/// It is a macro because `uses.json` is a source-text scan: it resolves a bare
/// type name against the SDK surface, so a `CommandArgumentValue::Item(..)`
/// pattern is recorded as a build of the SDK's *content declaration* type `Item`
/// — a type this port never touches — and `fits` then refuses every other build
/// whose `Item` differs. The scan does not expand macros, so this match keeps the
/// compatibility table true without renaming anything on the SDK's side (the
/// precedent is `ports/artifacts`: a local `Config` collided the same way and was
/// renamed). The pattern below is the whole macro's body.
macro_rules! item_argument {
    ($value:expr) => {
        match $value {
            mod_api::CommandArgumentValue::Item(stack) => Some(stack),
            _ => None,
        }
    };
}

/// The action a parsed `/toolbelt` invocation asks for, or `None` when it is not
/// one of the port's usages (the command then falls through untouched).
fn action_of(invocation: &CommandInvocation, host: &dyn mod_api::Host) -> Option<Action> {
    match invocation.literals.get(1).map(String::as_str) {
        Some("info") => Some(Action::Info),
        Some("menu") => Some(Action::Menu),
        Some("swap") => Some(Action::Swap),
        Some("pick") => {
            let slot = match invocation.argument("slot")? {
                CommandArgumentValue::Integer(slot) => usize::try_from(*slot).ok()?,
                _ => return None,
            };
            Some(Action::Pick { slot })
        }
        Some("insert") => Some(Action::Insert),
        Some("creativetabs") => Some(Action::CreativeTabs),
        Some("cycle") => {
            let direction = match invocation.literals.get(2).map(String::as_str) {
                Some("next") => CycleDirection::Next,
                Some("prev") => CycleDirection::Previous,
                _ => return None,
            };
            Some(Action::Cycle { direction })
        }
        Some("help") | None => Some(Action::Help),
        Some("put") => {
            let item = item_argument!(invocation.argument("item")?)?
                .item()
                .id(host);
            let count = match invocation.argument("count") {
                None => 1,
                Some(CommandArgumentValue::Integer(count)) => u32::try_from(*count).unwrap_or(0),
                Some(_) => return None,
            };
            Some(Action::Put { item, count })
        }
        Some("take") => {
            let slot = match invocation.argument("slot")? {
                CommandArgumentValue::Integer(slot) => *slot,
                _ => return None,
            };
            let count = match invocation.argument("count") {
                None => None,
                Some(CommandArgumentValue::Integer(count)) => Some(*count),
                Some(_) => return None,
            };
            let (slot, count) = take_args(slot, count)?;
            Some(Action::Take { slot, count })
        }
        Some(_) => None,
    }
}

/// `/toolbelt take <slot> [count]`: the count defaults to a stack and nothing is
/// taken for a count that is not a positive number.
fn take_args(slot: i32, count: Option<i32>) -> Option<(usize, u32)> {
    let slot = usize::try_from(slot).ok()?;
    let count = match count {
        None => TAKE_DEFAULT,
        Some(count) => u32::try_from(count).ok()?,
    };
    (count > 0).then_some((slot, count))
}

/// The held belt, or `None` when the main hand does not hold one.
fn held_belt(host: &mut dyn ServerHost, player: PlayerRef) -> Option<ItemStack> {
    hand_item(host, player, Hand::Main).filter(|stack| is_belt(&*host, stack))
}

/// `/toolbelt info`: the held belt's size and contents.
fn info_line(host: &mut dyn ServerHost, player: PlayerRef) -> String {
    let Some(belt) = held_belt(host, player) else {
        return "Hold the belt first.".to_owned();
    };
    let size = belt_size(&belt);
    let slots = read_slots(&*host, &belt, size);
    let used = slots.iter().filter(|slot| slot.is_some()).count();
    let contents = slots
        .iter()
        .enumerate()
        .filter_map(|(index, stack)| {
            stack
                .as_ref()
                .map(|stack| format!("{index}:{}({})", stack.item().id(&*host), stack.count()))
        })
        .collect::<Vec<_>>()
        .join(",");
    format!(
        "toolbelt:belt size={size} slots={used}/{} contents=[{contents}]",
        slot_count(size)
    )
}

/// A catalog stack as the creative readback prints it: its item id, with the
/// belt's slot count appended when the stack carries a `belt_size` component
/// (so the plain belt and the probe's nine-slot variant read apart).
fn stack_code(host: &dyn mod_api::Host, stack: &ItemStack) -> String {
    let id = stack.item().id(host);
    match stack.get(&SizeComponent) {
        Some(size) => format!("{id}/{size}"),
        None => id,
    }
}

/// The stack of a registered item by id, or `None` when this world does not
/// have it.
fn item_of(host: &dyn mod_api::Host, id: &str) -> Option<ItemStack> {
    let id = mod_api::Identifier::parse(id).ok()?;
    Some(ItemStack::of(host.item_key(&id)?))
}

/// The first stack of the tools tab's default catalog: the probe's `Remove`
/// target, read before any edit runs.
fn first_tab_stack(host: &dyn mod_api::Host) -> Option<ItemStack> {
    let id = mod_api::Identifier::parse(TOOLS_AND_UTILITIES_TAB).ok()?;
    host.creative_tabs()
        .ok()?
        .tab(&id)?
        .display_items
        .first()
        .cloned()
}

/// `/toolbelt creativetabs`: one `CT ` chat line per fact, so the e2e can
/// assert the default and built catalogs, the tools tab's tail in each, the
/// probe's removed stack, and the search list's counts by parsed value.
/// `horizon-ctl` has no direct creative-catalog command; the search list is
/// read from the built catalog's own `minecraft:search` tab, the server-side
/// form of `ItemsClientHost::creative_search_items`.
fn creative_readback(host: &dyn mod_api::Host) -> Vec<String> {
    let mut lines = Vec::new();
    let default = host.creative_tabs().ok();
    let built = host.built_creative_tabs().ok();
    let tabs = default.as_ref().map_or(0, |tabs| tabs.tabs.len());
    lines.push(format!(
        "CT tabs={tabs} built={}",
        if built.is_some() { "yes" } else { "no" }
    ));
    let belt = item_of(host, BELT_ITEM);
    let belt_tabs = |tabs: &mod_api::CreativeModeTabs| match &belt {
        Some(belt) => {
            let ids: Vec<String> = tabs
                .tabs_showing(belt)
                .map(|tab| tab.id.to_string())
                .collect();
            if ids.is_empty() {
                "none".to_owned()
            } else {
                ids.join(",")
            }
        }
        None => "unknown-item".to_owned(),
    };
    if let Some(tabs) = &default {
        lines.push(format!("CT default-belt={}", belt_tabs(tabs)));
    }
    if let Some(tabs) = &built {
        lines.push(format!("CT built-belt={}", belt_tabs(tabs)));
    }
    if let (Some(default), Some(built), Ok(tab_id)) = (
        &default,
        &built,
        mod_api::Identifier::parse(TOOLS_AND_UTILITIES_TAB),
    ) {
        let codes = |tabs: &mod_api::CreativeModeTabs| -> Vec<String> {
            tabs.tab(&tab_id)
                .map(|tab| {
                    tab.display_items
                        .iter()
                        .map(|stack| stack_code(host, stack))
                        .collect()
                })
                .unwrap_or_default()
        };
        lines.push(format!("CT tail-default={}", tail_of(&codes(default), 2)));
        lines.push(format!("CT tail-built={}", tail_of(&codes(built), 3)));
        if let Some(first) = default
            .tab(&tab_id)
            .and_then(|tab| tab.display_items.first())
        {
            let present = |tabs: &mod_api::CreativeModeTabs| {
                tabs.tab(&tab_id).is_some_and(|tab| {
                    tab.display_items
                        .iter()
                        .any(|stack| stack.is_stackable_with(first))
                })
            };
            lines.push(format!(
                "CT removed={} default={} built={}",
                stack_code(host, first),
                u8::from(present(default)),
                u8::from(present(built))
            ));
        }
    }
    if let (Some(built), Ok(search_id)) = (&built, mod_api::Identifier::parse(SEARCH_TAB)) {
        let items = built
            .tab(&search_id)
            .map(|tab| tab.display_items.as_slice())
            .unwrap_or_default();
        let count = |id: &str| {
            items
                .iter()
                .filter(|stack| stack.item().id(host) == id)
                .count()
        };
        lines.push(format!(
            "CT search total={} belt={} pouch={}",
            items.len(),
            count(BELT_ITEM),
            count(POUCH_ITEM)
        ));
    }
    lines
}

/// `/toolbelt put <item> <count>`: moves the *actual* inventory stacks (damage
/// and components included) into the belt, and only what the belt accepts, so a
/// refused stack goes back and nothing is dropped.
fn put(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    item: &str,
    count: u32,
    state: &Mutex<State>,
) -> String {
    let policy = policy_of(state);
    let Some(belt) = held_belt(host, player) else {
        return "Hold the belt first.".to_owned();
    };
    if count == 0 {
        return "Count must be at least 1.".to_owned();
    }
    let places = player.inventory_slots(&*host).unwrap_or_default();
    let mut belt = belt;
    let mut remaining = count;
    let mut taken: Vec<ItemStack> = Vec::new();
    for (slot, stack) in &places {
        if remaining == 0 {
            break;
        }
        if stack.item().id(&*host) != item || place_of(*slot).is_none() {
            continue;
        }
        let wanted = remaining.min(stack.count());
        let Some(piece) = stack.clone().split(wanted).taken else {
            continue;
        };
        let got = extract_place(host, player, *slot, stack, wanted);
        if got == 0 {
            continue;
        }
        remaining -= got;
        let Some(piece) = piece.split(got).taken else {
            continue;
        };
        taken.push(piece);
    }
    if taken.is_empty() {
        return format!("Carry {item} first.");
    }
    let mut inserted = 0;
    for piece in taken {
        let offered = piece.count();
        match insert_into(&*host, &mut belt, piece, &policy) {
            Some(rest) => {
                // Only what the belt refused goes back: it is exactly what left
                // the player's inventory, whose slots are now free.
                give_to_player(host, player, &rest);
                inserted += offered - rest.count();
            }
            None => inserted += offered,
        }
    }
    if !set_hand(host, player, Hand::Main, Some(belt)) {
        return "The belt could not be saved; nothing was moved.".to_owned();
    }
    if inserted == 0 {
        return format!("The belt does not take {item}.");
    }
    format!("Inserted {inserted} {item}.")
}

/// `/toolbelt take <slot> <count>`: moves a belt slot's stack to the inventory,
/// and only what the inventory actually took leaves the belt.
fn take(host: &mut dyn ServerHost, player: PlayerRef, slot: usize, count: u32) -> String {
    let Some(belt) = held_belt(host, player) else {
        return "Hold the belt first.".to_owned();
    };
    let Some(offered) = peek_from(&*host, &belt, slot, count) else {
        return format!("Belt slot {slot} is empty.");
    };
    let item = offered.item().id(&*host);
    let placed = give_to_player(host, player, &offered);
    if placed == 0 {
        return format!("No room for {item}; it stays in slot {slot}.");
    }
    let size = belt_size(&belt);
    let mut slots = read_slots(&*host, &belt, size);
    take_slot(&mut slots, slot, placed);
    let Some(built) = with_contents(&*host, &belt, size, &slots) else {
        take_from_player(host, player, &offered, placed);
        return "The belt could not be saved; nothing was moved.".to_owned();
    };
    if !set_hand(host, player, Hand::Main, Some(built)) {
        take_from_player(host, player, &offered, placed);
        return "The belt could not be saved; nothing was moved.".to_owned();
    }
    format!("Took {placed} {item} from slot {slot}.")
}

/// `/toolbelt swap slot` (the swap keybind's target) and `/toolbelt pick
/// <slot>` (the radial's): the main-hand stack and belt `slot` trade places
/// under the pure pick rule. The belt is found in the main inventory - a belt
/// in the main hand is the selected slot itself, so it cannot be the swap's
/// other side. The belt write lands first; a refused hand write restores the
/// belt, so the two stacks are never duplicated or lost.
fn swap_with_slot(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    slot: usize,
    state: &Mutex<State>,
) -> String {
    let held_slot = held_slot(host, player);
    let Some((belt_index, belt)) = player
        .inventory_slots(&*host)
        .unwrap_or_default()
        .into_iter()
        .find(|(slot, stack)| {
            *slot as usize != held_slot && place_of(*slot).is_some() && is_belt(&*host, stack)
        })
    else {
        return "No belt in your inventory to swap with.".to_owned();
    };
    let Some(belt_place) = place_of(belt_index) else {
        return "No belt in your inventory to swap with.".to_owned();
    };
    let held = hand_item(host, player, Hand::Main).filter(|stack| stack.count() > 0);
    let size = belt_size(&belt);
    let mut slots = read_slots(&*host, &belt, size);
    if slot >= slots.len() {
        return format!("Belt slot {slot} does not exist.");
    }
    let stored = slots.get(slot).cloned().flatten();
    let held_desc = held.as_ref().map(|stack| describe(host, stack));
    let stored_desc = stored.as_ref().map(|stack| describe(host, stack));
    match pick_decision_with(&policy_of(state), held_desc.as_ref(), stored_desc.as_ref()) {
        SwapDecision::HeldRefused => {
            let item = held
                .as_ref()
                .map_or_else(|| BELT_ITEM.to_owned(), |s| s.item().id(&*host));
            if item == BELT_ITEM {
                "Move the belt off your main hand to swap with it.".to_owned()
            } else {
                format!("The belt does not take {item}.")
            }
        }
        SwapDecision::Nothing => {
            format!("Belt slot {slot} is empty and your hand is empty; nothing to swap.")
        }
        SwapDecision::Exchange => {
            let place = ItemPlace::PlayerSlot {
                player: player.uuid(),
                slot: belt_place,
            };
            if let Some(target) = slots.get_mut(slot) {
                *target = held.clone();
            }
            let Some(built) = with_contents(&*host, &belt, size, &slots) else {
                return "The belt could not be saved; nothing was moved.".to_owned();
            };
            if !write_at(host, &place, built) {
                return "The belt could not be saved; nothing was moved.".to_owned();
            }
            if !set_hand(host, player, Hand::Main, stored.clone()) {
                // The hand refused slot 0's stack: put the belt back as it was.
                let _ = write_at(host, &place, belt);
                return "The belt could not be saved; nothing was moved.".to_owned();
            }
            // Remember the traded slot: a cycle key continues from here.
            locked(state).last_traded.insert(player.uuid(), slot);
            match (&held, &stored) {
                (Some(held), Some(stored)) => format!(
                    "Swapped {} with {} in belt slot {slot}.",
                    held.item().id(&*host),
                    stored.item().id(&*host)
                ),
                (Some(held), None) => {
                    format!("Put {} into belt slot {slot}.", held.item().id(&*host))
                }
                (None, Some(stored)) => {
                    format!("Took {} from belt slot {slot}.", stored.item().id(&*host))
                }
                (None, None) => "Nothing to swap.".to_owned(),
            }
        }
    }
}

/// The belt a swap-family action trades with: the one in the main inventory
/// (not the main hand — the selected slot cannot be the other side), with its
/// inventory index. `None` when the player carries no belt there.
fn find_swap_belt(host: &mut dyn ServerHost, player: PlayerRef) -> Option<(u32, ItemStack)> {
    let held_slot = held_slot(host, player);
    player
        .inventory_slots(&*host)
        .unwrap_or_default()
        .into_iter()
        .find(|(slot, stack)| {
            *slot as usize != held_slot && place_of(*slot).is_some() && is_belt(&*host, stack)
        })
}

/// `/toolbelt insert` (the radial's insert sector, upstream's slot -1): the
/// held stack goes into the first empty belt slot, occupied slots untouched.
/// An empty hand, a refused stack or a full belt moves nothing. The belt
/// write lands first; a refused hand write restores the belt. The landed
/// slot is remembered as the last traded, like a swap's.
fn insert_held(host: &mut dyn ServerHost, player: PlayerRef, state: &Mutex<State>) -> String {
    let Some((belt_index, belt)) = find_swap_belt(host, player) else {
        return "No belt in your inventory to insert into.".to_owned();
    };
    let Some(belt_place) = place_of(belt_index) else {
        return "No belt in your inventory to insert into.".to_owned();
    };
    let held = hand_item(host, player, Hand::Main).filter(|stack| stack.count() > 0);
    let Some(held) = held else {
        return "Your hand is empty; nothing inserted.".to_owned();
    };
    let size = belt_size(&belt);
    let mut slots = read_slots(&*host, &belt, size);
    let occupied: Vec<bool> = slots.iter().map(Option::is_some).collect();
    let Some(target) = insert_target(&occupied) else {
        return "The belt is full; nothing inserted.".to_owned();
    };
    let held_desc = describe(host, &held);
    if pick_decision_with(&policy_of(state), Some(&held_desc), None) == SwapDecision::HeldRefused {
        let item = held.item().id(&*host);
        return if item == BELT_ITEM {
            "Move the belt off your main hand to insert into it.".to_owned()
        } else {
            format!("The belt does not take {item}.")
        };
    }
    let item = held.item().id(&*host);
    if let Some(slot) = slots.get_mut(target) {
        *slot = Some(held);
    }
    let Some(built) = with_contents(&*host, &belt, size, &slots) else {
        return "The belt could not be saved; nothing was moved.".to_owned();
    };
    let place = ItemPlace::PlayerSlot {
        player: player.uuid(),
        slot: belt_place,
    };
    if !write_at(host, &place, built) {
        return "The belt could not be saved; nothing was moved.".to_owned();
    }
    if !set_hand(host, player, Hand::Main, None) {
        let _ = write_at(host, &place, belt);
        return "The belt could not be saved; nothing was moved.".to_owned();
    }
    locked(state).last_traded.insert(player.uuid(), target);
    format!("Inserted {item} into belt slot {target}.")
}

/// `/toolbelt cycle next|prev` (the cycle keys): resolve the next occupied
/// belt slot from the last traded one (wraparound, empty slots skipped) and
/// trade the held stack with it, exactly like a radial pick of that slot.
fn cycle_held(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    state: &Mutex<State>,
    direction: CycleDirection,
) -> String {
    let Some((_, belt)) = find_swap_belt(host, player) else {
        return "No belt in your inventory to cycle.".to_owned();
    };
    let size = belt_size(&belt);
    let slots = read_slots(&*host, &belt, size);
    let occupied: Vec<bool> = slots.iter().map(Option::is_some).collect();
    let current = locked(state).last_traded.get(&player.uuid()).copied();
    let Some(target) = cycle_target(&occupied, current, direction) else {
        return "No occupied belt slot to cycle to.".to_owned();
    };
    swap_with_slot(host, player, target, state)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_main_inventory_and_the_off_hand_are_places_the_belt_touches() {
        assert_eq!(place_of(0), Some(0));
        assert_eq!(place_of(35), Some(35));
        assert_eq!(
            place_of(40),
            Some(-106),
            "the off hand is `-106` in `ItemPlace::PlayerSlot`"
        );
        assert_eq!(place_of(36), None, "feet: the armour is not a belt place");
        assert_eq!(place_of(39), None, "head");
        assert_eq!(place_of(41), None, "past the off hand");
    }

    #[test]
    fn a_menu_click_names_a_belt_slot_only_inside_the_belts_own_row() {
        assert_eq!(belt_slot(0, 2), Some(0));
        assert_eq!(belt_slot(1, 2), Some(1));
        assert_eq!(
            belt_slot(2, 2),
            None,
            "menu slot 2 is the player's first inventory slot, not a belt slot"
        );
        assert_eq!(belt_slot(8, 9), Some(8));
        assert_eq!(belt_slot(9, 9), None);
        assert_eq!(belt_slot(-999, 9), None, "a click outside the menu");
    }

    #[test]
    fn take_defaults_its_count_and_refuses_an_empty_request() {
        assert_eq!(take_args(0, None), Some((0, 64)));
        assert_eq!(take_args(2, Some(1)), Some((2, 1)));
        assert_eq!(take_args(0, Some(0)), None, "taking nothing is nothing");
        assert_eq!(take_args(-1, None), None, "a negative slot is not a slot");
        assert_eq!(take_args(0, Some(-1)), None);
    }

    #[test]
    fn a_physical_click_is_handled_once_across_the_block_and_air_paths() {
        let mut state = State::default();
        assert!(!state.guarded(7), "the first click is not guarded");
        state.guard(7);
        assert!(state.guarded(7), "the same click's second path is refused");
        state.tick();
        assert!(
            state.guarded(7),
            "one tick later the click is still the same physical one"
        );
        state.tick();
        assert!(!state.guarded(7), "two ticks later a new click is handled");
        assert!(
            state.guard.is_empty(),
            "a decayed guard is dropped, so the map does not grow per player"
        );
    }

    #[test]
    fn a_queued_menu_open_is_taken_once() {
        let mut state = State::default();
        state.queue_open(7, 3);
        state.queue_open(7, 4);
        assert_eq!(
            state.take_pending().get(&7),
            Some(&4),
            "the last click wins"
        );
        assert!(
            state.take_pending().is_empty(),
            "and it is only opened once"
        );
    }

    #[test]
    fn forgetting_a_menu_keeps_the_one_another_window_opened() {
        let mut state = State::default();
        state.open(
            7,
            OpenBelt {
                window: 12,
                slot: 3,
                size: 2,
            },
        );
        state.forget_open(7, 11);
        assert_eq!(
            state.open_of(7).map(|open| open.window),
            Some(12),
            "a close for another window does not forget this menu"
        );
        state.forget_open(7, 12);
        assert!(state.open_of(7).is_none());
    }

    #[test]
    fn a_radial_pick_or_close_is_taken_once_by_the_client_tick() {
        let mut state = State::default();
        assert_eq!(
            state.take_radial_action(),
            None,
            "nothing queued, nothing sent"
        );
        state.radial_pick = Some(1);
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::Pick(1)),
            "a sector press queues that slot's pick"
        );
        assert_eq!(
            state.take_radial_action(),
            None,
            "and it is only sent once (the tick that closes the wheel)"
        );
        state.radial_close = true;
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::Close),
            "a press outside the ring queues a close with no pick"
        );
        state.radial_pick = Some(1);
        state.forget_radial();
        assert_eq!(
            state.take_radial_action(),
            None,
            "a wheel closed by Escape forgets its queued pick"
        );
    }

    #[test]
    fn a_key_release_queues_the_slot0_tap_once() {
        let mut state = State::default();
        assert_eq!(
            state.take_radial_action(),
            None,
            "nothing queued, nothing sent"
        );
        state.queue_radial_tap();
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::TapSwap),
            "letting the open key go with no sector picked keeps the slot-0 tap"
        );
        assert_eq!(
            state.take_radial_action(),
            None,
            "and the tap is only sent once (the tick that closes the wheel)"
        );
        state.queue_radial_tap();
        state.radial_pick = Some(1);
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::Pick(1)),
            "a sector pick queued in the same tick wins over the tap"
        );
        state.queue_radial_tap();
        state.forget_radial();
        assert_eq!(
            state.take_radial_action(),
            None,
            "a wheel closed by Escape forgets its queued tap"
        );
    }

    #[test]
    fn a_cycle_key_queues_its_exchange_once_and_loses_to_a_sector_pick() {
        let mut state = State::default();
        state.queue_radial_cycle(RadialAction::CycleNext);
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::CycleNext),
            "a cycle press queues the next-occupied exchange"
        );
        assert_eq!(
            state.take_radial_action(),
            None,
            "and it is only sent once (the tick that closes the wheel)"
        );
        state.queue_radial_cycle(RadialAction::CyclePrev);
        state.radial_insert = true;
        assert_eq!(
            state.take_radial_action(),
            Some(RadialAction::Insert),
            "an insert sector press queued in the same tick wins over the cycle"
        );
        state.queue_radial_cycle(RadialAction::CycleNext);
        state.forget_radial();
        assert_eq!(
            state.take_radial_action(),
            None,
            "a wheel closed by Escape forgets its queued cycle"
        );
    }

    #[test]
    fn the_last_traded_slot_is_remembered_per_player() {
        let mut state = State::default();
        state.last_traded.insert(7, 2);
        state.last_traded.insert(9, 0);
        assert_eq!(state.last_traded.get(&7), Some(&2));
        assert_eq!(state.last_traded.get(&9), Some(&0));
        state.forget_radial();
        assert_eq!(
            state.last_traded.get(&7),
            Some(&2),
            "closing the wheel does not forget where a later cycle continues from"
        );
    }
}
