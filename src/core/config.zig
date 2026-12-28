const std = @import("std");
const toml = @import("toml");
const iohelp = @import("io_helper.zig");
const workspace_slide = @import("workspace_slide.zig");

const log = std.log.scoped(.config);

/// Workspace-slide override. `auto` mirrors whatever animation is
/// detected from Hyprland; the rest force an axis or disable sliding.
pub const WorkspaceSlideOverride = enum { auto, horizontal, vertical, none };

pub const RotationOrder = enum { default, random, random_shuffle, ascending, descending };

pub const Interval = struct {
    min_s: f32 = 0,
    max_s: f32 = 0,

    pub fn enabled(self: Interval) bool {
        return self.max_s > 0;
    }

    pub fn pick(self: Interval, rand: std.Random) f32 {
        if (!self.enabled()) return 0;
        const minv = @max(0, self.min_s);
        const maxv = @max(minv, self.max_s);
        if (maxv <= minv) return maxv;
        return minv + rand.float(f32) * (maxv - minv);
    }
};

/// Generic key-value params for effects to read from their config section.
/// Avoids coupling effects to the Config struct.
pub const EffectParams = struct {
    table: ?toml.Table,

    pub fn getFloat(self: EffectParams, key: []const u8, default: f32) f32 {
        if (self.table) |t| {
            if (t.get(key)) |val| {
                return switch (val) {
                    .float => @floatCast(val.float),
                    .integer => @floatFromInt(val.integer),
                    else => default,
                };
            }
        }
        return default;
    }

    pub fn getInt(self: EffectParams, key: []const u8, default: i64) i64 {
        if (self.table) |t| {
            if (t.get(key)) |val| {
                return switch (val) {
                    .integer => val.integer,
                    else => default,
                };
            }
        }
        return default;
    }

    /// Returns a string value from the section, or `default` if missing.
    ///
    /// LIFETIME: the returned slice points into `Config.raw_arena` (the
    /// arena owned by the parent Config). It is invalidated by the next
    /// `reloadConfig` in the main loop. **Consume immediately** — pass it
    /// to a function that copies it (e.g. `Texture.loadFromFile`,
    /// `bufPrint`). Do NOT store it on a Context struct that survives
    /// across frames; that's a use-after-free waiting to happen.
    pub fn getString(self: EffectParams, key: []const u8, default: ?[]const u8) ?[]const u8 {
        if (self.table) |t| {
            if (t.get(key)) |val| {
                return switch (val) {
                    .string => val.string,
                    else => default,
                };
            }
        }
        return default;
    }

    pub fn getBool(self: EffectParams, key: []const u8, default: bool) bool {
        if (self.table) |t| {
            if (t.get(key)) |val| {
                return switch (val) {
                    .boolean => val.boolean,
                    else => default,
                };
            }
        }
        return default;
    }

    pub const empty = EffectParams{ .table = null };
};

pub const CliOverrides = struct {
    effect: ?[]const u8 = null,
    shader: ?[]const u8 = null,
    shader_dir: ?[]const u8 = null,
    sprite_dir: ?[]const u8 = null,
    theme: ?[]const u8 = null,
    transparent_background: ?bool = null,
    effects: ?[][]u8 = null,
    effect_order: ?RotationOrder = null,
    effect_interval: ?Interval = null,
};

pub const Config = struct {
    effect: []const u8,
    shader: []const u8,
    shader_dir: ?[]const u8 = null,
    sprite_dir: ?[]const u8 = null,
    theme: ?[]const u8,
    transparent_background: bool = false,
    effects: [][]u8 = &.{},
    effect_order: RotationOrder = .random,
    effect_interval: Interval = .{},
    cli: CliOverrides = .{},
    /// `output` — name of the monitor to render on, as reported by
    /// `hyprctl monitors`. null = the focused monitor at startup. Bound when
    /// the layer surface is created, so a change needs a restart.
    output: ?[]const u8,
    /// `output_wait` — seconds to wait for the output to come back after it
    /// is removed (a monitor power cycle, a mode change) before giving up
    /// and exiting non-zero. 0 = wait forever. Default 60 when `output` is
    /// set (a pinned instance has a supervisor that restarts it), 0
    /// otherwise (an unpinned one usually does not).
    output_wait: f32,
    /// Whether `output_wait` was written in the file. The default depends
    /// on `output`, which `--output` can set after parsing.
    output_wait_set: bool,
    transition_duration: f32,
    /// `[transition] fade_in` — seconds to fade in from the theme
    /// background on launch and whenever the surface is rebuilt (a
    /// reconnect, a lost context, the output coming back). 0 disables.
    fade_in: f32,
    cursor_smoothing: f32,
    geometry_smoothing: f32,
    /// `[transition] workspace_slide` — axis override, default auto.
    workspace_slide: WorkspaceSlideOverride,
    /// `[transition] workspace_duration` — seconds; 0 = auto (detected
    /// from Hyprland's animation speed). Bezier easing only.
    workspace_duration: f32,
    /// `[transition] workspace_spring = "mass,stiffness,dampening"` —
    /// mirrors a custom `hl.curve` spring (Hyprland does not expose
    /// spring parameters over IPC). null = hyprutils defaults.
    workspace_spring: ?workspace_slide.Spring,
    /// `[transition] window_spring = "mass,stiffness,dampening"` — the
    /// same mirror for the spring on Hyprland's window move animation.
    window_spring: ?workspace_slide.Spring,
    config_path: []const u8,

    /// Arena that owns every string slice inside `raw_table` (and hence
    /// every slice returned by `EffectParams.getString`). Freed in
    /// `Config.deinit`, which means a `reloadConfig` swap invalidates all
    /// outstanding string slices borrowed from this Config.
    raw_arena: ?std.heap.ArenaAllocator = null,
    /// Top-level TOML table. Effect params are read out of it lazily via
    /// `effectParams(cfg, "<section>")`. Slices into nested string values
    /// live in `raw_arena` — see the lifetime warning on
    /// `EffectParams.getString`.
    raw_table: ?toml.Table = null,
};

pub fn load(allocator: std.mem.Allocator, path: []const u8) !Config {
    const expanded = try expandHome(allocator, path);
    defer allocator.free(expanded);

    const data = iohelp.readFileAlloc(allocator, expanded, 1024 * 1024) catch |err| {
        log.err("failed to read config '{s}': {}", .{ expanded, err });
        return err;
    };
    defer allocator.free(data);

    return parse(allocator, data, path);
}

fn parseStringOrArray(allocator: std.mem.Allocator, v: toml.Value, key: []const u8) !?[][]u8 {
    switch (v) {
        .string => |str| {
            const one = try allocator.alloc([]u8, 1);
            errdefer allocator.free(one);
            one[0] = try allocator.dupe(u8, str);
            return one;
        },
        .array => |arr| {
            var list: std.ArrayList([]u8) = .empty;
            errdefer { for (list.items) |x| allocator.free(x); list.deinit(allocator); }
            var skipped_non_string = false;
            for (arr.items) |item| {
                if (item != .string) {
                    skipped_non_string = true;
                    continue;
                }
                const duped = try allocator.dupe(u8, item.string);
                list.append(allocator, duped) catch |err| {
                    allocator.free(duped);
                    return err;
                };
            }
            if (skipped_non_string)
                log.warn("config key '{s}' contains non-string entries — ignoring them", .{key});
            if (list.items.len == 0) return &.{};
            return try list.toOwnedSlice(allocator);
        },
        else => {
            log.warn("config key '{s}' must be a string or array of strings — ignoring it", .{key});
            return null;
        },
    }
}

fn freeStringList(allocator: std.mem.Allocator, list: [][]u8) void {
    for (list) |x| allocator.free(x);
    if (list.len > 0) allocator.free(list);
}

fn parseInterval(v: toml.Value) Interval {
    switch (v) {
        .integer => |i| { const s: f32 = @floatFromInt(i); return .{ .min_s = s, .max_s = s }; },
        .float => |f| { const s: f32 = @floatCast(f); return .{ .min_s = s, .max_s = s }; },
        .array => |arr| {
            if (arr.items.len >= 2) {
                const a: f32 = switch (arr.items[0]) { .integer => |i| @floatFromInt(i), .float => |f| @floatCast(f), else => 0 };
                const b: f32 = switch (arr.items[1]) { .integer => |i| @floatFromInt(i), .float => |f| @floatCast(f), else => 0 };
                return .{ .min_s = @max(0, @min(a, b)), .max_s = @max(0, @max(a, b)) };
            }
            if (arr.items.len == 1) {
                const a: f32 = switch (arr.items[0]) { .integer => |i| @floatFromInt(i), .float => |f| @floatCast(f), else => 0 };
                return .{ .min_s = @max(0, a), .max_s = @max(0, a) };
            }
            return .{};
        },
        else => return .{},
    }
}

fn parseIntervalField(t: toml.Table, key: []const u8) Interval {
    const v = t.get(key) orelse return .{};
    return parseInterval(v);
}

pub fn parseOrderStr(s: []const u8) RotationOrder {
    if (std.ascii.eqlIgnoreCase(s, "default")) return .default;
    if (std.ascii.eqlIgnoreCase(s, "random")) return .random;
    if (std.ascii.eqlIgnoreCase(s, "random-shuffle") or std.ascii.eqlIgnoreCase(s, "shuffle")) return .random_shuffle;
    if (std.ascii.eqlIgnoreCase(s, "ascending") or std.ascii.eqlIgnoreCase(s, "asc") or std.ascii.eqlIgnoreCase(s, "sequential") or std.ascii.eqlIgnoreCase(s, "sequence") or std.ascii.eqlIgnoreCase(s, "in-order") or std.ascii.eqlIgnoreCase(s, "ordered") or std.ascii.eqlIgnoreCase(s, "order") or std.ascii.eqlIgnoreCase(s, "alphabetical"))
        return .ascending;
    if (std.ascii.eqlIgnoreCase(s, "descending") or std.ascii.eqlIgnoreCase(s, "desc") or std.ascii.eqlIgnoreCase(s, "reverse"))
        return .descending;
    return .random;
}

fn parseOrder(v: toml.Value) RotationOrder {
    if (v != .string) return .random;
    return parseOrderStr(v.string);
}

fn parseOrderField(t: toml.Table, key: []const u8, default: RotationOrder) RotationOrder {
    const v = t.get(key) orelse return default;
    return parseOrder(v);
}

pub fn parse(allocator: std.mem.Allocator, data: []const u8, source_path: []const u8) !Config {
    // Parse as generic Table to retain all sections
    var parser = toml.Parser(toml.Table).init(allocator);
    defer parser.deinit();

    const result = parser.parseString(data) catch |err| {
        if (parser.error_info) |info| {
            switch (info) {
                .parse => |pos| log.warn("TOML parse error at line {d} (pos {d})", .{ pos.line, pos.pos }),
                .struct_mapping => log.warn("TOML struct mapping error", .{}),
                // Only raised under Options.disallow_unknown_fields, which we
                // leave off: parsing into a generic Table has no fields to miss.
                .unknown_fields => |uf| log.warn("TOML unknown keys: {d}", .{uf.keys.len}),
            }
        }
        return err;
    };
    // Don't deinit result on success — we keep the arena alive for effect
    // params (Config.raw_arena owns it from here).
    errdefer result.deinit();

    const t = result.value;

    // Effect: string or array. `effects` key takes precedence if present.
    var effect_items: [][]u8 = &.{};
    errdefer freeStringList(allocator, effect_items);
    const effect_name: []const u8 = blk: {
        if (t.get("effects")) |v| {
            if (try parseStringOrArray(allocator, v, "effects")) |list| {
                effect_items = list;
                if (effect_items.len > 0) break :blk effect_items[0];
            }
        }
        if (t.get("effect")) |v| {
            switch (v) {
                .string => |str| break :blk str,
                .array => {
                    if (effect_items.len == 0) {
                        if (try parseStringOrArray(allocator, v, "effect")) |list| effect_items = list;
                    }
                    if (effect_items.len > 0) break :blk effect_items[0];
                    break :blk "none";
                },
                else => {
                    log.warn("config key 'effect' must be a string or array of strings — ignoring it", .{});
                    break :blk "none";
                },
            }
        }
        break :blk "none";
    };

    const shader_str = if (t.get("shader")) |v| (if (v == .string) v.string else "") else "";
    const theme_str = if (t.get("theme")) |v| (if (v == .string) v.string else null) else null;
    // Unlike the keys above, a wrong-typed `output` is not silently ignored:
    // falling back to "the focused monitor" would put two instances driven
    // from the same config template onto the same screen, and the adjacent
    // failure — a well-formed name that matches nothing — is already fatal.
    // Warn so the two paths do not give opposite diagnostics for one key.
    const output_str = if (t.get("output")) |v| blk: {
        if (v == .string) break :blk v.string;
        log.warn("config key 'output' must be a quoted string — ignoring it", .{});
        break :blk null;
    } else null;

    const output_wait = if (t.get("output_wait")) |v| switch (v) {
        .float => |f| @as(f32, @floatCast(f)),
        .integer => |i| @as(f32, @floatFromInt(i)),
        else => defaultOutputWait(output_str),
    } else defaultOutputWait(output_str);

    // Read core sections
    const transition_params = effectParamsFromTable(t, "transition");
    const cursor_params = effectParamsFromTable(t, "cursor");
    const geometry_params = effectParamsFromTable(t, "geometry");

    const effect_dup = try allocator.dupe(u8, effect_name);
    errdefer allocator.free(effect_dup);
    const shader_dup = try allocator.dupe(u8, shader_str);
    errdefer allocator.free(shader_dup);

    const effect_order = parseOrderField(t, "effect_order", .random);
    const effect_interval = parseIntervalField(t, "effect_interval");
    const transparent_background = if (t.get("transparent_background")) |v| (if (v == .boolean) v.boolean else false) else false;
    const shader_dir_str = if (t.get("shader_dir")) |v| (if (v == .string) v.string else null) else null;
    const sprite_dir_str = if (t.get("sprite_dir")) |v| (if (v == .string) v.string else null) else null;

    const theme_dup = if (theme_str) |ts| try allocator.dupe(u8, ts) else null;
    errdefer if (theme_dup) |td| allocator.free(td);
    const output_dup = if (output_str) |os| try allocator.dupe(u8, os) else null;
    errdefer if (output_dup) |od| allocator.free(od);
    const shader_dir_dup = if (shader_dir_str) |sd| try expandHome(allocator, sd) else null;
    errdefer if (shader_dir_dup) |sd| allocator.free(sd);
    const sprite_dir_dup = if (sprite_dir_str) |sd| try expandHome(allocator, sd) else null;
    errdefer if (sprite_dir_dup) |sd| allocator.free(sd);

    return .{
        .effect = effect_dup,
        .shader = shader_dup,
        .shader_dir = shader_dir_dup,
        .sprite_dir = sprite_dir_dup,
        .theme = theme_dup,
        .transparent_background = transparent_background,
        .effects = effect_items,
        .effect_order = effect_order,
        .effect_interval = effect_interval,
        .output = output_dup,
        .output_wait = @max(0.0, output_wait),
        .output_wait_set = t.get("output_wait") != null,
        .transition_duration = transition_params.getFloat("duration", 0.3),
        .fade_in = @max(0.0, transition_params.getFloat("fade_in", 1.0)),
        .cursor_smoothing = cursor_params.getFloat("smoothing", 0.0),
        .geometry_smoothing = geometry_params.getFloat("smoothing", 0.0),
        .workspace_slide = parseSlideOverride(transition_params.getString("workspace_slide", null)),
        .workspace_duration = transition_params.getFloat("workspace_duration", 0),
        .workspace_spring = parseSpring(transition_params.getString("workspace_spring", null)),
        .window_spring = parseSpring(transition_params.getString("window_spring", null)),
        .config_path = try allocator.dupe(u8, source_path),
        .raw_arena = result.arena,
        .raw_table = t,
    };
}

pub fn defaultOutputWait(output: ?[]const u8) f32 {
    return if (output != null) 60.0 else 0.0;
}

fn parseSlideOverride(value: ?[]const u8) WorkspaceSlideOverride {
    const s = value orelse return .auto;
    return std.meta.stringToEnum(WorkspaceSlideOverride, s) orelse {
        log.warn("unknown workspace_slide '{s}' — using auto", .{s});
        return .auto;
    };
}

/// "mass,stiffness,dampening" → Spring; anything malformed → null.
fn parseSpring(value: ?[]const u8) ?workspace_slide.Spring {
    const s = std.mem.trim(u8, value orelse return null, " \t");
    if (s.len == 0) return null;
    var it = std.mem.splitScalar(u8, s, ',');
    const mass = parseSpringField(it.next()) orelse return warnSpring(s);
    const stiffness = parseSpringField(it.next()) orelse return warnSpring(s);
    const damping = parseSpringField(it.next()) orelse return warnSpring(s);
    if (it.next() != null) return warnSpring(s);
    return .{ .mass = mass, .stiffness = stiffness, .damping = damping };
}

fn parseSpringField(field: ?[]const u8) ?f32 {
    const f = std.mem.trim(u8, field orelse return null, " \t");
    const v = std.fmt.parseFloat(f32, f) catch return null;
    if (!std.math.isFinite(v) or v <= 0) return null;
    return v;
}

fn warnSpring(s: []const u8) ?workspace_slide.Spring {
    log.warn("invalid spring '{s}' (want \"mass,stiffness,dampening\") — using defaults", .{s});
    return null;
}

/// Get effect-specific params from a TOML section by name
pub fn effectParams(cfg: *const Config, section: []const u8) EffectParams {
    return effectParamsFromTable(cfg.raw_table, section);
}

fn effectParamsFromTable(table: ?toml.Table, section: []const u8) EffectParams {
    if (table) |t| {
        if (t.get(section)) |val| {
            return switch (val) {
                .table => EffectParams{ .table = val.table.* },
                else => EffectParams.empty,
            };
        }
    }
    return EffectParams.empty;
}

pub const WorkspaceOverride = struct {
    effect: ?[]const u8 = null,
    shader: ?[]const u8 = null,
    theme: ?[]const u8 = null,
    transparent_background: ?bool = null,
};

pub const RotationConfig = struct {
    effects: []const []const u8 = &.{},
    effect_order: RotationOrder = .random,
    effect_interval: Interval = .{},
};

/// Borrow string values from a TOML table. Returns null when the key has an
/// unsupported type so a malformed override does not wipe an inherited list.
fn collectStringOrArrayFromTable(allocator: std.mem.Allocator, t: toml.Table, key: []const u8) !?[]const []const u8 {
    const v = t.get(key) orelse return null;
    switch (v) {
        .string => |str| {
            const one = try allocator.alloc([]const u8, 1);
            one[0] = str;
            return one;
        },
        .array => |arr| {
            var list: std.ArrayList([]const u8) = .empty;
            errdefer list.deinit(allocator);
            for (arr.items) |item| {
                if (item != .string) continue;
                try list.append(allocator, item.string);
            }
            if (list.items.len == 0) return &.{};
            return try list.toOwnedSlice(allocator);
        },
        else => {
            log.warn("config key '{s}' must be a string or array of strings — ignoring it", .{key});
            return null;
        },
    }
}

fn applyRotationTable(out: *RotationConfig, allocator: std.mem.Allocator, t: toml.Table) !void {
    if (t.get("effects") != null or t.get("effect") != null) {
        const key: []const u8 = if (t.get("effects") != null) "effects" else "effect";
        if (try collectStringOrArrayFromTable(allocator, t, key)) |list| {
            if (out.effects.len > 0) allocator.free(out.effects);
            out.effects = list;
        }
    }
    if (t.get("effect_order")) |v| out.effect_order = parseOrder(v);
    if (t.get("effect_interval")) |v| out.effect_interval = parseInterval(v);
}

pub fn workspaceRotationForMonitor(cfg: *const Config, allocator: std.mem.Allocator, monitor_name: ?[]const u8, ws_id: i64) !RotationConfig {
    var out = RotationConfig{
        .effects = &.{},
        .effect_order = cfg.effect_order,
        .effect_interval = cfg.effect_interval,
    };
    // Any failure below must release the partial RotationConfig; callers do
    // not have a value to clean up when this function returns an error.
    errdefer freeRotationConfig(allocator, &out);

    if (cfg.effects.len > 0) {
        const tmp = try allocator.alloc([]const u8, cfg.effects.len);
        for (cfg.effects, 0..) |e, i| tmp[i] = e;
        out.effects = tmp;
    } else {
        const tmp = try allocator.alloc([]const u8, 1);
        tmp[0] = cfg.effect;
        out.effects = tmp;
    }

    const root = cfg.raw_table orelse return out;
    // Wildcard defaults first, specific monitor blocks on top.
    if (namedTable(root, "monitor", "*")) |t| try applyRotationTable(&out, allocator, t);
    if (namedTable(root, "output", "*")) |t| try applyRotationTable(&out, allocator, t);
    if (monitor_name) |name| {
        if (namedTable(root, "monitor", name)) |t| try applyRotationTable(&out, allocator, t);
        if (namedTable(root, "monitors", name)) |t| try applyRotationTable(&out, allocator, t);
        if (namedTable(root, "output", name)) |t| try applyRotationTable(&out, allocator, t);
        if (namedTable(root, "outputs", name)) |t| try applyRotationTable(&out, allocator, t);
    }

    var id_buf: [16]u8 = undefined;
    const id_str = std.fmt.bufPrint(&id_buf, "{d}", .{ws_id}) catch return out;
    // `[workspace.N]` is the canonical block and wins over the
    // `[workspaces.N]` alias, matching `workspaceOverride`.
    if (namedTable(root, "workspaces", id_str)) |t| try applyRotationTable(&out, allocator, t);
    if (namedTable(root, "workspace", id_str)) |t| try applyRotationTable(&out, allocator, t);

    // CLI overrides (highest precedence). Allocate the replacement before
    // freeing the old slice so a failed allocation leaves `out` intact for
    // freeRotationConfig's deferred cleanup.
    const cli = cfg.cli;
    if (cli.effects) |es| {
        if (es.len == 0) {
            if (out.effects.len > 0) allocator.free(out.effects);
            out.effects = &.{};
        } else {
            const tmp = try allocator.alloc([]const u8, es.len);
            for (es, 0..) |e, i| tmp[i] = e;
            if (out.effects.len > 0) allocator.free(out.effects);
            out.effects = tmp;
        }
    } else if (cli.effect) |e| {
        const tmp = try allocator.alloc([]const u8, 1);
        tmp[0] = e;
        if (out.effects.len > 0) allocator.free(out.effects);
        out.effects = tmp;
    }
    if (cli.effect_order) |v| out.effect_order = v;
    if (cli.effect_interval) |v| out.effect_interval = v;

    return out;
}

pub fn workspaceRotation(cfg: *const Config, allocator: std.mem.Allocator, ws_id: i64) !RotationConfig {
    return workspaceRotationForMonitor(cfg, allocator, null, ws_id);
}

pub fn freeRotationConfig(allocator: std.mem.Allocator, rc: *RotationConfig) void {
    if (rc.effects.len > 0) allocator.free(rc.effects);
    rc.* = .{};
}

/// Resolve per-workspace overrides. Supports `[workspace.<id>]` or
/// `[workspaces.<id>]` tables with optional `effect`, `shader`, `theme` keys.
pub fn workspaceIds(cfg: *const Config, allocator: std.mem.Allocator) ![]i64 {
    var list: std.ArrayList(i64) = .empty;
    errdefer list.deinit(allocator);
    const root = cfg.raw_table orelse return try list.toOwnedSlice(allocator);
    for ([_][]const u8{ "workspace", "workspaces" }) |section| {
        const sec = root.get(section) orelse continue;
        if (sec != .table) continue;
        var it = sec.table.*.iterator();
        while (it.next()) |entry| {
            const id = std.fmt.parseInt(i64, entry.key_ptr.*, 10) catch continue;
            if (std.mem.indexOfScalar(i64, list.items, id) != null) continue;
            try list.append(allocator, id);
        }
    }
    std.mem.sort(i64, list.items, {}, std.sort.asc(i64));
    return try list.toOwnedSlice(allocator);
}

fn getStrAny(tab: toml.Table, key: []const u8) ?[]const u8 {
    const val = tab.get(key) orelse return null;
    return switch (val) {
        .string => val.string,
        .array => |arr| {
            if (arr.items.len > 0 and arr.items[0] == .string) return arr.items[0].string;
            return null;
        },
        else => null,
    };
}
fn getBoolAny(tab: toml.Table, key: []const u8) ?bool {
    const val = tab.get(key) orelse return null;
    return if (val == .boolean) val.boolean else null;
}

fn overrideFromTable(t: toml.Table) WorkspaceOverride {
    return .{
        // Match top-level parsing and `applyRotationTable`: `effects` is the
        // canonical key when both are present, with `effect` as fallback.
        .effect = getStrAny(t, "effects") orelse getStrAny(t, "effect"),
        .shader = getStrAny(t, "shader"),
        .theme = getStrAny(t, "theme"),
        .transparent_background = getBoolAny(t, "transparent_background"),
    };
}

fn namedTable(root: toml.Table, section: []const u8, name: []const u8) ?toml.Table {
    const sec = root.get(section) orelse return null;
    if (sec != .table) return null;
    const entry = sec.table.*.get(name) orelse return null;
    if (entry != .table) return null;
    return entry.table.*;
}

fn mergeOverride(base: WorkspaceOverride, overlay: WorkspaceOverride) WorkspaceOverride {
    return .{
        .effect = overlay.effect orelse base.effect,
        .shader = overlay.shader orelse base.shader,
        .theme = overlay.theme orelse base.theme,
        .transparent_background = overlay.transparent_background orelse base.transparent_background,
    };
}

pub fn monitorOverride(cfg: *const Config, monitor_name: ?[]const u8) WorkspaceOverride {
    const root = cfg.raw_table orelse return .{};
    // Wildcard blocks act as per-monitor defaults; named blocks override
    // individual fields on top of them.
    var out: WorkspaceOverride = .{};
    if (namedTable(root, "monitor", "*")) |t| out = mergeOverride(out, overrideFromTable(t));
    if (namedTable(root, "output", "*")) |t| out = mergeOverride(out, overrideFromTable(t));
    if (monitor_name) |name| {
        if (namedTable(root, "monitor", name)) |t| out = mergeOverride(out, overrideFromTable(t));
        if (namedTable(root, "monitors", name)) |t| out = mergeOverride(out, overrideFromTable(t));
        if (namedTable(root, "output", name)) |t| out = mergeOverride(out, overrideFromTable(t));
        if (namedTable(root, "outputs", name)) |t| out = mergeOverride(out, overrideFromTable(t));
    }
    return out;
}

pub fn workspaceOverride(cfg: *const Config, ws_id: i64) WorkspaceOverride {
    const root = cfg.raw_table orelse return .{};
    var id_buf: [16]u8 = undefined;
    const id_str = std.fmt.bufPrint(&id_buf, "{d}", .{ws_id}) catch return .{};

    // Merge both aliases field by field; canonical `[workspace.N]` wins.
    var out: WorkspaceOverride = .{};
    if (namedTable(root, "workspaces", id_str)) |t| out = mergeOverride(out, overrideFromTable(t));
    if (namedTable(root, "workspace", id_str)) |t| out = mergeOverride(out, overrideFromTable(t));
    return out;
}

/// Effective values for a workspace (falls back to global config).
pub const EffectiveConfig = struct {
    effect: []const u8,
    shader: []const u8,
    theme: ?[]const u8,
    transparent_background: bool,
};

pub fn effectiveForMonitorWorkspace(cfg: *const Config, monitor_name: ?[]const u8, ws_id: i64) EffectiveConfig {
    const mon = monitorOverride(cfg, monitor_name);
    const ws = workspaceOverride(cfg, ws_id);
    const cli = cfg.cli;
    const effect: []const u8 = if (cli.effects) |es|
        (if (es.len > 0) es[0] else "none")
    else if (cli.effect) |e|
        e
    else
        ws.effect orelse mon.effect orelse cfg.effect;
    return .{
        .effect = effect,
        .shader = cli.shader orelse ws.shader orelse mon.shader orelse cfg.shader,
        .theme = cli.theme orelse ws.theme orelse mon.theme orelse cfg.theme,
        .transparent_background = cli.transparent_background orelse ws.transparent_background orelse mon.transparent_background orelse cfg.transparent_background,
    };
}

pub fn effectiveForWorkspace(cfg: *const Config, ws_id: i64) EffectiveConfig {
    return effectiveForMonitorWorkspace(cfg, null, ws_id);
}

pub fn deinit(self: *Config, allocator: std.mem.Allocator) void {
    allocator.free(self.effect);
    if (self.shader.len > 0) allocator.free(self.shader);
    if (self.shader_dir) |s| allocator.free(s);
    if (self.sprite_dir) |s| allocator.free(s);
    if (self.theme) |t2| allocator.free(t2);
    for (self.effects) |it| allocator.free(it);
    if (self.effects.len > 0) allocator.free(self.effects);
    if (self.cli.effect) |v| allocator.free(v);
    if (self.cli.shader) |v| allocator.free(v);
    if (self.cli.shader_dir) |v| allocator.free(v);
    if (self.cli.sprite_dir) |v| allocator.free(v);
    if (self.cli.theme) |v| allocator.free(v);
    if (self.cli.effects) |es| {
        for (es) |x| allocator.free(x);
        if (es.len > 0) allocator.free(es);
    }
    if (self.output) |o| allocator.free(o);
    allocator.free(self.config_path);
    if (self.raw_arena) |*arena| arena.deinit();
}

pub fn expandHome(allocator: std.mem.Allocator, path: []const u8) ![]const u8 {
    // Only expand `~/...` or a lone `~` — a `~user/...` path would
    // otherwise silently become `$HOMEuser/...`.
    if (std.mem.eql(u8, path, "~") or std.mem.startsWith(u8, path, "~/")) {
        const home_z = std.c.getenv("HOME") orelse return error.NoHomeDir;
        const home = std.mem.span(home_z);
        return std.fmt.allocPrint(allocator, "{s}{s}", .{ home, path[1..] });
    }
    return allocator.dupe(u8, path);
}

/// Surgically replace (or insert) the top-level `theme = "..."` line in the
/// config file, preserving everything else verbatim. If the config doesn't
/// exist, it's created with just the theme line. Written atomically via
/// temp-file + rename so a running daemon either sees the old or new content.
pub fn setTheme(allocator: std.mem.Allocator, config_path: []const u8, new_theme: []const u8) !void {
    const contents: []u8 = iohelp.readFileAlloc(allocator, config_path, 1024 * 1024) catch |err| switch (err) {
        error.FileNotFound => try allocator.alloc(u8, 0),
        else => return err,
    };
    defer allocator.free(contents);

    // Locate existing top-level `theme = ...` (skip lines inside [section]s).
    var theme_start: ?usize = null;
    var theme_end: usize = 0;
    {
        var pos: usize = 0;
        var in_section = false;
        while (pos <= contents.len) {
            const end = std.mem.indexOfScalarPos(u8, contents, pos, '\n') orelse contents.len;
            const trimmed = std.mem.trim(u8, contents[pos..end], " \t\r");
            if (trimmed.len > 0 and trimmed[0] == '[') in_section = true;
            if (!in_section and isThemeLine(trimmed)) {
                theme_start = pos;
                theme_end = end;
                break;
            }
            if (end == contents.len) break;
            pos = end + 1;
        }
    }

    const line = try std.fmt.allocPrint(allocator, "theme = \"{s}\"", .{new_theme});
    defer allocator.free(line);

    const out = if (theme_start) |s| blk: {
        const total = s + line.len + (contents.len - theme_end);
        const buf = try allocator.alloc(u8, total);
        @memcpy(buf[0..s], contents[0..s]);
        @memcpy(buf[s .. s + line.len], line);
        @memcpy(buf[s + line.len ..], contents[theme_end..]);
        break :blk buf;
    } else blk: {
        const total = line.len + 1 + contents.len;
        const buf = try allocator.alloc(u8, total);
        @memcpy(buf[0..line.len], line);
        buf[line.len] = '\n';
        @memcpy(buf[line.len + 1 ..], contents);
        break :blk buf;
    };
    defer allocator.free(out);

    if (std.fs.path.dirname(config_path)) |dir| try iohelp.makePath(dir);

    // Atomic write
    const tmp = try std.fmt.allocPrint(allocator, "{s}.tmp", .{config_path});
    defer allocator.free(tmp);
    try iohelp.writeFile(tmp, out);
    try iohelp.rename(tmp, config_path);
}

fn isThemeLine(trimmed: []const u8) bool {
    if (trimmed.len < 6 or !std.mem.startsWith(u8, trimmed, "theme")) return false;
    const rest = std.mem.trimStart(u8, trimmed[5..], " \t");
    return rest.len > 0 and rest[0] == '=';
}

test "isThemeLine matches theme assignments only" {
    try std.testing.expect(isThemeLine("theme = \"Nord\""));
    try std.testing.expect(isThemeLine("theme=\"Nord\""));
    try std.testing.expect(isThemeLine("theme \t= x"));
    try std.testing.expect(!isThemeLine("theme"));
    try std.testing.expect(!isThemeLine("themes = 3"));
    try std.testing.expect(!isThemeLine("# theme = \"Nord\""));
    try std.testing.expect(!isThemeLine("effect = \"fire\""));
}

pub fn resolveConfigPath(allocator: std.mem.Allocator) ![]const u8 {
    if (std.c.getenv("XDG_CONFIG_HOME")) |config_home_z| {
        const config_home = std.mem.span(config_home_z);
        const path = try std.fmt.allocPrint(allocator, "{s}/hypr/hyprglaze.toml", .{config_home});
        if (iohelp.exists(path)) return path;
        allocator.free(path);
    }
    if (std.c.getenv("HOME")) |home_z| {
        const home = std.mem.span(home_z);
        const path = try std.fmt.allocPrint(allocator, "{s}/.config/hypr/hyprglaze.toml", .{home});
        if (iohelp.exists(path)) return path;
        allocator.free(path);
    }
    return error.ConfigNotFound;
}

test "parse minimal config" {
    const src =
        \\effect = "particles"
        \\shader = "shaders/particles.frag"
        \\theme = "rose-pine"
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/test.toml");
    defer deinit(&cfg, std.testing.allocator);

    try std.testing.expectEqualStrings("particles", cfg.effect);
    try std.testing.expectEqualStrings("shaders/particles.frag", cfg.shader);
    try std.testing.expect(cfg.theme != null);
    try std.testing.expectEqualStrings("rose-pine", cfg.theme.?);
    try std.testing.expectEqualStrings("/tmp/test.toml", cfg.config_path);
}

test "parse config with no theme uses null" {
    const src = "effect = \"windowglow\"\n";
    var cfg = try parse(std.testing.allocator, src, "/tmp/x.toml");
    defer deinit(&cfg, std.testing.allocator);

    try std.testing.expectEqualStrings("windowglow", cfg.effect);
    try std.testing.expect(cfg.theme == null);
    try std.testing.expectEqualStrings("", cfg.shader);
}

test "parse config defaults when fields missing" {
    const src = "";
    var cfg = try parse(std.testing.allocator, src, "/tmp/empty.toml");
    defer deinit(&cfg, std.testing.allocator);

    try std.testing.expectEqualStrings("none", cfg.effect);
    try std.testing.expectEqual(@as(usize, 0), cfg.effects.len);
    try std.testing.expect(!cfg.transparent_background);
    try std.testing.expectApproxEqAbs(@as(f32, 0.3), cfg.transition_duration, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), cfg.fade_in, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0.0), cfg.cursor_smoothing, 0.001);
    try std.testing.expectEqual(WorkspaceSlideOverride.auto, cfg.workspace_slide);
    try std.testing.expectEqual(@as(f32, 0), cfg.workspace_duration);
    try std.testing.expectEqual(@as(?workspace_slide.Spring, null), cfg.workspace_spring);
    // Unpinned: wait for the output forever.
    try std.testing.expectEqual(@as(f32, 0), cfg.output_wait);
}

test "output_wait defaults to 60 for a pinned instance and parses either number form" {
    var pinned = try parse(std.testing.allocator, "output = \"DP-1\"\n", "/tmp/p.toml");
    defer deinit(&pinned, std.testing.allocator);
    try std.testing.expectEqual(@as(f32, 60), pinned.output_wait);

    var explicit = try parse(std.testing.allocator, "output = \"DP-1\"\noutput_wait = 7.5\n", "/tmp/e.toml");
    defer deinit(&explicit, std.testing.allocator);
    try std.testing.expectApproxEqAbs(@as(f32, 7.5), explicit.output_wait, 0.001);

    var whole = try parse(std.testing.allocator, "output_wait = 30\n", "/tmp/w.toml");
    defer deinit(&whole, std.testing.allocator);
    try std.testing.expectEqual(@as(f32, 30), whole.output_wait);
}

test "parse workspace slide overrides" {
    // Suppress the intentional bad-value warnings on a green run.
    std.testing.log_level = .err;
    defer std.testing.log_level = .warn;

    const src =
        \\[transition]
        \\workspace_slide = "none"
        \\workspace_duration = 0.6
        \\workspace_spring = "1, 71.26, 15.83"
        \\fade_in = 0.4
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/ws.toml");
    defer deinit(&cfg, std.testing.allocator);

    try std.testing.expectEqual(WorkspaceSlideOverride.none, cfg.workspace_slide);
    try std.testing.expectApproxEqAbs(@as(f32, 0.4), cfg.fade_in, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0.6), cfg.workspace_duration, 0.001);
    const sp = cfg.workspace_spring.?;
    try std.testing.expectApproxEqAbs(@as(f32, 71.26), sp.stiffness, 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 15.83), sp.damping, 0.001);

    // Unknown mode and malformed springs degrade, not fail.
    try std.testing.expectEqual(WorkspaceSlideOverride.auto, parseSlideOverride("diagonal"));
    try std.testing.expectEqual(@as(?workspace_slide.Spring, null), parseSpring("1,2"));
    try std.testing.expectEqual(@as(?workspace_slide.Spring, null), parseSpring("a,b,c"));
    try std.testing.expectEqual(@as(?workspace_slide.Spring, null), parseSpring("1,-5,3"));
    try std.testing.expectEqual(@as(?workspace_slide.Spring, null), parseSpring("1,2,3,4"));
}

test "parse invalid toml returns error" {
    // The parse failure logs a warning by design; suppress it so the build
    // runner doesn't echo a misleading "failed command:" on a green run.
    std.testing.log_level = .err;
    defer std.testing.log_level = .warn;

    const src = "this is = = not valid\n";
    const result = parse(std.testing.allocator, src, "/tmp/bad.toml");
    try std.testing.expectError(error.UnexpectedToken, result);
}

test "effectParams reads section values" {
    const src =
        \\effect = "particles"
        \\[particles]
        \\count = 100
        \\speed = 0.5
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/e.toml");
    defer deinit(&cfg, std.testing.allocator);

    const params = effectParams(&cfg, "particles");
    try std.testing.expectEqual(@as(i64, 100), params.getInt("count", 0));
    try std.testing.expectApproxEqAbs(@as(f32, 0.5), params.getFloat("speed", 0.0), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 1.23), params.getFloat("missing", 1.23), 0.001);
}

test "expandHome leaves absolute paths alone" {
    const out = try expandHome(std.testing.allocator, "/etc/foo");
    defer std.testing.allocator.free(out);
    try std.testing.expectEqualStrings("/etc/foo", out);
}

test "parse empty config uses defaults" {
    var cfg = try parse(std.testing.allocator, "", "/tmp/test.toml");
    defer deinit(&cfg, std.testing.allocator);
    try std.testing.expectEqualStrings("none", cfg.effect);
}

test "parse effect rotation options" {
    const src =
        \\effects = ["snow", "fire"]
        \\effect_interval = 30
        \\effect_order = "sequential"
        \\transparent_background = true
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/rot.toml");
    defer deinit(&cfg, std.testing.allocator);

    try std.testing.expectEqualStrings("snow", cfg.effect);
    try std.testing.expectEqual(@as(usize, 2), cfg.effects.len);
    try std.testing.expectEqualStrings("fire", cfg.effects[1]);
    try std.testing.expectApproxEqAbs(@as(f32, 30), cfg.effect_interval.min_s, 0.001);
    try std.testing.expectEqual(RotationOrder.ascending, cfg.effect_order);
    try std.testing.expect(cfg.transparent_background);
}

test "invalid top-level effect keys warn and fall back to the other key" {
    const src =
        \\effects = 42
        \\effect = "snow"
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/bad_effect.toml");
    defer deinit(&cfg, std.testing.allocator);
    try std.testing.expectEqualStrings("snow", cfg.effect);
    try std.testing.expectEqual(@as(usize, 0), cfg.effects.len);

    var cfg2 = try parse(std.testing.allocator, "effect = 42\n", "/tmp/bad_effect2.toml");
    defer deinit(&cfg2, std.testing.allocator);
    try std.testing.expectEqualStrings("none", cfg2.effect);
    try std.testing.expectEqual(@as(usize, 0), cfg2.effects.len);

    var cfg3 = try parse(std.testing.allocator, "effect = [\"fire\", \"snow\"]\n", "/tmp/bad_effect3.toml");
    defer deinit(&cfg3, std.testing.allocator);
    try std.testing.expectEqualStrings("fire", cfg3.effect);
    try std.testing.expectEqual(@as(usize, 2), cfg3.effects.len);
}

test "monitor wildcard defaults, named monitor and workspace precedence" {
    const src =
        \\[monitor."*"]
        \\effect = "fire"
        \\transparent_background = false
        \\
        \\[monitor."DP-1"]
        \\theme = "nord"
        \\
        \\[workspace.2]
        \\effect = "snow"
        \\transparent_background = true
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/prec.toml");
    defer deinit(&cfg, std.testing.allocator);

    const mon = monitorOverride(&cfg, "DP-1");
    try std.testing.expectEqualStrings("nord", mon.theme.?);
    try std.testing.expectEqual(false, mon.transparent_background.?);

    const eff = effectiveForMonitorWorkspace(&cfg, "DP-1", 2);
    try std.testing.expectEqualStrings("snow", eff.effect);
    try std.testing.expectEqualStrings("nord", eff.theme.?);
    try std.testing.expect(eff.transparent_background);

    var rc = try workspaceRotationForMonitor(&cfg, std.testing.allocator, "DP-1", 2);
    defer freeRotationConfig(std.testing.allocator, &rc);
    try std.testing.expectEqual(@as(usize, 1), rc.effects.len);
    try std.testing.expectEqualStrings("snow", rc.effects[0]);
}

test "CLI overrides beat workspace and monitor config" {
    const src =
        \\effects = ["snow", "fire"]
        \\
        \\[monitor."DP-1"]
        \\theme = "nord"
        \\
        \\[workspace.1]
        \\effect = "coral"
        \\transparent_background = false
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/cli.toml");
    defer deinit(&cfg, std.testing.allocator);

    cfg.cli.effect = try std.testing.allocator.dupe(u8, "fluid");
    cfg.cli.transparent_background = true;

    const eff = effectiveForMonitorWorkspace(&cfg, "DP-1", 1);
    try std.testing.expectEqualStrings("fluid", eff.effect);
    try std.testing.expectEqualStrings("nord", eff.theme.?);
    try std.testing.expect(eff.transparent_background);

    var rc = try workspaceRotationForMonitor(&cfg, std.testing.allocator, "DP-1", 1);
    defer freeRotationConfig(std.testing.allocator, &rc);
    try std.testing.expectEqualStrings("fluid", rc.effects[0]);
}

test "CLI empty effect overrides clear config values" {
    const src =
        \\effect = "fire"
        \\[workspace.1]
        \\effect = "snow"
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/cli_empty.toml");
    defer deinit(&cfg, std.testing.allocator);

    cfg.cli.effects = @as([][]u8, &.{});
    const eff = effectiveForMonitorWorkspace(&cfg, null, 1);
    try std.testing.expectEqualStrings("none", eff.effect);

    var rc = try workspaceRotationForMonitor(&cfg, std.testing.allocator, null, 1);
    defer freeRotationConfig(std.testing.allocator, &rc);
    try std.testing.expectEqual(@as(usize, 0), rc.effects.len);

    cfg.cli.effects = null;
    cfg.cli.effect = try std.testing.allocator.dupe(u8, "none");
    const eff2 = effectiveForMonitorWorkspace(&cfg, null, 1);
    try std.testing.expectEqualStrings("none", eff2.effect);
}

test "invalid rotation table type preserves inherited list" {
    const src =
        \\effects = ["snow", "fire"]
        \\[workspace.1]
        \\effects = 42
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/rot_bad.toml");
    defer deinit(&cfg, std.testing.allocator);

    var rc = try workspaceRotationForMonitor(&cfg, std.testing.allocator, null, 1);
    defer freeRotationConfig(std.testing.allocator, &rc);
    try std.testing.expectEqual(@as(usize, 2), rc.effects.len);
    try std.testing.expectEqualStrings("snow", rc.effects[0]);
    try std.testing.expectEqualStrings("fire", rc.effects[1]);
}

test "workspaceIds lists configured workspace tables sorted" {
    const src =
        \\[workspace.5]
        \\effect = "snow"
        \\[workspaces.5]
        \\effect = "coral"
        \\[workspace.2]
        \\effect = "fire"
        \\[workspaces.7]
        \\effect = "fluid"
        \\[workspace.bad]
        \\effect = "coral"
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/ids.toml");
    defer deinit(&cfg, std.testing.allocator);

    const ids = try workspaceIds(&cfg, std.testing.allocator);
    defer std.testing.allocator.free(ids);
    try std.testing.expectEqual(@as(usize, 3), ids.len);
    try std.testing.expectEqual(@as(i64, 2), ids[0]);
    try std.testing.expectEqual(@as(i64, 5), ids[1]);
    try std.testing.expectEqual(@as(i64, 7), ids[2]);
}

test "workspace and workspaces aliases merge with workspace winning" {
    const src =
        \\[workspaces.2]
        \\effect = "fire"
        \\theme = "nord"
        \\effects = ["snow", "fire"]
        \\effect_order = "ascending"
        \\effect_interval = 60
        \\
        \\[workspace.2]
        \\effect = "fire"
        \\effects = ["coral", "fluid"]
        \\effect_order = "descending"
        \\
    ;
    var cfg = try parse(std.testing.allocator, src, "/tmp/ws_alias.toml");
    defer deinit(&cfg, std.testing.allocator);

    const eff = effectiveForMonitorWorkspace(&cfg, null, 2);
    try std.testing.expectEqualStrings("coral", eff.effect);
    try std.testing.expectEqualStrings("nord", eff.theme.?);

    var rc = try workspaceRotationForMonitor(&cfg, std.testing.allocator, null, 2);
    defer freeRotationConfig(std.testing.allocator, &rc);
    try std.testing.expectEqual(@as(usize, 2), rc.effects.len);
    try std.testing.expectEqualStrings("coral", rc.effects[0]);
    try std.testing.expectEqualStrings("fluid", rc.effects[1]);
    try std.testing.expectEqual(RotationOrder.descending, rc.effect_order);
    try std.testing.expectApproxEqAbs(@as(f32, 60), rc.effect_interval.max_s, 0.001);
}
