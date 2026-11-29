const std = @import("std");
const sdl3 = @import("sdl3");
const Io = std.Io;

const processor = @import("processor/state.zig");
const keyMap = @import("input/keys.zig");
const Render = @import("render/render.zig").Render;
const Audio = @import("audio/audio.zig").Audio;

fn load_rom(
    io: Io,
    path: []const u8,
    allocator: std.mem.Allocator,
) ![]u8 {
    const file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);

    var buffer: [4096]u8 = undefined;
    var reader = file.reader(io, &buffer);

    return try reader.interface.allocRemaining(
        allocator,
        .limited(65536),
    );
}

const frame_duration_ns: i96 = @divTrunc(std.time.ns_per_s, 60);

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();

    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2) {
        std.log.err("Usage: chip8emu <rom> [--speed <cycles>]", .{});
        return;
    }

    var rom_path: ?[]const u8 = null;
    var cycles_per_frame: usize = 30;

    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--speed")) {
            if (i + 1 >= args.len) {
                std.log.err("--speed requires a value", .{});
                return;
            }

            cycles_per_frame = try std.fmt.parseInt(usize, args[i + 1], 10);
            i += 1;
        } else if (rom_path == null) {
            rom_path = args[i];
        } else {
            std.log.err("Unknown argument: {s}", .{args[i]});
            return;
        }
    }

    const path = rom_path orelse {
        std.log.err("Missing ROM path", .{});
        return;
    };

    if (cycles_per_frame == 0) {
        std.log.err("Speed must be greater than zero", .{});
        return;
    }

    const loaded_rom = try load_rom(init.io, path, arena);

    var rng: std.Random.IoSource = .{ .io = init.io };
    var chip = processor.ChipState{
        .rand = rng.interface(),
    };

    try chip.load_rom(loaded_rom);
    arena.free(loaded_rom);

    if (!sdl3.SDL_Init(sdl3.SDL_INIT_VIDEO | sdl3.SDL_INIT_AUDIO)) {
        std.debug.print("SDL_Init failed: {s}\n", .{sdl3.SDL_GetError()});
        return;
    }
    defer sdl3.SDL_Quit();

    var render = try Render.init();
    defer render.deinit();

    var audio = try Audio.init();
    defer audio.deinit();

    var ev: sdl3.SDL_Event = undefined;

    var paused: bool = false;

    while (chip.isRunning) {
        while (sdl3.SDL_PollEvent(&ev)) {
            switch (ev.type) {
                sdl3.SDL_EVENT_QUIT => chip.isRunning = false,
                sdl3.SDL_EVENT_KEY_DOWN => {
                    if (keyMap.mapKey(ev.key.scancode)) |k| {
                        chip.keys[k] = true;
                    }
                    if (!ev.key.repeat) {
                        if (ev.key.scancode == sdl3.SDL_SCANCODE_TAB) {
                            render.nextPalette();
                        } else if (ev.key.scancode == sdl3.SDL_SCANCODE_F11) {
                            render.toggleFullscreen();
                        } else if (ev.key.scancode == sdl3.SDL_SCANCODE_ESCAPE) {
                            chip.isRunning = false;
                        }
                        if (paused) {
                            paused = false;
                        } else if (ev.key.scancode == sdl3.SDL_SCANCODE_SPACE) {
                            paused = true;
                        }
                    }
                },
                sdl3.SDL_EVENT_KEY_UP => {
                    if (keyMap.mapKey(ev.key.scancode)) |k| {
                        chip.keys[k] = false;
                    }
                },

                else => {},
            }
        }

        if (paused) continue;

        const start = Io.Timestamp.now(init.io, .awake);

        for (0..cycles_per_frame) |_| {
            try chip.cycle();
        }

        chip.tick_timers();

        render.draw(chip);
        audio.update(&chip);

        const elapsed_ns =
            Io.Timestamp.now(init.io, .awake).nanoseconds - start.nanoseconds;

        if (elapsed_ns < frame_duration_ns) {
            try init.io.sleep(
                .{ .nanoseconds = frame_duration_ns - elapsed_ns },
                .awake,
            );
        }
    }
}
