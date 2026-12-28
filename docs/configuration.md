# Configuration

Every setting hyprglaze reads, the CLI, running on several monitors, audio
capture, and the AI buddy's credentials. The [README](../README.md#configuration)
has the short version.

## Config file

`~/.config/hypr/hyprglaze.toml`:

```toml
# Effects: none, particles, windowglow, concentric, fluid, starfield,
#          visualizer, milkdrop, glitch, buddy, ai-buddy, tide, fire, swarm,
#          voltaic, moire, ivy, whorl, weft, crystal, fur, amorphous, laser,
#          flux, coral, cellbloom, orbs, memphis, darkwave, skein, dither, snow
effect = "fluid"
theme = "Rosé Pine"
# output = "DP-1"     # monitor to render on; default is the focused one
# output_wait = 60    # seconds to wait for a removed output to come back before
#                     # exiting non-zero; 0 = forever (the default when unpinned)
# transparent_background = false  # true: draw over transparency so a wallpaper
#                                 # layer behind hyprglaze shows through

[laser]
# corner  = "bottom-left"  # first emitter: bottom-left, bottom-right, top-left, top-right
# beams   = 2              # 2 adds a second beam from the opposite corner
# falloff = 0.82           # intensity kept at each bounce
# width   = 1.6            # beam core radius in px
# color   = 2              # first beam's theme slot (1-16, the color_NN numbers)
# color2  = 5              # second beam's theme slot
# smoke   = 0.6            # drifting smoke the beams light up; 0 = none
# speckle = 0.6            # laser speckle on scattered light; 0 = none
# music   = true           # the first beam resonates with the lows, the second
#                          # with the highs; bass kicks fire pulses down the first
# react   = 1.0            # strength of the music response
# sink    = "..."          # PulseAudio monitor source (auto-detected by default)

[amorphous]
# size     = 1.0        # blob radius multiplier
# speed    = 1.0        # wobble and drift rate multiplier
# opacity  = 0.55       # front layer over back: 1.0 is opaque, 0 fully tinted
# music    = true       # loudness loosens surface tension; each lobe rides a band
# sink     = "..."      # PulseAudio monitor source (auto-detected by default)
# front    = 2          # fixed layer colors: a theme slot (1-16, the color_NN numbers
# back     = "#C4A7E7"  # in themes.json) or a hex string; omit either to roll it

[fur]
# spacing = 15.0      # follicle spacing in px; much finer shimmers and reads as noise
# length  = 30.0      # hair length in px (up to 200); longer hair lies further over
# brightness = 1.0
# music   = true      # bass shivers the coat

[crystal]
# dispersion = 1.0    # prismatic colour split through the shards
# brightness = 1.0    # overall level
# music   = true      # energy turns the light sweep; beats ripple across the faces

# fluid reads only `music` (default true) and `sink`.

[windowglow]
# grain   = 0.5       # film grain amplitude, 0-2; 0 disables
# music   = true      # bass and energy swell the glow, treble quickens the grain

[weft]
# scale   = 26.0      # base stripe wavelength in px (8-120)
# reach   = 1.0       # window halo radius multiplier (0.3-3)
# grain   = 1.0       # grain amplitude, 0-2
# music   = true      # the audio waveform threads through the fringes

[whorl]
# Cyclic cellular automaton: N states in a ring, a cell advances when enough
# neighbours already hold the next state; it self-organises into spirals.
# cell_px   = 10.0    # grid cell size in px (4-64)
# states    = 16      # states in the ring (3-32)
# threshold = 3       # neighbours needed to advance (1-12)
# range     = 2       # neighbourhood radius (1-3); range 2 + threshold 3 sustains spirals
# sim_hz    = 14.0    # automaton ticks per second (1-60)
# trail     = 2.5     # phosphor trail behind a wavefront, in ticks (1-20)
# warmup    = 140     # ticks run before the first frame, so it starts organised
# stir      = false   # the cursor injects a cycling state, seeding new spirals
# stir_radius = 2.2   # stir brush radius in cells
# wall_inset  = 2.0   # px inset before window edges become walls
# accent    = 1       # phosphor colours: theme slots (-1 = foreground); waves
# accent2   = 2       #   from the two halves of the ring trade between them
# music     = true    # each band gates its part of the ring; kicks surge it
# kick_threshold = 1.0  # kick detector strictness; higher = fewer kicks
# misconverge = 1.5   # CRT filter: RGB misconvergence in px
# halation  = 0.6     # CRT filter: glow bleeding around bright fronts
# vignette  = 0.22    # CRT filter: edge darkening
# scanbar   = 0.05    # CRT filter: rolling scan bar strength

[transition]
duration = 0.25
# fade_in = 1.0                 # seconds to fade in from the theme background on
#                               # launch and when the surface is rebuilt; 0 disables

# Workspace switches slide the effect field, mirroring Hyprland's own
# workspace animation (direction, duration, and easing are detected from
# `hyprctl animations` at startup and on config reload). Overrides:
# workspace_slide = "auto"      # auto | horizontal | vertical | none
# workspace_duration = 0.0      # seconds; 0 = auto (bezier easing only)
# workspace_spring = ""         # "mass,stiffness,dampening" (Hyprland does
#                               # not expose spring parameters over IPC, so a
#                               # custom hl.curve spring must be mirrored here)

# Window moves and resizes replay Hyprland's own `windowsMove` animation
# (Hyprland reports only where a window is going, so the curve is detected
# and mirrored), and interactive drags are followed exactly. A spring curve
# needs its parameters mirrored, as for workspaces:
# window_spring = ""            # "mass,stiffness,dampening"

[cursor]
smoothing = 0.0       # extra lag on the cursor; 0 = none (it is sampled every frame)

[geometry]
smoothing = 0.0       # extra lag on top of the mirrored animation; 0 = none

[particles]
count = 60            # balls (max 150)
damping = 0.999       # per-1/30s velocity retention (air drag)
pop_threshold = 50    # ball-ball impact speed that bursts a ball, px per 1/30s

[buddy]
scale = 2.0
sprite = "sprites/buddy.png"
ai_cooldown = 5.0
max_calls_per_minute = 6

[tide]
start_hour = 6.0      # hour at which the tide is empty
end_hour   = 24.0     # hour at which the tide is full

[fire]
height = 1.0          # flame height multiplier (0.3-3.0); the focused window burns taller
smoke = 1.0           # how much smoke the flames give off (0 for none, up to 3.0)
floor = 1.0           # flames along the bottom of the screen (0 for none, up to 1.5)
glow = 1.0            # light the fire throws on its surroundings (0 for none, up to 3.0)

[voltaic]
arc_rate = 1.0        # ambient strike frequency multiplier
# music = true        # beats drive discharges; false = no capture, ambient arcs only
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[moire]
count = 60            # wave sources / orbiting bodies (max 60)
fuzz = true           # ring-grating moire field; false = comet dots + trails
wavelength = 100.0    # px between wave crests
grating = 4           # thin rings drawn per wavelength (1-12); more = finer moire
# music = true        # bands swell the bodies, kicks pulse the field
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[flux]
lines = 36            # field lines leaving each pole (4-64)
compass = true        # the cursor is a compass needle that follows the field
music = true          # pulses quicken and flash with the music
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[coral]
scale = 70            # width of one fold and its gap, in px (24-400)
speed = 1.0           # growth pace (0.1-8)
drift = 1.0           # how fast the growth habits and the ebbs wander (0 = still)
cursor = true         # the cursor draws seed as it moves
music = true          # bass swells the folds, pulses of light run along them and flare on kicks
# sink = "..."        # PulseAudio monitor source (auto-detected by default)
# map = true          # diagnostic: feed rate along x, kill rate along y (Pearson's map)

[cellbloom]
size = 1.0            # how big a full grown cell is (0.6-2.5); smaller means more of them, up to 512
speed = 1.0           # pace of the culture's life: feeding, growth, division, starving (0 = still, up to 4)
color = 5             # the cells' color, as a palette slot: the accent fur uses (-1 = the foreground)
lens = 1.0            # how much of the microscope shows: out-of-focus dust on the glass, and grain
                      #   (0 = a clean view, up to 3)
light = "focus"       # where the lamp is: "focus" = behind the focused window, fading over to the next
                      #   when focus moves; "cursor" = carried by the cursor; "fixed" = off the upper left
music = true          # loud music quickens the culture and feeds it; each beat sets a few full-grown cells
                      #   dividing; each cell's light drifts slowly with its own band. Nothing blinks
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[orbs]
size = 1.0            # how big the spheres are (0.7-1.4)
speed = 1.0           # how fast the field slides toward the eye (0 = still, up to 6)
key = 5               # the lamp's color, as a palette slot, paled toward the foreground (-1 = the foreground)
fill = 4              # the color of the dim light in the shadows, as a palette slot
blur = 1.0            # how shallow the focus is: soft outlines near and far (0 = everything sharp, up to 3)
grain = 1.0           # film grain over the picture (0 = none, up to 3)
light = "focus"       # where the lamp is: "focus" = behind the focused window, fading over to the next
                      #   when focus moves; "cursor" = carried by the cursor; "fixed" = off to the right
music = true          # each sphere swells a little with its own band; a loud passage quickens the slide
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[memphis]
size = 1.0            # how big the shapes are (0.6-1.6); smaller means more of them
speed = 1.0           # how fast the sheets of shapes drift (0 = still, up to 6)
ink = 5               # the color of the shapes, as a palette slot (-1 = the foreground)
paper = -1            # the color behind them, as a palette slot (-1 = the background)
tint = 0.24           # how much of the ink is mixed into the paper (0 = plain paper, up to 1)
music = true          # each dot field swells and each zigzag stretches with its own band; a loud
                      #   passage quickens the drift
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[darkwave]
size = 1.0            # how far apart the lamps are (0.5-3); 1 is sixty rows up the screen
speed = 1.0           # how fast the swell drifts and the lamps change (0 = still, up to 6)
color = 0.45          # the share of lamps that wake in a theme color rather than white (0-1)
glow = 1.0            # how strong the halos round the brightest lamps are (0 = none, up to 3)
music = true          # each color has a band of the spectrum to itself (red lowest, then yellow, green,
                      #   cyan, blue, magenta) and its lamps wake while that band is loud; white lamps keep
                      #   to the swell; each beat pushes the swell forward
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[skein]
size = 1.0            # how far the lobes stand off the middle (0.4-1.8)
speed = 1.0           # how fast the waves travel (0 = still, up to 6)
lines = 1.0           # how many lines a ribbon has: 1 is 28 in one and 20 in the other (0.3-2.5)
width = 1.0           # how thick a line is: 1 is an eighth of a percent of the screen's height (0.3-4)
from = 5              # the color at the left, as a palette slot (-1 = the foreground)
to = 4                # the color at the right, as a palette slot
pale = 0.25           # how far both colors are paled toward the foreground (0-1)
music = true          # each wave swells with its own band (the bass heavily, the top quickly), and the
                      #   top bands run fine ripples along the edges
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[dither]
size = 1.0            # how big a cell of the dither is (0.5-8); 1 is 4 px on a 4K screen
dot = 0.5             # how much of its cell a dot fills (0.2-1); a pixel is always left clear either side
reach = 1.0           # how far out the halo goes (0.3-24); 1 is a sixtieth of the screen's height
ragged = 1.0          # how irregular the halo's edge is (0-1.5): it swells out in lobes and is pinched in
                      #   between; 0 = an even band
lobe = 1.0            # how long those lobes are along the frame (0.2-10); 1 is a thirtieth of the screen's height
chaos = 1.0           # how wild it is (0-3): how far the dots are thrown about as they fly to a newly
                      #   focused window, and how far moving or resizing a window shakes its halo loose;
                      #   0 = straight flights, and a halo that follows its window exactly
speed = 1.0           # how fast the dots fly on a focus change (0.3-4)
round = 0.0           # the dots' corners: 0 = squares, 1 = discs
from = 5              # the color against the window's frame, as a palette slot (-1 = the foreground)
to = 4                # the color at the fringe, as a palette slot
music = true          # the tone swells and more dots light: the ring against the frame with the bass,
                      #   each ring out with the next band up, the fringe with the top
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[snow]
amount = 1.0          # how many flakes are falling (0-4)
wind = 1.0            # how hard the breeze blows (-4 to 4); negative blows right to left
rate = 1.0            # how fast snow piles up (0.05-50); 1 whitens a window's top in about a minute
depth = 1.0           # how deep it lies before it settles as fast as it falls (0.1-4); 1 is about 36 px at 4K
size = 1.0            # how big the flakes are (0.3-3)
crystals = 0.3        # the share of near flakes drawn as six-armed crystals (0-1)
bokeh = 1.0           # how many big out-of-focus flakes drift by nearest the eye (0 = none, up to 4)
lamps = 1.0           # how much warm light the windows throw on the snow round them (0 = unlit, up to 3)
color = -1            # the snow's color, as a palette slot (-1 = the foreground)
music = true          # a loud passage quickens the wind and thickens the fall
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[glitch]
lines = 720           # feedback loop's video resolution in lines (120-2160); fewer = chunkier
# music = true        # music speeds the bends up and kicks throw extra ones in
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[ivy]
growth = 1.0          # plant pace multiplier (growth and leaf lifetimes)
brightness = 1.0      # foliage glow multiplier
# music = true        # the garden breathes with the slow envelopes
# sink = "..."        # PulseAudio monitor source (auto-detected by default)

[swarm]
count = 4000          # starlings (max 8192)
speed = 300.0         # cruise speed, px/s on a 1440-line screen
roost = true          # in quiet the flock comes down to roost on window tops, then flies again
# music = true        # bass draws the flock tight, kicks send a wave through it, sound keeps it up
# sink = "..."        # PulseAudio monitor source (auto-detected by default)
```

## CLI

```
hyprglaze --effect fire --theme "Rosé Pine"
hyprglaze --output DP-1           # render on a specific monitor
hyprglaze --transparent-background true  # let a wallpaper layer behind show through
hyprglaze --list-effects          # list available effects
hyprglaze --list-themes           # list available themes
hyprglaze --set-theme "Nord"      # persist a theme to the config file (hot-reloads)
hyprglaze --help                  # full flag reference
```

From source: substitute `zig build run --` for `hyprglaze`.

## Transparent background

Set `transparent_background = true` globally, in a `[monitor."NAME"]` or
`[workspace.N]` block, or with `--transparent-background true` to let another
background layer show through the parts of the screen where the shader has no
effect. The effect still draws at full strength where it has coverage; the
`none` effect leaves the whole background clear. Leave it `false` (the default)
to draw the opaque theme background.

hyprglaze uses the wlr-layer-shell background layer, like most wallpaper
providers. Make sure the wallpaper provider is mapped below hyprglaze — for
example, start hyprpaper, awww or mpvpaper before hyprglaze in `hyprland.lua`.
On Hyprland 0.57.2, equal-order background surfaces are drawn in map order,
the later one on top. To make the result independent of startup order, use a
layer rule:

```lua
hl.layer_rule({ name = "hyprglaze-over-wallpaper", match = { namespace = "^hyprglaze$" }, order = -1 })
```

Hyprland sorts layers by `order` descending and draws lower values later (on
top), so `order = -1` puts hyprglaze in front of wallpaper providers left at
the default `order = 0`.

## Per-monitor and per-workspace overrides

`[monitor."NAME"]` and `[workspace.N]` blocks override global settings for one
output or workspace. Both are optional and can be used together; a field a
block does not set is inherited from the next lower-precedence scope instead
of being reset.

```toml
theme = "Rosé Pine"

[monitor."*"]                    # defaults for every monitor
transparent_background = true

[monitor."DP-1"]                 # overrides the wildcard for this output
effect = "snow"
theme = "Nord"

[workspace.2]
effects = ["fire", "particles"]
effect_order = "ascending"
effect_interval = 120

[workspace.3]
effect = "none"
```

Supported keys in monitor and workspace blocks:

| Key | Value | Meaning |
|-----|-------|---------|
| `effect` | Effect name or list of names | Effect to render. A single name renders one effect; a list acts as an effect rotation list. |
| `effects` | List of effect names | Effect rotation list. If both `effect` and `effects` are present in the same block, `effects` takes precedence. |
| `shader` | Path | Explicit fragment shader, overriding the effect's default shader. |
| `theme` | Theme name | Palette to use instead of the global theme. |
| `transparent_background` | `true` / `false` | Whether the shader draws over transparency or over its own opaque theme background. |
| `effect_order` | String | Rotation order (see below). |
| `effect_interval` | Seconds or `[min, max]` | Delay between rotation steps. `0` disables rotation; a `[min, max]` pair picks a random delay in that range for each step. |

### Table names and aliases

The canonical spellings are `[monitor."NAME"]` and `[workspace.N]`. For
compatibility, the parser also accepts `[monitors."NAME"]`,
`[output."NAME"]`, `[outputs."NAME"]`, and `[workspaces.N]`. Wildcard defaults
are supported as `[monitor."*"]` and `[output."*"]`.

Aliases are merged field by field, with later entries winning over earlier
ones:

- **Monitors:** `[monitor."*"]` → `[output."*"]` → `[monitor."NAME"]` →
  `[monitors."NAME"]` → `[output."NAME"]` → `[outputs."NAME"]`.
- **Workspaces:** `[workspaces.N]` → `[workspace.N]` (the canonical
  `[workspace.N]` wins on conflicting fields).

### Precedence

From highest to lowest, the effective settings for a monitor and workspace are:

```
CLI > [workspace.N] > named monitor block > wildcard monitor block > global
```

The same ordering applies to rotation lists, `effect_order`, and
`effect_interval`. Each workspace also keeps its own rotation position, so
switching away and back resumes that workspace's sequence. Effect-specific
parameter sections (`[particles]`, `[snow]`, etc.) remain global; monitor and
workspace blocks only override the keys listed above.

Rotation orders are matched case-insensitively:

- `default` and `random`: random order without immediate repeats (`default` is
  an alias for `random`).
- `random-shuffle` (alias `shuffle`): a deterministic shuffled full cycle.
- `ascending` (aliases include `asc`, `sequential`, `in-order`, `ordered`):
  walks the list in the order written.
- `descending` (aliases `desc`, `reverse`): walks the list in reverse order.

An unknown order falls back to `random`. `--effect`/`--effects` on the command
line override configured effect lists; when both flags are given, the last one
wins, and `--effects ""` selects `none`.

## Multiple monitors

Without `--output` the layer lands on the monitor that has focus at
startup. Name one explicitly with `--output` (or `output = "..."` in the
config) using the names from `hyprctl monitors -j | jq -r '.[].name'`. An
unknown name is an error listing the outputs that do exist, rather than a
silent fall back to the wrong screen. Changing it needs a restart (the
surface is bound to its output when it is created), so a live config reload
logs a warning instead of pretending to apply.

For a layer on every monitor, run one instance per monitor, from
`hyprland.lua`:

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("hyprglaze --output DP-1 &")
    hl.exec_cmd("hyprglaze --output HDMI-A-1 &")
end)
```

A templated systemd unit is packaged as well:

```
systemctl --user enable --now hyprglaze@DP-1 hyprglaze@HDMI-A-1
```

but it is `WantedBy=graphical-session.target`, which only something like uwsm
reaches. If Hyprland is started directly, from a display manager or a
`start-hyprland` script, that target is never activated, so the units run once
because of `--now` and are gone after the next login. Use the `exec_cmd` form
there.

When a monitor goes away (a power cycle, a mode change, an unplug) the daemon
keeps running: it drops its surface, waits for the output to come back, and
rebuilds on the same connection, fading in as if launched. An unpinned
instance waits indefinitely and, if a different monitor becomes the focused
one meanwhile, moves there. A pinned instance waits only for its own output,
for `output_wait` seconds (default 60), then exits non-zero so the unit's
`Restart=on-failure` brings it back later. Launched bare from `exec_cmd`
nothing supervises that exit, so either set `output_wait = 0` or wrap the
launch in a loop:

```lua
hl.exec_cmd("sh -c 'while :; do hyprglaze --output DP-1; sleep 5; done' &")
```

Each instance tracks only its own monitor's windows and cursor, and its
effects see coordinates relative to that monitor. They share a single Lua
watcher inside Hyprland (one 16ms timer no matter how many instances run),
so the compositor-side cost does not grow as you add screens. Don't enable
`hyprglaze.service` alongside `hyprglaze@.service` for the same screen; both
would render on it.

## Audio effects

Effects that react to sound (visualizer, milkdrop, starfield, and others marked audio-reactive in the README) capture system audio via PipeWire/PulseAudio. The output monitor is auto-detected. Effects that only use music to modulate themselves accept `music = false`, which skips capture entirely and gives their quiet look. To use a different sink:

```toml
[visualizer]
sink = "alsa_output.pci-0000_00_1f.3.analog-stereo"
```

`milkdrop` reads the same section, plus its own keys:

```toml
[visualizer]
cycle = 24.0          # average seconds per preset before blending to the next
# preset = "tunnel"   # pin one: kaleido-bloom, tunnel, liquid, galaxy, lissajous,
                      #   starburst, fountain, ripples, window-frames, polygons, plasma-storm
scale = 0.5           # feedback loop resolution relative to the screen (0.25-1)
```

`starfield` reads it too:

```toml
[visualizer]
stars = 2500          # stars in flight (100-4000)
jumps = true          # occasional hyperspace jumps
```

List available sinks with `pactl list short sinks`.

## AI buddy (AWS Bedrock)

The `ai-buddy` effect uses Claude Haiku via AWS Bedrock for decision-making. Create `~/.config/hypr/hyprglaze-aws.env`:

```
AWS_ACCESS_KEY_ID=your-access-key
AWS_SECRET_ACCESS_KEY=your-secret-key
AWS_DEFAULT_REGION=us-east-1
```

Requires the `aws` CLI and model access enabled for `us.anthropic.claude-haiku-4-5-20251001-v1:0` in Bedrock.
